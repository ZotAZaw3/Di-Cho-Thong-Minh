import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:provider/provider.dart';

import 'app/theme/app_theme.dart';
import 'core/config/app_config.dart';
import 'core/network/api_client.dart';
import 'features/auth/data/auth_repository.dart';
import 'features/auth/state/auth_provider.dart';
import 'features/grocery/data/grocery_repository.dart';
import 'features/grocery/state/grocery_provider.dart';
import 'features/admin/data/admin_repository.dart';
import 'features/group/data/group_repository.dart';
import 'features/group/group_picker_screen.dart';
import 'features/group/state/group_provider.dart';
import 'features/home/app_shell.dart';
import 'features/auth/auth_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  const secureStorage = FlutterSecureStorage();
  final apiClient = ApiClient(
    baseUrl: AppConfig.apiBaseUrl,
    storage: secureStorage,
  );
  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(
          create: (_) {
            final auth = AuthProvider(
              repository: AuthRepository(
                apiClient: apiClient,
                storage: secureStorage,
              ),
            );
            apiClient.onSessionInvalid = auth.sessionExpired;
            return auth..restoreSession();
          },
        ),
        ChangeNotifierProvider(
          create: (_) => GroceryProvider(
            repository: GroceryRepository(apiClient: apiClient),
          ),
        ),
        ChangeNotifierProvider(
          create: (_) => GroupProvider(
            repository: GroupRepository(apiClient: apiClient),
          ),
        ),
        Provider(create: (_) => AdminRepository(apiClient: apiClient)),
      ],
      child: const SmartGroceryApp(),
    ),
  );
}

class SmartGroceryApp extends StatelessWidget {
  const SmartGroceryApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Đi chợ thông minh',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      home: const AppGate(),
    );
  }
}

class AppGate extends StatefulWidget {
  const AppGate({super.key});

  @override
  State<AppGate> createState() => _AppGateState();
}

class _AppGateState extends State<AppGate> {
  late final AuthProvider _auth = context.read<AuthProvider>();
  bool _signedIn = false;
  Object? _groupId;

  @override
  void initState() {
    super.initState();
    _signedIn = _auth.status == AuthStatus.authenticated;
    _groupId = _auth.group['id'];
    _auth.addListener(_closePages);
  }

  @override
  void dispose() {
    _auth.removeListener(_closePages);
    super.dispose();
  }

  /// Đăng xuất, rời nhóm hoặc đổi nhóm từ một trang đang mở đè lên (điện thoại): đóng hết các
  /// trang đó, nếu không người dùng kẹt lại ở trang cũ trong khi màn gốc đã đổi. Đồng thời xóa
  /// dữ liệu của nhóm cũ để không hiện nhầm ở nhóm mới.
  void _closePages() {
    final signedIn = _auth.status == AuthStatus.authenticated;
    final groupId = _auth.group['id'];
    final signedOut = _signedIn && !signedIn;
    final left = signedOut || (_groupId != null && groupId != _groupId);
    _signedIn = signedIn;
    _groupId = groupId;
    if (!left) return;
    Navigator.of(context).popUntil((route) => route.isFirst);
    context.read<GroceryProvider>().reset();
    context.read<GroupProvider>().reset(signedOut: signedOut);
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<AuthProvider>(
      builder: (context, auth, _) {
        return switch (auth.status) {
          AuthStatus.initializing => const Scaffold(
              body: Center(child: CircularProgressIndicator()),
            ),
          AuthStatus.authenticated =>
            auth.hasGroup ? const AppShell() : const GroupPickerScreen(),
          AuthStatus.unauthenticated || AuthStatus.error => const AuthScreen(),
        };
      },
    );
  }
}
