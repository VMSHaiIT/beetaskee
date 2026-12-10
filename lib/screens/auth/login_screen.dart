import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/job.dart';
import '../../services/auth_service.dart';
import '../../services/repository.dart';
import '../../theme.dart';
import '../../widgets/common.dart';
import 'agent_register_screen.dart';
import 'tasker_register_screen.dart';
import 'urgent_jobs_screen.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _email = TextEditingController();
  final _pass = TextEditingController();
  bool _busy = false;
  bool _obscure = true;
  late final Stream<List<PublicJob>> _publicJobs =
      context.read<Repository>().watchPublicJobs();

  @override
  void dispose() {
    _email.dispose();
    _pass.dispose();
    super.dispose();
  }

  Future<void> _openUrgentJobs() async {
    final action = await Navigator.push<UrgentJobsAction>(
        context, MaterialPageRoute(builder: (_) => const UrgentJobsScreen()));
    if (!mounted || action == null) return;
    if (action == UrgentJobsAction.register) {
      _openRegister();
    } else {
      showSnack(context, 'Đăng nhập để nhận việc và xem chi tiết');
    }
  }

  Future<void> _login() async {
    if (_email.text.isEmpty || _pass.text.isEmpty) {
      showSnack(context, 'Nhập email và mật khẩu', error: true);
      return;
    }
    setState(() => _busy = true);
    try {
      await context.read<AuthService>().signIn(_email.text, _pass.text);
    } catch (e) {
      if (mounted) showSnack(context, authErrorText(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _forgot() async {
    if (_email.text.isEmpty) {
      showSnack(context, 'Nhập email để nhận link đặt lại mật khẩu', error: true);
      return;
    }
    try {
      await context.read<AuthService>().resetPassword(_email.text);
      if (mounted) showSnack(context, 'Đã gửi email đặt lại mật khẩu');
    } catch (e) {
      if (mounted) showSnack(context, authErrorText(e), error: true);
    }
  }

  void _openRegister() {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (_) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Text('Bạn muốn đăng ký với vai trò?',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
            const SizedBox(height: 16),
            _RoleTile(
              icon: Icons.store_mall_directory_outlined,
              title: 'Đối tác Agent',
              subtitle: 'Đại lý tuyển dụng & quản lý đội ngũ Tasker, nhận hoa hồng',
              onTap: () {
                Navigator.pop(context);
                Navigator.push(context,
                    MaterialPageRoute(builder: (_) => const AgentRegisterScreen()));
              },
            ),
            const SizedBox(height: 12),
            _RoleTile(
              icon: Icons.cleaning_services_outlined,
              title: 'Cộng tác viên Tasker',
              subtitle: 'Đăng ký làm việc dưới một Agent bằng mã giới thiệu',
              onTap: () {
                Navigator.pop(context);
                Navigator.push(context,
                    MaterialPageRoute(builder: (_) => const TaskerRegisterScreen()));
              },
            ),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.white,
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              const SizedBox(height: 40),
              Container(
                width: 84,
                height: 84,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                    color: AppColors.primary, borderRadius: BorderRadius.circular(24)),
                child: const Text('bT',
                    style: TextStyle(
                        color: Colors.white, fontSize: 34, fontWeight: FontWeight.w800)),
              ),
              const SizedBox(height: 24),
              const Text('Chào mừng đối tác!',
                  style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
              const SizedBox(height: 6),
              const Text('Đăng nhập dành cho Agent và Tasker',
                  style: TextStyle(color: AppColors.grey)),
              const SizedBox(height: 32),
              TextField(
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(
                    labelText: 'Email', prefixIcon: Icon(Icons.email_outlined)),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _pass,
                obscureText: _obscure,
                decoration: InputDecoration(
                  labelText: 'Mật khẩu',
                  prefixIcon: const Icon(Icons.lock_outline),
                  suffixIcon: IconButton(
                    icon: Icon(_obscure ? Icons.visibility_off : Icons.visibility),
                    onPressed: () => setState(() => _obscure = !_obscure),
                  ),
                ),
              ),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(onPressed: _forgot, child: const Text('Quên mật khẩu?')),
              ),
              const SizedBox(height: 8),
              ElevatedButton(
                onPressed: _busy ? null : _login,
                child: _busy
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : const Text('ĐĂNG NHẬP'),
              ),
              const SizedBox(height: 14),
              OutlinedButton(onPressed: _openRegister, child: const Text('ĐĂNG KÝ ĐỐI TÁC')),
              const SizedBox(height: 24),
              StreamBuilder<List<PublicJob>>(
                stream: _publicJobs,
                builder: (_, snap) {
                  final jobs = snap.data ?? const <PublicJob>[];
                  final now = DateTime.now();
                  final upcoming = jobs.where((j) => j.scheduledAt.isAfter(now)).toList();
                  final hot = upcoming
                      .where((j) => urgencyOf(j.scheduledAt, now).index <= Urgency.urgent.index)
                      .length;
                  return _UrgentJobsBanner(
                    total: snap.hasData ? upcoming.length : null,
                    hot: hot,
                    onTap: _openUrgentJobs,
                  );
                },
              ),
            ],
          ),
        ),
      );
}

class _RoleTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  const _RoleTile(
      {required this.icon, required this.title, required this.subtitle, required this.onTap});

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            border: Border.all(color: const Color(0xFFEAEAEA)),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(children: [
            CircleAvatar(
              radius: 24,
              backgroundColor: AppColors.primary.withValues(alpha: 0.12),
              child: Icon(icon, color: AppColors.primary),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 2),
                Text(subtitle, style: const TextStyle(fontSize: 12, color: AppColors.grey)),
              ]),
            ),
            const Icon(Icons.chevron_right),
          ]),
        ),
      );
}

/// Nút nổi bật trên màn đăng nhập: xem các việc đang cần người gấp.
class _UrgentJobsBanner extends StatelessWidget {
  final int? total;
  final int hot;
  final VoidCallback onTap;
  const _UrgentJobsBanner({required this.total, required this.hot, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final subtitle = switch (total) {
      null => 'Đang tải việc mới…',
      0 => 'Xem các việc mới nhất ngay khi được đăng',
      _ when hot > 0 => '$hot việc cần người trong 6 giờ tới · $total việc đang mở',
      _ => '$total việc đang tìm Tasker',
    };
    return Material(
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: Ink(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [AppColors.primary, AppColors.primaryDark],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
            child: Row(children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(12)),
                child: const Icon(Icons.local_fire_department, color: Colors.white),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('Việc đang cần gấp',
                      style: TextStyle(
                          color: Colors.white, fontWeight: FontWeight.w800, fontSize: 16)),
                  const SizedBox(height: 2),
                  Text(subtitle,
                      style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.9), fontSize: 12.5)),
                ]),
              ),
              if (hot > 0)
                Container(
                  margin: const EdgeInsets.only(right: 4),
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                  decoration: BoxDecoration(
                      color: Colors.white, borderRadius: BorderRadius.circular(20)),
                  child: Text('$hot',
                      style: const TextStyle(
                          color: AppColors.red, fontWeight: FontWeight.w800, fontSize: 13)),
                ),
              const Icon(Icons.chevron_right, color: Colors.white),
            ]),
          ),
        ),
      ),
    );
  }
}
