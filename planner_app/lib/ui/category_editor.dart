import 'package:material_ui/material_ui.dart';

import '../models.dart' as m;
import '../palette.dart';
import 'category_icon.dart';
import 'common.dart';
import 'theme.dart';

/// 카테고리 추가/수정 시트. 새로 만들면 그 id를 돌려준다.
Future<String?> openCategoryEditor(BuildContext context, [m.Category? category]) =>
    showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (_) => CategoryEditor(category: category),
    );

class CategoryEditor extends StatefulWidget {
  const CategoryEditor({super.key, this.category});
  final m.Category? category;
  @override
  State<CategoryEditor> createState() => _CategoryEditorState();
}

class _CategoryEditorState extends State<CategoryEditor> {
  late final _old = widget.category;
  late final _name = TextEditingController(text: _old?.name);
  late String _icon = _old?.icon ?? 'star';
  late int _color =
      _old?.color ?? nextCategoryColor(readStore(context).categories.map((c) => c.color));
  bool _missingName = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    if (name.isEmpty) return setState(() => _missingName = true);
    final store = readStore(context);
    final old = _old;
    String? id;
    if (old == null) {
      id = await store.addCategory(name, _color, _icon);
    } else {
      old
        ..name = name
        ..color = _color
        ..icon = _icon;
      await store.saveCategories();
    }
    if (mounted) Navigator.pop(context, id);
  }

  @override
  Widget build(BuildContext context) {
    final k = Tone.of(context);
    final text = Theme.of(context).textTheme;
    final preview = m.Category(id: '', name: '', color: _color, icon: _icon);
    final color = categoryColor(context, preview);

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              CategoryIcon(preview, size: 40),
              const SizedBox(width: 12),
              Expanded(
                child: TextField(
                  controller: _name,
                  autofocus: _old == null,
                  decoration: InputDecoration(
                    labelText: '카테고리 이름',
                    errorText: _missingName ? '이름을 입력하세요.' : null,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          Text('아이콘', style: text.titleSmall),
          const SizedBox(height: 8),
          GridView.extent(
            maxCrossAxisExtent: 56,
            mainAxisSpacing: 6,
            crossAxisSpacing: 6,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            children: [
              for (final MapEntry(:key, value: (icon, label)) in categoryIcons.entries)
                Semantics(
                  button: true,
                  selected: key == _icon,
                  label: label,
                  child: Material(
                    color: key == _icon ? color : k.bg,
                    borderRadius: BorderRadius.circular(12),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () => setState(() => _icon = key),
                      child: Icon(icon, size: 22, color: key == _icon ? onCategory(color) : k.sub),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 20),
          Text('색', style: text.titleSmall),
          const SizedBox(height: 8),
          Row(
            children: [
              for (final (i, (light, _)) in categoryColors.indexed)
                Expanded(
                  child: Semantics(
                    button: true,
                    selected: paletteSlot(_color) == i,
                    label: '색 ${i + 1}',
                    child: InkWell(
                      onTap: () => setState(() => _color = light),
                      customBorder: const CircleBorder(),
                      child: Container(
                        height: 48,
                        alignment: Alignment.center,
                        child: _Swatch(light, selected: paletteSlot(_color) == i),
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 20),
          FilledButton(onPressed: _save, child: Text(_old == null ? '추가' : '저장')),
        ],
      ),
    );
  }
}

class _Swatch extends StatelessWidget {
  const _Swatch(this.color, {required this.selected});
  final int color;
  final bool selected;
  @override
  Widget build(BuildContext context) {
    final c = categoryColor(context, m.Category(id: '', name: '', color: color));
    return Container(
      width: 30,
      height: 30,
      decoration: BoxDecoration(shape: BoxShape.circle, color: c),
      child: selected ? Icon(Icons.check, size: 18, color: onCategory(c)) : null,
    );
  }
}
