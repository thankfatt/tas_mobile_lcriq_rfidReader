import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/app_settings.dart';

class SendResult {
  final bool ok;
  final String message;
  final Map<String, dynamic>? data;
  const SendResult(this.ok, this.message, [this.data]);
}

/// Gửi dữ liệu thẻ tới ứng dụng bên ngoài: POST JSON.
class ApiClient {
  Uri buildUri(AppSettings s) {
    final path = s.apiPath.startsWith('/') ? s.apiPath : '/${s.apiPath}';
    return Uri(
      scheme: s.useHttps ? 'https' : 'http',
      host: s.apiHost.trim(),
      port: s.apiPort,
      path: path,
    );
  }

  Future<SendResult> send(Map<String, dynamic> payload, AppSettings s) async {
    try {
      final uri = buildUri(s);
      final headers = <String, String>{
        'Content-Type': 'application/json; charset=utf-8',
      };
      if (s.apiKey.trim().isNotEmpty) {
        headers['X-API-Key'] = s.apiKey.trim();
      }
      final resp = await http
          .post(uri, headers: headers, body: jsonEncode(payload))
          .timeout(Duration(seconds: s.timeoutSec));
      if (resp.statusCode >= 200 && resp.statusCode < 300) {
        final decoded = jsonDecode(resp.body);
        return SendResult(
          true,
          'HTTP ${resp.statusCode}',
          decoded is Map<String, dynamic> ? decoded : null,
        );
      }
      final body = resp.body.length > 120 ? resp.body.substring(0, 120) : resp.body;
      return SendResult(false, 'HTTP ${resp.statusCode} $body'.trim());
    } catch (e) {
      return SendResult(false, e.toString());
    }
  }
}
