import 'dart:convert';

/// Toàn bộ cấu hình của app, lưu dạng JSON trong SharedPreferences.
class AppSettings {
  // --- Reader ---
  /// 'handheld' (reader cầm tay / sled: Bluetooth, USB, serial) hoặc 'network' (reader cố định qua IP)
  String readerMode;
  String readerNamePrefix; // lọc tên reader Bluetooth, để trống = lấy reader đầu tiên
  String readerHost;
  int readerPort; // 0 = mặc định theo giao thức (LLRP 5084, ZIOTC 443)
  String readerProtocol; // 'LLRP' | 'ZIOTC'
  String readerPassword; // chỉ dùng cho ZIOTC
  int powerPercent; // 0..100

  // --- API nhận dữ liệu ---
  String apiHost;
  int apiPort;
  String apiPath;
  bool useHttps;
  String apiKey; // gửi trong header X-API-Key, để trống = không gửi
  int timeoutSec;

  // --- Hành vi ---
  bool autoSend;
  int dedupeSec; // bỏ qua cùng 1 thẻ nếu đọc lại trong N giây
  String deviceId;

  AppSettings({
    this.readerMode = 'handheld',
    this.readerNamePrefix = '',
    this.readerHost = '',
    this.readerPort = 0,
    this.readerProtocol = 'LLRP',
    this.readerPassword = '',
    this.powerPercent = 100,
    this.apiHost = '192.168.1.100',
    this.apiPort = 8000,
    this.apiPath = '/api/rfid/scan',
    this.useHttps = false,
    this.apiKey = '',
    this.timeoutSec = 5,
    this.autoSend = true,
    this.dedupeSec = 3,
    this.deviceId = 'android-rfid-01',
  });

  String get apiUrlPreview {
    final scheme = useHttps ? 'https' : 'http';
    final path = apiPath.startsWith('/') ? apiPath : '/$apiPath';
    return '$scheme://$apiHost:$apiPort$path';
  }

  Map<String, dynamic> toMap() => {
        'readerMode': readerMode,
        'readerNamePrefix': readerNamePrefix,
        'readerHost': readerHost,
        'readerPort': readerPort,
        'readerProtocol': readerProtocol,
        'readerPassword': readerPassword,
        'powerPercent': powerPercent,
        'apiHost': apiHost,
        'apiPort': apiPort,
        'apiPath': apiPath,
        'useHttps': useHttps,
        'apiKey': apiKey,
        'timeoutSec': timeoutSec,
        'autoSend': autoSend,
        'dedupeSec': dedupeSec,
        'deviceId': deviceId,
      };

  factory AppSettings.fromMap(Map<String, dynamic> m) {
    final d = AppSettings();
    return AppSettings(
      readerMode: m['readerMode'] as String? ?? d.readerMode,
      readerNamePrefix: m['readerNamePrefix'] as String? ?? d.readerNamePrefix,
      readerHost: m['readerHost'] as String? ?? d.readerHost,
      readerPort: (m['readerPort'] as num?)?.toInt() ?? d.readerPort,
      readerProtocol: m['readerProtocol'] as String? ?? d.readerProtocol,
      readerPassword: m['readerPassword'] as String? ?? d.readerPassword,
      powerPercent: (m['powerPercent'] as num?)?.toInt() ?? d.powerPercent,
      apiHost: m['apiHost'] as String? ?? d.apiHost,
      apiPort: (m['apiPort'] as num?)?.toInt() ?? d.apiPort,
      apiPath: m['apiPath'] as String? ?? d.apiPath,
      useHttps: m['useHttps'] as bool? ?? d.useHttps,
      apiKey: m['apiKey'] as String? ?? d.apiKey,
      timeoutSec: (m['timeoutSec'] as num?)?.toInt() ?? d.timeoutSec,
      autoSend: m['autoSend'] as bool? ?? d.autoSend,
      dedupeSec: (m['dedupeSec'] as num?)?.toInt() ?? d.dedupeSec,
      deviceId: m['deviceId'] as String? ?? d.deviceId,
    );
  }

  AppSettings copy() => AppSettings.fromMap(toMap());

  String toJson() => jsonEncode(toMap());

  factory AppSettings.fromJson(String s) =>
      AppSettings.fromMap(jsonDecode(s) as Map<String, dynamic>);
}
