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

class GroupProvider extends ChangeNotifier {
  GroupProvider({required GroupRepository repository}) : _repository = repository;

  final GroupRepository _repository;

  String groupName = '';
  List<GroupMember> members = const [];
  bool loading = false;
  String? error;

  Future<void> load() async {
    loading = true;
    error = null;
    notifyListeners();
    try {
      final data = await _repository.getGroup();
      groupName = (jsonMap(data['group'])['name'] ?? '').toString();
      members = jsonRecords(data['members']).map(GroupMember.fromJson).toList();
    } catch (e) {
      error = e is ApiException ? e.message : '$e';
      members = const [];
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  Future<void> createGroup(String name) => _repository.createGroup(name: name);

  Future<void> addMember(String username) async {
    await _repository.addMember(username: username);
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
    members = const [];
    groupName = '';
    notifyListeners();
  }
}
