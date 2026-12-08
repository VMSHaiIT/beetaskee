import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/app_user.dart';
import '../../models/job.dart';
import '../../services/repository.dart';
import '../../services/session.dart';
import '../../theme.dart';
import '../../widgets/common.dart';
import 'tasker_detail_screen.dart';

/// Danh sách nhân viên (Tasker) đã đăng ký dưới Agent.
class AgentTaskersScreen extends StatefulWidget {
  const AgentTaskersScreen({super.key});
  @override
  State<AgentTaskersScreen> createState() => _AgentTaskersScreenState();
}

class _AgentTaskersScreenState extends State<AgentTaskersScreen> {
  String _query = '';

  static const _tabs = [
    (AccountStatus.pending, 'Chờ duyệt'),
    (AccountStatus.approved, 'Hoạt động'),
    (AccountStatus.suspended, 'Tạm khóa'),
    (AccountStatus.rejected, 'Từ chối'),
  ];

  @override
  Widget build(BuildContext context) {
    final me = context.watch<Session>().me;
    final repo = context.read<Repository>();
    return DefaultTabController(
      length: _tabs.length,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Nhân viên của tôi'),
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(110),
            child: Column(children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: TextField(
                  onChanged: (v) => setState(() => _query = v.toLowerCase()),
                  decoration: const InputDecoration(
                    hintText: 'Tìm theo tên, SĐT',
                    prefixIcon: Icon(Icons.search),
                    isDense: true,
                  ),
                ),
              ),
              TabBar(
                isScrollable: true,
                tabAlignment: TabAlignment.start,
                labelColor: AppColors.primary,
                indicatorColor: AppColors.primary,
                tabs: _tabs.map((t) => Tab(text: t.$2)).toList(),
              ),
            ]),
          ),
        ),
        body: StreamBuilder<List<AppUser>>(
          stream: repo.watchTaskersOfAgent(me.uid),
          builder: (context, snap) {
            if (snap.hasError) {
              return EmptyView(icon: Icons.error_outline, text: '${snap.error}');
            }
            if (!snap.hasData) return const Center(child: CircularProgressIndicator());
            final all = snap.data!
                .where((t) =>
                    _query.isEmpty ||
                    t.fullName.toLowerCase().contains(_query) ||
                    t.phone.contains(_query))
                .toList();
            return TabBarView(
              children: _tabs.map((t) {
                final list = all.where((u) => u.status == t.$1).toList();
                if (list.isEmpty) {
                  return EmptyView(icon: Icons.group_off_outlined, text: 'Không có Tasker');
                }
                return ListView.separated(
                  padding: const EdgeInsets.all(16),
                  itemCount: list.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (_, i) => _TaskerTile(tasker: list[i]),
                );
              }).toList(),
            );
          },
        ),
      ),
    );
  }
}

class _TaskerTile extends StatelessWidget {
  final AppUser tasker;
  const _TaskerTile({required this.tasker});

  @override
  Widget build(BuildContext context) => Card(
        child: ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          leading: Avatar(url: tasker.avatarUrl, name: tasker.fullName, radius: 24),
          title: Text(tasker.fullName, style: const TextStyle(fontWeight: FontWeight.w700)),
          subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(tasker.phone),
            const SizedBox(height: 4),
            Text(
              tasker.services.map(serviceName).join(', '),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12),
            ),
          ]),
          trailing: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                StatusChip.account(tasker.status),
                if (tasker.status == AccountStatus.approved) ...[
                  const SizedBox(height: 4),
                  Text('★ ${tasker.rating.toStringAsFixed(1)} · ${tasker.completedJobs} việc',
                      style: const TextStyle(fontSize: 11)),
                ],
              ]),
          onTap: () => Navigator.push(context,
              MaterialPageRoute(builder: (_) => TaskerDetailScreen(taskerId: tasker.uid))),
        ),
      );
}
