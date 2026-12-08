import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/app_user.dart';
import '../../services/auth_service.dart';
import '../../theme.dart';

/// Hiển thị khi hồ sơ chưa được duyệt / bị từ chối / bị khóa.
class AccountStatusScreen extends StatelessWidget {
  final AppUser? user;
  const AccountStatusScreen({super.key, required this.user});

  @override
  Widget build(BuildContext context) {
    final u = user;
    final (IconData icon, Color color, String title, String body) = switch (u?.status) {
      null => (
          Icons.hourglass_empty,
          AppColors.grey,
          'Đang tạo hồ sơ…',
          'Nếu màn hình này hiển thị lâu, hồ sơ có thể chưa được lưu. Hãy đăng xuất và đăng ký lại.'
        ),
      AccountStatus.pending => (
          Icons.schedule,
          AppColors.primary,
          'Hồ sơ đang chờ duyệt',
          u!.role == UserRole.agent
              ? 'bTaskee sẽ xét duyệt hồ sơ Agent của bạn trong 1–3 ngày làm việc.'
              : 'Agent "${u.agentName ?? ''}" sẽ xét duyệt hồ sơ và liên hệ bạn để training.'
        ),
      AccountStatus.rejected => (
          Icons.cancel_outlined,
          AppColors.red,
          'Hồ sơ bị từ chối',
          'Lý do: ${u!.rejectReason ?? 'không có'}'
        ),
      AccountStatus.suspended => (
          Icons.block,
          AppColors.grey,
          'Tài khoản tạm khóa',
          'Lý do: ${u!.rejectReason ?? 'liên hệ Agent / bTaskee để biết thêm'}'
        ),
      AccountStatus.approved => (Icons.check_circle, AppColors.green, 'Đã duyệt', ''),
    };

    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(icon, size: 90, color: color),
            const SizedBox(height: 20),
            Text(title,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
            const SizedBox(height: 10),
            Text(body, textAlign: TextAlign.center, style: const TextStyle(color: AppColors.grey)),
            if (u?.role == UserRole.agent && u?.agentCode != null) ...[
              const SizedBox(height: 20),
              Text('Mã Agent của bạn: ${u!.agentCode}',
                  style: const TextStyle(fontWeight: FontWeight.w700)),
              const Text('(dùng được sau khi được duyệt)',
                  style: TextStyle(fontSize: 12, color: AppColors.grey)),
            ],
            const SizedBox(height: 32),
            OutlinedButton(
              onPressed: () => context.read<AuthService>().signOut(),
              child: const Text('Đăng xuất'),
            ),
          ]),
        ),
      ),
    );
  }
}
