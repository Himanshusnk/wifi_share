class TransferHistory {
  final int? id;
  final String fileName;
  final int fileSize;
  final String senderIp;
  final String receiverIp;
  final String timestamp;
  final String direction; // "Sent" or "Received"
  final String status; // "Completed" or "Failed"

  TransferHistory({
    this.id,
    required this.fileName,
    required this.fileSize,
    required this.senderIp,
    required this.receiverIp,
    required this.timestamp,
    required this.direction,
    required this.status,
  });

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'fileName': fileName,
      'fileSize': fileSize,
      'senderIp': senderIp,
      'receiverIp': receiverIp,
      'timestamp': timestamp,
      'direction': direction,
      'status': status,
    };
  }

  factory TransferHistory.fromMap(Map<String, dynamic> map) {
    return TransferHistory(
      id: map['id'] as int?,
      fileName: map['fileName'] as String,
      fileSize: map['fileSize'] as int,
      senderIp: map['senderIp'] as String,
      receiverIp: map['receiverIp'] as String,
      timestamp: map['timestamp'] as String,
      direction: map['direction'] as String,
      status: map['status'] as String,
    );
  }
}
