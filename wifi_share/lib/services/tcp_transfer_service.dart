import 'dart:io';

class TcpTransferService {
  static const int port = 9999;

  Future<void> startServer() async {
    ServerSocket server =
        await ServerSocket.bind(InternetAddress.anyIPv4, port);

    print("TCP Server running on port $port");

    server.listen((Socket client) {
      print(
        "Connected from ${client.remoteAddress.address}",
      );

      client.listen((data) {
        print(
          "Received ${data.length} bytes",
        );
      });
    });
  }
}