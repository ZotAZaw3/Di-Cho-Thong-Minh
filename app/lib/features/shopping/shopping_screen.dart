import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app/theme/app_theme.dart';
import '../../shared/widgets/app_components.dart';
import '../fridge/fridge_screen.dart' show FoodNameField;
import '../grocery/data/grocery_models.dart';
import '../grocery/state/grocery_provider.dart';
import '../more/ensure_food.dart';
import '../group/state/group_provider.dart';

class ShoppingScreen extends StatefulWidget {
  const ShoppingScreen({super.key});

  @override
  State<ShoppingScreen> createState() => _ShoppingScreenState();
}

class _ShoppingScreenState extends State<ShoppingScreen> {
  String? _selectedId;
  bool _showFinished = false;

  @override
  Widget build(BuildContext context) {
    final grocery = context.watch<GroceryProvider>();
    final lists = grocery.shoppingLists
        .where((list) => _showFinished || !list.isFinished)
        .toList()
      ..sort((a, b) =>
          (a.date ?? DateTime(9999)).compareTo(b.date ?? DateTime(9999)));
    final finishedCount =
        grocery.shoppingLists.where((list) => list.isFinished).length;
    ShoppingList? selected;
    for (final list in lists) {
      if (list.id == _selectedId) selected = list;
    }
    selected ??= lists.isEmpty ? null : lists.first;
    final wide = isWide(context);

    final header = PageHeader(
      title: 'Đi chợ',
      subtitle: 'Tick món đã lấy, xong bấm "Hoàn tất đi chợ" để thêm vào tủ lạnh',
      action: PrimaryAction(
        label: wide ? 'Danh sách mới' : 'Tạo',
        onPressed: () => _createList(context),
      ),
    );

    Widget body;
    if (grocery.loadingShopping && grocery.shoppingLists.isEmpty) {
      body = const Center(
          child: Padding(
              padding: EdgeInsets.all(40), child: CircularProgressIndicator()));
    } else if (grocery.shoppingError != null && grocery.shoppingLists.isEmpty) {
      body = ErrorPanel(
          message: grocery.shoppingError!, onRetry: grocery.loadShopping);
    } else if (lists.isEmpty) {
      body = EmptyState(
        icon: Icons.shopping_basket_outlined,
        title: grocery.shoppingLists.isEmpty
            ? 'Chưa có danh sách đi chợ'
            : 'Đã mua xong mọi danh sách',
        message: 'Tạo danh sách, thêm món cần mua và giao cho người trong nhà.',
        actionLabel: 'Tạo danh sách',
        onAction: () => _createList(context),
      );
    } else {
      final listPicker = _ListPicker(
        lists: lists,
        selectedId: selected!.id,
        vertical: wide,
        onSelect: (id) => setState(() => _selectedId = id),
      );
      final detail = _ListDetail(key: ValueKey(selected.id), list: selected);
      body = wide
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(width: 320, child: listPicker),
                const SizedBox(width: 20),
                Expanded(child: detail),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [listPicker, const SizedBox(height: 14), detail],
            );
    }

    return PageBody(
      onRefresh: grocery.loadShopping,
      children: [
        header,
        body,
        if (finishedCount > 0) ...[
          const SizedBox(height: 12),
          Center(
            child: TextButton.icon(
              onPressed: () => setState(() => _showFinished = !_showFinished),
              icon: Icon(_showFinished
                  ? Icons.visibility_off_outlined
                  : Icons.history_rounded),
              label: Text(_showFinished
                  ? 'Ẩn danh sách đã xong'
                  : 'Xem $finishedCount danh sách đã mua xong'),
            ),
          ),
        ],
      ],
    );
  }

  Future<void> _createList(BuildContext context) async {
    final grocery = context.read<GroceryProvider>();
    final group = context.read<GroupProvider>();
    if (group.members.isEmpty) await group.load();
    if (!context.mounted) return;
    final today = DateUtils.dateOnly(DateTime.now());
    final name = TextEditingController(text: 'Đi chợ ${dayMonth(today)}');
    var date = today;
    var assignee = '';
    var busy = false;
    await showAdaptiveForm<void>(
      context: context,
      title: 'Danh sách đi chợ mới',
      builder: (ctx, setState) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: name,
            autofocus: true,
            decoration: const InputDecoration(labelText: 'Tên danh sách'),
          ),
          const SizedBox(height: 14),
          const Text('Ngày đi chợ',
              style: TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (var i = 0; i < 3; i++)
              ChoiceChip(
                label: Text(friendlyDay(today.add(Duration(days: i)))),
                selected: date == today.add(Duration(days: i)),
                onSelected: (_) =>
                    setState(() => date = today.add(Duration(days: i))),
              ),
            ActionChip(
              avatar: const Icon(Icons.calendar_month_rounded, size: 18),
              label: Text(date.difference(today).inDays > 2
                  ? fullDate(date)
                  : 'Ngày khác'),
              onPressed: () async {
                final picked = await showDatePicker(
                  context: ctx,
                  initialDate: date,
                  firstDate: today,
                  lastDate: today.add(const Duration(days: 365)),
                );
                if (picked != null) setState(() => date = picked);
              },
            ),
          ]),
          const SizedBox(height: 14),
          DropdownButtonFormField<String>(
            initialValue: assignee,
            decoration: const InputDecoration(
                labelText: 'Ai đi chợ?',
                prefixIcon: Icon(Icons.person_outline)),
            items: [
              const DropdownMenuItem(value: '', child: Text('Chưa giao')),
              for (final member in group.members)
                DropdownMenuItem(
                    value: member.username, child: Text(member.name)),
            ],
            onChanged: (v) => setState(() => assignee = v ?? ''),
          ),
          const SizedBox(height: 18),
          FilledButton(
            onPressed: busy
                ? null
                : () async {
                    if (name.text.trim().isEmpty) {
                      showToast(ctx, 'Đặt tên cho danh sách');
                      return;
                    }
                    setState(() => busy = true);
                    try {
                      final id = await grocery.createShoppingList(
                        name: name.text.trim(),
                        assignToUsername: assignee,
                        date: isoDate(date),
                      );
                      if (mounted) this.setState(() => _selectedId = id);
                      if (ctx.mounted) Navigator.pop(ctx);
                    } catch (error) {
                      if (ctx.mounted) {
                        setState(() => busy = false);
                        showToast(ctx, errorText(error));
                      }
                    }
                  },
            child: const Text('Tạo danh sách'),
          ),
        ],
      ),
    );
    name.dispose();
  }
}

class _ListPicker extends StatelessWidget {
  const _ListPicker({
    required this.lists,
    required this.selectedId,
    required this.onSelect,
    required this.vertical,
  });

  final List<ShoppingList> lists;
  final String selectedId;
  final ValueChanged<String> onSelect;
  final bool vertical;

  @override
  Widget build(BuildContext context) {
    final cards = [
      for (final list in lists)
        _ListCard(
          list: list,
          selected: list.id == selectedId,
          onTap: () => onSelect(list.id),
        ),
    ];
    if (vertical) {
      return Column(children: [
        for (final card in cards)
          Padding(padding: const EdgeInsets.only(bottom: 10), child: card),
      ]);
    }
    return SizedBox(
      height: 98,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: cards.length,
        separatorBuilder: (_, __) => const SizedBox(width: 10),
        itemBuilder: (_, i) => SizedBox(width: 230, child: cards[i]),
      ),
    );
  }
}

class _ListCard extends StatelessWidget {
  const _ListCard(
      {required this.list, required this.selected, required this.onTap});

  final ShoppingList list;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final total = list.tasks.length;
    final got = list.doneCount + list.pickedCount;
    final progress = total == 0 ? 0.0 : got / total;
    return Material(
      color: selected ? AppColors.greenLight : Colors.white,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
                color: selected ? AppColors.green : AppColors.border,
                width: selected ? 1.5 : 1),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(list.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 4),
              Text(
                [
                  if (list.date != null) friendlyDay(list.date!),
                  list.assignedTo.isEmpty ? 'Chưa giao' : list.assignedTo,
                ].join(' · '),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: AppColors.muted, fontSize: 12),
              ),
              const SizedBox(height: 8),
              Row(children: [
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(9),
                    child: LinearProgressIndicator(
                      value: progress,
                      minHeight: 6,
                      color: AppColors.green,
                      backgroundColor: AppColors.border,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text('$got/$total',
                    style: const TextStyle(
                        fontSize: 12, fontWeight: FontWeight.w700)),
              ]),
            ],
          ),
        ),
      ),
    );
  }
}

class _ListDetail extends StatefulWidget {
  const _ListDetail({required this.list, super.key});

  final ShoppingList list;

  @override
  State<_ListDetail> createState() => _ListDetailState();
}

class _ListDetailState extends State<_ListDetail> {
  String _name = '';
  final _quantity = TextEditingController(text: '1');
  String _unit = '';
  int _fieldKey = 0;
  bool _finishing = false;

  @override
  void dispose() {
    _quantity.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final grocery = context.watch<GroceryProvider>();
    final list = widget.list;
    final todo = list.tasks.where((t) => !t.completed).toList();
    final done = list.tasks.where((t) => t.completed).toList();
    final wide = isWide(context);

    final nameField = FoodNameField(
      key: ValueKey(_fieldKey),
      foods: grocery.foods,
      label: 'Thêm món cần mua',
      onChanged: (v) {
        _name = v;
        for (final food in grocery.foods) {
          if (food.name == v) setState(() => _unit = food.unit);
        }
      },
    );
    final amountFields = [
      SizedBox(
        width: 72,
        child: TextField(
          controller: _quantity,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(labelText: 'SL'),
          onSubmitted: (_) => _add(grocery),
        ),
      ),
      const SizedBox(width: 8),
      Expanded(
        child: DropdownButtonFormField<String>(
          initialValue: grocery.foodUnits.contains(_unit) ? _unit : null,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Đơn vị'),
          items: [
            for (final u in grocery.foodUnits)
              DropdownMenuItem(value: u, child: Text(u)),
          ],
          onChanged: (v) => setState(() => _unit = v ?? ''),
        ),
      ),
      const SizedBox(width: 8),
      FilledButton.icon(
        style: FilledButton.styleFrom(
            backgroundColor: AppColors.green,
            minimumSize: const Size(0, 52)),
        onPressed: grocery.addingShoppingTask ? null : () => _add(grocery),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Thêm'),
      ),
    ];

    return SurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(list.name,
                      style: Theme.of(context).textTheme.titleLarge),
                  const SizedBox(height: 2),
                  Text(
                    [
                      if (list.date != null) fullDate(list.date!),
                      list.assignedTo.isEmpty
                          ? 'Chưa giao cho ai'
                          : 'Người mua: ${list.assignedTo}',
                    ].join(' · '),
                    style:
                        const TextStyle(color: AppColors.muted, fontSize: 12),
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Xóa danh sách',
              onPressed: () async {
                final ok = await confirmAction(context,
                    title: 'Xóa danh sách?',
                    message:
                        'Xóa "${list.name}" và ${list.tasks.length} món trong đó.');
                if (!ok) return;
                try {
                  await grocery.deleteShoppingList(list.id);
                } catch (error) {
                  if (context.mounted) showToast(context, errorText(error));
                }
              },
              icon: const Icon(Icons.delete_outline, color: AppColors.red),
            ),
          ]),
          const SizedBox(height: 14),
          if (wide)
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(flex: 3, child: nameField),
              const SizedBox(width: 8),
              Expanded(flex: 2, child: Row(children: amountFields)),
            ])
          else ...[
            nameField,
            const SizedBox(height: 8),
            Row(children: amountFields),
          ],
          const SizedBox(height: 10),
          if (list.tasks.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: Text('Danh sách trống. Gõ tên món ở trên để thêm.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppColors.muted)),
            ),
          for (final task in todo) _TaskRow(task: task),
          if (list.pickedCount > 0) ...[
            const SizedBox(height: 12),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                  backgroundColor: AppColors.green,
                  minimumSize: const Size.fromHeight(48)),
              onPressed: _finishing ? null : () => _finish(grocery),
              icon: const Icon(Icons.kitchen_outlined),
              label: Text('Hoàn tất đi chợ (${list.pickedCount} món)'),
            ),
          ],
          if (done.isNotEmpty) ...[
            const Divider(height: 24),
            Text('Đã vào tủ lạnh (${done.length})',
                style: const TextStyle(
                    color: AppColors.muted, fontWeight: FontWeight.w700)),
            for (final task in done) _TaskRow(task: task),
          ],
        ],
      ),
    );
  }

  Future<void> _finish(GroceryProvider grocery) async {
    final picked = widget.list.tasks.where((t) => t.picked).toList();
    final left = widget.list.tasks.where((t) => t.isTodo).length;
    final ok = await confirmAction(context,
        title: 'Hoàn tất đi chợ?',
        message: 'Thêm vào tủ lạnh:\n'
            '${picked.map((t) => '• ${t.name}: ${t.amountLabel}').join('\n')}'
            '${left > 0 ? '\n\n$left món chưa lấy vẫn ở lại danh sách.' : ''}',
        confirmLabel: 'Thêm vào tủ',
        destructive: false);
    if (!ok || !mounted) return;
    setState(() => _finishing = true);
    try {
      final added = await grocery.finishShopping(widget.list.id);
      if (mounted) showToast(context, 'Đã thêm $added món vào tủ lạnh');
    } catch (error) {
      if (mounted) showToast(context, errorText(error));
    } finally {
      if (mounted) setState(() => _finishing = false);
    }
  }

  Future<void> _add(GroceryProvider grocery) async {
    final name = _name.trim();
    if (name.isEmpty) {
      showToast(context, 'Nhập tên món cần mua');
      return;
    }
    final quantity = parseQuantity(_quantity.text);
    if (quantity == null || quantity <= 0) {
      showToast(context, 'Số lượng phải là số lớn hơn 0');
      return;
    }
    final food = await ensureFood(context, name, unit: _unit);
    if (food == null || !mounted) return;
    try {
      await grocery.addShoppingTask(
        listId: widget.list.id,
        foodName: food.name,
        quantity: quantity,
        unit: food.accepts(_unit) ? _unit : food.unit,
      );
      if (!mounted) return;
      setState(() {
        _name = '';
        _unit = '';
        _quantity.text = '1';
        _fieldKey++;
      });
    } catch (error) {
      if (mounted) showToast(context, errorText(error));
    }
  }
}

class _TaskRow extends StatelessWidget {
  const _TaskRow({required this.task});

  final ShoppingTask task;

  @override
  Widget build(BuildContext context) {
    final grocery = context.read<GroceryProvider>();
    final busy = context.watch<GroceryProvider>().busyTaskIds.contains(task.id);
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: busy ? null : () => _toggle(context, grocery),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(children: [
          Checkbox(
            value: !task.isTodo,
            activeColor: AppColors.green,
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
            onChanged: busy ? null : (_) => _toggle(context, grocery),
          ),
          Expanded(
            child: Text(
              task.name,
              style: TextStyle(
                fontWeight: FontWeight.w600,
                color: task.completed ? AppColors.muted : AppColors.ink,
                decoration: task.completed ? TextDecoration.lineThrough : null,
              ),
            ),
          ),
          Text(task.amountLabel,
              style: const TextStyle(color: AppColors.muted)),
          if (!task.completed)
            IconButton(
              tooltip: 'Sửa món',
              visualDensity: VisualDensity.compact,
              onPressed: () => _edit(context, grocery),
              icon: const Icon(Icons.edit_outlined, size: 18),
            ),
          IconButton(
            tooltip: 'Bỏ khỏi danh sách',
            visualDensity: VisualDensity.compact,
            onPressed: () async {
              try {
                await grocery.deleteShoppingTask(task.id);
              } catch (error) {
                if (context.mounted) showToast(context, errorText(error));
              }
            },
            icon: const Icon(Icons.close_rounded, size: 18),
          ),
        ]),
      ),
    );
  }

  Future<void> _toggle(BuildContext context, GroceryProvider grocery) async {
    try {
      if (!task.completed) {
        await grocery.setShoppingTaskPicked(
            taskId: task.id, picked: !task.picked);
        return;
      }
      final ok = await confirmAction(context,
          title: 'Trả ${task.name} về chưa mua?',
          message: '${task.amountLabel} sẽ bị trừ khỏi tủ lạnh.',
          confirmLabel: 'Trả về',
          destructive: false);
      if (ok) await grocery.undoPurchase(task.id);
    } catch (error) {
      if (context.mounted) showToast(context, errorText(error));
    }
  }

  Future<void> _edit(BuildContext context, GroceryProvider grocery) async {
    var name = task.name;
    var unit = task.unit;
    var busy = false;
    final quantity = TextEditingController(text: task.quantity);
    await showAdaptiveForm<void>(
      context: context,
      title: 'Sửa ${task.name}',
      builder: (ctx, setState) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FoodNameField(
            initial: name,
            foods: grocery.foods,
            onChanged: (v) => setState(() {
              name = v;
              unit = grocery.foodByName(v)?.unit ?? unit;
            }),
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
              child: DropdownButtonFormField<String>(
                key: ValueKey(unit),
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
          const SizedBox(height: 18),
          FilledButton(
            onPressed: busy
                ? null
                : () async {
                    final amount = parseQuantity(quantity.text);
                    if (name.trim().isEmpty || amount == null || amount <= 0) {
                      showToast(ctx, 'Nhập tên món và số lượng lớn hơn 0');
                      return;
                    }
                    final food = await ensureFood(ctx, name, unit: unit);
                    if (food == null || !ctx.mounted) return;
                    setState(() => busy = true);
                    try {
                      await grocery.updateShoppingTask(
                        taskId: task.id,
                        foodName: food.name,
                        quantity: amount,
                        unit: food.accepts(unit) ? unit : food.unit,
                      );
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
    quantity.dispose();
  }
}
