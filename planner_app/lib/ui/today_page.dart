import 'package:material_ui/material_ui.dart';

import '../dates.dart';
import '../models.dart';
import 'common.dart';
import 'theme.dart';

class TodayPage extends StatefulWidget {
  const TodayPage({super.key});
  @override
  State<TodayPage> createState() => _TodayPageState();
}

class _TodayPageState extends State<TodayPage> {
  int _offset = 0; // 오늘 기준 며칠 뒤/앞

  @override
  Widget build(BuildContext context) {
    final store = watchStore(context);
    final day = addDays(store.today, _offset);
    final byScope = {
      for (final s in Scope.values)
        s: [for (final t in store.tasks.where((t) => t.scope == s)) ?store.occurrenceOn(t, day)]
          ..sort((a, b) => (a.task.startMinute ?? 9999).compareTo(b.task.startMinute ?? 9999)),
    };
    final daily = byScope[Scope.daily]!;
    final done = daily.where((o) => store.statusOf(o) == Status.done).length;

    final all = byScope.values.expand((l) => l);
    final spent = store.tasks.fold(Duration.zero, (a, t) => a + store.spentBetween(t, day, day));

    return ListView(
      padding: const EdgeInsets.only(bottom: 96),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 8, 8),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  '${day.month}월 ${day.day}일 ${weekdayName(day.weekday)}요일',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              if (_offset != 0)
                TextButton(onPressed: () => setState(() => _offset = 0), child: const Text('오늘로')),
              IconButton(
                tooltip: '이전 주',
                onPressed: () => setState(() => _offset -= 7),
                icon: const Icon(Icons.chevron_left),
              ),
              IconButton(
                tooltip: '다음 주',
                onPressed: () => setState(() => _offset += 7),
                icon: const Icon(Icons.chevron_right),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            children: [
              for (var i = 0; i < 7; i++)
                Expanded(
                  child: _DayCell(
                    day: addDays(weekStart(day), i),
                    selected: i == day.weekday - 1,
                    onTap: () => setState(() => _offset += i - (day.weekday - 1)),
                  ),
                ),
            ],
          ),
        ),
        if (all.isNotEmpty) ...[
          const SizedBox(height: 16),
          Panel(
            padding: const EdgeInsets.all(20),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('투자한 시간', style: Theme.of(context).textTheme.labelMedium),
                      const SizedBox(height: 4),
                      Text(durationText(spent), style: Theme.of(context).textTheme.displaySmall),
                    ],
                  ),
                ),
                if (daily.isNotEmpty)
                  Text(
                    '$done / ${daily.length} 완료',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
              ],
            ),
          ),
        ],
        if (byScope.values.every((l) => l.isEmpty)) const EmptyHint('할 일이 없습니다.\n+ 버튼으로 추가하세요.'),
        for (final s in Scope.values)
          if (byScope[s]!.isNotEmpty) ...[
            SectionTitle(switch (s) {
              Scope.daily => '일일',
              Scope.weekly => '이 주의 목표',
              Scope.monthly => '이 달의 목표',
              Scope.longTerm => '장기 목표',
            }),
            for (final o in byScope[s]!) OccurrenceTile(o),
          ],
      ],
    );
  }
}

/// 주간 띠의 하루. 고리는 그날 일일 할 일의 완료 비율.
class _DayCell extends StatelessWidget {
  const _DayCell({required this.day, required this.selected, required this.onTap});
  final DateTime day;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final store = watchStore(context);
    final k = Tone.of(context);
    final list = [
      for (final t in store.tasks.where((t) => t.scope == Scope.daily)) ?store.occurrenceOn(t, day),
    ];
    final done = list.where((o) => store.statusOf(o) == Status.done).length;
    final isToday = day == store.today;
    return Semantics(
      button: true,
      selected: selected,
      label: '${shortDate(day)}, ${list.length}개 중 $done개 완료',
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(
            children: [
              Text(
                isToday ? '오늘' : weekdayName(day.weekday),
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: isToday ? k.ink : k.sub,
                  fontWeight: isToday ? FontWeight.w700 : null,
                ),
              ),
              const SizedBox(height: 6),
              SizedBox.square(
                dimension: 38,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    CircularProgressIndicator(
                      value: list.isEmpty ? 0 : done / list.length,
                      strokeWidth: 3,
                      strokeCap: StrokeCap.round,
                      color: k.done,
                      backgroundColor: k.line,
                    ),
                    Container(
                      margin: const EdgeInsets.all(5),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: selected ? k.ink : null,
                      ),
                      child: Text(
                        '${day.day}',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: selected ? k.card : k.ink,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
