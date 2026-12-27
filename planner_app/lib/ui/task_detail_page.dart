import 'package:material_ui/material_ui.dart';

import '../dates.dart';
import '../models.dart';
import 'category_icon.dart';
import 'common.dart';
import 'goals_page.dart';
import 'review_page.dart';
import 'task_form.dart';
import 'theme.dart';

/// 할 일 하나의 보고서: 주간/월간/전체 달성률, 추이, 주기별 결과와 이유.
class TaskDetailPage extends StatelessWidget {
  const TaskDetailPage({super.key, required this.task});
  final Task task;

  @override
  Widget build(BuildContext context) {
    final store = watchStore(context);
    final t = task;
    final today = store.today;
    final current = store.occurrenceOn(t, today);
    final history = store.occurrences(t, t.startDate, today).reversed.toList();
    final repeating = t.repeat && t.scope != Scope.longTerm;

    final week = store.tally([t], weekStart(today), addDays(weekStart(today), 6));
    final month = store.tally([t], monthStart(today), monthEnd(today));
    final all = store.tally([t], t.startDate, addDays(today, 31));

    return Scaffold(
      appBar: AppBar(
        title: Text(t.title),
        actions: [
          if (t.archivedOn == null)
            IconButton(
              tooltip: '수정',
              icon: const Icon(Icons.edit_outlined),
              onPressed: () => push(context, TaskForm(task: t)),
            ),
          PopupMenuButton<String>(
            onSelected: (v) async {
              if (v == 'archive') {
                if (await confirm(
                  context,
                  '이 할 일을 종료할까요?',
                  '더 이상 목록에 나오지 않습니다. 지금까지의 기록은 리뷰에 남습니다.',
                  '종료',
                )) {
                  await store.archiveTask(t);
                }
              } else if (await confirm(
                context,
                '삭제할까요?',
                '투자시간과 리뷰 기록까지 모두 지워지며 되돌릴 수 없습니다.',
                '삭제',
              )) {
                if (context.mounted) Navigator.pop(context);
                await store.deleteTask(t);
              }
            },
            itemBuilder: (_) => [
              if (t.archivedOn == null)
                const PopupMenuItem(value: 'archive', child: Text('종료 (기록 유지)')),
              const PopupMenuItem(value: 'delete', child: Text('삭제')),
            ],
          ),
        ],
      ),
      body: ListView(
        padding: pageEnd(context),
        children: [
          ListTile(
            leading: CategoryIcon(store.categoryOf(t)),
            title: Text('${store.categoryOf(t).name}  ·  ${t.scope.label}'),
            subtitle: Text([scheduleText(t), if (t.note.isNotEmpty) t.note].join('\n')),
          ),
          if (current != null) ...[
            SectionTitle(switch (t.scope) {
              Scope.daily => '오늘',
              Scope.weekly => '이번 주',
              Scope.monthly => '이번 달',
              Scope.longTerm => '진행 상황',
            }),
            _CurrentCard(current),
          ],
          SectionTitle(repeating ? '달성률' : '투자시간'),
          Panel(
            padding: const EdgeInsets.fromLTRB(8, 16, 8, 16),
            child: Column(
              children: [
                if (repeating) ...[
                  Row(
                    children: [
                      Stat('이번 주', week.rateText),
                      Stat('이번 달', month.rateText),
                      Stat('전체 ${all.done}/${all.done + all.failed}', all.rateText),
                    ],
                  ),
                  const Divider(height: 24),
                ],
                Row(
                  children: [
                    Stat('이번 주', durationText(week.spent)),
                    Stat('이번 달', durationText(month.spent)),
                    Stat('전체', durationText(all.spent)),
                  ],
                ),
              ],
            ),
          ),
          if (repeating) ...[
            SectionTitle(t.scope == Scope.monthly ? '최근 6개월' : '최근 8주'),
            Panel(padding: const EdgeInsets.fromLTRB(8, 16, 8, 12), child: _Trend(t)),
          ],
          const SectionTitle('기록'),
          if (history.isEmpty) const EmptyHint('아직 기록이 없습니다.'),
          for (final o in history.take(100))
            ListTile(
              dense: true,
              leading: Icon(
                statusIcon(store.statusOf(o)),
                color: statusColor(context, store.statusOf(o)),
              ),
              title: Text(o.label),
              subtitle: Text(
                [
                  '${store.statusOf(o).label}  ·  ${durationText(store.loggedIn(o))}',
                  if (store.statusOf(o) == Status.failed)
                    '이유: ${store.recordOf(o).reason.isEmpty ? '미입력' : store.recordOf(o).reason}',
                  if (store.recordOf(o).memo.isNotEmpty) store.recordOf(o).memo,
                ].join('\n'),
              ),
              trailing: IconButton(
                tooltip: '시간 기록',
                icon: const Icon(Icons.more_time),
                onPressed: () => _openSessions(context, o),
              ),
              onTap: () => openReview(context, o),
            ),
        ],
      ),
    );
  }
}

class _CurrentCard extends StatelessWidget {
  const _CurrentCard(this.o);
  final Occurrence o;
  @override
  Widget build(BuildContext context) {
    final store = watchStore(context);
    final s = store.statusOf(o);
    return Column(
      children: [
        OccurrenceTile(o),
        if (s != Status.done)
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: () async {
                if (s == Status.failed) return store.giveUp(o, false);
                await store.giveUp(o, true);
                if (context.mounted) await openReview(context, o);
              },
              child: Text(s == Status.failed ? '실패 취소' : '이번은 실패로 처리'),
            ),
          ),
      ],
    );
  }
}

/// 구간별 달성률 막대.
class _Trend extends StatelessWidget {
  const _Trend(this.task);
  final Task task;
  @override
  Widget build(BuildContext context) {
    final store = watchStore(context);
    final today = store.today;
    final ranges = task.scope == Scope.monthly
        ? [
            for (var i = 5; i >= 0; i--)
              (DateTime(today.year, today.month - i), DateTime(today.year, today.month - i + 1, 0)),
          ]
        : [
            for (var i = 7; i >= 0; i--)
              (addDays(weekStart(today), -7 * i), addDays(weekStart(today), -7 * i + 6)),
          ];
    final k = Tone.of(context);
    final color = categoryColor(context, store.categoryOf(task));
    final text = Theme.of(context).textTheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        for (final (i, (from, to)) in ranges.indexed)
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  store.tally([task], from, to).rateText,
                  style: text.labelSmall?.copyWith(color: k.ink, fontFeatures: tabular),
                ),
                const SizedBox(height: 4),
                Container(
                  height: 88,
                  width: double.infinity,
                  alignment: Alignment.bottomCenter,
                  decoration: BoxDecoration(
                    border: Border(bottom: BorderSide(color: k.sub)),
                  ),
                  child: FractionallySizedBox(
                    heightFactor: store.tally([task], from, to).rate ?? 0,
                    child: Container(
                      width: 20,
                      decoration: BoxDecoration(
                        color: color,
                        borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  i == ranges.length - 1
                      ? (task.scope == Scope.monthly ? '이번 달' : '이번 주')
                      : task.scope == Scope.monthly
                      ? '${from.month}월'
                      : '${from.month}/${from.day}',
                  style: text.labelSmall,
                ),
              ],
            ),
          ),
      ],
    );
  }
}

Future<void> _openSessions(BuildContext context, Occurrence o) => showModalBottomSheet<void>(
  context: context,
  showDragHandle: true,
  isScrollControlled: true,
  useSafeArea: true,
  builder: (_) => _SessionsSheet(o),
);

class _SessionsSheet extends StatelessWidget {
  const _SessionsSheet(this.o);
  final Occurrence o;
  @override
  Widget build(BuildContext context) {
    final store = watchStore(context);
    final list = [
      for (final s in store.sessions)
        if (s.taskId == o.task.id && s.period == o.key) s,
    ];
    return SingleChildScrollView(
      padding: const EdgeInsets.only(bottom: 24),
      child: Column(
        children: [
          Text('${o.label} 시간 기록', style: Theme.of(context).textTheme.titleMedium),
          if (list.isEmpty) const EmptyHint('기록된 시간이 없습니다.'),
          for (final s in list)
            ListTile(
              dense: true,
              title: Text(durationText(Duration(seconds: s.seconds))),
              subtitle: Text(
                s.manual
                    ? '${shortDate(s.start)} 직접 입력'
                    : '${shortDate(s.start)} ${hm(s.start.hour * 60 + s.start.minute)} 시작',
              ),
              trailing: IconButton(
                tooltip: '기록 삭제',
                icon: const Icon(Icons.delete_outline),
                onPressed: () async {
                  if (await confirm(
                    context,
                    '시간 기록을 삭제할까요?',
                    '${durationText(Duration(seconds: s.seconds))}이 투자시간에서 빠집니다.',
                    '삭제',
                  )) {
                    await store.deleteSession(s);
                  }
                },
              ),
            ),
          const SizedBox(height: 8),
          const Text('타이머 없이 한 시간 추가'),
          Wrap(
            spacing: 8,
            children: [
              for (final m in [10, 30, 60])
                ActionChip(
                  label: Text('+${durationText(Duration(minutes: m))}'),
                  onPressed: () => store.addManualTime(o, m),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
