import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/app_user.dart';
import '../models/job.dart';
import '../models/wallet_tx.dart';

/// Truy cập Firestore cho Admin, Agent, Tasker.
class Repository {
  final _db = FirebaseFirestore.instance;

  CollectionReference<Map<String, dynamic>> get _users => _db.collection('users');
  CollectionReference<Map<String, dynamic>> get _jobs => _db.collection('jobs');
  CollectionReference<Map<String, dynamic>> get _txs => _db.collection('transactions');

  // ---------- Người dùng ----------
  Stream<AppUser?> watchUser(String uid) =>
      _users.doc(uid).snapshots().map((d) => d.exists ? AppUser.fromDoc(d) : null);

  Future<void> updateProfile(String uid, Map<String, dynamic> data) =>
      _users.doc(uid).update(data);

  // ---------- Admin: duyệt Agent ----------
  Stream<List<AppUser>> watchAgents(AccountStatus status) => _users
      .where('role', isEqualTo: UserRole.agent.name)
      .where('status', isEqualTo: status.name)
      .snapshots()
      .map((s) => s.docs.map(AppUser.fromDoc).toList());

  Future<void> setAgentStatus(AppUser agent, AccountStatus status, {String? reason}) async {
    final batch = _db.batch();
    batch.update(_users.doc(agent.uid), {
      'status': status.name,
      'rejectReason': reason,
      'reviewedAt': FieldValue.serverTimestamp(),
    });
    if (agent.agentCode != null) {
      batch.update(_db.collection('agentCodes').doc(agent.agentCode),
          {'active': status == AccountStatus.approved});
    }
    await batch.commit();
  }

  Stream<Map<String, dynamic>> watchCommissionSettings() => _db
      .collection('settings')
      .doc('commission')
      .snapshots()
      .map((d) => d.data() ?? {'platformRate': 0.2, 'agentRate': 0.1});

  Future<void> saveCommissionSettings(double platformRate, double agentRate) => _db
      .collection('settings')
      .doc('commission')
      .set({'platformRate': platformRate, 'agentRate': agentRate});

  // ---------- Agent: quản lý nhân viên ----------
  Stream<List<AppUser>> watchTaskersOfAgent(String agentId, {AccountStatus? status}) {
    Query<Map<String, dynamic>> q = _users
        .where('role', isEqualTo: UserRole.tasker.name)
        .where('agentId', isEqualTo: agentId);
    if (status != null) q = q.where('status', isEqualTo: status.name);
    return q.snapshots().map((s) => s.docs.map(AppUser.fromDoc).toList()
      ..sort((a, b) => (b.createdAt ?? DateTime(0)).compareTo(a.createdAt ?? DateTime(0))));
  }

  Future<void> setTaskerStatus(String taskerId, AccountStatus status, {String? reason}) =>
      _users.doc(taskerId).update({
        'status': status.name,
        'rejectReason': reason,
        'reviewedAt': FieldValue.serverTimestamp(),
      });

  // ---------- Công việc ----------
  Future<void> createJob(Job job) => _jobs.add({
        ...job.toMap(),
        'createdAt': FieldValue.serverTimestamp(),
      });

  Stream<List<Job>> watchJobsOfAgent(String agentId) => _jobs
      .where('agentId', isEqualTo: agentId)
      .orderBy('scheduledAt', descending: true)
      .snapshots()
      .map((s) => s.docs.map(Job.fromDoc).toList());

  /// Việc mới (chưa ai nhận) của Agent mà Tasker thuộc về.
  Stream<List<Job>> watchOpenJobs(String agentId) => _jobs
      .where('agentId', isEqualTo: agentId)
      .where('status', isEqualTo: JobStatus.open.name)
      .orderBy('scheduledAt')
      .snapshots()
      .map((s) => s.docs.map(Job.fromDoc).toList());

  Stream<List<Job>> watchJobsOfTasker(String taskerId) => _jobs
      .where('taskerId', isEqualTo: taskerId)
      .orderBy('scheduledAt', descending: true)
      .snapshots()
      .map((s) => s.docs.map(Job.fromDoc).toList());

  /// Lịch sử việc của 1 Tasker, xem từ phía Agent (lọc cả agentId để khớp rules).
  Stream<List<Job>> watchJobsOfTaskerForAgent(String agentId, String taskerId) => _jobs
      .where('agentId', isEqualTo: agentId)
      .where('taskerId', isEqualTo: taskerId)
      .orderBy('scheduledAt', descending: true)
      .snapshots()
      .map((s) => s.docs.map(Job.fromDoc).toList());

  /// Việc đang tìm Tasker – bản công khai, xem được khi chưa đăng nhập.
  Stream<List<PublicJob>> watchPublicJobs() => _db
      .collection('publicJobs')
      .where('scheduledAt',
          isGreaterThanOrEqualTo:
              Timestamp.fromDate(DateTime.now().subtract(const Duration(minutes: 30))))
      .orderBy('scheduledAt')
      .limit(300)
      .snapshots()
      .map((s) => s.docs.map(PublicJob.fromDoc).toList());

  Stream<Job?> watchJob(String jobId) =>
      _jobs.doc(jobId).snapshots().map((d) => d.exists ? Job.fromDoc(d) : null);

  /// Agent giao việc trực tiếp cho Tasker.
  Future<void> assignJob(String jobId, AppUser tasker) => _jobs.doc(jobId).update({
        'status': JobStatus.assigned.name,
        'taskerId': tasker.uid,
        'taskerName': tasker.fullName,
        'assignedAt': FieldValue.serverTimestamp(),
      });

  /// Tasker nhận việc – dùng transaction để tránh 2 người cùng nhận.
  Future<void> acceptJob(String jobId, AppUser tasker) =>
      _db.runTransaction((tx) async {
        final ref = _jobs.doc(jobId);
        final snap = await tx.get(ref);
        if (snap.data()?['status'] != JobStatus.open.name) {
          throw Exception('Công việc đã có người nhận');
        }
        tx.update(ref, {
          'status': JobStatus.assigned.name,
          'taskerId': tasker.uid,
          'taskerName': tasker.fullName,
          'assignedAt': FieldValue.serverTimestamp(),
        });
      });

  Future<void> startJob(String jobId) => _jobs.doc(jobId).update({
        'status': JobStatus.inProgress.name,
        'startedAt': FieldValue.serverTimestamp(),
      });

  /// Hoàn thành → Cloud Function tự chia tiền cho Tasker và hoa hồng Agent.
  Future<void> completeJob(String jobId) => _jobs.doc(jobId).update({
        'status': JobStatus.completed.name,
        'completedAt': FieldValue.serverTimestamp(),
      });

  Future<void> cancelJob(String jobId) => _jobs.doc(jobId).update({
        'status': JobStatus.cancelled.name,
        'cancelledAt': FieldValue.serverTimestamp(),
      });

  /// Agent gỡ Tasker khỏi việc → trả về trạng thái tìm người.
  Future<void> unassignJob(String jobId) => _jobs.doc(jobId).update({
        'status': JobStatus.open.name,
        'taskerId': null,
        'taskerName': null,
      });

  // ---------- Ví / thu nhập ----------
  Stream<List<WalletTx>> watchTransactions(String userId) => _txs
      .where('userId', isEqualTo: userId)
      .orderBy('createdAt', descending: true)
      .limit(100)
      .snapshots()
      .map((s) => s.docs.map(WalletTx.fromDoc).toList());
}
