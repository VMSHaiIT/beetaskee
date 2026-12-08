import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/app_user.dart';
import '../../services/repository.dart';
import '../../theme.dart';
import '../../widgets/common.dart';
import '../common/image_view.dart';

/// Admin xem & duyệt hồ sơ Agent, xem đội ngũ Tasker của Agent.
class AgentReviewScreen extends StatelessWidget {
  final String agentId;
  const AgentReviewScreen({super.key, required this.agentId});

  Future<void> _act(BuildContext context, AppUser a, AccountStatus s,
      {bool needReason = false}) async {
    String? reason;
    if (needReason) {
      reason = await askReason(context, 'Lý do');
      if (reason == null) return;
    }
    try {
      await context.read<Repository>().setAgentStatus(a, s, reason: reason);
      if (context.mounted) showSnack(context, 'Đã cập nhật: ${statusLabel(s)}');
    } catch (e) {
      if (context.mounted) showSnack(context, '$e', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final repo = context.read<Repository>();
    return StreamBuilder<AppUser?>(
      stream: repo.watchUser(agentId),
      builder: (context, snap) {
        final a = snap.data;
        if (a == null) {
          return Scaffold(
              appBar: AppBar(), body: const Center(child: CircularProgressIndicator()));
        }
        return Scaffold(
          appBar: AppBar(title: const Text('Hồ sơ Agent')),
          body: ListView(padding: const EdgeInsets.all(16), children: [
            SectionCard(
              child: Row(children: [
                Avatar(name: a.companyName ?? a.fullName, radius: 30),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(a.companyName ?? '',
                        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 4),
                    StatusChip.account(a.status),
                    const SizedBox(height: 4),
                    Text('Mã: ${a.agentCode ?? ''}',
                        style: const TextStyle(fontWeight: FontWeight.w600)),
                  ]),
                ),
              ]),
            ),
            const SizedBox(height: 12),
            SectionCard(
              title: 'Thông tin',
              child: Column(children: [
                InfoRow(Icons.person_outline, 'Đại diện', a.fullName),
                InfoRow(Icons.phone, 'Điện thoại', a.phone),
                InfoRow(Icons.email_outlined, 'Email', a.email),
                InfoRow(Icons.receipt_outlined, 'MST', a.taxCode ?? ''),
                InfoRow(Icons.map_outlined, 'Khu vực', a.area ?? ''),
                InfoRow(Icons.home_outlined, 'Địa chỉ', a.address),
                InfoRow(Icons.badge_outlined, 'CCCD', a.idNumber),
                if ((a.rejectReason ?? '').isNotEmpty)
                  InfoRow(Icons.info_outline, 'Ghi chú', a.rejectReason!),
              ]),
            ),
            const SizedBox(height: 12),
            SectionCard(
              title: 'Giấy tờ',
              child: Row(children: [
                Expanded(child: DocThumb(label: 'CCCD trước', url: a.idFrontUrl)),
                const SizedBox(width: 8),
                Expanded(child: DocThumb(label: 'CCCD sau', url: a.idBackUrl)),
              ]),
            ),
            const SizedBox(height: 12),
            SectionCard(
              title: 'Đội ngũ Tasker',
              child: StreamBuilder<List<AppUser>>(
                stream: repo.watchTaskersOfAgent(a.uid),
                builder: (context, ts) {
                  final list = ts.data ?? [];
                  final approved = list.where((t) => t.isApproved).length;
                  return Text('$approved Tasker hoạt động / ${list.length} hồ sơ',
                      style: const TextStyle(color: AppColors.grey));
                },
              ),
            ),
          ]),
          bottomNavigationBar: SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: switch (a.status) {
                AccountStatus.pending => Row(children: [
                    Expanded(
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.red,
                            side: const BorderSide(color: AppColors.red)),
                        onPressed: () =>
                            _act(context, a, AccountStatus.rejected, needReason: true),
                        child: const Text('Từ chối'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(backgroundColor: AppColors.green),
                        onPressed: () => _act(context, a, AccountStatus.approved),
                        child: const Text('Duyệt Agent'),
                      ),
                    ),
                  ]),
                AccountStatus.approved => OutlinedButton(
                    onPressed: () =>
                        _act(context, a, AccountStatus.suspended, needReason: true),
                    child: const Text('Tạm khóa Agent'),
                  ),
                _ => ElevatedButton(
                    onPressed: () => _act(context, a, AccountStatus.approved),
                    child: const Text('Kích hoạt lại'),
                  ),
              },
            ),
          ),
        );
      },
    );
  }
}
