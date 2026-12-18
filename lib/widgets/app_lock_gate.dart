import 'package:flutter/material.dart';

import '../services/app_lock_service.dart';
import '../services/settings_service.dart';

/// Phủ màn hình khóa lên ứng dụng khi người dùng bật "Khóa ứng dụng".
/// Chỉ hoạt động khi tính năng được bật; mặc định không khóa.
class AppLockGate extends StatefulWidget {
  const AppLockGate({required this.child, super.key});

  final Widget? child;

  @override
  State<AppLockGate> createState() => _AppLockGateState();
}

class _AppLockGateState extends State<AppLockGate> with WidgetsBindingObserver {
  late bool _locked = SettingsService.appLockEnabled;
  bool _authenticating = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (_locked) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _unlock());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      if (_locked) {
        _unlock();
      }
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      // Phủ màn hình ngay khi rời app, để ảnh xem trước trong danh sách app
      // không lộ dữ liệu.
      if (SettingsService.appLockEnabled && !_locked) {
        setState(() => _locked = true);
      }
    }
  }

  Future<void> _unlock() async {
    if (_authenticating || !_locked) {
      return;
    }
    _authenticating = true;
    try {
      final ok = await AppLockService.authenticate('Mở khóa Quản lý cá nhân');
      if (ok && mounted) {
        setState(() => _locked = false);
      }
    } finally {
      _authenticating = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        widget.child ?? const SizedBox.shrink(),
        if (_locked)
          Positioned.fill(
            child: Material(
              color: const Color(0xFFF5F7F8),
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.lock_outline_rounded, size: 64),
                    const SizedBox(height: 16),
                    const Text(
                      'Ứng dụng đang khóa',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 24),
                    FilledButton.icon(
                      onPressed: _unlock,
                      icon: const Icon(Icons.fingerprint_rounded),
                      label: const Text('Mở khóa'),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}
