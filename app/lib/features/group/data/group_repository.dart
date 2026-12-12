import '../../../core/network/api_client.dart';
import '../../grocery/data/grocery_models.dart';

/// Nhóm gia đình: user/group/ (xem, tạo, xóa thành viên), add/, leave/, leader/.
class GroupRepository {
  const GroupRepository({required ApiClient apiClient}) : _api = apiClient;

  final ApiClient _api;

  /// { group: {id, name}, members: [{name, username, email, role}] }
  Future<Map<String, dynamic>> getGroup() async =>
      jsonMap(await _api.getData('user/group/'));

  Future<void> createGroup({required String name}) async {
    await _api.postData('user/group/', data: {'name': name});
  }

  Future<void> addMember({required String username}) async {
    await _api.postData('user/group/add/', data: {'username': username});
  }

  Future<void> removeMember({required String username}) async {
    await _api.deleteData('user/group/', data: {'username': username});
  }

  Future<void> leaveGroup() async {
    await _api.postData('user/group/leave/');
  }

  Future<void> transferLeader({required String username}) async {
    await _api.putData('user/group/leader/', data: {'username': username});
  }
}
