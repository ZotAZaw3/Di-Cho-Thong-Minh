class FoodItem {
  const FoodItem({
    required this.id,
    required this.name,
    this.category = '',
    this.unit = '',
    this.units = const {},
  });

  final String id;
  final String name;
  final String category;
  final String unit;

  /// Đơn vị dùng được → số đơn vị gốc (vd. trứng: {quả: 1, hộp: 10}).
  final Map<String, double> units;

  bool accepts(String unitName) =>
      unitName.toLowerCase() == unit.toLowerCase() ||
      units.keys.any((u) => u.toLowerCase() == unitName.toLowerCase());

  double factorOf(String unitName) {
    for (final entry in units.entries) {
      if (entry.key.toLowerCase() == unitName.toLowerCase()) return entry.value;
    }
    return 1;
  }

  factory FoodItem.fromJson(Map<String, dynamic> json) {
    return FoodItem(
      id: _string(json['id'] ?? json['foodId'] ?? json['food_id']),
      name: _string(json['foodName'] ?? json['name'] ?? json['food_name']),
      category: _optionName(json['categoryName'] ?? json['category']),
      unit: _optionName(json['unitName'] ?? json['unit']),
      units: {
        for (final u in _records(json['units']))
          _string(u['unitName']): double.tryParse('${u['factor']}') ?? 1,
      },
    );
  }
}

class FoodCatalog {
  const FoodCatalog({
    required this.foods,
    required this.categories,
    required this.units,
  });

  final List<FoodItem> foods;
  final List<String> categories;
  final List<String> units;

  factory FoodCatalog.fromData(dynamic data) {
    final map = _map(data);
    final rawFoods = map['foods'] ??
        map['foodItems'] ??
        map['foodList'] ??
        map['foodCatalog'] ??
        map['food'] ??
        map['items'] ??
        map['results'] ??
        data;
    return FoodCatalog(
      foods: _records(rawFoods)
          .map(FoodItem.fromJson)
          .where((food) => food.name.isNotEmpty)
          .toList(),
      categories: _optionList(
        map['categories'] ??
            map['foodCategories'] ??
            map['commonCategories'] ??
            map['categoryList'],
      ),
      units: _optionList(
        map['units'] ??
            map['measurementUnits'] ??
            map['commonUnits'] ??
            map['unitList'],
      ),
    );
  }
}

class FridgeItem {
  const FridgeItem({
    required this.id,
    required this.name,
    required this.quantity,
    required this.location,
    this.expiryDate,
    this.unit = '',
    this.category = '',
    this.notes = '',
  });

  final String id;
  final String name;
  final String quantity;
  final String location;
  final DateTime? expiryDate;
  final String unit;
  final String category;
  final String notes;

  bool get isExpired {
    if (expiryDate == null) return false;
    return _dateOnly(expiryDate!).isBefore(_dateOnly(DateTime.now()));
  }

  /// Số ngày còn lại tới hạn (âm = đã quá hạn), null nếu không có hạn.
  int? get daysLeft => expiryDate == null
      ? null
      : _dateOnly(expiryDate!).difference(_dateOnly(DateTime.now())).inDays;

  bool get expiresSoon {
    if (expiryDate == null || isExpired) return false;
    final daysUntilExpiry =
        _dateOnly(expiryDate!).difference(_dateOnly(DateTime.now())).inDays;
    return daysUntilExpiry <= 3;
  }

  factory FridgeItem.fromJson(Map<String, dynamic> json) {
    final food = _map(json['food']);
    return FridgeItem(
      id: _string(json['id'] ?? json['fridgeId'] ?? json['foodId']),
      name: _string(
        json['foodName'] ?? json['name'] ?? food['name'] ?? food['foodName'],
        fallback: 'Thực phẩm',
      ),
      quantity: _number(json['quantity'] ?? json['amount'], fallback: '0'),
      location: _string(
        json['storageLocation'] ?? json['location'] ?? json['place'],
        fallback: 'Chưa phân loại',
      ),
      expiryDate: _dateTime(
        json['expiryDate'] ?? json['expirationDate'] ?? json['expiry'],
      ),
      unit: _optionName(json['unitName'] ?? json['unit']),
      category: _optionName(
          json['categoryName'] ?? json['category'] ?? food['category']),
      notes: _string(json['notes'] ?? json['note']),
    );
  }
}

class ShoppingTask {
  const ShoppingTask({
    required this.id,
    required this.name,
    required this.quantity,
    this.unit = '',
    this.completed = false,
    this.picked = false,
  });

  final String id;
  final String name;
  final String quantity;
  final String unit;

  /// Đã vào tủ lạnh.
  final bool completed;

  /// Đã lấy ngoài chợ, chờ "Hoàn tất đi chợ" mới vào tủ lạnh.
  final bool picked;

  bool get isTodo => !completed && !picked;

  ShoppingTask copyWith({bool? picked}) => ShoppingTask(
        id: id,
        name: name,
        quantity: quantity,
        unit: unit,
        completed: completed,
        picked: picked ?? this.picked,
      );

  String get amountLabel => unit.isEmpty ? quantity : '$quantity $unit';

  factory ShoppingTask.fromJson(Map<String, dynamic> json) {
    return ShoppingTask(
      id: _string(json['id'] ?? json['taskId']),
      name: _string(json['foodName'] ?? json['name'], fallback: 'Mặt hàng'),
      quantity: _number(json['quantity'], fallback: '1'),
      unit: _optionName(json['unitName'] ?? json['unit']),
      completed: json['completed'] == true ||
          json['isCompleted'] == true ||
          json['isDone'] == true,
      picked: json['isPicked'] == true,
    );
  }
}

class ShoppingList {
  const ShoppingList({
    required this.id,
    required this.name,
    this.assignedTo = '',
    this.assigneeUsername = '',
    this.dateLabel = '',
    this.tasks = const [],
  });

  final String id;
  final String name;
  final String assignedTo;
  final String assigneeUsername;
  final String dateLabel;
  final List<ShoppingTask> tasks;

  int get doneCount => tasks.where((task) => task.completed).length;
  int get pickedCount => tasks.where((task) => task.picked).length;
  bool get isFinished => tasks.isNotEmpty && doneCount == tasks.length;
  DateTime? get date => DateTime.tryParse(dateLabel);

  factory ShoppingList.fromJson(Map<String, dynamic> json) {
    final assignee = _map(json['assignee']);
    return ShoppingList(
      id: _string(json['id'] ?? json['listId'] ?? json['list_id']),
      name: _string(json['name'] ?? json['listName'],
          fallback: 'Danh sách đi chợ'),
      assignedTo: _string(json['assignedTo'] is String
          ? json['assignedTo']
          : assignee['name']),
      assigneeUsername: _string(assignee['username']),
      dateLabel:
          _string(json['date'] ?? json['shoppingDate'] ?? json['createdAt']),
      tasks: _records(json['tasks']).map(ShoppingTask.fromJson).toList(),
    );
  }
}

class MealPlan {
  const MealPlan({
    required this.id,
    required this.title,
    required this.dateLabel,
    this.mealType = '',
    this.mealCode = '',
    this.recipeId = '',
    this.servings = '',
    this.status = '',
  });

  final String id;
  final String title;
  final String dateLabel;
  final String mealType;

  /// breakfast | lunch | dinner
  final String mealCode;
  final String recipeId;
  final String servings;
  final String status;

  DateTime? get date => DateTime.tryParse(dateLabel);
  bool get cooked => status == 'cooked' || status == 'done';

  factory MealPlan.fromJson(Map<String, dynamic> json) {
    final type = _string(json['mealType'] ?? json['type']);
    return MealPlan(
      id: _string(json['id'] ?? json['planId'] ?? json['mealId']),
      title: _string(
        json['mealName'] ?? json['title'] ?? json['recipeName'] ?? json['name'],
        fallback: 'Bữa ăn',
      ),
      dateLabel: _string(
        json['date'] ?? json['mealDate'] ?? json['scheduledAt'],
        fallback: 'Chưa có ngày',
      ),
      mealType: type,
      mealCode: _string(json['mealTypeCode'], fallback: mealCodeOf(type)),
      recipeId: _string(json['recipeId']),
      servings: _number(json['servings']),
      status: _string(json['status']),
    );
  }
}

/// Mã bữa ăn của backend từ nhãn tiếng Việt / tiếng Anh.
String mealCodeOf(String label) {
  final v = label.toLowerCase();
  if (v.contains('sáng') || v.contains('breakfast')) return 'breakfast';
  if (v.contains('trưa') || v.contains('lunch')) return 'lunch';
  if (v.contains('tối') || v.contains('dinner')) return 'dinner';
  return v;
}

const mealLabels = {
  'breakfast': 'Bữa sáng',
  'lunch': 'Bữa trưa',
  'dinner': 'Bữa tối',
};

class RecipeIngredient {
  const RecipeIngredient({
    required this.name,
    this.quantity = '',
    this.unit = '',
    this.optional = false,
  });

  final String name;
  final String quantity;
  final String unit;
  final bool optional;

  String get amountLabel =>
      [quantity, unit].where((part) => part.isNotEmpty).join(' ');

  factory RecipeIngredient.fromJson(Map<String, dynamic> json) =>
      RecipeIngredient(
        name: _string(json['foodName'] ?? json['name'], fallback: 'Nguyên liệu'),
        quantity: _number(json['quantity']),
        unit: _optionName(json['unitName'] ?? json['unit']),
        optional: json['optional'] == true,
      );

  Map<String, dynamic> toJson() => {
        'foodName': name,
        if (parseQuantity(quantity) != null) 'quantity': parseQuantity(quantity),
        if (unit.isNotEmpty) 'unit': unit,
      };
}

class Recipe {
  const Recipe({
    required this.id,
    required this.name,
    this.description = '',
    this.duration = '',
    this.htmlContent = '',
    this.servings = '',
    this.prepMinutes = 0,
    this.cookMinutes = 0,
    this.isFavorite = false,
    this.isGlobal = false,
    this.ingredients = const [],
  });

  final String id;
  final String name;
  final String description;
  final String duration;
  final String htmlContent;
  final String servings;
  final int prepMinutes;
  final int cookMinutes;
  final bool isFavorite;
  final bool isGlobal;
  final List<RecipeIngredient> ingredients;

  /// Các bước nấu: tách từ HTML (<li>, <p>, <br>) thành dòng chữ thuần.
  List<String> get steps {
    final parts = htmlContent
        .replaceAll(RegExp(r'<\s*(li|p|br|h\d)[^>]*>', caseSensitive: false),
            '\n')
        .replaceAll(RegExp(r'<[^>]+>'), '')
        .replaceAll('&nbsp;', ' ')
        .replaceAll('&amp;', '&')
        .split('\n')
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty)
        .toList();
    return parts;
  }

  Recipe copyWith({bool? isFavorite}) => Recipe(
        id: id,
        name: name,
        description: description,
        duration: duration,
        htmlContent: htmlContent,
        servings: servings,
        prepMinutes: prepMinutes,
        cookMinutes: cookMinutes,
        isFavorite: isFavorite ?? this.isFavorite,
        isGlobal: isGlobal,
        ingredients: ingredients,
      );

  factory Recipe.fromJson(Map<String, dynamic> json) {
    return Recipe(
      id: _string(json['id'] ?? json['recipeId'] ?? json['recipe_id']),
      name: _string(json['name'] ?? json['recipeName'], fallback: 'Công thức'),
      description: _string(json['description'] ?? json['summary']),
      duration: _string(json['duration'] ?? json['cookingTime']),
      htmlContent: _string(json['htmlContent'] ?? json['content']),
      servings: _number(json['servings']),
      prepMinutes: int.tryParse(_string(json['prepMinutes'])) ?? 0,
      cookMinutes: int.tryParse(_string(json['cookMinutes'])) ?? 0,
      isFavorite: json['isFavorite'] == true,
      isGlobal: json['isGlobal'] == true,
      ingredients: _records(json['ingredients'])
          .map(RecipeIngredient.fromJson)
          .toList(),
    );
  }
}

class RecipeSuggestion {
  const RecipeSuggestion({
    required this.recipe,
    required this.matchRatio,
    required this.canCook,
    this.matched = const [],
    this.missing = const [],
    this.usesExpiring = const [],
  });

  final Recipe recipe;
  final double matchRatio;
  final bool canCook;
  final List<String> matched;
  final List<String> missing;
  final List<String> usesExpiring;

  factory RecipeSuggestion.fromJson(Map<String, dynamic> json) {
    List<String> names(dynamic value) => value is List
        ? value.map((item) => item is Map ? _optionName(item['foodName'] ?? item['name']) : item.toString()).toList()
        : const [];
    return RecipeSuggestion(
      recipe: Recipe.fromJson(_map(json['recipe'])),
      matchRatio: double.tryParse(_string(json['matchRatio'])) ?? 0,
      canCook: json['canCook'] == true,
      matched: names(json['matched']),
      missing: names(json['missing']),
      usesExpiring: names(json['usesExpiring']),
    );
  }
}

Map<String, dynamic> jsonMap(dynamic value) => _map(value);

List<Map<String, dynamic>> jsonRecords(dynamic value,
        {List<String> keys = const []}) =>
    _records(value, keys: keys);

Map<String, dynamic> _map(dynamic value) {
  if (value is Map<String, dynamic>) return value;
  if (value is Map) return Map<String, dynamic>.from(value);
  return const {};
}

List<Map<String, dynamic>> _records(
  dynamic value, {
  List<String> keys = const [],
}) {
  if (value is List) {
    return value
        .whereType<Map>()
        .map((record) => Map<String, dynamic>.from(record))
        .toList();
  }
  final map = _map(value);
  for (final key in keys) {
    if (map[key] is List) return _records(map[key]);
  }
  for (final key in const ['results', 'items', 'data', 'records']) {
    if (map[key] is List) return _records(map[key]);
  }
  return const [];
}

String _string(dynamic value, {String fallback = ''}) {
  if (value == null || value.toString().isEmpty) return fallback;
  return value.toString();
}

/// Số lượng người dùng gõ: nhận cả "1.5" và "1,5".
double? parseQuantity(String text) =>
    double.tryParse(text.trim().replaceAll(',', '.'));

/// Số lượng hiển thị gọn: 2, 0.3.
String formatQuantity(double value) => _number(value);

/// Số từ API (0.30000000000000004, 2.0) hiển thị gọn: 0.3, 2.
String _number(dynamic value, {String fallback = ''}) {
  if (value == null) return fallback;
  final parsed = num.tryParse(value.toString());
  if (parsed == null) return _string(value, fallback: fallback);
  final rounded = (parsed * 1000).round() / 1000;
  return rounded == rounded.roundToDouble()
      ? rounded.toInt().toString()
      : rounded.toString();
}

String _optionName(dynamic value) {
  if (value is Map) {
    return _string(
      value['name'] ??
          value['categoryName'] ??
          value['unitName'] ??
          value['label'],
    );
  }
  return _string(value);
}

List<String> _optionList(dynamic value) {
  if (value is! List) return const [];
  return value.map(_optionName).where((option) => option.isNotEmpty).toList();
}

DateTime? _dateTime(dynamic value) {
  if (value == null) return null;
  return DateTime.tryParse(value.toString());
}

DateTime _dateOnly(DateTime value) =>
    DateTime(value.year, value.month, value.day);
