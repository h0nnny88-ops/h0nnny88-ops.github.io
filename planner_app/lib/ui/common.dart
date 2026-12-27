import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../dates.dart';
import '../models.dart' hide Category;
import '../models.dart' as m;
import '../store.dart';
import 'task_detail_page.dart';
import 'timer_page.dart';

class StoreScope extends InheritedNotifier<AppStore> {
  const StoreScope({super.key, required AppStore store, required super.child})
      : super(notifier: store);
}

/// 변경될 때마다 다시 그린다 (build에서 사용).
AppStore watchStore(BuildContext c) =>
    c.dependOnInheritedWidgetOfExactType<StoreScope>()!.notifier!;

/// 한 번만 읽는다 (콜백, initState에서 사용).
AppStore readStore(BuildContext c) => c.getInheritedWidgetOfExactType<StoreScope>()!.notifier!;

Future<T?> push<T>(BuildContext c, Widget page) =>
    Navigator.of(c).push<T>(MaterialPageRoute(builder: (_) => page));

/// 타이머가 도는 동안만 매초 다시 그리는 위젯.
class Ticking extends StatefulWidget {
  const Ticking({super.key, required this.builder});
  final WidgetBuilder builder;
  @override
  State<Ticking> createState() => _TickingState();
}

class _TickingState extends State<Ticking> {
  late final Timer _t =
      Timer.periodic(const Duration(milliseconds: 500), (_) => setState(() {}));
  @override
  void initState() {
    super.initState();
    _t;
  }

  @override
  void dispose() {
    _t.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context);
}

Color statusColor(BuildContext c, Status s) => switch (s) {
      Status.done => const Color(0xFF3B8F5A),
      Status.failed => Theme.of(c).colorScheme.error,
      Status.pending => Theme.of(c).colorScheme.outline,
    };

IconData statusIcon(Status s) => switch (s) {
      Status.done => Icons.check_circle,
      Status.failed => Icons.cancel,
      Status.pending => Icons.radio_button_unchecked,
    };

class CategoryDot extends StatelessWidget {
  const CategoryDot(this.category, {super.key});
  final m.Category category;
  @override
  Widget build(BuildContext context) => Container(
      width: 10,
      height: 10,
      decoration: BoxDecoration(color: Color(category.color), shape: BoxShape.circle));
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key, this.trailing, this.leading});
  final String text;
  final Widget? trailing;
  final Widget? leading;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 6),
        child: Row(children: [
          if (leading != null) ...[leading!, const SizedBox(width: 8)],
          Expanded(child: Text(text, style: Theme.of(context).textTheme.titleMedium)),
          ?trailing,
        ]),
      );
}

class EmptyHint extends StatelessWidget {
  const EmptyHint(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(40),
          child: Text(text,
              textAlign: TextAlign.center,
              style: TextStyle(color: Theme.of(context).colorScheme.outline)),
        ),
      );
}

Future<bool> confirm(BuildContext context, String title, String body, String action) async =>
    await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('취소')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(action)),
        ],
      ),
    ) ??
    false;

/// 할 일을 시작하고 타이머 화면으로 이동.
Future<void> startAndOpen(BuildContext context, Occurrence o) async {
  final store = readStore(context);
  final r = store.running;
  if (r != null && (r.taskId != o.task.id || r.period != o.key)) {
    final other = store.taskById(r.taskId)?.title ?? '';
    if (!await confirm(context, '다른 할 일이 진행 중입니다',
        '"$other"의 시간을 저장하고 "${o.task.title}"을(를) 시작할까요?', '전환')) {
      return;
    }
  }
  if (r == null || r.taskId != o.task.id || r.period != o.key) await store.startTimer(o);
  if (context.mounted) await push(context, const TimerPage());
}

/// 한 주기를 보여 주는 목록 행: 완료 체크, 진행 막대, 시작 버튼.
class OccurrenceTile extends StatelessWidget {
  const OccurrenceTile(this.o, {super.key});
  final Occurrence o;

  @override
  Widget build(BuildContext context) {
    final store = watchStore(context);
    final t = o.task;
    final status = store.statusOf(o);
    final target = store.targetOf(o);
    final isRunning = store.running?.taskId == t.id && store.running?.period == o.key;

    Widget progress(BuildContext context) {
      final spent = store.spentIn(o);
      final parts = [
        if (t.startMinute != null) hm(t.startMinute!),
        if (target > Duration.zero)
          '${durationText(spent)} / ${durationText(target)}'
        else if (spent > Duration.zero)
          durationText(spent),
        if (t.scope == Scope.longTerm && o.end != null)
          'D-${o.end!.difference(store.today).inDays}',
        if (status == Status.failed) '실패',
      ];
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (parts.isNotEmpty) Text(parts.join('  ·  ')),
        if (target > Duration.zero)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: LinearProgressIndicator(
              value: (spent.inSeconds / target.inSeconds).clamp(0, 1),
              color: Color(store.categoryOf(t).color),
            ),
          ),
      ]);
    }

    return ListTile(
      onTap: () => push(context, TaskDetailPage(task: t)),
      leading: IconButton(
        tooltip: status == Status.done ? '완료 취소' : '완료',
        icon: Icon(statusIcon(status), color: statusColor(context, status)),
        onPressed: () => store.setDone(o, status != Status.done),
      ),
      title: Row(children: [
        CategoryDot(store.categoryOf(t)),
        const SizedBox(width: 8),
        Expanded(
          child: Text(t.title,
              style: status == Status.done
                  ? const TextStyle(decoration: TextDecoration.lineThrough)
                  : null),
        ),
      ]),
      subtitle: isRunning ? Ticking(builder: progress) : progress(context),
      trailing: IconButton.filledTonal(
        tooltip: isRunning ? '타이머 보기' : '시작',
        icon: Icon(isRunning ? Icons.timer : Icons.play_arrow),
        onPressed: () => startAndOpen(context, o),
      ),
    );
  }
}

const failReasons = ['시간 부족', '피로/컨디션', '우선순위 밀림', '계획이 무리함', '잊어버림', '외부 일정'];

/// 실패 이유와 메모를 입력하는 시트.
Future<void> openReview(BuildContext context, Occurrence o) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (_) => ReviewSheet(o),
    );

class ReviewSheet extends StatefulWidget {
  const ReviewSheet(this.o, {super.key});
  final Occurrence o;
  @override
  State<ReviewSheet> createState() => _ReviewSheetState();
}

class _ReviewSheetState extends State<ReviewSheet> {
  late final Record _r = readStore(context).recordOf(widget.o);
  late final _reason = TextEditingController(text: _r.reason);
  late final _memo = TextEditingController(text: _r.memo);

  @override
  void dispose() {
    _reason.dispose();
    _memo.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = watchStore(context);
    final o = widget.o;
    final s = store.statusOf(o);
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(o.task.title, style: Theme.of(context).textTheme.titleLarge),
          Text('${o.label}  ·  ${s.label}  ·  ${durationText(store.spentIn(o))} 투자',
              style: TextStyle(color: statusColor(context, s))),
          const SizedBox(height: 16),
          if (s == Status.failed) ...[
            Wrap(spacing: 8, children: [
              for (final f in failReasons)
                ActionChip(label: Text(f), onPressed: () => setState(() => _reason.text = f)),
            ]),
            const SizedBox(height: 8),
            TextField(
              controller: _reason,
              decoration:
                  const InputDecoration(labelText: '실패 이유', border: OutlineInputBorder()),
            ),
            const SizedBox(height: 12),
          ],
          TextField(
            controller: _memo,
            minLines: 2,
            maxLines: 5,
            decoration: InputDecoration(
                labelText: s == Status.failed ? '다음엔 어떻게 할까요? (선택)' : '메모 (선택)',
                border: const OutlineInputBorder()),
          ),
          const SizedBox(height: 16),
          Row(children: [
            TextButton(
              onPressed: () async {
                await store.setDone(o, s != Status.done);
                if (context.mounted) Navigator.pop(context);
              },
              child: Text(s == Status.done ? '달성 취소' : '달성으로 변경'),
            ),
            const Spacer(),
            FilledButton(
              onPressed: () async {
                await store.review(o, reason: _reason.text, memo: _memo.text);
                if (context.mounted) Navigator.pop(context);
              },
              child: const Text('저장'),
            ),
          ]),
        ],
      ),
    );
  }
}
