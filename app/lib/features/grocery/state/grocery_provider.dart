import 'package:flutter/foundation.dart';

import '../../../core/errors/api_exception.dart';
import '../data/grocery_models.dart';
import '../data/grocery_repository.dart';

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

  /// Chạy một lần tải: bật cờ loading, bắt lỗi thành chuỗi, luôn báo UI.
  Future<void> _load(
    void Function(bool) setLoading,
    void Function(String?) setError,
    Future<void> Function() body,
  ) async {
    setLoading(true);
    setError(null);
    notifyListeners();
    try {
      await body();
    } catch (error) {
      setError(_message(error));
    } finally {
      setLoading(false);
      notifyListeners();
    }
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

  Future<void> deleteFridgeItem(String fridgeId) async {
    await _repository.deleteFridgeItem(fridgeId);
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
    required String quantity,
    String unit = '',
  }) =>
      addShoppingTasks(listId: listId, tasks: [
        {
          'foodName': foodName,
          'quantity': double.tryParse(quantity) ?? 1,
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

  /// Đánh dấu đã mua (server tự cộng vào tủ lạnh) hoặc hoàn tác.
  /// Đổi trạng thái ngay trên UI, lỗi thì tải lại để quay về đúng dữ liệu.
  Future<void> setShoppingTaskDone({
    required String taskId,
    required bool done,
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
              task.id == taskId
                  ? ShoppingTask(
                      id: task.id,
                      name: task.name,
                      quantity: task.quantity,
                      unit: task.unit,
                      completed: done,
                    )
                  : task,
          ],
        ),
    ];
    notifyListeners();
    try {
      await _repository.setShoppingTaskDone(taskId: taskId, done: done);
    } finally {
      busyTaskIds.remove(taskId);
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
  }) async {
    updatingMeal = true;
    notifyListeners();
    try {
      await _repository.updateMealPlan(
        mealId: mealId,
        title: title,
        date: date,
        mealType: mealType,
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

  /// Nguyên liệu của công thức chưa có trong tủ lạnh (so theo tên).
  List<RecipeIngredient> missingFor(Recipe recipe) {
    final have = fridgeItems
        .where((item) => !item.isExpired)
        .map((item) => item.name.toLowerCase())
        .toSet();
    return recipe.ingredients
        .where((item) => !item.optional && !have.contains(item.name.toLowerCase()))
        .toList();
  }

  /// Thêm nguyên liệu còn thiếu vào một danh sách đi chợ (tạo mới nếu chưa có).
  Future<String> addMissingToShopping(Recipe recipe, {String? listId}) async {
    var missing = missingFor(recipe);
    if (missing.isEmpty) return 'Tủ lạnh đã đủ nguyên liệu cho món này.';
    var target = listId;
    // Thêm vào danh sách đang mở gần nhất, bỏ qua món đã có trong đó.
    final open = shoppingLists.where((l) => !l.isFinished).toList()
      ..sort((a, b) =>
          (a.date ?? DateTime(9999)).compareTo(b.date ?? DateTime(9999)));
    if ((target == null || target.isEmpty) && open.isNotEmpty) {
      final list = open.first;
      target = list.id;
      final pending = list.tasks
          .where((t) => !t.completed)
          .map((t) => t.name.toLowerCase())
          .toSet();
      missing = missing
          .where((i) => !pending.contains(i.name.toLowerCase()))
          .toList();
      if (missing.isEmpty) return 'Nguyên liệu thiếu đã có trong "${list.name}".';
    }
    if (target == null || target.isEmpty) {
      target = await createShoppingList(
        name: 'Nguyên liệu ${recipe.name}',
        date: isoDate(DateTime.now()),
      );
    }
    await addShoppingTasks(listId: target, tasks: [
      for (final item in missing)
        {
          'foodName': item.name,
          'quantity': double.tryParse(item.quantity) ?? 1,
          if (item.unit.isNotEmpty) 'unit': item.unit,
        }
    ]);
    return 'Đã thêm ${missing.length} nguyên liệu vào danh sách đi chợ.';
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
