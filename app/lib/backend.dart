import 'dart:typed_data';

import 'api.dart';

/// Ảnh gửi lên server dạng multipart.
class Upload {
  const Upload(this.bytes, this.mime, this.filename);
  final Uint8List bytes;
  final String mime, filename;

  /// Đổi `data:image/png;base64,...` (ảnh chọn từ máy) thành tệp gửi lên.
  static Upload? fromDataUri(Object? value) {
    if (value is! String || !value.startsWith('data:image/')) return null;
    final data = Uri.tryParse(value)?.data;
    if (data == null) return null;
    final mime = data.mimeType;
    return Upload(data.contentAsBytes(), mime, 'photo.${mime.split('/').last}');
  }
}

typedef Json = Map<String, dynamic>;

/// Bộ dịch giữa giao diện (đường dẫn, tên trường của nhánh dicho) và API IT4788 của server.
///
/// Màn hình vẫn gọi `api.get('fridge')`, `api.post('cooking', ...)`... như thiết kế gốc;
/// lớp này gọi đúng API của server rồi đổi dữ liệu về dạng màn hình đang đọc.
/// Những phần server không có (nhãn công thức, độ khó, hẹn giờ từng bước) trả rỗng để
/// giao diện tự ẩn; phần tính được từ dữ liệu sẵn có (đủ/thiếu nguyên liệu, mua phần thiếu,
/// lịch sử nấu) được tính ngay tại đây.
class Backend {
  Backend(this.api);
  final Api api;

  /// Email đang chờ xác minh (server nhận email thay cho mã phiên xác minh).
  String? _pendingEmail;

  static const cookingNote = 'Nấu từ trang Công thức';
  static const _slots = {'breakfast': 'sáng', 'lunch': 'trưa', 'dinner': 'tối'};
  static const storageLabels = ['Tủ lạnh', 'Ngăn đông', 'Tủ bếp'];

  /// Server chưa lưu độ khó, hẹn giờ từng bước và ảnh công thức bằng link:
  /// tạm ẩn các ô này trong trình sửa công thức.
  static const recipeExtras = false;

  Future<dynamic> _raw(
    String method,
    String path, {
    Json? data,
    Map<String, String>? query,
    Upload? file,
  }) => api.raw(method, path, data: data, query: query, file: file);

  Never _unsupported(String method, String path) =>
      throw ApiException('Chức năng chưa được hỗ trợ ($method $path).');

  Future<dynamic> handle(
    String method,
    String path, {
    Json? data,
    Map<String, String>? query,
  }) async {
    final body = data ?? <String, dynamic>{};
    final route = '$method $path';
    final recipe = RegExp(r'^recipe/(\d+)(?:/(favorite|shopping))?$')
        .firstMatch(path);
    if (recipe != null) {
      return _recipeById(method, int.parse(recipe[1]!), recipe[2], body, query);
    }
    final cooking = RegExp(r'^cooking/(\d+)/(complete|cancel)$')
        .firstMatch(path);
    if (cooking != null && method == 'POST') {
      return _finishCooking(int.parse(cooking[1]!), cooking[2]!);
    }
    final stock = RegExp(r'^shopping/task/(\d+)/stock$').firstMatch(path);
    if (stock != null && method == 'POST') {
      return _receive(int.parse(stock[1]!), body);
    }
    final listAction = RegExp(r'^shopping/(\d+)/(copy|finish)$')
        .firstMatch(path);
    if (listAction != null && method == 'POST') {
      final id = int.parse(listAction[1]!);
      if (listAction[2] == 'copy') {
        return _list(
          await _raw(
            'POST',
            'shopping/copy',
            data: {'listId': id, 'date': ?body['date']},
          ),
        );
      }
      return _raw('POST', 'shopping/finish', data: {'listId': id});
    }

    switch (route) {
      // ----- Tài khoản -----
      case 'POST user/login':
        final session = Json.from(await _raw('POST', 'user/login', data: body));
        return {...session, 'user': user(session['user'] as Map)};
      case 'POST user/logout':
        return _raw('POST', 'user/logout', data: body);
      case 'POST user':
        _pendingEmail = body['email'] as String?;
        final r = Json.from(await _raw('POST', 'user', data: body));
        return {
          'token': r['token'],
          'email': body['email'],
          'verified': r['needVerification'] == false,
        };
      case 'POST user/send-verification-code':
        _pendingEmail = body['email'] as String?;
        await _raw('POST', 'user/send-verification-code', data: body);
        return {'token': null, 'email': body['email']};
      case 'POST user/verify-email':
        return _raw(
          'POST',
          'user/verify-email',
          data: {
            'code': body['code'],
            if (body['token'] != null)
              'token': body['token']
            else
              'email': ?(body['email'] ?? _pendingEmail),
          },
        );
      case 'GET user':
        return user(await _raw('GET', 'user') as Map);
      case 'PUT user':
        final photo = Upload.fromDataUri(body['image']);
        final fields = Json.from(body)..remove('image');
        return user(
          await _raw('PUT', 'user', data: fields, file: photo) as Map,
        );
      case 'POST user/change-password':
        await _raw('POST', 'user/change-password', data: body);
        // Đổi mật khẩu có thể làm token cũ hết hiệu lực: đăng nhập lại bằng mật khẩu mới.
        final email = api.user['email'] as String?;
        if (email != null) {
          await api.login(email, body['newPassword'] as String);
        }
        return null;
      case 'DELETE user':
        return _raw('DELETE', 'user', data: body);

      // ----- Nhóm gia đình -----
      case 'GET user/group':
        if (api.user['groupId'] == null) return <Json>[];
        final g = Json.from(await _raw('GET', 'user/group'));
        return [for (final m in g['members'] as List) _member(m as Map)];
      case 'POST user/group':
        return _raw('POST', 'user/group', data: body);
      case 'POST user/group/add':
        return _raw('POST', 'user/group/add', data: body);
      case 'DELETE user/group':
        final me =
            body['username'] == api.user['username'] ||
            body['username'] == api.user['email'];
        return me
            ? _raw('POST', 'user/group/leave')
            : _raw(
                'DELETE',
                'user/group',
                data: {'username': body['username']},
              );
      case 'POST user/device':
        return _raw(
          'PUT',
          'user/device',
          data: {'token': body['token'], 'platform': 'android'},
        );
      case 'DELETE user/device':
        // Server chưa có API gỡ thiết bị; token cũ hết hạn sẽ bị Firebase bỏ qua.
        return null;

      // ----- Danh mục, thực phẩm -----
      case 'GET food/category':
      case 'GET food/unit':
        return _raw('GET', path);
      case 'GET food':
        return [for (final f in await _foods()) food(f)];
      case 'POST food':
      case 'PUT food':
      case 'POST admin/food':
      case 'PUT admin/food':
        final photo = Upload.fromDataUri(body['image']);
        final fields = Json.from(body)
          ..remove('image')
          ..remove('groupId');
        if (fields['foodCategoryName'] != null) {
          fields['categoryName'] = fields.remove('foodCategoryName');
        }
        final target = path.startsWith('admin/') ? 'admin/food' : 'food';
        final r = await _raw(method, target, data: fields, file: photo);
        return r is Map ? food(r) : r;
      case 'DELETE food':
      case 'DELETE admin/food':
        return _raw(
          'DELETE',
          path.startsWith('admin/') ? 'admin/food' : 'food',
          data: {'name': body['name']},
        );

      // ----- Tủ lạnh -----
      case 'GET fridge':
        return [for (final i in await _fridge()) fridgeItem(i)];
      case 'GET notifications':
        return [
          for (final i in await _fridge())
            if (i['status'] == 'expiring') fridgeItem(i),
        ];
      case 'POST fridge':
        return fridgeItem(
          await _raw(
            'POST',
            'fridge',
            data: {
              'foodName': body['foodName'],
              'quantity': body['quantity'],
              if (_text(body['useWithin']) != null)
                'expiryDate': body['useWithin'],
              'storageLocation': ?_text(body['location']),
              'note': ?_text(body['note']),
            },
          ) as Map,
        );
      case 'PUT fridge':
        return fridgeItem(
          await _raw(
            'PUT',
            'fridge',
            data: {
              'itemId': body['itemId'],
              'newFoodName': ?body['newFoodName'],
              'newQuantity': ?body['newQuantity'],
              if (body.containsKey('newUseWithin'))
                'newExpiryDate': _text(body['newUseWithin']),
              'newStorageLocation': ?_text(body['newLocation']),
              if (body.containsKey('newNote'))
                'newNote': _text(body['newNote']),
            },
          ) as Map,
        );
      case 'POST fridge/consume':
        return _consume(body);
      case 'DELETE fridge':
        return _raw(
          'DELETE',
          'fridge',
          data: {
            'itemId': ?body['itemId'],
            if (body['itemId'] == null) 'foodName': body['foodName'],
            'used': ?body['used'],
          },
        );

      // ----- Đi chợ -----
      case 'GET shopping':
        return [for (final l in await _lists()) _list(l)];
      case 'GET shopping/task':
        return [
          for (final l in await _lists())
            for (final t in l['tasks'] as List) task(t as Map),
        ];
      case 'POST shopping':
        // Không chọn người đi chợ thì giao cho chính người tạo (như thiết kế gốc).
        return _list(
          await _raw(
            'POST',
            'shopping',
            data: {
              ...body,
              'assignToUsername':
                  body['assignToUsername'] ?? api.user['username'],
            },
          ),
        );
      case 'PUT shopping':
        return _list(await _raw('PUT', 'shopping', data: body));
      case 'DELETE shopping':
        return _raw('DELETE', 'shopping', data: {'listId': body['listId']});
      case 'POST shopping/task':
        final r = await _raw('POST', 'shopping/task', data: body);
        return r is List ? [for (final t in r) task(t as Map)] : r;
      case 'PUT shopping/task':
        if (body.containsKey('purchased') &&
            !body.containsKey('newFoodName') &&
            !body.containsKey('newQuantity')) {
          return task(
            await _raw(
              'PUT',
              'shopping/task/pick',
              data: {
                'taskId': body['taskId'],
                'picked': body['purchased'] == true,
              },
            ) as Map,
          );
        }
        return task(
          await _raw(
            'PUT',
            'shopping/task',
            data: {
              'taskId': body['taskId'],
              'newFoodName': ?body['newFoodName'],
              'newQuantity': ?body['newQuantity'],
            },
          ) as Map,
        );
      case 'DELETE shopping/task':
        return _raw(
          'DELETE',
          'shopping/task',
          data: {'taskId': body['taskId']},
        );

      // ----- Bữa ăn -----
      case 'GET meal':
        final date = query?['date'];
        final rows = date != null
            ? await _raw('GET', 'meal', query: {'date': date}) as List
            : await _meals();
        return [for (final m in rows) meal(m as Map)];
      case 'POST meal':
        return meal(await _raw('POST', 'meal', data: _mealInput(body)) as Map);
      case 'PUT meal':
        return meal(await _raw('PUT', 'meal', data: _mealUpdate(body)) as Map);
      case 'DELETE meal':
        return _raw('DELETE', 'meal', data: {'planId': body['planId']});

      // ----- Công thức, nấu ăn -----
      case 'GET recipe/categories':
        return <Json>[];
      case 'GET recipe':
        return _recipes(query);
      case 'GET recipe/suggestions':
        final all = await _recipes(query);
        int ready(Json r) => r['canCook'] == true ? 0 : 1;
        return all.where((r) => (r['availableCount'] as int) > 0).toList()
          ..sort(
            (a, b) => ready(a) != ready(b)
                ? ready(a) - ready(b)
                : '${a['expiryPriority'] ?? '9999'}'.compareTo(
                    '${b['expiryPriority'] ?? '9999'}',
                  ),
          );
      case 'POST recipe':
        await _raw('POST', 'recipe', data: _recipeInput(body, false));
        return null;
      case 'PUT recipe':
        await _raw('PUT', 'recipe', data: _recipeInput(body, true));
        return null;
      case 'DELETE recipe':
        return _raw('DELETE', 'recipe', data: {'recipeId': body['recipeId']});
      case 'GET cooking':
        return _cookingHistory();
      case 'POST cooking':
        return _startCooking(body);

      // ----- Thống kê -----
      case 'GET report':
        final r = Json.from(await _raw('GET', 'report', query: query));
        final foods = (r['foods'] as List).cast<Map>();
        List<Json> pick(String key) => [
          for (final f in foods)
            if ((f[key] as num? ?? 0) > 0)
              {
                'foodName': f['foodName'],
                'unitName': f['unitName'],
                'quantity': f[key],
              },
        ];
        return {
          'from': r['from'],
          'to': r['to'],
          'purchased': pick('purchased'),
          'consumed': pick('consumed'),
          'discarded': pick('discarded'),
          'summary': r['summary'],
        };

      // ----- Quản trị -----
      case 'GET admin/users':
        final r = Json.from(
          await _raw('GET', 'admin/user', query: {'limit': '200'}),
        );
        return [
          for (final u in r['users'] as List)
            {...user(u as Map), 'verified': true},
        ];
      case 'PUT admin/users':
        return _raw(
          'PUT',
          'admin/user',
          data: {
            'userId': body['id'],
            'status': body['active'] == true ? 'active' : 'blocked',
          },
        );
      case 'GET admin/families':
        // Server quản lý một danh mục thực phẩm chung cho mọi gia đình.
        final foods = await _raw('GET', 'admin/food') as List;
        return [
          {'id': 0, 'leaderName': 'Danh mục chung', 'foodCount': foods.length},
        ];
      case 'GET admin/food':
        return [
          for (final f in await _raw('GET', 'admin/food') as List)
            food(f as Map),
        ];
      case 'GET admin/settings':
        final rows = (await _raw('GET', 'admin/config') as List).cast<Map>();
        final days = rows.firstWhere(
          (r) => r['name'] == 'expiryDays',
          orElse: () => {'value': 3},
        );
        return [
          {'name': 'expiryReminderDays', 'value': '${days['value']}'},
        ];
      case 'PUT admin/settings':
        return _raw(
          'PUT',
          'admin/config',
          data: {
            'expiryDays': int.tryParse('${body['value']}') ?? body['value'],
          },
        );
      case 'GET admin/logs':
        final r = Json.from(
          await _raw('GET', 'admin/logs', query: {'limit': '200'}),
        );
        return [
          for (final l in (r['logs'] as List).cast<Map>())
            {
              'time': _utcText(l['createdAt']),
              'method': l['method'],
              'path': '${l['path']}'.replaceFirst(RegExp(r'^/[^/]+/'), ''),
              'username': l['email'],
              'status': l['status'],
            },
        ];
      case 'GET admin/category':
      case 'GET admin/unit':
      case 'POST admin/category':
      case 'PUT admin/category':
      case 'DELETE admin/category':
        return _raw(method, path, data: data, query: query);
      case 'POST admin/unit':
      case 'DELETE admin/unit':
        return _raw(
          method,
          path,
          data: {'name': body['unitName'] ?? body['name']},
        );
      case 'PUT admin/unit':
        return _raw(method, path, data: body);
    }
    _unsupported(method, path);
  }

  // ===================== Chuyển dữ liệu server → giao diện =====================

  static String? _text(Object? v) {
    final s = v?.toString().trim() ?? '';
    return s.isEmpty ? null : s;
  }

  static String _utcText(Object? iso) {
    final d = DateTime.tryParse('$iso')?.toUtc();
    if (d == null) return '';
    return d.toIso8601String().substring(0, 19).replaceFirst('T', ' ');
  }

  static String _day(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  static num _round(num n) => (n * 1000).round() / 1000;

  static Json user(Map u) {
    final group = u['group'] as Map?;
    return {
      'id': u['id'],
      'name': u['name'] ?? u['fullName'],
      'username': u['username'] ?? u['email'],
      'hasUsername': u['username'] != null,
      'email': u['email'],
      'image': u['avatarUrl'],
      'role': u['role'],
      'active': u['status'] != 'blocked',
      'language': u['language'],
      'groupId': group?['id'],
      'groupName': group?['name'],
      'isLeader': group?['role'] == 'leader',
    };
  }

  static Json _member(Map m) => {
    'id': m['id'],
    'name': m['name'],
    'username': m['username'] ?? m['email'],
    'email': m['email'],
    'image': m['avatarUrl'],
    'isLeader': m['role'] == 'leader',
  };

  static Json food(Map f) => {
    'id': f['id'],
    'name': f['name'],
    'foodCategoryName': f['categoryName'],
    'unitName': f['unitName'],
    'image': f['imageUrl'],
    'units': f['units'] ?? const [],
    'isGlobal': f['isGlobal'],
  };

  static Json fridgeItem(Map i) => {
    'id': i['id'],
    'foodId': i['foodId'],
    'foodName': i['foodName'],
    'foodCategoryName': i['categoryName'],
    'unitName': i['unitName'],
    'quantity': i['quantity'],
    'useWithin': i['expiryDate'] ?? '',
    'expiryDate': i['expiryDate'],
    'status': i['status'],
    'location': i['storageLocation'] ?? '',
    'note': i['note'] ?? '',
    'image': i['imageUrl'],
  };

  static Json task(Map t) => {
    'id': t['id'],
    'listId': t['listId'],
    'foodId': t['foodId'],
    'foodName': t['foodName'],
    'unitName': t['unitName'],
    'quantity': t['quantity'],
    'purchased': t['status'] != 'todo',
    'received': t['status'] == 'done',
  };

  static Json _list(dynamic value) {
    final l = value as Map;
    final assignee = l['assignee'] as Map?;
    return {
      'id': l['id'],
      'name': l['name'],
      'assigneeId': assignee?['id'],
      'creatorId': (l['createdBy'] as Map?)?['id'],
      'assignToUsername': assignee == null ? '' : (assignee['username'] ?? ''),
      'assigneeName': assignee?['name'] ?? '',
      'date': l['date'],
      'note': l['note'] ?? '',
      'status': l['status'],
    };
  }

  static Json meal(Map m) => {
    'id': m['id'],
    'foodId': m['foodId'],
    'foodName': m['foodName'] ?? m['recipeName'] ?? m['mealName'],
    'name': _slots[m['mealTypeCode']] ?? 'tối',
    'timestamp': m['date'],
    'recipeId': m['recipeId'],
    'dishName': m['mealName'] ?? '',
    'servings': m['servings'],
    'status': m['status'],
    'note': m['note'],
  };

  // ===================== Gọi server =====================

  Future<List<Map>> _foods() async {
    final r = await _raw('GET', 'food');
    return (r is Map ? r['foods'] as List : r as List).cast<Map>();
  }

  Future<List<Map>> _fridge() async =>
      (await _raw('GET', 'fridge') as List).cast<Map>();

  Future<List<Map>> _lists() async =>
      (await _raw('GET', 'shopping') as List).cast<Map>();

  /// Server cho xem tối đa 62 ngày mỗi lần: lấy 2 tháng trước và 2 tháng tới.
  Future<List<dynamic>> _meals() async {
    final now = DateTime.now();
    DateTime at(int days) => DateTime(now.year, now.month, now.day + days);
    final parts = await Future.wait([
      _raw('GET', 'meal', query: {'from': _day(at(-61)), 'to': _day(at(0))}),
      _raw('GET', 'meal', query: {'from': _day(at(1)), 'to': _day(at(62))}),
    ]);
    return [...parts[0] as List, ...parts[1] as List];
  }

  Future<dynamic> _consume(Json body) async {
    final item = (await _fridge()).firstWhere(
      (i) => i['id'] == body['itemId'],
      orElse: () =>
          throw const ApiException('Không tìm thấy thực phẩm trong tủ lạnh.'),
    );
    final have = (item['quantity'] as num).toDouble();
    final used =
        double.tryParse('${body['quantity']}'.replaceAll(',', '.')) ?? 0;
    if (used <= 0) throw const ApiException('Số lượng đã dùng phải lớn hơn 0.');
    final left = _round(have - used);
    if (left <= 0) {
      // Dùng hết: server ghi là đã tiêu thụ (không phải bỏ đi).
      await _raw(
        'DELETE',
        'fridge',
        data: {'itemId': item['id'], 'used': true},
      );
    } else {
      // Giảm số lượng: server tự ghi phần giảm là đã tiêu thụ.
      await _raw(
        'PUT',
        'fridge',
        data: {'itemId': item['id'], 'newQuantity': left},
      );
    }
    return {
      'id': item['id'],
      'consumed': used,
      'remaining': left < 0 ? 0 : left,
    };
  }

  Future<dynamic> _receive(int taskId, Json body) async {
    await _raw(
      'PUT',
      'shopping/task/done',
      data: {
        'taskId': taskId,
        'done': true,
        if (_text(body['useWithin']) != null) 'expiryDate': body['useWithin'],
        'storageLocation': ?_text(body['location']),
      },
    );
    return {'received': true};
  }

  Json _mealInput(Json body) {
    final recipeId = body['recipeId'];
    return {
      'date': body['timestamp'],
      'mealType': body['name'],
      'mealName': ?_text(body['dishName']),
      if (recipeId != null)
        'recipeId': recipeId
      else
        'foodName': ?_text(body['foodName']),
      'servings': ?body['servings'],
      'note': ?body['note'],
    };
  }

  Json _mealUpdate(Json body) {
    final hasRecipe = body.containsKey('newRecipeId');
    final recipeId = body['newRecipeId'];
    return {
      'planId': body['planId'],
      'newMealType': ?body['newName'],
      'newDate': ?body['newTimestamp'],
      'newMealName': ?_text(body['newDishName']),
      // Giữ công thức: không gửi thực phẩm (để server không bỏ liên kết công thức).
      if (hasRecipe && recipeId == null) ...{
        'newRecipeId': null,
        'newFoodName': ?_text(body['newFoodName']),
      },
      if (!hasRecipe) 'newFoodName': ?_text(body['newFoodName']),
    };
  }

  // ===================== Công thức =====================

  static String _escape(String s) => s
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;');

  static String _unescape(String s) => s
      .replaceAll('&nbsp;', ' ')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .replaceAll('&#39;', "'")
      .replaceAll('&amp;', '&');

  /// Nội dung công thức trên server là HTML (`<ol><li>…`) → danh sách bước.
  static List<String> stepsOf(String? html) {
    if (html == null) return const [];
    final text = html
        .replaceAll(
          RegExp(r'</(li|p|div|h\d)>|<br\s*/?>', caseSensitive: false),
          '\n',
        )
        .replaceAll(RegExp(r'<[^>]*>'), '');
    return _unescape(text)
        .split('\n')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
  }

  static String _stepsHtml(List<String> steps) =>
      '<ol>${steps.map((s) => '<li>${_escape(s)}</li>').join()}</ol>';

  /// Hệ số đổi `unitName` sang đơn vị gốc của thực phẩm (null = không đổi được).
  static double? factor(Map? food, String? unitName) {
    if (food == null || unitName == null) return null;
    final base = '${food['unitName']}'.toLowerCase();
    final unit = unitName.toLowerCase();
    if (unit == base) return 1;
    for (final u in (food['units'] as List? ?? const []).cast<Map>()) {
      if ('${u['unitName']}'.toLowerCase() == unit) {
        return (u['factor'] as num).toDouble();
      }
    }
    const metric = {
      'g': ('m', 1.0),
      'kg': ('m', 1000.0),
      'ml': ('v', 1.0),
      'l': ('v', 1000.0),
      'lít': ('v', 1000.0),
    };
    final a = metric[unit], b = metric[base];
    if (a != null && b != null && a.$1 == b.$1) return a.$2 / b.$2;
    return null;
  }

  Future<List<Json>> _recipes(Map<String, String>? query, {int? onlyId}) async {
    final results = await Future.wait([
      _raw('GET', 'recipe', query: {'foodId': ?query?['foodId']}),
      _foods(),
      _fridge(),
    ]);
    final foods = {for (final f in results[1] as List<Map>) f['id']: f};
    final stock = results[2] as List<Map>;
    final servings = int.tryParse(query?['servings'] ?? '');
    final list = [
      for (final r in (results[0] as List).cast<Map>())
        if (onlyId == null || r['id'] == onlyId)
          recipeView(r, foods, stock, servings),
    ];
    final q = query?['q']?.trim().toLowerCase() ?? '';
    return list
        .where(
          (r) =>
              q.isEmpty ||
              [
                r['name'],
                ...r['ingredients'] as List,
              ].join(' ').toLowerCase().contains(q),
        )
        .where((r) => query?['favorite'] != 'true' || r['favorite'] == true)
        .where((r) => query?['ready'] != 'true' || r['canCook'] == true)
        .toList();
  }

  /// Công thức kèm tình trạng từng nguyên liệu so với tủ lạnh (đồ hết hạn không tính).
  static Json recipeView(
    Map r,
    Map<dynamic, Map> foods,
    List<Map> stock,
    int? wanted,
  ) {
    final base = (r['servings'] as num?)?.toDouble();
    final selected = wanted ?? base?.round();
    final scale = base != null && base > 0 && selected != null
        ? selected / base
        : 1.0;
    final details = <Json>[];
    for (final g in (r['ingredients'] as List? ?? const []).cast<Map>()) {
      final food = foods[g['foodId']];
      final qty = g['quantity'] == null
          ? null
          : _round((g['quantity'] as num) * scale);
      final f = factor(food, g['unitName'] as String?);
      final required = qty == null || f == null ? null : _round(qty * f);
      final lots = stock.where((s) => s['foodId'] == g['foodId']).toList();
      final fresh = lots.where((s) => s['status'] != 'expired');
      final available = _round(
        fresh.fold<num>(0, (sum, s) => sum + (s['quantity'] as num)),
      );
      final expired = fresh.isEmpty && lots.isNotEmpty;
      final dates =
          fresh.map((s) => s['expiryDate']).whereType<String>().toList()
            ..sort();
      final optional = g['optional'] == true;
      final status = required == null
          ? 'unknown'
          : expired
          ? 'expired'
          : available + 0.000001 >= required || optional
          ? 'enough'
          : 'missing';
      details.add({
        'foodId': g['foodId'],
        'foodName': g['foodName'],
        'quantity': qty,
        'unitName': g['unitName'],
        'stockUnit': food?['unitName'] ?? g['unitName'],
        'stockRequired': required,
        'availableQuantity': available,
        'missingQuantity': required == null
            ? null
            : _round(
                optional ? 0 : (required - available).clamp(0, double.infinity),
              ),
        'useWithin': dates.isEmpty ? null : dates.first,
        'status': status,
        'present': available > 0,
        'optional': optional,
      });
    }
    final quantified =
        base != null &&
        details.isNotEmpty &&
        details.every((i) => (i['quantity'] as num? ?? 0) > 0);
    final compatible = details.every((i) => i['stockRequired'] != null);
    final present = details.where((i) => i['present'] == true).toList();
    final soonest =
        present.map((i) => i['useWithin']).whereType<String>().toList()..sort();
    final image = r['imageUrl'] as String?;
    final html = r['htmlContent'] as String?;
    final steps = stepsOf(html);
    return {
      'id': r['id'],
      'name': r['name'],
      'foodName': details.isEmpty ? '' : details.first['foodName'],
      'description': r['description'] ?? '',
      'htmlContent': steps.join('\n'),
      'servings': base?.round(),
      'selectedServings': selected,
      'prepMinutes': r['prepMinutes'],
      'cookMinutes': r['cookMinutes'],
      'difficulty': null,
      'ingredients': [for (final i in details) i['foodName']],
      'ingredientDetails': details,
      'ingredientCount': details.length,
      'availableCount': present.length,
      'missingIngredients': [
        for (final i in details)
          if (i['present'] != true) i['foodName'],
      ],
      'quantified': quantified,
      'compatibleUnits': compatible,
      'canCook':
          quantified &&
          compatible &&
          details.every((i) => i['status'] == 'enough'),
      'favorite': r['isFavorite'] == true,
      'isGlobal': r['isGlobal'] == true,
      'expiryPriority': soonest.isEmpty ? null : soonest.first,
      'steps': [
        for (final s in steps) {'instruction': s},
      ],
      'images': image == null
          ? const []
          : [
              {'url': image, 'alt_text': r['name']},
            ],
      'categories': const [],
    };
  }

  Json _recipeInput(Json body, bool update) {
    String k(String key) =>
        update ? 'new${key[0].toUpperCase()}${key.substring(1)}' : key;
    final details = body[k('ingredientDetails')] as List?;
    final names = body[k('ingredients')] as List?;
    final steps = body[k('steps')] as List?;
    final text = body[k('htmlContent')] as String?;
    final lines = steps != null
        ? [for (final s in steps) s is Map ? '${s['instruction']}' : '$s']
        : text
              ?.split('\n')
              .map((s) => s.trim())
              .where((s) => s.isNotEmpty)
              .toList();
    final ingredients = details != null
        ? [
            for (final i in details.cast<Map>())
              {
                'foodName': i['foodName'],
                'quantity':
                    ?(i['quantity'] == null || '${i['quantity']}'.isEmpty
                    ? null
                    : i['quantity']),
                'unit': ?i['unitName'],
              },
          ]
        : names?.map((n) => {'foodName': n}).toList();
    return {
      if (update) 'recipeId': body['recipeId'],
      k('name'): ?body[k('name')],
      k('description'): ?_text(body[k('description')]),
      if (lines != null && lines.isNotEmpty)
        k('htmlContent'): _stepsHtml(lines),
      k('servings'): ?body[k('servings')],
      k('prepMinutes'): ?body[k('prepMinutes')],
      k('cookMinutes'): ?body[k('cookMinutes')],
      k('ingredients'): ?ingredients,
    };
  }

  Future<dynamic> _recipeById(
    String method,
    int id,
    String? action,
    Json body,
    Map<String, String>? query,
  ) async {
    if (action == 'favorite') {
      await _raw(
        method == 'PUT' ? 'POST' : 'DELETE',
        'recipe/favorite',
        data: {'recipeId': id},
      );
      return {'favorite': method == 'PUT'};
    }
    final servings = action == 'shopping'
        ? '${body['servings'] ?? ''}'
        : query?['servings'];
    final found = await _recipes({'servings': ?servings}, onlyId: id);
    if (found.isEmpty) {
      throw const ApiException('Không tìm thấy công thức.', status: 404);
    }
    final r = found.first;
    if (action == null && method == 'GET') return r;
    if (action != 'shopping' || method != 'POST') {
      _unsupported(method, 'recipe/$id/$action');
    }

    // Mua phần thiếu: thêm vào danh sách có sẵn hoặc tạo danh sách mới.
    if (r['compatibleUnits'] != true) {
      throw const ApiException(
        'Có nguyên liệu dùng đơn vị chưa đổi được sang đơn vị trong tủ. Hãy sửa định lượng trước.',
      );
    }
    final missing = (r['ingredientDetails'] as List)
        .cast<Json>()
        .where((i) => (i['missingQuantity'] as num? ?? 0) > 0)
        .toList();
    if (missing.isEmpty) return {'listId': null, 'added': 0};
    var listId = body['listId'];
    if (listId == null) {
      final list = await _raw(
        'POST',
        'shopping',
        data: {
          'name': 'Nguyên liệu: ${r['name']}',
          'date': _day(DateTime.now()),
          'assignToUsername': api.user['username'],
        },
      ) as Map;
      listId = list['id'];
    }
    await _raw(
      'POST',
      'shopping/task',
      data: {
        'listId': listId,
        'tasks': [
          for (final i in missing)
            {
              'foodName': i['foodName'],
              'quantity': i['missingQuantity'],
              'unit': i['stockUnit'],
            },
        ],
      },
    );
    return {'listId': listId, 'added': missing.length};
  }

  // ===================== Nấu ăn (dựa trên lịch ăn + meal/cook) =====================

  static String _slotNow() {
    final h = DateTime.now().hour;
    return h < 10
        ? 'breakfast'
        : h < 15
        ? 'lunch'
        : 'dinner';
  }

  Future<dynamic> _startCooking(Json body) async {
    // "Bắt đầu nấu" = thêm món vào bữa hiện tại hôm nay; "Đã nấu xong" gọi meal/cook để trừ tủ.
    final m = await _raw(
      'POST',
      'meal',
      data: {
        'date': _day(DateTime.now()),
        'mealType': _slotNow(),
        'recipeId': body['recipeId'],
        'servings': ?body['servings'],
        'note': cookingNote,
      },
    ) as Map;
    return {'id': m['id'], 'status': 'started', 'recipe_id': body['recipeId']};
  }

  Future<dynamic> _finishCooking(int planId, String action) async {
    if (action == 'cancel') {
      await _raw('DELETE', 'meal', data: {'planId': planId});
      return {'id': planId, 'status': 'cancelled'};
    }
    try {
      await _raw('POST', 'meal/cook', data: {'planId': planId});
    } on ApiException catch (e) {
      if (e.status == 400 && e.message.startsWith('Thiếu nguyên liệu')) {
        final names = e.message
            .split('.')
            .first
            .replaceFirst('Thiếu nguyên liệu: ', '');
        throw ApiException(
          'Không đủ nguyên liệu còn hạn: $names.',
          status: 409,
          code: e.code,
        );
      }
      rethrow;
    }
    return {'id': planId, 'status': 'completed'};
  }

  Future<List<Json>> _cookingHistory() async {
    final rows = (await _meals()).cast<Map>().where(
      (m) =>
          m['recipeId'] != null &&
          (m['status'] == 'cooked' || m['note'] == cookingNote),
    );
    final today = _day(DateTime.now());
    return [
      for (final m in rows)
        if (m['status'] == 'cooked' ||
            (m['date'] as String).compareTo(today) <= 0)
          {
            'id': m['id'],
            'recipe_id': m['recipeId'],
            'recipe_name': m['recipeName'] ?? m['mealName'],
            'servings': (m['servings'] as num?)?.round() ?? 1,
            'status': m['status'] == 'cooked' ? 'completed' : 'started',
            'started_at': m['date'],
          },
    ]..sort((a, b) => (b['id'] as int).compareTo(a['id'] as int));
  }
}
