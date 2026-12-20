import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import '../network/api_client.dart';

/// Thông báo đẩy qua Firebase Cloud Messaging (chỉ bản Android).
///
/// Server tự tạo thông báo khi đồ trong tủ sắp hết hạn và gửi tới mọi thiết bị đã đăng ký
/// qua `PUT user/device/` (API #50). App đóng hoặc chạy nền: Android tự hiện thông báo.
/// App đang mở: Android không hiện, nên [onForegroundMessage] cho app tự báo.
///
/// Thiếu `android/app/google-services.json` thì Firebase không khởi tạo được: mọi hàm
/// thành no-op, app vẫn chạy bình thường, chỉ không có thông báo đẩy.
class PushService {
  PushService({required ApiClient apiClient}) : _api = apiClient;

  final ApiClient _api;
  bool _ready = false;
  StreamSubscription<String>? _tokenRefresh;

  /// Thông báo tới khi app đang mở.
  void Function(RemoteMessage message)? onForegroundMessage;

  /// Người dùng chạm vào thông báo để mở app (kể cả lúc app đã bị đóng hẳn).
  void Function(RemoteMessage message)? onOpened;

  RemoteMessage? _openedBeforeReady;

  static bool get supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  bool get isReady => _ready;

  /// Gọi một lần lúc mở app, trước runApp.
  Future<void> init() async {
    if (!supported) return;
    try {
      await Firebase.initializeApp();
    } catch (error) {
      debugPrint('[push] Không bật thông báo đẩy (thiếu cấu hình Firebase): $error');
      return;
    }
    _ready = true;
    FirebaseMessaging.onMessage.listen((m) => onForegroundMessage?.call(m));
    FirebaseMessaging.onMessageOpenedApp.listen(_handleOpened);
    _openedBeforeReady = await FirebaseMessaging.instance.getInitialMessage();
  }

  void _handleOpened(RemoteMessage message) {
    final handler = onOpened;
    if (handler == null) {
      _openedBeforeReady = message;
    } else {
      handler(message);
    }
  }

  /// Thông báo đã được chạm để mở app trước khi giao diện sẵn sàng (lấy một lần).
  RemoteMessage? takeOpenedMessage() {
    final message = _openedBeforeReady;
    _openedBeforeReady = null;
    return message;
  }

  /// Sau khi đăng nhập: xin quyền thông báo (Android 13+) và gửi token lên server.
  Future<void> register() async {
    if (!_ready) return;
    try {
      final settings = await FirebaseMessaging.instance.requestPermission();
      if (settings.authorizationStatus == AuthorizationStatus.denied) return;
      final token = await FirebaseMessaging.instance.getToken();
      if (token != null) await _sendToken(token);
      _tokenRefresh ??=
          FirebaseMessaging.instance.onTokenRefresh.listen(_sendToken);
    } catch (error) {
      debugPrint('[push] Không đăng ký được thiết bị: $error');
    }
  }

  Future<void> _sendToken(String token) async {
    try {
      // Server gắn token với người đang đăng nhập (máy đổi tài khoản thì chuyển sang người mới).
      await _api.putData(
        'user/device/',
        data: {'token': token, 'platform': 'android'},
      );
    } catch (error) {
      debugPrint('[push] Gửi token lên server lỗi: $error');
    }
  }

  /// Khi đăng xuất: hủy token trên máy để người vừa đăng xuất không nhận thông báo nữa.
  /// Server tự xóa token cũ ở lần gửi sau (FCM báo không còn hợp lệ).
  Future<void> unregister() async {
    if (!_ready) return;
    await _tokenRefresh?.cancel();
    _tokenRefresh = null;
    try {
      await FirebaseMessaging.instance.deleteToken();
    } catch (error) {
      debugPrint('[push] Hủy token lỗi: $error');
    }
  }
}
