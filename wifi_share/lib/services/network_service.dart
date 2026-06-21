// lib/services/network_service.dart

import 'dart:io';

class NetworkService {
  Future<String> getLocalIp() async {
    for (var interface in await NetworkInterface.list()) {
      for (var addr in interface.addresses) {
        if (addr.type == InternetAddressType.IPv4 &&
            !addr.isLoopback) {
          return addr.address;
        }
      }
    }

    return "Unknown";
  }
}