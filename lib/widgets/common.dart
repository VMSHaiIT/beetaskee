import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';

import '../models/app_user.dart';
import '../models/job.dart';
import '../theme.dart';

final _vnd = NumberFormat.currency(locale: 'vi_VN', symbol: '₫', decimalDigits: 0);
String money(num v) => _vnd.format(v);
String dateTime(DateTime d) => DateFormat('HH:mm, dd/MM/yyyy').format(d);
String dateOnly(DateTime d) => DateFormat('dd/MM/yyyy').format(d);

void showSnack(BuildContext context, String msg, {bool error = false}) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
    content: Text(msg),
    backgroundColor: error ? AppColors.red : null,
  ));
}

/// Nhãn trạng thái dạng viên thuốc.
class StatusChip extends StatelessWidget {
  final String label;
  final Color color;
  const StatusChip(this.label, this.color, {super.key});

  factory StatusChip.account(AccountStatus s) => StatusChip(
        statusLabel(s),
        switch (s) {
          AccountStatus.pending => AppColors.primary,
          AccountStatus.approved => AppColors.green,
          AccountStatus.rejected => AppColors.red,
          AccountStatus.suspended => AppColors.grey,
        },
      );

  factory StatusChip.job(JobStatus s) => StatusChip(
        jobStatusLabel(s),
        switch (s) {
          JobStatus.open => AppColors.primary,
          JobStatus.assigned => AppColors.blue,
          JobStatus.inProgress => Colors.purple,
          JobStatus.completed => AppColors.green,
          JobStatus.cancelled => AppColors.grey,
        },
      );

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(label,
            style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w600)),
      );
}

class EmptyView extends StatelessWidget {
  final IconData icon;
  final String text;
  const EmptyView({super.key, required this.icon, required this.text});

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 64, color: Colors.grey.shade300),
            const SizedBox(height: 12),
            Text(text,
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColors.grey)),
          ]),
        ),
      );
}

/// Khung thẻ trắng có tiêu đề.
class SectionCard extends StatelessWidget {
  final String? title;
  final Widget child;
  final EdgeInsets padding;
  const SectionCard(
      {super.key, this.title, required this.child, this.padding = const EdgeInsets.all(16)});

  @override
  Widget build(BuildContext context) => Card(
        child: Padding(
          padding: padding,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (title != null) ...[
              Text(title!, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
              const SizedBox(height: 12),
            ],
            child,
          ]),
        ),
      );
}

class InfoRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  const InfoRow(this.icon, this.label, this.value, {super.key});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, size: 18, color: AppColors.grey),
          const SizedBox(width: 10),
          SizedBox(
              width: 100,
              child: Text(label, style: const TextStyle(color: AppColors.grey))),
          Expanded(
              child: Text(value.isEmpty ? '—' : value,
                  style: const TextStyle(fontWeight: FontWeight.w500))),
        ]),
      );
}

/// Ô chọn ảnh (CCCD, ảnh đại diện).
class ImagePickBox extends StatelessWidget {
  final String label;
  final Uint8List? file;
  final ValueChanged<Uint8List> onPicked;
  const ImagePickBox(
      {super.key, required this.label, required this.file, required this.onPicked});

  Future<void> _pick(BuildContext context) async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (_) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
              leading: const Icon(Icons.photo_camera),
              title: const Text('Chụp ảnh'),
              onTap: () => Navigator.pop(context, ImageSource.camera)),
          ListTile(
              leading: const Icon(Icons.photo_library),
              title: const Text('Chọn từ thư viện'),
              onTap: () => Navigator.pop(context, ImageSource.gallery)),
        ]),
      ),
    );
    if (source == null) return;
    final x = await ImagePicker().pickImage(source: source, imageQuality: 70, maxWidth: 1600);
    if (x == null) return;
    final bytes = await x.readAsBytes();
    if (context.mounted) onPicked(bytes);
  }

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: () => _pick(context),
        borderRadius: BorderRadius.circular(12),
        child: Container(
          height: 110,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFFE0E0E0)),
            image: file == null
                ? null
                : DecorationImage(image: MemoryImage(file!), fit: BoxFit.cover),
          ),
          child: file != null
              ? null
              : Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  const Icon(Icons.add_a_photo_outlined, color: AppColors.primary),
                  const SizedBox(height: 6),
                  Text(label, style: const TextStyle(fontSize: 12, color: AppColors.grey)),
                ]),
        ),
      );
}

class Avatar extends StatelessWidget {
  final String? url;
  final String name;
  final double radius;
  const Avatar({super.key, this.url, required this.name, this.radius = 22});

  @override
  Widget build(BuildContext context) => CircleAvatar(
        radius: radius,
        backgroundColor: AppColors.primary.withValues(alpha: 0.15),
        backgroundImage: url != null ? NetworkImage(url!) : null,
        child: url == null
            ? Text(name.isEmpty ? '?' : name.trim()[0].toUpperCase(),
                style: const TextStyle(
                    color: AppColors.primary, fontWeight: FontWeight.w700))
            : null,
      );
}

/// Hộp thoại nhập lý do (từ chối / khóa).
Future<String?> askReason(BuildContext context, String title) {
  final c = TextEditingController();
  return showDialog<String>(
    context: context,
    builder: (_) => AlertDialog(
      title: Text(title),
      content: TextField(
          controller: c,
          maxLines: 3,
          decoration: const InputDecoration(hintText: 'Nhập lý do')),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Hủy')),
        TextButton(
            onPressed: () => Navigator.pop(context, c.text.trim()),
            child: const Text('Xác nhận')),
      ],
    ),
  );
}

Future<bool> confirm(BuildContext context, String message) async =>
    await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        content: Text(message),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Không')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Đồng ý')),
        ],
      ),
    ) ??
    false;
