import 'grocery_models.dart';

/// Một nguyên liệu so với tủ lạnh và danh sách đi chợ. Số lượng theo [unit] của công thức.
class IngredientNeed {
  const IngredientNeed({
    required this.name,
    required this.unit,
    required this.need,
    required this.have,
    required this.onList,
    this.optional = false,
  });

  final String name;
  final String unit;
  final double need;

  /// Phần lấy được từ tủ lạnh / từ danh sách đi chợ cho món này (không vượt [need]).
  final double have;
  final double onList;
  final bool optional;

  bool get enough => need - have < 1e-6;
  bool get isMissing => !optional && !enough;
  double get toBuy => optional ? 0 : _positive(need - have - onList);
  bool get needsBuying => toBuy > 0;

  static double _positive(double v) => v < 1e-6 ? 0 : v;
}

/// Số lượng còn dùng được, tính theo đơn vị gốc. Mỗi lần [take] trừ dần, nên hai món
/// cùng cần một nguyên liệu không cùng được tính là đủ.
class IngredientPool {
  IngredientPool({
    required Iterable<FoodItem> foods,
    required Iterable<FridgeItem> fridge,
    required Iterable<ShoppingList> lists,
  }) : _foods = {for (final f in foods) f.name.toLowerCase(): f} {
    for (final item in fridge) {
      if (!item.isExpired) _add(_stock, item.name, item.quantity, item.unit);
    }
    for (final task in lists.expand((l) => l.tasks)) {
      if (!task.completed) _add(_onList, task.name, task.quantity, task.unit);
    }
  }

  final Map<String, FoodItem> _foods;
  final Map<String, double> _stock = {};
  final Map<String, double> _onList = {};

  double factor(String name, String unit) =>
      _foods[name.toLowerCase()]?.factorOf(unit) ?? 1;

  void _add(Map<String, double> to, String name, String quantity, String unit) {
    final base = (parseQuantity(quantity) ?? 0) * factor(name, unit);
    to.update(name.toLowerCase(), (v) => v + base, ifAbsent: () => base);
  }

  double _take(Map<String, double> from, String key, double want) {
    final left = from[key] ?? 0;
    final used = left < want ? left : want;
    from[key] = left - used;
    return used;
  }

  List<IngredientNeed> take(List<RecipeIngredient> items, {double scale = 1}) => [
        for (final item in items) _takeOne(item, scale),
      ];

  IngredientNeed _takeOne(RecipeIngredient item, double scale) {
    final key = item.name.toLowerCase();
    final f = factor(item.name, item.unit);
    final need = (parseQuantity(item.quantity) ?? 1) * scale;
    final have = _take(_stock, key, need * f);
    final onList =
        item.optional ? 0.0 : _take(_onList, key, need * f - have);
    return IngredientNeed(
      name: item.name,
      unit: item.unit,
      need: need,
      have: have / f,
      onList: onList / f,
      optional: item.optional,
    );
  }
}
