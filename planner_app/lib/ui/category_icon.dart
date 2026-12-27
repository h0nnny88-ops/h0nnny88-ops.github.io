import 'package:material_ui/material_ui.dart';

import '../models.dart' as m;
import 'theme.dart';

/// 카테고리에 고를 수 있는 아이콘. 키가 저장되므로 이름을 바꾸지 말 것.
const categoryIcons = <String, (IconData, String)>{
  'work': (Icons.work, '업무'),
  'book': (Icons.menu_book, '책'),
  'fitness': (Icons.fitness_center, '운동'),
  'home': (Icons.home, '집'),
  'school': (Icons.school, '학교'),
  'edit': (Icons.edit, '글쓰기'),
  'code': (Icons.code, '개발'),
  'language': (Icons.translate, '언어'),
  'science': (Icons.science, '과학'),
  'calculate': (Icons.calculate, '계산'),
  'run': (Icons.directions_run, '달리기'),
  'bike': (Icons.directions_bike, '자전거'),
  'heart': (Icons.favorite, '하트'),
  'medical': (Icons.medication, '약'),
  'sleep': (Icons.bedtime, '수면'),
  'meditate': (Icons.self_improvement, '명상'),
  'food': (Icons.restaurant, '식사'),
  'coffee': (Icons.local_cafe, '커피'),
  'shopping': (Icons.shopping_cart, '장보기'),
  'cleaning': (Icons.cleaning_services, '청소'),
  'money': (Icons.savings, '저축'),
  'people': (Icons.group, '사람'),
  'pet': (Icons.pets, '반려동물'),
  'plant': (Icons.local_florist, '식물'),
  'music': (Icons.music_note, '음악'),
  'art': (Icons.palette, '그림'),
  'camera': (Icons.photo_camera, '사진'),
  'game': (Icons.sports_esports, '게임'),
  'travel': (Icons.flight, '여행'),
  'star': (Icons.star, '별'),
};

/// 카테고리 색 바탕의 작은 아이콘.
class CategoryIcon extends StatelessWidget {
  const CategoryIcon(this.category, {super.key, this.size = 20});
  final m.Category category;
  final double size;

  @override
  Widget build(BuildContext context) {
    final color = categoryColor(context, category);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(size * .3)),
      child: Icon(
        categoryIcons[category.icon]?.$1 ?? Icons.label,
        size: size * .65,
        color: onCategory(color),
      ),
    );
  }
}

/// 카테고리 색 위에 올릴 아이콘 색. 밝은 색 위에서는 잉크색을 쓴다.
Color onCategory(Color c) =>
    c.computeLuminance() > .3 ? const Color(0xFF17202C) : const Color(0xFFFFFFFF);
