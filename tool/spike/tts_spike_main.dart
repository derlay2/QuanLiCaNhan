import 'package:flutter/material.dart';

import 'package:quan_ly_ca_nhan/services/vietnamese_tts.dart';

/// Bản thử riêng để kiểm tra TTS tiếng Việt offline, không dùng Firebase.
/// Chạy: flutter run -t tool/spike/tts_spike_main.dart
void main() {
  runApp(const MaterialApp(home: TtsSpikeScreen()));
}

class TtsSpikeScreen extends StatefulWidget {
  const TtsSpikeScreen({super.key});

  @override
  State<TtsSpikeScreen> createState() => _TtsSpikeScreenState();
}

class _TtsSpikeScreenState extends State<TtsSpikeScreen> {
  final _tts = VietnameseTts();
  final _controller = TextEditingController(
    text: 'Xin chào, hôm nay bạn có ba công việc cần hoàn thành.',
  );
  String _status = 'Nhấn "Đọc" để thử';
  bool _busy = false;

  @override
  void dispose() {
    _controller.dispose();
    _tts.dispose();
    super.dispose();
  }

  Future<void> _read() async {
    setState(() {
      _busy = true;
      _status = 'Đang đọc...';
    });
    try {
      final ok = await _tts.speak(_controller.text.trim());
      setState(() {
        _status = ok
            ? 'Đang đọc bằng giọng hệ thống'
            : 'Máy không có giọng tiếng Việt, hãy cài gói giọng Việt trong cài đặt TTS';
      });
    } catch (e) {
      setState(() => _status = 'Lỗi: $e');
    } finally {
      setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Thử TTS tiếng Việt offline')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _controller,
              maxLines: 4,
              decoration: const InputDecoration(border: OutlineInputBorder()),
            ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: _busy ? null : _read,
              child: const Text('Đọc'),
            ),
            const SizedBox(height: 12),
            Text(_status),
          ],
        ),
      ),
    );
  }
}
