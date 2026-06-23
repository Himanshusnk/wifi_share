import 'dart:async';
import 'package:flutter/material.dart';
import '../services/file_picker_service.dart';
import '../services/tcp_transfer_service.dart';
import '../services/background_transfer_manager.dart';

class SendScreen extends StatefulWidget {
  final String deviceIp;

  const SendScreen({super.key, required this.deviceIp});

  @override
  State<SendScreen> createState() => _SendScreenState();
}

class _SendScreenState extends State<SendScreen> {
  final FilePickerService filePickerService = FilePickerService();
  final TcpTransferService tcpService = TcpTransferService();

  String selectedFile = "No file selected";
  String? selectedFilePath;

  bool isSending = false;
  double progress = 0;
  bool isDone = false;
  String? errorMessage;

  StreamSubscription<TransferProgressUpdate>? _progressSubscription;

  @override
  void initState() {
    super.initState();
    _subscribeToTransfers();
  }

  void _subscribeToTransfers() {
    _progressSubscription = BackgroundTransferManager().progressStream.listen((event) {
      if (event.ip == widget.deviceIp && event.filePath == selectedFilePath) {
        if (!mounted) return;
        setState(() {
          isSending = (event.status == TransferStatus.connecting || event.status == TransferStatus.sending);
          isDone = (event.status == TransferStatus.completed);
          progress = event.progress;
          errorMessage = event.status == TransferStatus.failed ? event.error : null;
        });
      }
    });
  }

  @override
  void dispose() {
    _progressSubscription?.cancel();
    super.dispose();
  }

  Future<void> chooseFile() async {
    String? path = await filePickerService.pickFile();

    if (path != null) {
      setState(() {
        selectedFile = path.split('\\').last.split('/').last;
        selectedFilePath = path;
        isDone = false;
        errorMessage = null;
        progress = 0;
        isSending = false;
      });
    }
  }

  Future<void> sendFile() async {
    if (selectedFilePath == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Please choose a file first")),
      );
      return;
    }

    setState(() {
      isSending = true;
      isDone = false;
      errorMessage = null;
      progress = 0;
    });

    BackgroundTransferManager().addTransfer(widget.deviceIp, selectedFilePath!);

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text("Transfer added to background queue..."),
        backgroundColor: Colors.cyan,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final statusColor = errorMessage != null
        ? Colors.redAccent
        : isDone
            ? const Color(0xFF10B981)
            : Colors.cyanAccent;

    return Scaffold(
      backgroundColor: const Color(0xFF0F172A), // Slate 900
      appBar: AppBar(
        title: const Text("Send File", style: TextStyle(fontWeight: FontWeight.bold)),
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
                            : errorMessage != null
                                ? Icons.error_outline_rounded
                                : Icons.upload_file_rounded,
                        size: 80,
                        color: statusColor,
                      ),
                    ),
                    const SizedBox(height: 24),
                    const Text(
                      "Send File",
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.03),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.lan_rounded, size: 16, color: Colors.grey),
                          const SizedBox(width: 8),
                          Text(
                            "Target: ${widget.deviceIp}",
                            style: const TextStyle(color: Colors.grey, fontSize: 13),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 32),
                    Card(
                      color: const Color(0xFF1E293B), // Slate 800
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                        side: BorderSide(
                          color: Colors.white.withOpacity(0.03),
                        ),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(16.0),
                        child: Row(
                          children: [
                            const Icon(Icons.insert_drive_file_rounded, color: Colors.cyanAccent),
                            const SizedBox(width: 16),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    "Selected File",
                                    style: TextStyle(color: Colors.grey, fontSize: 11),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    selectedFile,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.bold,
                                      fontSize: 14,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              // Bottom Actions Panel (Thumb reach zone)
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (isSending || isDone || errorMessage != null) ...[
                    ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: LinearProgressIndicator(
                        value: progress,
                        minHeight: 6,
                        backgroundColor: Colors.white12,
                        color: statusColor,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      errorMessage != null
                          ? "Error: $errorMessage"
                          : isDone
                              ? "File Sent Successfully!"
                              : "Sending... ${(progress * 100).toStringAsFixed(0)}%",
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: statusColor,
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(height: 24),
                  ],
                  Row(
                    children: [
                      // Choose File Button
                      Expanded(
                        child: SizedBox(
                          height: 54,
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: Colors.white,
                              side: BorderSide(color: Colors.white.withOpacity(0.15)),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                              ),
                            ),
                            icon: const Icon(Icons.file_open_rounded, size: 20),
                            label: const Text(
                              "Choose File",
                              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                            ),
                            onPressed: isSending ? null : chooseFile,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      // Send Button
                      Expanded(
                        child: SizedBox(
                          height: 54,
                          child: ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.cyan,
                              foregroundColor: Colors.black,
                              elevation: 0,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                              ),
                            ),
                            icon: isSending
                                ? const SizedBox(
                                    height: 18,
                                    width: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2.5,
                                      valueColor: AlwaysStoppedAnimation<Color>(Colors.black),
                                    ),
                                  )
                                : const Icon(Icons.send_rounded, size: 20),
                            label: Text(
                              isSending ? "Sending..." : "Send",
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 15,
                              ),
                            ),
                            onPressed: isSending ? null : sendFile,
                          ),
                        ),
                      ),
                    ],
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