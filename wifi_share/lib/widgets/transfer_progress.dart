import 'package:flutter/material.dart';

class TransferProgress extends StatelessWidget {
  final double progress;

  const TransferProgress({
    super.key,
    required this.progress,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        LinearProgressIndicator(
          value: progress,
        ),
        const SizedBox(height: 10),
        Text(
          "${(progress * 100).toStringAsFixed(0)}%",
        ),
      ],
    );
  }
}