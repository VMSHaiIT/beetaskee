import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';

import 'firebase_options.dart';
import 'models/app_user.dart';
import 'screens/admin/admin_home.dart';
import 'screens/agent/agent_home.dart';
import 'screens/auth/account_status_screen.dart';
import 'screens/auth/login_screen.dart';
import 'screens/tasker/tasker_home.dart';
import 'services/auth_service.dart';
import 'services/repository.dart';
import 'services/session.dart';
import 'theme.dart';

const _webFirebaseOptions = FirebaseOptions(
  apiKey: String.fromEnvironment('apiKey'),
  appId: String.fromEnvironment('appId'),
  messagingSenderId: String.fromEnvironment('messagingSenderId'),
  projectId: String.fromEnvironment('projectId'),
  authDomain: String.fromEnvironment('authDomain'),
  storageBucket: String.fromEnvironment('storageBucket'),
);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(
    options: kIsWeb && _webFirebaseOptions.projectId.isNotEmpty
        ? _webFirebaseOptions
        : DefaultFirebaseOptions.currentPlatform,
  );
  await initializeDateFormatting('vi_VN');
  final repo = Repository();
  runApp(MultiProvider(
    providers: [
      Provider(create: (_) => AuthService()),
      Provider.value(value: repo),
      ChangeNotifierProvider(create: (_) => Session(repo)),
    ],
    child: const TaskeeAgentApp(),
  ));
}

class TaskeeAgentApp extends StatelessWidget {
  const TaskeeAgentApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Taskee Agent',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(),
        locale: const Locale('vi'),
        supportedLocales: const [Locale('vi'), Locale('en')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: const AuthGate(),
      );
}

/// Điều hướng theo trạng thái đăng nhập, vai trò và trạng thái duyệt.
class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<Session>();
    if (s.loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (s.firebaseUser == null) return const LoginScreen();
    final user = s.user;
    if (user == null || !user.isApproved) return AccountStatusScreen(user: user);
    return switch (user.role) {
      UserRole.admin => const AdminHome(),
      UserRole.agent => const AgentHome(),
      UserRole.tasker => const TaskerHome(),
    };
  }
}
