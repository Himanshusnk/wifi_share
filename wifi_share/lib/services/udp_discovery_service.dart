import 'dart:async';
import 'dart:convert';
import 'dart:io';

class UdpDiscoveryService {
  static const int discoveryPort = 8888;

  RawDatagramSocket? _socket;

  final StreamController<Map<String, dynamic>> _deviceController =
      StreamController.broadcast();

  Stream<Map<String, dynamic>> get deviceStream =>
      _deviceController.stream;

  String? _myIp;
  
  // Unique ID for this specific app instance to prevent self-discovery
  final String _myId = "${Platform.localHostname}-${DateTime.now().microsecondsSinceEpoch}";

  Future<void> startListening() async {
    _myIp = await _getLocalIp();

    _socket = await RawDatagramSocket.bind(
      InternetAddress.anyIPv4,
      discoveryPort,
      reuseAddress: true,
      reusePort: !Platform.isWindows,
    );

    _socket!.broadcastEnabled = true;

    // Join the multicast group for multicast discovery packets
    try {
      _socket!.joinMulticast(InternetAddress('224.0.0.1'));
    } catch (e) {
      print('Multicast join failed: $e');
    }

    _socket!.listen((event) async {
      if (event != RawSocketEvent.read) return;

      final datagram = _socket!.receive();
      if (datagram == null) return;

      try {
        final senderIp = datagram.address.address;

        final message = utf8.decode(datagram.data);
        final data = jsonDecode(message);
        if (data is! Map<String, dynamic>) return;

        final senderId = data['id']?.toString();
        
        // Prevent self-discovery: ignore if ID matches ours
        if (senderId == _myId) return;
        
        // Also fallback to IP check if ID is missing
        if (senderIp == _myIp) return;

        final type = data['type'];
        final name = data['name']?.toString() ?? senderIp;

        // Another device is asking who is online
        if (type == 'DISCOVER_REQUEST') {
          _deviceController.add({
            'name': name,
            'ip': senderIp,
          });

          // Respond directly to the sender's IP address
          final response = jsonEncode({
            'type': 'DISCOVER_RESPONSE',
            'name': Platform.localHostname,
            'id': _myId,
          });

          _socket!.send(
            utf8.encode(response),
            datagram.address,
            discoveryPort,
          );
        }

        // Another device responded
        if (type == 'DISCOVER_RESPONSE') {
          _deviceController.add({
            'name': name,
            'ip': senderIp,
          });
        }
      } catch (e) {
        print('Discovery Error: $e');
      }
    });
  }

  Future<void> discoverDevices(String deviceName) async {
    final sender = await RawDatagramSocket.bind(
      InternetAddress.anyIPv4,
      0,
    );

    sender.broadcastEnabled = true;

    final request = jsonEncode({
      'type': 'DISCOVER_REQUEST',
      'name': deviceName,
      'id': _myId,
    });

    final requestBytes = utf8.encode(request);

    // List of discovery targets
    final targets = <InternetAddress>[
      InternetAddress('255.255.255.255'), // Local broadcast
      InternetAddress('224.0.0.1'),       // All hosts multicast
    ];

    // Compute subnet broadcast address approximation (e.g. 192.168.1.255)
    try {
      for (final interface in await NetworkInterface.list()) {
        for (final addr in interface.addresses) {
          if (addr.type == InternetAddressType.IPv4 && !addr.isLoopback) {
            final parts = addr.address.split('.');
            if (parts.length == 4) {
              final subnetBroadcast = '${parts[0]}.${parts[1]}.${parts[2]}.255';
              targets.add(InternetAddress(subnetBroadcast));
            }
          }
        }
      }
    } catch (_) {}

    // Send discovery broadcast to all targets
    for (final target in targets) {
      try {
        sender.send(requestBytes, target, discoveryPort);
      } catch (e) {
        print('Error broadcasting discovery to $target: $e');
      }
    }

    sender.close();
  }

  Future<String?> _getLocalIp() async {
    try {
      for (final interface in await NetworkInterface.list()) {
        for (final addr in interface.addresses) {
          if (addr.type == InternetAddressType.IPv4 &&
              !addr.isLoopback) {
            return addr.address;
          }
        }
      }
    } catch (_) {}

    return null;
  }

  void dispose() {
    _socket?.close();
    _deviceController.close();
  }
}
