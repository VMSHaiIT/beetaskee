import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/app_user.dart';
import '../../services/auth_service.dart';
import '../../theme.dart';
import '../../widgets/common.dart';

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
            const SizedBox(height: 24),
            const _EmailVerificationCard(),
            const SizedBox(height: 24),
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

/// Nhắc xác thực email và cho phép gửi lại email xác thực.
class _EmailVerificationCard extends StatefulWidget {
  const _EmailVerificationCard();
  @override
  State<_EmailVerificationCard> createState() => _EmailVerificationCardState();
}

class _EmailVerificationCardState extends State<_EmailVerificationCard> {
  bool _busy = false;
  late bool _verified = context.read<AuthService>().currentUser?.emailVerified ?? false;

  Future<void> _resend() async {
    setState(() => _busy = true);
    try {
      await context.read<AuthService>().sendVerificationEmail();
      if (mounted) showSnack(context, 'Đã gửi lại email xác thực, hãy kiểm tra hộp thư (cả mục Spam)');
    } catch (e) {
      if (mounted) showSnack(context, authErrorText(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _check() async {
    final ok = await context.read<AuthService>().reloadEmailVerified();
    if (!mounted) return;
    setState(() => _verified = ok);
    if (!ok) showSnack(context, 'Email chưa được xác thực', error: true);
  }

  @override
  Widget build(BuildContext context) {
    final email = context.read<AuthService>().currentUser?.email ?? '';
    if (_verified) {
      return Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        const Icon(Icons.verified, color: AppColors.green, size: 18),
        const SizedBox(width: 6),
        Flexible(child: Text('Email $email đã được xác thực',
            style: const TextStyle(color: AppColors.green))),
      ]);
    }
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.primary.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(children: [
        const Row(children: [
          Icon(Icons.mark_email_unread_outlined, color: AppColors.primaryDark),
          SizedBox(width: 8),
          Text('Xác thực email', style: TextStyle(fontWeight: FontWeight.w700)),
        ]),
        const SizedBox(height: 6),
        Text('Chúng tôi đã gửi link xác thực tới $email. '
            'Mở email và bấm vào link để xác thực tài khoản.',
            style: const TextStyle(fontSize: 13)),
        const SizedBox(height: 8),
        Row(children: [
          TextButton(
            onPressed: _busy ? null : _resend,
            child: const Text('Gửi lại email'),
          ),
          const Spacer(),
          TextButton(onPressed: _check, child: const Text('Tôi đã xác thực')),
        ]),
      ]),
    );
  }
}
