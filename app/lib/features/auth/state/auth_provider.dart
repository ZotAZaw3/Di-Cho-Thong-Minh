import 'package:flutter/foundation.dart';

import '../../../core/errors/api_exception.dart';
import '../../../core/push/push_service.dart';
import '../data/auth_repository.dart';

enum AuthStatus { initializing, unauthenticated, authenticated, error }

class AuthProvider extends ChangeNotifier {
  AuthProvider({required AuthRepository repository, PushService? push})
      : _repository = repository,
        _push = push;

  final AuthRepository _repository;

  /// Thông báo đẩy: đăng ký thiết bị khi đăng nhập, hủy khi đăng xuất.
  final PushService? _push;

  AuthStatus status = AuthStatus.initializing;
  bool isBusy = false;
  String? errorMessage;

  /// Đăng nhập đúng nhưng email chưa xác minh: cho mở lại màn nhập mã.
  bool needsVerification = false;
  Map<String, dynamic> user = const {};

  /// Nhóm gia đình đang chọn; null thì app hiện màn chọn nhóm.
  String? _groupId;

  Future<void> restoreSession() async {
    try {
      final token = await _repository.readToken();
      if (token == null || token.isEmpty) {
        status = AuthStatus.unauthenticated;
      } else {
        user = await _repository.currentUser();
        _groupId = await _repository.readGroupId();
        if (!hasGroup) _groupId = null;
        await _repository.selectGroup(_groupId);
        status = AuthStatus.authenticated;
        _push?.register();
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
    needsVerification = false;
    notifyListeners();
    try {
      await _repository.login(email: email, password: password);
      // Đăng nhập mới thì luôn chọn lại nhóm.
      _groupId = null;
      await _repository.selectGroup(null);
      user = await _repository.currentUser();
      status = AuthStatus.authenticated;
      _push?.register();
    } catch (error) {
      needsVerification = error is ApiException && error.code == '00044';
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
    // Nhóm đang chọn không còn (vừa rời, bị mời ra): về màn chọn nhóm.
    if (_groupId != null && !hasGroup) return exitGroup();
    notifyListeners();
  }

  /// Vào trang chính của một nhóm.
  Future<void> enterGroup(String id) async {
    _groupId = id;
    await _repository.selectGroup(id);
    notifyListeners();
  }

  /// Quay về màn chọn nhóm gia đình.
  Future<void> exitGroup() async {
    _groupId = null;
    await _repository.selectGroup(null);
    notifyListeners();
  }

  Future<void> updateProfile({required String name, String? username}) async {
    await _repository.updateProfile(name: name, username: username);
    await refreshUser();
  }

  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    await _repository.changePassword(
        currentPassword: currentPassword, newPassword: newPassword);
    // Server hủy mọi token cũ: đăng nhập lại ngay để người dùng không bị gián đoạn.
    try {
      await _repository.login(
          email: (user['email'] ?? '').toString(), password: newPassword);
    } catch (_) {
      await sessionExpired('Đã đổi mật khẩu. Hãy đăng nhập lại.');
    }
  }

  /// Phiên không còn hợp lệ: về màn đăng nhập kèm lý do.
  Future<void> sessionExpired(
      [String message =
          'Phiên đăng nhập đã hết hạn. Vui lòng đăng nhập lại.']) async {
    if (status != AuthStatus.authenticated) return;
    user = const {};
    errorMessage = message;
    status = AuthStatus.unauthenticated;
    await _push?.unregister();
    await _repository.clearSession();
    notifyListeners();
  }

  Future<void> deleteAccount() async {
    await _repository.deleteAccount();
    await _push?.unregister();
    user = const {};
    status = AuthStatus.unauthenticated;
    notifyListeners();
  }

  Future<void> logout() async {
    await _push?.unregister();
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

  /// Mọi nhóm gia đình đang tham gia: { id, name, role, memberCount }.
  List<Map<String, dynamic>> get groups => [
        for (final g in (user['groups'] as List?) ?? const [])
          if (g is Map) Map<String, dynamic>.from(g),
      ];

  /// Nhóm đang chọn, rỗng khi chưa chọn.
  Map<String, dynamic> get group => groups.firstWhere(
        (g) => _groupId != null && '${g['id']}' == _groupId,
        orElse: () => const {},
      );

  bool get hasGroup => group.isNotEmpty;

  /// Định danh để người nhà mời vào nhóm: username, chưa đặt thì dùng cả email
  /// (server tìm được theo một trong hai).
  String get username {
    final value = (user['username'] ?? '').toString().trim();
    return value.isNotEmpty ? value : (user['email'] ?? '').toString();
  }

  bool get hasUsername =>
      (user['username'] ?? '').toString().trim().isNotEmpty;

  bool get isGroupLeader =>
      group['role']?.toString().toLowerCase() == 'leader';

  bool get isSystemAdmin =>
      (user['role'] ?? user['systemRole'] ?? user['system_role'])
          ?.toString()
          .toLowerCase() ==
      'admin';
}
