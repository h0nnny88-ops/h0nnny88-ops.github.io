import 'package:material_ui/material_ui.dart';

import '../dates.dart';
import '../models.dart';
import '../store.dart';
import 'common.dart';
import 'task_detail_page.dart';

/// 기간별 보고서: 카테고리 > 할 일 > 달성률/투자시간/실패 이유.
class ReviewPage extends StatefulWidget {
  const ReviewPage({super.key});
  @override
  State<ReviewPage> createState() => _ReviewPageState();
}

class _ReviewPageState extends State<ReviewPage> {
  bool _monthly = false;
  int _offset = 0;

  @override
  Widget build(BuildContext context) {
    final store = watchStore(context);
    final DateTime from, to;
    if (_monthly) {
      from = DateTime(store.today.year, store.today.month + _offset);
      to = monthEnd(from);
    } else {
      from = addDays(weekStart(store.today), _offset * 7);
      to = addDays(from, 6);
    }
    // 이 기간에 해당하는 할 일만.
    final tasks = [
      for (final t in store.tasks)
        if (store.occurrences(t, from, to).isNotEmpty ||
            store.spentBetween(t, from, to) > Duration.zero)
          t
    ];
    final total = store.tally(tasks, from, to);
    final missing = store.unreviewedFailures();

    return ListView(padding: const EdgeInsets.only(bottom: 32), children: [
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: SegmentedButton<bool>(
          segments: const [
            ButtonSegment(value: false, label: Text('주간')),
            ButtonSegment(value: true, label: Text('월간')),
          ],
          selected: {_monthly},
          showSelectedIcon: false,
          onSelectionChanged: (v) => setState(() {
            _monthly = v.first;
            _offset = 0;
          }),
        ),
      ),
      Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        IconButton(
            tooltip: '이전',
            onPressed: () => setState(() => _offset--),
            icon: const Icon(Icons.chevron_left)),
        Flexible(
          child: Text(_monthly
              ? '${from.year}년 ${from.month}월'
              : '${shortDate(from)} ~ ${shortDate(to)}'),
        ),
        IconButton(
            tooltip: '다음',
            onPressed: _offset < 0 ? () => setState(() => _offset++) : null,
            icon: const Icon(Icons.chevron_right)),
      ]),
      Card(
        margin: const EdgeInsets.symmetric(horizontal: 16),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(children: [
            Stat('달성률', total.rateText),
            Stat('달성', '${total.done}'),
            Stat('실패', '${total.failed}'),
            Stat('투자시간', durationText(total.spent)),
          ]),
        ),
      ),
      if (missing.isNotEmpty) ...[
        SectionTitle('실패 이유를 적어 주세요 (${missing.length})'),
        for (final o in missing.take(3)) FailureTile(o),
        if (missing.length > 3)
          TextButton(
              onPressed: () => push(context, const MissingReasonsPage()),
              child: Text('${missing.length}건 모두 보기')),
      ],
      if (tasks.isEmpty) const EmptyHint('이 기간의 기록이 없습니다.'),
      for (final c in [...store.categories, null])
        ...() {
          final inCat = tasks
              .where((t) => c == null
                  ? !store.categories.any((x) => x.id == t.categoryId)
                  : t.categoryId == c.id)
              .toList();
          if (inCat.isEmpty) return <Widget>[];
          final ct = store.tally(inCat, from, to);
          return [
            SectionTitle(c?.name ?? '미분류',
                leading: c == null ? null : CategoryDot(c),
                trailing: Text('${ct.rateText}  ·  ${durationText(ct.spent)}')),
            for (final t in inCat) _TaskReport(t, from, to),
          ];
        }(),
    ]);
  }
}

class Stat extends StatelessWidget {
  const Stat(this.label, this.value, {super.key});
  final String label, value;
  @override
  Widget build(BuildContext context) => Expanded(
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: FittedBox(
                child: Text(value, style: Theme.of(context).textTheme.titleMedium)),
          ),
          Text(label, style: Theme.of(context).textTheme.labelMedium),
        ]),
      );
}

class _TaskReport extends StatelessWidget {
  const _TaskReport(this.task, this.from, this.to);
  final Task task;
  final DateTime from, to;

  @override
  Widget build(BuildContext context) {
    final store = watchStore(context);
    final all = store.occurrences(task, from, to);
    final tally = store.tally([task], from, to);
    final failures = [
      for (final o in all)
        if (store.statusOf(o) == Status.failed && store.countsIn(o, from, to)) o
    ];
    final single = all.length == 1 ? store.statusOf(all.first) : null;
    final headline = single != null
        ? single.label
        : '${tally.rateText} (${tally.done}/${tally.done + tally.failed})';
    // 주기가 하나뿐이면 그 주기의 목표 시간과 비교해서 보여 준다.
    final target = all.length == 1 ? store.targetOf(all.first) : Duration.zero;
    final time = target > Duration.zero
        ? '${durationText(store.loggedIn(all.first))} / ${durationText(target)}'
        : durationText(tally.spent);

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      ListTile(
        dense: true,
        title: Text(task.title, style: Theme.of(context).textTheme.bodyLarge),
        subtitle: Text([
          task.scope.label,
          time,
          if (all.length > 1 && tally.pending > 0) '남은 횟수 ${tally.pending}',
        ].join('  ·  ')),
        trailing: Text(headline,
            style: TextStyle(
                fontWeight: FontWeight.bold,
                color: statusColor(
                    context,
                    single ??
                        (tally.rate == null
                            ? Status.pending
                            : tally.failed == 0
                                ? Status.done
                                : tally.rate! < .5
                                    ? Status.failed
                                    : Status.pending)))),
        onTap: () => push(context, TaskDetailPage(task: task)),
      ),
      for (final o in failures)
        InkWell(
          onTap: () => openReview(context, o),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(32, 6, 16, 6),
            child: Text(
              '✕ ${o.label}  ${store.recordOf(o).reason.isEmpty ? '이유 입력하기' : store.recordOf(o).reason}',
              style: TextStyle(color: Theme.of(context).colorScheme.error, fontSize: 13),
            ),
          ),
        ),
    ]);
  }
}

class FailureTile extends StatelessWidget {
  const FailureTile(this.o, {super.key});
  final Occurrence o;
  @override
  Widget build(BuildContext context) => ListTile(
        dense: true,
        leading: Icon(statusIcon(Status.failed), color: statusColor(context, Status.failed)),
        title: Text(o.task.title),
        subtitle: Text(o.label),
        trailing: const Icon(Icons.edit_note),
        onTap: () => openReview(context, o),
      );
}

class MissingReasonsPage extends StatelessWidget {
  const MissingReasonsPage({super.key});
  @override
  Widget build(BuildContext context) {
    final AppStore store = watchStore(context);
    final list = store.unreviewedFailures();
    return Scaffold(
      appBar: AppBar(title: const Text('실패 이유 입력')),
      body: list.isEmpty
          ? const EmptyHint('모두 입력했습니다.')
          : ListView(children: [for (final o in list) FailureTile(o)]),
    );
  }
}
