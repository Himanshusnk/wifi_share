import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'package:flutter/material.dart';
import '../models/device_model.dart';
import '../models/transfer_history_model.dart';
import '../services/network_service.dart';
import '../services/udp_discovery_service.dart';
import '../services/tcp_transfer_service.dart';
import '../services/file_picker_service.dart';
import '../services/database_helper.dart';
import '../widgets/device_tile.dart';
import 'send_screen.dart';
import 'receive_screen.dart';
import 'history_screen.dart';


class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final UdpDiscoveryService discoveryService = UdpDiscoveryService();
  final NetworkService networkService = NetworkService();
  final FilePickerService filePickerService = FilePickerService();
  final TcpTransferService tcpService = TcpTransferService();
  final DatabaseHelper dbHelper = DatabaseHelper();

  List<Device> devices = [];
  List<TransferHistory> historyList = [];
  String localIp = "Loading...";
  String dbFolder = "Loading...";
  bool isDiscovering = false;

  Timer? _discoveryTimer;

  // App initialization states
  bool isInitializing = true;

  @override
  void initState() {
    super.initState();
    checkAppStatus();
  }

  Future<void> checkAppStatus() async {
    setState(() {
      isInitializing = true;
    });

    // Check the effective database folder path (custom or default)
    final dbPath = await dbHelper.getEffectiveDatabasePath();
    setState(() {
      dbFolder = dbPath;
      isInitializing = false;
    });

    // Initialize discovery & history
    initializeDiscovery();
    loadLocalIp();
    loadHistory();
  }

  Future<void> loadHistory() async {
    try {
      final list = await dbHelper.getHistory(limit: 5);
      final path = await dbHelper.getEffectiveDatabasePath();
      setState(() {
        historyList = list;
        dbFolder = path;
      });
    } catch (e) {
      debugPrint("Error loading history: $e");
    }
  }

  Future<void> clearHistory() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) {
        return Dialog(
          backgroundColor: const Color(0xFF1E293B), // Slate 800
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(28),
          ),
          child: Container(
            constraints: const BoxConstraints(maxWidth: 320),
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.delete_sweep_rounded,
                  size: 40,
                  color: Colors.redAccent,
                ),
                const SizedBox(height: 16),
                const Text(
                  "Clear History",
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 12),
                const Text(
                  "Are you sure you want to clear all transfer history? This action cannot be undone.",
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.grey,
                    fontSize: 14,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 24),
                Row(
                  children: [
                    Expanded(
                      child: TextButton(
                        onPressed: () => Navigator.pop(context, false),
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: const Text(
                          "Cancel",
                          style: TextStyle(color: Colors.grey, fontWeight: FontWeight.bold),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: ElevatedButton(
                        onPressed: () => Navigator.pop(context, true),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.redAccent,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: const Text(
                          "Clear",
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );

    if (confirm == true) {
      await dbHelper.clearHistory();
      loadHistory();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("History cleared")),
        );
      }
    }
  }



  Future<void> selectDatabaseFolder() async {
    try {
      final path = await filePickerService.pickDirectory();
      if (path != null) {
        await dbHelper.setCustomDatabasePath(path);
        checkAppStatus();
      }
    } catch (e) {
      debugPrint("Error picking directory: $e");
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text("Error picking folder: $e"),
          backgroundColor: Colors.redAccent,
        ),
      );
    }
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
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (context) {
        return SafeArea(
          child: Container(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Drag handle indicator
                Container(
                  width: 36,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 24),
                  decoration: BoxDecoration(
                    color: Colors.white24,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const Icon(
                  Icons.computer_rounded,
                  size: 48,
                  color: Colors.cyanAccent,
                ),
                const SizedBox(height: 16),
                Text(
                  device.name,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  device.ip,
                  style: const TextStyle(
                    color: Colors.grey,
                    fontSize: 14,
                  ),
                ),
                const SizedBox(height: 24),
                Row(
                  children: [
                    Expanded(
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.cyan,
                          foregroundColor: Colors.black,
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                          elevation: 0,
                        ),
                        icon: const Icon(Icons.upload_file_rounded, size: 20),
                        label: const Text(
                          "Send File",
                          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                        ),
                        onPressed: () async {
                          Navigator.pop(context);
                          await Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => SendScreen(
                                deviceIp: device.ip,
                              ),
                            ),
                          );
                          loadHistory(); // Reload history logs when returning
                        },
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.white.withOpacity(0.08),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                            side: BorderSide(color: Colors.white.withOpacity(0.05)),
                          ),
                          elevation: 0,
                        ),
                        icon: const Icon(Icons.download_rounded, size: 20),
                        label: const Text(
                          "Receive",
                          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                        ),
                        onPressed: () async {
                          Navigator.pop(context);
                          await Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const ReceiveScreen(),
                            ),
                          );
                          loadHistory(); // Reload history logs when returning
                        },
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  String formatBytes(int bytes) {
    if (bytes <= 0) return "0 B";
    const suffixes = ["B", "KB", "MB", "GB", "TB"];
    var i = (log(bytes) / log(1024)).floor();
    return "${(bytes / pow(1024, i)).toStringAsFixed(1)} ${suffixes[i]}";
  }

  String formatTimestamp(String timestamp) {
    try {
      final parts = timestamp.split('.');
      if (parts.isNotEmpty) {
        final cleanDate = parts.first;
        if (cleanDate.length > 16) {
          return cleanDate.substring(0, 16);
        }
        return cleanDate;
      }
    } catch (_) {}
    return timestamp;
  }

  @override
  void dispose() {
    _discoveryTimer?.cancel();
    discoveryService.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (isInitializing) {
      return const Scaffold(
        backgroundColor: Color(0xFF0F172A),
        body: Center(
          child: CircularProgressIndicator(
            valueColor: AlwaysStoppedAnimation<Color>(Colors.cyan),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: const Color(0xFF0F172A), // Slate 900
      appBar: AppBar(
        title: const Text(
          "WiFi Share",
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        centerTitle: true,
      ),
      body: CustomScrollView(
        slivers: [
          // 1. Core discovery and local info
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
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
                  const SizedBox(height: 16),
                ],
              ),
            ),
          ),

          // 2. Devices Header
          SliverToBoxAdapter(
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Text(
                  "Devices Found",
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
                if (devices.isNotEmpty) ...[
                  const SizedBox(width: 8),
                  CircleAvatar(
                    radius: 11,
                    backgroundColor: Colors.cyan,
                    child: Text(
                      "${devices.length}",
                      style: const TextStyle(
                        fontSize: 11,
                        color: Colors.black,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          
          const SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.symmetric(vertical: 4.0),
              child: Text(
                "Tap a device to send or receive files",
                style: TextStyle(color: Colors.grey, fontSize: 12),
                textAlign: TextAlign.center,
              ),
            ),
          ),

          const SliverToBoxAdapter(child: SizedBox(height: 8)),

          // 3. Devices List
          isDiscovering
              ? const SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.symmetric(vertical: 24.0),
                    child: Center(
                      child: CircularProgressIndicator(
                        valueColor: AlwaysStoppedAnimation<Color>(Colors.cyan),
                      ),
                    ),
                  ),
                )
              : devices.isEmpty
                  ? const SliverToBoxAdapter(
                      child: Padding(
                        padding: EdgeInsets.symmetric(vertical: 24.0),
                        child: Text(
                          "No devices found.\nPress Discover Devices to search.",
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 14, color: Colors.grey),
                        ),
                      ),
                    )
                  : SliverPadding(
                      padding: const EdgeInsets.symmetric(horizontal: 16.0),
                      sliver: SliverList(
                        delegate: SliverChildBuilderDelegate(
                          (context, index) {
                            final device = devices[index];
                            return DeviceTile(
                              name: device.name,
                              ip: device.ip,
                              onTap: () => onDeviceTapped(device),
                            );
                          },
                          childCount: devices.length,
                        ),
                      ),
                    ),

          const SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.fromLTRB(16, 24, 16, 12),
              child: Divider(color: Colors.white10),
            ),
          ),

          // 4. Transfer History Header
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 4.0),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    "Transfer History",
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                  Row(
                    children: [
                      if (historyList.isNotEmpty)
                        TextButton(
                          onPressed: () async {
                            await Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => const HistoryScreen(),
                              ),
                            );
                            loadHistory(); // Reload history logs when returning
                          },
                          child: const Text(
                            "View All",
                            style: TextStyle(
                              color: Colors.cyanAccent,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      if (historyList.isNotEmpty)
                        IconButton(
                          icon: const Icon(Icons.delete_sweep_rounded, color: Colors.grey),
                          tooltip: "Clear All",
                          onPressed: clearHistory,
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),

          // 5. History List
          historyList.isEmpty
              ? const SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.symmetric(vertical: 32.0),
                    child: Column(
                      children: [
                        Icon(Icons.history_toggle_off_rounded, size: 48, color: Colors.grey),
                        SizedBox(height: 12),
                        Text(
                          "No transfers logged yet.",
                          style: TextStyle(color: Colors.grey, fontSize: 14),
                        ),
                      ],
                    ),
                  ),
                )
              : SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: 16.0),
                  sliver: SliverList(
                    delegate: SliverChildBuilderDelegate(
                      (context, index) {
                        final record = historyList[index];
                        final isSent = record.direction == "Sent";
                        final isSuccess = record.status == "Completed";

                        final directionIcon = isSent
                            ? Icons.arrow_upward_rounded
                            : Icons.arrow_downward_rounded;
                        final directionColor = isSent
                            ? Colors.greenAccent
                            : Colors.cyanAccent;

                        return Card(
                          margin: const EdgeInsets.symmetric(vertical: 6),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                            side: BorderSide(
                              color: Colors.white.withOpacity(0.03),
                              width: 1,
                            ),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(16.0),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(8),
                                  decoration: BoxDecoration(
                                    color: directionColor.withOpacity(0.1),
                                    shape: BoxShape.circle,
                                  ),
                                  child: Icon(
                                    directionIcon,
                                    color: directionColor,
                                    size: 18,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        record.fileName,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontWeight: FontWeight.bold,
                                          fontSize: 14,
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        formatBytes(record.fileSize),
                                        style: const TextStyle(
                                          color: Colors.grey,
                                          fontSize: 12,
                                        ),
                                      ),
                                      const SizedBox(height: 8),
                                      Row(
                                        children: [
                                          const Icon(Icons.swap_horiz_rounded,
                                              size: 12, color: Colors.grey),
                                          const SizedBox(width: 4),
                                          Expanded(
                                            child: Text(
                                              isSent
                                                  ? "To: ${record.receiverIp}"
                                                  : "From: ${record.senderIp}",
                                              style: const TextStyle(
                                                color: Colors.white60,
                                                fontSize: 11,
                                              ),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 4),
                                      Row(
                                        children: [
                                          const Icon(Icons.access_time_rounded,
                                              size: 12, color: Colors.grey),
                                          const SizedBox(width: 4),
                                          Text(
                                            formatTimestamp(record.timestamp),
                                            style: const TextStyle(
                                              color: Colors.white38,
                                              fontSize: 11,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 8, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: isSuccess
                                        ? Colors.green.withOpacity(0.1)
                                        : Colors.red.withOpacity(0.1),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    record.status,
                                    style: TextStyle(
                                      color: isSuccess
                                          ? Colors.green
                                          : Colors.redAccent,
                                      fontSize: 10,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                      childCount: historyList.length,
                    ),
                  ),
                ),

          // 6. DB Location Footer
          SliverToBoxAdapter(
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
              color: Colors.transparent,
              child: Text(
                "Database Path: $dbFolder",
                style: const TextStyle(color: Colors.grey, fontSize: 10),
                textAlign: TextAlign.center,
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: const Color(0xFF1E293B), // Slate 800
          border: Border(
            top: BorderSide(
              color: Colors.white.withOpacity(0.05),
              width: 1,
            ),
          ),
        ),
        child: SafeArea(
          child: Row(
            children: [
              // Database Settings Button (Thumb accessible)
              Container(
                height: 52,
                width: 52,
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.05),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: IconButton(
                  icon: const Icon(Icons.settings_rounded, color: Colors.white),
                  tooltip: "Database Settings",
                  onPressed: selectDatabaseFolder,
                ),
              ),
              const SizedBox(width: 12),
              // Discover Devices Button (Main thumb action in middle)
              Expanded(
                child: Container(
                  height: 52,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Colors.cyan, Colors.blueAccent],
                    ),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.transparent,
                      shadowColor: Colors.transparent,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                      elevation: 0,
                    ),
                    icon: isDiscovering
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.5,
                              valueColor: AlwaysStoppedAnimation<Color>(Colors.black),
                            ),
                          )
                        : const Icon(Icons.search_rounded, color: Colors.black, size: 20),
                    label: Text(
                      isDiscovering ? "Discovering..." : "Discover Devices",
                      style: const TextStyle(
                        color: Colors.black,
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                      ),
                    ),
                    onPressed: isDiscovering ? () {} : discoverDevices,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              // History Navigation Button
              Container(
                height: 52,
                width: 52,
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.05),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: IconButton(
                  icon: const Icon(Icons.history_rounded, color: Colors.white),
                  tooltip: "Transfer History",
                  onPressed: () async {
                    await Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const HistoryScreen(),
                      ),
                    );
                    loadHistory();
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}