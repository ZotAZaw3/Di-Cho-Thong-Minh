import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app/theme/app_theme.dart';
import '../../shared/widgets/app_components.dart';
import '../fridge/fridge_screen.dart' show showAddFridgeItem;
import '../grocery/data/grocery_models.dart';
import '../grocery/state/grocery_provider.dart';

/// Danh mục thực phẩm của nhà, nhóm theo loại (food/).
class FoodsScreen extends StatefulWidget {
  const FoodsScreen({super.key});

  @override
  State<FoodsScreen> createState() => _FoodsScreenState();
}

class _FoodsScreenState extends State<FoodsScreen> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final grocery = context.watch<GroceryProvider>();
    final grouped = <String, List<FoodItem>>{};
    for (final food in grocery.foods) {
      if (!food.name.toLowerCase().contains(_query)) continue;
      grouped
          .putIfAbsent(food.category.isEmpty ? 'Khác' : food.category, () => [])
          .add(food);
    }
    final keys = grouped.keys.toList()..sort();

    return PageBody(
      onRefresh: grocery.loadFoods,
      children: [
        PageHeader(
          title: 'Thực phẩm',
          subtitle: '${grocery.foods.length} loại, dùng để gợi ý khi nhập tủ lạnh và đi chợ',
          action: PrimaryAction(
            label: isWide(context) ? 'Thực phẩm mới' : 'Thêm',
            onPressed: () => _edit(context),
          ),
        ),
        SizedBox(
          width: isWide(context) ? 320 : double.infinity,
          child: TextField(
            onChanged: (v) => setState(() => _query = v.trim().toLowerCase()),
            decoration: const InputDecoration(
                hintText: 'Tìm thực phẩm', prefixIcon: Icon(Icons.search_rounded)),
          ),
        ),
        const SizedBox(height: 16),
        if (grocery.loadingFoods && grocery.foods.isEmpty)
          const Center(
              child: Padding(
                  padding: EdgeInsets.all(40), child: CircularProgressIndicator()))
        else if (grocery.foodsError != null && grocery.foods.isEmpty)
          ErrorPanel(message: grocery.foodsError!, onRetry: grocery.loadFoods)
        else if (keys.isEmpty)
          const EmptyState(
              icon: Icons.search_off_rounded, title: 'Không tìm thấy thực phẩm')
        else
          for (final key in keys) ...[
            Padding(
              padding: const EdgeInsets.only(bottom: 8, top: 4),
              child: Row(children: [
                Text(key, style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(width: 8),
                Pill('${grouped[key]!.length}', color: AppColors.muted),
              ]),
            ),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final food in grouped[key]!)
                InputChip(
                  label: Text('${food.name} · ${food.unit}'),
                  backgroundColor: Colors.white,
                  side: const BorderSide(color: AppColors.border),
                  onPressed: () => _actions(context, food),
                ),
            ]),
            const SizedBox(height: 20),
          ],
      ],
    );
  }

  Future<void> _actions(BuildContext context, FoodItem food) async {
    final grocery = context.read<GroceryProvider>();
    final action = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      constraints: const BoxConstraints(maxWidth: 520),
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
            title: Text(food.name, style: const TextStyle(fontWeight: FontWeight.w700)),
            subtitle: Text('${food.category} · đơn vị ${food.unit}'),
          ),
          ListTile(
            leading: const Icon(Icons.kitchen_outlined, color: AppColors.green),
            title: const Text('Thêm vào tủ lạnh'),
            onTap: () => Navigator.pop(ctx, 'fridge'),
          ),
          ListTile(
            leading: const Icon(Icons.edit_outlined),
            title: const Text('Sửa'),
            onTap: () => Navigator.pop(ctx, 'edit'),
          ),
          ListTile(
            leading: const Icon(Icons.delete_outline, color: AppColors.red),
            title: const Text('Xóa'),
            onTap: () => Navigator.pop(ctx, 'delete'),
          ),
        ]),
      ),
    );
    if (!context.mounted) return;
    switch (action) {
      case 'fridge':
        await showAddFridgeItem(context, foodName: food.name);
      case 'edit':
        await _edit(context, food);
      case 'delete':
        final ok = await confirmAction(context,
            title: 'Xóa ${food.name}?',
            message: 'Món này sẽ không còn trong danh mục thực phẩm của nhà.');
        if (!ok) return;
        try {
          await grocery.repository.deleteFood(food.name);
          await grocery.loadFoods();
        } catch (error) {
          if (context.mounted) showToast(context, errorText(error));
        }
    }
  }

  Future<void> _edit(BuildContext context, [FoodItem? food]) async {
    final grocery = context.read<GroceryProvider>();
    final name = TextEditingController(text: food?.name ?? '');
    var category = food?.category ?? '';
    var unit = food?.unit ?? '';
    var busy = false;
    await showAdaptiveForm<void>(
      context: context,
      title: food == null ? 'Thực phẩm mới' : 'Sửa ${food.name}',
      builder: (ctx, setState) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
              controller: name,
              autofocus: food == null,
              decoration: const InputDecoration(labelText: 'Tên thực phẩm')),
          const SizedBox(height: 12),
          const Text('Loại', style: TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final c in grocery.foodCategories)
              ChoiceChip(
                  label: Text(c),
                  selected: category == c,
                  onSelected: (_) => setState(() => category = c)),
          ]),
          const SizedBox(height: 12),
          const Text('Đơn vị', style: TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final u in grocery.foodUnits)
              ChoiceChip(
                  label: Text(u),
                  selected: unit == u,
                  onSelected: (_) => setState(() => unit = u)),
          ]),
          const SizedBox(height: 18),
          FilledButton(
            onPressed: busy
                ? null
                : () async {
                    if (name.text.trim().isEmpty || category.isEmpty || unit.isEmpty) {
                      showToast(ctx, 'Nhập tên, chọn loại và đơn vị');
                      return;
                    }
                    setState(() => busy = true);
                    try {
                      if (food == null) {
                        await grocery.repository.createFood(
                            name: name.text.trim(),
                            categoryName: category,
                            unitName: unit);
                      } else {
                        await grocery.repository.updateFood(
                            name: food.name,
                            newName: name.text.trim(),
                            categoryName: category,
                            unitName: unit);
                      }
                      await grocery.loadFoods();
                      if (ctx.mounted) Navigator.pop(ctx);
                    } catch (error) {
                      if (ctx.mounted) {
                        setState(() => busy = false);
                        showToast(ctx, errorText(error));
                      }
                    }
                  },
            child: const Text('Lưu'),
          ),
        ],
      ),
    );
    name.dispose();
  }
}
