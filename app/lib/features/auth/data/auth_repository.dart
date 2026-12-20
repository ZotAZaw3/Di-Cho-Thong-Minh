import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../../core/network/api_client.dart';

class AuthRepository {
  const AuthRepository({
    required ApiClient apiClient,
    required FlutterSecureStorage storage,
  })  : _api = apiClient,
        _storage = storage;

  final ApiClient _api;
  final FlutterSecureStorage _storage;

  Future<void> register({
    required String name,
    required String email,
    required String password,
  }) async {
    // Backend: POST user/ (API #2 Register).
    await _api.postData(
      'user/',
      data: {
        'name': name,
        'email': email,
        'password': password,
      },
    );
  }

  Future<Map<String, dynamic>> login({
    required String email,
    required String password,
  }) async {
    final data = await _api.postData(
      'user/login/',
      data: {'email': email, 'password': password},
    );
    final payload = _toMap(data);
    final token = data is String ? data : _readToken(payload);
    if (token == null || token.isEmpty) {
      throw const FormatException(
        'Đăng nhập thành công nhưng máy chủ không trả về access token.',
      );
    }

    await _storage.write(key: ApiClient.accessTokenKey, value: token);
    final refresh = payload['refreshToken']?.toString();
    if (refresh != null && refresh.isNotEmpty) {
      await _storage.write(key: ApiClient.refreshTokenKey, value: refresh);
    }
    return payload;
  }

  Future<Map<String, dynamic>> currentUser() async {
    final data = await _api.getData('user/');
    final userData = _toMap(data);
    final nestedUser = _toMap(userData['user']);
    if (nestedUser.isNotEmpty) return nestedUser;
    if (userData.isNotEmpty) return userData;
    throw const FormatException('Thông tin người dùng trả về không hợp lệ.');
  }

  // Backend: POST user/verify-email/ { email, code } (API #6).
  Future<void> verifyEmail({
    required String email,
    required String code,
  }) async {
    await _api.postData(
      'user/verify-email/',
      data: {'email': email, 'code': code},
    );
  }

  // Backend: POST user/send-verification-code/ { email } (API #5).
  Future<void> resendVerificationCode({required String email}) async {
    await _api.postData(
      'user/send-verification-code/',
      data: {'email': email},
    );
  }

  // Backend: PUT user/ { name, username }.
  Future<void> updateProfile({required String name, String? username}) async {
    await _api.putData('user/', data: {
      'name': name,
      if (username != null && username.isNotEmpty) 'username': username,
    });
  }

  // Backend: POST user/change-password/ { oldPassword, newPassword }.
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    await _api.postData('user/change-password/', data: {
      'oldPassword': currentPassword,
      'newPassword': newPassword,
    });
  }

  Future<void> deleteAccount() async {
    await _api.deleteData('user/');
    await logout();
  }

  Future<String?> readToken() => _storage.read(key: ApiClient.accessTokenKey);

  Future<void> logout() async {
    try {
      await _api.postData('user/logout/');
    } catch (_) {
      // Đăng xuất phía máy vẫn tiếp tục khi server lỗi.
    }
    await clearSession();
  }

  /// Xóa phiên trên máy, không gọi server.
  Future<void> clearSession() async {
    await _storage.delete(key: ApiClient.accessTokenKey);
    await _storage.delete(key: ApiClient.refreshTokenKey);
    await selectGroup(null);
  }

  /// Nhóm gia đình dùng lần trước (mở lại app thì vào thẳng nhóm này).
  Future<String?> readGroupId() => _storage.read(key: ApiClient.groupIdKey);

  /// Đổi nhóm đang chọn (null: chưa chọn) và nhớ lại cho lần mở app sau.
  Future<void> selectGroup(String? groupId) async {
    _api.groupId = groupId;
    if (groupId == null) {
      await _storage.delete(key: ApiClient.groupIdKey);
    } else {
      await _storage.write(key: ApiClient.groupIdKey, value: groupId);
    }
  }

  String? _readToken(Map<String, dynamic> data) {
    final rawNested = data['tokens'] ?? data['token'];
    final nested = _toMap(rawNested);
    final candidate = data['accessToken'] ??
        data['access_token'] ??
        data['access'] ??
        nested['accessToken'] ??
        nested['access_token'] ??
        nested['access'] ??
        (data['token'] is String ? data['token'] : null);
    return candidate?.toString();
  }

  Map<String, dynamic> _toMap(dynamic value) {
    if (value is Map<String, dynamic>) return value;
    if (value is Map) return Map<String, dynamic>.from(value);
    return const {};
  }
}
