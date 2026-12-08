import 'package:cloud_firestore/cloud_firestore.dart';

/// Giao dịch ví: thu nhập công việc (tasker) hoặc hoa hồng (agent).
class WalletTx {
  final String id;
  final String userId;
  final String type; // job_income | agent_commission | withdraw
  final num amount;
  final String? jobId;
  final String note;
  final DateTime createdAt;

  const WalletTx({
    required this.id,
    required this.userId,
    required this.type,
    required this.amount,
    required this.note,
    required this.createdAt,
    this.jobId,
  });

  String get typeLabel => switch (type) {
        'job_income' => 'Thu nhập công việc',
        'agent_commission' => 'Hoa hồng Agent',
        'withdraw' => 'Rút tiền',
        _ => type,
      };

  factory WalletTx.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? {};
    return WalletTx(
      id: doc.id,
      userId: d['userId'] ?? '',
      type: d['type'] ?? '',
      amount: d['amount'] ?? 0,
      jobId: d['jobId'],
      note: d['note'] ?? '',
      createdAt: (d['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
    );
  }
}
