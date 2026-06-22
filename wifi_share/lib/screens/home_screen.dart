import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import '../models/device_model.dart';
import '../services/network_service.dart';
import '../services/udp_discovery_service.dart';
import '../widgets/custom_button.dart';
import '../widgets/device_tile.dart';
import 'send_screen.dart';
import 'receive_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final UdpDiscoveryService discoveryService = UdpDiscoveryService();
  final NetworkService networkService = NetworkService();

  List<Device> devices = [];
  String localIp = "Loading...";
  bool isDiscovering = false;

  Timer? _discoveryTimer;

  @override
  void initState() {
    super.initState();
    initializeDiscovery();
    loadLocalIp();
  }

  Future<void> initializeDiscovery() async {
    await discoveryService.startListening();

    discoveryService.deviceStream.listen((device) {
      final String ip = device['ip'];
      final String name = device['name'];

      bool exists = devices.any((d) => d.ip == ip);

      if (!exists) {
        setState(() {
          devices.add(Device(name: name, ip: ip));
        });
      }

      debugPrint("Found Device: $name ($ip)");
    });

    // Auto-discover every 5 seconds
    _discoveryTimer = Timer.periodic(
      const Duration(seconds: 5),
      (_) async {
        if (localIp != "Loading...") {
          await discoveryService.discoverDevices(
            Platform.localHostname,
          );
        }
      },
    );
  }

  Future<void> loadLocalIp() async {
    String ip = await networkService.getLocalIp();

    if (!mounted) return;

    setState(() {
      localIp = ip;
    });

    // Announce again after getting real IP
    await discoveryService.discoverDevices(Platform.localHostname);
  }

  Future<void> discoverDevices() async {
    if (isDiscovering) return;

    setState(() {
      isDiscovering = true;
      devices.clear(); // Clear devices to refresh discovery list
    });

    try {
      for (int i = 0; i < 5; i++) {
        await discoveryService.discoverDevices(Platform.localHostname);
        await Future.delayed(
          const Duration(milliseconds: 400),
        );
      }

      await Future.delayed(
        const Duration(seconds: 1),
      );
    } catch (e) {
      debugPrint("Discovery Error: $e");
    }

    if (!mounted) return;

    setState(() {
      isDiscovering = false;
    });

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          devices.isEmpty
              ? "No devices found"
              : "${devices.length} device(s) found",
        ),
      ),
    );
  }

  void onDeviceTapped(Device device) {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF1E293B), // Slate 800
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(20),
        ),
      ),
      builder: (context) {
        return Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.computer_rounded,
                size: 48,
                color: Colors.cyanAccent,
              ),
              const SizedBox(height: 10),
              Text(
                device.name,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
              Text(
                device.ip,
                style: const TextStyle(
                  color: Colors.grey,
                ),
              ),
              const SizedBox(height: 24),
              CustomButton(
                text: "Send File",
                icon: Icons.upload_file,
                onPressed: () {
                  Navigator.pop(context);
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => SendScreen(
                        deviceIp: device.ip,
                      ),
                    ),
                  );
                },
              ),
              const SizedBox(height: 12),
              CustomButton(
                text: "Receive File",
                icon: Icons.download,
                onPressed: () {
                  Navigator.pop(context);
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const ReceiveScreen(),
                    ),
                  );
                },
              ),
              const SizedBox(height: 12),
            ],
          ),
        );
      },
    );
  }

  @override
  void dispose() {
    _discoveryTimer?.cancel();
    discoveryService.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0F172A), // Slate 900
      appBar: AppBar(
        title: const Text(
          "WiFi Share",
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        centerTitle: true,
      ),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            Card(
              child: ListTile(
                leading: const Icon(Icons.wifi, color: Colors.cyanAccent),
                title: const Text(
                  "My IP Address",
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                subtitle: Text(localIp),
              ),
            ),
            const SizedBox(height: 20),
            CustomButton(
              text: isDiscovering ? "Discovering..." : "Discover Devices",
              icon: Icons.search,
              onPressed: isDiscovering ? () {} : discoverDevices,
            ),
            const SizedBox(height: 25),
            const Divider(color: Colors.white10),
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Text(
                  "Devices Found",
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
                if (devices.isNotEmpty) ...[
                  const SizedBox(width: 8),
                  CircleAvatar(
                    radius: 12,
                    backgroundColor: Colors.cyan,
                    child: Text(
                      "${devices.length}",
                      style: const TextStyle(
                        fontSize: 12,
                        color: Colors.black,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 6),
            const Text(
              "Tap a device to send or receive files",
              style: TextStyle(
                color: Colors.grey,
                fontSize: 13,
              ),
            ),
            const SizedBox(height: 10),
            Expanded(
              child: isDiscovering
                  ? const Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          CircularProgressIndicator(
                            valueColor: AlwaysStoppedAnimation<Color>(Colors.cyan),
                          ),
                          SizedBox(height: 16),
                          Text(
                            "Searching for devices...",
                            style: TextStyle(color: Colors.grey),
                          ),
                        ],
                      ),
                    )
                  : devices.isEmpty
                      ? const Center(
                          child: Text(
                            "No devices found.\nPress Discover Devices to search.",
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 16,
                              color: Colors.grey,
                            ),
                          ),
                        )
                      : ListView.builder(
                          itemCount: devices.length,
                          itemBuilder: (context, index) {
                            final device = devices[index];
                            return DeviceTile(
                              name: device.name,
                              ip: device.ip,
                              onTap: () => onDeviceTapped(device),
                            );
                          },
                        ),
            ),
          ],
        ),
      ),
    );
  }
}