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

  @override
  void initState() {
    super.initState();

    loadLocalIp();
    initializeDiscovery();
  }

  Future<void> initializeDiscovery() async {
    await discoveryService.startListening();

    discoveryService.deviceStream.listen((device) {
      final String ip = device['ip'];
      final String name = device['name'];

      bool exists = devices.any((d) => d.ip == ip);

      if (!exists) {
        setState(() {
          devices.add(
            Device(
              name: name,
              ip: ip,
            ),
          );
        });
      }

      debugPrint("Found Device: $name ($ip)");
    });
  }

  Future<void> loadLocalIp() async {
    String ip = await networkService.getLocalIp();

    setState(() {
      localIp = ip;
    });
  }

  Future<void> discoverDevices() async {
    setState(() {
      devices.clear();
    });

    await discoveryService.broadcastPresence("Windows-PC");

    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text("Searching for devices..."),
      ),
    );
  }

  @override
  void dispose() {
    discoveryService.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("WiFi Share"),
        centerTitle: true,
      ),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            Card(
              child: ListTile(
                leading: const Icon(Icons.wifi),
                title: const Text("My IP Address"),
                subtitle: Text(localIp),
              ),
            ),

            const SizedBox(height: 20),

            CustomButton(
              text: "Discover Devices",
              icon: Icons.search,
              onPressed: discoverDevices,
            ),

            const SizedBox(height: 12),

            CustomButton(
              text: "Send File",
              icon: Icons.upload_file,
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const SendScreen(),
                  ),
                );
              },
            ),

            const SizedBox(height: 12),

            CustomButton(
              text: "Receive File",
              icon: Icons.download,
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const ReceiveScreen(),
                  ),
                );
              },
            ),

            const SizedBox(height: 25),

            const Divider(),

            const SizedBox(height: 10),

            const Text(
              "Devices Found",
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.bold,
              ),
            ),

            const SizedBox(height: 10),

            Expanded(
              child: devices.isEmpty
                  ? const Center(
                      child: Text(
                        "No devices discovered yet",
                        style: TextStyle(fontSize: 16),
                      ),
                    )
                  : ListView.builder(
                      itemCount: devices.length,
                      itemBuilder: (context, index) {
                        final device = devices[index];

                        return DeviceTile(
                          name: device.name,
                          ip: device.ip,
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