import '../../../core/network/api_client.dart';
import 'grocery_models.dart';

/// Gọi API theo đúng route của server (xem /it4788/openapi.json).
class GroceryRepository {
  const GroceryRepository({required ApiClient apiClient}) : _api = apiClient;

  final ApiClient _api;

  // ---------- Thực phẩm (food/) ----------

  Future<FoodCatalog> getFoodCatalog() async {
    final data = await _api.getData('food/');
    return FoodCatalog.fromData(data);
  }

  Future<List<String>> getCategories() async => _names(
        await _api.getData('food/category/'),
      );

  Future<List<String>> getUnits() async => _names(
        await _api.getData('food/unit/'),
      );

  // Backend: POST food/ { name, categoryName, unitName }.
  Future<void> createFood({
    required String name,
    required String categoryName,
    required String unitName,
  }) async {
    await _api.postData('food/', data: {
      'name': name,
      'categoryName': categoryName,
      'unitName': unitName,
    });
  }

  // Backend: PUT food/ { name, newName, newCategory, newUnit }.
  Future<void> updateFood({
    required String name,
    required String newName,
    required String categoryName,
    required String unitName,
  }) async {
    await _api.putData('food/', data: {
      'name': name,
      if (newName != name) 'newName': newName,
      'newCategory': categoryName,
      'newUnit': unitName,
    });
  }

  // Backend: DELETE food/?name.
  Future<void> deleteFood(String name) async {
    await _api.deleteData('food/', data: {'name': name});
  }

  // ---------- Tủ lạnh (fridge/) ----------

  Future<List<FridgeItem>> getFridgeItems() async {
    final data = await _api.getData('fridge/');
    return jsonRecords(
      data,
      keys: const ['fridge', 'fridgeItems', 'fridge_items', 'foods', 'items'],
    ).map(FridgeItem.fromJson).toList();
  }

  Future<void> addFridgeItem({
    required String foodId,
    required String foodName,
    required String quantity,
    required String unit,
    required String expiryDate,
    required String storageLocation,
    String note = '',
  }) async {
    await _api.postData('fridge/', data: {
      if (foodId.isNotEmpty) 'foodId': _parseId(foodId),
      'foodName': foodName,
      'quantity': quantity,
      'unit': unit,
      if (expiryDate.isNotEmpty) 'expiryDate': expiryDate,
      'storageLocation': storageLocation,
      if (note.isNotEmpty) 'note': note,
    });
  }

  // Hạn dùng / ghi chú để trống = xóa giá trị cũ.
  // Backend: PUT fridge/ { itemId, newQuantity, newExpiryDate, newStorageLocation, newNote }.
  Future<void> updateFridgeItem({
    required String fridgeId,
    required String quantity,
    required String expiryDate,
    required String storageLocation,
    String note = '',
  }) async {
    await _api.putData('fridge/', data: {
      'itemId': _parseId(fridgeId),
      'newQuantity': quantity,
      'newExpiryDate': expiryDate.isEmpty ? null : expiryDate,
      'newStorageLocation': storageLocation,
      'newNote': note.isEmpty ? null : note,
    });
  }

  // used: đã dùng hết (tính vào tiêu thụ), ngược lại là bỏ đi.
  Future<void> deleteFridgeItem(String fridgeId, {required bool used}) async {
    await _api.deleteData('fridge/',
        data: {'itemId': _parseId(fridgeId), 'used': used});
  }

  // ---------- Đi chợ (shopping/) ----------

  Future<List<ShoppingList>> getShoppingLists() async {
    final data = await _api.getData('shopping/');
    return jsonRecords(
      data,
      keys: const ['lists', 'shoppingLists', 'shoppingList', 'items'],
    ).map(ShoppingList.fromJson).toList();
  }

  // Backend: POST shopping/ { name, assignToUsername, date, note }.
  Future<String> createShoppingList({
    required String name,
    String assignToUsername = '',
    String? date,
  }) async {
    final data = await _api.postData('shopping/', data: {
      'name': name,
      if (assignToUsername.isNotEmpty) 'assignToUsername': assignToUsername,
      if (date != null) 'date': date,
    });
    final payload = jsonMap(data);
    return (payload['listId'] ?? payload['id'] ?? '').toString();
  }

  Future<void> deleteShoppingList(String listId) async {
    await _api.deleteData('shopping/', data: {'listId': _parseId(listId)});
  }

  // Backend: POST shopping/task/ { listId, tasks: [{ foodName, quantity, unit }] }.
  Future<void> addShoppingTasks({
    required String listId,
    required List<Map<String, dynamic>> tasks,
  }) async {
    await _api.postData('shopping/task/', data: {
      'listId': _parseId(listId),
      'tasks': tasks,
    });
  }

  // Backend: PUT shopping/task/done/ { taskId, done } — done=true cộng món vào tủ lạnh.
  Future<void> setShoppingTaskDone({
    required String taskId,
    required bool done,
  }) async {
    await _api.putData('shopping/task/done/', data: {
      'taskId': _parseId(taskId),
      'done': done,
    });
  }

  // Backend: PUT shopping/task/pick/ { taskId, picked } — chưa vào tủ lạnh.
  Future<void> setShoppingTaskPicked({
    required String taskId,
    required bool picked,
  }) async {
    await _api.putData('shopping/task/pick/', data: {
      'taskId': _parseId(taskId),
      'picked': picked,
    });
  }

  // Backend: POST shopping/finish/ { listId } — món đã lấy vào tủ lạnh, trả số món đã thêm.
  Future<int> finishShopping(String listId) async {
    final data = jsonMap(await _api
        .postData('shopping/finish/', data: {'listId': _parseId(listId)}));
    return int.tryParse('${data['added']}') ?? 0;
  }

  // Backend: PUT shopping/task/ { taskId, newFoodName, newQuantity, newUnit }.
  Future<void> updateShoppingTask({
    required String taskId,
    String? foodName,
    required double quantity,
    String unit = '',
  }) async {
    await _api.putData('shopping/task/', data: {
      'taskId': _parseId(taskId),
      if (foodName != null) 'newFoodName': foodName,
      'newQuantity': quantity,
      if (unit.isNotEmpty) 'newUnit': unit,
    });
  }

  Future<void> deleteShoppingTask(String taskId) async {
    await _api.deleteData('shopping/task/', data: {'taskId': _parseId(taskId)});
  }

  // ---------- Bữa ăn (meal/) ----------

  // Backend: GET meal/?from&to, tối đa 62 ngày một lần.
  Future<List<MealPlan>> getMealPlans({
    String? startDate,
    String? endDate,
  }) async {
    final data = await _api.getData('meal/', queryParameters: {
      if (startDate != null) 'from': startDate,
      if (endDate != null) 'to': endDate,
    });
    return jsonRecords(data,
            keys: const ['meals', 'mealPlans', 'mealList', 'items'])
        .map(MealPlan.fromJson)
        .toList();
  }

  // Backend: POST meal/ { date, mealType, mealName | recipeId, servings }.
  Future<void> createMealPlan({
    required String title,
    required String date,
    required String mealType,
    String recipeId = '',
    String servings = '',
  }) async {
    await _api.postData('meal/', data: {
      'date': date,
      'mealType': mealCodeOf(mealType),
      if (recipeId.isNotEmpty) 'recipeId': _parseId(recipeId),
      if (recipeId.isNotEmpty && servings.isNotEmpty) 'servings': servings,
      if (recipeId.isEmpty) 'mealName': title,
    });
  }

  // Backend: PUT meal/ { planId, newMealName, newDate, newMealType, newRecipeId }.
  // recipeId: null = giữ nguyên, '' = bỏ liên kết công thức cũ.
  Future<void> updateMealPlan({
    required String mealId,
    required String title,
    required String date,
    required String mealType,
    String? recipeId,
    String servings = '',
  }) async {
    await _api.putData('meal/', data: {
      'planId': _parseId(mealId),
      'newMealName': title,
      'newDate': date,
      'newMealType': mealCodeOf(mealType),
      if (recipeId != null)
        'newRecipeId': recipeId.isEmpty ? null : _parseId(recipeId),
      if (servings.isNotEmpty) 'newServings': servings,
    });
  }

  Future<void> deleteMealPlan(String mealId) async {
    await _api.deleteData('meal/', data: {'planId': _parseId(mealId)});
  }

  // Backend: POST meal/cook/ { planId } — trừ nguyên liệu khỏi tủ lạnh.
  Future<void> cookMeal(String mealId, {bool force = false}) async {
    await _api.postData('meal/cook/', data: {
      'planId': _parseId(mealId),
      if (force) 'force': true,
    });
  }

  // ---------- Công thức (recipe/) ----------

  Future<List<Recipe>> getRecipes() async {
    final data = await _api.getData('recipe/');
    return jsonRecords(data, keys: const ['recipes', 'recipeList', 'items'])
        .map(Recipe.fromJson)
        .toList();
  }

  // Backend: POST recipe/ { name, description, htmlContent, cookMinutes, ingredients }.
  Future<void> createRecipe({
    required String name,
    required String description,
    required int cookMinutes,
    required List<RecipeIngredient> ingredients,
    required String steps,
  }) async {
    await _api.postData('recipe/', data: {
      'name': name,
      if (description.isNotEmpty) 'description': description,
      'htmlContent': _stepsToHtml(steps),
      if (cookMinutes > 0) 'cookMinutes': cookMinutes,
      'ingredients': ingredients.map((item) => item.toJson()).toList(),
    });
  }

  // Backend: PUT recipe/ { recipeId, newName, newDescription, newHtmlContent, newIngredients }.
  Future<void> updateRecipe({
    required String recipeId,
    required String name,
    required String description,
    required int cookMinutes,
    required List<RecipeIngredient> ingredients,
    required String steps,
  }) async {
    await _api.putData('recipe/', data: {
      'recipeId': _parseId(recipeId),
      'newName': name,
      'newDescription': description,
      'newHtmlContent': _stepsToHtml(steps),
      'newCookMinutes': cookMinutes,
      'newIngredients': ingredients.map((item) => item.toJson()).toList(),
    });
  }

  Future<void> deleteRecipe(String recipeId) async {
    await _api.deleteData('recipe/', data: {'recipeId': _parseId(recipeId)});
  }

  // Backend: POST / DELETE recipe/favorite/ { recipeId }.
  Future<void> setRecipeFavorite({
    required String recipeId,
    required bool favorite,
  }) async {
    final data = {'recipeId': _parseId(recipeId)};
    if (favorite) {
      await _api.postData('recipe/favorite/', data: data);
    } else {
      await _api.deleteData('recipe/favorite/', data: data);
    }
  }

  Future<List<RecipeSuggestion>> getRecipeSuggestions() async {
    return jsonRecords(
      await _api.getData('recipe/suggest/'),
      keys: const ['suggestions', 'recipes', 'items'],
    ).map(RecipeSuggestion.fromJson).toList();
  }

  // ---------- Thống kê / thông báo ----------

  // Backend: GET report/?from&to.
  Future<Map<String, dynamic>> getReport({
    required String from,
    required String to,
  }) async {
    return jsonMap(await _api.getData('report/', queryParameters: {
      'from': from,
      'to': to,
    }));
  }

  Future<Map<String, dynamic>> getNotifications() async =>
      jsonMap(await _api.getData('notification/'));

  Future<void> markNotificationsRead(List<Object> ids) async {
    await _api.putData('notification/read/', data: {'ids': ids});
  }

  // ---------- helpers ----------

  static String _stepsToHtml(String steps) {
    final lines = steps
        .split('\n')
        .map((line) => line.replaceFirst(RegExp(r'^\s*(\d+[.)]|[-*•])\s*'), ''))
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty)
        .map(_escape)
        .toList();
    if (lines.isEmpty) return '<p>Đang cập nhật</p>';
    return '<ol>${lines.map((line) => '<li>$line</li>').join()}</ol>';
  }

  static String _escape(String text) => text
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;');

  static List<String> _names(dynamic data) => jsonRecords(data,
          keys: const ['categories', 'units', 'items'])
      .map((item) => (item['name'] ?? '').toString())
      .where((name) => name.isNotEmpty)
      .toList();

  Object _parseId(String id) => int.tryParse(id) ?? id;
}
