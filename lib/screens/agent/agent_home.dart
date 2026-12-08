import 'package:flutter/material.dart';

import '../common/earnings_screen.dart';
import '../common/profile_screen.dart';
import 'agent_dashboard.dart';
import 'agent_jobs_screen.dart';
import 'agent_taskers_screen.dart';

class AgentHome extends StatefulWidget {
  const AgentHome({super.key});
  @override
  State<AgentHome> createState() => _AgentHomeState();
}

class _AgentHomeState extends State<AgentHome> {
  int _tab = 0;

  void _goTo(int i) => setState(() => _tab = i);

  @override
  Widget build(BuildContext context) {
    final pages = [
      AgentDashboard(onNavigate: _goTo),
      const AgentTaskersScreen(),
      const AgentJobsScreen(),
      const EarningsScreen(),
      const ProfileScreen(),
    ];
    return Scaffold(
      body: IndexedStack(index: _tab, children: pages),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: _goTo,
        destinations: const [
          NavigationDestination(icon: Icon(Icons.dashboard_outlined), label: 'Tổng quan'),
          NavigationDestination(icon: Icon(Icons.groups_outlined), label: 'Nhân viên'),
          NavigationDestination(icon: Icon(Icons.assignment_outlined), label: 'Công việc'),
          NavigationDestination(
              icon: Icon(Icons.account_balance_wallet_outlined), label: 'Thu nhập'),
          NavigationDestination(icon: Icon(Icons.person_outline), label: 'Tài khoản'),
        ],
      ),
    );
  }
}
