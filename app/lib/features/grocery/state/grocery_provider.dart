import 'package:flutter/foundation.dart';

import '../../../core/errors/api_exception.dart';
import '../data/grocery_models.dart';
import '../data/grocery_repository.dart';
import '../data/ingredient_check.dart';

class GroceryProvider extends ChangeNotifier {
  GroceryProvider({required GroceryRepository repository})
      : _repository = repository;

  final GroceryRepository _repository;

  List<FoodItem> foods = const [];
  List<String> foodCategories = const [];
  List<String> foodUnits = const [];
  List<FridgeItem> fridgeItems = const [];
  List<ShoppingList> shoppingLists = const [];
  List<MealPlan> mealPlans = const [];
  List<Recipe> recipes = const [];
  List<RecipeSuggestion> suggestions = const [];
  int unreadNotifications = 0;

  bool loadingFoods = false;
  bool loadingFridge = false;
  bool loadingShopping = false;
  bool loadingMeals = false;
  bool loadingRecipes = false;
  bool loadingSuggestions = false;
  bool addingFridgeItem = false;
  bool addingShoppingTask = false;
  bool creatingShoppingList = false;
  bool updatingMeal = false;
  final Set<String> busyTaskIds = {};
  String? foodsError;
  String? fridgeError;
  String? shoppingError;
  String? mealsError;
  String? recipesError;

  GroceryRepository get repository => _repository;

  // Tăng mỗi lần đổi nhóm; lần tải bắt đầu từ nhóm trước không được đụng vào trạng thái mới.
  int _epoch = 0;

  /// Xóa dữ liệu của nhóm cũ khi đổi nhóm hoặc đăng xuất.
  void reset() {
    _epoch++;
    foods = const [];
    foodCategories = const [];
    foodUnits = const [];
    fridgeItems = const [];
    shoppingLists = const [];
    mealPlans = const [];
    recipes = const [];
    suggestions = const [];
    unreadNotifications = 0;
    loadingFoods = loadingFridge = loadingShopping = false;
    loadingMeals = loadingRecipes = loadingSuggestions = false;
    foodsError = fridgeError = shoppingError = mealsError = recipesError = null;
    _mealsAround = DateTime.now();
    notifyListeners();
  }

  /// Chạy một lần tải: bật cờ loading, bắt lỗi thành chuỗi, luôn báo UI.
  Future<void> _load(
    void Function(bool) setLoading,
    void Function(String?) setError,
    Future<void> Function() body,
  ) async {
    final epoch = _epoch;
    setLoading(true);
    setError(null);
    notifyListeners();
    String? failure;
    try {
      await body();
    } catch (error) {
      failure = _message(error);
    }
    if (epoch != _epoch) return;
    setError(failure);
    setLoading(false);
    notifyListeners();
  }

  Future<void> loadFoods() => _load(
        (v) => loadingFoods = v,
        (e) => foodsError = e,
        () async {
          final results = await Future.wait([
            _repository.getFoodCatalog(),
            _repository.getCategories().catchError((_) => <String>[]),
            _repository.getUnits().catchError((_) => <String>[]),
          ]);
          final catalog = results[0] as FoodCatalog;
          foods = catalog.foods;
          final categories = results[1] as List<String>;
          final units = results[2] as List<String>;
          foodCategories = categories.isNotEmpty ? categories : catalog.categories;
          foodUnits = units.isNotEmpty ? units : catalog.units;
        },
      );

  Future<void> loadFridge() => _load(
        (v) => loadingFridge = v,
        (e) => fridgeError = e,
        () async => fridgeItems = await _repository.getFridgeItems(),
      );

  Future<void> loadShopping() => _load(
        (v) => loadingShopping = v,
        (e) => shoppingError = e,
        () async => shoppingLists = await _repository.getShoppingLists(),
      );

  // Ngày trung tâm của khoảng bữa ăn đang tải; backend cho xem tối đa 62 ngày.
  DateTime _mealsAround = DateTime.now();

  Future<void> loadMeals({DateTime? around}) {
    if (around != null) _mealsAround = around;
    return _load(
      (v) => loadingMeals = v,
      (e) => mealsError = e,
      () async => mealPlans = await _repository.getMealPlans(
        startDate: isoDate(_mealsAround.subtract(const Duration(days: 30))),
        endDate: isoDate(_mealsAround.add(const Duration(days: 30))),
      ),
    );
  }

  Future<void> loadRecipes() => _load(
        (v) => loadingRecipes = v,
        (e) => recipesError = e,
        () async => recipes = await _repository.getRecipes(),
      );

  Future<void> loadSuggestions() => _load(
        (v) => loadingSuggestions = v,
        (_) {},
        () async => suggestions = await _repository.getRecipeSuggestions(),
      );

  Future<void> loadNotifications() async {
    try {
      final data = await _repository.getNotifications();
      unreadNotifications = int.tryParse('${data['unread'] ?? 0}') ?? 0;
      notifyListeners();
    } catch (_) {
      // Không chặn app nếu thông báo lỗi.
    }
  }

  Future<void> loadAll() async {
    await Future.wait([
      loadFoods(),
      loadFridge(),
      loadShopping(),
      loadMeals(),
      loadRecipes(),
      loadSuggestions(),
      loadNotifications(),
    ]);
  }

  // ---------- Thực phẩm ----------

  FoodItem? foodByName(String name) {
    final key = name.trim().toLowerCase();
    for (final food in foods) {
      if (food.name.toLowerCase() == key) return food;
    }
    return null;
  }

  /// Tên gần giống (không phân biệt dấu), để gợi ý khi người dùng gõ thiếu hoặc thừa chữ.
  List<FoodItem> similarFoods(String name) {
    final key = _plain(name);
    if (key.isEmpty) return const [];
    return foods.where((food) {
      final other = _plain(food.name);
      return ' $other '.contains(' $key ') || ' $key '.contains(' $other ');
    }).take(5).toList();
  }

  static String _plain(String text) {
    const groups = {
      'a': 'àáạảãâầấậẩẫăằắặẳẵ', 'e': 'èéẹẻẽêềếệểễ', 'i': 'ìíịỉĩ',
      'o': 'òóọỏõôồốộổỗơờớợởỡ', 'u': 'ùúụủũưừứựửữ', 'y': 'ỳýỵỷỹ', 'd': 'đ',
    };
    var out = text.trim().toLowerCase();
    groups.forEach((to, from) => out = out.replaceAll(RegExp('[$from]'), to));
    return out;
  }

  Future<FoodItem> createFood({
    required String name,
    required String category,
    required String unit,
  }) async {
    await _repository.createFood(
        name: name, categoryName: category, unitName: unit);
    await loadFoods();
    return foodByName(name) ??
        FoodItem(id: '', name: name, category: category, unit: unit);
  }

  // ---------- Tủ lạnh ----------

  Future<void> addFridgeItem({
    required String foodId,
    required String foodName,
    required String quantity,
    required String unit,
    required String expiryDate,
    required String storageLocation,
    String note = '',
  }) async {
    addingFridgeItem = true;
    notifyListeners();
    try {
      await _repository.addFridgeItem(
        foodId: foodId,
        foodName: foodName,
        quantity: quantity,
        unit: unit,
        expiryDate: expiryDate,
        storageLocation: storageLocation,
        note: note,
      );
      _reload([loadFridge, loadSuggestions]);
    } finally {
      addingFridgeItem = false;
      notifyListeners();
    }
  }

  Future<void> updateFridgeItem({
    required String fridgeId,
    required String quantity,
    required String expiryDate,
    required String storageLocation,
    String note = '',
  }) async {
    await _repository.updateFridgeItem(
      fridgeId: fridgeId,
      quantity: quantity,
      expiryDate: expiryDate,
      storageLocation: storageLocation,
      note: note,
    );
    _reload([loadFridge]);
  }

  Future<void> deleteFridgeItem(String fridgeId, {required bool used}) async {
    await _repository.deleteFridgeItem(fridgeId, used: used);
    _reload([loadFridge, loadSuggestions]);
  }

  // ---------- Đi chợ ----------

  Future<String> createShoppingList({
    required String name,
    String assignToUsername = '',
    String? date,
  }) async {
    if (creatingShoppingList) {
      throw const ApiException(message: 'Đang tạo danh sách, vui lòng đợi.');
    }
    creatingShoppingList = true;
    notifyListeners();
    try {
      final id = await _repository.createShoppingList(
        name: name,
        assignToUsername: assignToUsername,
        date: date,
      );
      await loadShopping();
      return id;
    } finally {
      creatingShoppingList = false;
      notifyListeners();
    }
  }

  Future<void> deleteShoppingList(String listId) async {
    await _repository.deleteShoppingList(listId);
    _reload([loadShopping]);
  }

  Future<void> addShoppingTask({
    required String listId,
    required String foodName,
    required double quantity,
    String unit = '',
  }) =>
      addShoppingTasks(listId: listId, tasks: [
        {
          'foodName': foodName,
          'quantity': quantity,
          if (unit.isNotEmpty) 'unit': unit,
        }
      ]);

  Future<void> addShoppingTasks({
    required String listId,
    required List<Map<String, dynamic>> tasks,
  }) async {
    if (addingShoppingTask) {
      throw const ApiException(message: 'Đang thêm mặt hàng, vui lòng đợi.');
    }
    addingShoppingTask = true;
    notifyListeners();
    try {
      await _repository.addShoppingTasks(listId: listId, tasks: tasks);
      _reload([loadShopping]);
    } finally {
      addingShoppingTask = false;
      notifyListeners();
    }
  }

  Future<void> deleteShoppingTask(String taskId) async {
    await _repository.deleteShoppingTask(taskId);
    _reload([loadShopping]);
  }

  Future<void> updateShoppingTask({
    required String taskId,
    String? foodName,
    required double quantity,
    String unit = '',
  }) async {
    await _repository.updateShoppingTask(
        taskId: taskId, foodName: foodName, quantity: quantity, unit: unit);
    _reload([loadShopping]);
  }

  /// Đánh dấu đã lấy / chưa lấy. Đổi ngay trên UI, sau đó tải lại để khớp server.
  Future<void> setShoppingTaskPicked({
    required String taskId,
    required bool picked,
  }) async {
    if (!busyTaskIds.add(taskId)) return;
    shoppingLists = [
      for (final list in shoppingLists)
        ShoppingList(
          id: list.id,
          name: list.name,
          assignedTo: list.assignedTo,
          assigneeUsername: list.assigneeUsername,
          dateLabel: list.dateLabel,
          tasks: [
            for (final task in list.tasks)
              task.id == taskId ? task.copyWith(picked: picked) : task,
          ],
        ),
    ];
    notifyListeners();
    try {
      await _repository.setShoppingTaskPicked(taskId: taskId, picked: picked);
    } finally {
      busyTaskIds.remove(taskId);
      _reload([loadShopping]);
    }
  }

  /// Trả món đã vào tủ về "chưa mua"; server trừ lại phần đã cộng.
  Future<void> undoPurchase(String taskId) async {
    if (!busyTaskIds.add(taskId)) return;
    notifyListeners();
    try {
      await _repository.setShoppingTaskDone(taskId: taskId, done: false);
    } finally {
      busyTaskIds.remove(taskId);
      _reload([loadShopping, loadFridge, loadSuggestions]);
    }
  }

  /// Hoàn tất đi chợ: đưa các món đã lấy vào tủ lạnh. Trả số món đã thêm.
  Future<int> finishShopping(String listId) async {
    try {
      return await _repository.finishShopping(listId);
    } finally {
      _reload([loadShopping, loadFridge, loadSuggestions]);
    }
  }

  // ---------- Bữa ăn ----------

  Future<void> createMealPlan({
    required String title,
    required String date,
    required String mealType,
    String recipeId = '',
  }) async {
    updatingMeal = true;
    notifyListeners();
    try {
      await _repository.createMealPlan(
        title: title,
        date: date,
        mealType: mealType,
        recipeId: recipeId,
        servings: recipeById(recipeId)?.servings ?? '',
      );
      _reload([loadMeals]);
    } finally {
      updatingMeal = false;
      notifyListeners();
    }
  }

  Future<void> updateMealPlan({
    required String mealId,
    required String title,
    required String date,
    required String mealType,
    String? recipeId,
  }) async {
    updatingMeal = true;
    notifyListeners();
    try {
      await _repository.updateMealPlan(
        mealId: mealId,
        title: title,
        date: date,
        mealType: mealType,
        recipeId: recipeId,
        servings: recipeById(recipeId ?? '')?.servings ?? '',
      );
      _reload([loadMeals]);
    } finally {
      updatingMeal = false;
      notifyListeners();
    }
  }

  Future<void> deleteMealPlan(String mealId) async {
    await _repository.deleteMealPlan(mealId);
    _reload([loadMeals]);
  }

  Future<void> cookMeal(String mealId, {bool force = false}) async {
    await _repository.cookMeal(mealId, force: force);
    _reload([loadMeals, loadFridge, loadSuggestions]);
  }

  // ---------- Công thức ----------

  Future<void> saveRecipe({
    String? recipeId,
    required String name,
    required String description,
    required int cookMinutes,
    required List<RecipeIngredient> ingredients,
    required String steps,
  }) async {
    if (recipeId == null) {
      await _repository.createRecipe(
        name: name,
        description: description,
        cookMinutes: cookMinutes,
        ingredients: ingredients,
        steps: steps,
      );
    } else {
      await _repository.updateRecipe(
        recipeId: recipeId,
        name: name,
        description: description,
        cookMinutes: cookMinutes,
        ingredients: ingredients,
        steps: steps,
      );
    }
    _reload([loadRecipes, loadSuggestions]);
  }

  Future<void> deleteRecipe(String recipeId) async {
    await _repository.deleteRecipe(recipeId);
    _reload([loadRecipes, loadSuggestions]);
  }

  Future<void> toggleFavorite(Recipe recipe) async {
    final next = !recipe.isFavorite;
    recipes = [
      for (final item in recipes)
        item.id == recipe.id ? item.copyWith(isFavorite: next) : item,
    ];
    notifyListeners();
    try {
      await _repository.setRecipeFavorite(recipeId: recipe.id, favorite: next);
    } catch (error) {
      await loadRecipes();
      rethrow;
    }
  }

  Recipe? recipeById(String id) {
    for (final recipe in recipes) {
      if (recipe.id == id) return recipe;
    }
    return null;
  }

  // ---------- Đủ / thiếu nguyên liệu ----------

  bool addingMissing = false;

  IngredientPool _pool() => IngredientPool(
        foods: foods,
        fridge: fridgeItems,
        lists: shoppingLists,
      );

  /// So nguyên liệu của một công thức với tủ lạnh (cả số lượng) và danh sách đi chợ.
  List<IngredientNeed> needsFor(Recipe recipe, {String servings = ''}) =>
      _pool().take(recipe.ingredients, scale: _scale(recipe, servings));

  /// Nguyên liệu cho các món chưa nấu từ hôm nay trở đi, món ăn trước được giữ đồ trước.
  Map<String, List<IngredientNeed>> upcomingMealNeeds() {
    final today = isoDate(DateTime.now());
    final order = mealLabels.keys.toList();
    final upcoming = mealPlans
        .where((m) =>
            !m.cooked &&
            m.date != null &&
            isoDate(m.date!).compareTo(today) >= 0 &&
            recipeById(m.recipeId) != null)
        .toList()
      ..sort((a, b) {
        final byDay = a.date!.compareTo(b.date!);
        return byDay != 0
            ? byDay
            : order.indexOf(a.mealCode).compareTo(order.indexOf(b.mealCode));
      });
    final pool = _pool();
    return {
      for (final meal in upcoming)
        meal.id: () {
          final recipe = recipeById(meal.recipeId)!;
          return pool.take(recipe.ingredients,
              scale: _scale(recipe, meal.servings));
        }(),
    };
  }

  static double _scale(Recipe recipe, String servings) {
    final base = parseQuantity(recipe.servings) ?? 0;
    final planned = parseQuantity(servings) ?? 0;
    return base > 0 && planned > 0 ? planned / base : 1;
  }

  /// Thêm phần còn thiếu vào danh sách đi chợ đang mở gần nhất (tạo mới nếu không có).
  /// Món đã có sẵn trong danh sách thì cộng thêm số lượng.
  Future<String> addNeedsToShopping(Iterable<IngredientNeed> needs) async {
    if (addingMissing) return 'Đang thêm nguyên liệu, vui lòng đợi.';
    // Gộp các món cần cùng nguyên liệu, theo đơn vị gốc.
    final pool = _pool();
    final buy = <String, ({String name, double base, String unit})>{};
    for (final n in needs.where((n) => n.needsBuying)) {
      final old = buy[n.name.toLowerCase()];
      buy[n.name.toLowerCase()] = (
        name: n.name,
        base: (old?.base ?? 0) + n.toBuy * pool.factor(n.name, n.unit),
        unit: old?.unit ?? n.unit,
      );
    }
    if (buy.isEmpty) return 'Không còn nguyên liệu nào phải mua thêm.';

    addingMissing = true;
    notifyListeners();
    try {
      // Danh sách đã lấy / đã mua đúng món đó thì không sửa vào, dùng danh sách khác.
      final open = shoppingLists
          .where((l) =>
              !l.isFinished &&
              !l.tasks.any((t) =>
                  !t.isTodo && buy.containsKey(t.name.toLowerCase())))
          .toList()
        ..sort((a, b) =>
            (a.date ?? DateTime(9999)).compareTo(b.date ?? DateTime(9999)));
      final list = open.isEmpty ? null : open.first;
      final listName = list?.name ?? 'Nguyên liệu nấu ăn';
      final target = list?.id ??
          await _repository.createShoppingList(
              name: listName, date: isoDate(DateTime.now()));
      final existing = {
        for (final t in list?.tasks ?? const <ShoppingTask>[])
          t.name.toLowerCase(): t,
      };
      double round(double v) => (v * 1000).ceil() / 1000;
      final added = <Map<String, dynamic>>[];
      for (final entry in buy.entries) {
        final item = entry.value;
        final task = existing[entry.key];
        if (task == null) {
          added.add({
            'foodName': item.name,
            'quantity': round(item.base / pool.factor(item.name, item.unit)),
            if (item.unit.isNotEmpty) 'unit': item.unit,
          });
        } else {
          await _repository.updateShoppingTask(
            taskId: task.id,
            quantity: round((parseQuantity(task.quantity) ?? 0) +
                item.base / pool.factor(task.name, task.unit)),
          );
        }
      }
      if (added.isNotEmpty) {
        await _repository.addShoppingTasks(listId: target, tasks: added);
      }
      return 'Đã thêm ${buy.length} nguyên liệu vào "$listName"';
    } finally {
      // Chờ tải lại xong mới mở khóa, để bấm lần nữa không cộng trùng.
      await loadShopping();
      addingMissing = false;
      notifyListeners();
    }
  }

  /// Tải lại sau khi ghi, không chờ: form đóng ngay khi server đã nhận thay đổi.
  void _reload(List<Future<void> Function()> loaders) {
    for (final load in loaders) {
      load();
    }
  }

  String _message(Object error) {
    if (error is ApiException) return error.message;
    return 'Đã xảy ra lỗi: $error';
  }
}

String isoDate(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
