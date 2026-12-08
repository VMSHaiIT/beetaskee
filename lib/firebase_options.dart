// FILE TẠM – hãy chạy `flutterfire configure` để sinh file thật đè lên file này.
import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform => throw UnsupportedError(
        'Chưa cấu hình Firebase. Chạy: dart pub global activate flutterfire_cli '
        '&& flutterfire configure',
      );
}
