import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';

import 'backend.dart';

class ApiException implements Exception {
  final String message;
  final int status;
  final String code;
  const ApiException(this.message, {this.status = 0, this.code = ''});

  @override
  String toString() => message;
}

class Api extends ChangeNotifier {
  Api({http.Client? client, String? baseUrl, FlutterSecureStorage? storage})
    : _client = client ?? http.Client(),
      base = Uri.parse(
        '${(baseUrl ?? _defaultUrl).replaceFirst(RegExp(r'/+$'), '')}/',
      ),
      _storage = storage ?? const FlutterSecureStorage();

  static String get _defaultUrl {
    const provided = String.fromEnvironment('API_BASE_URL');
    if (provided.isNotEmpty) return provided;
    final android = !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
    return 'http://${android ? '10.0.2.2' : '127.0.0.1'}:3000/it4788';
  }

  final Uri base;
  final http.Client _client;
  final FlutterSecureStorage _storage;
  String get _key => 'dicho.session.$base';
  Map<String, dynamic> user = {};
  String? _access, _refresh;
  Future<void>? _refreshing;
  bool get signedIn => user.isNotEmpty;

  Future<void> restore() async {
    final saved = await _storage.read(key: _key);
    if (saved == null) return;
    try {
      final data = jsonDecode(saved);
      if (data is! Map ||
          data['accessToken'] is! String ||
          data['refreshToken'] is! String) {
        await clear();
        return;
      }
      _access = data['accessToken'] as String;
      _refresh = data['refreshToken'] as String;
    } on FormatException {
      await clear();
      return;
    }
    try {
      await reloadUser();
    } on ApiException catch (e) {
      if (e.status != 401 && e.status != 403) rethrow;
      await clear();
    }
  }

  Future<void> login(String email, String password) async {
    final session = await post('user/login', {
      'email': email,
      'password': password,
    });
    await _save(session);
    user = Map<String, dynamic>.from(session['user'] as Map);
    notifyListeners();
  }

  Future<void> _save(dynamic session) async {
    _access = session['accessToken'] as String;
    _refresh = session['refreshToken'] as String;
    await _storage.write(
      key: _key,
      value: jsonEncode({'accessToken': _access, 'refreshToken': _refresh}),
    );
  }

  Future<void> reloadUser() async {
    user = Map<String, dynamic>.from(await get('user') as Map);
    notifyListeners();
  }

  Future<void> clear() async {
    _access = null;
    _refresh = null;
    user = {};
    await _storage.delete(key: _key);
    notifyListeners();
  }

  Future<void> logout() async {
    if (_access != null) {
      try {
        await post('user/logout', {'refreshToken': _refresh});
      } on ApiException catch (e) {
        if (e.status != 401 && e.status != 403) rethrow;
      }
    }
    await clear();
  }

  // Màn hình gọi theo đường dẫn của giao diện dicho; Backend dịch sang API IT4788
  // của server (backend ở thư mục gốc repo) rồi đổi dữ liệu trả về cho đúng dạng màn hình dùng.
  late final Backend backend = Backend(this);

  Future<dynamic> get(String path, [Map<String, String>? query]) =>
      backend.handle('GET', path, query: query);
  Future<dynamic> post(String path, [Map<String, dynamic>? data]) =>
      backend.handle('POST', path, data: data);
  Future<dynamic> put(String path, [Map<String, dynamic>? data]) =>
      backend.handle('PUT', path, data: data);
  Future<dynamic> delete(String path, [Map<String, dynamic>? data]) =>
      backend.handle('DELETE', path, data: data);

  /// Gọi thẳng API của server (không qua bộ dịch), có tự làm mới token.
  Future<dynamic> raw(
    String method,
    String path, {
    Map<String, dynamic>? data,
    Map<String, String>? query,
    Upload? file,
  }) => _call(method, path, data: data, query: query, file: file);

  Future<void> _renew() async {
    final old = _refresh;
    try {
      final session = await _send(
        'POST',
        'user/refresh-token',
        data: {'refreshToken': old},
      );
      if (_refresh == old && old != null) await _save(session);
    } on ApiException catch (e) {
      if (e.status == 401 && _refresh == old) await clear();
      rethrow;
    }
  }

  Future<dynamic> _call(
    String method,
    String path, {
    Map<String, dynamic>? data,
    Map<String, String>? query,
    Upload? file,
  }) async {
    final before = _access;
    try {
      return await _send(method, path, data: data, query: query, file: file);
    } on ApiException catch (e) {
      if (e.status != 401 ||
          before == null ||
          _refresh == null ||
          path == 'user/login') {
        rethrow;
      }
      if (before == _access) {
        await (_refreshing ??= _renew().whenComplete(() => _refreshing = null));
      }
      return _send(method, path, data: data, query: query, file: file);
    }
  }

  Future<dynamic> _send(
    String method,
    String path, {
    Map<String, dynamic>? data,
    Map<String, String>? query,
    Upload? file,
  }) async {
    final clean = path.replaceAll(RegExp(r'^/+|/+$'), '');
    final url = base.resolve('$clean/').replace(queryParameters: query);
    final http.BaseRequest request;
    if (file != null) {
      // Ảnh gửi dạng multipart (trường "image"), các trường khác là chuỗi.
      final form = http.MultipartRequest(method, url);
      data?.forEach((k, v) {
        if (v != null) form.fields[k] = v is String ? v : jsonEncode(v);
      });
      form.files.add(
        http.MultipartFile.fromBytes(
          'image',
          file.bytes,
          filename: file.filename,
          contentType: MediaType.parse(file.mime),
        ),
      );
      request = form;
    } else {
      final plain = http.Request(method, url);
      if (data != null) {
        plain.headers['Content-Type'] = 'application/json; charset=utf-8';
        plain.body = jsonEncode(data);
      }
      request = plain;
    }
    request.headers['Accept'] = 'application/json';
    if (_access != null) request.headers['Authorization'] = 'Bearer $_access';
    try {
      final response = await _client
          .send(request)
          .then(http.Response.fromStream)
          .timeout(const Duration(seconds: 60));
      final body = response.bodyBytes.isEmpty
          ? <String, dynamic>{}
          : jsonDecode(utf8.decode(response.bodyBytes)) as Map;
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw ApiException(
          body['message']?.toString() ?? 'Yêu cầu thất bại.',
          status: response.statusCode,
          code: body['code']?.toString() ?? '',
        );
      }
      return body['data'];
    } on http.ClientException {
      throw const ApiException(
        'Không kết nối được máy chủ. Kiểm tra mạng và địa chỉ API.',
      );
    } on TimeoutException {
      throw const ApiException('Máy chủ phản hồi quá chậm. Vui lòng thử lại.');
    } on FormatException {
      throw const ApiException('Máy chủ trả về dữ liệu không hợp lệ.');
    }
  }
}
