import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app/theme/app_theme.dart';
import '../../shared/widgets/app_components.dart';
import '../auth/state/auth_provider.dart';
import '../fridge/fridge_screen.dart';
import '../grocery/data/grocery_models.dart';
import '../grocery/state/grocery_provider.dart';
import '../meals/meals_screen.dart' show showMealForm;
import '../recipes/recipes_screen.dart' show SuggestionCard;
import 'app_shell.dart';

/// Tổng quan trong ngày: đồ cần dùng sớm, thực đơn hôm nay, việc đi chợ, món gợi ý.
class TodayScreen extends StatelessWidget {
  const TodayScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final grocery = context.watch<GroceryProvider>();
    final today = DateUtils.dateOnly(DateTime.now());
    final expiring = grocery.fridgeItems
        .where((i) => i.isExpired || i.expiresSoon)
        .toList()
      ..sort((a, b) => a.expiryDate!.compareTo(b.expiryDate!));
    final todayMeals = grocery.mealPlans
        .where((m) => m.date != null && DateUtils.isSameDay(m.date, today))
        .toList();
    final openLists = grocery.shoppingLists.where((l) => !l.isFinished).toList()
      ..sort((a, b) =>
          (a.date ?? DateTime(9999)).compareTo(b.date ?? DateTime(9999)));
    final toBuy = openLists.expand((l) => l.tasks).where((t) => t.isTodo);
    final cookable = grocery.suggestions.where((s) => s.canCook).toList();
    final hour = DateTime.now().hour;
    final greeting = hour < 11
        ? 'Chào buổi sáng'
        : hour < 14
            ? 'Chào buổi trưa'
            : hour < 18
                ? 'Chào buổi chiều'
                : 'Chào buổi tối';

    void go(AppSection s) => AppShell.go(context, s);

    final stats = ResponsiveGrid(minItemWidth: 160, spacing: 10, children: [
      _StatTile(
        icon: Icons.warning_amber_rounded,
        color: expiring.isEmpty ? AppColors.green : AppColors.red,
        value: '${expiring.length}',
        label: 'món cần dùng sớm',
        onTap: () => go(AppSection.fridge),
      ),
      _StatTile(
        icon: Icons.shopping_basket_outlined,
        color: AppColors.blue,
        value: '${toBuy.length}',
        label: 'món cần mua',
        onTap: () => go(AppSection.shopping),
      ),
      _StatTile(
        icon: Icons.restaurant_outlined,
        color: AppColors.orange,
        value: '${todayMeals.length}',
        label: 'món trong thực đơn hôm nay',
        onTap: () => go(AppSection.meals),
      ),
      _StatTile(
        icon: Icons.auto_awesome_outlined,
        color: AppColors.green,
        value: '${cookable.length}',
        label: 'món nấu được ngay',
        onTap: () => go(AppSection.suggestions),
      ),
    ]);

    final expiringCard = _Card(
      title: 'Dùng sớm kẻo hỏng',
      action: 'Xem tủ lạnh',
      onAction: () => go(AppSection.fridge),
      child: expiring.isEmpty
          ? const _Muted('Không có món nào sắp hết hạn. Tuyệt!')
          : Column(children: [
              for (final item in expiring.take(5))
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: FridgeItemCard(
                      item: item, onTap: () => go(AppSection.fridge)),
                ),
            ]),
    );

    final mealsCard = _Card(
      title: 'Thực đơn hôm nay',
      action: 'Cả tuần',
      onAction: () => go(AppSection.meals),
      child: Column(children: [
        for (final code in mealLabels.keys)
          Builder(builder: (context) {
            final meals = todayMeals.where((m) => m.mealCode == code).toList();
            return ListTile(
              contentPadding: EdgeInsets.zero,
              leading: CircleAvatar(
                backgroundColor: AppColors.orangeLight,
                child: Icon(
                    const {
                      'breakfast': Icons.free_breakfast_outlined,
                      'lunch': Icons.lunch_dining_outlined,
                      'dinner': Icons.dinner_dining_outlined,
                    }[code],
                    color: AppColors.orange),
              ),
              title: Text(mealLabels[code]!,
                  style: const TextStyle(color: AppColors.muted, fontSize: 12)),
              subtitle: Text(
                meals.isEmpty
                    ? 'Chưa chọn món'
                    : meals.map((m) => m.title).join(', '),
                style: TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 15,
                    color: meals.isEmpty ? AppColors.muted : AppColors.ink),
              ),
              trailing: meals.isEmpty
                  ? TextButton(
                      onPressed: () =>
                          showMealForm(context, date: today, mealCode: code),
                      child: const Text('Chọn món'))
                  : null,
            );
          }),
      ]),
    );

    final shoppingCard = _Card(
      title: openLists.isEmpty ? 'Đi chợ' : 'Cần mua · ${openLists.first.name}',
      action: 'Mở danh sách',
      onAction: () => go(AppSection.shopping),
      child: openLists.isEmpty
          ? const _Muted('Chưa có danh sách nào đang mở.')
          : Wrap(spacing: 8, runSpacing: 8, children: [
              for (final task
                  in openLists.first.tasks.where((t) => t.isTodo).take(12))
                Chip(
                  avatar: const Icon(Icons.circle_outlined, size: 16),
                  label: Text('${task.name} · ${task.amountLabel}'),
                  backgroundColor: AppColors.blueLight,
                  side: BorderSide.none,
                ),
              if (openLists.first.tasks.isEmpty)
                const _Muted('Danh sách trống, thêm món cần mua nhé.')
              else if (!openLists.first.tasks.any((t) => t.isTodo))
                const _Muted(
                    'Đã lấy đủ. Mở danh sách và bấm "Hoàn tất đi chợ" để thêm vào tủ.'),
            ]),
    );

    final suggestCard = _Card(
      title: 'Hôm nay nấu gì?',
      action: 'Xem thêm',
      onAction: () => go(AppSection.suggestions),
      child: grocery.suggestions.isEmpty
          ? const _Muted('Thêm đồ vào tủ để nhận gợi ý.')
          : Column(children: [
              for (final s in grocery.suggestions.take(2))
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: SuggestionCard(suggestion: s),
                ),
            ]),
    );

    return PageBody(
      onRefresh: grocery.loadAll,
      children: [
        PageHeader(
          title: '$greeting, ${auth.displayName.split(' ').last}!',
          subtitle:
              '${weekdayLong[today.weekday - 1]}, ${fullDate(today)} · ${(auth.group['name'] ?? '').toString()}',
          action: PrimaryAction(
            label: isWide(context) ? 'Thêm đồ vào tủ' : 'Nhập đồ',
            icon: Icons.add_rounded,
            onPressed: () => showAddFridgeItem(context),
          ),
        ),
        stats,
        const SizedBox(height: 16),
        ResponsiveGrid(minItemWidth: 460, spacing: 16, children: [
          expiringCard,
          mealsCard,
          shoppingCard,
          suggestCard,
        ]),
      ],
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.icon,
    required this.color,
    required this.value,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final Color color;
  final String value;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: AppColors.border),
            ),
            child: Row(children: [
              CircleAvatar(
                  backgroundColor: color.withValues(alpha: .12),
                  child: Icon(icon, color: color)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(value,
                        style: const TextStyle(
                            fontSize: 22, fontWeight: FontWeight.w800)),
                    Text(label,
                        style: const TextStyle(
                            color: AppColors.muted, fontSize: 12)),
                  ],
                ),
              ),
            ]),
          ),
        ),
      );
}

class _Card extends StatelessWidget {
  const _Card({
    required this.title,
    required this.child,
    this.action,
    this.onAction,
  });

  final String title;
  final Widget child;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => SurfaceCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(children: [
              Expanded(
                  child: Text(title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleMedium)),
              if (action != null)
                TextButton(onPressed: onAction, child: Text(action!)),
            ]),
            const SizedBox(height: 6),
            child,
          ],
        ),
      );
}

class _Muted extends StatelessWidget {
  const _Muted(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Text(text, style: const TextStyle(color: AppColors.muted)),
      );
}
