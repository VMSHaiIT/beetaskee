import 'dart:io';

import 'package:firebase_storage/firebase_storage.dart';

class StorageService {
  final _storage = FirebaseStorage.instance;

  /// Lưu ảnh CCCD / ảnh đại diện tại users/{uid}/{name}.jpg
  Future<String> uploadIdImage(String uid, String name, File file) async {
    final ref = _storage.ref('users/$uid/$name.jpg');
    await ref.putFile(file, SettableMetadata(contentType: 'image/jpeg'));
    return ref.getDownloadURL();
  }
}
