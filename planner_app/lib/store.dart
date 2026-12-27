import 'dart:convert';

import 'package:flutter/foundation.dart' hide Category;
import 'package:shared_preferences/shared_preferences.dart';

import 'dates.dart';
import 'device.dart';
import 'models.dart';

class Tally {
  int done = 0, failed = 0, pending = 0;
  Duration spent = Duration.zero;

  /// 결과가 확정된 주기 중 달성 비율. 확정된 것이 없으면 null.
  double? get rate => done + failed == 0 ? null : done / (done + failed);
  String get rateText => rate == null ? '-' : '${(rate! * 100).round()}%';

  void add(Status s) {
    switch (s) {
      case Status.done:
        done++;
      case Status.failed:
        failed++;
      case Status.pending:
        pending++;
    }
  }
}

class AppStore extends ChangeNotifier {
  AppStore({this.device = const Device(), DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  static const _prefsKey = 'planner_data_v1';
  final Device device;
  final DateTime Function() _clock;

  List<Category> categories = [];
  List<Task> tasks = [];
  List<Session> sessions = [];
  Map<String, Record> records = {}; // "taskId|주기시작일"
  Settings settings = Settings();
  RunningTimer? running;

  /// 타이머가 목표에 도달했지만 사용자가 아직 확인하지 않은 할 일.
  Occurrence? justCompleted;

  DateTime get now => _clock();
  DateTime get today => dayOf(now);

  // ---------------------------------------------------------------- 저장

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_prefsKey);
    if (raw == null) {
      categories = [
        Category(id: 'c1', name: '업무', color: 0xFF257DE0, icon: 'work'),
        Category(id: 'c2', name: '공부', color: 0xFFF47230, icon: 'book'),
        Category(id: 'c3', name: '건강', color: 0xFF00B894, icon: 'fitness'),
        Category(id: 'c4', name: '생활', color: 0xFFF2A600, icon: 'home'),
      ];
    } else {
      fromJson(jsonDecode(raw));
    }
    await tick();
    await syncReminders();
    notifyListeners();
  }

  Map<String, dynamic> toJson() => {
    'categories': [for (final c in categories) c.toJson()],
    'tasks': [for (final t in tasks) t.toJson()],
    'sessions': [for (final s in sessions) s.toJson()],
    'records': {for (final e in records.entries) e.key: e.value.toJson()},
    'settings': settings.toJson(),
    'running': running?.toJson(),
  };

  void fromJson(Map<String, dynamic> j) {
    categories = [for (final c in j['categories']) Category.fromJson(c)];
    tasks = [for (final t in j['tasks']) Task.fromJson(t)];
    sessions = [for (final s in j['sessions']) Session.fromJson(s)];
    records = {
      for (final e in (j['records'] as Map<String, dynamic>).entries)
        e.key: Record.fromJson(e.value),
    };
    settings = Settings.fromJson(j['settings']);
    running = j['running'] == null ? null : RunningTimer.fromJson(j['running']);
  }

  Future<void> _commit({bool reminders = true}) async {
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefsKey, jsonEncode(toJson()));
    if (reminders) await syncReminders();
  }

  int _seq = 0;
  String newId() => '${now.microsecondsSinceEpoch}_${_seq++}';

  // ---------------------------------------------------------------- 조회

  Category categoryOf(Task t) => categories.firstWhere(
    (c) => c.id == t.categoryId,
    orElse: () => Category(id: '', name: '미분류', color: 0xFF777777),
  );
  Task? taskById(String id) => tasks.where((t) => t.id == id).firstOrNull;

  /// day가 속한 주기. 그날 할 일이 아니면 null.
  Occurrence? occurrenceOn(Task t, DateTime day) {
    final Occurrence o;
    switch (t.scope) {
      case Scope.daily:
        if (t.repeat) {
          if (!t.ruleAt(day).weekdays.contains(day.weekday)) return null;
        } else if (day != t.startDate) {
          return null;
        }
        o = Occurrence(t, day, day);
      case Scope.weekly:
        final s = weekStart(day);
        if (!t.repeat && s != weekStart(t.startDate)) return null;
        o = Occurrence(t, s, addDays(s, 6));
      case Scope.monthly:
        final s = monthStart(day);
        if (!t.repeat && s != monthStart(t.startDate)) return null;
        o = Occurrence(t, s, monthEnd(day));
      case Scope.longTerm:
        o = Occurrence(t, t.startDate, t.endDate);
        if (!o.contains(day)) return null;
    }
    // 시작일 이전 / 종료일 이후의 주기는 없다.
    if (o.end != null && o.end!.isBefore(t.startDate)) return null;
    if (t.scope != Scope.longTerm && t.endDate != null && o.start.isAfter(t.endDate!)) {
      return null;
    }
    // 보관한 시점에 끝나지 않은 주기는 달성한 경우에만 남긴다.
    if (t.archivedOn != null &&
        (o.end == null || !o.end!.isBefore(t.archivedOn!)) &&
        records['${t.id}|${o.key}']?.doneAt == null) {
      return null;
    }
    return o;
  }

  /// [from, to]와 겹치는 모든 주기 (오래된 순).
  List<Occurrence> occurrences(Task t, DateTime from, DateTime to) {
    final out = <Occurrence>[];
    var d = from.isBefore(t.startDate) ? t.startDate : from;
    if (t.scope == Scope.weekly) d = weekStart(d);
    if (t.scope == Scope.monthly) d = monthStart(d);
    while (!d.isAfter(to)) {
      final o = occurrenceOn(t, d);
      if (o != null) out.add(o);
      if (t.scope == Scope.longTerm) break;
      d = switch (t.scope) {
        Scope.weekly => addDays(d, 7),
        Scope.monthly => DateTime(d.year, d.month + 1),
        _ => addDays(d, 1),
      };
    }
    return out;
  }

  String _rk(Occurrence o) => '${o.task.id}|${o.key}';
  Record recordOf(Occurrence o) => records[_rk(o)] ?? Record();
  Record _mutable(Occurrence o) => records.putIfAbsent(_rk(o), Record.new);

  Status statusOf(Occurrence o) {
    final r = records[_rk(o)];
    if (r?.doneAt != null) return Status.done;
    if (r?.gaveUp ?? false) return Status.failed;
    // 자정을 넘겨 타이머가 돌고 있는 동안에는 아직 실패로 보지 않는다.
    if (running?.taskId == o.task.id && running?.period == o.key) return Status.pending;
    return o.end != null && o.end!.isBefore(today) ? Status.failed : Status.pending;
  }

  Duration targetOf(Occurrence o) {
    final at = o.end == null || o.end!.isAfter(today) ? today : o.end!;
    return Duration(minutes: o.task.ruleAt(at).targetMinutes);
  }

  Duration loggedIn(Occurrence o) => Duration(
    seconds: sessions
        .where((s) => s.taskId == o.task.id && s.period == o.key)
        .fold(0, (a, s) => a + s.seconds),
  );

  /// 기록된 시간 + 지금 돌고 있는 타이머.
  Duration spentIn(Occurrence o) {
    final r = running;
    final live = r != null && r.taskId == o.task.id && r.period == o.key
        ? now.difference(r.startedAt)
        : Duration.zero;
    return loggedIn(o) + (live.isNegative ? Duration.zero : live);
  }

  Duration spentBetween(Task t, DateTime from, DateTime to) => Duration(
    seconds: sessions
        .where((s) {
          final d = dayOf(s.start);
          return s.taskId == t.id && !d.isBefore(from) && !d.isAfter(to);
        })
        .fold(0, (a, s) => a + s.seconds),
  );

  /// 달성률은 주기가 끝나는 날이 속한 구간에 집계한다.
  /// (마감 없는 장기 목표는 달성한 날 기준)
  bool countsIn(Occurrence o, DateTime from, DateTime to) {
    final r = recordOf(o);
    final d = o.task.scope == Scope.longTerm && r.doneAt != null ? dayOf(r.doneAt!) : o.end;
    return d != null && !d.isBefore(from) && !d.isAfter(to);
  }

  Tally tally(Iterable<Task> list, DateTime from, DateTime to) {
    final t = Tally();
    for (final task in list) {
      for (final o in occurrences(task, from, to)) {
        if (countsIn(o, from, to)) t.add(statusOf(o));
      }
      t.spent += spentBetween(task, from, to);
    }
    return t;
  }

  /// 실패했는데 이유를 아직 적지 않은 주기 (최근 60일, 최신순).
  List<Occurrence> unreviewedFailures() {
    final out = [
      for (final t in tasks)
        for (final o in occurrences(t, addDays(today, -60), today))
          if (statusOf(o) == Status.failed && recordOf(o).reason.isEmpty) o,
    ];
    return out..sort((a, b) => b.start.compareTo(a.start));
  }

  // ---------------------------------------------------------------- 할 일 편집

  Future<void> addTask(Task t) {
    tasks.add(t);
    return _commit();
  }

  /// 요일/목표시간 변경은 오늘부터 적용되고 과거 기록은 유지된다.
  Future<void> updateRule(Task t, Set<int> weekdays, int targetMinutes) {
    final c = t.currentRule;
    if (!setEquals(c.weekdays, weekdays) || c.targetMinutes != targetMinutes) {
      t.rules.removeWhere((r) => !r.from.isBefore(today));
      t.rules.add(Rule(from: today, weekdays: weekdays, targetMinutes: targetMinutes));
    }
    return _commit();
  }

  /// 반복 없는 할 일의 날짜 이동. 이미 쌓인 기록도 함께 옮긴다.
  Future<void> moveTask(Task t, DateTime newStart) async {
    final before = occurrenceOn(t, t.startDate);
    t.startDate = newStart;
    final after = occurrenceOn(t, newStart);
    if (before != null && after != null && before.key != after.key) {
      for (final s in sessions.where((s) => s.taskId == t.id && s.period == before.key)) {
        s.period = after.key;
      }
      final r = records.remove('${t.id}|${before.key}');
      if (r != null) records['${t.id}|${after.key}'] = r;
      final run = running;
      if (run != null && run.taskId == t.id && run.period == before.key) {
        running = RunningTimer(
          taskId: t.id,
          period: after.key,
          startedAt: run.startedAt,
          remainingSeconds: run.remainingSeconds,
        );
      }
    }
    await _commit();
  }

  Future<void> saveTask(Task t) => _commit();

  Future<void> archiveTask(Task t) async {
    if (running?.taskId == t.id) await stopTimer();
    t.archivedOn = today;
    await _commit();
  }

  Future<void> deleteTask(Task t) async {
    if (running?.taskId == t.id) {
      running = null;
      await device.cancelTimer();
    }
    if (justCompleted?.task.id == t.id) justCompleted = null;
    tasks.remove(t);
    sessions.removeWhere((s) => s.taskId == t.id);
    records.removeWhere((k, _) => k.startsWith('${t.id}|'));
    await _commit();
  }

  /// 만든 카테고리의 id를 돌려준다.
  Future<String> addCategory(String name, int color, String icon) async {
    final c = Category(id: newId(), name: name, color: color, icon: icon);
    categories.add(c);
    await _commit();
    return c.id;
  }

  Future<void> saveCategories() => _commit();

  Future<void> deleteCategory(Category c) {
    categories.remove(c);
    return _commit();
  }

  Future<void> saveSettings() => _commit();

  // ---------------------------------------------------------------- 결과/리뷰

  Future<void> setDone(Occurrence o, bool done) async {
    if (done && running?.taskId == o.task.id && running?.period == o.key) {
      await stopTimer();
    }
    final r = _mutable(o);
    r.doneAt = done ? now : null;
    if (done) r.gaveUp = false;
    await _commit();
  }

  Future<void> giveUp(Occurrence o, bool value) async {
    if (value && running?.taskId == o.task.id && running?.period == o.key) {
      await stopTimer();
    }
    final r = _mutable(o);
    r.gaveUp = value;
    if (value) r.doneAt = null;
    await _commit();
  }

  Future<void> review(Occurrence o, {required String reason, required String memo}) {
    final r = _mutable(o);
    r.reason = reason.trim();
    r.memo = memo.trim();
    return _commit(reminders: false);
  }

  Future<void> addManualTime(Occurrence o, int minutes) async {
    // 지난 주기에 추가하는 시간은 그 주기의 마지막 날로 기록한다.
    final day = o.end != null && o.end!.isBefore(today) ? o.end! : today;
    final start = day == today ? now : DateTime(day.year, day.month, day.day, 12);
    sessions.add(
      Session(taskId: o.task.id, period: o.key, start: start, seconds: minutes * 60, manual: true),
    );
    final target = targetOf(o);
    final r = _mutable(o);
    if (target > Duration.zero && loggedIn(o) >= target && r.doneAt == null) {
      r.doneAt = start;
      r.gaveUp = false;
    }
    await _commit();
  }

  Future<void> deleteSession(Session s) {
    sessions.remove(s);
    return _commit(reminders: false);
  }

  // ---------------------------------------------------------------- 타이머
  // 시작 시각만 저장하고 경과 시간은 시계로 계산하므로,
  // 앱이 종료되어도 타이머는 끊기지 않는다.

  Future<void> startTimer(Occurrence o) async {
    if (running != null) await stopTimer();
    final target = targetOf(o);
    final left = target - loggedIn(o);
    final countdown = statusOf(o) != Status.done && left > Duration.zero;
    records[_rk(o)]?.gaveUp = false;
    justCompleted = null;
    running = RunningTimer(
      taskId: o.task.id,
      period: o.key,
      startedAt: now,
      remainingSeconds: countdown ? left.inSeconds : null,
    );
    await _commit(reminders: false);
    await device.startTimer(
      title: o.task.title,
      startedAt: running!.startedAt,
      endsAt: running!.endsAt,
      dnd: settings.useDnd,
    );
  }

  /// 일시정지/중단. 지금까지의 시간은 기록된다.
  Future<void> stopTimer() async {
    await tick(); // 이미 목표에 도달했다면 완료로 처리
    final r = running;
    if (r == null) return;
    running = null;
    final sec = now.difference(r.startedAt).inSeconds;
    if (sec > 0) {
      sessions.add(Session(taskId: r.taskId, period: r.period, start: r.startedAt, seconds: sec));
    }
    await device.cancelTimer();
    await _commit(reminders: false);
  }

  /// 목표 시간에 도달했는지 확인. 매초, 그리고 앱이 다시 열릴 때 호출한다.
  /// 알람과 방해금지 해제는 안드로이드 알람이 처리하므로 여기서 취소하지 않는다.
  Future<void> tick() async {
    final r = running;
    final end = r?.endsAt;
    if (r == null || end == null || now.isBefore(end)) return;
    running = null;
    sessions.add(
      Session(taskId: r.taskId, period: r.period, start: r.startedAt, seconds: r.remainingSeconds!),
    );
    final task = taskById(r.taskId);
    if (task != null) {
      final s = parseKey(r.period);
      final o = occurrenceOn(task, s) ?? Occurrence(task, s, s);
      _mutable(o)
        ..doneAt = end
        ..gaveUp = false;
      justCompleted = o;
    }
    await _commit();
  }

  void acknowledgeCompletion() {
    justCompleted = null;
    device.stopRinging();
    notifyListeners();
  }

  // ---------------------------------------------------------------- 알림 예약

  List<ReminderSpec> buildReminders() {
    final out = <ReminderSpec>[];
    for (final t in tasks) {
      final m = t.startMinute;
      if (m == null || !t.remind || t.archivedOn != null) continue;
      DateTime at(DateTime d) => DateTime(d.year, d.month, d.day, 0, m);
      final body = '${hm(m)} 시작할 시간입니다';

      if (t.scope == Scope.daily && !t.repeat) {
        final o = occurrenceOn(t, t.startDate);
        if (o != null && at(o.start).isAfter(now) && statusOf(o) == Status.pending) {
          out.add(ReminderSpec(at: at(o.start), title: t.title, body: body));
        }
        continue;
      }
      // 요일마다 매주 반복 알림을 하나씩 만든다. 이미 끝낸 주기는 건너뛴다.
      final last = t.repeat || t.scope == Scope.longTerm
          ? t.endDate
          : occurrenceOn(t, t.startDate)?.end;
      final until = last == null ? null : addDays(last, 1);
      for (final w in t.currentRule.weekdays) {
        var d = today.isBefore(t.startDate) ? t.startDate : today;
        d = addDays(d, (w - d.weekday) % 7);
        for (var i = 0; i < 6; i++, d = addDays(d, 7)) {
          final o = occurrenceOn(t, d);
          if (o == null || !at(d).isAfter(now) || statusOf(o) != Status.pending) continue;
          if (until == null || at(d).isBefore(until)) {
            out.add(
              ReminderSpec(at: at(d), title: t.title, body: body, weekly: true, until: until),
            );
          }
          break;
        }
      }
    }

    if (settings.eveningReminder) {
      final left = tasks
          .where((t) => t.scope == Scope.daily)
          .map((t) => occurrenceOn(t, today))
          .where((o) => o != null && statusOf(o) == Status.pending)
          .length;
      for (var i = 0; i < 7; i++) {
        var d = addDays(today, i);
        var at = DateTime(d.year, d.month, d.day, 0, settings.eveningMinute);
        // 오늘 시각이 지났거나 남은 일이 없으면 다음 주 같은 요일부터.
        if (i == 0 && (left == 0 || !at.isAfter(now))) {
          d = addDays(d, 7);
          at = DateTime(d.year, d.month, d.day, 0, settings.eveningMinute);
        }
        out.add(ReminderSpec(at: at, title: '하루 마감', body: '남은 할 일을 확인하고 오늘을 리뷰하세요', weekly: true));
      }
    }
    return out;
  }

  Future<void> syncReminders() => device.syncReminders(buildReminders());
}
