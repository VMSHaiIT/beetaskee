import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../models/app_user.dart';
import '../../models/job.dart';
import '../../services/auth_service.dart';
import '../../services/repository.dart';
import '../../services/session.dart';
import '../../theme.dart';
import '../../widgets/common.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  Future<void> _editPhone(BuildContext context, AppUser me) async {
    final c = TextEditingController(text: me.phone);
    final v = await showDialog<String>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Số điện thoại'),
        content: TextField(controller: c, keyboardType: TextInputType.phone),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Hủy')),
          TextButton(
              onPressed: () => Navigator.pop(context, c.text.trim()), child: const Text('Lưu')),
        ],
      ),
    );
    if (v == null || v.isEmpty || !context.mounted) return;
    await context.read<Repository>().updateProfile(me.uid, {'phone': v});
  }

  Future<void> _changePassword(BuildContext context, AppUser me) async {
    if (!await confirm(context,
            'Gửi link đổi mật khẩu tới email ${me.email}?\nMở email và bấm vào link để đặt mật khẩu mới.') ||
        !context.mounted) {
      return;
    }
    try {
      final email = await context.read<AuthService>().sendChangePasswordEmail();
      if (context.mounted) {
        showSnack(context, 'Đã gửi link đổi mật khẩu tới $email');
      }
    } catch (e) {
      if (context.mounted) showSnack(context, authErrorText(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final me = context.watch<Session>().me;
    final roleLabel = switch (me.role) {
      UserRole.admin => 'Quản trị viên',
      UserRole.agent => 'Đối tác Agent',
      UserRole.tasker => 'Cộng tác viên Tasker',
    };
    return Scaffold(
      appBar: AppBar(title: const Text('Tài khoản')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        SectionCard(
          child: Row(children: [
            Avatar(url: me.avatarUrl, name: me.fullName, radius: 32),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(me.fullName,
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                Text(roleLabel, style: const TextStyle(color: AppColors.primary)),
                if (me.role == UserRole.tasker)
                  Text('★ ${me.rating.toStringAsFixed(1)} · ${me.completedJobs} việc',
                      style: const TextStyle(color: AppColors.grey)),
              ]),
            ),
          ]),
        ),
        const SizedBox(height: 12),
        SectionCard(
          title: 'Thông tin',
          child: Column(children: [
            InfoRow(Icons.email_outlined, 'Email', me.email),
            InkWell(
              onTap: () => _editPhone(context, me),
              child: InfoRow(Icons.phone, 'Điện thoại', me.phone),
            ),
            InfoRow(Icons.home_outlined, 'Địa chỉ', me.address),
            if (me.role == UserRole.agent) ...[
              InfoRow(Icons.store_outlined, 'Đại lý', me.companyName ?? ''),
              InfoRow(Icons.map_outlined, 'Khu vực', me.area ?? ''),
              InfoRow(Icons.receipt_outlined, 'MST', me.taxCode ?? ''),
            ],
            if (me.role == UserRole.tasker) ...[
              InfoRow(Icons.store_outlined, 'Agent', me.agentName ?? ''),
              InfoRow(Icons.cleaning_services_outlined, 'Dịch vụ',
                  me.services.map(serviceName).join(', ')),
            ],
          ]),
        ),
        if (me.role == UserRole.agent && me.agentCode != null) ...[
          const SizedBox(height: 12),
          Card(
            child: ListTile(
              leading: const Icon(Icons.qr_code_2, color: AppColors.primary),
              title: const Text('Mã tuyển dụng Tasker'),
              subtitle: Text(me.agentCode!,
                  style: const TextStyle(fontWeight: FontWeight.w800, letterSpacing: 2)),
              trailing: const Icon(Icons.copy),
              onTap: () {
                Clipboard.setData(ClipboardData(text: me.agentCode!));
                showSnack(context, 'Đã sao chép mã');
              },
            ),
          ),
        ],
        const SizedBox(height: 12),
        Card(
          child: ListTile(
            leading: const Icon(Icons.lock_reset, color: AppColors.primary),
            title: const Text('Đổi mật khẩu'),
            subtitle: const Text('Nhận link đổi mật khẩu qua email'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _changePassword(context, me),
          ),
        ),
        const SizedBox(height: 24),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.red, side: const BorderSide(color: AppColors.red)),
          icon: const Icon(Icons.logout),
          label: const Text('Đăng xuất'),
          onPressed: () async {
            if (await confirm(context, 'Đăng xuất khỏi tài khoản?') && context.mounted) {
              await context.read<AuthService>().signOut();
            }
          },
        ),
      ]),
    );
  }
}
