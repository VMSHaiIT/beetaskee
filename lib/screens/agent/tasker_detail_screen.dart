import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/app_user.dart';
import '../../models/job.dart';
import '../../services/repository.dart';
import '../../services/session.dart';
import '../../theme.dart';
import '../../widgets/common.dart';
import '../../widgets/job_card.dart';
import '../common/image_view.dart';

/// Agent xem hồ sơ Tasker: duyệt / từ chối / khóa / mở khóa.
class TaskerDetailScreen extends StatelessWidget {
  final String taskerId;
  const TaskerDetailScreen({super.key, required this.taskerId});

  Future<void> _act(BuildContext context, AccountStatus status, {bool needReason = false}) async {
    String? reason;
    if (needReason) {
      reason = await askReason(
          context, status == AccountStatus.rejected ? 'Lý do từ chối' : 'Lý do tạm khóa');
      if (reason == null) return;
    }
    try {
      await context.read<Repository>().setTaskerStatus(taskerId, status, reason: reason);
      if (context.mounted) showSnack(context, 'Đã cập nhật: ${statusLabel(status)}');
    } catch (e) {
      if (context.mounted) showSnack(context, '$e', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final repo = context.read<Repository>();
    final agentId = context.read<Session>().user?.uid ?? '';
    return StreamBuilder<AppUser?>(
      stream: repo.watchUser(taskerId),
      builder: (context, snap) {
        final t = snap.data;
        if (t == null) {
          return Scaffold(
              appBar: AppBar(),
              body: const Center(child: CircularProgressIndicator()));
        }
        return Scaffold(
          appBar: AppBar(title: const Text('Hồ sơ Tasker')),
          body: ListView(padding: const EdgeInsets.all(16), children: [
            SectionCard(
              child: Row(children: [
                Avatar(url: t.avatarUrl, name: t.fullName, radius: 32),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(t.fullName,
                        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 4),
                    StatusChip.account(t.status),
                    const SizedBox(height: 6),
                    Text('★ ${t.rating.toStringAsFixed(1)}  ·  ${t.completedJobs} việc hoàn thành',
                        style: const TextStyle(color: AppColors.grey)),
                  ]),
                ),
              ]),
            ),
            const SizedBox(height: 12),
            SectionCard(
              title: 'Thông tin cá nhân',
              child: Column(children: [
                InfoRow(Icons.phone, 'Điện thoại', t.phone),
                InfoRow(Icons.email_outlined, 'Email', t.email),
                InfoRow(Icons.badge_outlined, 'CCCD', t.idNumber),
                InfoRow(Icons.home_outlined, 'Địa chỉ', t.address),
                InfoRow(Icons.calendar_today, 'Ngày đăng ký',
                    t.createdAt == null ? '' : dateOnly(t.createdAt!)),
                if (t.rejectReason != null && t.rejectReason!.isNotEmpty)
                  InfoRow(Icons.info_outline, 'Ghi chú', t.rejectReason!),
              ]),
            ),
            const SizedBox(height: 12),
            SectionCard(
              title: 'Dịch vụ đăng ký',
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: t.services
                    .map((s) => Chip(
                          label: Text(serviceName(s)),
                          backgroundColor: AppColors.primary.withValues(alpha: 0.1),
                          side: BorderSide.none,
                        ))
                    .toList(),
              ),
            ),
            const SizedBox(height: 12),
            SectionCard(
              title: 'Giấy tờ',
              child: Row(children: [
                for (final (label, url) in [
                  ('Chân dung', t.avatarUrl),
                  ('CCCD trước', t.idFrontUrl),
                  ('CCCD sau', t.idBackUrl),
                ])
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: DocThumb(label: label, url: url),
                    ),
                  ),
              ]),
            ),
            const SizedBox(height: 12),
            if (t.status == AccountStatus.approved)
              SectionCard(
                title: 'Lịch sử công việc',
                child: StreamBuilder<List<Job>>(
                  stream: repo.watchJobsOfTaskerForAgent(agentId, t.uid),
                  builder: (context, js) {
                    final jobs = js.data ?? [];
                    if (jobs.isEmpty) {
                      return const Text('Chưa có công việc',
                          style: TextStyle(color: AppColors.grey));
                    }
                    return Column(
                      children: jobs
                          .take(10)
                          .map((j) => Padding(
                                padding: const EdgeInsets.only(bottom: 8),
                                child: JobCard(job: j, showTasker: false),
                              ))
                          .toList(),
                    );
                  },
                ),
              ),
            const SizedBox(height: 90),
          ]),
          bottomNavigationBar: SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: switch (t.status) {
                AccountStatus.pending => Row(children: [
                    Expanded(
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.red,
                            side: const BorderSide(color: AppColors.red)),
                        onPressed: () =>
                            _act(context, AccountStatus.rejected, needReason: true),
                        child: const Text('Từ chối'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(backgroundColor: AppColors.green),
                        onPressed: () => _act(context, AccountStatus.approved),
                        child: const Text('Duyệt hồ sơ'),
                      ),
                    ),
                  ]),
                AccountStatus.approved => OutlinedButton(
                    onPressed: () => _act(context, AccountStatus.suspended, needReason: true),
                    child: const Text('Tạm khóa Tasker'),
                  ),
                AccountStatus.suspended || AccountStatus.rejected => ElevatedButton(
                    onPressed: () => _act(context, AccountStatus.approved),
                    child: Text(t.status == AccountStatus.suspended
                        ? 'Mở khóa Tasker'
                        : 'Duyệt lại hồ sơ'),
                  ),
              },
            ),
          ),
        );
      },
    );
  }
}
