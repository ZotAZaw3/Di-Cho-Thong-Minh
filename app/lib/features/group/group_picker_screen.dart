import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../app/theme/app_theme.dart';
import '../../shared/widgets/app_components.dart';
import '../admin/admin_screen.dart';
import '../auth/state/auth_provider.dart';
import 'invitations_screen.dart';
import 'state/group_provider.dart';

/// Màn chọn nhóm gia đình: hiện sau khi đăng nhập và khi bấm "Đổi nhóm gia đình".
/// Chọn một nhóm để vào trang chính, trả lời lời mời, hoặc tạo nhóm mới.
class GroupPickerScreen extends StatefulWidget {
  const GroupPickerScreen({super.key});

  @override
  State<GroupPickerScreen> createState() => _GroupPickerScreenState();
}

class _GroupPickerScreenState extends State<GroupPickerScreen> {
  final _name = TextEditingController(text: 'Nhà mình');
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _refresh();
    });
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    final auth = context.read<AuthProvider>();
    final invitations = context.read<GroupProvider>().loadInvitations();
    try {
      await auth.refreshUser();
    } catch (error) {
      if (mounted) showToast(context, errorText(error));
    }
    await invitations;
  }

  Future<void> _create() async {
    final auth = context.read<AuthProvider>();
    final group = context.read<GroupProvider>();
    setState(() => _busy = true);
    try {
      final id = await group.createGroup(_name.text.trim());
      await auth.refreshUser();
      await auth.enterGroup(id);
    } catch (error) {
      if (mounted) showToast(context, errorText(error));
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final group = context.watch<GroupProvider>();
    final groups = auth.groups;
    final titleStyle = Theme.of(context).textTheme.titleMedium;
    return Scaffold(
      body: SafeArea(
        child: PageBody(
          maxWidth: 560,
          onRefresh: _refresh,
          children: [
            const SizedBox(height: 24),
            const Center(child: BrandMark()),
            const SizedBox(height: 16),
            Text('Chào ${auth.displayName}!',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.headlineSmall),
            const SizedBox(height: 6),
            Text(
              groups.isEmpty
                  ? 'Bạn chưa ở nhóm gia đình nào. Tạo nhóm mới hoặc nhờ người nhà mời bạn vào.'
                  : 'Chọn nhóm gia đình để vào trang chính.',
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.muted),
            ),
            const SizedBox(height: 24),
            if (groups.isNotEmpty) ...[
              Text('Nhóm gia đình của bạn', style: titleStyle),
              const SizedBox(height: 10),
              for (final g in groups)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _GroupTile(g,
                      onTap: () => auth.enterGroup('${g['id']}')),
                ),
              const SizedBox(height: 14),
            ],
            if (group.invitationsError != null) ...[
              ErrorPanel(
                  message: group.invitationsError!,
                  onRetry: group.loadInvitations),
              const SizedBox(height: 14),
            ] else if (group.invitations.isNotEmpty) ...[
              Text('Lời mời (${group.invitations.length})', style: titleStyle),
              const SizedBox(height: 10),
              for (final i in group.invitations) InvitationCard(i),
              const SizedBox(height: 14),
            ],
            SurfaceCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('Tạo nhóm mới', style: titleStyle),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _name,
                    decoration: const InputDecoration(labelText: 'Tên nhóm'),
                  ),
                  const SizedBox(height: 12),
                  FilledButton(
                    style: FilledButton.styleFrom(
                        backgroundColor: AppColors.green,
                        minimumSize: const Size.fromHeight(48)),
                    onPressed: _busy ? null : _create,
                    child: const Text('Tạo nhóm và bắt đầu'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            SurfaceCard(
              child: Row(children: [
                Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                            auth.hasUsername
                                ? 'Gửi username này cho trưởng nhóm để được mời'
                                : 'Gửi email này cho trưởng nhóm để được mời',
                            style: const TextStyle(
                                color: AppColors.muted, fontSize: 12)),
                        const SizedBox(height: 4),
                        Text(auth.username,
                            style: const TextStyle(
                                fontSize: 18, fontWeight: FontWeight.w800)),
                      ]),
                ),
                IconButton(
                  tooltip: 'Sao chép',
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: auth.username));
                    showToast(context, 'Đã sao chép');
                  },
                  icon: const Icon(Icons.copy_rounded),
                ),
                IconButton(
                  tooltip: 'Kiểm tra lại',
                  onPressed: _refresh,
                  icon: const Icon(Icons.refresh_rounded),
                ),
              ]),
            ),
            if (auth.isSystemAdmin) ...[
              const SizedBox(height: 14),
              OutlinedButton.icon(
                onPressed: () => Navigator.of(context).push<void>(
                    MaterialPageRoute<void>(
                        builder: (_) => Scaffold(
                            appBar: AppBar(backgroundColor: AppColors.canvas),
                            body: const AdminScreen()))),
                icon: const Icon(Icons.admin_panel_settings_outlined),
                label: const Text('Vào trang Quản trị'),
              ),
            ],
            const SizedBox(height: 16),
            Center(
              child: TextButton(
                  onPressed: auth.logout, child: const Text('Đăng xuất')),
            ),
          ],
        ),
      ),
    );
  }
}

class _GroupTile extends StatelessWidget {
  const _GroupTile(this.group, {required this.onTap});

  final Map<String, dynamic> group;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
        color: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: AppColors.border),
        ),
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          leading: const CircleAvatar(
            backgroundColor: AppColors.greenLight,
            child: Icon(Icons.groups_2_rounded, color: AppColors.green),
          ),
          title: Text('${group['name'] ?? ''}',
              style: const TextStyle(fontWeight: FontWeight.w700)),
          subtitle: Text(
              '${group['memberCount'] ?? 0} thành viên · ${group['role'] == 'leader' ? 'Trưởng nhóm' : 'Thành viên'}'),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: onTap,
        ),
      );
}
