import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app/theme/app_theme.dart';
import '../../shared/widgets/app_components.dart';
import '../grocery/data/grocery_models.dart';
import '../grocery/state/grocery_provider.dart';

/// Hộp thư thông báo (notification/): nhắc đồ sắp hết hạn / đã hết hạn.
class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  List<Map<String, dynamic>> _items = const [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final data =
          await context.read<GroceryProvider>().repository.getNotifications();
      _items = jsonRecords(data['notifications']);
      _error = null;
    } catch (error) {
      _error = errorText(error);
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _markRead([Object? id]) async {
    final grocery = context.read<GroceryProvider>();
    try {
      await grocery.repository.markNotificationsRead(id == null ? [] : [id]);
      await Future.wait([_load(), grocery.loadNotifications()]);
    } catch (error) {
      if (mounted) showToast(context, errorText(error));
    }
  }

  @override
  Widget build(BuildContext context) {
    final unread = _items.where((n) => n['isRead'] != true).length;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Thông báo'),
        actions: [
          if (unread > 0)
            TextButton(
                onPressed: () => _markRead(),
                child: const Text('Đánh dấu đã đọc hết')),
        ],
      ),
      body: PageBody(
        maxWidth: 720,
        onRefresh: _load,
        children: [
          if (_loading && _items.isEmpty)
            const Center(
                child: Padding(
                    padding: EdgeInsets.all(40),
                    child: CircularProgressIndicator()))
          else if (_error != null)
            ErrorPanel(message: _error!, onRetry: _load)
          else if (_items.isEmpty)
            const EmptyState(
              icon: Icons.notifications_none_rounded,
              title: 'Không có thông báo',
              message:
                  'Mỗi sáng app sẽ nhắc khi có đồ trong tủ sắp hết hạn.',
            )
          else
            for (final n in _items)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Material(
                  color: n['isRead'] == true ? Colors.white : AppColors.greenLight,
                  borderRadius: BorderRadius.circular(14),
                  child: ListTile(
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14)),
                    leading: CircleAvatar(
                      backgroundColor: n['type'] == 'EXPIRED'
                          ? AppColors.redLight
                          : AppColors.orangeLight,
                      child: Icon(
                        n['type'] == 'EXPIRED'
                            ? Icons.error_outline_rounded
                            : Icons.schedule_rounded,
                        color: n['type'] == 'EXPIRED'
                            ? AppColors.red
                            : AppColors.orange,
                      ),
                    ),
                    title: Text('${n['title'] ?? ''}',
                        style: TextStyle(
                            fontWeight: n['isRead'] == true
                                ? FontWeight.w500
                                : FontWeight.w700)),
                    subtitle: Text('${n['body'] ?? ''}'),
                    trailing: n['isRead'] == true
                        ? null
                        : const Icon(Icons.circle,
                            size: 10, color: AppColors.green),
                    onTap: n['isRead'] == true ? null : () => _markRead(n['id']),
                  ),
                ),
              ),
        ],
      ),
    );
  }
}
