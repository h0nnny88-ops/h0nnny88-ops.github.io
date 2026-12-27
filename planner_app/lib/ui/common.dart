import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../dates.dart';
import '../models.dart';
import '../store.dart';
import 'category_icon.dart';
import 'task_detail_page.dart';
import 'theme.dart';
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
  late final Timer _t = Timer.periodic(const Duration(milliseconds: 500), (_) => setState(() {}));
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
  Status.done => Tone.of(c).done,
  Status.failed => Tone.of(c).failed,
  Status.pending => Tone.of(c).sub,
};

IconData statusIcon(Status s) => switch (s) {
  Status.done => Icons.check_circle,
  Status.failed => Icons.cancel,
  Status.pending => Icons.radio_button_unchecked,
};

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key, this.trailing, this.leading});
  final String text;
  final Widget? trailing;
  final Widget? leading;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 24, 20, 8),
    child: Row(
      children: [
        if (leading != null) ...[leading!, const SizedBox(width: 8)],
        Expanded(child: Text(text, style: Theme.of(context).textTheme.titleMedium)),
        if (trailing != null)
          DefaultTextStyle.merge(
            style: TextStyle(color: Tone.of(context).sub, fontFeatures: tabular),
            child: trailing!,
          ),
      ],
    ),
  );
}

/// 흰 카드. 화면의 모든 묶음이 같은 모양을 쓴다.
class Panel extends StatelessWidget {
  const Panel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.color,
  });
  final Widget child;
  final EdgeInsets padding;
  final Color? color;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
    child: Material(
      color: color ?? Tone.of(context).card,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: Padding(padding: padding, child: child),
    ),
  );
}

/// 둥근 진행 막대.
class Meter extends StatelessWidget {
  const Meter(this.value, {super.key, required this.color, this.track});
  final double value;
  final Color color;
  final Color? track;
  @override
  Widget build(BuildContext context) => LinearProgressIndicator(
    value: value.clamp(0, 1),
    minHeight: 6,
    borderRadius: BorderRadius.circular(3),
    color: color,
    backgroundColor: track ?? Tone.of(context).line,
  );
}

/// 아이콘과 글자를 함께 보여 주는 결과 표시.
class StatusLabel extends StatelessWidget {
  const StatusLabel(this.status, {super.key});
  final Status status;
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(statusIcon(status), size: 16, color: statusColor(context, status)),
      const SizedBox(width: 4),
      Text(status.label, style: Theme.of(context).textTheme.labelLarge),
    ],
  );
}

/// 목록 끝이 시스템 내비게이션 바에 가리지 않도록 하는 여백.
EdgeInsets pageEnd(BuildContext c, [double extra = 32]) =>
    EdgeInsets.only(bottom: extra + MediaQuery.viewPaddingOf(c).bottom);

class EmptyHint extends StatelessWidget {
  const EmptyHint(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(40),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: TextStyle(color: Theme.of(context).colorScheme.outline),
      ),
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
    if (!await confirm(
      context,
      '다른 할 일이 진행 중입니다',
      '"$other"의 시간을 저장하고 "${o.task.title}"을(를) 시작할까요?',
      '전환',
    )) {
      return;
    }
  }
  if (r == null || r.taskId != o.task.id || r.period != o.key) await store.startTimer(o);
  if (context.mounted) await push(context, const TimerPage());
}

/// 한 주기를 보여 주는 카드: 완료 체크, 진행 막대, 시작 버튼.
/// 타이머가 도는 할 일은 색을 반전해 눈에 띄게 한다.
class OccurrenceTile extends StatelessWidget {
  const OccurrenceTile(this.o, {super.key});
  final Occurrence o;

  @override
  Widget build(BuildContext context) {
    final store = watchStore(context);
    final t = o.task;
    final k = Tone.of(context);
    final status = store.statusOf(o);
    final target = store.targetOf(o);
    final cat = store.categoryOf(t);
    final isRunning = store.running?.taskId == t.id && store.running?.period == o.key;
    final fg = isRunning ? k.card : k.ink;
    final sub = isRunning ? k.card.withValues(alpha: .75) : k.sub;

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
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            parts.isEmpty ? cat.name : parts.join('  ·  '),
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: sub, fontFeatures: tabular),
          ),
          if (target > Duration.zero)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Meter(
                spent.inSeconds / target.inSeconds,
                color: categoryColor(context, cat),
                track: isRunning ? k.card.withValues(alpha: .22) : null,
              ),
            ),
        ],
      );
    }

    return Panel(
      color: isRunning ? k.ink : null,
      padding: EdgeInsets.zero,
      child: InkWell(
        onTap: () => push(context, TaskDetailPage(task: t)),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(4, 12, 12, 12),
          child: Row(
            children: [
              IconButton(
                tooltip: status == Status.done ? '완료 취소' : '완료',
                iconSize: 26,
                icon: Icon(
                  statusIcon(status),
                  color: isRunning ? sub : statusColor(context, status),
                ),
                onPressed: () => store.setDone(o, status != Status.done),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        CategoryIcon(cat),
                        const SizedBox(width: 7),
                        Expanded(
                          child: Text(
                            t.title,
                            style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                              color: status == Status.done ? k.sub : fg,
                              decoration: status == Status.done ? TextDecoration.lineThrough : null,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    isRunning ? Ticking(builder: progress) : progress(context),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              IconButton(
                tooltip: isRunning ? '타이머 보기' : '시작',
                style: IconButton.styleFrom(
                  minimumSize: const Size(48, 48),
                  backgroundColor: isRunning ? k.card : k.bg,
                  foregroundColor: k.ink,
                ),
                icon: Icon(isRunning ? Icons.timer : Icons.play_arrow_rounded),
                onPressed: () => startAndOpen(context, o),
              ),
            ],
          ),
        ),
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
          Text(
            '${o.label}  ·  ${s.label}  ·  ${durationText(store.spentIn(o))} 투자',
            style: TextStyle(color: statusColor(context, s)),
          ),
          const SizedBox(height: 16),
          if (s == Status.failed) ...[
            Wrap(
              spacing: 8,
              children: [
                for (final f in failReasons)
                  ActionChip(label: Text(f), onPressed: () => setState(() => _reason.text = f)),
              ],
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _reason,
              decoration: const InputDecoration(labelText: '실패 이유', border: OutlineInputBorder()),
            ),
            const SizedBox(height: 12),
          ],
          TextField(
            controller: _memo,
            minLines: 2,
            maxLines: 5,
            decoration: InputDecoration(
              labelText: s == Status.failed ? '다음엔 어떻게 할까요? (선택)' : '메모 (선택)',
              border: const OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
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
            ],
          ),
        ],
      ),
    );
  }
}
