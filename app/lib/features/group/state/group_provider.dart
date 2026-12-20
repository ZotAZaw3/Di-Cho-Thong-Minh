import 'package:flutter/foundation.dart';

import '../../../core/errors/api_exception.dart';
import '../../grocery/data/grocery_models.dart';
import '../data/group_repository.dart';

class GroupMember {
  const GroupMember({
    required this.name,
    required this.username,
    required this.email,
    required this.isLeader,
  });

  final String name;
  final String username;
  final String email;
  final bool isLeader;

  factory GroupMember.fromJson(Map<String, dynamic> json) => GroupMember(
        name: (json['name'] ?? json['fullName'] ?? json['username'] ?? '')
            .toString(),
        username: (json['username'] ?? json['email'] ?? '').toString(),
        email: (json['email'] ?? '').toString(),
        isLeader: json['role']?.toString().toLowerCase() == 'leader',
      );
}

/// Lời mời mình nhận được.
class GroupInvitation {
  const GroupInvitation({
    required this.id,
    required this.groupName,
    required this.memberCount,
    required this.inviterName,
  });

  final String id;
  final String groupName;
  final int memberCount;
  final String inviterName;

  factory GroupInvitation.fromJson(Map<String, dynamic> json) {
    final group = jsonMap(json['group']);
    return GroupInvitation(
      id: '${json['id']}',
      groupName: (group['name'] ?? '').toString(),
      memberCount: int.tryParse('${group['memberCount']}') ?? 0,
      inviterName: (jsonMap(json['invitedBy'])['name'] ?? '').toString(),
    );
  }
}

/// Lời mời nhóm đã gửi, đang chờ trả lời.
class SentInvitation {
  const SentInvitation(
      {required this.id, required this.name, required this.username});

  final String id;
  final String name;
  final String username;

  factory SentInvitation.fromJson(Map<String, dynamic> json) {
    final user = jsonMap(json['user']);
    return SentInvitation(
      id: '${json['id']}',
      name: (user['name'] ?? '').toString(),
      username: (user['username'] ?? user['email'] ?? '').toString(),
    );
  }
}

class GroupProvider extends ChangeNotifier {
  GroupProvider({required GroupRepository repository}) : _repository = repository;

  final GroupRepository _repository;

  String groupName = '';
  List<GroupMember> members = const [];
  List<SentInvitation> sentInvitations = const [];
  bool loading = false;
  String? error;

  /// Lời mời mình nhận được; của người dùng, không theo nhóm đang chọn.
  List<GroupInvitation> invitations = const [];
  bool loadingInvitations = false;
  String? invitationsError;

  // Tăng mỗi lần đổi nhóm, để kết quả tải của nhóm trước không ghi đè nhóm mới.
  int _epoch = 0;

  /// Xóa dữ liệu của nhóm cũ khi đổi nhóm; đăng xuất thì xóa cả lời mời.
  void reset({bool signedOut = false}) {
    _epoch++;
    groupName = '';
    members = const [];
    sentInvitations = const [];
    loading = false;
    error = null;
    if (signedOut) {
      invitations = const [];
      invitationsError = null;
    }
    notifyListeners();
  }

  Future<void> loadInvitations() async {
    loadingInvitations = true;
    invitationsError = null;
    notifyListeners();
    try {
      invitations = (await _repository.getInvitations())
          .map(GroupInvitation.fromJson)
          .toList();
    } catch (e) {
      invitationsError = e is ApiException ? e.message : '$e';
    } finally {
      loadingInvitations = false;
      notifyListeners();
    }
  }

  /// Chấp nhận hoặc từ chối. Lỗi (vd. lời mời vừa bị thu hồi) được ném ra sau khi tải lại danh sách.
  Future<void> answerInvitation(String id, {required bool accept}) async {
    try {
      await _repository.answerInvitation(id, accept: accept);
    } finally {
      await loadInvitations();
    }
  }

  Future<void> cancelInvitation(String id) async {
    try {
      await _repository.cancelInvitation(id);
    } finally {
      await load();
    }
  }

  Future<void> load() async {
    final epoch = _epoch;
    loading = true;
    error = null;
    notifyListeners();
    try {
      final data = await _repository.getGroup();
      if (epoch != _epoch) return;
      groupName = (jsonMap(data['group'])['name'] ?? '').toString();
      members = jsonRecords(data['members']).map(GroupMember.fromJson).toList();
      sentInvitations = jsonRecords(data['invitations'])
          .map(SentInvitation.fromJson)
          .toList();
    } catch (e) {
      if (epoch != _epoch) return;
      error = e is ApiException ? e.message : '$e';
      members = const [];
      sentInvitations = const [];
    } finally {
      if (epoch == _epoch) {
        loading = false;
        notifyListeners();
      }
    }
  }

  Future<String> createGroup(String name) => _repository.createGroup(name: name);

  Future<void> inviteMember(String username) async {
    await _repository.inviteMember(username: username);
    await load();
  }

  Future<void> removeMember(String username) async {
    await _repository.removeMember(username: username);
    await load();
  }

  Future<void> transferLeader(String username) async {
    await _repository.transferLeader(username: username);
    await load();
  }

  Future<void> leave() async {
    await _repository.leaveGroup();
    reset();
  }
}
