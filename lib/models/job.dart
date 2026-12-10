import 'package:cloud_firestore/cloud_firestore.dart';

/// Danh sách dịch vụ giống bTaskee.
const kServices = <String, String>{
  'cleaning': 'Dọn dẹp nhà',
  'deep_cleaning': 'Tổng vệ sinh',
  'ac_cleaning': 'Vệ sinh máy lạnh',
  'cooking': 'Nấu ăn gia đình',
  'laundry': 'Giặt ủi',
  'elderly_care': 'Chăm sóc người già',
  'child_care': 'Trông trẻ',
  'office_cleaning': 'Vệ sinh văn phòng',
  'sofa_cleaning': 'Vệ sinh sofa, nệm',
  'grocery': 'Đi chợ hộ',
};

String serviceName(String key) => kServices[key] ?? key;

enum JobStatus { open, assigned, inProgress, completed, cancelled }

JobStatus jobStatusFromString(String? v) =>
    JobStatus.values.firstWhere((e) => e.name == v, orElse: () => JobStatus.open);

String jobStatusLabel(JobStatus s) => switch (s) {
      JobStatus.open => 'Đang tìm Tasker',
      JobStatus.assigned => 'Đã nhận việc',
      JobStatus.inProgress => 'Đang làm',
      JobStatus.completed => 'Hoàn thành',
      JobStatus.cancelled => 'Đã hủy',
    };

class Job {
  final String id;
  final String agentId;
  final String service;
  final String customerName;
  final String customerPhone;
  final String address;
  final String note;
  final DateTime scheduledAt;
  final double durationHours;
  final num price;
  final JobStatus status;
  final String? taskerId;
  final String? taskerName;
  final DateTime? createdAt;
  final DateTime? completedAt;

  const Job({
    required this.id,
    required this.agentId,
    required this.service,
    required this.customerName,
    required this.customerPhone,
    required this.address,
    required this.note,
    required this.scheduledAt,
    required this.durationHours,
    required this.price,
    required this.status,
    this.taskerId,
    this.taskerName,
    this.createdAt,
    this.completedAt,
  });

  factory Job.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? {};
    return Job(
      id: doc.id,
      agentId: d['agentId'] ?? '',
      service: d['service'] ?? 'cleaning',
      customerName: d['customerName'] ?? '',
      customerPhone: d['customerPhone'] ?? '',
      address: d['address'] ?? '',
      note: d['note'] ?? '',
      scheduledAt: (d['scheduledAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
      durationHours: (d['durationHours'] ?? 2).toDouble(),
      price: d['price'] ?? 0,
      status: jobStatusFromString(d['status']),
      taskerId: d['taskerId'],
      taskerName: d['taskerName'],
      createdAt: (d['createdAt'] as Timestamp?)?.toDate(),
      completedAt: (d['completedAt'] as Timestamp?)?.toDate(),
    );
  }

  Map<String, dynamic> toMap() => {
        'agentId': agentId,
        'service': service,
        'customerName': customerName,
        'customerPhone': customerPhone,
        'address': address,
        'note': note,
        'scheduledAt': Timestamp.fromDate(scheduledAt),
        'durationHours': durationHours,
        'price': price,
        'status': status.name,
        'taskerId': taskerId,
        'taskerName': taskerName,
      };
}

/// Mức độ gấp của việc, tính theo thời gian còn lại đến giờ làm.
enum Urgency { now, urgent, today, upcoming }

Urgency urgencyOf(DateTime scheduledAt, [DateTime? now]) {
  final left = scheduledAt.difference(now ?? DateTime.now());
  if (left.inMinutes < 120) return Urgency.now;
  if (left.inHours < 6) return Urgency.urgent;
  if (left.inHours < 24) return Urgency.today;
  return Urgency.upcoming;
}

String urgencyLabel(Urgency u) => switch (u) {
      Urgency.now => 'Cần ngay',
      Urgency.urgent => 'Rất gấp',
      Urgency.today => 'Trong 24h',
      Urgency.upcoming => 'Sắp tới',
    };

/// Bản công khai của việc đang tìm Tasker (không có thông tin khách hàng).
class PublicJob {
  final String id;
  final String service;
  final String area;
  final DateTime scheduledAt;
  final double durationHours;
  final num price;
  final DateTime? createdAt;

  const PublicJob({
    required this.id,
    required this.service,
    required this.area,
    required this.scheduledAt,
    required this.durationHours,
    required this.price,
    this.createdAt,
  });

  factory PublicJob.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? {};
    return PublicJob(
      id: doc.id,
      service: d['service'] ?? 'cleaning',
      area: d['area'] ?? '',
      scheduledAt: (d['scheduledAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
      durationHours: (d['durationHours'] ?? 2).toDouble(),
      price: d['price'] ?? 0,
      createdAt: (d['createdAt'] as Timestamp?)?.toDate(),
    );
  }

  Urgency get urgency => urgencyOf(scheduledAt);
}
