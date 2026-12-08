import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/job.dart';
import '../../services/repository.dart';
import '../../services/session.dart';
import '../../theme.dart';
import '../../widgets/common.dart';
import '../../widgets/job_card.dart';
import '../common/earnings_screen.dart';
import '../common/profile_screen.dart';
import 'tasker_job_detail_screen.dart';

class TaskerHome extends StatefulWidget {
  const TaskerHome({super.key});
  @override
  State<TaskerHome> createState() => _TaskerHomeState();
}

class _TaskerHomeState extends State<TaskerHome> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) => Scaffold(
        body: IndexedStack(index: _tab, children: const [
          _NewJobsTab(),
          _MyJobsTab(),
          EarningsScreen(),
          ProfileScreen(),
        ]),
        bottomNavigationBar: NavigationBar(
          selectedIndex: _tab,
          onDestinationSelected: (i) => setState(() => _tab = i),
          destinations: const [
            NavigationDestination(icon: Icon(Icons.work_outline), label: 'Việc mới'),
            NavigationDestination(icon: Icon(Icons.event_note_outlined), label: 'Lịch làm'),
            NavigationDestination(
                icon: Icon(Icons.account_balance_wallet_outlined), label: 'Thu nhập'),
            NavigationDestination(icon: Icon(Icons.person_outline), label: 'Tài khoản'),
          ],
        ),
      );
}

void _openJob(BuildContext context, Job j) => Navigator.push(
    context, MaterialPageRoute(builder: (_) => TaskerJobDetailScreen(jobId: j.id)));

/// Việc mới do Agent đăng – Tasker nhận theo kiểu "ai nhanh tay hơn".
class _NewJobsTab extends StatelessWidget {
  const _NewJobsTab();

  @override
  Widget build(BuildContext context) {
    final me = context.watch<Session>().me;
    return Scaffold(
      appBar: AppBar(title: const Text('Việc mới')),
      body: StreamBuilder<List<Job>>(
        stream: context.read<Repository>().watchOpenJobs(me.agentId ?? ''),
        builder: (context, snap) {
          if (snap.hasError) return EmptyView(icon: Icons.error_outline, text: '${snap.error}');
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          // Ưu tiên việc thuộc dịch vụ Tasker đã đăng ký
          final jobs = snap.data!
              .where((j) => !j.scheduledAt.isBefore(DateTime.now().subtract(const Duration(hours: 1))))
              .toList()
            ..sort((a, b) {
              final ma = me.services.contains(a.service) ? 0 : 1;
              final mb = me.services.contains(b.service) ? 0 : 1;
              return ma != mb ? ma - mb : a.scheduledAt.compareTo(b.scheduledAt);
            });
          if (jobs.isEmpty) {
            return const EmptyView(
                icon: Icons.work_off_outlined,
                text: 'Chưa có việc mới.\nBạn sẽ thấy việc ngay khi Agent đăng.');
          }
          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: jobs.length,
            separatorBuilder: (_, __) => const SizedBox(height: 10),
            itemBuilder: (_, i) => JobCard(job: jobs[i], onTap: () => _openJob(context, jobs[i])),
          );
        },
      ),
    );
  }
}

/// Lịch làm việc của Tasker: Sắp tới / Đã xong.
class _MyJobsTab extends StatelessWidget {
  const _MyJobsTab();

  @override
  Widget build(BuildContext context) {
    final me = context.watch<Session>().me;
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Lịch làm việc'),
          bottom: const TabBar(
            labelColor: AppColors.primary,
            indicatorColor: AppColors.primary,
            tabs: [Tab(text: 'Sắp tới'), Tab(text: 'Lịch sử')],
          ),
        ),
        body: StreamBuilder<List<Job>>(
          stream: context.read<Repository>().watchJobsOfTasker(me.uid),
          builder: (context, snap) {
            if (snap.hasError) return EmptyView(icon: Icons.error_outline, text: '${snap.error}');
            if (!snap.hasData) return const Center(child: CircularProgressIndicator());
            final upcoming = snap.data!
                .where((j) => j.status == JobStatus.assigned || j.status == JobStatus.inProgress)
                .toList()
              ..sort((a, b) => a.scheduledAt.compareTo(b.scheduledAt));
            final history = snap.data!
                .where((j) => j.status == JobStatus.completed || j.status == JobStatus.cancelled)
                .toList();
            Widget list(List<Job> jobs, String empty) => jobs.isEmpty
                ? EmptyView(icon: Icons.event_busy, text: empty)
                : ListView.separated(
                    padding: const EdgeInsets.all(16),
                    itemCount: jobs.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (_, i) => JobCard(
                        job: jobs[i], showTasker: false, onTap: () => _openJob(context, jobs[i])),
                  );
            return TabBarView(children: [
              list(upcoming, 'Chưa có lịch làm việc'),
              list(history, 'Chưa có lịch sử'),
            ]);
          },
        ),
      ),
    );
  }
}
