import 'package:flutter/material.dart';
import '../services/tcp_transfer_service.dart';
import '../services/database_helper.dart';
import '../models/transfer_history_model.dart';
import '../services/network_service.dart';

class ReceiveScreen extends StatefulWidget {
  const ReceiveScreen({super.key});

  @override
  State<ReceiveScreen> createState() => _ReceiveScreenState();
}

class _ReceiveScreenState extends State<ReceiveScreen> {
  final TcpTransferService tcpService = TcpTransferService();

  String status = "Starting receiver...";
  String? receivingFileName;
  String? savedPath;

  double progress = 0;
  int receivedBytes = 0;
  int totalBytes = 0;
  bool isDone = false;
  bool isFailed = false;
  String? senderIp;

  @override
  void initState() {
    super.initState();
    startReceiver();
  }

  Future<void> startReceiver() async {
    await tcpService.stopServer();

    setState(() {
      isDone = false;
      isFailed = false;
      progress = 0;
      receivedBytes = 0;
      totalBytes = 0;
      receivingFileName = null;
      savedPath = null;
      status = "Starting receiver...";
    });

    try {
      await tcpService.startServer(
        onStart: (sender, fileName, total) {
          if (!mounted) return;
          setState(() {
            senderIp = sender;
            receivingFileName = fileName;
            totalBytes = total;
            receivedBytes = 0;
            progress = 0;
            status = "Receiving: $fileName";
          });
        },
        onProgress: (received) {
          if (!mounted) return;
          setState(() {
            receivedBytes = received;
            progress = totalBytes == 0 ? 0 : received / totalBytes;
          });
        },
        onDone: (path) async {
          try {
            final localIp = await NetworkService().getLocalIp();
            await DatabaseHelper().insertRecord(
              TransferHistory(
                fileName: receivingFileName ?? "Unknown",
                fileSize: totalBytes,
                senderIp: senderIp ?? "Unknown",
                receiverIp: localIp,
                timestamp: DateTime.now().toString(),
                direction: "Received",
                status: "Completed",
              ),
            );
          } catch (e) {
            debugPrint("Failed to log transfer history: $e");
          }

          if (!mounted) return;
          setState(() {
            isDone = true;
            savedPath = path;
            progress = 1.0;
            status = "File received!";
          });
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text("Saved to: $path"),
              backgroundColor: const Color(0xFF10B981),
            ),
          );
        },
        onError: (error) async {
          try {
            final localIp = await NetworkService().getLocalIp();
            await DatabaseHelper().insertRecord(
              TransferHistory(
                fileName: receivingFileName ?? "Unknown",
                fileSize: totalBytes,
                senderIp: senderIp ?? "Unknown",
                receiverIp: localIp,
                timestamp: DateTime.now().toString(),
                direction: "Received",
                status: "Failed",
              ),
            );
          } catch (e) {
            debugPrint("Failed to log transfer history: $e");
          }

          if (!mounted) return;
          setState(() {
            isFailed = true;
            status = "Error: $error";
          });
        },
      );

      if (!mounted) return;
      if (!isDone && !isFailed) {
        setState(() {
          status = "Listening on port 9999...";
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        status = "Error: $e";
        isFailed = true;
      });
    }
  }

  @override
  void dispose() {
    tcpService.stopServer();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final statusColor = isDone
        ? const Color(0xFF10B981)
        : isFailed
            ? Colors.redAccent
            : Colors.cyanAccent;

    return Scaffold(
      backgroundColor: const Color(0xFF0F172A), // Slate 900
      appBar: AppBar(
        title: const Text("Receive File", style: TextStyle(fontWeight: FontWeight.bold)),
        centerTitle: true,
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            children: [
              // Upper Content (Expanded)
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(24),
                      decoration: BoxDecoration(
                        color: statusColor.withOpacity(0.05),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        isDone
                            ? Icons.check_circle_outline_rounded
                            : isFailed
                                ? Icons.error_outline_rounded
                                : Icons.download_for_offline_rounded,
                        size: 80,
                        color: statusColor,
                      ),
                    ),
                    const SizedBox(height: 24),
                    const Text(
                      "Receiver",
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 16),
                    if (!isDone && !isFailed && receivingFileName == null)
                      const SizedBox(
                        height: 24,
                        width: 24,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.5,
                          valueColor: AlwaysStoppedAnimation<Color>(Colors.cyan),
                        ),
                      ),
                    const SizedBox(height: 24),
                    Text(
                      status,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 16,
                        color: isDone
                            ? const Color(0xFF10B981)
                            : isFailed
                                ? Colors.redAccent
                                : Colors.white70,
                      ),
                    ),
                    const SizedBox(height: 24),
                    if (receivingFileName != null && !isDone && !isFailed) ...[
                      ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: LinearProgressIndicator(
                          value: progress,
                          minHeight: 6,
                          backgroundColor: Colors.white12,
                          color: Colors.cyan,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        "${(progress * 100).toStringAsFixed(0)}%",
                        style: const TextStyle(
                          color: Colors.cyanAccent,
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                        ),
                      ),
                    ],
                    if (savedPath != null) ...[
                      const SizedBox(height: 16),
                      Card(
                        color: const Color(0xFF1E293B), // Slate 800
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                          side: BorderSide(color: Colors.white.withOpacity(0.03)),
                        ),
                        child: ListTile(
                          leading: const Icon(Icons.folder_rounded, color: Colors.cyanAccent),
                          title: const Text(
                            "Saved to",
                            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                          ),
                          subtitle: Text(
                            savedPath!,
                            style: const TextStyle(fontSize: 12, color: Colors.grey),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),

              // Bottom Actions Panel (Thumb reach zone)
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (!isDone && !isFailed)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 16.0),
                      child: Text(
                        "Waiting for incoming file transfers...",
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Colors.grey, fontSize: 13),
                      ),
                    ),
                  if (isFailed)
                    SizedBox(
                      width: double.infinity,
                      height: 54,
                      child: ElevatedButton.icon(
                        onPressed: startReceiver,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.white.withOpacity(0.08),
                          foregroundColor: Colors.white,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                            side: BorderSide(color: Colors.white.withOpacity(0.05)),
                          ),
                        ),
                        icon: const Icon(Icons.refresh_rounded, size: 20),
                        label: const Text(
                          "Retry Connection",
                          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                        ),
                      ),
                    ),
                  if (isDone)
                    SizedBox(
                      width: double.infinity,
                      height: 54,
                      child: ElevatedButton.icon(
                        onPressed: startReceiver,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.cyan,
                          foregroundColor: Colors.black,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                        icon: const Icon(Icons.refresh_rounded, size: 20),
                        label: const Text(
                          "Receive Another File",
                          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}