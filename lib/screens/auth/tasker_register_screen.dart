import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/job.dart';
import '../../services/auth_service.dart';
import '../../theme.dart';
import '../../widgets/common.dart';
import 'agent_register_screen.dart';

/// Tasker đăng ký dưới Agent: Mã Agent → Thông tin → Dịch vụ & giấy tờ.
class TaskerRegisterScreen extends StatefulWidget {
  final String? initialAgentCode;
  const TaskerRegisterScreen({super.key, this.initialAgentCode});
  @override
  State<TaskerRegisterScreen> createState() => _TaskerRegisterScreenState();
}

class _TaskerRegisterScreenState extends State<TaskerRegisterScreen> {
  int _step = 0;
  bool _busy = false;
  final _infoKey = GlobalKey<FormState>();

  late final _code = TextEditingController(text: widget.initialAgentCode ?? '');
  String? _agentName;

  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _email = TextEditingController();
  final _pass = TextEditingController();
  final _address = TextEditingController();
  final _idNumber = TextEditingController();
  final Set<String> _services = {};
  Uint8List? _avatar, _idFront, _idBack;

  String? _req(String? v) => (v == null || v.trim().isEmpty) ? 'Bắt buộc' : null;

  Future<void> _checkCode() async {
    if (_code.text.trim().isEmpty) {
      showSnack(context, 'Nhập mã Agent', error: true);
      return;
    }
    setState(() => _busy = true);
    try {
      final agent = await context.read<AuthService>().lookupAgentCode(_code.text);
      if (!mounted) return;
      if (agent == null) {
        showSnack(context, 'Mã Agent không hợp lệ hoặc Agent chưa được duyệt', error: true);
      } else {
        setState(() {
          _agentName = agent.agentName;
          _step = 1;
        });
      }
    } catch (e) {
      if (mounted) showSnack(context, authErrorText(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _submit() async {
    if (_services.isEmpty) {
      showSnack(context, 'Chọn ít nhất 1 dịch vụ', error: true);
      return;
    }
    if (_avatar == null || _idFront == null || _idBack == null) {
      showSnack(context, 'Cần ảnh chân dung và 2 mặt CCCD', error: true);
      return;
    }
    setState(() => _busy = true);
    try {
      await context.read<AuthService>().registerTasker(
            agentCode: _code.text,
            email: _email.text,
            password: _pass.text,
            fullName: _name.text,
            phone: _phone.text,
            address: _address.text,
            idNumber: _idNumber.text,
            services: _services.toList(),
            avatar: _avatar,
            idFront: _idFront,
            idBack: _idBack,
          );
      if (mounted) {
        showSnack(context,
            'Đăng ký thành công! Đã gửi email xác thực tới ${_email.text.trim()}');
        Navigator.of(context).popUntil((r) => r.isFirst);
      }
    } catch (e) {
      if (mounted) showSnack(context, authErrorText(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _onNext() {
    switch (_step) {
      case 0:
        _checkCode();
      case 1:
        if (_infoKey.currentState!.validate()) setState(() => _step = 2);
      default:
        _submit();
    }
  }

  Widget _field(TextEditingController c, String label,
          {TextInputType? type, bool obscure = false, String? Function(String?)? validator}) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: TextFormField(
          controller: c,
          keyboardType: type,
          obscureText: obscure,
          decoration: InputDecoration(labelText: label),
          validator: validator ?? _req,
        ),
      );

  Widget _stepCode() => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Nhập mã giới thiệu của Agent quản lý bạn',
            style: TextStyle(fontWeight: FontWeight.w600)),
        const SizedBox(height: 6),
        const Text('Mã do Agent cung cấp, ví dụ: AGK7M2QX',
            style: TextStyle(color: AppColors.grey, fontSize: 13)),
        const SizedBox(height: 16),
        TextField(
          controller: _code,
          textCapitalization: TextCapitalization.characters,
          decoration: const InputDecoration(
              labelText: 'Mã Agent', prefixIcon: Icon(Icons.qr_code_2)),
        ),
      ]);

  Widget _stepInfo() => Form(
        key: _infoKey,
        child: Column(children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            margin: const EdgeInsets.only(bottom: 16),
            decoration: BoxDecoration(
              color: AppColors.green.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(children: [
              const Icon(Icons.verified, color: AppColors.green),
              const SizedBox(width: 8),
              Expanded(child: Text('Đăng ký dưới Agent: ${_agentName ?? ''}')),
            ]),
          ),
          _field(_name, 'Họ và tên'),
          _field(_phone, 'Số điện thoại', type: TextInputType.phone),
          _field(_email, 'Email đăng nhập', type: TextInputType.emailAddress),
          _field(_pass, 'Mật khẩu',
              obscure: true,
              validator: (v) => (v ?? '').length < 6 ? 'Tối thiểu 6 ký tự' : null),
          _field(_address, 'Địa chỉ thường trú'),
          _field(_idNumber, 'Số CCCD', type: TextInputType.number),
        ]),
      );

  Widget _stepDocs() => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Dịch vụ bạn có thể làm', style: TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: kServices.entries
              .map((e) => FilterChip(
                    label: Text(e.value),
                    selected: _services.contains(e.key),
                    selectedColor: AppColors.primary.withValues(alpha: 0.18),
                    onSelected: (v) => setState(
                        () => v ? _services.add(e.key) : _services.remove(e.key)),
                  ))
              .toList(),
        ),
        const SizedBox(height: 20),
        const Text('Ảnh chân dung & CCCD', style: TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 10),
        ImagePickBox(
            label: 'Ảnh chân dung', file: _avatar, onPicked: (f) => setState(() => _avatar = f)),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(
              child: ImagePickBox(
                  label: 'CCCD mặt trước',
                  file: _idFront,
                  onPicked: (f) => setState(() => _idFront = f))),
          const SizedBox(width: 12),
          Expanded(
              child: ImagePickBox(
                  label: 'CCCD mặt sau',
                  file: _idBack,
                  onPicked: (f) => setState(() => _idBack = f))),
        ]),
      ]);

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Đăng ký Tasker')),
        body: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
            child: StepBar(step: _step, labels: const ['Mã Agent', 'Thông tin', 'Hồ sơ']),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                [_stepCode(), _stepInfo(), _stepDocs()][_step],
              ],
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
              child: Row(children: [
                if (_step > 0) ...[
                  Expanded(
                      child: OutlinedButton(
                          onPressed: _busy ? null : () => setState(() => _step--),
                          child: const Text('Quay lại'))),
                  const SizedBox(width: 12),
                ],
                Expanded(
                  child: ElevatedButton(
                    onPressed: _busy ? null : _onNext,
                    child: _busy
                        ? const SizedBox(
                            width: 22,
                            height: 22,
                            child:
                                CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                        : Text(_step < 2 ? 'Tiếp tục' : 'Gửi hồ sơ'),
                  ),
                ),
              ]),
            ),
          ),
        ]),
      );
}
