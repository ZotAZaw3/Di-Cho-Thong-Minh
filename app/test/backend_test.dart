import 'dart:convert';

import 'package:dicho/api.dart';
import 'package:dicho/backend.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// Server giả: ghi lại mọi request và trả lời theo định dạng { code, message, data } của API IT4788.
class FakeServer {
  final calls = <(String, String, Map<String, dynamic>?)>[];
  final routes = <String, Object? Function(Map<String, dynamic>? body)>{};

  void on(String route, Object? Function(Map<String, dynamic>? body) reply) =>
      routes[route] = reply;

  Api api() {
    final client = MockClient((request) async {
      final path = request.url.path
          .replaceFirst('/it4788/', '')
          .replaceAll(RegExp(r'/$'), '');
      final body = request.body.isEmpty
          ? null
          : jsonDecode(request.body) as Map<String, dynamic>;
      final route = '${request.method} $path';
      calls.add((request.method, path, body));
      final reply = routes[route];
      if (reply == null) {
        return http.Response(
          jsonEncode({'code': '00404', 'message': 'no route $route'}),
          404,
        );
      }
      final data = reply(body);
      if (data is http.Response) return data;
      return http.Response.bytes(
        utf8.encode(
          jsonEncode({'code': '00000', 'message': 'OK', 'data': data}),
        ),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    });
    return Api(client: client, baseUrl: 'http://test/it4788');
  }
}

Map<String, dynamic> fridgeRow(
  int id,
  String food,
  num qty, {
  String? expiry,
  String status = 'fresh',
  int foodId = 1,
  String unit = 'quả',
}) => {
  'id': id,
  'foodId': foodId,
  'foodName': food,
  'categoryName': 'Trứng & sữa',
  'quantity': qty,
  'unitName': unit,
  'expiryDate': expiry,
  'status': status,
  'storageLocation': 'Tủ lạnh',
  'note': null,
};

void main() {
  test('tủ lạnh: đổi tên trường và lọc đồ sắp hết hạn', () async {
    final s = FakeServer()
      ..on(
        'GET fridge',
        (_) => [
          fridgeRow(
            1,
            'Trứng gà',
            10,
            expiry: '2026-12-15',
            status: 'expiring',
          ),
          fridgeRow(2, 'Sữa', 1, status: 'unknown'),
        ],
      );
    final api = s.api();
    final rows = await api.get('fridge') as List;
    expect(rows.first, containsPair('useWithin', '2026-12-15'));
    expect(rows.first, containsPair('location', 'Tủ lạnh'));
    expect(rows.first, containsPair('foodCategoryName', 'Trứng & sữa'));
    expect(rows.last, containsPair('useWithin', ''));
    final due = await api.get('notifications') as List;
    expect(due.map((r) => r['id']), [1]);
  });

  test(
    'dùng một phần thì giảm số lượng, dùng hết thì ghi là đã tiêu thụ',
    () async {
      final s = FakeServer()
        ..on('GET fridge', (_) => [fridgeRow(1, 'Trứng gà', 10)])
        ..on('PUT fridge', (_) => fridgeRow(1, 'Trứng gà', 7.5))
        ..on('DELETE fridge', (_) => null);
      final api = s.api();
      await api.post('fridge/consume', {'itemId': 1, 'quantity': '2,5'});
      expect(s.calls.last.$3, {'itemId': 1, 'newQuantity': 7.5});
      await api.post('fridge/consume', {'itemId': 1, 'quantity': 10});
      expect(s.calls.last.$1, 'DELETE');
      expect(s.calls.last.$3, {'itemId': 1, 'used': true});
    },
  );

  test('tick món đi chợ gọi pick; nhập tủ gọi task/done', () async {
    final s = FakeServer()
      ..on(
        'PUT shopping/task/pick',
        (b) => {
          'id': 5,
          'listId': 1,
          'foodName': 'Cam',
          'status': 'in_progress',
        },
      )
      ..on('PUT shopping/task/done', (_) => {'id': 5, 'status': 'done'})
      ..on('POST shopping/finish', (_) => {'added': 1});
    final api = s.api();
    final t = await api.put('shopping/task', {'taskId': 5, 'purchased': true});
    expect(s.calls.last.$3, {'taskId': 5, 'picked': true});
    expect(t, containsPair('purchased', true));
    expect(t, containsPair('received', false));
    await api.post('shopping/task/5/stock', {
      'useWithin': '2026-12-20',
      'location': 'Ngăn đông',
    });
    expect(s.calls.last.$3, {
      'taskId': 5,
      'done': true,
      'expiryDate': '2026-12-20',
      'storageLocation': 'Ngăn đông',
    });
    await api.post('shopping/1/finish');
    expect(s.calls.last.$2, 'shopping/finish');
  });

  test(
    'rời nhóm khi xóa chính mình, xóa người khác khi là trưởng nhóm',
    () async {
      final s = FakeServer()
        ..on('POST user/group/leave', (_) => null)
        ..on('DELETE user/group', (_) => null);
      final api = s.api()..user = {'id': 1, 'username': 'long', 'groupId': 3};
      await api.delete('user/group', {'username': 'long'});
      expect(s.calls.last.$2, 'user/group/leave');
      await api.delete('user/group', {'username': 'minh'});
      expect(s.calls.last.$1, 'DELETE');
      expect(s.calls.last.$3, {'username': 'minh'});
    },
  );

  test('công thức: tính đủ/thiếu có quy đổi đơn vị và bỏ đồ hết hạn', () {
    final foods = {
      1: {
        'unitName': 'quả',
        'units': [
          {'unitName': 'hộp', 'factor': 10},
        ],
      },
      2: {'unitName': 'kg', 'units': const []},
    };
    final stock = [
      fridgeRow(1, 'Trứng gà', 12),
      fridgeRow(9, 'Cà chua', 1, foodId: 2, status: 'expired', unit: 'kg'),
    ];
    final r = Backend.recipeView(
      {
        'id': 4,
        'name': 'Trứng xào cà chua',
        'servings': 2,
        'htmlContent': '<ol><li>Đánh trứng.</li><li>Xào &amp; nêm.</li></ol>',
        'ingredients': [
          {
            'foodId': 1,
            'foodName': 'Trứng gà',
            'quantity': 1,
            'unitName': 'hộp',
          },
          {
            'foodId': 2,
            'foodName': 'Cà chua',
            'quantity': 200,
            'unitName': 'g',
          },
        ],
      },
      foods,
      stock,
      4,
    );
    final [egg, tomato] = (r['ingredientDetails'] as List).cast<Map>();
    expect(egg['stockRequired'], 20);
    expect(egg['missingQuantity'], 8);
    expect(egg['status'], 'missing');
    expect(tomato['stockRequired'], 0.4);
    expect(tomato['status'], 'expired');
    expect(r['canCook'], false);
    expect(r['availableCount'], 1);
    expect(r['steps'], [
      {'instruction': 'Đánh trứng.'},
      {'instruction': 'Xào & nêm.'},
    ]);
  });

  test(
    'mua phần thiếu: tạo danh sách mới rồi thêm đúng phần còn thiếu',
    () async {
      final s = FakeServer()
        ..on(
          'GET recipe',
          (_) => [
            {
              'id': 4,
              'name': 'Trứng chiên',
              'servings': 1,
              'htmlContent': 'Chiên',
              'ingredients': [
                {
                  'foodId': 1,
                  'foodName': 'Trứng gà',
                  'quantity': 3,
                  'unitName': 'quả',
                },
              ],
            },
          ],
        )
        ..on(
          'GET food',
          (_) => {
            'foods': [
              {'id': 1, 'name': 'Trứng gà', 'unitName': 'quả', 'units': []},
            ],
          },
        )
        ..on('GET fridge', (_) => [fridgeRow(1, 'Trứng gà', 1)])
        ..on('POST shopping', (b) => {'id': 30, 'name': b!['name']})
        ..on('POST shopping/task', (_) => []);
      final api = s.api()..user = {'username': 'long'};
      final result = await api.post('recipe/4/shopping', {'servings': 2});
      expect(result, {'listId': 30, 'added': 1});
      final list = s.calls.firstWhere((c) => c.$2 == 'shopping').$3!;
      expect(list['assignToUsername'], 'long');
      expect(s.calls.last.$3, {
        'listId': 30,
        'tasks': [
          {'foodName': 'Trứng gà', 'quantity': 5, 'unit': 'quả'},
        ],
      });
    },
  );

  test(
    'nấu: bắt đầu tạo món hôm nay, thiếu đồ báo lỗi dễ hiểu, hủy thì xóa',
    () async {
      final s = FakeServer()
        ..on('POST meal', (b) => {'id': 77, ...b!})
        ..on(
          'POST meal/cook',
          (_) => http.Response.bytes(
            utf8.encode(
              jsonEncode({
                'code': '00316',
                'message': 'Thiếu nguyên liệu: Trứng gà. Gửi force=true để vẫn nấu với phần đang có',
              }),
            ),
            400,
          ),
        )
        ..on('DELETE meal', (_) => null);
      final api = s.api();
      final c = await api.post('cooking', {'recipeId': 4, 'servings': 2});
      expect(c['id'], 77);
      expect(s.calls.last.$3, containsPair('note', Backend.cookingNote));
      expect(s.calls.last.$3, containsPair('recipeId', 4));
      await expectLater(
        api.post('cooking/77/complete'),
        throwsA(
          isA<ApiException>().having(
            (e) => e.message,
            'message',
            'Không đủ nguyên liệu còn hạn: Trứng gà.',
          ),
        ),
      );
      await api.post('cooking/77/cancel');
      expect(s.calls.last.$1, 'DELETE');
      expect(s.calls.last.$3, {'planId': 77});
    },
  );

  test('bữa ăn: giữ công thức khi sửa ngày, bỏ liên kết khi đổi món', () async {
    final s = FakeServer()
      ..on(
        'PUT meal',
        (_) => {'id': 1, 'mealTypeCode': 'lunch', 'date': '2026-12-15'},
      );
    final api = s.api();
    await api.put('meal', {
      'planId': 1,
      'newFoodName': 'Trứng chiên',
      'newName': 'trưa',
      'newTimestamp': '2026-12-15',
      'newDishName': 'Trứng chiên',
      'newRecipeId': 4,
    });
    expect(s.calls.last.$3, {
      'planId': 1,
      'newMealType': 'trưa',
      'newDate': '2026-12-15',
      'newMealName': 'Trứng chiên',
    });
    await api.put('meal', {
      'planId': 1,
      'newFoodName': 'Cá',
      'newName': 'trưa',
      'newTimestamp': '2026-12-15',
      'newDishName': '',
      'newRecipeId': null,
    });
    expect(s.calls.last.$3, {
      'planId': 1,
      'newMealType': 'trưa',
      'newDate': '2026-12-15',
      'newRecipeId': null,
      'newFoodName': 'Cá',
    });
  });

  test('báo cáo: tách danh sách đã mua và đã dùng', () async {
    final s = FakeServer()
      ..on(
        'GET report',
        (_) => {
          'from': '2026-12-01',
          'to': '2026-12-14',
          'summary': {},
          'foods': [
            {
              'foodName': 'Cam',
              'unitName': 'kg',
              'purchased': 2,
              'consumed': 0,
            },
            {
              'foodName': 'Táo',
              'unitName': 'kg',
              'purchased': 0,
              'consumed': 1,
            },
          ],
        },
      );
    final r = await s.api().get('report', {
      'from': '2026-12-01',
      'to': '2026-12-14',
    });
    expect(r['purchased'], [
      {'foodName': 'Cam', 'unitName': 'kg', 'quantity': 2},
    ]);
    expect(r['consumed'], [
      {'foodName': 'Táo', 'unitName': 'kg', 'quantity': 1},
    ]);
  });
}
