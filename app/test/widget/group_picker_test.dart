import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:smart_grocery/core/network/api_client.dart';
import 'package:smart_grocery/features/auth/data/auth_repository.dart';
import 'package:smart_grocery/features/auth/state/auth_provider.dart';
import 'package:smart_grocery/features/grocery/data/grocery_repository.dart';
import 'package:smart_grocery/features/grocery/state/grocery_provider.dart';
import 'package:smart_grocery/features/group/data/group_repository.dart';
import 'package:smart_grocery/features/group/group_picker_screen.dart';
import 'package:smart_grocery/features/group/state/group_provider.dart';
import 'package:smart_grocery/features/home/app_shell.dart';
import 'package:smart_grocery/main.dart';

/// Server giả: một người ở nhóm 1, có lời mời vào nhóm 2.
class FakeApi extends ApiClient {
  FakeApi(FlutterSecureStorage storage)
      : super(baseUrl: 'http://127.0.0.1:1', storage: storage);

  final groups = <Map<String, dynamic>>[
    {'id': 1, 'name': 'Nhà nội', 'role': 'leader', 'memberCount': 3},
  ];
  final invitations = <Map<String, dynamic>>[
    {
      'id': 9,
      'group': {'id': 2, 'name': 'Nhà ngoại', 'memberCount': 2},
      'invitedBy': {'name': 'Cô Ba', 'username': 'coba'},
    },
  ];

  /// Các lần gọi dạng "nhóm đang chọn|đường dẫn".
  final calls = <String>[];

  @override
  Future<dynamic> getData(String path,
      {Map<String, dynamic>? queryParameters}) async {
    calls.add('$groupId|$path');
    return switch (path) {
      'user/' => {'email': 'an@nha.vn', 'name': 'An', 'groups': [...groups]},
      'user/invitation/' => {'invitations': [...invitations]},
      'user/group/' => {
          'group': {'id': groupId, 'name': 'x'},
          'members': <dynamic>[],
        },
      _ => <String, dynamic>{},
    };
  }

  @override
  Future<dynamic> postData(String path, {Object? data}) async {
    calls.add('$groupId|$path');
    if (path == 'user/login/') return {'accessToken': 't'};
    if (path.startsWith('user/invitation/')) {
      invitations.clear();
      if (path.contains('accept')) {
        groups.add({
          'id': 2,
          'name': 'Nhà ngoại',
          'role': 'member',
          'memberCount': 3,
        });
      }
    }
    return null;
  }
}

void main() {
  const storage = FlutterSecureStorage();
  late FakeApi api;
  late AuthProvider auth;
  late GroceryProvider grocery;

  void start([Map<String, String> stored = const {}]) {
    FlutterSecureStorage.setMockInitialValues({...stored});
    api = FakeApi(storage);
    auth = AuthProvider(
        repository: AuthRepository(apiClient: api, storage: storage));
    grocery = GroceryProvider(repository: GroceryRepository(apiClient: api));
  }

  Future<void> pumpApp(WidgetTester tester, {Size size = const Size(400, 900)}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: auth),
        ChangeNotifierProvider.value(value: grocery),
        ChangeNotifierProvider(
            create: (_) =>
                GroupProvider(repository: GroupRepository(apiClient: api))),
      ],
      child: const SmartGroceryApp(),
    ));
    await tester.pumpAndSettle();
  }

  Future<void> login(WidgetTester tester) async {
    await auth.login(email: 'an@nha.vn', password: '123456');
    await tester.pumpAndSettle();
  }

  testWidgets('đăng nhập xong phải chọn nhóm, kể cả khi lần trước đã chọn',
      (tester) async {
    start({ApiClient.groupIdKey: '1'});
    await auth.restoreSession();
    await pumpApp(tester);
    await login(tester);
    expect(find.byType(GroupPickerScreen), findsOneWidget);

    await tester.tap(find.text('Nhà nội'));
    await tester.pumpAndSettle();
    expect(find.byType(AppShell), findsOneWidget);
    expect(api.calls, contains('1|user/group/'));
    expect(await storage.read(key: ApiClient.groupIdKey), '1');
  });

  testWidgets('mở lại app thì vào thẳng nhóm dùng lần trước', (tester) async {
    start({ApiClient.accessTokenKey: 't', ApiClient.groupIdKey: '1'});
    await auth.restoreSession();
    await pumpApp(tester);
    expect(find.byType(AppShell), findsOneWidget);
  });

  testWidgets('mở lại app mà đã ra khỏi nhóm lần trước thì phải chọn lại',
      (tester) async {
    start({ApiClient.accessTokenKey: 't', ApiClient.groupIdKey: '5'});
    await auth.restoreSession();
    await pumpApp(tester);
    expect(find.byType(GroupPickerScreen), findsOneWidget);
    expect(api.groupId, isNull);
  });

  testWidgets('chấp nhận lời mời thì có thêm nhóm để chọn', (tester) async {
    start();
    await auth.restoreSession();
    await pumpApp(tester);
    await login(tester);
    expect(find.text('Lời mời (1)'), findsOneWidget);

    await tester.tap(find.text('Chấp nhận'));
    await tester.pumpAndSettle();
    expect(find.text('Chấp nhận'), findsNothing);
    await tester.tap(find.text('Nhà ngoại'));
    await tester.pumpAndSettle();
    expect(auth.group['id'], 2);
    expect(auth.isGroupLeader, isFalse);
  });

  testWidgets('từ chối thì không vào nhóm', (tester) async {
    start();
    await auth.restoreSession();
    await pumpApp(tester);
    await login(tester);
    await tester.tap(find.text('Từ chối'));
    await tester.pumpAndSettle();
    expect(find.text('Nhà ngoại'), findsNothing);
    expect(auth.groups, hasLength(1));
  });

  for (final (name, size) in [
    ('điện thoại', const Size(400, 900)),
    ('máy tính', const Size(1400, 900)),
    ('máy tính bảng', const Size(1000, 900)),
  ]) {
    testWidgets('nút đổi nhóm quay về màn chọn và xóa dữ liệu nhóm cũ ($name)',
        (tester) async {
      start({ApiClient.accessTokenKey: 't', ApiClient.groupIdKey: '1'});
      await auth.restoreSession();
      await pumpApp(tester, size: size);
      grocery.foodUnits = ['kg'];

      final button = find.byTooltip('Đổi nhóm gia đình');
      await tester.tap(
          button.evaluate().isEmpty ? find.text('Đổi nhóm gia đình') : button);
      await tester.pumpAndSettle();
      expect(find.byType(GroupPickerScreen), findsOneWidget);
      expect(grocery.foodUnits, isEmpty);
      expect(api.groupId, isNull);
      expect(await storage.read(key: ApiClient.groupIdKey), isNull);
    });
  }

  testWidgets('mục Lời mời nằm ngay dưới Nhóm gia đình', (tester) async {
    start({ApiClient.accessTokenKey: 't', ApiClient.groupIdKey: '1'});
    await auth.restoreSession();
    await pumpApp(tester, size: const Size(1400, 900));
    expect(AppSection.invitations.index, AppSection.group.index + 1);
    await tester.tap(find.text('Lời mời'));
    await tester.pumpAndSettle();
    expect(find.text('Nhà ngoại'), findsOneWidget);
    expect(find.textContaining('Cô Ba mời bạn'), findsOneWidget);
  });
}
