import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/job.dart';
import '../../services/repository.dart';
import '../../services/session.dart';
import '../../widgets/common.dart';

/// Agent tạo công việc (đơn khách hàng) để đăng cho Tasker nhận.
class CreateJobScreen extends StatefulWidget {
  const CreateJobScreen({super.key});
  @override
  State<CreateJobScreen> createState() => _CreateJobScreenState();
}

class _CreateJobScreenState extends State<CreateJobScreen> {
  final _form = GlobalKey<FormState>();
  String _service = kServices.keys.first;
  final _customer = TextEditingController();
  final _phone = TextEditingController();
  final _address = TextEditingController();
  final _note = TextEditingController();
  final _price = TextEditingController();
  double _hours = 2;
  DateTime _when = DateTime.now().add(const Duration(hours: 3));
  bool _busy = false;

  Future<void> _pickDateTime() async {
    final d = await showDatePicker(
      context: context,
      initialDate: _when,
      firstDate: DateTime.now().subtract(const Duration(days: 1)),
      lastDate: DateTime.now().add(const Duration(days: 90)),
    );
    if (d == null || !mounted) return;
    final t = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(_when));
    if (t == null) return;
    setState(() => _when = DateTime(d.year, d.month, d.day, t.hour, t.minute));
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final me = context.read<Session>().user;
    if (me == null) return;
    setState(() => _busy = true);
    try {
      await context.read<Repository>().createJob(Job(
            id: '',
            agentId: me.uid,
            service: _service,
            customerName: _customer.text.trim(),
            customerPhone: _phone.text.trim(),
            address: _address.text.trim(),
            note: _note.text.trim(),
            scheduledAt: _when,
            durationHours: _hours,
            price: num.parse(_price.text.replaceAll(RegExp(r'[^0-9]'), '')),
            status: JobStatus.open,
          ));
      if (mounted) {
        showSnack(context, 'Đã đăng việc cho Tasker');
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) showSnack(context, '$e', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String? _req(String? v) => (v == null || v.trim().isEmpty) ? 'Bắt buộc' : null;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Tạo công việc')),
        body: Form(
          key: _form,
          child: ListView(padding: const EdgeInsets.all(16), children: [
            DropdownButtonFormField<String>(
              value: _service,
              decoration: const InputDecoration(labelText: 'Dịch vụ'),
              items: kServices.entries
                  .map((e) => DropdownMenuItem(value: e.key, child: Text(e.value)))
                  .toList(),
              onChanged: (v) => setState(() => _service = v!),
            ),
            const SizedBox(height: 14),
            TextFormField(
                controller: _customer,
                decoration: const InputDecoration(labelText: 'Tên khách hàng'),
                validator: _req),
            const SizedBox(height: 14),
            TextFormField(
                controller: _phone,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(labelText: 'SĐT khách hàng'),
                validator: _req),
            const SizedBox(height: 14),
            TextFormField(
                controller: _address,
                decoration: const InputDecoration(labelText: 'Địa chỉ làm việc'),
                validator: _req),
            const SizedBox(height: 14),
            ListTile(
              tileColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              leading: const Icon(Icons.event),
              title: const Text('Thời gian bắt đầu'),
              subtitle: Text(dateTime(_when)),
              trailing: const Icon(Icons.edit_calendar),
              onTap: _pickDateTime,
            ),
            const SizedBox(height: 14),
            Text('Thời lượng: ${_hours.toStringAsFixed(_hours % 1 == 0 ? 0 : 1)} giờ'),
            Slider(
              value: _hours,
              min: 1,
              max: 8,
              divisions: 14,
              label: '$_hours giờ',
              onChanged: (v) => setState(() => _hours = v),
            ),
            TextFormField(
              controller: _price,
              keyboardType: TextInputType.number,
              decoration:
                  const InputDecoration(labelText: 'Giá dịch vụ (VNĐ)', suffixText: '₫'),
              validator: (v) {
                final n = int.tryParse((v ?? '').replaceAll(RegExp(r'[^0-9]'), ''));
                return (n == null || n <= 0) ? 'Nhập giá hợp lệ' : null;
              },
            ),
            const SizedBox(height: 14),
            TextFormField(
                controller: _note,
                maxLines: 3,
                decoration: const InputDecoration(labelText: 'Ghi chú cho Tasker')),
            const SizedBox(height: 24),
            ElevatedButton(
              onPressed: _busy ? null : _save,
              child: _busy
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Text('ĐĂNG VIỆC'),
            ),
          ]),
        ),
      );
}
