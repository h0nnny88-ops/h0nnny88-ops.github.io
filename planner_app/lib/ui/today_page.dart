import 'package:material_ui/material_ui.dart';

import '../dates.dart';
import '../models.dart';
import 'common.dart';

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
        s: [
          for (final t in store.tasks.where((t) => t.scope == s)) ?store.occurrenceOn(t, day)
        ]..sort((a, b) => (a.task.startMinute ?? 9999).compareTo(b.task.startMinute ?? 9999))
    };
    final daily = byScope[Scope.daily]!;
    final done = daily.where((o) => store.statusOf(o) == Status.done).length;

    return ListView(padding: const EdgeInsets.only(bottom: 96), children: [
      Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        IconButton(
            tooltip: '이전 날',
            onPressed: () => setState(() => _offset--),
            icon: const Icon(Icons.chevron_left)),
        Flexible(
          child: TextButton(
            onPressed: () => setState(() => _offset = 0),
            child: Text(_offset == 0 ? '오늘 ${shortDate(day)}' : shortDate(day),
                style: Theme.of(context).textTheme.titleLarge),
          ),
        ),
        IconButton(
            tooltip: '다음 날',
            onPressed: () => setState(() => _offset++),
            icon: const Icon(Icons.chevron_right)),
      ]),
      if (byScope.values.every((l) => l.isEmpty))
        const EmptyHint('할 일이 없습니다.\n+ 버튼으로 추가하세요.'),
      for (final s in Scope.values)
        if (byScope[s]!.isNotEmpty) ...[
          SectionTitle(
            switch (s) {
              Scope.daily => '일일',
              Scope.weekly => '이 주의 목표',
              Scope.monthly => '이 달의 목표',
              Scope.longTerm => '장기 목표',
            },
            trailing: s == Scope.daily ? Text('$done / ${daily.length} 완료') : null,
          ),
          for (final o in byScope[s]!) OccurrenceTile(o),
        ],
    ]);
  }
}
