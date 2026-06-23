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
    return Scaffold(
      backgroundColor: const Color(0xFF0F172A), // Slate 900
      appBar: AppBar(
        title: const Text("Send File"),
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(
                Icons.upload_file_rounded,
                size: 100,
                color: Colors.cyanAccent,
              ),
              const SizedBox(height: 20),
              const Text(
                "Send File",
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.lan, size: 16, color: Colors.grey),
                  const SizedBox(width: 6),
                  Text(
                    "Sending to: ${widget.deviceIp}",
                    style: const TextStyle(color: Colors.grey),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              Text(
                selectedFile,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 14, color: Colors.white70),
              ),
              const SizedBox(height: 20),
              ElevatedButton(
                onPressed: isSending ? null : chooseFile,
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.white.withOpacity(0.08),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: const Text("Choose File"),
              ),
              const SizedBox(height: 20),
              if (isSending || isDone || errorMessage != null) ...[
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: LinearProgressIndicator(
                    value: progress,
                    minHeight: 6,
                    backgroundColor: Colors.white12,
                    color: errorMessage != null
                        ? Colors.red
                        : isDone
                            ? const Color(0xFF10B981)
                            : Colors.cyan,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  errorMessage != null
                      ? "Error: $errorMessage"
                      : isDone
                          ? "Done!"
                          : "Sending... ${(progress * 100).toStringAsFixed(0)}%",
                  style: TextStyle(
                    color: errorMessage != null
                        ? Colors.red
                        : isDone
                            ? const Color(0xFF10B981)
                            : Colors.cyanAccent,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 20),
              ],
              const SizedBox(height: 10),
              ElevatedButton(
                onPressed: isSending ? null : sendFile,
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.cyan,
                  foregroundColor: Colors.black,
                  padding: const EdgeInsets.symmetric(horizontal: 40, vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                child: isSending
                    ? const SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          valueColor: AlwaysStoppedAnimation<Color>(Colors.black),
                        ),
                      )
                    : const Text(
                        "Send",
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}