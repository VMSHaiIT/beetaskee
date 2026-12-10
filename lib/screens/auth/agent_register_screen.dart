import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../services/auth_service.dart';
import '../../widgets/common.dart';

/// Đăng ký Agent – 3 bước: Tài khoản → Thông tin đại lý → Giấy tờ.
class AgentRegisterScreen extends StatefulWidget {
  const AgentRegisterScreen({super.key});
  @override
  State<AgentRegisterScreen> createState() => _AgentRegisterScreenState();
}

class _AgentRegisterScreenState extends State<AgentRegisterScreen> {
  int _step = 0;
  bool _busy = false;
  final _keys = [GlobalKey<FormState>(), GlobalKey<FormState>(), GlobalKey<FormState>()];

  final _email = TextEditingController();
  final _pass = TextEditingController();
  final _pass2 = TextEditingController();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _company = TextEditingController();
  final _tax = TextEditingController();
  final _area = TextEditingController();
  final _address = TextEditingController();
  final _idNumber = TextEditingController();
  Uint8List? _idFront, _idBack;
  bool _agree = false;

  String? _req(String? v) => (v == null || v.trim().isEmpty) ? 'Bắt buộc' : null;

  Future<void> _next() async {
    if (!_keys[_step].currentState!.validate()) return;
    if (_step < 2) {
      setState(() => _step++);
      return;
    }
    if (_idFront == null || _idBack == null) {
      showSnack(context, 'Vui lòng chụp 2 mặt CCCD', error: true);
      return;
    }
    if (!_agree) {
      showSnack(context, 'Vui lòng đồng ý điều khoản hợp tác', error: true);
      return;
    }
    setState(() => _busy = true);
    try {
      await context.read<AuthService>().registerAgent(
            email: _email.text,
            password: _pass.text,
            fullName: _name.text,
            phone: _phone.text,
            companyName: _company.text,
            taxCode: _tax.text,
            area: _area.text,
            address: _address.text,
            idNumber: _idNumber.text,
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

  @override
  Widget build(BuildContext context) {
    final steps = [
      Form(
        key: _keys[0],
        child: Column(children: [
          _field(_name, 'Họ và tên người đại diện'),
          _field(_phone, 'Số điện thoại', type: TextInputType.phone),
          _field(_email, 'Email đăng nhập', type: TextInputType.emailAddress),
          _field(_pass, 'Mật khẩu',
              obscure: true,
              validator: (v) => (v ?? '').length < 6 ? 'Tối thiểu 6 ký tự' : null),
          _field(_pass2, 'Nhập lại mật khẩu',
              obscure: true, validator: (v) => v != _pass.text ? 'Mật khẩu không khớp' : null),
        ]),
      ),
      Form(
        key: _keys[1],
        child: Column(children: [
          _field(_company, 'Tên đại lý / công ty'),
          _field(_tax, 'Mã số thuế (nếu có)', validator: (_) => null),
          _field(_area, 'Khu vực hoạt động (VD: Q.1, Q.3 – TP.HCM)'),
          _field(_address, 'Địa chỉ văn phòng'),
        ]),
      ),
      Form(
        key: _keys[2],
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _field(_idNumber, 'Số CCCD người đại diện', type: TextInputType.number),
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
          const SizedBox(height: 12),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            value: _agree,
            onChanged: (v) => setState(() => _agree = v ?? false),
            controlAffinity: ListTileControlAffinity.leading,
            title: const Text('Tôi đồng ý với điều khoản hợp tác Agent và chính sách hoa hồng'),
          ),
        ]),
      ),
    ];

    return Scaffold(
      appBar: AppBar(title: const Text('Đăng ký Agent')),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
          child: _StepBar(step: _step, labels: const ['Tài khoản', 'Đại lý', 'Giấy tờ']),
        ),
        Expanded(
          child: ListView(padding: const EdgeInsets.all(20), children: [steps[_step]]),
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
                  onPressed: _busy ? null : _next,
                  child: _busy
                      ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                      : Text(_step < 2 ? 'Tiếp tục' : 'Gửi hồ sơ'),
                ),
              ),
            ]),
          ),
        ),
      ]),
    );
  }
}

class _StepBar extends StatelessWidget {
  final int step;
  final List<String> labels;
  const _StepBar({required this.step, required this.labels});

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme.primary;
    return Row(
      children: List.generate(labels.length, (i) {
        final active = i <= step;
        return Expanded(
          child: Column(children: [
            Container(
              height: 4,
              margin: const EdgeInsets.symmetric(horizontal: 3),
              decoration: BoxDecoration(
                color: active ? c : Colors.grey.shade300,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 6),
            Text(labels[i],
                style: TextStyle(
                    fontSize: 12,
                    color: active ? c : Colors.grey,
                    fontWeight: active ? FontWeight.w600 : FontWeight.normal)),
          ]),
        );
      }),
    );
  }
}

/// Dùng lại thanh bước cho màn Tasker.
class StepBar extends _StepBar {
  const StepBar({required super.step, required super.labels});
}
