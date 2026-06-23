import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'tcp_transfer_service.dart';
import 'database_helper.dart';
import '../models/transfer_history_model.dart';
import 'network_service.dart';

class BackgroundTransferManager {
  static final BackgroundTransferManager _instance = BackgroundTransferManager._internal();
  factory BackgroundTransferManager() => _instance;
  BackgroundTransferManager._internal();

  final TcpTransferService _tcpService = TcpTransferService();
  final List<PendingTransfer> _pending = [];
  Timer? _retryTimer;
  bool _isProcessing = false;

  // Stream controller to notify UI of progress updates
  final StreamController<TransferProgressUpdate> _progressController =
      StreamController<TransferProgressUpdate>.broadcast();

  Stream<TransferProgressUpdate> get progressStream => _progressController.stream;

  List<PendingTransfer> get pendingTransfers => List.unmodifiable(_pending);

  void startMonitoring() {
    _retryTimer ??= Timer.periodic(const Duration(seconds: 5), (_) => _processPending());
  }

  void stopMonitoring() {
    _retryTimer?.cancel();
    _retryTimer = null;
  }

  Future<void> addTransfer(String ip, String filePath) async {
    final fileName = filePath.split('\\').last.split('/').last;
    
    // Avoid duplicate queue entries
    if (_pending.any((t) => t.ip == ip && t.filePath == filePath)) return;

    int? dbId;
    try {
      final localIp = await NetworkService().getLocalIp();
      final fileSize = await File(filePath).length();
      dbId = await DatabaseHelper().insertRecord(
        TransferHistory(
          fileName: fileName,
          fileSize: fileSize,
          senderIp: localIp,
          receiverIp: ip,
          timestamp: DateTime.now().toString(),
          direction: "Sent",
          status: "Failed", // Default status, updated to Completed on success
        ),
      );
    } catch (e) {
      debugPrint("Failed to insert initial db record: $e");
    }

    _pending.add(PendingTransfer(
      ip: ip,
      filePath: filePath,
      fileName: fileName,
      dbId: dbId,
    ));
    
    // Trigger immediate check and start periodic monitoring
    _processPending();
    startMonitoring();
  }

  void removeTransfer(String ip, String filePath) {
    _pending.removeWhere((t) => t.ip == ip && t.filePath == filePath);
    if (_pending.isEmpty) {
      stopMonitoring();
    }
  }

  Future<void> _processPending() async {
    if (_isProcessing || _pending.isEmpty) return;
    _isProcessing = true;

    final transfer = _pending.first;
    
    try {
      debugPrint("Attempting background resume for ${transfer.fileName} to ${transfer.ip}");
      _progressController.add(TransferProgressUpdate(
        ip: transfer.ip,
        filePath: transfer.filePath,
        progress: 0,
        status: TransferStatus.connecting,
      ));

      await _tcpService.sendFile(
        ip: transfer.ip,
        filePath: transfer.filePath,
        onProgress: (sent, total) {
          final ratio = total == 0 ? 0.0 : sent / total;
          _progressController.add(TransferProgressUpdate(
            ip: transfer.ip,
            filePath: transfer.filePath,
            progress: ratio,
            status: TransferStatus.sending,
          ));
        },
        onDone: () async {
          debugPrint("Background resume successful for ${transfer.fileName}");
          
          if (transfer.dbId != null) {
            try {
              await DatabaseHelper().updateRecordStatusById(transfer.dbId!, "Completed");
            } catch (e) {
              debugPrint("Failed to update db record on success: $e");
            }
          }

          _progressController.add(TransferProgressUpdate(
            ip: transfer.ip,
            filePath: transfer.filePath,
            progress: 1.0,
            status: TransferStatus.completed,
          ));

          removeTransfer(transfer.ip, transfer.filePath);
          _isProcessing = false;
          
          // Trigger next queue item if available
          Future.delayed(const Duration(milliseconds: 500), _processPending);
        },
        onError: (err) async {
          debugPrint("Background resume attempt failed: $err");
          
          transfer.retryCount += 1;

          _progressController.add(TransferProgressUpdate(
            ip: transfer.ip,
            filePath: transfer.filePath,
            progress: 0.0,
            status: TransferStatus.failed,
            error: err,
          ));
          
          if (transfer.retryCount >= 3) {
            debugPrint("Removing transfer ${transfer.fileName} from queue after 3 failed attempts.");
            removeTransfer(transfer.ip, transfer.filePath);
          } else {
            // Rotate the failing transfer to the back of the queue
            if (_pending.isNotEmpty && _pending.first == transfer) {
              _pending.removeAt(0);
              _pending.add(transfer);
            }
          }

          _isProcessing = false;

          // Trigger next queue item after a small delay
          Future.delayed(const Duration(milliseconds: 500), _processPending);
        },
      );
    } catch (e) {
      debugPrint("Background resume error: $e");
      _isProcessing = false;
    }
  }
}

class PendingTransfer {
  final String ip;
  final String filePath;
  final String fileName;
  final int? dbId;
  int retryCount;

  PendingTransfer({
    required this.ip,
    required this.filePath,
    required this.fileName,
    this.dbId,
    this.retryCount = 0,
  });
}

enum TransferStatus { connecting, sending, completed, failed }

class TransferProgressUpdate {
  final String ip;
  final String filePath;
  final double progress;
  final TransferStatus status;
  final String? error;

  TransferProgressUpdate({
    required this.ip,
    required this.filePath,
    required this.progress,
    required this.status,
    this.error,
  });
}
