import 'package:flutter/material.dart';
import 'screens/home_screen.dart';

void main() {
  runApp(const WifiShareApp());
}

class WifiShareApp extends StatelessWidget {
  const WifiShareApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'WiFi Share',
      home: const HomeScreen(),
    );
  }
}