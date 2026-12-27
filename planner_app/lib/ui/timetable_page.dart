import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../dates.dart';
import '../models.dart';
import '../store.dart';
import 'common.dart';
import 'task_detail_page.dart';

/// 하루에 배치된 시간표 칸.
class Slot {
  Slot(this.o, this.start, this.end);
  final Occurrence o;
  final int start, end; // 분
  int lane = 0, lanes = 1;
}

/// 그날의 시간표. 겹치는 칸은 나란히 놓이도록 lane을 배정한다.
List<Slot> slotsOn(AppStore store, DateTime day) {
  final slots = <Slot>[];
  for (final t in store.tasks) {
    final m = t.startMinute;
    if (m == null) continue;
    final o = store.occurrenceOn(t, day);
    if (o == null || day.isBefore(t.startDate)) continue;
    if (t.scope != Scope.daily && !t.ruleAt(day).weekdays.contains(day.weekday)) continue;
    slots.add(Slot(o, m, min(24 * 60, m + max(15, t.slotMinutes))));
  }
  slots.sort((a, b) => a.start.compareTo(b.start));
  var group = <Slot>[];
  var groupEnd = 0;
  void close() {
    final n = group.fold(0, (a, s) => max(a, s.lane + 1));
    for (final s in group) {
      s.lanes = n;
    }
    group = [];
  }

  for (final s in slots) {
    if (s.start >= groupEnd) close();
    while (group.any((g) => g.lane == s.lane && g.end > s.start)) {
      s.lane++;
    }
    group.add(s);
    groupEnd = max(groupEnd, s.end);
  }
  close();
  return slots;
}

class TimetablePage extends StatefulWidget {
  const TimetablePage({super.key});
  @override
  State<TimetablePage> createState() => _TimetablePageState();
}

class _TimetablePageState extends State<TimetablePage> {
  static const _hour = 52.0, _gutter = 40.0;
  int _week = 0;
  final _scroll = ScrollController(initialScrollOffset: _hour * 6.5);

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = watchStore(context);
    final scheme = Theme.of(context).colorScheme;
    final start = addDays(weekStart(store.today), _week * 7);
    final now = store.now;

    return Column(children: [
      Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        IconButton(
            tooltip: '이전 주',
            onPressed: () => setState(() => _week--),
            icon: const Icon(Icons.chevron_left)),
        Flexible(
          child: TextButton(
              onPressed: () => setState(() => _week = 0),
              child: Text('${shortDate(start)} ~ ${shortDate(addDays(start, 6))}')),
        ),
        IconButton(
            tooltip: '다음 주',
            onPressed: () => setState(() => _week++),
            icon: const Icon(Icons.chevron_right)),
      ]),
      Row(children: [
        const SizedBox(width: _gutter),
        for (var i = 0; i < 7; i++)
          Expanded(
            child: Text('${weekdayNames[i]}\n${addDays(start, i).day}',
                textAlign: TextAlign.center,
                style: addDays(start, i) == store.today
                    ? TextStyle(color: scheme.primary, fontWeight: FontWeight.bold)
                    : null),
          ),
      ]),
      const Divider(height: 8),
      Expanded(
        child: SingleChildScrollView(
          controller: _scroll,
          padding: const EdgeInsets.only(bottom: 80),
          child: SizedBox(
            height: _hour * 24,
            child: LayoutBuilder(builder: (context, box) {
              final w = (box.maxWidth - _gutter) / 7;
              return Stack(children: [
                for (var h = 0; h < 24; h++) ...[
                  Positioned(
                      top: h * _hour,
                      left: _gutter,
                      right: 0,
                      child: Divider(height: 1, color: scheme.outlineVariant)),
                  Positioned(
                      top: h * _hour + 2,
                      left: 4,
                      child: Text('$h시', style: Theme.of(context).textTheme.labelSmall)),
                ],
                for (var i = 0; i < 7; i++)
                  for (final s in slotsOn(store, addDays(start, i)))
                    Positioned(
                      left: _gutter + w * i + w / s.lanes * s.lane,
                      width: w / s.lanes,
                      top: s.start / 60 * _hour,
                      height: (s.end - s.start) / 60 * _hour,
                      child: _SlotBox(s),
                    ),
                if (_week == 0)
                  Positioned(
                    left: _gutter + w * (now.weekday - 1),
                    width: w,
                    top: (now.hour * 60 + now.minute) / 60 * _hour,
                    child: IgnorePointer(child: Container(height: 2, color: scheme.error)),
                  ),
              ]);
            }),
          ),
        ),
      ),
    ]);
  }
}

class _SlotBox extends StatelessWidget {
  const _SlotBox(this.slot);
  final Slot slot;
  @override
  Widget build(BuildContext context) {
    final store = watchStore(context);
    final t = slot.o.task;
    final done = store.statusOf(slot.o) == Status.done;
    final color = Color(store.categoryOf(t).color);
    return Padding(
      padding: const EdgeInsets.all(1),
      child: Material(
        color: done ? color.withValues(alpha: .45) : color,
        borderRadius: BorderRadius.circular(4),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => push(context, TaskDetailPage(task: t)),
          child: Padding(
            padding: const EdgeInsets.all(3),
            child: Text(done ? '✓ ${t.title}' : t.title,
                overflow: TextOverflow.fade,
                style: const TextStyle(color: Colors.white, fontSize: 11, height: 1.15)),
          ),
        ),
      ),
    );
  }
}
