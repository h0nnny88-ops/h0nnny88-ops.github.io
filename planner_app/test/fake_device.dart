import 'package:planner_app/device.dart';

class FakeDevice extends Device {
  final calls = <String>[];
  DateTime? endsAt;
  @override
  Future<void> startTimer(
      {required String title,
      required DateTime startedAt,
      DateTime? endsAt,
      required bool dnd}) async {
    calls.add('start');
    this.endsAt = endsAt;
  }

  @override
  Future<void> cancelTimer() async => calls.add('cancel');
  @override
  Future<void> stopRinging() async => calls.add('stopRinging');
  @override
  Future<bool> hasDndAccess() async => true;
  @override
  Future<bool> hasNotificationAccess() async => true;
  @override
  Future<void> syncReminders(List<ReminderSpec> list) async {}
}
