import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app/theme/app_theme.dart';
import '../../shared/widgets/app_components.dart';
import '../grocery/data/grocery_models.dart';
import '../grocery/state/grocery_provider.dart';

/// Thống kê mua sắm và sử dụng (report/?from&to).
class StatsScreen extends StatefulWidget {
  const StatsScreen({super.key});

  @override
  State<StatsScreen> createState() => _StatsScreenState();
}

class _StatsScreenState extends State<StatsScreen> {
  int _days = 7;
  Map<String, dynamic>? _report;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final to = DateTime.now();
    final from = to.subtract(Duration(days: _days - 1));
    try {
      final data = await context
          .read<GroceryProvider>()
          .repository
          .getReport(from: isoDate(from), to: isoDate(to));
      if (mounted) {
        setState(() {
          _report = data;
          _error = null;
        });
      }
    } catch (error) {
      if (mounted) setState(() => _error = errorText(error));
    }
  }

  @override
  Widget build(BuildContext context) {
    final summary = jsonMap(_report?['summary']);
    final foods = jsonRecords(_report?['foods']);
    num n(String key) => num.tryParse('${summary[key] ?? 0}') ?? 0;
    String amount(Map<String, dynamic> f, String key) {
      final v = num.tryParse('${f[key] ?? 0}') ?? 0;
      final text = v == v.roundToDouble() ? v.toInt().toString() : '${(v * 100).round() / 100}';
      return '$text ${f['unitName'] ?? ''}';
    }

    List<Map<String, dynamic>> top(String key) => (foods
          .where((f) => (num.tryParse('${f[key]}') ?? 0) > 0)
          .toList()
        ..sort((a, b) => (num.tryParse('${b[key]}') ?? 0)
            .compareTo(num.tryParse('${a[key]}') ?? 0)))
        .take(5)
        .toList();

    Widget topCard(String title, String key, IconData icon, Color color) {
      final rows = top(key);
      return SurfaceCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(children: [
              Icon(icon, color: color),
              const SizedBox(width: 8),
              Text(title, style: Theme.of(context).textTheme.titleMedium),
            ]),
            const SizedBox(height: 8),
            if (rows.isEmpty)
              const Text('Chưa có dữ liệu', style: TextStyle(color: AppColors.muted)),
            for (final f in rows)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(children: [
                  Expanded(child: Text('${f['foodName']}')),
                  Text(amount(f, key),
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                ]),
              ),
          ],
        ),
      );
    }

    Widget tile(String label, String value, IconData icon, Color color) =>
        SurfaceCard(
          child: Row(children: [
            CircleAvatar(
                backgroundColor: color.withValues(alpha: .12),
                child: Icon(icon, color: color)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(value,
                    style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
                Text(label, style: const TextStyle(color: AppColors.muted, fontSize: 12)),
              ]),
            ),
          ]),
        );

    return PageBody(
      onRefresh: _load,
      children: [
        const PageHeader(
          title: 'Thống kê',
          subtitle: 'Nhà mình đã mua, dùng và bỏ đi những gì',
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: SegmentedButton<int>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: 7, label: Text('7 ngày')),
              ButtonSegment(value: 30, label: Text('30 ngày')),
              ButtonSegment(value: 90, label: Text('3 tháng')),
            ],
            selected: {_days},
            onSelectionChanged: (v) {
              setState(() => _days = v.first);
              _load();
            },
          ),
        ),
        const SizedBox(height: 16),
        if (_error != null)
          ErrorPanel(message: _error!, onRetry: _load)
        else if (_report == null)
          const Center(
              child: Padding(
                  padding: EdgeInsets.all(40), child: CircularProgressIndicator()))
        else ...[
          ResponsiveGrid(minItemWidth: 160, children: [
            tile('Lần mua', '${n('purchaseEvents')}', Icons.shopping_bag_outlined, AppColors.blue),
            tile('Lần nấu / dùng', '${n('consumeEvents')}', Icons.restaurant_outlined, AppColors.green),
            tile('Lần bỏ đi', '${n('discardEvents')}', Icons.delete_outline, AppColors.red),
            tile('Việc đi chợ còn lại', '${n('tasksOpen')}', Icons.checklist_rounded, AppColors.orange),
          ]),
          const SizedBox(height: 14),
          ResponsiveGrid(minItemWidth: 320, children: [
            topCard('Mua nhiều nhất', 'purchased', Icons.trending_up_rounded, AppColors.blue),
            topCard('Dùng nhiều nhất', 'consumed', Icons.restaurant_menu_rounded, AppColors.green),
            topCard('Bỏ đi nhiều nhất', 'discarded', Icons.delete_sweep_outlined, AppColors.red),
          ]),
        ],
      ],
    );
  }
}
