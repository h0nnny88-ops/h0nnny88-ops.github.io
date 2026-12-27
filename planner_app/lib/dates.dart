// 날짜 계산 도우미. 날짜는 항상 로컬 자정의 DateTime으로 다룬다.

DateTime dayOf(DateTime t) => DateTime(t.year, t.month, t.day);
DateTime addDays(DateTime d, int n) => DateTime(d.year, d.month, d.day + n);
DateTime weekStart(DateTime d) => addDays(d, 1 - d.weekday); // 월요일 시작
DateTime monthStart(DateTime d) => DateTime(d.year, d.month);
DateTime monthEnd(DateTime d) => DateTime(d.year, d.month + 1, 0);

String dateKey(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
DateTime parseKey(String s) => dayOf(DateTime.parse(s));

const weekdayNames = ['월', '화', '수', '목', '금', '토', '일'];
String weekdayName(int weekday) => weekdayNames[weekday - 1];

String shortDate(DateTime d) => '${d.month}/${d.day}(${weekdayName(d.weekday)})';

String hm(int minuteOfDay) =>
    '${(minuteOfDay ~/ 60).toString().padLeft(2, '0')}:${(minuteOfDay % 60).toString().padLeft(2, '0')}';

/// 90분 -> "1시간 30분"
String durationText(Duration d) {
  final m = d.inMinutes;
  if (m == 0 && d.inSeconds > 0) return '${d.inSeconds}초';
  if (m < 60) return '$m분';
  return m % 60 == 0 ? '${m ~/ 60}시간' : '${m ~/ 60}시간 ${m % 60}분';
}

/// 타이머 표시용 "1:05:09" / "05:09"
String clockText(Duration d) {
  final s = d.inSeconds < 0 ? 0 : d.inSeconds;
  final mm = (s ~/ 60 % 60).toString().padLeft(2, '0');
  final ss = (s % 60).toString().padLeft(2, '0');
  return s >= 3600 ? '${s ~/ 3600}:$mm:$ss' : '$mm:$ss';
}
