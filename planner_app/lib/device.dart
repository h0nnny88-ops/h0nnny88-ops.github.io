import 'package:flutter/services.dart';

/// 예약 알림 하나. weekly면 매주 같은 요일/시각에 반복된다.
class ReminderSpec {
  ReminderSpec({
    required this.at,
    required this.title,
    required this.body,
    this.weekly = false,
    this.until,
  });
  final DateTime at;
  final String title;
  final String body;
  final bool weekly;
  final DateTime? until;

  Map<String, dynamic> toMap() => {
        'at': at.millisecondsSinceEpoch,
        'title': title,
        'body': body,
        'weekly': weekly,
        'until': until?.millisecondsSinceEpoch ?? 0,
      };
}

/// 안드로이드 기능(알람, 방해금지, 권한). 구현은 Kotlin 쪽 MainActivity.
class Device {
  const Device();
  static const _ch = MethodChannel('planner/device');

  Future<T?> _call<T>(String m, [Object? args]) async {
    try {
      return await _ch.invokeMethod<T>(m, args);
    } on MissingPluginException {
      return null; // 안드로이드가 아닌 환경(테스트 등)
    }
  }

  /// 진행 알림을 띄우고 방해금지를 켠다. endsAt이 있으면 그 시각에 알람을 울린다.
  Future<void> startTimer({
    required String title,
    required DateTime startedAt,
    DateTime? endsAt,
    required bool dnd,
  }) =>
      _call('startTimer', {
        'title': title,
        'startedAt': startedAt.millisecondsSinceEpoch,
        'endsAt': endsAt?.millisecondsSinceEpoch ?? 0,
        'dnd': dnd,
      });

  Future<void> cancelTimer() => _call('cancelTimer');
  Future<void> stopRinging() => _call('stopRinging');
  Future<void> syncReminders(List<ReminderSpec> list) =>
      _call('syncReminders', [for (final r in list) r.toMap()]);

  Future<bool> hasDndAccess() async => await _call<bool>('hasDndAccess') ?? false;
  Future<void> openDndSettings() => _call('openDndSettings');
  Future<bool> hasNotificationAccess() async =>
      await _call<bool>('hasNotificationAccess') ?? false;
  Future<void> requestNotificationAccess() => _call('requestNotificationAccess');
}
