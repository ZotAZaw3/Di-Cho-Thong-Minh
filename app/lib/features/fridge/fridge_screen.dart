import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app/theme/app_theme.dart';
import '../../shared/widgets/app_components.dart';
import '../grocery/data/grocery_models.dart';
import '../grocery/state/grocery_provider.dart';
import '../more/ensure_food.dart';

const storageLocations = ['Tủ lạnh', 'Ngăn đông', 'Tủ bếp'];

enum _GroupBy { category, location, expiry }

enum _Filter { all, soon, expired }

class FridgeScreen extends StatefulWidget {
  const FridgeScreen({super.key});

  @override
  State<FridgeScreen> createState() => _FridgeScreenState();
}

class _FridgeScreenState extends State<FridgeScreen> {
  String _query = '';
  _GroupBy _groupBy = _GroupBy.category;
  _Filter _filter = _Filter.all;

  @override
  Widget build(BuildContext context) {
    final grocery = context.watch<GroceryProvider>();
    final all = grocery.fridgeItems;
    final soon = all.where((item) => item.expiresSoon).length;
    final expired = all.where((item) => item.isExpired).length;
    final visible = all.where((item) {
      if (!item.name.toLowerCase().contains(_query)) return false;
      return switch (_filter) {
        _Filter.all => true,
        _Filter.soon => item.expiresSoon,
        _Filter.expired => item.isExpired,
      };
    }).toList()
      ..sort((a, b) => (a.expiryDate ?? DateTime(9999))
          .compareTo(b.expiryDate ?? DateTime(9999)));

    return PageBody(
      onRefresh: () => Future.wait([grocery.loadFridge(), grocery.loadFoods()]),
      children: [
        PageHeader(
          title: 'Tủ lạnh',
          subtitle: '${all.length} món đang có'
              '${soon + expired > 0 ? ' · ${soon + expired} món cần dùng sớm' : ''}',
          action: PrimaryAction(
            label: isWide(context) ? 'Thêm vào tủ' : 'Thêm',
            onPressed: () => showAddFridgeItem(context),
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
                onChanged: (value) =>
                    setState(() => _query = value.trim().toLowerCase()),
                decoration: const InputDecoration(
                  hintText: 'Tìm trong tủ lạnh',
                  prefixIcon: Icon(Icons.search_rounded),
                ),
              ),
            ),
            _chip('Tất cả', _Filter.all, all.length),
            _chip('Sắp hết hạn', _Filter.soon, soon, color: AppColors.orange),
            _chip('Đã hết hạn', _Filter.expired, expired, color: AppColors.red),
          ],
        ),
        const SizedBox(height: 12),
        Row(children: [
          const Text('Xếp theo',
              style: TextStyle(color: AppColors.muted, fontSize: 13)),
          const SizedBox(width: 10),
          SegmentedButton<_GroupBy>(
            showSelectedIcon: false,
            style: const ButtonStyle(visualDensity: VisualDensity.compact),
            segments: const [
              ButtonSegment(value: _GroupBy.category, label: Text('Loại')),
              ButtonSegment(value: _GroupBy.location, label: Text('Chỗ để')),
              ButtonSegment(value: _GroupBy.expiry, label: Text('Hạn dùng')),
            ],
            selected: {_groupBy},
            onSelectionChanged: (value) =>
                setState(() => _groupBy = value.first),
          ),
        ]),
        const SizedBox(height: 18),
        if (grocery.loadingFridge && all.isEmpty)
          const Center(
              child: Padding(
                  padding: EdgeInsets.all(40),
                  child: CircularProgressIndicator()))
        else if (grocery.fridgeError != null && all.isEmpty)
          ErrorPanel(message: grocery.fridgeError!, onRetry: grocery.loadFridge)
        else if (all.isEmpty)
          EmptyState(
            icon: Icons.kitchen_outlined,
            title: 'Tủ lạnh đang trống',
            message:
                'Thêm đồ vừa mua, hoặc bấm "Hoàn tất đi chợ" trong danh sách đi chợ để tự thêm vào đây.',
            actionLabel: 'Thêm thực phẩm',
            onAction: () => showAddFridgeItem(context),
          )
        else if (visible.isEmpty)
          const EmptyState(
              icon: Icons.search_off_rounded,
              title: 'Không có món nào khớp bộ lọc')
        else
          for (final group in _group(visible).entries) ...[
            Padding(
              padding: const EdgeInsets.only(bottom: 10, top: 4),
              child: Row(children: [
                Text(group.key, style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(width: 8),
                Pill('${group.value.length}', color: AppColors.muted),
              ]),
            ),
            ResponsiveGrid(
              minItemWidth: 340,
              spacing: 10,
              children: [
                for (final item in group.value)
                  FridgeItemCard(
                      item: item, onTap: () => _showDetails(context, item)),
              ],
            ),
            const SizedBox(height: 22),
          ],
      ],
    );
  }

  Widget _chip(String label, _Filter value, int count, {Color? color}) =>
      ChoiceChip(
        label: Text('$label ($count)'),
        selected: _filter == value,
        selectedColor: (color ?? AppColors.green).withValues(alpha: .15),
        labelStyle: TextStyle(
          color: _filter == value ? (color ?? AppColors.green) : AppColors.ink,
          fontWeight: FontWeight.w600,
        ),
        onSelected: (_) => setState(() => _filter = value),
      );

  Map<String, List<FridgeItem>> _group(List<FridgeItem> items) {
    String key(FridgeItem item) => switch (_groupBy) {
          _GroupBy.category =>
            item.category.isEmpty ? 'Khác' : item.category,
          _GroupBy.location => item.location,
          _GroupBy.expiry => item.isExpired
              ? 'Đã hết hạn'
              : item.expiresSoon
                  ? 'Dùng trong 3 ngày tới'
                  : item.expiryDate == null
                      ? 'Không có hạn dùng'
                      : 'Còn hạn',
        };
    final grouped = <String, List<FridgeItem>>{};
    for (final item in items) {
      grouped.putIfAbsent(key(item), () => []).add(item);
    }
    if (_groupBy == _GroupBy.expiry) return grouped;
    // Nhóm có món gần hết hạn nhất lên trước (danh sách đã xếp theo hạn).
    return grouped;
  }

  Future<void> _showDetails(BuildContext context, FridgeItem item) {
    final grocery = context.read<GroceryProvider>();
    Future<void> remove(BuildContext ctx, {required bool used}) async {
      final ok = await confirmAction(ctx,
          title: used ? 'Đã dùng hết ${item.name}?' : 'Bỏ đi ${item.name}?',
          message: used
              ? 'Món này sẽ được bỏ khỏi tủ lạnh.'
              : 'Món này sẽ được bỏ khỏi tủ lạnh và tính vào thống kê bỏ đi.',
          confirmLabel: used ? 'Đã dùng hết' : 'Bỏ đi',
          destructive: !used);
      if (!ok) return;
      try {
        await grocery.deleteFridgeItem(item.id, used: used);
        if (ctx.mounted) Navigator.pop(ctx);
        if (context.mounted) {
          showToast(context, 'Đã bỏ ${item.name} khỏi tủ lạnh');
        }
      } catch (error) {
        if (ctx.mounted) showToast(ctx, errorText(error));
      }
    }

    return showAdaptiveForm<void>(
      context: context,
      title: item.name,
      builder: (ctx, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(spacing: 8, runSpacing: 8, children: [
            ExpiryPill(item: item),
            if (item.category.isNotEmpty)
              Pill(item.category, color: AppColors.blue),
            Pill(item.location, color: AppColors.muted),
          ]),
          const SizedBox(height: 16),
          _info(Icons.scale_rounded, 'Số lượng', '${item.quantity} ${item.unit}'),
          _info(Icons.event_rounded, 'Hạn sử dụng',
              item.expiryDate == null ? 'Chưa đặt' : fullDate(item.expiryDate!)),
          if (item.notes.isNotEmpty)
            _info(Icons.notes_rounded, 'Ghi chú', item.notes),
          const SizedBox(height: 18),
          Row(children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () {
                  Navigator.pop(ctx);
                  _showEdit(context, item);
                },
                icon: const Icon(Icons.edit_outlined),
                label: const Text('Sửa'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: AppColors.green),
                onPressed: () => remove(ctx, used: true),
                icon: const Icon(Icons.check_rounded),
                label: const Text('Đã dùng hết'),
              ),
            ),
          ]),
          const SizedBox(height: 6),
          TextButton.icon(
            style: TextButton.styleFrom(foregroundColor: AppColors.red),
            onPressed: () => remove(ctx, used: false),
            icon: const Icon(Icons.delete_outline),
            label: const Text('Bỏ đi (hỏng, hết hạn)'),
          ),
        ],
      ),
    );
  }

  Widget _info(IconData icon, String label, String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(children: [
          Icon(icon, size: 20, color: AppColors.muted),
          const SizedBox(width: 10),
          Text(label, style: const TextStyle(color: AppColors.muted)),
          const Spacer(),
          Flexible(
            child: Text(value,
                textAlign: TextAlign.right,
                style: const TextStyle(fontWeight: FontWeight.w600)),
          ),
        ]),
      );

  Future<void> _showEdit(BuildContext context, FridgeItem item) async {
    final grocery = context.read<GroceryProvider>();
    final quantity = TextEditingController(text: item.quantity);
    final notes = TextEditingController(text: item.notes);
    var expiry = item.expiryDate;
    var location =
        storageLocations.contains(item.location) ? item.location : 'Tủ lạnh';
    var busy = false;
    await showAdaptiveForm<void>(
      context: context,
      title: 'Sửa ${item.name}',
      builder: (ctx, setState) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: quantity,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
                labelText: 'Số lượng', suffixText: item.unit),
          ),
          const SizedBox(height: 12),
          LocationPicker(
              value: location, onChanged: (v) => setState(() => location = v)),
          const SizedBox(height: 12),
          ExpiryPicker(
              value: expiry, onChanged: (v) => setState(() => expiry = v)),
          const SizedBox(height: 12),
          TextField(
              controller: notes,
              decoration: const InputDecoration(labelText: 'Ghi chú')),
          const SizedBox(height: 18),
          FilledButton(
            onPressed: busy
                ? null
                : () async {
                    final value = parseQuantity(quantity.text);
                    if (value == null || value < 0) {
                      showToast(ctx, 'Số lượng không hợp lệ');
                      return;
                    }
                    setState(() => busy = true);
                    try {
                      await grocery.updateFridgeItem(
                        fridgeId: item.id,
                        quantity: quantity.text.trim(),
                        expiryDate: expiry == null ? '' : isoDate(expiry!),
                        storageLocation: location,
                        note: notes.text.trim(),
                      );
                      if (ctx.mounted) Navigator.pop(ctx);
                      if (context.mounted) showToast(context, 'Đã lưu');
                    } catch (error) {
                      if (ctx.mounted) {
                        setState(() => busy = false);
                        showToast(ctx, errorText(error));
                      }
                    }
                  },
            child: const Text('Lưu thay đổi'),
          ),
        ],
      ),
    );
    quantity.dispose();
    notes.dispose();
  }
}

/// Form thêm đồ vào tủ: gõ tên (gợi ý từ danh mục thực phẩm), số lượng, hạn, chỗ để.
Future<void> showAddFridgeItem(BuildContext context, {String? foodName}) async {
  final grocery = context.read<GroceryProvider>();
  if (grocery.foods.isEmpty) await grocery.loadFoods();
  if (!context.mounted) return;
  var name = foodName ?? '';
  final quantity = TextEditingController(text: '1');
  var unit = '';
  DateTime? expiry = DateTime.now().add(const Duration(days: 5));
  var location = 'Tủ lạnh';
  var busy = false;

  FoodItem? match() {
    for (final food in grocery.foods) {
      if (food.name.toLowerCase() == name.trim().toLowerCase()) return food;
    }
    return null;
  }

  await showAdaptiveForm<void>(
    context: context,
    title: 'Thêm vào tủ lạnh',
    builder: (ctx, setState) {
      final food = match();
      final effectiveUnit = food?.unit.isNotEmpty == true ? food!.unit : unit;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FoodNameField(
            initial: name,
            autofocus: name.isEmpty,
            foods: grocery.foods,
            onChanged: (value) => setState(() => name = value),
          ),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(
              child: TextField(
                controller: quantity,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'Số lượng'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: food?.unit.isNotEmpty == true
                  ? InputDecorator(
                      decoration: const InputDecoration(labelText: 'Đơn vị'),
                      child: Text(food!.unit))
                  : DropdownButtonFormField<String>(
                      initialValue: grocery.foodUnits.contains(unit) ? unit : null,
                      decoration: const InputDecoration(labelText: 'Đơn vị'),
                      items: [
                        for (final u in grocery.foodUnits)
                          DropdownMenuItem(value: u, child: Text(u)),
                      ],
                      onChanged: (v) => setState(() => unit = v ?? ''),
                    ),
            ),
          ]),
          const SizedBox(height: 12),
          LocationPicker(
              value: location, onChanged: (v) => setState(() => location = v)),
          const SizedBox(height: 12),
          ExpiryPicker(value: expiry, onChanged: (v) => setState(() => expiry = v)),
          const SizedBox(height: 18),
          FilledButton.icon(
            onPressed: busy
                ? null
                : () async {
                    final amount = parseQuantity(quantity.text);
                    if (name.trim().isEmpty) {
                      showToast(ctx, 'Nhập tên thực phẩm');
                      return;
                    }
                    if (amount == null || amount <= 0) {
                      showToast(ctx, 'Số lượng phải lớn hơn 0');
                      return;
                    }
                    final target =
                        await ensureFood(ctx, name, unit: effectiveUnit);
                    if (target == null || !ctx.mounted) return;
                    setState(() => busy = true);
                    try {
                      await grocery.addFridgeItem(
                        foodId: target.id,
                        foodName: target.name,
                        quantity: quantity.text.trim(),
                        unit: target.accepts(effectiveUnit)
                            ? effectiveUnit
                            : target.unit,
                        expiryDate: expiry == null ? '' : isoDate(expiry!),
                        storageLocation: location,
                      );
                      if (ctx.mounted) Navigator.pop(ctx);
                      if (context.mounted) {
                        showToast(context, 'Đã thêm ${target.name} vào tủ');
                      }
                    } catch (error) {
                      if (ctx.mounted) {
                        setState(() => busy = false);
                        showToast(ctx, errorText(error));
                      }
                    }
                  },
            icon: const Icon(Icons.add_rounded),
            label: const Text('Thêm vào tủ'),
          ),
        ],
      );
    },
  );
  quantity.dispose();
}

/// Ô tên thực phẩm có gợi ý từ danh mục; vẫn cho gõ tên mới.
class FoodNameField extends StatelessWidget {
  const FoodNameField({
    required this.foods,
    required this.onChanged,
    this.initial = '',
    this.label = 'Tên thực phẩm',
    this.autofocus = false,
    super.key,
  });

  final List<FoodItem> foods;
  final ValueChanged<String> onChanged;
  final String initial;
  final String label;
  final bool autofocus;

  @override
  Widget build(BuildContext context) => Autocomplete<FoodItem>(
        initialValue: TextEditingValue(text: initial),
        displayStringForOption: (food) => food.name,
        optionsBuilder: (value) {
          final q = value.text.trim().toLowerCase();
          if (q.isEmpty) return const <FoodItem>[];
          return foods.where((f) => f.name.toLowerCase().contains(q)).take(8);
        },
        onSelected: (food) => onChanged(food.name),
        fieldViewBuilder: (context, controller, focus, onSubmit) => TextField(
          controller: controller,
          focusNode: focus,
          autofocus: autofocus,
          onChanged: onChanged,
          decoration: InputDecoration(
            labelText: label,
            hintText: 'VD: Cà chua, Thịt heo...',
            prefixIcon: const Icon(Icons.restaurant_outlined),
          ),
        ),
        optionsViewBuilder: (context, onSelected, options) => Align(
          alignment: Alignment.topLeft,
          child: Material(
            elevation: 4,
            borderRadius: BorderRadius.circular(12),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 260, maxWidth: 440),
              child: ListView(
                padding: EdgeInsets.zero,
                shrinkWrap: true,
                children: [
                  for (final food in options)
                    ListTile(
                      dense: true,
                      title: Text(food.name),
                      subtitle: Text(
                          [food.category, food.unit].where((s) => s.isNotEmpty).join(' · ')),
                      onTap: () => onSelected(food),
                    ),
                ],
              ),
            ),
          ),
        ),
      );
}

class LocationPicker extends StatelessWidget {
  const LocationPicker({required this.value, required this.onChanged, super.key});

  final String value;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) => SegmentedButton<String>(
        showSelectedIcon: false,
        segments: const [
          ButtonSegment(
              value: 'Tủ lạnh',
              icon: Icon(Icons.kitchen_outlined),
              label: Text('Tủ lạnh')),
          ButtonSegment(
              value: 'Ngăn đông',
              icon: Icon(Icons.ac_unit_rounded),
              label: Text('Ngăn đông')),
          ButtonSegment(
              value: 'Tủ bếp',
              icon: Icon(Icons.shelves),
              label: Text('Tủ bếp')),
        ],
        selected: {value},
        onSelectionChanged: (v) => onChanged(v.first),
      );
}

/// Chọn hạn dùng nhanh (+3, +7 ngày...) hoặc mở lịch.
class ExpiryPicker extends StatelessWidget {
  const ExpiryPicker({required this.value, required this.onChanged, super.key});

  final DateTime? value;
  final ValueChanged<DateTime?> onChanged;

  @override
  Widget build(BuildContext context) {
    final today = DateUtils.dateOnly(DateTime.now());
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          value == null
              ? 'Hạn sử dụng: không có'
              : 'Hạn sử dụng: ${weekdayLong[value!.weekday - 1]} ${fullDate(value!)} · ${_relative(value!)}',
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final days in const [1, 3, 7, 14, 30])
            ActionChip(
              label: Text('+$days ngày'),
              onPressed: () => onChanged(today.add(Duration(days: days))),
            ),
          ActionChip(
            avatar: const Icon(Icons.calendar_month_rounded, size: 18),
            label: const Text('Chọn ngày'),
            onPressed: () async {
              final picked = await showDatePicker(
                context: context,
                initialDate: value ?? today,
                firstDate: DateTime(2020),
                lastDate: today.add(const Duration(days: 365 * 5)),
              );
              if (picked != null) onChanged(picked);
            },
          ),
          ActionChip(
            label: const Text('Không có hạn'),
            onPressed: () => onChanged(null),
          ),
        ]),
      ],
    );
  }
}

String _relative(DateTime d) {
  final days = DateUtils.dateOnly(d).difference(DateUtils.dateOnly(DateTime.now())).inDays;
  if (days == 0) return 'hôm nay';
  if (days > 0) return '$days ngày nữa';
  return 'đã qua ${-days} ngày';
}

class ExpiryPill extends StatelessWidget {
  const ExpiryPill({required this.item, super.key});

  final FridgeItem item;

  @override
  Widget build(BuildContext context) {
    final days = item.daysLeft;
    if (days == null) return const Pill('Không có hạn', color: AppColors.muted);
    if (days < 0) return Pill('Hết hạn ${-days} ngày', color: AppColors.red);
    if (days == 0) return const Pill('Hết hạn hôm nay', color: AppColors.red);
    if (days <= 3) return Pill('Còn $days ngày', color: AppColors.orange);
    return Pill('Còn $days ngày', color: AppColors.green);
  }
}

class FridgeItemCard extends StatelessWidget {
  const FridgeItemCard({required this.item, this.onTap, super.key});

  final FridgeItem item;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final color = item.isExpired
        ? AppColors.red
        : item.expiresSoon
            ? AppColors.orange
            : AppColors.green;
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.border),
          ),
          child: Row(children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: color.withValues(alpha: .12),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(_iconFor(item), color: color),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(item.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 3),
                  Text('${item.quantity} ${item.unit} · ${item.location}',
                      style:
                          const TextStyle(color: AppColors.muted, fontSize: 12)),
                ],
              ),
            ),
            ExpiryPill(item: item),
          ]),
        ),
      ),
    );
  }

  static IconData _iconFor(FridgeItem item) {
    final c = item.category.toLowerCase();
    if (c.contains('thịt')) return Icons.set_meal_outlined;
    if (c.contains('hải sản')) return Icons.phishing_outlined;
    if (c.contains('trái')) return Icons.apple_outlined;
    if (c.contains('trứng') || c.contains('sữa')) return Icons.egg_outlined;
    if (c.contains('uống')) return Icons.local_drink_outlined;
    if (c.contains('gia vị')) return Icons.soup_kitchen_outlined;
    if (c.contains('khô')) return Icons.rice_bowl_outlined;
    return Icons.eco_outlined;
  }
}
