import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app/theme/app_theme.dart';
import '../../shared/widgets/app_components.dart';
import '../auth/state/auth_provider.dart';
import 'state/group_provider.dart';

/// Nhóm gia đình: thành viên, mời theo username, đổi trưởng nhóm, rời nhóm.
class GroupScreen extends StatefulWidget {
  const GroupScreen({super.key});

  @override
  State<GroupScreen> createState() => _GroupScreenState();
}

class _GroupScreenState extends State<GroupScreen> {
  final _username = TextEditingController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance
        .addPostFrameCallback((_) => context.read<GroupProvider>().load());
  }

  @override
  void dispose() {
    _username.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final group = context.watch<GroupProvider>();
    final isLeader = auth.isGroupLeader;

    return PageBody(
      maxWidth: 820,
      onRefresh: group.load,
      children: [
        PageHeader(
          title: group.groupName.isEmpty
              ? (auth.group['name'] ?? 'Nhóm gia đình').toString()
              : group.groupName,
          subtitle:
              '${group.members.length} thành viên · Bạn là ${isLeader ? 'trưởng nhóm' : 'thành viên'}',
        ),
        if (group.error != null)
          ErrorPanel(message: group.error!, onRetry: group.load),
        if (isLeader) ...[
          SurfaceCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Mời người vào nhóm',
                    style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 4),
                const Text(
                    'Nhập username hoặc email của người đó (họ xem trong mục Tài khoản). Họ chấp nhận lời mời thì mới vào nhóm.',
                    style: TextStyle(color: AppColors.muted, fontSize: 12)),
                const SizedBox(height: 10),
                Row(children: [
                  Expanded(
                    child: TextField(
                      controller: _username,
                      onSubmitted: (_) => _invite(group),
                      decoration: const InputDecoration(
                          hintText: 'VD: minhanh',
                          prefixIcon: Icon(Icons.person_add_alt_1_outlined)),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    style: FilledButton.styleFrom(
                        backgroundColor: AppColors.green,
                        minimumSize: const Size(0, 52)),
                    onPressed: () => _invite(group),
                    child: const Text('Mời'),
                  ),
                ]),
              ],
            ),
          ),
          const SizedBox(height: 14),
          if (group.sentInvitations.isNotEmpty) ...[
            SurfaceCard(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                    child: Text('Đang chờ chấp nhận',
                        style: Theme.of(context).textTheme.titleMedium),
                  ),
                  for (final i in group.sentInvitations)
                    ListTile(
                      leading: PersonAvatar(
                          name: i.name, size: 40, color: AppColors.muted),
                      title: Text(i.name,
                          style: const TextStyle(fontWeight: FontWeight.w600)),
                      subtitle: Text(i.username.contains('@')
                          ? i.username
                          : '@${i.username}'),
                      trailing: TextButton(
                        style: TextButton.styleFrom(
                            foregroundColor: AppColors.red),
                        onPressed: () => _cancelInvitation(group, i),
                        child: const Text('Thu hồi'),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 14),
          ],
        ],
        SurfaceCard(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(children: [
            for (final m in group.members)
              ListTile(
                leading: PersonAvatar(
                    name: m.name,
                    size: 40,
                    color: m.isLeader ? AppColors.orange : AppColors.blue),
                title: Text(
                    m.username == auth.username ? '${m.name} (bạn)' : m.name,
                    style: const TextStyle(fontWeight: FontWeight.w600)),
                subtitle: Text(m.username.contains('@') ? m.username : '@${m.username}'),
                trailing: m.isLeader
                    ? const Pill('Trưởng nhóm', color: AppColors.orange)
                    : isLeader
                        ? PopupMenuButton<String>(
                            onSelected: (v) => _memberAction(group, m, v),
                            itemBuilder: (_) => const [
                              PopupMenuItem(
                                  value: 'leader',
                                  child: Text('Chuyển quyền trưởng nhóm')),
                              PopupMenuItem(
                                  value: 'remove', child: Text('Mời ra khỏi nhóm')),
                            ],
                          )
                        : null,
              ),
          ]),
        ),
        const SizedBox(height: 20),
        Center(
          child: TextButton.icon(
            style: TextButton.styleFrom(foregroundColor: AppColors.red),
            onPressed: () async {
              final ok = await confirmAction(context,
                  title: 'Rời nhóm?',
                  message: isLeader
                      ? 'Bạn là trưởng nhóm. Hãy chuyển quyền cho người khác trước khi rời nếu nhóm còn người.'
                      : 'Bạn sẽ không còn thấy tủ lạnh, danh sách đi chợ và thực đơn của nhóm này.',
                  confirmLabel: 'Rời nhóm');
              if (!ok) return;
              try {
                await group.leave();
                await auth.refreshUser();
              } catch (error) {
                if (context.mounted) showToast(context, errorText(error));
              }
            },
            icon: const Icon(Icons.logout_rounded),
            label: const Text('Rời nhóm'),
          ),
        ),
      ],
    );
  }

  Future<void> _invite(GroupProvider group) async {
    final username = _username.text.trim();
    if (username.isEmpty) return;
    try {
      await group.inviteMember(username);
      _username.clear();
      if (mounted) showToast(context, 'Đã gửi lời mời tới $username');
    } catch (error) {
      if (mounted) showToast(context, errorText(error));
    }
  }

  Future<void> _cancelInvitation(GroupProvider group, SentInvitation i) async {
    try {
      await group.cancelInvitation(i.id);
      if (mounted) showToast(context, 'Đã thu hồi lời mời');
    } catch (error) {
      if (mounted) showToast(context, errorText(error));
    }
  }

  Future<void> _memberAction(
      GroupProvider group, GroupMember member, String action) async {
    final auth = context.read<AuthProvider>();
    final leader = action == 'leader';
    final ok = await confirmAction(context,
        title: leader ? 'Chuyển quyền trưởng nhóm?' : 'Mời ${member.name} ra?',
        message: leader
            ? '${member.name} sẽ thành trưởng nhóm, bạn trở thành thành viên.'
            : '${member.name} sẽ không còn thấy dữ liệu của nhóm.',
        confirmLabel: leader ? 'Chuyển quyền' : 'Mời ra',
        destructive: !leader);
    if (!ok) return;
    try {
      if (leader) {
        await group.transferLeader(member.username);
        await auth.refreshUser();
      } else {
        await group.removeMember(member.username);
      }
    } catch (error) {
      if (mounted) showToast(context, errorText(error));
    }
  }
}
