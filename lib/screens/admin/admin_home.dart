import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/app_user.dart';
import '../../services/repository.dart';
import '../../theme.dart';
import '../../widgets/common.dart';
import '../common/profile_screen.dart';
import 'agent_review_screen.dart';

/// Admin (bTaskee): duyệt Agent và cấu hình tỉ lệ phí / hoa hồng.
class AdminHome extends StatefulWidget {
  const AdminHome({super.key});
  @override
  State<AdminHome> createState() => _AdminHomeState();
}

class _AdminHomeState extends State<AdminHome> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) => Scaffold(
        body: IndexedStack(index: _tab, children: const [
          _AgentsTab(),
          _CommissionTab(),
          ProfileScreen(),
        ]),
        bottomNavigationBar: NavigationBar(
          selectedIndex: _tab,
          onDestinationSelected: (i) => setState(() => _tab = i),
          destinations: const [
            NavigationDestination(icon: Icon(Icons.storefront_outlined), label: 'Agent'),
            NavigationDestination(icon: Icon(Icons.percent), label: 'Hoa hồng'),
            NavigationDestination(icon: Icon(Icons.person_outline), label: 'Tài khoản'),
          ],
        ),
      );
}

class _AgentsTab extends StatelessWidget {
  const _AgentsTab();

  static const _tabs = [
    (AccountStatus.pending, 'Chờ duyệt'),
    (AccountStatus.approved, 'Hoạt động'),
    (AccountStatus.suspended, 'Tạm khóa'),
    (AccountStatus.rejected, 'Từ chối'),
  ];

  @override
  Widget build(BuildContext context) {
    final repo = context.read<Repository>();
    return DefaultTabController(
      length: _tabs.length,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Quản lý Agent'),
          bottom: TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            labelColor: AppColors.primary,
            indicatorColor: AppColors.primary,
            tabs: _tabs.map((t) => Tab(text: t.$2)).toList(),
          ),
        ),
        body: TabBarView(
          children: _tabs
              .map((t) => StreamBuilder<List<AppUser>>(
                    stream: repo.watchAgents(t.$1),
                    builder: (context, snap) {
                      if (snap.hasError) {
                        return EmptyView(icon: Icons.error_outline, text: '${snap.error}');
                      }
                      if (!snap.hasData) {
                        return const Center(child: CircularProgressIndicator());
                      }
                      final list = snap.data!;
                      if (list.isEmpty) {
                        return const EmptyView(
                            icon: Icons.store_mall_directory_outlined, text: 'Không có Agent');
                      }
                      return ListView.separated(
                        padding: const EdgeInsets.all(16),
                        itemCount: list.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 10),
                        itemBuilder: (_, i) {
                          final a = list[i];
                          return Card(
                            child: ListTile(
                              leading: Avatar(name: a.companyName ?? a.fullName),
                              title: Text(a.companyName ?? a.fullName,
                                  style: const TextStyle(fontWeight: FontWeight.w700)),
                              subtitle: Text('${a.fullName} · ${a.phone}\n${a.area ?? ''}'),
                              isThreeLine: true,
                              trailing: StatusChip.account(a.status),
                              onTap: () => Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                      builder: (_) => AgentReviewScreen(agentId: a.uid))),
                            ),
                          );
                        },
                      );
                    },
                  ))
              .toList(),
        ),
      ),
    );
  }
}

class _CommissionTab extends StatefulWidget {
  const _CommissionTab();
  @override
  State<_CommissionTab> createState() => _CommissionTabState();
}

class _CommissionTabState extends State<_CommissionTab> {
  double? _platform;
  double? _agent;

  @override
  Widget build(BuildContext context) {
    final repo = context.read<Repository>();
    return Scaffold(
      appBar: AppBar(title: const Text('Phí & hoa hồng')),
      body: StreamBuilder<Map<String, dynamic>>(
        stream: repo.watchCommissionSettings(),
        builder: (context, snap) {
          final d = snap.data ?? {};
          final platform = _platform ?? (d['platformRate'] ?? 0.2).toDouble();
          final agent = _agent ?? (d['agentRate'] ?? 0.1).toDouble();
          final tasker = (1 - platform - agent).clamp(0, 1);
          const sample = 300000;
          return ListView(padding: const EdgeInsets.all(16), children: [
            SectionCard(
              title: 'Phí nền tảng: ${(platform * 100).round()}%',
              child: Slider(
                value: platform,
                max: 0.5,
                divisions: 50,
                onChanged: (v) => setState(() => _platform = v),
              ),
            ),
            const SizedBox(height: 12),
            SectionCard(
              title: 'Hoa hồng Agent: ${(agent * 100).round()}%',
              child: Slider(
                value: agent,
                max: 0.5,
                divisions: 50,
                onChanged: (v) => setState(() => _agent = v),
              ),
            ),
            const SizedBox(height: 12),
            SectionCard(
              title: 'Ví dụ việc ${money(sample)}',
              child: Column(children: [
                InfoRow(Icons.business, 'Nền tảng', money(sample * platform)),
                InfoRow(Icons.storefront, 'Agent', money(sample * agent)),
                InfoRow(Icons.person, 'Tasker nhận', money(sample * tasker)),
              ]),
            ),
            const SizedBox(height: 20),
            ElevatedButton(
              onPressed: platform + agent > 1
                  ? null
                  : () async {
                      await repo.saveCommissionSettings(platform, agent);
                      if (context.mounted) showSnack(context, 'Đã lưu cấu hình');
                    },
              child: const Text('LƯU CẤU HÌNH'),
            ),
          ]);
        },
      ),
    );
  }
}
