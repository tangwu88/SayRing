import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saydian_app/l10n/generated/app_localizations.dart';
import 'package:saydian_app/ui/review_demo_page.dart';

void main() {
  testWidgets('English demo uses translated metrics and units in both views', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: ReviewDemoPage(onExit: () {}),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Heart rate'), findsOneWidget);
    expect(find.text('Blood oxygen'), findsOneWidget);
    final steps = find.byKey(const Key('review-demo-metric-steps'));
    await tester.ensureVisible(steps);
    await tester.pumpAndSettle();
    expect(find.text('Steps'), findsOneWidget);
    expect(find.text('8,250 steps'), findsOneWidget);
    await tester.tap(steps);
    await tester.pumpAndSettle();
    expect(find.text('Steps · Sample'), findsOneWidget);
    expect(find.text('Unit: steps · Sample value'), findsOneWidget);
    expect(find.textContaining('步'), findsNothing);
  });

  testWidgets('public review demo is labeled and explores health and sleep', (
    tester,
  ) async {
    var exited = false;
    await tester.pumpWidget(
      MaterialApp(home: ReviewDemoPage(onExit: () => exited = true)),
    );
    expect(find.byKey(const Key('review-demo-disclaimer')), findsOneWidget);
    expect(find.text('示例数据 · 非戒指实测'), findsOneWidget);
    expect(find.byKey(const Key('review-demo-health')), findsOneWidget);

    await tester.tap(find.byKey(const Key('review-demo-sleep')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('sleep-timeline-card')), findsOneWidget);
    expect(find.textContaining('全部为示例数据'), findsOneWidget);
    expect(find.text('夜间睡眠'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('review-demo-metric-heart')));
    await tester.pumpAndSettle();
    expect(find.text('72 bpm'), findsOneWidget);
    expect(find.textContaining('演示数值'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('review-demo-exit')));
    expect(exited, isTrue);
  });

  testWidgets(
    'device and profile describe limitations without claiming a connection',
    (tester) async {
      await tester.pumpWidget(MaterialApp(home: ReviewDemoPage(onExit: () {})));
      await tester.tap(find.text('设备').last);
      await tester.pumpAndSettle();
      expect(find.text('演示不会连接戒指。'), findsOneWidget);
      await tester.tap(find.byKey(const Key('review-demo-device-guide')));
      await tester.pumpAndSettle();
      expect(find.text('把戒指放在手机旁，点「连接」。'), findsOneWidget);
      expect(find.textContaining('SDK'), findsNothing);
      await tester.pageBack();
      await tester.pumpAndSettle();

      await tester.tap(find.text('我的').last);
      await tester.pumpAndSettle();
      expect(find.text('演示用户'), findsOneWidget);
      await tester.tap(find.byKey(const Key('review-demo-profile-guide')));
      await tester.pumpAndSettle();
      expect(find.textContaining('演示模式没有可注销的账号'), findsOneWidget);
    },
  );

  test(
    'sample sleep segments are synthetic, coherent and not a real device',
    () {
      final timeline = reviewDemoSleepTimeline;
      expect(timeline.deviceId, 'demo-only-no-device');
      expect(timeline.sessions.length, 2);
      expect(timeline.sessions.first.asleepMinutes, 470);
      expect(timeline.sessions.first.awakeMinutes, 15);
      expect(timeline.sessions.last.asleepMinutes, 30);
      expect(timeline.rawSummary, isEmpty);
    },
  );
}
