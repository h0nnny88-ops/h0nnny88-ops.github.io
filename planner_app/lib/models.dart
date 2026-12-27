import 'dates.dart';

enum Scope {
  daily('일일'),
  weekly('주간'),
  monthly('월간'),
  longTerm('장기');

  const Scope(this.label);
  final String label;
}

class Category {
  Category({required this.id, required this.name, required this.color});
  final String id;
  String name;
  int color;

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'color': color};
  factory Category.fromJson(Map<String, dynamic> j) =>
      Category(id: j['id'], name: j['name'], color: j['color']);
}

/// 요일/투자시간 설정. 도중에 바꿔도 과거 기록의 달성률이 변하지 않도록
/// 적용 시작일(from)과 함께 이력으로 보관한다.
class Rule {
  Rule({required this.from, required this.weekdays, required this.targetMinutes});
  final DateTime from;

  /// 1(월)~7(일). 일일 할 일은 수행 요일, 그 외는 시간표에 배치할 요일.
  final Set<int> weekdays;

  /// 한 주기(일/주/월/전체) 동안의 투자시간 목표. 0이면 체크만으로 완료.
  final int targetMinutes;

  Map<String, dynamic> toJson() => {
        'from': dateKey(from),
        'weekdays': weekdays.toList()..sort(),
        'target': targetMinutes,
      };
  factory Rule.fromJson(Map<String, dynamic> j) => Rule(
        from: parseKey(j['from']),
        weekdays: {...(j['weekdays'] as List).cast<int>()},
        targetMinutes: j['target'],
      );
}

class Task {
  Task({
    required this.id,
    required this.title,
    required this.categoryId,
    required this.scope,
    required this.startDate,
    required this.rules,
    this.repeat = true,
    this.endDate,
    this.startMinute,
    this.slotMinutes = 60,
    this.remind = true,
    this.note = '',
    this.archivedOn,
  });

  final String id;
  String title;
  String categoryId;
  final Scope scope;
  DateTime startDate;
  final List<Rule> rules; // from 오름차순, 최소 1개
  final bool repeat;

  /// 반복 종료일 또는 장기 목표의 마감일.
  DateTime? endDate;

  /// 시간표 시작 시각(분). null이면 시간 미지정.
  int? startMinute;
  int slotMinutes;
  bool remind;
  String note;

  /// 종료(보관) 처리한 날. 이후 주기는 만들지 않는다.
  DateTime? archivedOn;

  Rule ruleAt(DateTime day) =>
      rules.lastWhere((r) => !r.from.isAfter(day), orElse: () => rules.first);
  Rule get currentRule => rules.last;

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'categoryId': categoryId,
        'scope': scope.name,
        'startDate': dateKey(startDate),
        'rules': [for (final r in rules) r.toJson()],
        'repeat': repeat,
        'endDate': endDate == null ? null : dateKey(endDate!),
        'startMinute': startMinute,
        'slotMinutes': slotMinutes,
        'remind': remind,
        'note': note,
        'archivedOn': archivedOn == null ? null : dateKey(archivedOn!),
      };
  factory Task.fromJson(Map<String, dynamic> j) => Task(
        id: j['id'],
        title: j['title'],
        categoryId: j['categoryId'],
        scope: Scope.values.byName(j['scope']),
        startDate: parseKey(j['startDate']),
        rules: [for (final r in j['rules']) Rule.fromJson(r)],
        repeat: j['repeat'],
        endDate: j['endDate'] == null ? null : parseKey(j['endDate']),
        startMinute: j['startMinute'],
        slotMinutes: j['slotMinutes'],
        remind: j['remind'],
        note: j['note'],
        archivedOn: j['archivedOn'] == null ? null : parseKey(j['archivedOn']),
      );
}

/// 실제로 투자한 시간 한 토막.
class Session {
  Session({
    required this.taskId,
    required this.period,
    required this.start,
    required this.seconds,
    this.manual = false,
  });
  final String taskId;
  String period; // 속한 주기의 시작일 키
  final DateTime start;
  final int seconds;
  final bool manual;

  Map<String, dynamic> toJson() => {
        'taskId': taskId,
        'period': period,
        'start': start.millisecondsSinceEpoch,
        'seconds': seconds,
        'manual': manual,
      };
  factory Session.fromJson(Map<String, dynamic> j) => Session(
        taskId: j['taskId'],
        period: j['period'],
        start: DateTime.fromMillisecondsSinceEpoch(j['start']),
        seconds: j['seconds'],
        manual: j['manual'],
      );
}

/// 한 주기에 대한 결과와 리뷰.
class Record {
  Record({this.doneAt, this.gaveUp = false, this.reason = '', this.memo = ''});
  DateTime? doneAt;
  bool gaveUp; // 기한 전에 직접 실패 처리
  String reason;
  String memo;

  Map<String, dynamic> toJson() => {
        'doneAt': doneAt?.millisecondsSinceEpoch,
        'gaveUp': gaveUp,
        'reason': reason,
        'memo': memo,
      };
  factory Record.fromJson(Map<String, dynamic> j) => Record(
        doneAt: j['doneAt'] == null
            ? null
            : DateTime.fromMillisecondsSinceEpoch(j['doneAt']),
        gaveUp: j['gaveUp'],
        reason: j['reason'],
        memo: j['memo'],
      );
}

class RunningTimer {
  RunningTimer({
    required this.taskId,
    required this.period,
    required this.startedAt,
    required this.remainingSeconds,
  });
  final String taskId;
  final String period;
  final DateTime startedAt;

  /// 시작 시점에 목표까지 남아 있던 시간. null이면 목표 없이 계속 측정.
  final int? remainingSeconds;

  DateTime? get endsAt => remainingSeconds == null
      ? null
      : startedAt.add(Duration(seconds: remainingSeconds!));

  Map<String, dynamic> toJson() => {
        'taskId': taskId,
        'period': period,
        'startedAt': startedAt.millisecondsSinceEpoch,
        'remaining': remainingSeconds,
      };
  factory RunningTimer.fromJson(Map<String, dynamic> j) => RunningTimer(
        taskId: j['taskId'],
        period: j['period'],
        startedAt: DateTime.fromMillisecondsSinceEpoch(j['startedAt']),
        remainingSeconds: j['remaining'],
      );
}

enum Status {
  pending('진행 중'),
  done('달성'),
  failed('실패');

  const Status(this.label);
  final String label;
}

/// 할 일의 한 주기(예: 12/27 하루, 12월 넷째 주).
class Occurrence {
  const Occurrence(this.task, this.start, this.end);
  final Task task;
  final DateTime start;

  /// 마지막 날(포함). 마감 없는 장기 목표는 null.
  final DateTime? end;

  String get key => dateKey(start);

  bool contains(DateTime day) =>
      !day.isBefore(start) && (end == null || !day.isAfter(end!));

  String get label => switch (task.scope) {
        Scope.daily => shortDate(start),
        Scope.weekly => '${shortDate(start)} ~ ${shortDate(end!)}',
        Scope.monthly => '${start.year}년 ${start.month}월',
        Scope.longTerm =>
          end == null ? '${shortDate(start)} ~' : '${shortDate(start)} ~ ${shortDate(end!)}',
      };
}

class Settings {
  Settings({this.useDnd = true, this.eveningReminder = true, this.eveningMinute = 21 * 60});
  bool useDnd;
  bool eveningReminder;
  int eveningMinute;

  Map<String, dynamic> toJson() =>
      {'useDnd': useDnd, 'evening': eveningReminder, 'eveningMinute': eveningMinute};
  factory Settings.fromJson(Map<String, dynamic> j) => Settings(
      useDnd: j['useDnd'], eveningReminder: j['evening'], eveningMinute: j['eveningMinute']);
}
