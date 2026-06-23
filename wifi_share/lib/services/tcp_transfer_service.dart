import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:path_provider/path_provider.dart';

class TcpTransferService {
  static const int port = 9999;
  ServerSocket? _server;

  Future<void> startServer({
    required void Function(String senderIp, String fileName, int totalBytes) onStart,
    required void Function(int receivedBytes) onProgress,
    required void Function(String savedPath) onDone,
    required void Function(String error) onError,
  }) async {
    try {
      _server = await ServerSocket.bind(InternetAddress.anyIPv4, port);
      print("TCP Server running on port $port");

      _server!.listen((Socket client) {
        final senderIp = client.remoteAddress.address;
        final buffer = <int>[];
        int nameLen = -1;
        int totalBytes = -1;
        String fileName = '';
        bool headerParsed = false;
        IOSink? fileSink;
        int received = 0;

        late StreamSubscription<Uint8List> subscription;

        subscription = client.listen((chunk) async {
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
                // Pause incoming data chunks while performing asynchronous initialization
                subscription.pause();

                fileName = utf8.decode(buffer.sublist(4, 4 + nameLen));
                totalBytes = ByteData.sublistView(
                  Uint8List.fromList(
                    buffer.sublist(4 + nameLen, 12 + nameLen),
                  ),
                ).getInt64(0);
                headerParsed = true;

                onStart(senderIp, fileName, totalBytes);

                final remainingBytes = buffer.sublist(12 + nameLen);
                final savePath = await _getSavePath(fileName);
                final saveFile = File(savePath);

                int currentFileOffset = 0;
                if (await saveFile.exists()) {
                  currentFileOffset = await saveFile.length();
                  if (currentFileOffset > totalBytes) {
                    await saveFile.delete();
                    currentFileOffset = 0;
                  }
                }

                // Send the offset response back to the client (8 bytes, Int64)
                final offsetResponse = ByteData(8)..setInt64(0, currentFileOffset);
                client.add(offsetResponse.buffer.asUint8List());
                await client.flush();

                if (currentFileOffset == totalBytes) {
                  // File already fully received
                  client.close();
                  onDone(savePath);
                  return;
                }

                if (!await saveFile.parent.exists()) {
                  await saveFile.parent.create(recursive: true);
                }
                
                // Open in append mode if we have a partial file, otherwise write mode
                fileSink = saveFile.openWrite(
                  mode: currentFileOffset > 0 ? FileMode.append : FileMode.write,
                );
                
                received = currentFileOffset;

                if (remainingBytes.isNotEmpty) {
                  fileSink!.add(remainingBytes);
                  received += remainingBytes.length;
                  onProgress(received);
                }

                // Resume receiving data chunks
                subscription.resume();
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
              final savePath = await _getSavePath(fileName);
              if (received < totalBytes) {
                onError("Connection closed prematurely ($received of $totalBytes bytes received)");
              } else {
                onDone(savePath);
              }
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

      // Read offset handshake back from receiver (8 bytes)
      int startOffset = 0;
      final completer = Completer<int>();
      final offsetBytes = <int>[];
      StreamSubscription<Uint8List>? subscription;

      subscription = socket.listen(
        (chunk) {
          offsetBytes.addAll(chunk);
          if (offsetBytes.length >= 8) {
            try {
              final offset = ByteData.sublistView(
                Uint8List.fromList(offsetBytes.sublist(0, 8)),
              ).getInt64(0);
              completer.complete(offset);
            } catch (e) {
              completer.completeError(e);
            }
            subscription?.cancel();
          }
        },
        onError: (err) {
          if (!completer.isCompleted) completer.completeError(err);
        },
        onDone: () {
          if (!completer.isCompleted) {
            completer.completeError(Exception("Receiver closed connection before sending offset"));
          }
        },
        cancelOnError: true,
      );

      try {
        startOffset = await completer.future.timeout(const Duration(seconds: 10));
      } catch (e) {
        socket.destroy();
        rethrow;
      }

      if (startOffset >= totalBytes) {
        // Already fully received!
        socket.close();
        onDone();
        return;
      }

      // Stream the file content starting from startOffset
      final fileStream = file.openRead(startOffset);
      int sent = startOffset;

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

  Future<String> _getSavePath(String fileName) async {
    if (Platform.isWindows) {
      final userProfile = Platform.environment['USERPROFILE'] ?? 'C:\\Users';
      return '$userProfile\\Downloads\\$fileName';
    } else if (Platform.isAndroid) {
      try {
        final extDir = await getExternalStorageDirectory();
        if (extDir != null) {
          String path = extDir.path.replaceAll('/Android/data/', '/Android/media/');
          if (path.endsWith('/files')) {
            path = path.substring(0, path.length - 6);
          }
          final dir = Directory(path);
          if (!await dir.exists()) {
            await dir.create(recursive: true);
          }
          return '$path/$fileName';
        }
      } catch (_) {}
      return '/storage/emulated/0/Download/$fileName';
    } else {
      final home = Platform.environment['HOME'] ?? '';
      return '$home/Downloads/$fileName';
    }
  }

  Future<void> stopServer() async {
    final server = _server;
    _server = null;
    if (server != null) {
      await server.close();
    }
  }
}