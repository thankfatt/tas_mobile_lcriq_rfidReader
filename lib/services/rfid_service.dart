import 'dart:async';

import 'package:flutter/services.dart';

import '../models/app_settings.dart';

/// Cầu nối Dart <-> Kotlin (RfidManager) bằng MethodChannel + EventChannel.
class RfidService {
  static const _methods = MethodChannel('rfid/methods');
  static const _events = EventChannel('rfid/events');

  /// Luồng sự kiện: {type: 'tag'|'status'|'log', ...}
  Stream<Map<String, dynamic>> get events => _events
      .receiveBroadcastStream()
      .map((e) => Map<String, dynamic>.from(e as Map));

  Future<Map<String, dynamic>> connect(AppSettings s) async {
    final res = await _methods.invokeMethod<Map<dynamic, dynamic>>('connect', {
      'mode': s.readerMode,
      'namePrefix': s.readerNamePrefix,
      'host': s.readerHost,
      'port': s.readerPort,
      'protocol': s.readerProtocol,
      'password': s.readerPassword,
      'powerPercent': s.powerPercent,
    });
    return Map<String, dynamic>.from(res ?? {});
  }

  Future<void> startInventory() => _methods.invokeMethod<void>('startInventory');

  Future<void> stopInventory() => _methods.invokeMethod<void>('stopInventory');

  Future<void> setPower(int percent) =>
      _methods.invokeMethod<void>('setPower', {'percent': percent});

  Future<void> disconnect() => _methods.invokeMethod<void>('disconnect');
}
