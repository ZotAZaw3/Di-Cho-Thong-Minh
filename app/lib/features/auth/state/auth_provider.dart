import 'package:flutter/foundation.dart';

import '../../../core/errors/api_exception.dart';
import '../data/auth_repository.dart';

enum AuthStatus { initializing, unauthenticated, authenticated, error }

class AuthProvider extends ChangeNotifier {
  AuthProvider({required AuthRepository repository}) : _repository = repository;

  final AuthRepository _repository;

  AuthStatus status = AuthStatus.initializing;
  bool isBusy = false;
  String? errorMessage;
  Map<String, dynamic> user = const {};

  Future<void> restoreSession() async {
    try {
      final token = await _repository.readToken();
      if (token == null || token.isEmpty) {
        status = AuthStatus.unauthenticated;
      } else {
        user = await _repository.currentUser();
        status = AuthStatus.authenticated;
      }
    } on ApiException catch (error) {
      if (error.isSessionInvalid) {
        await _repository.logout();
        status = AuthStatus.unauthenticated;
      } else {
        errorMessage = error.message;
        status = AuthStatus.error;
      }
    } catch (error) {
      errorMessage = 'Không thể khôi phục phiên đăng nhập: $error';
      status = AuthStatus.error;
    }
    notifyListeners();
  }

  Future<void> login({
    required String email,
    required String password,
  }) async {
    isBusy = true;
    errorMessage = null;
    notifyListeners();
    try {
      await _repository.login(email: email, password: password);
      user = await _repository.currentUser();
      status = AuthStatus.authenticated;
    } catch (error) {
      errorMessage = error is ApiException
          ? error.message
          : 'Đăng nhập không thành công: $error';
    } finally {
      isBusy = false;
      notifyListeners();
    }
  }

  Future<void> register({
    required String name,
    required String email,
    required String password,
  }) async {
    isBusy = true;
    errorMessage = null;
    notifyListeners();
    try {
      await _repository.register(name: name, email: email, password: password);
      status = AuthStatus.unauthenticated;
    } catch (error) {
      errorMessage = error is ApiException
          ? error.message
          : 'Đăng ký không thành công: $error';
    } finally {
      isBusy = false;
      notifyListeners();
    }
  }

  /// Gửi mã 6 số lên server; lỗi (mã sai, hết hạn...) được ném ra cho màn hình hiển thị.
  Future<void> verifyEmail({required String email, required String code}) =>
      _repository.verifyEmail(email: email, code: code);

  Future<void> resendVerificationCode(String email) =>
      _repository.resendVerificationCode(email: email);

  /// Tải lại hồ sơ (sau khi tạo/rời nhóm, sửa tên...).
  Future<void> refreshUser() async {
    user = await _repository.currentUser();
    notifyListeners();
  }

  Future<void> updateProfile({required String name, String? username}) async {
    await _repository.updateProfile(name: name, username: username);
    await refreshUser();
  }

  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) =>
      _repository.changePassword(
          currentPassword: currentPassword, newPassword: newPassword);

  Future<void> deleteAccount() async {
    await _repository.deleteAccount();
    user = const {};
    status = AuthStatus.unauthenticated;
    notifyListeners();
  }

  Future<void> logout() async {
    await _repository.logout();
    user = const {};
    errorMessage = null;
    status = AuthStatus.unauthenticated;
    notifyListeners();
  }

  String get displayName {
    final name = (user['fullName'] ??
            user['name'] ??
            user['username'] ??
            user['email'] ??
            '')
        .toString()
        .trim();
    return name.isEmpty ? 'Bạn' : name;
  }

  Map<String, dynamic> get group {
    final value = user['group'];
    if (value is Map<String, dynamic>) return value;
    if (value is Map) return Map<String, dynamic>.from(value);
    return const {};
  }

  bool get hasGroup => group.isNotEmpty;

  String get username {
    final value = (user['username'] ?? '').toString().trim();
    if (value.isNotEmpty) return value;
    final email = (user['email'] ?? '').toString();
    return email.contains('@') ? email.substring(0, email.indexOf('@')) : email;
  }

  bool get isGroupLeader =>
      (group['role'] ?? user['groupRole'] ?? user['group_role'])
          ?.toString()
          .toLowerCase() ==
      'leader';

  bool get isSystemAdmin =>
      (user['role'] ?? user['systemRole'] ?? user['system_role'])
          ?.toString()
          .toLowerCase() ==
      'admin';
}
