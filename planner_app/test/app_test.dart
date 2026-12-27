import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:planner_app/main.dart';
import 'package:planner_app/models.dart';
import 'package:planner_app/store.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_device.dart';

void main() {
  testWidgets('추가 → 시작 → 목표 도달 → 완료, 실패 이유 입력', (tester) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    var now = DateTime(2026, 12, 23, 10);
    final store = AppStore(device: FakeDevice(), clock: () => now);
    await store.load();
    await tester.pumpWidget(PlannerApp(store: store));

    await tester.tap(find.byTooltip('할 일 추가'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('저장'));
    await tester.pump();
    expect(find.text('할 일 이름을 입력하세요.'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, '할 일'), '영어 단어');
    await tester.enterText(find.byType(TextField).at(2), '25');
    await tester.tap(find.text('저장'));
    await tester.pumpAndSettle();
    expect(find.text('영어 단어'), findsOneWidget);
    expect(store.tasks.single.currentRule.targetMinutes, 25);

    await tester.tap(find.byTooltip('시작'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('25:00'), findsWidgets);
    now = now.add(const Duration(minutes: 25));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('목표 시간 달성!'), findsOneWidget);
    await tester.tap(find.text('확인'));
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text('닫기'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('1 / 1 완료'), findsOneWidget);

    // 이틀 뒤: 하루를 놓쳤으므로 리뷰에서 이유를 적는다.
    now = DateTime(2026, 12, 25, 10);
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    for (final tab in ['시간표', '목표', '리뷰']) {
      await tester.tap(find.text(tab).last);
      await tester.pump(const Duration(milliseconds: 500));
      expect(tester.takeException(), isNull);
    }
    expect(find.text('50%'), findsWidgets);
    await tester.tap(find.byIcon(Icons.edit_note));
    await tester.pumpAndSettle();
    await tester.tap(find.text('시간 부족'));
    await tester.tap(find.text('저장'));
    await tester.pumpAndSettle();
    expect(store.unreviewedFailures(), isEmpty);
    expect(find.textContaining('시간 부족'), findsOneWidget);

    await tester.tap(find.text('영어 단어'));
    await tester.pumpAndSettle();
    expect(find.text('최근 8주'), findsOneWidget);
    expect(store.statusOf(store.occurrenceOn(store.tasks.single, store.today)!),
        Status.pending);
    await tester.pumpWidget(const SizedBox());
  });
}
