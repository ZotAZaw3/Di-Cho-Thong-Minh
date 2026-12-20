import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app/theme/app_theme.dart';
import '../../shared/widgets/app_components.dart';
import '../grocery/data/grocery_models.dart';
import '../grocery/data/ingredient_check.dart';
import '../grocery/state/grocery_provider.dart';
import '../recipes/recipes_screen.dart'
    show BuyMissingButton, IngredientNeedRow, SuggestionCard, openRecipe;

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
    final needs = grocery.upcomingMealNeeds();
    final weekNeeds = [
      for (final meal in grocery.mealPlans)
        if (meal.date != null && startOfWeek(meal.date!) == _weekStart)
          ...?needs[meal.id],
    ];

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
        PageHeader(
          title: 'Bữa ăn',
          subtitle: 'Lên thực đơn cả tuần, chọn món từ công thức hoặc tự gõ',
          action: PrimaryAction(
            label: 'Gợi ý món',
            icon: Icons.auto_awesome,
            onPressed: () => _suggest(_day.isBefore(today) ? today : _day),
          ),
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
        if (weekNeeds.any((n) => n.isMissing)) ...[
          _WeekMissing(needs: weekNeeds),
          const SizedBox(height: 12),
        ],
        if (wide)
          _WeekGrid(
              weekStart: _weekStart,
              needs: needs,
              onAdd: _add,
              onOpen: _openMeal)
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
              needs: needs,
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

  /// Món nấu được từ đồ trong tủ; chọn một món thì mở form xếp vào thực đơn.
  Future<void> _suggest(DateTime day) async {
    final grocery = context.read<GroceryProvider>();
    grocery.loadSuggestions();
    final recipe = await showAdaptiveForm<Recipe>(
      context: context,
      title: 'Gợi ý từ đồ trong tủ',
      builder: (ctx, _) {
        final items = ctx.watch<GroceryProvider>().suggestions;
        if (items.isEmpty) {
          return const Text(
            'Chưa có món nào dùng được đồ đang có. Thêm đồ vào tủ lạnh hoặc thêm công thức nhé.',
            style: TextStyle(color: AppColors.muted),
          );
        }
        return Column(children: [
          for (final s in items)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: SuggestionCard(
                suggestion: s,
                actionLabel: 'Chọn món này',
                onPick: () => Navigator.pop(ctx, s.recipe),
              ),
            ),
        ]);
      },
    );
    if (recipe != null && mounted) {
      await showMealForm(context, date: day, recipe: recipe);
    }
  }

  Future<void> _openMeal(MealPlan meal) async {
    final grocery = context.read<GroceryProvider>();
    final recipe = grocery.recipeById(meal.recipeId);
    final needs = recipe == null || meal.cooked
        ? const <IngredientNeed>[]
        : grocery.upcomingMealNeeds()[meal.id] ??
            grocery.needsFor(recipe, servings: meal.servings);
    final action = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      constraints: const BoxConstraints(maxWidth: 520),
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
            title: Text(meal.title,
                style: const TextStyle(fontWeight: FontWeight.w700)),
            subtitle: Text(
                '${meal.mealType} · ${meal.date == null ? '' : fullDate(meal.date!)}'
                '${meal.servings.isEmpty ? '' : ' · ${meal.servings} phần'}'),
          ),
          if (needs.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Column(children: [
                for (final need in needs) IngredientNeedRow(need: need),
              ]),
            ),
          if (needs.any((n) => n.needsBuying))
            ListTile(
              leading: const Icon(Icons.add_shopping_cart_rounded,
                  color: AppColors.blue),
              title: const Text('Mua nguyên liệu còn thiếu'),
              subtitle: const Text('Thêm vào danh sách đi chợ'),
              onTap: () => Navigator.pop(ctx, 'buy'),
            ),
          if (recipe != null)
            ListTile(
              leading: const Icon(Icons.menu_book_outlined,
                  color: AppColors.green),
              title: const Text('Xem công thức'),
              onTap: () => Navigator.pop(ctx, 'recipe'),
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
        ])),
      ),
    );
    if (!mounted || action == null) return;
    try {
      switch (action) {
        case 'buy':
          final message = await grocery.addNeedsToShopping(needs);
          if (mounted) showToast(context, message);
        case 'recipe':
          await openRecipe(context, recipe!.id);
        case 'cook':
          final short = needs.where((n) => n.isMissing).map((n) => n.name);
          if (short.isNotEmpty) {
            final ok = await confirmAction(context,
                title: 'Vẫn nấu khi thiếu đồ?',
                message:
                    'Tủ lạnh thiếu: ${short.join(', ')}. Chỉ trừ phần đang có.',
                confirmLabel: 'Vẫn nấu',
                destructive: false);
            if (!ok) return;
          }
          await grocery.cookMeal(meal.id, force: short.isNotEmpty);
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
    required this.needs,
    required this.onAdd,
    required this.onOpen,
  });

  final String code;
  final List<MealPlan> meals;
  final Map<String, List<IngredientNeed>> needs;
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
              _MealChip(
                  meal: meal,
                  needs: needs[meal.id],
                  onTap: () => onOpen(meal)),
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
      {required this.meal,
      required this.onTap,
      this.needs,
      this.compact = false});

  final MealPlan meal;

  /// null: món tự gõ, đã nấu hoặc đã qua ngày, không có gì để báo.
  final List<IngredientNeed>? needs;
  final VoidCallback onTap;
  final bool compact;

  Widget _status(List<IngredientNeed> needs) {
    final missing = needs.where((n) => n.isMissing).toList();
    final buying = missing.every((n) => !n.needsBuying);
    final (text, color) = missing.isEmpty
        ? ('Đủ nguyên liệu', AppColors.green)
        : buying
            ? ('Chờ đi chợ', AppColors.blue)
            : compact
                ? ('Thiếu ${missing.length}', AppColors.orange)
                : (
                    'Thiếu ${missing.map((n) => n.name).join(', ')}',
                    AppColors.orange
                  );
    return Text(text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
            color: color, fontSize: 11, fontWeight: FontWeight.w600));
  }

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
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(meal.title,
                          maxLines: compact ? 2 : 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: compact ? 12 : 14)),
                      if (needs != null && needs!.isNotEmpty) _status(needs!),
                    ],
                  ),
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

/// Tổng nguyên liệu còn thiếu cho các món sắp nấu trong tuần đang xem.
class _WeekMissing extends StatelessWidget {
  const _WeekMissing({required this.needs});

  final List<IngredientNeed> needs;

  @override
  Widget build(BuildContext context) {
    final names = {
      for (final n in needs)
        if (n.needsBuying) n.name,
    };
    return SurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            names.isEmpty
                ? 'Nguyên liệu còn thiếu đã có trong danh sách đi chợ'
                : 'Tuần này còn thiếu ${names.length} nguyên liệu',
            style: TextStyle(
                fontWeight: FontWeight.w700,
                color: names.isEmpty ? AppColors.blue : AppColors.orange),
          ),
          if (names.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(names.join(', '),
                style: const TextStyle(color: AppColors.muted)),
          ],
          BuyMissingButton(needs: needs, label: 'Thêm hết vào danh sách đi chợ'),
        ],
      ),
    );
  }
}

/// Lưới tuần cho máy tính: 7 cột ngày × 3 hàng bữa.
class _WeekGrid extends StatelessWidget {
  const _WeekGrid({
    required this.weekStart,
    required this.needs,
    required this.onAdd,
    required this.onOpen,
  });

  final DateTime weekStart;
  final Map<String, List<IngredientNeed>> needs;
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
                                needs: needs[meal.id],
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
  final suggestions = grocery.suggestions.take(6).toList();
  final suggestedIds = {for (final s in suggestions) s.recipe.id};
  final others = grocery.recipes
      .where((r) => !suggestedIds.contains(r.id))
      .take(8)
      .toList();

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
        for (final (label, picks) in [
          (
            'Gợi ý từ đồ trong tủ',
            [
              for (final s in suggestions)
                (
                  s.recipe,
                  s.canCook ? ' · đủ đồ' : ' · thiếu ${s.missing.length}'
                ),
            ]
          ),
          ('Công thức khác', [for (final r in others) (r, '')]),
        ])
          if (picks.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(label,
                style: const TextStyle(color: AppColors.muted, fontSize: 12)),
            const SizedBox(height: 6),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final (r, note) in picks)
                ChoiceChip(
                  label: Text('${r.name}$note'),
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
                  // Gõ đúng tên một công thức thì coi như chọn công thức đó.
                  if (recipeId.isEmpty) {
                    for (final r in grocery.recipes) {
                      if (r.name.toLowerCase() == name.toLowerCase()) {
                        recipeId = r.id;
                      }
                    }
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
                        recipeId:
                            recipeId == existing.recipeId ? null : recipeId,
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
