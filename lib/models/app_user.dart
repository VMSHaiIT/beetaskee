import 'package:cloud_firestore/cloud_firestore.dart';

/// Vai trò người dùng trong hệ thống.
enum UserRole { admin, agent, tasker }

/// Trạng thái hồ sơ: chờ duyệt / đã duyệt / từ chối / tạm khóa.
enum AccountStatus { pending, approved, rejected, suspended }

UserRole roleFromString(String? v) =>
    UserRole.values.firstWhere((e) => e.name == v, orElse: () => UserRole.tasker);

AccountStatus statusFromString(String? v) => AccountStatus.values
    .firstWhere((e) => e.name == v, orElse: () => AccountStatus.pending);

String statusLabel(AccountStatus s) => switch (s) {
      AccountStatus.pending => 'Chờ duyệt',
      AccountStatus.approved => 'Đang hoạt động',
      AccountStatus.rejected => 'Bị từ chối',
      AccountStatus.suspended => 'Tạm khóa',
    };

class AppUser {
  final String uid;
  final UserRole role;
  final AccountStatus status;
  final String fullName;
  final String phone;
  final String email;
  final String address;
  final String idNumber; // CCCD
  final String? avatarUrl;
  final String? idFrontUrl;
  final String? idBackUrl;
  final List<String> services; // dịch vụ tasker có thể làm

  // Agent
  final String? agentCode; // mã giới thiệu của agent
  final String? companyName;
  final String? taxCode;
  final String? area; // khu vực hoạt động

  // Tasker
  final String? agentId; // agent quản lý tasker
  final String? agentName;

  final num balance; // số dư ví (do Cloud Function cập nhật)
  final double rating;
  final int completedJobs;
  final String? rejectReason;
  final DateTime? createdAt;

  const AppUser({
    required this.uid,
    required this.role,
    required this.status,
    required this.fullName,
    required this.phone,
    required this.email,
    this.address = '',
    this.idNumber = '',
    this.avatarUrl,
    this.idFrontUrl,
    this.idBackUrl,
    this.services = const [],
    this.agentCode,
    this.companyName,
    this.taxCode,
    this.area,
    this.agentId,
    this.agentName,
    this.balance = 0,
    this.rating = 5,
    this.completedJobs = 0,
    this.rejectReason,
    this.createdAt,
  });

  bool get isApproved => status == AccountStatus.approved;

  factory AppUser.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? {};
    return AppUser(
      uid: doc.id,
      role: roleFromString(d['role']),
      status: statusFromString(d['status']),
      fullName: d['fullName'] ?? '',
      phone: d['phone'] ?? '',
      email: d['email'] ?? '',
      address: d['address'] ?? '',
      idNumber: d['idNumber'] ?? '',
      avatarUrl: d['avatarUrl'],
      idFrontUrl: d['idFrontUrl'],
      idBackUrl: d['idBackUrl'],
      services: List<String>.from(d['services'] ?? const []),
      agentCode: d['agentCode'],
      companyName: d['companyName'],
      taxCode: d['taxCode'],
      area: d['area'],
      agentId: d['agentId'],
      agentName: d['agentName'],
      balance: d['balance'] ?? 0,
      rating: (d['rating'] ?? 5).toDouble(),
      completedJobs: d['completedJobs'] ?? 0,
      rejectReason: d['rejectReason'],
      createdAt: (d['createdAt'] as Timestamp?)?.toDate(),
    );
  }

  Map<String, dynamic> toMap() => {
        'role': role.name,
        'status': status.name,
        'fullName': fullName,
        'phone': phone,
        'email': email,
        'address': address,
        'idNumber': idNumber,
        'avatarUrl': avatarUrl,
        'idFrontUrl': idFrontUrl,
        'idBackUrl': idBackUrl,
        'services': services,
        'agentCode': agentCode,
        'companyName': companyName,
        'taxCode': taxCode,
        'area': area,
        'agentId': agentId,
        'agentName': agentName,
        'balance': balance,
        'rating': rating,
        'completedJobs': completedJobs,
      };
}
