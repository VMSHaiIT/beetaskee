import 'dart:typed_data';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../models/app_user.dart';
import 'storage_service.dart';

/// Đăng nhập / đăng ký cho Agent và Tasker.
class AuthService {
  final _auth = FirebaseAuth.instance;
  final _db = FirebaseFirestore.instance;
  final _storage = StorageService();

  AuthService() {
    // Email xác thực / đặt lại mật khẩu của Firebase gửi bằng tiếng Việt.
    _auth.setLanguageCode('vi');
  }

  Stream<User?> authChanges() => _auth.authStateChanges();
  User? get currentUser => _auth.currentUser;

  Future<void> signIn(String email, String password) =>
      _auth.signInWithEmailAndPassword(email: email.trim(), password: password);

  Future<void> signOut() => _auth.signOut();

  Future<void> resetPassword(String email) =>
      _auth.sendPasswordResetEmail(email: email.trim());

  /// Gửi link đổi mật khẩu tới email của tài khoản đang đăng nhập.
  Future<String> sendChangePasswordEmail() async {
    final email = _auth.currentUser?.email;
    if (email == null || email.isEmpty) throw Exception('Tài khoản chưa có email');
    await _auth.sendPasswordResetEmail(email: email);
    return email;
  }

  /// Gửi (lại) email xác thực địa chỉ email.
  Future<void> sendVerificationEmail() async {
    final user = _auth.currentUser;
    if (user == null) throw Exception('Bạn chưa đăng nhập');
    await user.sendEmailVerification();
  }

  /// Tải lại trạng thái tài khoản; trả về true nếu email đã được xác thực.
  Future<bool> reloadEmailVerified() async {
    await _auth.currentUser?.reload();
    return _auth.currentUser?.emailVerified ?? false;
  }

  /// Gửi email xác thực ngay sau khi đăng ký. Lỗi gửi mail không chặn đăng ký.
  Future<void> _sendWelcomeVerification(User user) async {
    try {
      await user.sendEmailVerification();
    } catch (_) {
      // Người dùng có thể bấm "Gửi lại email xác thực" ở màn chờ duyệt.
    }
  }

  /// Sinh mã Agent dạng AGxxxxxx, kiểm tra trùng.
  Future<String> _generateAgentCode() async {
    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final rnd = Random.secure();
    while (true) {
      final code = 'AG${List.generate(6, (_) => chars[rnd.nextInt(chars.length)]).join()}';
      final doc = await _db.collection('agentCodes').doc(code).get();
      if (!doc.exists) return code;
    }
  }

  /// Agent đăng ký: hồ sơ ở trạng thái "Chờ duyệt" cho tới khi Admin duyệt.
  Future<void> registerAgent({
    required String email,
    required String password,
    required String fullName,
    required String phone,
    required String companyName,
    required String taxCode,
    required String area,
    required String address,
    required String idNumber,
    Uint8List? idFront,
    Uint8List? idBack,
  }) async {
    final cred = await _auth.createUserWithEmailAndPassword(
        email: email.trim(), password: password);
    final uid = cred.user!.uid;
    final code = await _generateAgentCode();

    final frontUrl = idFront == null ? null : await _storage.uploadIdImage(uid, 'front', idFront);
    final backUrl = idBack == null ? null : await _storage.uploadIdImage(uid, 'back', idBack);

    final user = AppUser(
      uid: uid,
      role: UserRole.agent,
      status: AccountStatus.pending,
      fullName: fullName.trim(),
      phone: phone.trim(),
      email: email.trim(),
      address: address.trim(),
      idNumber: idNumber.trim(),
      idFrontUrl: frontUrl,
      idBackUrl: backUrl,
      agentCode: code,
      companyName: companyName.trim(),
      taxCode: taxCode.trim(),
      area: area.trim(),
    );

    final batch = _db.batch();
    batch.set(_db.collection('users').doc(uid), {
      ...user.toMap(),
      'createdAt': FieldValue.serverTimestamp(),
    });
    batch.set(_db.collection('agentCodes').doc(code), {
      'agentId': uid,
      'agentName': companyName.trim().isEmpty ? fullName.trim() : companyName.trim(),
      'active': false, // Admin duyệt xong mới bật
    });
    await batch.commit();
    await _sendWelcomeVerification(cred.user!);
  }

  /// Tra cứu mã Agent trước khi Tasker đăng ký.
  Future<({String agentId, String agentName})?> lookupAgentCode(String code) async {
    final doc = await _db.collection('agentCodes').doc(code.trim().toUpperCase()).get();
    final d = doc.data();
    if (d == null || d['active'] != true) return null;
    return (agentId: d['agentId'] as String, agentName: d['agentName'] as String);
  }

  /// Tasker đăng ký dưới một Agent bằng mã giới thiệu.
  Future<void> registerTasker({
    required String agentCode,
    required String email,
    required String password,
    required String fullName,
    required String phone,
    required String address,
    required String idNumber,
    required List<String> services,
    Uint8List? avatar,
    Uint8List? idFront,
    Uint8List? idBack,
  }) async {
    final agent = await lookupAgentCode(agentCode);
    if (agent == null) {
      throw Exception('Mã Agent không tồn tại hoặc Agent chưa được duyệt');
    }
    final cred = await _auth.createUserWithEmailAndPassword(
        email: email.trim(), password: password);
    final uid = cred.user!.uid;

    final avatarUrl = avatar == null ? null : await _storage.uploadIdImage(uid, 'avatar', avatar);
    final frontUrl = idFront == null ? null : await _storage.uploadIdImage(uid, 'front', idFront);
    final backUrl = idBack == null ? null : await _storage.uploadIdImage(uid, 'back', idBack);

    final user = AppUser(
      uid: uid,
      role: UserRole.tasker,
      status: AccountStatus.pending,
      fullName: fullName.trim(),
      phone: phone.trim(),
      email: email.trim(),
      address: address.trim(),
      idNumber: idNumber.trim(),
      avatarUrl: avatarUrl,
      idFrontUrl: frontUrl,
      idBackUrl: backUrl,
      services: services,
      agentId: agent.agentId,
      agentName: agent.agentName,
    );
    await _db.collection('users').doc(uid).set({
      ...user.toMap(),
      'createdAt': FieldValue.serverTimestamp(),
    });
    await _sendWelcomeVerification(cred.user!);
  }
}

/// Đổi lỗi Firebase sang tiếng Việt dễ hiểu.
String authErrorText(Object e) {
  if (e is FirebaseAuthException) {
    return switch (e.code) {
      'invalid-email' => 'Email không hợp lệ',
      'user-not-found' || 'wrong-password' || 'invalid-credential' =>
        'Sai email hoặc mật khẩu',
      'email-already-in-use' => 'Email đã được sử dụng',
      'weak-password' => 'Mật khẩu quá yếu (tối thiểu 6 ký tự)',
      'too-many-requests' => 'Bạn thao tác quá nhanh, thử lại sau ít phút',
      _ => e.message ?? e.code,
    };
  }
  return e.toString().replaceFirst('Exception: ', '');
}
