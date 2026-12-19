import 'package:flutter/material.dart';

import '../widgets/focus_timer_card.dart';

/// Tab riêng cho chế độ tập trung (Pomodoro).
class FocusScreen extends StatelessWidget {
  const FocusScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Chế độ tập trung')),
      body: const SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsets.all(16),
          child: FocusTimerCard(),
        ),
      ),
    );
  }
}
