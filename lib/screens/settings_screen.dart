import 'package:flutter/material.dart';

import '../models/app_settings.dart';
import '../services/scan_controller.dart';

class SettingsScreen extends StatefulWidget {
  final ScanController controller;
  const SettingsScreen({super.key, required this.controller});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late AppSettings s;
  late final TextEditingController _readerName;
  late final TextEditingController _readerHost;
  late final TextEditingController _readerPort;
  late final TextEditingController _readerPass;
  late final TextEditingController _apiHost;
  late final TextEditingController _apiPort;
  late final TextEditingController _apiPath;
  late final TextEditingController _apiKey;
  late final TextEditingController _timeout;
  late final TextEditingController _dedupe;
  late final TextEditingController _deviceId;
  String? _testResult;
  bool _testing = false;

  @override
  void initState() {
    super.initState();
    s = widget.controller.settings.copy();
    _readerName = TextEditingController(text: s.readerNamePrefix);
    _readerHost = TextEditingController(text: s.readerHost);
    _readerPort = TextEditingController(text: s.readerPort == 0 ? '' : '${s.readerPort}');
    _readerPass = TextEditingController(text: s.readerPassword);
    _apiHost = TextEditingController(text: s.apiHost);
    _apiPort = TextEditingController(text: '${s.apiPort}');
    _apiPath = TextEditingController(text: s.apiPath);
    _apiKey = TextEditingController(text: s.apiKey);
    _timeout = TextEditingController(text: '${s.timeoutSec}');
    _dedupe = TextEditingController(text: '${s.dedupeSec}');
    _deviceId = TextEditingController(text: s.deviceId);
  }

  @override
  void dispose() {
    for (final c in [
      _readerName, _readerHost, _readerPort, _readerPass, _apiHost,
      _apiPort, _apiPath, _apiKey, _timeout, _dedupe, _deviceId,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  /// Đọc các ô nhập vào đối tượng cài đặt.
  AppSettings _collect() {
    final r = s.copy();
    r.readerNamePrefix = _readerName.text.trim();
    r.readerHost = _readerHost.text.trim();
    r.readerPort = int.tryParse(_readerPort.text.trim()) ?? 0;
    r.readerPassword = _readerPass.text;
    r.apiHost = _apiHost.text.trim();
    r.apiPort = int.tryParse(_apiPort.text.trim()) ?? 80;
    r.apiPath = _apiPath.text.trim().isEmpty ? '/' : _apiPath.text.trim();
    r.apiKey = _apiKey.text.trim();
    r.timeoutSec = (int.tryParse(_timeout.text.trim()) ?? 5).clamp(1, 60);
    r.dedupeSec = (int.tryParse(_dedupe.text.trim()) ?? 3).clamp(0, 3600);
    r.deviceId = _deviceId.text.trim().isEmpty ? 'android-rfid-01' : _deviceId.text.trim();
    return r;
  }

  Future<void> _save() async {
    await widget.controller.saveSettings(_collect());
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Đã lưu. Kết nối lại reader để áp dụng thay đổi về reader.')),
    );
    Navigator.of(context).pop();
  }

  Future<void> _test() async {
    setState(() {
      _testing = true;
      _testResult = null;
    });
    // Lưu tạm để gửi thử bằng cấu hình đang nhập.
    await widget.controller.saveSettings(_collect());
    final res = await widget.controller.sendTest();
    if (!mounted) return;
    setState(() {
      _testing = false;
      _testResult = res.ok ? '✓ Gửi thành công (${res.message})' : '✗ Lỗi: ${res.message}';
    });
  }

  @override
  Widget build(BuildContext context) {
    final network = s.readerMode == 'network';
    return Scaffold(
      appBar: AppBar(
        title: const Text('Cài đặt'),
        actions: [TextButton(onPressed: _save, child: const Text('Lưu'))],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _h('Reader RFID'),
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'handheld', label: Text('Cầm tay / sled'), icon: Icon(Icons.bluetooth)),
              ButtonSegment(value: 'network', label: Text('Reader mạng (IP)'), icon: Icon(Icons.router)),
            ],
            selected: {s.readerMode},
            onSelectionChanged: (v) => setState(() => s.readerMode = v.first),
          ),
          const SizedBox(height: 12),
          if (!network)
            _field(_readerName, 'Tên reader Bluetooth bắt đầu bằng (tùy chọn)', hint: 'RFD40, RFD8500...')
          else ...[
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'LLRP', label: Text('LLRP (5084)')),
                ButtonSegment(value: 'ZIOTC', label: Text('ZIOTC (443)')),
              ],
              selected: {s.readerProtocol},
              onSelectionChanged: (v) => setState(() => s.readerProtocol = v.first),
            ),
            const SizedBox(height: 12),
            _field(_readerHost, 'IP / hostname reader', hint: '192.168.1.50'),
            _field(_readerPort, 'Cổng (để trống = mặc định)', number: true),
            if (s.readerProtocol == 'ZIOTC') _field(_readerPass, 'Mật khẩu ZIOTC', obscure: true),
          ],
          const SizedBox(height: 8),
          Text('Công suất phát: ${s.powerPercent}%'),
          Slider(
            value: s.powerPercent.toDouble(),
            min: 0,
            max: 100,
            divisions: 20,
            label: '${s.powerPercent}%',
            onChanged: (v) => setState(() => s.powerPercent = v.round()),
          ),
          const Text(
            'Đọc thẻ ở cự ly gần (thẻ định danh) nên hạ công suất để tránh đọc nhầm thẻ ở xung quanh.',
            style: TextStyle(fontSize: 12, color: Colors.grey),
          ),
          const Divider(height: 32),
          _h('API gửi dữ liệu (cùng mạng Wi-Fi)'),
          Row(children: [
            Expanded(flex: 3, child: _field(_apiHost, 'IP máy nhận', hint: '192.168.1.100')),
            const SizedBox(width: 8),
            Expanded(flex: 1, child: _field(_apiPort, 'Cổng', number: true)),
          ]),
          _field(_apiPath, 'Đường dẫn (path)', hint: '/api/rfid/scan'),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Dùng HTTPS'),
            value: s.useHttps,
            onChanged: (v) => setState(() => s.useHttps = v),
          ),
          _field(_apiKey, 'API key (header X-API-Key, tùy chọn)', obscure: true),
          Row(children: [
            Expanded(child: _field(_timeout, 'Timeout (giây)', number: true)),
            const SizedBox(width: 8),
            Expanded(child: _field(_deviceId, 'Mã thiết bị (deviceId)')),
          ]),
          Text('URL: ${_collect().apiUrlPreview}', style: const TextStyle(fontSize: 12, color: Colors.grey)),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: _testing ? null : _test,
            icon: const Icon(Icons.network_check),
            label: Text(_testing ? 'Đang gửi...' : 'Gửi thử (epc "TEST", test:true)'),
          ),
          if (_testResult != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(_testResult!,
                  style: TextStyle(color: _testResult!.startsWith('✓') ? Colors.green : Colors.red)),
            ),
          const Divider(height: 32),
          _h('Hành vi'),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Tự động gửi khi đọc được thẻ'),
            value: s.autoSend,
            onChanged: (v) => setState(() => s.autoSend = v),
          ),
          _field(_dedupe, 'Chống gửi trùng: bỏ qua cùng thẻ trong N giây', number: true),
          const SizedBox(height: 24),
          FilledButton(onPressed: _save, child: const Text('Lưu cài đặt')),
        ],
      ),
    );
  }

  Widget _h(String t) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(t, style: Theme.of(context).textTheme.titleMedium),
      );

  Widget _field(TextEditingController c, String label,
      {String? hint, bool number = false, bool obscure = false}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: TextField(
        controller: c,
        obscureText: obscure,
        keyboardType: number ? TextInputType.number : TextInputType.text,
        decoration: InputDecoration(
          labelText: label,
          hintText: hint,
          border: const OutlineInputBorder(),
          isDense: true,
        ),
      ),
    );
  }
}
