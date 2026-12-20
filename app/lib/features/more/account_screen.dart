import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../app/theme/app_theme.dart';
import '../../shared/widgets/app_components.dart';
import '../auth/state/auth_provider.dart';

class AccountScreen extends StatelessWidget {
  const AccountScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    return PageBody(
      maxWidth: 720,
      children: [
        const PageHeader(title: 'Tài khoản'),
        SurfaceCard(
          child: Row(children: [
            PersonAvatar(name: auth.displayName, size: 60, color: AppColors.green),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(auth.displayName, style: Theme.of(context).textTheme.titleLarge),
                Text('${auth.user['email'] ?? ''}',
                    style: const TextStyle(color: AppColors.muted)),
                const SizedBox(height: 4),
                InkWell(
                  onTap: () {
                    Clipboard.setData(ClipboardData(text: auth.username));
                    showToast(context, 'Đã sao chép username');
                  },
                  child: Text(auth.hasUsername
                          ? '@${auth.username}  ⧉'
                          : 'Chưa đặt username',
                      style: const TextStyle(
                          color: AppColors.green, fontWeight: FontWeight.w600)),
                ),
              ]),
            ),
          ]),
        ),
        const SizedBox(height: 14),
        SurfaceCard(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(children: [
            ListTile(
              leading: const Icon(Icons.badge_outlined),
              title: const Text('Sửa tên và username'),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => _editProfile(context),
            ),
            ListTile(
              leading: const Icon(Icons.lock_outline_rounded),
              title: const Text('Đổi mật khẩu'),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => _changePassword(context),
            ),
            ListTile(
              leading: const Icon(Icons.logout_rounded),
              title: const Text('Đăng xuất'),
              onTap: auth.logout,
            ),
          ]),
        ),
        const SizedBox(height: 24),
        Center(
          child: TextButton(
            style: TextButton.styleFrom(foregroundColor: AppColors.red),
            onPressed: () async {
              final ok = await confirmAction(context,
                  title: 'Xóa tài khoản vĩnh viễn?',
                  message:
                      'Tài khoản và dữ liệu cá nhân sẽ bị xóa, không khôi phục được.',
                  confirmLabel: 'Xóa tài khoản');
              if (!ok) return;
              try {
                await auth.deleteAccount();
              } catch (error) {
                if (context.mounted) showToast(context, errorText(error));
              }
            },
            child: const Text('Xóa tài khoản'),
          ),
        ),
      ],
    );
  }

  Future<void> _editProfile(BuildContext context) async {
    final auth = context.read<AuthProvider>();
    final name = TextEditingController(text: auth.displayName);
    final username = TextEditingController(
        text: auth.hasUsername ? auth.username : '');
    await showAdaptiveForm<void>(
      context: context,
      title: 'Hồ sơ',
      builder: (ctx, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
              controller: name,
              decoration: const InputDecoration(labelText: 'Tên hiển thị')),
          const SizedBox(height: 12),
          TextField(
              controller: username,
              decoration: const InputDecoration(
                  labelText: 'Username',
                  helperText: 'Người nhà dùng username này để mời bạn vào nhóm')),
          const SizedBox(height: 18),
          FilledButton(
            onPressed: () async {
              try {
                await auth.updateProfile(
                    name: name.text.trim(), username: username.text.trim());
                if (ctx.mounted) Navigator.pop(ctx);
              } catch (error) {
                if (ctx.mounted) showToast(ctx, errorText(error));
              }
            },
            child: const Text('Lưu'),
          ),
        ],
      ),
    );
    name.dispose();
    username.dispose();
  }

  Future<void> _changePassword(BuildContext context) async {
    final auth = context.read<AuthProvider>();
    final current = TextEditingController();
    final next = TextEditingController();
    await showAdaptiveForm<void>(
      context: context,
      title: 'Đổi mật khẩu',
      builder: (ctx, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
              controller: current,
              obscureText: true,
              decoration: const InputDecoration(labelText: 'Mật khẩu hiện tại')),
          const SizedBox(height: 12),
          TextField(
              controller: next,
              obscureText: true,
              decoration: const InputDecoration(labelText: 'Mật khẩu mới')),
          const SizedBox(height: 18),
          FilledButton(
            onPressed: () async {
              try {
                await auth.changePassword(
                    currentPassword: current.text, newPassword: next.text);
                if (ctx.mounted) Navigator.pop(ctx);
                if (context.mounted) showToast(context, 'Đã đổi mật khẩu');
              } catch (error) {
                if (ctx.mounted) showToast(ctx, errorText(error));
              }
            },
            child: const Text('Đổi mật khẩu'),
          ),
        ],
      ),
    );
    current.dispose();
    next.dispose();
  }
}
