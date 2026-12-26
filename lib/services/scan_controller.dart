import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';

import '../models/app_settings.dart';
import '../models/tag_read.dart';
import 'api_client.dart';
import 'rfid_service.dart';
import 'settings_store.dart';

enum ConnState { disconnected, connecting, connected }

enum ScanMode { driver, operator }

/// Trạng thái toàn app: kết nối reader, danh sách thẻ, gửi API.
class ScanController extends ChangeNotifier {
  final RfidService _rfid = RfidService();
  final ApiClient _api = ApiClient();
  final SettingsStore _store = SettingsStore();

  AppSettings settings = AppSettings();
  ConnState conn = ConnState.disconnected;
  String connInfo = '';
  String readerName = '';
  bool scanning = false;
  ScanMode scanMode = ScanMode.driver;
  String? error;

  final List<TagRead> reads = [];
  TagRead? last;
  int totalReads = 0;
  int sentOk = 0;
  int sentFail = 0;

  final Map<String, TagRead> _recent = {};
  StreamSubscription<Map<String, dynamic>>? _sub;

  Future<void> init() async {
    settings = await _store.load();
    _sub = _rfid.events.listen(
      _onEvent,
      onError: (Object e) {
        error = e.toString();
        notifyListeners();
      },
    );
    notifyListeners();
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  // ------------------------------------------------------------ settings

  Future<void> saveSettings(AppSettings s) async {
    final powerChanged = s.powerPercent != settings.powerPercent;
    settings = s;
    await _store.save(s);
    if (powerChanged && conn == ConnState.connected) {
      try {
        await _rfid.setPower(s.powerPercent);
      } on PlatformException catch (e) {
        error = e.message;
      }
    }
    notifyListeners();
  }

  /// Gửi 1 bản tin thử (có "test": true) để kiểm tra đường truyền tới app bên ngoài.
  Future<SendResult> sendTest() {
    return _api.send({
      'epc': 'TEST',
      'rssi': 0,
      'antenna': 0,
      'timestamp': DateTime.now().toIso8601String(),
      'deviceId': settings.deviceId,
      'test': true,
    }, settings);
  }

  // ------------------------------------------------------------ reader

  Future<void> connect() async {
    if (conn != ConnState.disconnected) return;
    error = null;
    conn = ConnState.connecting;
    notifyListeners();

    if (settings.readerMode == 'handheld') {
      // Android 12+ cần quyền Bluetooth lúc chạy; từ chối thì vẫn thử (USB/serial không cần).
      await [
        Permission.bluetoothConnect,
        Permission.bluetoothScan,
        Permission.locationWhenInUse,
      ].request();
    }

    try {
      final info = await _rfid.connect(settings);
      final model = (info['model'] ?? '').toString();
      final host = (info['host'] ?? '').toString();
      readerName = host.isNotEmpty ? host : model;
      connInfo = [model, host].where((e) => e.isNotEmpty).join(' • ');
      conn = ConnState.connected;
    } on PlatformException catch (e) {
      error = e.message ?? e.code;
      conn = ConnState.disconnected;
    } catch (e) {
      error = e.toString();
      conn = ConnState.disconnected;
    }
    notifyListeners();
  }

  Future<void> disconnect() async {
    try {
      await _rfid.disconnect();
    } catch (_) {}
    conn = ConnState.disconnected;
    scanning = false;
    connInfo = '';
    notifyListeners();
  }

  Future<void> startScan() async {
    error = null;
    try {
      await _rfid.startInventory();
      scanning = true;
    } on PlatformException catch (e) {
      error = e.message ?? e.code;
    }
    notifyListeners();
  }

  void setScanMode(ScanMode mode) {
    if (scanMode == mode) return;
    scanMode = mode;
    notifyListeners();
  }

  Future<void> stopScan() async {
    try {
      await _rfid.stopInventory();
    } on PlatformException catch (e) {
      error = e.message ?? e.code;
    }
    scanning = false;
    notifyListeners();
  }

  // ------------------------------------------------------------ events

  void _onEvent(Map<String, dynamic> ev) {
    switch (ev['type']) {
      case 'tag':
        _onTag(ev);
        break;
      case 'status':
        final state = ev['state'];
        if (state == 'scanning') scanning = true;
        if (state == 'stopped') scanning = false;
        if (state == 'disconnected') {
          scanning = false;
          conn = ConnState.disconnected;
          connInfo = '';
        }
        if (state == 'connected') conn = ConnState.connected;
        notifyListeners();
        break;
      case 'log':
        error = ev['message']?.toString();
        notifyListeners();
        break;
    }
  }

  void _onTag(Map<String, dynamic> ev) {
    final epc = (ev['epc'] as String?)?.trim() ?? '';
    if (epc.isEmpty) return;
    final now = DateTime.now();
    final rssi = (ev['rssi'] as num?)?.toInt() ?? 0;
    final antenna = (ev['antenna'] as num?)?.toInt() ?? 0;
    final isOperator = scanMode == ScanMode.operator;
    final dedupeKey = '$epc:${isOperator ? 'operator' : 'driver'}';
    totalReads++;

    final existing = _recent[dedupeKey];
    if (existing != null &&
        now.difference(existing.lastSeen).inSeconds < settings.dedupeSec) {
      // Thẻ vẫn đang nằm trong vùng đọc: chỉ cập nhật, không gửi lại.
      existing.count++;
      existing.lastSeen = now;
      existing.rssi = rssi;
      last = existing;
      notifyListeners();
      return;
    }

    final tag = TagRead(
      epc: epc,
      rssi: rssi,
      antenna: antenna,
      firstSeen: now,
      isOperator: isOperator,
    );
    _recent[dedupeKey] = tag;
    reads.insert(0, tag);
    if (reads.length > 300) {
      final removed = reads.removeLast();
      _recent.removeWhere((_, value) => identical(value, removed));
    }
    last = tag;
    notifyListeners();

    if (settings.autoSend) {
      send(tag);
    }
  }

  // ------------------------------------------------------------ API

  Future<void> send(TagRead tag) async {
    if (tag.status == SendStatus.sending) return;
    tag.status = SendStatus.sending;
    tag.message = null;
    notifyListeners();

    final res = await _api.send(
      tag.toPayload(deviceId: settings.deviceId, readerName: readerName),
      settings,
    );
    if (res.ok) {
      tag.status = SendStatus.sent;
      sentOk++;
      final data = res.data;
      if (data != null) {
        final operator = data['operator'];
        if (operator is Map && operator['full_name'] is String) {
          tag.operatorName = operator['full_name'] as String;
        }
        final setup = data['setup'];
        if (setup is Map) {
          final product = setup['product_id'];
          if (product is Map) {
            tag.productId = (product['value'] as num?)?.toInt();
            tag.fieldValue = (product['field_value'] as num?)?.toInt();
          }
          final preset = setup['preset'];
          if (preset is Map) {
            tag.presetValue = preset['value'] ?? preset['preset'];
          }
        }
      }
    } else {
      tag.status = SendStatus.failed;
      sentFail++;
    }
    tag.message = res.message;
    notifyListeners();
  }

  void clear() {
    reads.clear();
    _recent.clear();
    last = null;
    totalReads = 0;
    sentOk = 0;
    sentFail = 0;
    notifyListeners();
  }
}
