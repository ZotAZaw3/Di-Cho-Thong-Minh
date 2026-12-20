import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app/theme/app_theme.dart';
import '../../shared/widgets/app_components.dart';
import '../grocery/data/grocery_models.dart';
import '../grocery/state/grocery_provider.dart';

/// Tìm thực phẩm theo tên. Chưa có thì hỏi người dùng: chọn món gần giống hoặc tạo mới ngay.
/// Trả null nếu người dùng đóng form.
Future<FoodItem?> ensureFood(BuildContext context, String name,
    {String unit = ''}) async {
  final grocery = context.read<GroceryProvider>();
  if (grocery.foods.isEmpty) await grocery.loadFoods();
  final clean = name.trim();
  final found = grocery.foodByName(clean);
  if (found != null || !context.mounted) return found;

  final similar = grocery.similarFoods(clean);
  var category = '';
  var baseUnit = unit;
  var busy = false;
  return showAdaptiveForm<FoodItem>(
    context: context,
    title: 'Chưa có "$clean"',
    builder: (ctx, setState) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Món này chưa có trong Thực phẩm của nhà. Tạo mới một lần, lần sau gõ tên là có gợi ý.',
          style: TextStyle(color: AppColors.muted),
        ),
        if (similar.isNotEmpty) ...[
          const SizedBox(height: 14),
          const Text('Có phải bạn muốn chọn',
              style: TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final food in similar)
              ActionChip(
                label: Text('${food.name} · ${food.unit}'),
                onPressed: () => Navigator.pop(ctx, food),
              ),
          ]),
        ],
        const SizedBox(height: 14),
        const Text('Loại', style: TextStyle(fontWeight: FontWeight.w600)),
        const SizedBox(height: 6),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final c in grocery.foodCategories)
            ChoiceChip(
                label: Text(c),
                selected: category == c,
                onSelected: (_) => setState(() => category = c)),
        ]),
        const SizedBox(height: 14),
        const Text('Đơn vị', style: TextStyle(fontWeight: FontWeight.w600)),
        const SizedBox(height: 6),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final u in grocery.foodUnits)
            ChoiceChip(
                label: Text(u),
                selected: baseUnit == u,
                onSelected: (_) => setState(() => baseUnit = u)),
        ]),
        const SizedBox(height: 18),
        FilledButton.icon(
          onPressed: busy
              ? null
              : () async {
                  if (category.isEmpty || baseUnit.isEmpty) {
                    showToast(ctx, 'Chọn loại và đơn vị');
                    return;
                  }
                  setState(() => busy = true);
                  try {
                    final food = await grocery.createFood(
                        name: clean, category: category, unit: baseUnit);
                    if (ctx.mounted) Navigator.pop(ctx, food);
                  } catch (error) {
                    if (ctx.mounted) {
                      setState(() => busy = false);
                      showToast(ctx, errorText(error));
                    }
                  }
                },
          icon: const Icon(Icons.add_rounded),
          label: const Text('Tạo và dùng món này'),
        ),
      ],
    ),
  );
}
