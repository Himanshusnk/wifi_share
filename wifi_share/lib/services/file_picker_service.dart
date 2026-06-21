import 'package:flutter/material.dart';

import '../services/file_picker_service.dart';

class SendScreen extends StatefulWidget {
  const SendScreen({super.key});

  @override
  State<SendScreen> createState() => _SendScreenState();
}

class _SendScreenState extends State<SendScreen> {
  final FilePickerService filePickerService =
      FilePickerService();

  String selectedFile = "No file selected";

  Future<void> chooseFile() async {
    String? path =
        await filePickerService.pickFile();

    if (path != null) {
      setState(() {
        selectedFile = path;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("Send File"),
      ),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisAlignment:
              MainAxisAlignment.center,
          children: [
            const Icon(
              Icons.upload_file,
              size: 100,
            ),

            const SizedBox(height: 20),

            const Text(
              "Send File",
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.bold,
              ),
            ),

            const SizedBox(height: 20),

            Text(
              selectedFile,
              textAlign: TextAlign.center,
            ),

            const SizedBox(height: 20),

            ElevatedButton(
              onPressed: chooseFile,
              child: const Text(
                "Choose File",
              ),
            ),

            const SizedBox(height: 20),

            ElevatedButton(
              onPressed: () {},
              child: const Text(
                "Send",
              ),
            ),
          ],
        ),
      ),
    );
  }
}