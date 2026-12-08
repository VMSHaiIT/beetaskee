import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../models/app_user.dart';
import '../../models/job.dart';
import '../../services/repository.dart';
import '../../services/session.dart';
import '../../theme.dart';
import '../../widgets/common.dart';
import '../../widgets/job_card.dart';
import 'agent_job_detail_screen.dart';

class AgentDashboard extends StatelessWidget {
  final ValueChanged<int> onNavigate;
  const AgentDashboard({super.key, required this.onNavigate});

  @override
  Widget build(BuildContext context) {
    final me = context.watch<Session>().me;
    final repo = context.read<Repository>();

    return Scaffold(
      body: StreamBuilder<List<AppUser>>(
        stream: repo.watchTaskersOfAgent(me.uid),
        builder: (context, ts) => StreamBuilder<List<Job>>(
          stream: repo.watchJobsOfAgent(me.uid),
          builder: (context, js) {
            final taskers = ts.data ?? [];
            final jobs = js.data ?? [];
            final active = taskers.where((t) => t.status == AccountStatus.approved).length;
            final pending = taskers.where((t) => t.status == AccountStatus.pending).length;
            final now = DateTime.now();
            final today = jobs
                .where((j) =>
                    j.scheduledAt.year == now.year &&
                    j.scheduledAt.month == now.month &&
                    j.scheduledAt.day == now.day)
                .length;
            final open = jobs.where((j) => j.status == JobStatus.open).toList();
            final doneMonth = jobs.where((j) =>
                j.status == JobStatus.completed &&
                j.scheduledAt.month == now.month &&
                j.scheduledAt.year == now.year);
            final revenue = doneMonth.fold<num>(0, (s, j) => s + j.price);

            return ListView(padding: EdgeInsets.zero, children: [
              _Header(me: me),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  GridView.count(
                    crossAxisCount: 2,
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    mainAxisSpacing: 12,
                    crossAxisSpacing: 12,
                    childAspectRatio: 1.6,
                    children: [
                      _Stat('Tasker hoạt động', '$active', Icons.groups, AppColors.green,
                          () => onNavigate(1)),
                      _Stat('Hồ sơ chờ duyệt', '$pending', Icons.pending_actions,
                          AppColors.primary, () => onNavigate(1)),
                      _Stat('Việc hôm nay', '$today', Icons.today, AppColors.blue,
                          () => onNavigate(2)),
                      _Stat('Doanh số tháng', money(revenue), Icons.trending_up,
                          Colors.purple, () => onNavigate(3)),
                    ],
                  ),
                  const SizedBox(height: 20),
                  Row(children: [
                    const Text('Việc chưa có Tasker',
                        style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                    const Spacer(),
                    TextButton(onPressed: () => onNavigate(2), child: const Text('Xem tất cả')),
                  ]),
                  if (open.isEmpty)
                    const EmptyView(
                        icon: Icons.check_circle_outline, text: 'Tất cả công việc đã có người nhận'),
                  ...open.take(5).map((j) => Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: JobCard(
                          job: j,
                          onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                  builder: (_) => AgentJobDetailScreen(jobId: j.id))),
                        ),
                      )),
                ]),
              ),
            ]);
          },
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  final AppUser me;
  const _Header({required this.me});

  @override
  Widget build(BuildContext context) => Container(
        padding: EdgeInsets.fromLTRB(16, MediaQuery.of(context).padding.top + 16, 16, 20),
        decoration: const BoxDecoration(
          gradient: LinearGradient(colors: [AppColors.primary, AppColors.primaryDark]),
          borderRadius: BorderRadius.vertical(bottom: Radius.circular(24)),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Xin chào, ${me.fullName}',
              style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800)),
          Text(me.companyName ?? '', style: const TextStyle(color: Colors.white70)),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
                color: Colors.white, borderRadius: BorderRadius.circular(14)),
            child: Row(children: [
              const Icon(Icons.qr_code_2, size: 36, color: AppColors.primary),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('Mã tuyển dụng Tasker',
                      style: TextStyle(fontSize: 12, color: AppColors.grey)),
                  Text(me.agentCode ?? '',
                      style: const TextStyle(
                          fontSize: 20, fontWeight: FontWeight.w800, letterSpacing: 2)),
                ]),
              ),
              IconButton(
                tooltip: 'Sao chép',
                icon: const Icon(Icons.copy, color: AppColors.primary),
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: me.agentCode ?? ''));
                  showSnack(context, 'Đã sao chép mã Agent');
                },
              ),
            ]),
          ),
        ]),
      );
}

class _Stat extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;
  const _Stat(this.label, this.value, this.icon, this.color, this.onTap);

  @override
  Widget build(BuildContext context) => Card(
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Icon(icon, color: color),
                  FittedBox(
                    child: Text(value,
                        style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                  ),
                  Text(label, style: const TextStyle(fontSize: 12, color: AppColors.grey)),
                ]),
          ),
        ),
      );
}
