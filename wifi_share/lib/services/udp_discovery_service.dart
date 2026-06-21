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

  Future<void> startListening() async {
    _socket = await RawDatagramSocket.bind(
      InternetAddress.anyIPv4,
      discoveryPort,
    );

    _socket!.broadcastEnabled = true;

    _socket!.listen((event) {
      if (event == RawSocketEvent.read) {
        final datagram = _socket!.receive();

        if (datagram == null) return;

        try {
          final data = jsonDecode(
            utf8.decode(datagram.data),
          );

          _deviceController.add({
            'name': data['name'],
            'ip': datagram.address.address,
          });
        } catch (_) {}
      }
    });
  }

  Future<void> broadcastPresence(String deviceName) async {
    final sender = await RawDatagramSocket.bind(
      InternetAddress.anyIPv4,
      0,
    );

    sender.broadcastEnabled = true;

    final message = jsonEncode({
      'name': deviceName,
    });

    sender.send(
      utf8.encode(message),
      InternetAddress('255.255.255.255'),
      discoveryPort,
    );

    sender.close();
  }

  void dispose() {
    _socket?.close();
    _deviceController.close();
  }
}