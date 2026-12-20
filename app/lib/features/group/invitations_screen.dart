import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app/theme/app_theme.dart';
import '../../shared/widgets/app_components.dart';
import '../auth/state/auth_provider.dart';
import 'state/group_provider.dart';

/// Lời mời vào nhóm gia đình khác, đang chờ mình trả lời.
class InvitationsScreen extends StatefulWidget {
  const InvitationsScreen({super.key});

  @override
  State<InvitationsScreen> createState() => _InvitationsScreenState();
}

class _InvitationsScreenState extends State<InvitationsScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<GroupProvider>().loadInvitations();
    });
  }

  @override
  Widget build(BuildContext context) {
    final group = context.watch<GroupProvider>();
    return PageBody(
      maxWidth: 720,
      onRefresh: group.loadInvitations,
      children: [
        const PageHeader(
          title: 'Lời mời',
          subtitle:
              'Chấp nhận để tham gia, rồi bấm "Đổi nhóm gia đình" để vào nhóm đó.',
        ),
        if (group.invitationsError != null)
          ErrorPanel(
              message: group.invitationsError!, onRetry: group.loadInvitations)
        else if (group.invitations.isEmpty && group.loadingInvitations)
          const Center(
              child: Padding(
                  padding: EdgeInsets.all(40),
                  child: CircularProgressIndicator()))
        else if (group.invitations.isEmpty)
          const EmptyState(
            icon: Icons.mail_outline_rounded,
            title: 'Không có lời mời nào',
            message: 'Khi trưởng nhóm khác mời bạn, lời mời sẽ hiện ở đây.',
          )
        else
          for (final i in group.invitations) InvitationCard(i),
      ],
    );
  }
}

/// Một lời mời kèm nút chấp nhận / từ chối (dùng ở trang Lời mời và màn chọn nhóm).
class InvitationCard extends StatefulWidget {
  InvitationCard(this.invitation) : super(key: ValueKey(invitation.id));

  final GroupInvitation invitation;

  @override
  State<InvitationCard> createState() => _InvitationCardState();
}

class _InvitationCardState extends State<InvitationCard> {
  bool _busy = false;

  Future<void> _answer({required bool accept}) async {
    final auth = context.read<AuthProvider>();
    final group = context.read<GroupProvider>();
    // Thẻ biến mất sau khi trả lời nên giữ sẵn messenger để báo kết quả.
    final messenger = ScaffoldMessenger.of(context);
    final name = widget.invitation.groupName;
    setState(() => _busy = true);
    String message;
    try {
      await group.answerInvitation(widget.invitation.id, accept: accept);
      if (accept) await auth.refreshUser();
      message = accept
          ? 'Bạn đã tham gia "$name"'
          : 'Đã từ chối lời mời vào "$name"';
    } catch (error) {
      message = errorText(error);
    }
    if (mounted) setState(() => _busy = false);
    if (messenger.mounted) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(
            content: Text(message), behavior: SnackBarBehavior.floating));
    }
  }

  @override
  Widget build(BuildContext context) {
    final i = widget.invitation;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: SurfaceCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(i.groupName,
                style:
                    const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            const SizedBox(height: 2),
            Text('${i.inviterName} mời bạn · ${i.memberCount} thành viên',
                style: const TextStyle(color: AppColors.muted, fontSize: 13)),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: _busy ? null : () => _answer(accept: false),
                  child: const Text('Từ chối'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton(
                  style:
                      FilledButton.styleFrom(backgroundColor: AppColors.green),
                  onPressed: _busy ? null : () => _answer(accept: true),
                  child: const Text('Chấp nhận'),
                ),
              ),
            ]),
          ],
        ),
      ),
    );
  }
}
