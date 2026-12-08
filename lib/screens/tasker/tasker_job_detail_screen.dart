import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/job.dart';
import '../../services/repository.dart';
import '../../services/session.dart';
import '../../theme.dart';
import '../../widgets/common.dart';

/// Tasker xem việc: Nhận việc → Bắt đầu → Hoàn thành.
class TaskerJobDetailScreen extends StatelessWidget {
  final String jobId;
  const TaskerJobDetailScreen({super.key, required this.jobId});

  Future<void> _do(BuildContext context, String question, Future<void> Function() fn,
      String done) async {
    if (!await confirm(context, question)) return;
    try {
      await fn();
      if (context.mounted) showSnack(context, done);
    } catch (e) {
      if (context.mounted) {
        showSnack(context, e.toString().replaceFirst('Exception: ', ''), error: true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final repo = context.read<Repository>();
    final me = context.read<Session>().user;
    return StreamBuilder<Job?>(
      stream: repo.watchJob(jobId),
      builder: (context, snap) {
        final job = snap.data;
        if (job == null || me == null) {
          return Scaffold(
            appBar: AppBar(),
            body: Center(
                child: snap.hasError
                    ? const Text('Công việc không còn khả dụng')
                    : const CircularProgressIndicator()),
          );
        }
        final mine = job.taskerId == me.uid;
        // Chỉ hiện thông tin liên hệ khách khi đã nhận việc (giống bTaskee)
        final showCustomer = mine;

        Widget? action;
        if (job.status == JobStatus.open) {
          action = ElevatedButton(
            onPressed: () => _do(context, 'Nhận công việc này?', () => repo.acceptJob(job.id, me),
                'Nhận việc thành công'),
            child: const Text('NHẬN VIỆC'),
          );
        } else if (mine && job.status == JobStatus.assigned) {
          action = ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.blue),
            onPressed: () => _do(context, 'Xác nhận đã đến nơi và bắt đầu làm?',
                () => repo.startJob(job.id), 'Đã bắt đầu công việc'),
            child: const Text('BẮT ĐẦU LÀM'),
          );
        } else if (mine && job.status == JobStatus.inProgress) {
          action = ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.green),
            onPressed: () => _do(context, 'Xác nhận hoàn thành công việc?',
                () => repo.completeJob(job.id), 'Hoàn thành! Thu nhập sẽ được cộng vào ví'),
            child: const Text('HOÀN THÀNH'),
          );
        }

        return Scaffold(
          appBar: AppBar(title: Text(serviceName(job.service))),
          body: ListView(padding: const EdgeInsets.all(16), children: [
            SectionCard(
              child: Column(children: [
                Row(children: [
                  StatusChip.job(job.status),
                  const Spacer(),
                  Text(money(job.price),
                      style: const TextStyle(
                          fontSize: 22, fontWeight: FontWeight.w800, color: AppColors.primary)),
                ]),
                const SizedBox(height: 6),
                const Align(
                  alignment: Alignment.centerRight,
                  child: Text('Giá dịch vụ (trước phí & hoa hồng)',
                      style: TextStyle(fontSize: 11, color: AppColors.grey)),
                ),
              ]),
            ),
            const SizedBox(height: 12),
            SectionCard(
              title: 'Chi tiết công việc',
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
              child: showCustomer
                  ? Column(children: [
                      InfoRow(Icons.person_outline, 'Họ tên', job.customerName),
                      InfoRow(Icons.phone, 'Điện thoại', job.customerPhone),
                    ])
                  : const Text('Thông tin liên hệ hiển thị sau khi bạn nhận việc',
                      style: TextStyle(color: AppColors.grey)),
            ),
          ]),
          bottomNavigationBar: action == null
              ? null
              : SafeArea(
                  child: Padding(padding: const EdgeInsets.fromLTRB(16, 8, 16, 12), child: action),
                ),
        );
      },
    );
  }
}
