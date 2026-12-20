import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:provider/provider.dart';

import 'app/theme/app_theme.dart';
import 'core/config/app_config.dart';
import 'core/network/api_client.dart';
import 'core/push/push_service.dart';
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
import 'features/more/notifications_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  const secureStorage = FlutterSecureStorage();
  final apiClient = ApiClient(
    baseUrl: AppConfig.apiBaseUrl,
    storage: secureStorage,
  );
  final push = PushService(apiClient: apiClient);
  await push.init();
  runApp(
    MultiProvider(
      providers: [
        Provider.value(value: push),
        ChangeNotifierProvider(
          create: (_) {
            final auth = AuthProvider(
              repository: AuthRepository(
                apiClient: apiClient,
                storage: secureStorage,
              ),
              push: push,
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
  /// Không có trong một số test widget: khi đó bỏ qua thông báo đẩy.
  late final PushService? _push = context.read<PushService?>();
  bool _signedIn = false;
  Object? _groupId;

  /// Đã chạm thông báo nhưng chưa vào nhóm nào: mở hộp thư ngay khi vào nhóm.
  bool _openInboxWhenReady = false;

  @override
  void initState() {
    super.initState();
    _signedIn = _auth.status == AuthStatus.authenticated;
    _groupId = _auth.group['id'];
    _auth.addListener(_closePages);
    _auth.addListener(_openPendingInbox);
    final push = _push;
    if (push != null) {
      push.onForegroundMessage = _showForegroundMessage;
      push.onOpened = (_) => _openInbox();
      if (push.takeOpenedMessage() != null) _openInboxWhenReady = true;
    }
  }

  @override
  void dispose() {
    _auth.removeListener(_closePages);
    _auth.removeListener(_openPendingInbox);
    _push?.onForegroundMessage = null;
    _push?.onOpened = null;
    super.dispose();
  }

  /// App đang mở thì Android không tự hiện thông báo: báo bằng thanh dưới màn hình
  /// và cập nhật số trên chuông.
  void _showForegroundMessage(RemoteMessage message) {
    if (!mounted) return;
    if (_auth.hasGroup) context.read<GroceryProvider>().loadNotifications();
    final title = message.notification?.title ?? 'Thông báo mới';
    final body = message.notification?.body;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(body == null ? title : '$title\n$body'),
        duration: const Duration(seconds: 6),
        action: SnackBarAction(label: 'Xem', onPressed: _openInbox),
      ),
    );
  }

  void _openInbox() {
    if (!mounted) return;
    if (!_auth.hasGroup) {
      _openInboxWhenReady = true;
      return;
    }
    _openInboxWhenReady = false;
    Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => const NotificationsScreen()))
        .then((_) {
      if (mounted) context.read<GroceryProvider>().loadNotifications();
    });
  }

  void _openPendingInbox() {
    if (_openInboxWhenReady && _auth.hasGroup) {
      _openInboxWhenReady = false;
      WidgetsBinding.instance.addPostFrameCallback((_) => _openInbox());
    }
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
