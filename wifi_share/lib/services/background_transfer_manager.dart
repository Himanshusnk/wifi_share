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

  void addTransfer(String ip, String filePath) {
    final fileName = filePath.split('\\').last.split('/').last;
    
    // Avoid duplicate queue entries
    if (_pending.any((t) => t.ip == ip && t.filePath == filePath)) return;

    _pending.add(PendingTransfer(ip: ip, filePath: filePath, fileName: fileName));
    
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
          
          try {
            final localIp = await NetworkService().getLocalIp();
            
            // Check if there was an existing failed record to update
            await DatabaseHelper().updateRecordStatus(
              transfer.fileName,
              localIp,
              transfer.ip,
              "Completed",
            );
            
            // If no record was updated (e.g. first try succeeded in bg), insert a new completed record
            // Actually, inserting record is fine since updateRecordStatus only updates 'Failed' status.
            final list = await DatabaseHelper().getHistory();
            final alreadyLogged = list.any((h) => 
              h.fileName == transfer.fileName && 
              h.senderIp == localIp && 
              h.receiverIp == transfer.ip && 
              h.status == "Completed"
            );

            if (!alreadyLogged) {
              final fileSize = await File(transfer.filePath).length();
              await DatabaseHelper().insertRecord(
                TransferHistory(
                  fileName: transfer.fileName,
                  fileSize: fileSize,
                  senderIp: localIp,
                  receiverIp: transfer.ip,
                  timestamp: DateTime.now().toString(),
                  direction: "Sent",
                  status: "Completed",
                ),
              );
            }
          } catch (e) {
            debugPrint("Failed to update db record on success: $e");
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
          
          try {
            final localIp = await NetworkService().getLocalIp();
            final list = await DatabaseHelper().getHistory();
            final alreadyLogged = list.any((h) => 
              h.fileName == transfer.fileName && 
              h.senderIp == localIp && 
              h.receiverIp == transfer.ip
            );

            if (!alreadyLogged) {
              final fileSize = await File(transfer.filePath).length();
              await DatabaseHelper().insertRecord(
                TransferHistory(
                  fileName: transfer.fileName,
                  fileSize: fileSize,
                  senderIp: localIp,
                  receiverIp: transfer.ip,
                  timestamp: DateTime.now().toString(),
                  direction: "Sent",
                  status: "Failed",
                ),
              );
            }
          } catch (_) {}

          _progressController.add(TransferProgressUpdate(
            ip: transfer.ip,
            filePath: transfer.filePath,
            progress: 0.0,
            status: TransferStatus.failed,
            error: err,
          ));
          
          _isProcessing = false;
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

  PendingTransfer({
    required this.ip,
    required this.filePath,
    required this.fileName,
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
