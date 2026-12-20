import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app/theme/app_theme.dart';
import '../../shared/widgets/app_components.dart';
import '../fridge/fridge_screen.dart' show FoodNameField;
import '../grocery/data/grocery_models.dart';
import '../grocery/data/ingredient_check.dart';
import '../grocery/state/grocery_provider.dart';
import '../more/ensure_food.dart';
import '../meals/meals_screen.dart' show showMealForm;

enum _RecipeFilter { all, cookable, favorite }

class RecipesScreen extends StatefulWidget {
  const RecipesScreen({super.key});

  @override
  State<RecipesScreen> createState() => _RecipesScreenState();
}

class _RecipesScreenState extends State<RecipesScreen> {
  String _query = '';
  _RecipeFilter _filter = _RecipeFilter.all;

  @override
  Widget build(BuildContext context) {
    final grocery = context.watch<GroceryProvider>();
    final cookable = {
      for (final s in grocery.suggestions)
        if (s.canCook) s.recipe.id,
    };
    final visible = grocery.recipes.where((r) {
      if (!r.name.toLowerCase().contains(_query)) return false;
      return switch (_filter) {
        _RecipeFilter.all => true,
        _RecipeFilter.cookable => cookable.contains(r.id),
        _RecipeFilter.favorite => r.isFavorite,
      };
    }).toList();

    return PageBody(
      onRefresh: () =>
          Future.wait([grocery.loadRecipes(), grocery.loadSuggestions()]),
      children: [
        PageHeader(
          title: 'Công thức',
          subtitle: '${grocery.recipes.length} món · ${cookable.length} món nấu được ngay',
          action: PrimaryAction(
            label: isWide(context) ? 'Công thức mới' : 'Thêm',
            onPressed: () => showRecipeForm(context),
          ),
        ),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            SizedBox(
              width: isWide(context) ? 320 : double.infinity,
              child: TextField(
                onChanged: (v) =>
                    setState(() => _query = v.trim().toLowerCase()),
                decoration: const InputDecoration(
                    hintText: 'Tìm công thức',
                    prefixIcon: Icon(Icons.search_rounded)),
              ),
            ),
            for (final (value, label) in [
              (_RecipeFilter.all, 'Tất cả'),
              (_RecipeFilter.cookable, 'Nấu được ngay'),
              (_RecipeFilter.favorite, 'Yêu thích'),
            ])
              ChoiceChip(
                label: Text(label),
                selected: _filter == value,
                onSelected: (_) => setState(() => _filter = value),
              ),
          ],
        ),
        const SizedBox(height: 16),
        if (grocery.loadingRecipes && grocery.recipes.isEmpty)
          const Center(
              child: Padding(
                  padding: EdgeInsets.all(40),
                  child: CircularProgressIndicator()))
        else if (grocery.recipesError != null && grocery.recipes.isEmpty)
          ErrorPanel(
              message: grocery.recipesError!, onRetry: grocery.loadRecipes)
        else if (visible.isEmpty)
          EmptyState(
            icon: Icons.menu_book_outlined,
            title: _filter == _RecipeFilter.favorite
                ? 'Chưa có món yêu thích'
                : 'Không có công thức phù hợp',
            message: _filter == _RecipeFilter.favorite
                ? 'Bấm trái tim ở món bạn thích để lưu lại đây.'
                : null,
          )
        else
          ResponsiveGrid(
            minItemWidth: 300,
            children: [
              for (final recipe in visible)
                RecipeCard(
                  recipe: recipe,
                  canCook: cookable.contains(recipe.id),
                  onTap: () => openRecipe(context, recipe.id),
                ),
            ],
          ),
      ],
    );
  }
}

class RecipeCard extends StatelessWidget {
  const RecipeCard({
    required this.recipe,
    required this.onTap,
    this.canCook = false,
    super.key,
  });

  final Recipe recipe;
  final VoidCallback onTap;
  final bool canCook;

  @override
  Widget build(BuildContext context) {
    final grocery = context.read<GroceryProvider>();
    final minutes = recipe.prepMinutes + recipe.cookMinutes;
    return Material(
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
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: AppColors.orangeLight,
                borderRadius: BorderRadius.circular(14),
              ),
              child: const Icon(Icons.ramen_dining_outlined,
                  color: AppColors.orange, size: 28),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(recipe.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontWeight: FontWeight.w700, fontSize: 15)),
                  const SizedBox(height: 3),
                  Text(
                    recipe.description.isEmpty
                        ? '${recipe.ingredients.length} nguyên liệu'
                        : recipe.description,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style:
                        const TextStyle(color: AppColors.muted, fontSize: 12),
                  ),
                  const SizedBox(height: 6),
                  Wrap(spacing: 6, runSpacing: 4, children: [
                    if (minutes > 0) Pill('$minutes phút', color: AppColors.blue),
                    if (canCook)
                      const Pill('Đủ nguyên liệu', color: AppColors.green),
                  ]),
                ],
              ),
            ),
            IconButton(
              tooltip: recipe.isFavorite ? 'Bỏ yêu thích' : 'Yêu thích',
              onPressed: () async {
                try {
                  await grocery.toggleFavorite(recipe);
                } catch (error) {
                  if (context.mounted) showToast(context, errorText(error));
                }
              },
              icon: Icon(
                recipe.isFavorite
                    ? Icons.favorite_rounded
                    : Icons.favorite_border_rounded,
                color: AppColors.red,
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Mở chi tiết: trang mới trên điện thoại, hộp thoại lớn trên máy tính.
Future<void> openRecipe(BuildContext context, String recipeId) {
  if (isWide(context)) {
    return showDialog<void>(
      context: context,
      builder: (_) => Dialog(
        backgroundColor: AppColors.canvas,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 820, maxHeight: 720),
          child: RecipeDetailScreen(recipeId: recipeId),
        ),
      ),
    );
  }
  return Navigator.of(context).push<void>(MaterialPageRoute<void>(
      builder: (_) => RecipeDetailScreen(recipeId: recipeId)));
}

class RecipeDetailScreen extends StatelessWidget {
  const RecipeDetailScreen({required this.recipeId, super.key});

  final String recipeId;

  @override
  Widget build(BuildContext context) {
    final grocery = context.watch<GroceryProvider>();
    final recipe = grocery.recipeById(recipeId);
    if (recipe == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: Text('Công thức không còn tồn tại.')),
      );
    }
    final needs = grocery.needsFor(recipe);
    final missing = needs.where((n) => n.isMissing).length;
    final wide = isWide(context);
    final steps = recipe.steps;

    final ingredients = SurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            Text('Nguyên liệu',
                style: Theme.of(context).textTheme.titleMedium),
            const Spacer(),
            Text(
                missing == 0
                    ? 'Đủ hết'
                    : 'Thiếu $missing/${recipe.ingredients.length}',
                style: TextStyle(
                    color: missing == 0 ? AppColors.green : AppColors.orange,
                    fontWeight: FontWeight.w700)),
          ]),
          const SizedBox(height: 8),
          for (final need in needs) IngredientNeedRow(need: need),
          if (recipe.ingredients.isEmpty)
            const Text('Chưa có nguyên liệu.',
                style: TextStyle(color: AppColors.muted)),
          BuyMissingButton(needs: needs),
        ],
      ),
    );

    final method = SurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Cách làm', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 10),
          for (var i = 0; i < steps.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CircleAvatar(
                    radius: 12,
                    backgroundColor: AppColors.greenLight,
                    child: Text('${i + 1}',
                        style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.green,
                            fontWeight: FontWeight.w700)),
                  ),
                  const SizedBox(width: 10),
                  Expanded(child: Text(steps[i])),
                ],
              ),
            ),
          if (steps.isEmpty)
            const Text('Chưa có hướng dẫn.',
                style: TextStyle(color: AppColors.muted)),
        ],
      ),
    );

    return Scaffold(
      backgroundColor: AppColors.canvas,
      appBar: AppBar(
        backgroundColor: AppColors.canvas,
        title: Text(recipe.name),
        actions: [
          IconButton(
            tooltip: recipe.isFavorite ? 'Bỏ yêu thích' : 'Yêu thích',
            onPressed: () => grocery.toggleFavorite(recipe),
            icon: Icon(
                recipe.isFavorite
                    ? Icons.favorite_rounded
                    : Icons.favorite_border_rounded,
                color: AppColors.red),
          ),
          PopupMenuButton<String>(
            onSelected: (value) async {
              if (value == 'edit') {
                await showRecipeForm(context, recipe: recipe);
              } else if (value == 'delete') {
                final ok = await confirmAction(context,
                    title: 'Xóa công thức?',
                    message: 'Xóa "${recipe.name}" khỏi sổ công thức của nhà.');
                if (!ok) return;
                try {
                  await grocery.deleteRecipe(recipe.id);
                  if (context.mounted) Navigator.pop(context);
                } catch (error) {
                  if (context.mounted) showToast(context, errorText(error));
                }
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'edit', child: Text('Sửa công thức')),
              PopupMenuItem(value: 'delete', child: Text('Xóa công thức')),
            ],
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          if (recipe.description.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text(recipe.description,
                  style: const TextStyle(color: AppColors.muted)),
            ),
          Wrap(spacing: 8, runSpacing: 8, children: [
            if (recipe.prepMinutes > 0)
              Pill('Sơ chế ${recipe.prepMinutes} phút', color: AppColors.blue),
            if (recipe.cookMinutes > 0)
              Pill('Nấu ${recipe.cookMinutes} phút', color: AppColors.orange),
            if (recipe.servings.isNotEmpty)
              Pill('${recipe.servings} phần ăn', color: AppColors.green),
          ]),
          const SizedBox(height: 12),
          FilledButton.icon(
            style: FilledButton.styleFrom(
                backgroundColor: AppColors.green,
                minimumSize: const Size.fromHeight(48)),
            onPressed: () => showMealForm(context,
                date: DateTime.now(), mealCode: 'dinner', recipe: recipe),
            icon: const Icon(Icons.event_available_rounded),
            label: const Text('Thêm vào thực đơn'),
          ),
          const SizedBox(height: 12),
          if (wide)
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(flex: 2, child: ingredients),
              const SizedBox(width: 12),
              Expanded(flex: 3, child: method),
            ])
          else ...[
            ingredients,
            const SizedBox(height: 12),
            method,
          ],
        ],
      ),
    );
  }
}

/// Một dòng nguyên liệu: đủ / thiếu bao nhiêu / đã có trong danh sách đi chợ.
class IngredientNeedRow extends StatelessWidget {
  const IngredientNeedRow({required this.need, super.key});

  final IngredientNeed need;

  @override
  Widget build(BuildContext context) {
    final n = need;
    String amount(double v) => '${formatQuantity(v)} ${n.unit}'.trim();
    final color = n.enough
        ? AppColors.green
        : n.needsBuying
            ? AppColors.orange
            : n.optional
                ? AppColors.muted
                : AppColors.blue;
    final note = n.enough || n.optional
        ? null
        : n.needsBuying
            ? 'Có ${amount(n.have)}, cần mua ${amount(n.toBuy)}'
            : 'Phần thiếu đã có trong danh sách đi chợ';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(children: [
        Icon(
            n.enough
                ? Icons.check_circle_rounded
                : n.needsBuying || n.optional
                    ? Icons.radio_button_unchecked
                    : Icons.shopping_basket_outlined,
            size: 18,
            color: color),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(n.name + (n.optional ? ' (tùy chọn)' : '')),
              if (note != null)
                Text(note, style: TextStyle(color: color, fontSize: 12)),
            ],
          ),
        ),
        Text(amount(n.need), style: const TextStyle(color: AppColors.muted)),
      ]),
    );
  }
}

/// Nút đưa phần còn thiếu vào danh sách đi chợ; tự ẩn khi không còn gì phải mua.
class BuyMissingButton extends StatelessWidget {
  const BuyMissingButton({
    required this.needs,
    this.label = 'Mua nguyên liệu còn thiếu',
    super.key,
  });

  final List<IngredientNeed> needs;
  final String label;

  @override
  Widget build(BuildContext context) {
    final grocery = context.watch<GroceryProvider>();
    if (!needs.any((n) => n.needsBuying)) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: OutlinedButton.icon(
        onPressed: grocery.addingMissing
            ? null
            : () async {
                try {
                  final message = await grocery.addNeedsToShopping(needs);
                  if (context.mounted) showToast(context, message);
                } catch (error) {
                  if (context.mounted) showToast(context, errorText(error));
                }
              },
        icon: const Icon(Icons.add_shopping_cart_rounded),
        label: Text(label),
      ),
    );
  }
}

/// Thêm / sửa công thức: tên, mô tả, thời gian, nguyên liệu, các bước (mỗi dòng 1 bước).
Future<void> showRecipeForm(BuildContext context, {Recipe? recipe}) async {
  final grocery = context.read<GroceryProvider>();
  if (grocery.foods.isEmpty) await grocery.loadFoods();
  if (!context.mounted) return;
  final name = TextEditingController(text: recipe?.name ?? '');
  final description = TextEditingController(text: recipe?.description ?? '');
  final minutes = TextEditingController(
      text: recipe == null || recipe.cookMinutes == 0
          ? ''
          : '${recipe.cookMinutes}');
  final steps = TextEditingController(text: recipe?.steps.join('\n') ?? '');
  final rows = <_IngredientRow>[
    for (final item in recipe?.ingredients ?? const <RecipeIngredient>[])
      _IngredientRow(item.name, item.quantity, item.unit),
  ];
  if (rows.isEmpty) rows.add(_IngredientRow('', '1', ''));
  var seed = 0;
  var busy = false;

  await showAdaptiveForm<void>(
    context: context,
    title: recipe == null ? 'Công thức mới' : 'Sửa công thức',
    builder: (ctx, setState) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
            controller: name,
            decoration: const InputDecoration(labelText: 'Tên món')),
        const SizedBox(height: 10),
        TextField(
            controller: description,
            decoration: const InputDecoration(labelText: 'Mô tả ngắn')),
        const SizedBox(height: 10),
        TextField(
          controller: minutes,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
              labelText: 'Thời gian nấu', suffixText: 'phút'),
        ),
        const SizedBox(height: 16),
        const Text('Nguyên liệu', style: TextStyle(fontWeight: FontWeight.w700)),
        for (final row in rows)
          Padding(
            key: ValueKey(row),
            padding: const EdgeInsets.only(top: 8),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                flex: 4,
                child: FoodNameField(
                  key: ValueKey('${seed}_${rows.indexOf(row)}'),
                  initial: row.name,
                  label: 'Nguyên liệu',
                  foods: grocery.foods,
                  onChanged: (v) {
                    row.name = v;
                    for (final food in grocery.foods) {
                      if (food.name == v) setState(() => row.unit = food.unit);
                    }
                  },
                ),
              ),
              const SizedBox(width: 6),
              SizedBox(
                width: 64,
                child: TextFormField(
                  initialValue: row.quantity,
                  onChanged: (v) => row.quantity = v,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'SL'),
                ),
              ),
              const SizedBox(width: 6),
              SizedBox(
                width: 90,
                child: DropdownButtonFormField<String>(
                  initialValue:
                      grocery.foodUnits.contains(row.unit) ? row.unit : null,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Đơn vị'),
                  items: [
                    for (final u in grocery.foodUnits)
                      DropdownMenuItem(value: u, child: Text(u)),
                  ],
                  onChanged: (v) => row.unit = v ?? '',
                ),
              ),
              IconButton(
                tooltip: 'Bỏ nguyên liệu',
                onPressed: rows.length == 1
                    ? null
                    : () => setState(() {
                          rows.remove(row);
                          seed++;
                        }),
                icon: const Icon(Icons.remove_circle_outline),
              ),
            ]),
          ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () => setState(() => rows.add(_IngredientRow('', '1', ''))),
            icon: const Icon(Icons.add_rounded),
            label: const Text('Thêm nguyên liệu'),
          ),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: steps,
          minLines: 4,
          maxLines: 10,
          decoration: const InputDecoration(
            labelText: 'Cách làm',
            hintText: 'Mỗi dòng là một bước, VD:\nRửa sạch rau\nXào với tỏi 3 phút',
            alignLabelWithHint: true,
          ),
        ),
        const SizedBox(height: 18),
        FilledButton(
          onPressed: busy
              ? null
              : () async {
                  if (name.text.trim().isEmpty) {
                    showToast(ctx, 'Nhập tên món');
                    return;
                  }
                  // Nguyên liệu chưa có trong danh mục: hỏi tạo mới hoặc chọn món gần giống.
                  for (final row in rows) {
                    if (row.name.trim().isEmpty) continue;
                    final food =
                        await ensureFood(ctx, row.name, unit: row.unit);
                    if (food == null || !ctx.mounted) return;
                    row.name = food.name;
                    if (!food.accepts(row.unit)) row.unit = food.unit;
                  }
                  setState(() {
                    busy = true;
                    seed++;
                  });
                  try {
                    await grocery.saveRecipe(
                      recipeId: recipe?.id,
                      name: name.text.trim(),
                      description: description.text.trim(),
                      cookMinutes: int.tryParse(minutes.text.trim()) ?? 0,
                      ingredients: [
                        for (final row in rows)
                          if (row.name.trim().isNotEmpty)
                            RecipeIngredient(
                                name: row.name.trim(),
                                quantity: row.quantity.trim(),
                                unit: row.unit),
                      ],
                      steps: steps.text,
                    );
                    if (ctx.mounted) Navigator.pop(ctx);
                    if (context.mounted) showToast(context, 'Đã lưu công thức');
                  } catch (error) {
                    if (ctx.mounted) {
                      setState(() => busy = false);
                      showToast(ctx, errorText(error));
                    }
                  }
                },
          child: const Text('Lưu công thức'),
        ),
      ],
    ),
  );
  name.dispose();
  description.dispose();
  minutes.dispose();
  steps.dispose();
}

class _IngredientRow {
  _IngredientRow(this.name, this.quantity, this.unit);
  String name;
  String quantity;
  String unit;
}

/// Gợi ý món từ đồ đang có trong tủ: ưu tiên món dùng đồ sắp hết hạn.
class SuggestionsScreen extends StatelessWidget {
  const SuggestionsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final grocery = context.watch<GroceryProvider>();
    final items = grocery.suggestions;
    return PageBody(
      onRefresh: grocery.loadSuggestions,
      children: [
        const PageHeader(
          title: 'Hôm nay nấu gì?',
          subtitle: 'Món hợp với đồ đang có trong tủ, ưu tiên đồ sắp hết hạn',
        ),
        if (grocery.loadingSuggestions && items.isEmpty)
          const Center(
              child: Padding(
                  padding: EdgeInsets.all(40),
                  child: CircularProgressIndicator()))
        else if (items.isEmpty)
          const EmptyState(
            icon: Icons.auto_awesome_outlined,
            title: 'Chưa có gợi ý',
            message:
                'Thêm đồ vào tủ lạnh và công thức để nhận gợi ý món nấu được.',
          )
        else
          ResponsiveGrid(
            minItemWidth: 340,
            children: [
              for (final s in items) SuggestionCard(suggestion: s),
            ],
          ),
      ],
    );
  }
}

class SuggestionCard extends StatelessWidget {
  const SuggestionCard({
    required this.suggestion,
    this.actionLabel = 'Nấu hôm nay',
    this.onPick,
    super.key,
  });

  final RecipeSuggestion suggestion;
  final String actionLabel;

  /// Mặc định: mở form xếp món vào thực đơn hôm nay.
  final VoidCallback? onPick;

  @override
  Widget build(BuildContext context) {
    final s = suggestion;
    final percent = (s.matchRatio * 100).round();
    return SurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            Expanded(
              child: Text(s.recipe.name,
                  style: const TextStyle(
                      fontWeight: FontWeight.w700, fontSize: 15)),
            ),
            Pill(s.canCook ? 'Nấu được ngay' : 'Có $percent%',
                color: s.canCook ? AppColors.green : AppColors.orange),
          ]),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(9),
            child: LinearProgressIndicator(
              value: s.matchRatio.clamp(0, 1).toDouble(),
              minHeight: 6,
              color: s.canCook ? AppColors.green : AppColors.orange,
              backgroundColor: AppColors.border,
            ),
          ),
          const SizedBox(height: 8),
          if (s.usesExpiring.isNotEmpty)
            Text('Dùng đồ sắp hết hạn: ${s.usesExpiring.join(', ')}',
                style: const TextStyle(
                    color: AppColors.red,
                    fontSize: 12,
                    fontWeight: FontWeight.w600)),
          if (s.missing.isNotEmpty)
            Text('Còn thiếu: ${s.missing.join(', ')}',
                style: const TextStyle(color: AppColors.muted, fontSize: 12)),
          const SizedBox(height: 8),
          Row(children: [
            TextButton(
              onPressed: () => openRecipe(context, s.recipe.id),
              child: const Text('Xem cách làm'),
            ),
            const Spacer(),
            FilledButton.tonal(
              onPressed: onPick ??
                  () => showMealForm(context,
                      date: DateTime.now(), recipe: s.recipe),
              child: Text(actionLabel),
            ),
          ]),
        ],
      ),
    );
  }
}
