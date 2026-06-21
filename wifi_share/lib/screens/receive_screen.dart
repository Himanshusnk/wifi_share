import 'package:flutter/material.dart';
import '../services/tcp_transfer_service.dart';

class ReceiveScreen extends StatefulWidget {
  const ReceiveScreen({super.key});

  @override
  State<ReceiveScreen> createState() => _ReceiveScreenState();
}

class _ReceiveScreenState extends State<ReceiveScreen> {
  final TcpTransferService tcpService = TcpTransferService();

  String status = "Starting receiver...";

  @override
  void initState() {
    super.initState();
    startReceiver();
  }

  Future<void> startReceiver() async {
    try {
      await tcpService.startServer();

      setState(() {
        status = "Listening on port 9999";
      });
    } catch (e) {
      setState(() {
        status = "Error: $e";
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("Receive File"),
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(
                Icons.download,
                size: 100,
              ),

              const SizedBox(height: 20),

              const Text(
                "Receiver",
                style: TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.bold,
                ),
              ),

              const SizedBox(height: 20),

              const CircularProgressIndicator(),

              const SizedBox(height: 20),

              Text(
                status,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 16,
                ),
              ),

              const SizedBox(height: 30),

              const Text(
                "Waiting for incoming file transfers...",
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }
}