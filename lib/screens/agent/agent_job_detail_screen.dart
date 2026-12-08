import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/app_user.dart';
import '../../models/job.dart';
import '../../services/repository.dart';
import '../../services/session.dart';
import '../../theme.dart';
import '../../widgets/common.dart';

/// Agent xem chi tiết việc: giao việc cho Tasker, gỡ Tasker, hủy việc.
class AgentJobDetailScreen extends StatelessWidget {
  final String jobId;
  const AgentJobDetailScreen({super.key, required this.jobId});

  Future<void> _assign(BuildContext context, Job job) async {
    final repo = context.read<Repository>();
    final agentId = context.read<Session>().user?.uid;
    if (agentId == null) return;
    final tasker = await showModalBottomSheet<AppUser>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.7,
        builder: (ctx, scroll) => StreamBuilder<List<AppUser>>(
          stream: repo.watchTaskersOfAgent(agentId, status: AccountStatus.approved),
          builder: (ctx, snap) {
            final list = (snap.data ?? [])
              ..sort((a, b) {
                // Ưu tiên Tasker có đăng ký đúng dịch vụ
                final sa = a.services.contains(job.service) ? 0 : 1;
                final sb = b.services.contains(job.service) ? 0 : 1;
                return sa != sb ? sa - sb : b.rating.compareTo(a.rating);
              });
            return ListView(controller: scroll, padding: const EdgeInsets.all(16), children: [
              const Text('Chọn Tasker',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
              const SizedBox(height: 12),
              if (!snap.hasData) const Center(child: CircularProgressIndicator()),
              if (snap.hasData && list.isEmpty)
                const EmptyView(icon: Icons.group_off, text: 'Chưa có Tasker hoạt động'),
              ...list.map((t) {
                final match = t.services.contains(job.service);
                return ListTile(
                  leading: Avatar(url: t.avatarUrl, name: t.fullName),
                  title: Text(t.fullName),
                  subtitle: Text('★ ${t.rating.toStringAsFixed(1)} · ${t.completedJobs} việc'
                      '${match ? '' : ' · chưa đăng ký dịch vụ này'}'),
                  trailing: match
                      ? const Icon(Icons.check_circle, color: AppColors.green)
                      : const Icon(Icons.warning_amber, color: AppColors.primary),
                  onTap: () => Navigator.pop(ctx, t),
                );
              }),
            ]);
          },
        ),
      ),
    );
    if (tasker == null || !context.mounted) return;
    try {
      await repo.assignJob(job.id, tasker);
      if (context.mounted) showSnack(context, 'Đã giao việc cho ${tasker.fullName}');
    } catch (e) {
      if (context.mounted) showSnack(context, '$e', error: true);
    }
  }

  Future<void> _run(BuildContext context, String question, Future<void> Function() fn) async {
    if (!await confirm(context, question)) return;
    try {
      await fn();
    } catch (e) {
      if (context.mounted) showSnack(context, '$e', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final repo = context.read<Repository>();
    return StreamBuilder<Job?>(
      stream: repo.watchJob(jobId),
      builder: (context, snap) {
        final job = snap.data;
        if (job == null) {
          return Scaffold(
              appBar: AppBar(), body: const Center(child: CircularProgressIndicator()));
        }
        final canEdit = job.status == JobStatus.open || job.status == JobStatus.assigned;
        return Scaffold(
          appBar: AppBar(title: Text(serviceName(job.service))),
          body: ListView(padding: const EdgeInsets.all(16), children: [
            SectionCard(
              child: Row(children: [
                StatusChip.job(job.status),
                const Spacer(),
                Text(money(job.price),
                    style: const TextStyle(
                        fontSize: 20, fontWeight: FontWeight.w800, color: AppColors.primary)),
              ]),
            ),
            const SizedBox(height: 12),
            SectionCard(
              title: 'Thông tin công việc',
              child: Column(children: [
                InfoRow(Icons.access_time, 'Bắt đầu', dateTime(job.scheduledAt)),
                InfoRow(Icons.timelapse, 'Thời lượng', '${job.durationHours} giờ'),
                InfoRow(Icons.location_on_outlined, 'Địa chỉ', job.address),
                InfoRow(Icons.sticky_note_2_outlined, 'Ghi chú', job.note),
              ]),
            ),
            const SizedBox(height: 12),
            SectionCard(
              title: 'Khách hàng',
              child: Column(children: [
                InfoRow(Icons.person_outline, 'Họ tên', job.customerName),
                InfoRow(Icons.phone, 'Điện thoại', job.customerPhone),
              ]),
            ),
            const SizedBox(height: 12),
            SectionCard(
              title: 'Tasker',
              child: job.taskerName == null
                  ? const Text('Chưa có Tasker nhận việc',
                      style: TextStyle(color: AppColors.grey))
                  : InfoRow(Icons.badge_outlined, 'Người làm', job.taskerName!),
            ),
          ]),
          bottomNavigationBar: !canEdit
              ? null
              : SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                    child: Row(children: [
                      Expanded(
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(
                              foregroundColor: AppColors.red,
                              side: const BorderSide(color: AppColors.red)),
                          onPressed: () => _run(
                              context, 'Hủy công việc này?', () => repo.cancelJob(job.id)),
                          child: const Text('Hủy việc'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: job.status == JobStatus.open
                            ? ElevatedButton(
                                onPressed: () => _assign(context, job),
                                child: const Text('Giao việc'))
                            : OutlinedButton(
                                onPressed: () => _run(context, 'Gỡ Tasker khỏi việc này?',
                                    () => repo.unassignJob(job.id)),
                                child: const Text('Đổi Tasker')),
                      ),
                    ]),
                  ),
                ),
        );
      },
    );
  }
}
