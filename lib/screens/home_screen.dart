import 'package:flutter/material.dart';

import '../models/tag_read.dart';
import '../services/scan_controller.dart';
import 'settings_screen.dart';

class HomeScreen extends StatelessWidget {
  final ScanController controller;
  const HomeScreen({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final c = controller;
        final connected = c.conn == ConnState.connected;
        return Scaffold(
          appBar: AppBar(
            title: const Text('RFID Reader'),
            actions: [
              IconButton(
                tooltip: 'Cài đặt',
                icon: const Icon(Icons.settings),
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => SettingsScreen(controller: c),
                  ),
                ),
              ),
            ],
          ),
          body: SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                children: [
                  _StatusCard(controller: c),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: c.conn == ConnState.connecting
                              ? null
                              : (connected ? c.disconnect : c.connect),
                          icon: Icon(connected ? Icons.link_off : Icons.link),
                          label: Text(
                            c.conn == ConnState.connecting
                                ? 'Đang kết nối...'
                                : (connected
                                      ? 'Ngắt kết nối'
                                      : 'Kết nối với Reader'),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final dropdown = DropdownButtonFormField<ScanMode>(
                        initialValue: c.scanMode,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Chế độ quét',
                          border: OutlineInputBorder(),
                          isDense: true,
                          contentPadding: EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                        ),
                        items: const [
                          DropdownMenuItem(
                            value: ScanMode.driver,
                            child: Text(
                              'Tài xế vào/ra cổng',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          DropdownMenuItem(
                            value: ScanMode.operator,
                            child: Text(
                              'Nhà vận hành (Operator)',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                        onChanged: (mode) {
                          if (mode != null) c.setScanMode(mode);
                        },
                      );

                      final scanButton = FilledButton.tonalIcon(
                        style: FilledButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                        ),
                        onPressed: connected
                            ? (c.scanning ? c.stopScan : c.startScan)
                            : null,
                        icon: Icon(c.scanning ? Icons.stop : Icons.sensors),
                        label: Text(
                          c.scanning ? 'Dừng quét' : 'Bắt đầu quét',
                          overflow: TextOverflow.ellipsis,
                        ),
                      );

                      if (constraints.maxWidth < 380) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            dropdown,
                            const SizedBox(height: 8),
                            scanButton,
                          ],
                        );
                      }

                      return Row(
                        children: [
                          Expanded(child: dropdown),
                          const SizedBox(width: 8),
                          Expanded(child: scanButton),
                        ],
                      );
                    },
                  ),
                  if (c.settings.readerMode == 'handheld' && connected)
                    const Padding(
                      padding: EdgeInsets.only(top: 4),
                      child: Text(
                        'Có thể giữ cò (trigger) trên thiết bị để quét.',
                        style: TextStyle(fontSize: 12, color: Colors.grey),
                      ),
                    ),
                  const SizedBox(height: 8),
                  _LastTagCard(controller: c),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Lượt đọc: ${c.totalReads}  •  Đã gửi: ${c.sentOk}  •  Lỗi: ${c.sentFail}',
                          style: Theme.of(context).textTheme.bodySmall,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const Spacer(),
                      TextButton.icon(
                        onPressed: c.reads.isEmpty ? null : c.clear,
                        icon: const Icon(Icons.delete_outline, size: 18),
                        label: const Text('Xóa'),
                      ),
                    ],
                  ),
                  Expanded(child: _TagList(controller: c)),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _StatusCard extends StatelessWidget {
  final ScanController controller;
  const _StatusCard({required this.controller});

  @override
  Widget build(BuildContext context) {
    final c = controller;
    Color color;
    String text;
    switch (c.conn) {
      case ConnState.connected:
        color = c.scanning ? Colors.orange : Colors.green;
        text = c.scanning ? 'Đang quét' : 'Đã kết nối';
        break;
      case ConnState.connecting:
        color = Colors.amber;
        text = 'Đang kết nối...';
        break;
      case ConnState.disconnected:
        color = Colors.red;
        text = 'Chưa kết nối reader';
        break;
    }
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.circle, size: 12, color: color),
                const SizedBox(width: 8),
                Text(text, style: const TextStyle(fontWeight: FontWeight.bold)),
                const Spacer(),
                Text(
                  c.settings.readerMode == 'handheld'
                      ? 'Cầm tay/sled'
                      : 'Reader mạng',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
            if (c.connInfo.isNotEmpty)
              Text(c.connInfo, style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 4),
            Text(
              'API: ${c.settings.apiUrlPreview}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            if (c.error != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  c.error!,
                  style: const TextStyle(color: Colors.red, fontSize: 12),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _LastTagCard extends StatelessWidget {
  final ScanController controller;
  const _LastTagCard({required this.controller});

  @override
  Widget build(BuildContext context) {
    final t = controller.last;
    return Card(
      color: Theme.of(context).colorScheme.primaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: SizedBox(
          width: double.infinity,
          child: t == null
              ? const Text(
                  'Chưa có thẻ nào. Chọn chế độ quét rồi đưa thẻ lại gần reader.',
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'THẺ VỪA ĐỌC',
                      style: TextStyle(fontSize: 11, letterSpacing: 1.2),
                    ),
                    const SizedBox(height: 4),
                    SelectableText(
                      t.epc,
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                        fontFamily: 'monospace',
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'RSSI ${t.rssi}  •  Anten ${t.antenna}  •  ${_time(t.lastSeen)}  •  x${t.count}',
                    ),
                    if (t.isOperator) ...[
                      const SizedBox(height: 6),
                      Text(
                        t.operatorName == null
                            ? 'Operator'
                            : 'Operator: ${t.operatorName}',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      if (t.productId != null)
                        Text(
                          'Product: ${t.productId}  •  Field #0: ${t.fieldValue ?? t.productId! - 1}',
                        ),
                      if (t.presetValue != null)
                        Text('Preset: ${t.presetValue}'),
                    ],
                    const SizedBox(height: 6),
                    _StatusChip(tag: t),
                  ],
                ),
        ),
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  final TagRead tag;
  const _StatusChip({required this.tag});

  @override
  Widget build(BuildContext context) {
    IconData icon;
    Color color;
    String label;
    switch (tag.status) {
      case SendStatus.pending:
        icon = Icons.schedule;
        color = Colors.grey;
        label = 'Chưa gửi';
        break;
      case SendStatus.sending:
        icon = Icons.sync;
        color = Colors.blue;
        label = 'Đang gửi...';
        break;
      case SendStatus.sent:
        icon = Icons.check_circle;
        color = Colors.green;
        label = 'Đã gửi (${tag.message ?? 'OK'})';
        break;
      case SendStatus.failed:
        icon = Icons.error;
        color = Colors.red;
        label = 'Gửi lỗi: ${tag.message ?? ''}';
        break;
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 16, color: color),
        const SizedBox(width: 4),
        Flexible(
          child: Text(label, style: TextStyle(color: color, fontSize: 12)),
        ),
      ],
    );
  }
}

class _TagList extends StatelessWidget {
  final ScanController controller;
  const _TagList({required this.controller});

  @override
  Widget build(BuildContext context) {
    final reads = controller.reads;
    if (reads.isEmpty) {
      return const Center(child: Text('Danh sách trống'));
    }
    return ListView.separated(
      itemCount: reads.length,
      separatorBuilder: (context, index) => const Divider(height: 1),
      itemBuilder: (context, i) {
        final t = reads[i];
        return ListTile(
          dense: true,
          title: Text(t.epc, style: const TextStyle(fontFamily: 'monospace')),
          subtitle: Text(
            '${_time(t.firstSeen)}  •  RSSI ${t.rssi}  •  A${t.antenna}  •  x${t.count}',
          ),
          trailing: _trailing(t),
          onTap: t.status == SendStatus.failed || t.status == SendStatus.pending
              ? () => controller.send(t)
              : null,
        );
      },
    );
  }

  Widget _trailing(TagRead t) {
    switch (t.status) {
      case SendStatus.sent:
        return const Icon(Icons.check_circle, color: Colors.green);
      case SendStatus.sending:
        return const SizedBox(
          width: 20,
          height: 20,
          child: CircularProgressIndicator(strokeWidth: 2),
        );
      case SendStatus.failed:
        return const Icon(Icons.refresh, color: Colors.red);
      case SendStatus.pending:
        return const Icon(Icons.send, color: Colors.grey);
    }
  }
}

String _two(int n) => n.toString().padLeft(2, '0');

String _time(DateTime d) =>
    '${_two(d.hour)}:${_two(d.minute)}:${_two(d.second)}';
