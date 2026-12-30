import 'package:flutter/material.dart';

import 'finance_screen.dart';
import 'focus_screen.dart';
import 'home_screen.dart';

/// Khung chính với thanh điều hướng giữa Công việc, Tập trung và Chi tiêu.
class RootScreen extends StatefulWidget {
  const RootScreen({super.key});

  @override
  State<RootScreen> createState() => _RootScreenState();
}

class _RootScreenState extends State<RootScreen> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      // Giữ trạng thái từng tab (vị trí cuộn, bộ lọc...) khi chuyển qua lại.
      body: IndexedStack(
        index: _index,
        children: [
          HomeScreen(
            isActive: _index == 0,
            onOpenFinance: () => setState(() => _index = 2),
          ),
          const FocusScreen(),
          const FinanceScreen(),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (index) => setState(() => _index = index),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.checklist_rounded),
            label: 'Công việc',
          ),
          NavigationDestination(
            icon: Icon(Icons.timer_outlined),
            selectedIcon: Icon(Icons.timer_rounded),
            label: 'Tập trung',
          ),
          NavigationDestination(
            icon: Icon(Icons.account_balance_wallet_outlined),
            selectedIcon: Icon(Icons.account_balance_wallet_rounded),
            label: 'Chi tiêu',
          ),
        ],
      ),
    );
  }
}
