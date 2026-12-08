import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../services/auth_service.dart';
import '../../theme.dart';
import '../../widgets/common.dart';
import 'agent_register_screen.dart';
import 'tasker_register_screen.dart';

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
