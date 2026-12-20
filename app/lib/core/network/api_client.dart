import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../errors/api_exception.dart';

class ApiEnvelope {
  const ApiEnvelope({
    required this.code,
    required this.message,
    required this.data,
  });

  final String code;
  final String message;
  final dynamic data;

  factory ApiEnvelope.fromJson(Map<String, dynamic> json) {
    final rawCode = json['code'];
    if (rawCode == null) {
      throw const ApiException(message: 'Phản hồi máy chủ thiếu mã kết quả.');
    }

    return ApiEnvelope(
      code: rawCode.toString(),
      message: json['message']?.toString() ?? '',
      data: json['data'],
    );
  }
}

class ApiClient {
  ApiClient({
    required String baseUrl,
    required FlutterSecureStorage storage,
  })  : _storage = storage,
        _dio = Dio(
          BaseOptions(
            baseUrl: baseUrl.endsWith('/') ? baseUrl : '$baseUrl/',
            // Server free (Render) ngủ khi không dùng, lần gọi đầu cần ~50 giây để thức dậy.
            connectTimeout: const Duration(seconds: 75),
            receiveTimeout: const Duration(seconds: 75),
            sendTimeout: const Duration(seconds: 30),
            headers: const {'Accept': 'application/json'},
          ),
        ) {
    _dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          try {
            if (!options.path.endsWith('user/login/')) {
              final token = await _storage.read(key: accessTokenKey);
              if (token != null && token.isNotEmpty) {
                options.headers['Authorization'] = 'Bearer $token';
              }
            }
          } catch (error) {
            handler.reject(
              DioException(
                requestOptions: options,
                error: error,
                message: 'Không thể đọc phiên đăng nhập an toàn.',
              ),
            );
            return;
          }
          handler.next(options);
        },
        onError: (error, handler) {
          handler.reject(_toDioException(error));
        },
      ),
    );
  }

  static const accessTokenKey = 'smart_grocery_access_token';
  static const refreshTokenKey = 'smart_grocery_refresh_token';

  static const groupIdKey = 'smart_grocery_group_id';

  final FlutterSecureStorage _storage;
  final Dio _dio;

  /// Nhóm gia đình đang chọn, gửi kèm mọi API để server biết đang thao tác trên nhóm nào.
  String? groupId;

  // Chốt nhóm ngay lúc gọi: gọi lại sau khi làm mới token vẫn đúng nhóm ban đầu.
  Options _groupOptions() =>
      Options(headers: {if (groupId != null) 'X-Group-Id': groupId});

  /// Gọi khi server xác nhận phiên hiện tại không dùng được nữa (hết hạn, đổi mật khẩu
  /// ở máy khác, bị khóa). Không gọi khi chỉ mất mạng.
  void Function()? onSessionInvalid;

  Future<dynamic> getData(
    String path, {
    Map<String, dynamic>? queryParameters,
  }) async {
    final group = groupId;
    final options = _groupOptions();
    final data = await _request(() => _dio.get<dynamic>(
          path,
          queryParameters: queryParameters,
          options: options,
        ));
    // Đã đổi nhóm trong lúc chờ: bỏ kết quả, không để dữ liệu nhóm cũ lẫn vào nhóm mới.
    if (group != groupId && !_personalPaths.contains(path)) {
      throw const ApiException(message: 'Đã chuyển sang nhóm gia đình khác.');
    }
    return data;
  }

  /// API của riêng người dùng, không phụ thuộc nhóm đang chọn.
  static const _personalPaths = {'user/', 'user/invitation/'};

  Future<dynamic> postData(
    String path, {
    Object? data,
  }) {
    final options = _groupOptions();
    return _request(
        () => _dio.post<dynamic>(path, data: data, options: options));
  }

  Future<dynamic> putData(
    String path, {
    Object? data,
  }) {
    final options = _groupOptions();
    return _request(
        () => _dio.put<dynamic>(path, data: data, options: options));
  }

  Future<dynamic> deleteData(
    String path, {
    Object? data,
  }) {
    final options = _groupOptions();
    return _request(
        () => _dio.delete<dynamic>(path, data: data, options: options));
  }

  Future<dynamic> _request(
    Future<Response<dynamic>> Function() request, {
    bool retried = false,
  }) async {
    try {
      final response = await request();
      final body = response.data;
      if (body is! Map<String, dynamic>) {
        throw const ApiException(
          message: 'Phản hồi máy chủ không đúng định dạng.',
        );
      }

      final envelope = ApiEnvelope.fromJson(body);
      if (!_isSuccess(response.statusCode, envelope.code)) {
        throw ApiException.fromCode(
          code: envelope.code,
          message: envelope.message,
        );
      }

      return envelope.data;
    } on DioException catch (error) {
      final cause = error.error;
      final apiError = cause is ApiException ? cause : _toApiException(error);
      // Access token hết hạn (00011): đổi refresh token lấy token mới rồi gọi lại 1 lần.
      final sent = error.requestOptions.headers['Authorization'];
      if (apiError.isSessionInvalid && sent != null) {
        final current = await _storage.read(key: accessTokenKey);
        if (sent != 'Bearer $current') {
          // Token đã được thay trong lúc chờ: thử lại bằng token mới, hoặc đã đăng xuất.
          if (!retried && current != null) {
            return _request(request, retried: true);
          }
          throw apiError;
        }
        final refreshed =
            apiError.code == '00011' && !retried ? await _refreshSession() : false;
        if (refreshed == true) return _request(request, retried: true);
        if (refreshed == false) onSessionInvalid?.call();
      }
      throw apiError;
    }
  }

  Future<bool?>? _refreshing;

  /// true: đã có token mới; false: server từ chối; null: chưa biết (mất mạng, server lỗi).
  Future<bool?> _refreshSession() => _refreshing ??= () async {
        try {
          final refresh = await _storage.read(key: refreshTokenKey);
          if (refresh == null || refresh.isEmpty) return false;
          final response = await Dio(BaseOptions(baseUrl: _dio.options.baseUrl))
              .post<dynamic>('user/refresh-token/',
                  data: {'refreshToken': refresh});
          final data = response.data is Map ? response.data['data'] : null;
          final access = data is Map ? data['accessToken']?.toString() : null;
          if (access == null || access.isEmpty) return false;
          await _storage.write(key: accessTokenKey, value: access);
          final next = data['refreshToken']?.toString();
          if (next != null && next.isNotEmpty) {
            await _storage.write(key: refreshTokenKey, value: next);
          }
          return true;
        } on DioException catch (error) {
          final status = error.response?.statusCode ?? 0;
          return status == 400 || status == 401 || status == 403 ? false : null;
        } catch (_) {
          return null;
        } finally {
          _refreshing = null;
        }
      }();

  // Mỗi API có mã thành công riêng theo tài liệu môn học (00047 đăng nhập,
  // 00287 thêm task...), nên dựa vào HTTP status: server trả 2xx khi thành công,
  // 4xx/5xx khi lỗi (Dio ném lỗi, xử lý ở _toApiException).
  bool _isSuccess(int? statusCode, String code) {
    if (statusCode != null) return statusCode >= 200 && statusCode < 300;
    return const {'0', '200', '00000', 'SUCCESS'}.contains(code.toUpperCase());
  }

  DioException _toDioException(DioException error) {
    if (error.error is ApiException) return error;
    return DioException(
      requestOptions: error.requestOptions,
      response: error.response,
      type: error.type,
      error: _toApiException(error),
      message: error.message,
    );
  }

  ApiException _toApiException(DioException error) {
    final responseData = error.response?.data;
    if (responseData is Map<String, dynamic> &&
        responseData['code'] != null) {
      return ApiException.fromCode(
        code: responseData['code'].toString(),
        message: responseData['message']?.toString() ?? '',
      );
    }

    if (error.type == DioExceptionType.connectionTimeout ||
        error.type == DioExceptionType.receiveTimeout ||
        error.type == DioExceptionType.sendTimeout) {
      return const ApiException(
        message: 'Máy chủ phản hồi quá lâu (có thể đang khởi động). Vui lòng thử lại sau ít giây.',
      );
    }
    if (error.type == DioExceptionType.connectionError) {
      return const ApiException(
        message: 'Không thể kết nối máy chủ. Kiểm tra mạng và địa chỉ API.',
      );
    }

    return ApiException(
      message: error.message ?? 'Không thể hoàn tất yêu cầu.',
      statusCode: error.response?.statusCode,
    );
  }
}
