import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:planner_app/dates.dart';
import 'package:planner_app/models.dart';
import 'package:planner_app/store.dart';
import 'package:planner_app/ui/timetable_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_device.dart';

void main() {
  late DateTime now;
  late FakeDevice device;
  late AppStore store;

  // 2026-12-23은 수요일
  setUp(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    now = DateTime(2026, 12, 23, 10);
    device = FakeDevice();
    store = AppStore(device: device, clock: () => now);
    await store.load();
  });

  Future<Task> add(
    Scope scope, {
    int target = 60,
    DateTime? start,
    DateTime? end,
    bool repeat = true,
    Set<int> days = const {1, 2, 3, 4, 5, 6, 7},
    int? at,
  }) async {
    final s = start ?? DateTime(2026, 12, 23);
    final t = Task(
      id: store.newId(),
      title: 'T',
      categoryId: 'c1',
      scope: scope,
      startDate: s,
      endDate: end,
      repeat: repeat,
      startMinute: at,
      rules: [
        Rule(from: s, weekdays: {...days}, targetMinutes: target),
      ],
    );
    await store.addTask(t);
    return t;
  }

  group('타이머', () {
    test('목표 시간에 도달하면 정확히 그 시간만 기록하고 완료 처리', () async {
      final t = await add(Scope.daily);
      final o = store.occurrenceOn(t, store.today)!;
      await store.startTimer(o);
      expect(device.endsAt, DateTime(2026, 12, 23, 11));
      now = DateTime(2026, 12, 23, 13); // 앱이 죽었다가 늦게 열린 상황
      await store.tick();
      expect(store.running, isNull);
      expect(store.statusOf(o), Status.done);
      expect(store.recordOf(o).doneAt, DateTime(2026, 12, 23, 11));
      expect(store.loggedIn(o), const Duration(hours: 1));
      expect(store.justCompleted, isNotNull);
      expect(device.calls, ['start'], reason: '울려야 할 알람을 취소하면 안 된다');
    });

    test('일시정지 후 이어 하면 남은 시간만 카운트다운', () async {
      final t = await add(Scope.daily);
      final o = store.occurrenceOn(t, store.today)!;
      await store.startTimer(o);
      now = now.add(const Duration(minutes: 20));
      await store.stopTimer();
      expect(store.statusOf(o), Status.pending);
      now = now.add(const Duration(minutes: 30));
      await store.startTimer(o);
      expect(device.endsAt, now.add(const Duration(minutes: 40)));
    });

    test('주간 목표는 여러 날의 시간을 합산', () async {
      final t = await add(Scope.weekly, target: 90);
      final o = store.occurrenceOn(t, store.today)!;
      await store.startTimer(o);
      now = now.add(const Duration(minutes: 60));
      await store.stopTimer();
      now = DateTime(2026, 12, 25, 9);
      final o2 = store.occurrenceOn(t, store.today)!;
      expect(o2.key, o.key);
      await store.startTimer(o2);
      now = now.add(const Duration(minutes: 30));
      await store.tick();
      expect(store.statusOf(o2), Status.done);
    });

    test('자정을 넘겨도 시작한 날의 할 일로 완료', () async {
      final t = await add(Scope.daily);
      now = DateTime(2026, 12, 23, 23, 30);
      final o = store.occurrenceOn(t, store.today)!;
      await store.startTimer(o);
      now = DateTime(2026, 12, 24, 0, 10);
      expect(store.statusOf(o), Status.pending);
      now = DateTime(2026, 12, 24, 0, 31);
      await store.tick();
      expect(store.statusOf(o), Status.done);
      expect(store.statusOf(store.occurrenceOn(t, store.today)!), Status.pending);
    });

    test('다른 할 일을 시작하면 이전 시간은 저장', () async {
      final a = await add(Scope.daily), b = await add(Scope.daily);
      await store.startTimer(store.occurrenceOn(a, store.today)!);
      now = now.add(const Duration(minutes: 5));
      await store.startTimer(store.occurrenceOn(b, store.today)!);
      expect(store.loggedIn(store.occurrenceOn(a, store.today)!).inMinutes, 5);
      expect(store.running!.taskId, b.id);
    });

    test('재시작해도 타이머와 데이터가 유지', () async {
      final t = await add(Scope.daily);
      await store.startTimer(store.occurrenceOn(t, store.today)!);
      final again = AppStore(device: device, clock: () => now);
      await again.load();
      expect(again.running!.taskId, t.id);
      expect(jsonEncode(again.toJson()), jsonEncode(store.toJson()));
    });
  });

  group('달성률', () {
    test('지난 날은 실패, 오늘은 미집계', () async {
      final t = await add(Scope.daily, start: DateTime(2026, 12, 21));
      await store.setDone(store.occurrenceOn(t, DateTime(2026, 12, 21))!, true);
      final r = store.tally([t], DateTime(2026, 12, 21), DateTime(2026, 12, 27));
      expect([r.done, r.failed, r.pending], [1, 1, 5]);
      expect(r.rateText, '50%');
      expect(store.unreviewedFailures().single.key, '2026-12-22');
      await store.review(store.unreviewedFailures().single, reason: '피로', memo: '');
      expect(store.unreviewedFailures(), isEmpty);
    });

    test('요일을 바꿔도 과거 결과는 그대로', () async {
      final t = await add(Scope.daily, start: DateTime(2026, 12, 14), days: {1});
      for (final d in [14, 21]) {
        await store.setDone(store.occurrenceOn(t, DateTime(2026, 12, d))!, true);
      }
      await store.updateRule(t, {4}, 30);
      final r = store.tally([t], DateTime(2026, 12, 14), DateTime(2026, 12, 23));
      expect([r.done, r.failed], [2, 0]);
      expect(store.occurrenceOn(t, DateTime(2026, 12, 24)), isNotNull);
      expect(store.occurrenceOn(t, DateTime(2026, 12, 28)), isNull);
    });

    test('월말에 걸친 주간 목표는 끝나는 달에 한 번만 집계', () async {
      final t = await add(Scope.weekly, start: DateTime(2026, 11, 30));
      now = DateTime(2027, 1, 20);
      final dec = store.tally([t], DateTime(2026, 12), DateTime(2026, 12, 31));
      final jan = store.tally([t], DateTime(2027), DateTime(2027, 1, 31));
      expect(dec.failed, 4); // 12/6, 13, 20, 27에 끝나는 주
      expect(jan.failed, 3); // 1/3, 10, 17
    });

    test('종료한 할 일은 이후 실패로 잡히지 않음', () async {
      final t = await add(Scope.daily, start: DateTime(2026, 12, 22));
      await store.archiveTask(t);
      now = DateTime(2026, 12, 30);
      final r = store.tally([t], DateTime(2026, 12, 1), DateTime(2026, 12, 31));
      expect([r.failed, r.pending], [1, 0]);
    });

    test('마감 지난 장기 목표는 실패, 마감 없으면 계속 진행', () async {
      final a = await add(Scope.longTerm, repeat: false, end: DateTime(2026, 12, 25));
      final b = await add(Scope.longTerm, repeat: false);
      now = DateTime(2027, 2, 1);
      expect(store.statusOf(store.occurrenceOn(a, DateTime(2026, 12, 23))!), Status.failed);
      expect(store.statusOf(store.occurrenceOn(b, store.today)!), Status.pending);
    });

    test('일회성 할 일 이동 시 기록도 따라감', () async {
      final t = await add(Scope.daily, repeat: false);
      await store.addManualTime(store.occurrenceOn(t, store.today)!, 10);
      await store.moveTask(t, DateTime(2026, 12, 24));
      expect(store.occurrenceOn(t, store.today), isNull);
      expect(store.loggedIn(store.occurrenceOn(t, DateTime(2026, 12, 24))!).inMinutes, 10);
    });
  });

  group('알림 예약', () {
    setUp(() => store.settings.eveningReminder = false);

    test('요일별 매주 반복, 지난 시각은 다음 주', () async {
      await add(Scope.daily, days: {3, 5}, at: 9 * 60); // 지금은 수 10시
      final at = store.buildReminders().map((r) => r.at).toSet();
      expect(at, {DateTime(2026, 12, 30, 9), DateTime(2026, 12, 25, 9)});
    });

    test('이미 완료한 날은 건너뜀', () async {
      final t = await add(Scope.daily, days: {3}, at: 20 * 60);
      expect(store.buildReminders().single.at, DateTime(2026, 12, 23, 20));
      await store.setDone(store.occurrenceOn(t, store.today)!, true);
      expect(store.buildReminders().single.at, DateTime(2026, 12, 30, 20));
    });

    test('일회성은 한 번, 종료일이 있으면 until 지정', () async {
      await add(Scope.daily, repeat: false, at: 20 * 60);
      expect(store.buildReminders().single.weekly, isFalse);
      store.tasks.clear();
      await add(Scope.daily, days: {5}, at: 600, end: DateTime(2026, 12, 26));
      expect(store.buildReminders().single.until, DateTime(2026, 12, 27));
    });

    test('마감 알림은 요일마다 하나씩 7개', () {
      store.settings.eveningReminder = true;
      final r = store.buildReminders();
      expect(r.map((e) => e.at.weekday).toSet().length, 7);
      expect(r.first.at, DateTime(2026, 12, 30, 21)); // 오늘 남은 일이 없음
    });
  });

  test('시간표에서 겹치는 칸은 나란히 배치', () async {
    await add(Scope.daily, at: 540);
    await add(Scope.daily, at: 570);
    await add(Scope.daily, at: 700);
    final s = slotsOn(store, store.today);
    expect([for (final x in s) (x.lane, x.lanes)], [(0, 2), (1, 2), (0, 1)]);
  });

  test('시간 표시', () {
    expect(durationText(const Duration(minutes: 90)), '1시간 30분');
    expect(clockText(const Duration(hours: 1, minutes: 5, seconds: 9)), '1:05:09');
  });
}
