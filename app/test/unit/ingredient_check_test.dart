import 'package:flutter_test/flutter_test.dart';
import 'package:smart_grocery/features/grocery/data/grocery_models.dart';
import 'package:smart_grocery/features/grocery/data/ingredient_check.dart';

void main() {
  final foods = [
    FoodItem.fromJson({
      'id': 1,
      'name': 'Trứng gà',
      'unitName': 'quả',
      'units': [
        {'unitName': 'quả', 'factor': 1},
        {'unitName': 'hộp', 'factor': 10},
      ],
    }),
  ];
  FridgeItem eggs(String quantity, {DateTime? expiry}) => FridgeItem(
      id: '1',
      name: 'Trứng gà',
      quantity: quantity,
      unit: 'quả',
      location: 'Tủ lạnh',
      expiryDate: expiry);
  const eggNeed = RecipeIngredient(name: 'trứng gà', quantity: '1', unit: 'hộp');

  test('so theo số lượng và quy đổi đơn vị, không chỉ theo tên', () {
    final need = IngredientPool(foods: foods, fridge: [eggs('4')], lists: [])
        .take([eggNeed]).single;
    expect(need.isMissing, isTrue);
    expect(need.have, closeTo(.4, 1e-9));
    expect(need.toBuy, closeTo(.6, 1e-9));
  });

  test('hai món dùng chung nguyên liệu không cùng được tính là đủ', () {
    final pool = IngredientPool(foods: foods, fridge: [eggs('10')], lists: []);
    expect(pool.take([eggNeed]).single.enough, isTrue);
    expect(pool.take([eggNeed]).single.toBuy, 1);
  });

  test('phần đã có trong danh sách đi chợ thì không đề xuất mua lại', () {
    const list = ShoppingList(id: '1', name: 'L', tasks: [
      ShoppingTask(id: '1', name: 'Trứng gà', quantity: '1', unit: 'hộp'),
    ]);
    final need =
        IngredientPool(foods: foods, fridge: [], lists: [list]).take([eggNeed]).single;
    expect(need.isMissing, isTrue);
    expect(need.needsBuying, isFalse);
  });

  test('bỏ qua đồ hết hạn; nguyên liệu tùy chọn không tính là thiếu', () {
    final pool = IngredientPool(
        foods: foods, fridge: [eggs('10', expiry: DateTime(2020))], lists: []);
    expect(pool.take([eggNeed]).single.have, 0);
    const optional = RecipeIngredient(name: 'Hành', quantity: '1', optional: true);
    expect(pool.take([optional]).single.isMissing, isFalse);
  });

  test('parseQuantity nhận dấu phẩy', () {
    expect(parseQuantity('2,5'), 2.5);
    expect(parseQuantity('abc'), isNull);
  });
}
