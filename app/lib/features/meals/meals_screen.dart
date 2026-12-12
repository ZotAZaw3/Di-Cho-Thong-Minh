import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app/theme/app_theme.dart';
import '../../shared/widgets/app_components.dart';
import '../grocery/data/grocery_models.dart';
import '../grocery/state/grocery_provider.dart';

const _mealIcons = {
  'breakfast': Icons.free_breakfast_outlined,
  'lunch': Icons.lunch_dining_outlined,
  'dinner': Icons.dinner_dining_outlined,
};

class MealsScreen extends StatefulWidget {
  const MealsScreen({super.key});

  @override
  State<MealsScreen> createState() => _MealsScreenState();
}

class _MealsScreenState extends State<MealsScreen> {
  DateTime _day = DateUtils.dateOnly(DateTime.now());

  DateTime get _weekStart => startOfWeek(_day);

  void _goWeek(int delta) {
    setState(() => _day = _day.add(Duration(days: 7 * delta)));
    // Dữ liệu đang tải ±30 ngày quanh một ngày; đi xa hơn thì tải lại quanh tuần mới.
    context.read<GroceryProvider>().loadMeals(around: _day);
  }

  @override
  Widget build(BuildContext context) {
    final grocery = context.watch<GroceryProvider>();
    final wide = isWide(context);
    final weekEnd = _weekStart.add(const Duration(days: 6));
    final today = DateUtils.dateOnly(DateTime.now());

    final weekNav = Row(children: [
      IconButton.outlined(
        tooltip: 'Tuần trước',
        onPressed: () => _goWeek(-1),
        icon: const Icon(Icons.chevron_left_rounded),
      ),
      Expanded(
        child: Text(
          'Tuần ${dayMonth(_weekStart)} – ${dayMonth(weekEnd)}',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.titleMedium,
        ),
      ),
      IconButton.outlined(
        tooltip: 'Tuần sau',
        onPressed: () => _goWeek(1),
        icon: const Icon(Icons.chevron_right_rounded),
      ),
      if (startOfWeek(today) != _weekStart) ...[
        const SizedBox(width: 6),
        TextButton(
          onPressed: () {
            setState(() => _day = today);
            grocery.loadMeals(around: today);
          },
          child: const Text('Về hôm nay'),
        ),
      ],
    ]);

    return PageBody(
      onRefresh: () => grocery.loadMeals(around: _day),
      children: [
        const PageHeader(
          title: 'Bữa ăn',
          subtitle: 'Lên thực đơn cả tuần, chọn món từ công thức hoặc tự gõ',
        ),
        weekNav,
        const SizedBox(height: 12),
        if (grocery.mealsError != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: ErrorPanel(
                message: grocery.mealsError!,
                onRetry: () => grocery.loadMeals(around: _day)),
          ),
        if (wide)
          _WeekGrid(weekStart: _weekStart, onAdd: _add, onOpen: _openMeal)
        else ...[
          _DayStrip(
            weekStart: _weekStart,
            selected: _day,
            meals: grocery.mealPlans,
            onSelect: (d) => setState(() => _day = d),
          ),
          const SizedBox(height: 16),
          Text('${friendlyDay(_day)}, ${fullDate(_day)}'
              .replaceFirst(RegExp(r' \d\d/\d\d,'), ','),
              style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 10),
          for (final code in mealLabels.keys) ...[
            _MealSlot(
              code: code,
              meals: _mealsOn(grocery.mealPlans, _day, code),
              onAdd: () => _add(_day, code),
              onOpen: _openMeal,
            ),
            const SizedBox(height: 12),
          ],
        ],
      ],
    );
  }

  Future<void> _add(DateTime day, String code) =>
      showMealForm(context, date: day, mealCode: code);

  Future<void> _openMeal(MealPlan meal) async {
    final grocery = context.read<GroceryProvider>();
    final recipe = grocery.recipeById(meal.recipeId);
    final action = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      constraints: const BoxConstraints(maxWidth: 520),
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
            title: Text(meal.title,
                style: const TextStyle(fontWeight: FontWeight.w700)),
            subtitle: Text(
                '${meal.mealType} · ${meal.date == null ? '' : fullDate(meal.date!)}'
                '${meal.servings.isEmpty ? '' : ' · ${meal.servings} phần'}'),
          ),
          if (recipe != null && !meal.cooked)
            ListTile(
              leading: const Icon(Icons.local_fire_department_outlined,
                  color: AppColors.orange),
              title: const Text('Đã nấu xong'),
              subtitle: const Text('Trừ nguyên liệu trong tủ lạnh'),
              onTap: () => Navigator.pop(ctx, 'cook'),
            ),
          ListTile(
            leading: const Icon(Icons.edit_outlined),
            title: const Text('Đổi món, ngày hoặc bữa'),
            onTap: () => Navigator.pop(ctx, 'edit'),
          ),
          ListTile(
            leading: const Icon(Icons.delete_outline, color: AppColors.red),
            title: const Text('Bỏ khỏi thực đơn'),
            onTap: () => Navigator.pop(ctx, 'delete'),
          ),
        ]),
      ),
    );
    if (!mounted || action == null) return;
    try {
      switch (action) {
        case 'cook':
          await grocery.cookMeal(meal.id);
          if (mounted) {
            showToast(context, 'Đã trừ nguyên liệu của ${meal.title}');
          }
        case 'edit':
          await showMealForm(context,
              date: meal.date ?? _day, mealCode: meal.mealCode, existing: meal);
        case 'delete':
          await grocery.deleteMealPlan(meal.id);
          if (mounted) showToast(context, 'Đã bỏ ${meal.title} khỏi thực đơn');
      }
    } catch (error) {
      if (mounted) showToast(context, errorText(error));
    }
  }
}

List<MealPlan> _mealsOn(List<MealPlan> all, DateTime day, String code) => all
    .where((m) =>
        m.date != null &&
        DateUtils.isSameDay(m.date, day) &&
        m.mealCode == code)
    .toList();

/// Dải 7 ngày cho điện thoại: thứ, ngày, tháng; chấm xanh nếu đã có món.
class _DayStrip extends StatelessWidget {
  const _DayStrip({
    required this.weekStart,
    required this.selected,
    required this.meals,
    required this.onSelect,
  });

  final DateTime weekStart;
  final DateTime selected;
  final List<MealPlan> meals;
  final ValueChanged<DateTime> onSelect;

  @override
  Widget build(BuildContext context) {
    final today = DateUtils.dateOnly(DateTime.now());
    return Row(children: [
      for (var i = 0; i < 7; i++)
        Expanded(
          child: Builder(builder: (context) {
            final day = weekStart.add(Duration(days: i));
            final isSelected = DateUtils.isSameDay(day, selected);
            final isToday = day == today;
            final count = meals
                .where(
                    (m) => m.date != null && DateUtils.isSameDay(m.date, day))
                .length;
            final fg = isSelected ? Colors.white : AppColors.ink;
            final sub = isSelected ? Colors.white70 : AppColors.muted;
            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: Material(
                color: isSelected ? AppColors.green : Colors.white,
                borderRadius: BorderRadius.circular(14),
                child: InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () => onSelect(day),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                          color: isToday && !isSelected
                              ? AppColors.green
                              : AppColors.border,
                          width: isToday ? 1.5 : 1),
                    ),
                    child: Column(children: [
                      Text(weekdayShort[i],
                          style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: sub)),
                      const SizedBox(height: 2),
                      Text('${day.day}',
                          style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              color: fg)),
                      Text('Th ${day.month}',
                          style: TextStyle(fontSize: 10, color: sub)),
                      const SizedBox(height: 4),
                      Container(
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: count == 0
                              ? Colors.transparent
                              : isSelected
                                  ? Colors.white
                                  : AppColors.green,
                        ),
                      ),
                    ]),
                  ),
                ),
              ),
            );
          }),
        ),
    ]);
  }
}

/// Một bữa (sáng/trưa/tối) của một ngày: các món + đúng một nút thêm.
class _MealSlot extends StatelessWidget {
  const _MealSlot({
    required this.code,
    required this.meals,
    required this.onAdd,
    required this.onOpen,
  });

  final String code;
  final List<MealPlan> meals;
  final VoidCallback onAdd;
  final ValueChanged<MealPlan> onOpen;

  @override
  Widget build(BuildContext context) => SurfaceCard(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(children: [
              Icon(_mealIcons[code], color: AppColors.orange, size: 20),
              const SizedBox(width: 8),
              Text(mealLabels[code]!,
                  style: Theme.of(context).textTheme.titleMedium),
            ]),
            const SizedBox(height: 8),
            for (final meal in meals)
              _MealChip(meal: meal, onTap: () => onOpen(meal)),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: onAdd,
                icon: const Icon(Icons.add_rounded, size: 18),
                label: Text(meals.isEmpty
                    ? 'Chọn món cho ${mealLabels[code]!.toLowerCase()}'
                    : 'Thêm món khác'),
              ),
            ),
          ],
        ),
      );
}

class _MealChip extends StatelessWidget {
  const _MealChip(
      {required this.meal, required this.onTap, this.compact = false});

  final MealPlan meal;
  final VoidCallback onTap;
  final bool compact;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Material(
          color: meal.cooked ? AppColors.greenLight : AppColors.yellowLight,
          borderRadius: BorderRadius.circular(10),
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: onTap,
            child: Padding(
              padding: EdgeInsets.symmetric(
                  horizontal: compact ? 8 : 12, vertical: compact ? 6 : 10),
              child: Row(children: [
                if (meal.cooked)
                  const Padding(
                    padding: EdgeInsets.only(right: 6),
                    child: Icon(Icons.check_circle,
                        size: 16, color: AppColors.green),
                  ),
                Expanded(
                  child: Text(meal.title,
                      maxLines: compact ? 2 : 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: compact ? 12 : 14)),
                ),
                if (!compact && meal.recipeId.isNotEmpty)
                  const Icon(Icons.menu_book_outlined,
                      size: 16, color: AppColors.muted),
              ]),
            ),
          ),
        ),
      );
}

/// Lưới tuần cho máy tính: 7 cột ngày × 3 hàng bữa.
class _WeekGrid extends StatelessWidget {
  const _WeekGrid({
    required this.weekStart,
    required this.onAdd,
    required this.onOpen,
  });

  final DateTime weekStart;
  final Future<void> Function(DateTime, String) onAdd;
  final ValueChanged<MealPlan> onOpen;

  @override
  Widget build(BuildContext context) {
    final meals = context.watch<GroceryProvider>().mealPlans;
    final today = DateUtils.dateOnly(DateTime.now());
    return SurfaceCard(
      padding: const EdgeInsets.all(8),
      child: Table(
        columnWidths: const {0: FixedColumnWidth(96)},
        border: const TableBorder(
          horizontalInside: BorderSide(color: AppColors.border),
          verticalInside: BorderSide(color: AppColors.border),
        ),
        children: [
          TableRow(children: [
            const SizedBox(),
            for (var i = 0; i < 7; i++)
              Builder(builder: (context) {
                final day = weekStart.add(Duration(days: i));
                final isToday = day == today;
                return Container(
                  margin: const EdgeInsets.all(4),
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  decoration: BoxDecoration(
                    color: isToday ? AppColors.green : null,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Column(children: [
                    Text(weekdayLong[i],
                        style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: isToday ? Colors.white : AppColors.muted)),
                    Text(dayMonth(day),
                        style: TextStyle(
                            fontWeight: FontWeight.w800,
                            color: isToday ? Colors.white : AppColors.ink)),
                  ]),
                );
              }),
          ]),
          for (final code in mealLabels.keys)
            TableRow(children: [
              Padding(
                padding: const EdgeInsets.all(10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(_mealIcons[code], color: AppColors.orange),
                    const SizedBox(height: 4),
                    Text(mealLabels[code]!,
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                  ],
                ),
              ),
              for (var i = 0; i < 7; i++)
                Builder(builder: (context) {
                  final day = weekStart.add(Duration(days: i));
                  final cell = _mealsOn(meals, day, code);
                  return ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 100),
                    child: Padding(
                      padding: const EdgeInsets.all(6),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (final meal in cell)
                            _MealChip(
                                meal: meal,
                                compact: true,
                                onTap: () => onOpen(meal)),
                          IconButton(
                            tooltip:
                                'Thêm ${mealLabels[code]!.toLowerCase()} ${dayMonth(day)}',
                            visualDensity: VisualDensity.compact,
                            color: AppColors.muted,
                            onPressed: () => onAdd(day, code),
                            icon: const Icon(Icons.add_rounded, size: 18),
                          ),
                        ],
                      ),
                    ),
                  );
                }),
            ]),
        ],
      ),
    );
  }
}

/// Form thêm/sửa món: chọn công thức hoặc gõ tên, chọn bữa và ngày.
Future<void> showMealForm(
  BuildContext context, {
  required DateTime date,
  String mealCode = 'dinner',
  MealPlan? existing,
  Recipe? recipe,
}) async {
  final grocery = context.read<GroceryProvider>();
  final title =
      TextEditingController(text: existing?.title ?? recipe?.name ?? '');
  var recipeId = existing?.recipeId ?? recipe?.id ?? '';
  var code = mealLabels.containsKey(mealCode) ? mealCode : 'dinner';
  var day = DateUtils.dateOnly(date);
  var busy = false;
  final cookable =
      grocery.suggestions.where((s) => s.canCook).map((s) => s.recipe);
  final quickPicks = {
    for (final r in [...cookable, ...grocery.recipes]) r.id: r,
  }.values.take(8).toList();

  await showAdaptiveForm<void>(
    context: context,
    title: existing == null ? 'Thêm món vào thực đơn' : 'Sửa món',
    builder: (ctx, setState) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: title,
          autofocus: existing == null && recipe == null,
          onChanged: (_) => setState(() => recipeId = ''),
          decoration: const InputDecoration(
            labelText: 'Tên món',
            hintText: 'Gõ tên hoặc chọn công thức bên dưới',
            prefixIcon: Icon(Icons.restaurant_menu_rounded),
          ),
        ),
        if (quickPicks.isNotEmpty && existing == null) ...[
          const SizedBox(height: 10),
          const Text('Chọn nhanh từ công thức',
              style: TextStyle(color: AppColors.muted, fontSize: 12)),
          const SizedBox(height: 6),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final r in quickPicks)
              ChoiceChip(
                label: Text(r.name),
                selected: recipeId == r.id,
                onSelected: (_) => setState(() {
                  recipeId = r.id;
                  title.text = r.name;
                }),
              ),
          ]),
        ],
        const SizedBox(height: 14),
        SegmentedButton<String>(
          showSelectedIcon: false,
          segments: [
            for (final entry in mealLabels.entries)
              ButtonSegment(
                  value: entry.key, label: Text(entry.value)),
          ],
          selected: {code},
          onSelectionChanged: (v) => setState(() => code = v.first),
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: () async {
            final picked = await showDatePicker(
              context: ctx,
              initialDate: day,
              firstDate: DateTime.now().subtract(const Duration(days: 60)),
              lastDate: DateTime.now().add(const Duration(days: 365)),
            );
            if (picked != null) setState(() => day = picked);
          },
          icon: const Icon(Icons.calendar_month_rounded),
          label: Text('${friendlyDay(day)} (${fullDate(day)})'),
        ),
        const SizedBox(height: 18),
        FilledButton(
          onPressed: busy
              ? null
              : () async {
                  final name = title.text.trim();
                  if (name.isEmpty) {
                    showToast(ctx, 'Nhập tên món');
                    return;
                  }
                  setState(() => busy = true);
                  try {
                    if (existing == null) {
                      await grocery.createMealPlan(
                        title: name,
                        date: isoDate(day),
                        mealType: code,
                        recipeId: recipeId,
                      );
                    } else {
                      await grocery.updateMealPlan(
                        mealId: existing.id,
                        title: name,
                        date: isoDate(day),
                        mealType: code,
                      );
                    }
                    if (ctx.mounted) Navigator.pop(ctx);
                    if (context.mounted) {
                      showToast(context,
                          'Đã xếp $name vào ${mealLabels[code]!.toLowerCase()}, ${friendlyDay(day).toLowerCase()}');
                    }
                  } catch (error) {
                    if (ctx.mounted) {
                      setState(() => busy = false);
                      showToast(ctx, errorText(error));
                    }
                  }
                },
          child: Text(existing == null ? 'Thêm vào thực đơn' : 'Lưu'),
        ),
      ],
    ),
  );
  title.dispose();
}
