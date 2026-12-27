import 'package:material_ui/material_ui.dart';

import '../dates.dart';
import '../models.dart';
import 'common.dart';
import 'theme.dart';

Occurrence? _runningOccurrence(BuildContext context) {
  final store = watchStore(context);
  final r = store.running;
  final t = r == null ? null : store.taskById(r.taskId);
  return t == null ? null : store.occurrenceOn(t, parseKey(r!.period));
}

class TimerPage extends StatefulWidget {
  const TimerPage({super.key});
  @override
  State<TimerPage> createState() => _TimerPageState();
}

class _TimerPageState extends State<TimerPage> {
  Occurrence? _last;
  bool? _dndAccess;

  @override
  void initState() {
    super.initState();
    readStore(context).device.hasDndAccess().then((v) {
      if (mounted) setState(() => _dndAccess = v);
    });
  }

  @override
  Widget build(BuildContext context) {
    final store = watchStore(context);
    final current = _runningOccurrence(context);
    final o = _last = current ?? _last;
    if (o == null) return Scaffold(appBar: AppBar(), body: const EmptyHint('진행 중인 할 일이 없습니다.'));
    final target = store.targetOf(o);
    final status = store.statusOf(o);
    final running = current != null;
    final dnd = running && store.settings.useDnd && _dndAccess == true;

    // 집중 화면은 테마와 관계없이 항상 어둡게.
    return Theme(
      data: plannerTheme(Brightness.dark),
      child: Builder(
        builder: (context) => Scaffold(
          appBar: AppBar(title: Text(o.task.title)),
          body: SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        dnd ? Icons.do_not_disturb_on : Icons.do_not_disturb_off_outlined,
                        size: 18,
                      ),
                      const SizedBox(width: 6),
                      Text(dnd ? '방해금지 켜짐' : '방해금지 꺼짐'),
                      if (_dndAccess == false && store.settings.useDnd)
                        TextButton(
                          onPressed: store.device.openDndSettings,
                          child: const Text('권한 허용하기'),
                        ),
                    ],
                  ),
                  Expanded(
                    child: Center(
                      child: Ticking(
                        builder: (context) {
                          final spent = store.spentIn(o);
                          final left = target - spent;
                          final counting = target > Duration.zero && status != Status.done;
                          return AspectRatio(
                            aspectRatio: 1,
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                CircularProgressIndicator(
                                  value: target == Duration.zero
                                      ? 0
                                      : (spent.inMilliseconds / target.inMilliseconds).clamp(0, 1),
                                  strokeWidth: 14,
                                  strokeCap: StrokeCap.round,
                                  color: categoryColor(context, store.categoryOf(o.task)),
                                  backgroundColor: Tone.of(context).line,
                                ),
                                Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Padding(
                                      padding: const EdgeInsets.symmetric(horizontal: 32),
                                      child: FittedBox(
                                        child: Text(
                                          clockText(counting ? left : spent),
                                          style: Theme.of(context).textTheme.displayLarge,
                                        ),
                                      ),
                                    ),
                                    Text(
                                      status == Status.done
                                          ? '완료!'
                                          : counting
                                          ? '남은 시간'
                                          : '투자한 시간',
                                    ),
                                    const SizedBox(height: 8),
                                    if (target > Duration.zero)
                                      Text(
                                        '${durationText(spent)} / ${durationText(target)}',
                                        style: Theme.of(context).textTheme.bodySmall,
                                      ),
                                  ],
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),
                  Row(
                    children: [
                      Expanded(
                        child: running
                            ? OutlinedButton.icon(
                                icon: const Icon(Icons.pause),
                                label: const Text('일시정지'),
                                onPressed: store.stopTimer,
                              )
                            : FilledButton.icon(
                                icon: const Icon(Icons.play_arrow),
                                label: Text(status == Status.done ? '더 하기' : '계속하기'),
                                onPressed: () => store.startTimer(o),
                              ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: status == Status.done && !running
                            ? OutlinedButton(
                                onPressed: () => Navigator.pop(context),
                                child: const Text('닫기'),
                              )
                            : FilledButton.icon(
                                icon: const Icon(Icons.check),
                                label: const Text('지금 완료'),
                                onPressed: () async {
                                  await store.setDone(o, true);
                                  if (context.mounted) Navigator.pop(context);
                                },
                              ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 화면 아래에 붙는 진행 중 표시줄.
class RunningBar extends StatelessWidget {
  const RunningBar({super.key});
  @override
  Widget build(BuildContext context) {
    final store = watchStore(context);
    final o = _runningOccurrence(context);
    if (o == null) return const SizedBox.shrink();
    final k = Tone.of(context);
    return Material(
      color: k.ink,
      child: InkWell(
        onTap: () => push(context, const TimerPage()),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(
            children: [
              Icon(Icons.timer, color: k.card),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  o.task.title,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: k.card, fontWeight: FontWeight.w600),
                ),
              ),
              Ticking(
                builder: (_) {
                  final target = store.targetOf(o);
                  final countdown = store.running?.endsAt != null;
                  final spent = store.spentIn(o);
                  return Text(
                    clockText(countdown ? target - spent : spent),
                    style: Theme.of(context).textTheme.titleMedium
                        ?.copyWith(color: k.card, fontFeatures: tabular),
                  );
                },
              ),
              IconButton(
                tooltip: '일시정지',
                icon: Icon(Icons.pause, color: k.card),
                onPressed: store.stopTimer,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
