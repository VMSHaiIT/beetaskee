import 'dart:typed_data';

import 'package:firebase_storage/firebase_storage.dart';

class StorageService {
  final _storage = FirebaseStorage.instance;

  /// Lưu ảnh CCCD / ảnh đại diện tại users/{uid}/{name}.jpg
  Future<String> uploadIdImage(String uid, String name, Uint8List bytes) async {
    final ref = _storage.ref('users/$uid/$name.jpg');
    await ref.putData(bytes, SettableMetadata(contentType: 'image/jpeg'));
    return ref.getDownloadURL();
  }
}
