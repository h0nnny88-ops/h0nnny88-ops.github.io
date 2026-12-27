import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart' show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart'
    hide GlobalCupertinoLocalizations, GlobalMaterialLocalizations;
import 'package:material_ui/material_ui.dart';

import 'store.dart';
import 'ui/common.dart';
import 'ui/goals_page.dart';
import 'ui/review_page.dart';
import 'ui/settings_page.dart';
import 'ui/task_form.dart';
import 'ui/timer_page.dart';
import 'ui/timetable_page.dart';
import 'ui/today_page.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final store = AppStore();
  await store.load();
  runApp(PlannerApp(store: store));
}

class PlannerApp extends StatelessWidget {
  const PlannerApp({super.key, required this.store});
  final AppStore store;

  @override
  Widget build(BuildContext context) => StoreScope(
        store: store,
        child: MaterialApp(
          title: '플래너',
          theme: ThemeData(colorSchemeSeed: const Color(0xFF3F6FB5)),
          darkTheme: ThemeData(
              colorSchemeSeed: const Color(0xFF3F6FB5), brightness: Brightness.dark),
          locale: const Locale('ko'),
          supportedLocales: const [Locale('ko')],
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: const HomePage(),
        ),
      );
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> with WidgetsBindingObserver {
  int _tab = 0;
  Timer? _ticker;
  late DateTime _day;
  bool _dialogOpen = false;

  @override
  void initState() {
    super.initState();
    _day = readStore(context).today;
    WidgetsBinding.instance.addObserver(this);
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) => _check());
  }

  @override
  void dispose() {
    _ticker?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _check();
  }

  Future<void> _check() async {
    final store = readStore(context);
    await store.tick();
    if (!mounted) return;
    if (store.today != _day) {
      setState(() => _day = store.today); // 자정이 지나면 화면 갱신
      store.syncReminders();
    }
    final done = store.justCompleted;
    if (done != null && !_dialogOpen) {
      _dialogOpen = true;
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (c) => AlertDialog(
          title: const Text('목표 시간 달성!'),
          content: Text('"${done.task.title}"을(를) 완료 처리했습니다.'),
          actions: [
            FilledButton(onPressed: () => Navigator.pop(c), child: const Text('확인')),
          ],
        ),
      );
      _dialogOpen = false;
      store.acknowledgeCompletion();
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = watchStore(context);
    final missing = store.unreviewedFailures().length;
    return Scaffold(
      appBar: AppBar(
        title: Text(['오늘', '시간표', '목표', '리뷰'][_tab]),
        actions: [
          IconButton(
            tooltip: '설정',
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => push(context, const SettingsPage()),
          ),
        ],
      ),
      body: Column(children: [
        Expanded(
          child: switch (_tab) {
            0 => const TodayPage(),
            1 => const TimetablePage(),
            2 => const GoalsPage(),
            _ => const ReviewPage(),
          },
        ),
        const RunningBar(),
      ]),
      floatingActionButton: _tab == 3
          ? null
          : FloatingActionButton(
              tooltip: '할 일 추가',
              onPressed: () => push(context, const TaskForm()),
              child: const Icon(Icons.add),
            ),
      // 진행 중 막대 위로 버튼이 겹치지 않게 한다.
      floatingActionButtonLocation: store.running == null
          ? FloatingActionButtonLocation.endFloat
          : const _RaisedFab(),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: [
          const NavigationDestination(icon: Icon(Icons.today), label: '오늘'),
          const NavigationDestination(icon: Icon(Icons.calendar_view_week), label: '시간표'),
          const NavigationDestination(icon: Icon(Icons.flag_outlined), label: '목표'),
          NavigationDestination(
            icon: Badge(
              isLabelVisible: missing > 0,
              label: Text('$missing'),
              child: const Icon(Icons.assessment_outlined),
            ),
            label: '리뷰',
          ),
        ],
      ),
    );
  }
}

class _RaisedFab extends FloatingActionButtonLocation {
  const _RaisedFab();
  @override
  Offset getOffset(ScaffoldPrelayoutGeometry g) =>
      FloatingActionButtonLocation.endFloat.getOffset(g) - const Offset(0, 64);
}
