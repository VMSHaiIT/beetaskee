import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import '../models/app_user.dart';
import 'repository.dart';

/// Giữ phiên đăng nhập + hồ sơ người dùng hiện tại cho toàn app
/// (đặt phía trên MaterialApp để mọi màn hình push đều đọc được).
class Session extends ChangeNotifier {
  final Repository repo;
  StreamSubscription<User?>? _authSub;
  StreamSubscription<AppUser?>? _userSub;

  bool loading = true;
  User? firebaseUser;
  AppUser? user;

  Session(this.repo) {
    _authSub = FirebaseAuth.instance.authStateChanges().listen(_onAuth);
  }

  /// Người dùng hiện tại (chỉ gọi khi chắc chắn đã đăng nhập & có hồ sơ).
  AppUser get me => user!;

  void _onAuth(User? u) {
    _userSub?.cancel();
    firebaseUser = u;
    user = null;
    if (u == null) {
      loading = false;
      notifyListeners();
      return;
    }
    loading = true;
    notifyListeners();
    _userSub = repo.watchUser(u.uid).listen((appUser) {
      user = appUser;
      loading = false;
      notifyListeners();
    }, onError: (_) {
      loading = false;
      notifyListeners();
    });
  }

  @override
  void dispose() {
    _authSub?.cancel();
    _userSub?.cancel();
    super.dispose();
  }
}
