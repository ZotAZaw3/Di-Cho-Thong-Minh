import 'package:flutter_test/flutter_test.dart';
import 'package:smart_grocery/features/grocery/data/grocery_models.dart';

void main() {
  test('Recipe.steps tách HTML thành từng bước', () {
    final recipe = Recipe.fromJson({
      'id': 1,
      'name': 'Trứng cà chua',
      'htmlContent': '<ol><li>Đập trứng</li><li>Xào &amp; nêm</li></ol>',
      'ingredients': [
        {'foodName': 'Trứng gà', 'quantity': 3, 'unitName': 'quả'},
      ],
    });
    expect(recipe.steps, ['Đập trứng', 'Xào & nêm']);
    expect(recipe.ingredients.single.amountLabel, '3 quả');
  });

  test('MealPlan đọc mealTypeCode, số lượng làm gọn', () {
    final meal = MealPlan.fromJson({
      'planId': 5,
      'mealType': 'Bữa tối',
      'mealName': 'Canh chua',
      'date': '2026-12-12',
    });
    expect(meal.mealCode, 'dinner');
    expect(meal.date, DateTime(2026, 12, 12));
    expect(mealCodeOf('Bữa sáng'), 'breakfast');

    final task = ShoppingTask.fromJson(
        {'taskId': 1, 'foodName': 'Hành', 'quantity': 0.30000000000000004, 'unitName': 'kg'});
    expect(task.amountLabel, '0.3 kg');
  });

  test('ShoppingList lấy tên và username người được giao', () {
    final list = ShoppingList.fromJson({
      'id': 2,
      'name': 'Chợ sáng',
      'assignedTo': 'Minh Anh',
      'assignee': {'name': 'Minh Anh', 'username': 'minh'},
      'tasks': [
        {'taskId': 1, 'foodName': 'Rau', 'isDone': true},
        {'taskId': 2, 'foodName': 'Thịt', 'isDone': false},
      ],
    });
    expect(list.assigneeUsername, 'minh');
    expect(list.doneCount, 1);
    expect(list.isFinished, isFalse);
  });
}
