import '../../../core/network/api_client.dart';
import '../../grocery/data/grocery_models.dart';

/// Nhóm gia đình: user/group/ (xem, tạo, xóa thành viên), add/, leave/, leader/.
class GroupRepository {
  const GroupRepository({required ApiClient apiClient}) : _api = apiClient;

  final ApiClient _api;

  /// { group: {id, name}, members: [{name, username, email, role}] }; trưởng nhóm có thêm
  /// invitations: [{id, user: {name, username, email}}] (lời mời đã gửi, chưa trả lời).
  Future<Map<String, dynamic>> getGroup() async =>
      jsonMap(await _api.getData('user/group/'));

  /// Trả về id của nhóm vừa tạo.
  Future<String> createGroup({required String name}) async {
    final data =
        jsonMap(await _api.postData('user/group/', data: {'name': name}));
    return '${jsonMap(data['group'])['id']}';
  }

  /// Gửi lời mời; người đó chấp nhận thì mới vào nhóm.
  Future<void> inviteMember({required String username}) async {
    await _api.postData('user/group/add/', data: {'username': username});
  }

  Future<void> removeMember({required String username}) async {
    await _api.deleteData('user/group/', data: {'username': username});
  }

  Future<void> leaveGroup() async {
    await _api.postData('user/group/leave/');
  }

  /// Thu hồi lời mời đã gửi.
  Future<void> cancelInvitation(String id) async {
    await _api.deleteData('user/group/invitation/', data: {'invitationId': id});
  }

  /// Lời mời đang chờ mình trả lời:
  /// [{id, group: {id, name, memberCount}, invitedBy: {name, username}}].
  Future<List<Map<String, dynamic>>> getInvitations() async => jsonRecords(
      jsonMap(await _api.getData('user/invitation/'))['invitations']);

  Future<void> answerInvitation(String id, {required bool accept}) async {
    await _api.postData('user/invitation/${accept ? 'accept' : 'decline'}/',
        data: {'invitationId': id});
  }

  Future<void> transferLeader({required String username}) async {
    await _api.putData('user/group/leader/', data: {'username': username});
  }
}
