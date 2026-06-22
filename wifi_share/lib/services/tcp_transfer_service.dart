import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

class TcpTransferService {
  static const int port = 9999;
  ServerSocket? _server;

  Future<void> startServer({
    required void Function(String fileName, int totalBytes) onStart,
    required void Function(int receivedBytes) onProgress,
    required void Function(String savedPath) onDone,
    required void Function(String error) onError,
  }) async {
    try {
      _server = await ServerSocket.bind(InternetAddress.anyIPv4, port);
      print("TCP Server running on port $port");

      _server!.listen((Socket client) {
        final buffer = <int>[];
        int nameLen = -1;
        int totalBytes = -1;
        String fileName = '';
        bool headerParsed = false;
        IOSink? fileSink;
        int received = 0;

        client.listen((chunk) async {
          try {
            if (!headerParsed) {
              buffer.addAll(chunk);

              // Parse name length
              if (nameLen == -1 && buffer.length >= 4) {
                nameLen = ByteData.sublistView(
                  Uint8List.fromList(buffer.sublist(0, 4)),
                ).getInt32(0);
              }

              // Parse file name and file size
              if (nameLen != -1 && buffer.length >= 12 + nameLen) {
                fileName = utf8.decode(buffer.sublist(4, 4 + nameLen));
                totalBytes = ByteData.sublistView(
                  Uint8List.fromList(
                    buffer.sublist(4 + nameLen, 12 + nameLen),
                  ),
                ).getInt64(0);
                headerParsed = true;

                onStart(fileName, totalBytes);

                final remainingBytes = buffer.sublist(12 + nameLen);
                final savePath = _getSavePath(fileName);
                final saveFile = File(savePath);
                
                if (!await saveFile.parent.exists()) {
                  await saveFile.parent.create(recursive: true);
                }
                fileSink = saveFile.openWrite();

                if (remainingBytes.isNotEmpty) {
                  fileSink!.add(remainingBytes);
                  received += remainingBytes.length;
                  onProgress(received);
                }
              }
            } else {
              fileSink?.add(chunk);
              received += chunk.length;
              onProgress(received);
            }
          } catch (e) {
            onError(e.toString());
            client.destroy();
          }
        }, onError: (err) {
          onError(err.toString());
          client.destroy();
        }, onDone: () async {
          try {
            if (fileSink != null) {
              await fileSink!.flush();
              await fileSink!.close();
              onDone(_getSavePath(fileName));
            }
          } catch (e) {
            onError(e.toString());
          } finally {
            client.destroy();
          }
        });
      });
    } catch (e) {
      onError(e.toString());
    }
  }

  Future<void> sendFile({
    required String ip,
    required String filePath,
    required void Function(int sent, int total) onProgress,
    required void Function() onDone,
    required void Function(String error) onError,
  }) async {
    Socket? socket;
    try {
      final file = File(filePath);
      if (!await file.exists()) {
        onError("File does not exist");
        return;
      }

      final fileName = file.uri.pathSegments.last;
      final totalBytes = await file.length();

      socket = await Socket.connect(ip, port, timeout: const Duration(seconds: 10));

      // 1. Send file name length (4 bytes)
      final nameBytes = utf8.encode(fileName);
      final nameLenData = ByteData(4)..setInt32(0, nameBytes.length);
      socket.add(nameLenData.buffer.asUint8List());

      // 2. Send file name
      socket.add(nameBytes);

      // 3. Send file size (8 bytes)
      final sizeData = ByteData(8)..setInt64(0, totalBytes);
      socket.add(sizeData.buffer.asUint8List());

      await socket.flush();

      // 4. Stream the file content
      final fileStream = file.openRead();
      int sent = 0;

      await for (final chunk in fileStream) {
        socket.add(chunk);
        sent += chunk.length;
        onProgress(sent, totalBytes);
      }

      await socket.flush();
      await socket.close();
      onDone();
    } catch (e) {
      onError(e.toString());
      socket?.destroy();
    }
  }

  String _getSavePath(String fileName) {
    if (Platform.isWindows) {
      final userProfile = Platform.environment['USERPROFILE'] ?? 'C:\\Users';
      return '$userProfile\\Downloads\\$fileName';
    } else if (Platform.isAndroid) {
      return '/storage/emulated/0/Download/$fileName';
    } else {
      final home = Platform.environment['HOME'] ?? '';
      return '$home/Downloads/$fileName';
    }
  }

  void stopServer() {
    _server?.close();
    _server = null;
  }
}