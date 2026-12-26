enum SendStatus { pending, sending, sent, failed }

/// Một thẻ đã đọc (đã gộp các lần đọc trùng trong cửa sổ chống trùng).
class TagRead {
  final String epc;
  int rssi;
  int antenna;
  final DateTime firstSeen;
  DateTime lastSeen;
  int count;
  final bool isOperator;
  SendStatus status;
  String? message;
  String? operatorName;
  int? productId;
  int? fieldValue;
  dynamic presetValue;

  TagRead({
    required this.epc,
    required this.rssi,
    required this.antenna,
    required this.firstSeen,
    this.isOperator = false,
  }) : lastSeen = firstSeen,
       count = 1,
       status = SendStatus.pending;

  Map<String, dynamic> toPayload({
    required String deviceId,
    String? readerName,
  }) => {
    'epc': epc,
    'rssi': rssi,
    'antenna': antenna,
    'timestamp': firstSeen.toIso8601String(),
    'deviceId': deviceId,
    if (readerName != null && readerName.isNotEmpty) 'reader': readerName,
    'isOperator': isOperator,
  };
}
