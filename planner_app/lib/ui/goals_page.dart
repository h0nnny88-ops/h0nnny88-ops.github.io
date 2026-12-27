import 'package:material_ui/material_ui.dart';

import '../dates.dart';
import '../models.dart';
import 'category_icon.dart';
import 'common.dart';
import 'task_detail_page.dart';

String scheduleText(Task t) {
  final r = t.currentRule;
  final days = r.weekdays.length == 7
      ? '매일'
      : (r.weekdays.toList()..sort()).map(weekdayName).join('·');
  return [
    switch (t.scope) {
      Scope.daily => t.repeat ? days : shortDate(t.startDate),
      Scope.weekly => t.repeat ? '매주' : '${shortDate(weekStart(t.startDate))} 주',
      Scope.monthly => t.repeat ? '매월' : '${t.startDate.month}월',
      Scope.longTerm => t.endDate == null ? '마감 없음' : '${shortDate(t.endDate!)}까지',
    },
    if (t.startMinute != null)
      '${t.scope != Scope.daily && days.isNotEmpty ? '$days ' : ''}${hm(t.startMinute!)}',
    if (r.targetMinutes > 0) '목표 ${durationText(Duration(minutes: r.targetMinutes))}',
  ].join('  ·  ');
}

/// 일일/주간/월간/장기 목표를 모아 보는 화면.
class GoalsPage extends StatefulWidget {
  const GoalsPage({super.key});
  @override
  State<GoalsPage> createState() => _GoalsPageState();
}

class _GoalsPageState extends State<GoalsPage> {
  Scope _scope = Scope.daily;
  bool _archived = false;

  @override
  Widget build(BuildContext context) {
    final store = watchStore(context);
    final list = [
      for (final t in store.tasks)
        if (t.scope == _scope && (t.archivedOn != null) == _archived) t,
    ];
    return ListView(
      padding: const EdgeInsets.only(bottom: 96),
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: SegmentedButton<Scope>(
            segments: [for (final s in Scope.values) ButtonSegment(value: s, label: Text(s.label))],
            selected: {_scope},
            showSelectedIcon: false,
            onSelectionChanged: (v) => setState(() => _scope = v.first),
          ),
        ),
        Align(
          alignment: Alignment.centerRight,
          child: Padding(
            padding: const EdgeInsets.only(right: 16, top: 8),
            child: FilterChip(
              label: const Text('종료한 항목'),
              selected: _archived,
              onSelected: (v) => setState(() => _archived = v),
            ),
          ),
        ),
        if (list.isEmpty) EmptyHint(_archived ? '종료한 항목이 없습니다.' : '${_scope.label} 목표가 없습니다.'),
        for (final c in [...store.categories, null])
          ...() {
            final inCat = list
                .where(
                  (t) => c == null
                      ? !store.categories.any((x) => x.id == t.categoryId)
                      : t.categoryId == c.id,
                )
                .toList();
            return [
              if (inCat.isNotEmpty)
                SectionTitle(c?.name ?? '미분류', leading: c == null ? null : CategoryIcon(c)),
              if (inCat.isNotEmpty)
                Panel(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      for (final t in inCat)
                        ListTile(
                          title: Text(t.title),
                          subtitle: Text(
                            scheduleText(t),
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => push(context, TaskDetailPage(task: t)),
                        ),
                    ],
                  ),
                ),
            ];
          }(),
      ],
    );
  }
}
