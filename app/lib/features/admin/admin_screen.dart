import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app/theme/app_theme.dart';
import '../../shared/widgets/app_components.dart';
import 'data/admin_repository.dart';

/// Quản trị hệ thống: người dùng, danh mục, đơn vị, nhật ký API.
class AdminScreen extends StatefulWidget {
  const AdminScreen({super.key});

  @override
  State<AdminScreen> createState() => _AdminScreenState();
}

class _AdminScreenState extends State<AdminScreen> {
  int _tab = 0;
  List<Map<String, dynamic>> _rows = const [];
  bool _loading = false;
  String? _error;
  String _query = '';

  static const _tabs = ['Người dùng', 'Danh mục', 'Đơn vị', 'Nhật ký'];
  String get _kind => _tab == 1 ? 'category' : 'unit';

  AdminRepository get _repo => context.read<AdminRepository>();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      _rows = switch (_tab) {
        0 => await _repo.getUsers(q: _query),
        3 => await _repo.getLogs(),
        _ => await _repo.getEntries(_kind),
      };
      _error = null;
    } catch (error) {
      _error = errorText(error);
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _run(Future<void> Function() action) async {
    try {
      await action();
      await _load();
    } catch (error) {
      if (mounted) showToast(context, errorText(error));
    }
  }

  Future<String?> _ask(String title, [String initial = '']) async {
    final controller = TextEditingController(text: initial);
    final value = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(
            controller: controller,
            autofocus: true,
            onSubmitted: (v) => Navigator.pop(ctx, v)),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Hủy')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, controller.text),
              child: const Text('Lưu')),
        ],
      ),
    );
    controller.dispose();
    return value == null || value.trim().isEmpty ? null : value.trim();
  }

  @override
  Widget build(BuildContext context) {
    final label = _tab == 1 ? 'danh mục' : 'đơn vị';
    return PageBody(
      onRefresh: _load,
      children: [
        PageHeader(
          title: 'Quản trị',
          subtitle: 'Dành cho quản trị viên hệ thống',
          action: (_tab == 1 || _tab == 2)
              ? PrimaryAction(
                  label: 'Thêm $label',
                  onPressed: () async {
                    final name = await _ask('Thêm $label');
                    if (name != null) _run(() => _repo.createEntry(_kind, name));
                  })
              : null,
        ),
        SegmentedButton<int>(
          showSelectedIcon: false,
          segments: [
            for (var i = 0; i < _tabs.length; i++)
              ButtonSegment(value: i, label: Text(_tabs[i])),
          ],
          selected: {_tab},
          onSelectionChanged: (v) {
            setState(() {
              _tab = v.first;
              _rows = const [];
            });
            _load();
          },
        ),
        const SizedBox(height: 12),
        if (_tab == 0)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: TextField(
              onSubmitted: (v) {
                _query = v.trim();
                _load();
              },
              decoration: const InputDecoration(
                  hintText: 'Tìm theo tên hoặc email, Enter để tìm',
                  prefixIcon: Icon(Icons.search_rounded)),
            ),
          ),
        if (_loading && _rows.isEmpty)
          const Center(
              child: Padding(
                  padding: EdgeInsets.all(40), child: CircularProgressIndicator()))
        else if (_error != null)
          ErrorPanel(message: _error!, onRetry: _load)
        else
          SurfaceCard(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(children: [
              for (final row in _rows) _rowFor(row, label),
              if (_rows.isEmpty)
                const Padding(
                    padding: EdgeInsets.all(20), child: Text('Không có dữ liệu')),
            ]),
          ),
      ],
    );
  }

  /// Server trả giờ UTC; hiển thị theo giờ của máy.
  static String _localTime(Object? value) {
    final time = DateTime.tryParse('$value')?.toLocal();
    return time == null ? '' : time.toString().split('.').first;
  }

  Widget _rowFor(Map<String, dynamic> row, String label) {
    switch (_tab) {
      case 0:
        final blocked = row['status'] == 'blocked';
        return ListTile(
          leading: PersonAvatar(name: '${row['name'] ?? row['email']}', size: 38),
          title: Text('${row['name'] ?? ''}'),
          subtitle: Text('${row['email']} · ${row['role']}'),
          trailing: Row(mainAxisSize: MainAxisSize.min, children: [
            Pill(blocked ? 'Đã khóa' : 'Hoạt động',
                color: blocked ? AppColors.red : AppColors.green),
            IconButton(
              tooltip: blocked ? 'Mở khóa' : 'Khóa',
              onPressed: () async {
                final ok = await confirmAction(context,
                    title: blocked ? 'Mở khóa tài khoản?' : 'Khóa tài khoản?',
                    message: '${row['email']}',
                    confirmLabel: blocked ? 'Mở khóa' : 'Khóa',
                    destructive: !blocked);
                if (ok) {
                  _run(() => _repo.setUserBlocked(
                      userId: '${row['id']}', blocked: !blocked));
                }
              },
              icon: Icon(blocked
                  ? Icons.lock_open_rounded
                  : Icons.lock_outline_rounded),
            ),
          ]),
        );
      case 3:
        final ok = (int.tryParse('${row['status']}') ?? 0) < 400;
        return ListTile(
          dense: true,
          leading: Pill('${row['method']}',
              color: ok ? AppColors.blue : AppColors.red),
          title: Text('${row['path']}', maxLines: 1, overflow: TextOverflow.ellipsis),
          subtitle: Text(
              '${row['email'] ?? 'khách'} · ${row['status']} · ${row['durationMs']}ms · ${_localTime(row['createdAt'])}'),
        );
      default:
        final name = '${row['name']}';
        return ListTile(
          title: Text(name),
          trailing: Row(mainAxisSize: MainAxisSize.min, children: [
            IconButton(
              tooltip: 'Đổi tên',
              onPressed: () async {
                final next = await _ask('Đổi tên $label', name);
                if (next != null && next != name) {
                  _run(() => _repo.renameEntry(_kind, name, next));
                }
              },
              icon: const Icon(Icons.edit_outlined),
            ),
            IconButton(
              tooltip: 'Xóa',
              onPressed: () async {
                final ok = await confirmAction(context,
                    title: 'Xóa $label "$name"?',
                    message: 'Chỉ xóa được khi không còn thực phẩm nào dùng.');
                if (ok) _run(() => _repo.deleteEntry(_kind, name));
              },
              icon: const Icon(Icons.delete_outline, color: AppColors.red),
            ),
          ]),
        );
    }
  }
}
