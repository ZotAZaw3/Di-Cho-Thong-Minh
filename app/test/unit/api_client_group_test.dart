import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_grocery/core/errors/api_exception.dart';
import 'package:smart_grocery/core/network/api_client.dart';

void main() {
  late HttpServer server;
  late ApiClient api;
  late List<String?> sentGroups;
  Completer<void>? hold;

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    sentGroups = [];
    hold = null;
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      sentGroups.add(request.headers.value('X-Group-Id'));
      await hold?.future;
      request.response
        ..headers.contentType = ContentType.json
        ..write(jsonEncode({'code': '00000', 'message': '', 'data': {'ok': true}}));
      await request.response.close();
    });
    api = ApiClient(
        baseUrl: 'http://127.0.0.1:${server.port}',
        storage: const FlutterSecureStorage());
  });

  tearDown(() => server.close(force: true));

  test('gửi nhóm đang chọn ở mọi loại API; chưa chọn thì không gửi', () async {
    await api.getData('fridge/');
    api.groupId = '7';
    await api.getData('fridge/');
    await api.postData('fridge/');
    await api.putData('fridge/');
    await api.deleteData('fridge/');
    expect(sentGroups, [null, '7', '7', '7', '7']);
  });

  test('đổi nhóm trong lúc chờ thì bỏ dữ liệu của nhóm cũ', () async {
    hold = Completer<void>();
    api.groupId = '7';
    final fridge = expectLater(api.getData('fridge/'), throwsA(isA<ApiException>()));
    final profile = expectLater(api.getData('user/'), completion({'ok': true}));
    while (sentGroups.length < 2) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    api.groupId = '8';
    hold!.complete();
    await fridge;
    await profile;
  });
}
