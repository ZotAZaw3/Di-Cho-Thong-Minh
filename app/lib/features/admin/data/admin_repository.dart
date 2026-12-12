import '../../../core/network/api_client.dart';
import '../../grocery/data/grocery_models.dart';

/// Quản trị hệ thống: admin/user/, admin/category/, admin/unit/, admin/logs/.
/// Danh mục và đơn vị sửa/xóa theo tên (PUT {oldName,newName}, DELETE ?name).
class AdminRepository {
  const AdminRepository({required ApiClient apiClient}) : _api = apiClient;

  final ApiClient _api;

  Future<List<Map<String, dynamic>>> getUsers({String q = ''}) async =>
      jsonRecords(
        await _api.getData('admin/user/', queryParameters: {
          if (q.isNotEmpty) 'q': q,
          'limit': 100,
        }),
        keys: const ['users', 'items'],
      );

  Future<void> setUserBlocked({
    required String userId,
    required bool blocked,
  }) async {
    await _api.putData('admin/user/', data: {
      'userId': int.tryParse(userId) ?? userId,
      'status': blocked ? 'blocked' : 'active',
    });
  }

  /// kind: 'category' | 'unit'
  Future<List<Map<String, dynamic>>> getEntries(String kind) async =>
      jsonRecords(await _api.getData('admin/$kind/'),
          keys: const ['categories', 'units', 'items']);

  Future<void> createEntry(String kind, String name) async {
    await _api.postData('admin/$kind/', data: {'name': name});
  }

  Future<void> renameEntry(String kind, String oldName, String newName) async {
    await _api.putData('admin/$kind/', data: {
      'oldName': oldName,
      'newName': newName,
    });
  }

  Future<void> deleteEntry(String kind, String name) async {
    await _api.deleteData('admin/$kind/', data: {'name': name});
  }

  Future<List<Map<String, dynamic>>> getLogs() async => jsonRecords(
        await _api.getData('admin/logs/', queryParameters: {'limit': 50}),
        keys: const ['logs', 'items'],
      );
}
