import 'package:flutter/material.dart';

class DeviceTile extends StatelessWidget {
  final String name;
  final String ip;

  const DeviceTile({
    super.key,
    required this.name,
    required this.ip,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ListTile(
        leading: const Icon(Icons.computer),
        title: Text(name),
        subtitle: Text(ip),
      ),
    );
  }
}