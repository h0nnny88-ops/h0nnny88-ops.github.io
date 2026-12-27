import 'package:flutter_test/flutter_test.dart';
import 'package:planner_app/models.dart';
import 'package:planner_app/palette.dart';
import 'package:planner_app/ui/category_icon.dart';

void main() {
  test('1.0.0에서 저장한 색도 새 팔레트로 보인다', () {
    expect(paletteSlot(0xFF3F6FB5), 0);
    expect(paletteSlot(categoryColors[5].$1), 5);
    expect(paletteSlot(0xFF123456), isNull);
  });

  test('새 카테고리는 아직 쓰지 않은 색을 받는다', () {
    expect(nextCategoryColor([0xFF3F6FB5, categoryColors[1].$1]), categoryColors[2].$1);
    expect(nextCategoryColor([for (final c in categoryColors) c.$1]), categoryColors[0].$1);
  });

  test('아이콘이 없던 1.0.0 카테고리도 열리고, 고른 아이콘은 저장된다', () {
    final old = Category.fromJson({'id': 'c2', 'name': '공부', 'color': 0xFF7A5BB0});
    expect(old.icon, 'book');
    expect(Category.fromJson({'id': 'x', 'name': '기타', 'color': 0}).icon, 'star');
    old.icon = 'music';
    expect(Category.fromJson(old.toJson()).icon, 'music');
    for (final id in ['c1', 'c2', 'c3', 'c4']) {
      final c = Category.fromJson({'id': id, 'name': '', 'color': 0});
      expect(categoryIcons, contains(c.icon));
    }
  });
}
