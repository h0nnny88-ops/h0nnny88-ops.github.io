import 'package:material_ui/material_ui.dart';

import '../dates.dart';
import '../models.dart' hide Category;
import 'category_editor.dart';
import 'category_icon.dart';
import 'common.dart';
import 'theme.dart';

class TaskForm extends StatefulWidget {
  const TaskForm({super.key, this.task});
  final Task? task;
  @override
  State<TaskForm> createState() => _TaskFormState();
}

class _TaskFormState extends State<TaskForm> {
  late final _old = widget.task;
  late final _title = TextEditingController(text: _old?.title);
  late final _note = TextEditingController(text: _old?.note);
  late final _hours = TextEditingController(text: _initial((m) => m ~/ 60));
  late final _minutes = TextEditingController(text: _initial((m) => m % 60));

  late Scope _scope = _old?.scope ?? Scope.daily;
  late bool _repeat = _old?.repeat ?? true;
  late Set<int> _weekdays = {...?_old?.currentRule.weekdays};
  late DateTime _start = _old?.startDate ?? readStore(context).today;
  late DateTime? _end = _old?.endDate;
  late int? _startMinute = _old?.startMinute;
  late int _slot = _old?.slotMinutes ?? 60;
  late bool _remind = _old?.remind ?? true;
  late String? _category = _old?.categoryId;
  String? _error;

  String _initial(int Function(int) f) {
    final m = _old?.currentRule.targetMinutes ?? 0;
    return m == 0 || f(m) == 0 ? '' : '${f(m)}';
  }

  @override
  void initState() {
    super.initState();
    if (_old == null) _weekdays = {1, 2, 3, 4, 5, 6, 7};
  }

  @override
  void dispose() {
    for (final c in [_title, _note, _hours, _minutes]) {
      c.dispose();
    }
    super.dispose();
  }

  bool get _oneOffDaily => _scope == Scope.daily && !_repeat;

  Future<DateTime?> _pickDate(DateTime initial, {DateTime? first}) => showDatePicker(
    context: context,
    initialDate: first != null && initial.isBefore(first) ? first : initial,
    firstDate: first ?? DateTime(2020),
    lastDate: DateTime(2100),
  );

  Future<void> _save() async {
    final store = readStore(context);
    final title = _title.text.trim();
    final target = (int.tryParse(_hours.text) ?? 0) * 60 + (int.tryParse(_minutes.text) ?? 0);
    final needsDays = !_oneOffDaily && (_scope == Scope.daily || _startMinute != null);
    final error = title.isEmpty
        ? '할 일 이름을 입력하세요.'
        : needsDays && _weekdays.isEmpty
        ? '요일을 하나 이상 선택하세요.'
        : _end != null && _end!.isBefore(_start)
        ? '종료일이 시작일보다 빠릅니다.'
        : null;
    if (error != null) return setState(() => _error = error);

    final category = _category ?? store.categories.firstOrNull?.id ?? '';
    final end = _repeat || _scope == Scope.longTerm ? _end : null;
    final old = _old;
    if (old == null) {
      await store.addTask(
        Task(
          id: store.newId(),
          title: title,
          categoryId: category,
          scope: _scope,
          startDate: _start,
          repeat: _repeat && _scope != Scope.longTerm,
          endDate: end,
          startMinute: _startMinute,
          slotMinutes: _slot,
          remind: _remind,
          note: _note.text.trim(),
          rules: [Rule(from: _start, weekdays: _weekdays, targetMinutes: target)],
        ),
      );
    } else {
      old
        ..title = title
        ..categoryId = category
        ..endDate = end
        ..startMinute = _startMinute
        ..slotMinutes = _slot
        ..remind = _remind
        ..note = _note.text.trim();
      await store.updateRule(old, _weekdays, target);
      if (_start != old.startDate) await store.moveTask(old, _start);
    }
    if (!mounted) return;
    // 알림이 필요한 할 일인데 권한이 없으면 이때 요청한다.
    if (!await store.device.hasNotificationAccess()) {
      await store.device.requestNotificationAccess();
    }
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final store = watchStore(context);
    final editing = _old != null;
    final categoryId = store.categories.any((c) => c.id == _category)
        ? _category
        : store.categories.firstOrNull?.id;
    const gap = SizedBox(height: 20);

    Widget label(String s) => Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(s, style: Theme.of(context).textTheme.titleSmall),
    );

    return Scaffold(
      appBar: AppBar(
        title: Text(editing ? '할 일 수정' : '할 일 추가'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: FilledButton(onPressed: _save, child: const Text('저장')),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16) + pageEnd(context, 0),
        children: [
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ),
          TextField(
            controller: _title,
            autofocus: !editing,
            decoration: const InputDecoration(labelText: '할 일', border: OutlineInputBorder()),
          ),
          gap,
          label('카테고리'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final c in store.categories)
                ChoiceChip(
                  avatar: CategoryIcon(c),
                  label: Text(c.name),
                  selected: c.id == categoryId,
                  showCheckmark: false,
                  onSelected: (_) => setState(() => _category = c.id),
                ),
              ActionChip(
                avatar: const Icon(Icons.add, size: 18),
                label: const Text('추가'),
                onPressed: () async {
                  final id = await openCategoryEditor(context);
                  if (id != null) setState(() => _category = id);
                },
              ),
            ],
          ),
          gap,
          label('목표 단위'),
          // 기록의 주기가 달라지므로 만든 뒤에는 바꿀 수 없다.
          SegmentedButton<Scope>(
            segments: [for (final s in Scope.values) ButtonSegment(value: s, label: Text(s.label))],
            selected: {_scope},
            showSelectedIcon: false,
            onSelectionChanged: editing ? null : (v) => setState(() => _scope = v.first),
          ),
          if (_scope != Scope.longTerm)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(switch (_scope) {
                Scope.weekly => '매주 반복',
                Scope.monthly => '매월 반복',
                _ => '반복',
              }),
              value: _repeat,
              onChanged: editing ? null : (v) => setState(() => _repeat = v),
            ),
          gap,
          label(switch (_scope) {
            Scope.daily => '하루 투자시간 목표',
            Scope.weekly => '한 주 투자시간 목표',
            Scope.monthly => '한 달 투자시간 목표',
            Scope.longTerm => '총 투자시간 목표',
          }),
          Row(
            children: [
              Expanded(child: _number(_hours, '시간')),
              const SizedBox(width: 12),
              Expanded(child: _number(_minutes, '분')),
            ],
          ),
          const SizedBox(height: 4),
          Text('비워 두면 시간 목표 없이 체크로 완료합니다.', style: Theme.of(context).textTheme.bodySmall),
          gap,
          label('시간표'),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.schedule),
            title: Text(_startMinute == null ? '시작 시각 없음' : '${hm(_startMinute!)} 시작'),
            trailing: _startMinute == null
                ? null
                : IconButton(
                    tooltip: '시각 지우기',
                    icon: const Icon(Icons.close),
                    onPressed: () => setState(() => _startMinute = null),
                  ),
            onTap: () async {
              final m = _startMinute ?? 9 * 60;
              final t = await showTimePicker(
                context: context,
                initialTime: TimeOfDay(hour: m ~/ 60, minute: m % 60),
              );
              if (t != null) setState(() => _startMinute = t.hour * 60 + t.minute);
            },
          ),
          if (!_oneOffDaily && (_scope == Scope.daily || _startMinute != null))
            Row(
              children: [
                for (var w = 1; w <= 7; w++)
                  Expanded(
                    child: _DayToggle(
                      weekday: w,
                      selected: _weekdays.contains(w),
                      onTap: () => setState(
                        () => _weekdays.contains(w) ? _weekdays.remove(w) : _weekdays.add(w),
                      ),
                    ),
                  ),
              ],
            ),
          if (_startMinute != null) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                const Expanded(child: Text('시간표에 표시할 길이')),
                DropdownButton<int>(
                  value: _slot,
                  items: [
                    for (final m in {15, 30, 45, 60, 90, 120, 180, 240, _slot}.toList()..sort())
                      DropdownMenuItem(
                        value: m,
                        child: Text(durationText(Duration(minutes: m))),
                      ),
                  ],
                  onChanged: (v) => setState(() => _slot = v!),
                ),
              ],
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('시작 시각에 알림'),
              value: _remind,
              onChanged: (v) => setState(() => _remind = v),
            ),
          ],
          gap,
          if (!editing || !_repeat)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.event),
              title: Text(
                _repeat || _scope == Scope.longTerm
                    ? '시작일 ${shortDate(_start)}'
                    : '날짜 ${shortDate(_start)}',
              ),
              onTap: () async {
                final d = await _pickDate(_start);
                if (d != null) setState(() => _start = dayOf(d));
              },
            ),
          if (_repeat || _scope == Scope.longTerm)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.event_busy),
              title: Text(
                '${_scope == Scope.longTerm ? '마감일' : '종료일'} ${_end == null ? '없음' : shortDate(_end!)}',
              ),
              trailing: _end == null
                  ? null
                  : IconButton(
                      tooltip: '날짜 지우기',
                      icon: const Icon(Icons.close),
                      onPressed: () => setState(() => _end = null),
                    ),
              onTap: () async {
                final d = await _pickDate(_end ?? _start, first: _start);
                if (d != null) setState(() => _end = dayOf(d));
              },
            ),
          const SizedBox(height: 8),
          TextField(
            controller: _note,
            minLines: 2,
            maxLines: 5,
            decoration: const InputDecoration(labelText: '메모 (선택)', border: OutlineInputBorder()),
          ),
          const SizedBox(height: 40),
        ],
      ),
    );
  }

  Widget _number(TextEditingController c, String suffix) => TextField(
    controller: c,
    keyboardType: TextInputType.number,
    decoration: InputDecoration(
      labelText: suffix,
      hintText: '0',
      floatingLabelBehavior: FloatingLabelBehavior.always,
      border: const OutlineInputBorder(),
    ),
  );
}

class _DayToggle extends StatelessWidget {
  const _DayToggle({required this.weekday, required this.selected, required this.onTap});
  final int weekday;
  final bool selected;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final k = Tone.of(context);
    return Semantics(
      button: true,
      selected: selected,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2),
        child: Material(
          color: selected ? k.ink : k.card,
          borderRadius: BorderRadius.circular(10),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: SizedBox(
              height: 48,
              child: Center(
                child: Text(
                  weekdayName(weekday),
                  style: TextStyle(fontWeight: FontWeight.w600, color: selected ? k.card : k.sub),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
