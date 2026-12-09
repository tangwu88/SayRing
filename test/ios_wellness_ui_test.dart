import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saydian_app/domain/feature_models.dart';
import 'package:saydian_app/domain/models.dart';
import 'package:saydian_app/l10n/generated/app_localizations.dart';
import 'package:saydian_app/services/api_client.dart';
import 'package:saydian_app/services/app_controller.dart';
import 'package:saydian_app/services/local_health_store.dart';
import 'package:saydian_app/services/secure_vault.dart';
import 'package:saydian_app/services/wearable_bridge.dart';
import 'package:saydian_app/ui/health_trend_page.dart';
import 'package:saydian_app/ui/pages.dart';
import 'package:saydian_app/ui/prototype_pages.dart';
import 'package:saydian_app/ui/sleep_ai_report_page.dart';
import 'package:saydian_app/ui/wellness_release.dart';

// Synthetic fixtures verify release visibility, never hardware accuracy.
HealthRecord _record(HealthMetric metric) => HealthRecord(
  id: 'synthetic-${metric.wireName}',
  metric: metric,
  values: metric == HealthMetric.sleep
      ? const {
          'value': 7,
          'deepHours': 2,
          'lightHours': 5,
          'score': 91,
          'efficiency': 95,
        }
      : const {'value': 88, 'diseaseRisk': 80, 'chdRisk': 80},
  unit: switch (metric) {
    HealthMetric.sleep => 'h',
    HealthMetric.bloodPressure => 'mmHg',
    _ => '',
  },
  measuredAt: DateTime.utc(2026, 10, 1),
  timezone: '+08:00',
  deviceId: 'synthetic-ring',
  firmwareVersion: 'test',
  quality: 'test_only',
  source: MeasurementSource.wearable,
  rawVersion: 1,
);

class _Api extends Fake implements SaydianApi {}

class _Wearable extends Fake implements WearableBridge {}

AppController _controller({bool wellness = true}) => AppController(
  MemorySessionVault(),
  _Api(),
  MemoryHealthStore(),
  _Wearable(),
  wellnessOnly: wellness,
);

Future<void> _pump(
  WidgetTester tester,
  Widget page, {
  Locale locale = const Locale('zh'),
}) async {
  await tester.pumpWidget(
    MaterialApp(
      locale: locale,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: page,
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('W9 Pro shows supported blood pressure and ECG as history', (
    tester,
  ) async {
    final controller = _controller();
    addTearDown(controller.dispose);
    const watch = DeviceInfo(
      id: 'veepoo:synthetic-watch',
      name: 'SD-Watch-W9Pro',
    );
    final ecg = _record(HealthMetric.ecg).copyWith(
      deviceId: watch.id,
      origin: MeasurementOrigin.watchHistory,
      sourceVendor: 'veepoo',
      sourceDeviceCategory: 'watch',
      values: const {'meanHeartRate': 73},
    );
    final pressure = _record(HealthMetric.bloodPressure).copyWith(
      deviceId: watch.id,
      origin: MeasurementOrigin.watchHistory,
      sourceVendor: 'veepoo',
      sourceDeviceCategory: 'watch',
      values: const {'pulse': 67, 'systolic': 123, 'diastolic': 78},
    );
    controller.connectedDevice = watch;
    controller.deviceCapabilityState = DeviceCapabilityState.ready;
    controller.capabilities = const DeviceCapabilities(
      metrics: {HealthMetric.bloodPressure, HealthMetric.ecg},
      manualMetrics: {},
    );
    controller.healthRecords = [
      pressure.copyWith(deviceId: 'veepoo:other'),
      pressure,
      ecg,
    ];
    await _pump(tester, Scaffold(body: DashboardPage(controller: controller)));
    expect(
      find.byKey(const ValueKey('health-metric-bloodPressure')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('health-metric-ecg')), findsOneWidget);
    expect(
      controller.latestByMetric[HealthMetric.bloodPressure],
      same(pressure),
    );

    await _pump(
      tester,
      HealthRecordDetailPage(controller: controller, record: pressure),
    );
    expect(find.text('123 mmHg'), findsOneWidget);
    expect(find.text('78 mmHg'), findsOneWidget);
    expect(find.text('67 bpm'), findsOneWidget);
    expect(find.text('67 mmHg'), findsNothing);
    expect(
      tester.getTopLeft(find.text('收缩压')).dy,
      lessThan(tester.getTopLeft(find.text('脉搏')).dy),
    );

    await _pump(
      tester,
      HealthRecordDetailPage(controller: controller, record: pressure),
      locale: const Locale('en'),
    );
    expect(find.text('Systolic'), findsOneWidget);
    expect(find.text('Diastolic'), findsOneWidget);
    expect(find.text('Pulse'), findsOneWidget);
    expect(find.text('67 bpm'), findsOneWidget);

    await _pump(
      tester,
      HealthRecordDetailPage(controller: controller, record: ecg),
    );
    expect(find.text('本次心电记录'), findsOneWidget);
    expect(find.text('风险分析'), findsNothing);

    controller.capabilities = const DeviceCapabilities(
      metrics: {HealthMetric.bloodPressure},
    );
    await _pump(tester, Scaffold(body: DashboardPage(controller: controller)));
    expect(
      find.byKey(const ValueKey('health-metric-bloodPressure')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('health-metric-ecg')), findsNothing);
  });

  testWidgets('W9 Pro measurement follows capability and wearer confirmation', (
    tester,
  ) async {
    final controller = _controller();
    addTearDown(controller.dispose);
    controller.connectedDevice = const DeviceInfo(
      id: 'veepoo:synthetic-watch',
      name: 'SD-Watch-W9Pro',
    );
    controller.deviceCapabilityState = DeviceCapabilityState.ready;
    controller.capabilities = const DeviceCapabilities(
      metrics: {HealthMetric.bloodPressure, HealthMetric.ecg},
    );
    await _pump(
      tester,
      HealthHistoryPage(controller: controller, metric: HealthMetric.ecg),
    );
    expect(find.byKey(const Key('health-measure-ecg')), findsNothing);
    controller.capabilities = const DeviceCapabilities(
      metrics: {HealthMetric.bloodPressure, HealthMetric.ecg},
      manualMetrics: {HealthMetric.ecg},
    );
    await _pump(
      tester,
      HealthHistoryPage(
        controller: controller,
        metric: HealthMetric.bloodPressure,
      ),
    );
    expect(
      find.byKey(const Key('health-measure-blood_pressure')),
      findsNothing,
    );
    expect(find.byKey(const Key('sync-watch-blood-pressure')), findsOneWidget);
    controller.capabilities = const DeviceCapabilities(
      metrics: {HealthMetric.bloodPressure, HealthMetric.ecg},
      manualMetrics: {HealthMetric.bloodPressure, HealthMetric.ecg},
    );
    await _pump(tester, AllHealthDataPage(controller: controller));
    expect(find.textContaining('校准'), findsNothing);
    for (final (metric, locale, hint) in [
      (
        HealthMetric.bloodPressure,
        const Locale('zh'),
        '戴好手表，放松并保持手臂静止。若表带充气时感到不适，请结束测量。',
      ),
      (
        HealthMetric.ecg,
        const Locale('en'),
        'Wear your watch snugly and keep a finger from your other hand on the ECG electrode.',
      ),
    ]) {
      if (metric == HealthMetric.ecg) {
        controller.connectedDevice = const DeviceInfo(
          id: 'yucheng:synthetic-watch',
          name: 'W8 Ultra-R',
        );
      }
      await _pump(
        tester,
        HealthHistoryPage(
          key: ValueKey(metric),
          controller: controller,
          metric: metric,
        ),
        locale: locale,
      );
      await tester.tap(find.byKey(Key('health-measure-${metric.wireName}')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(
        find.byKey(const Key('watch-measurement-confirmation')),
        findsOneWidget,
      );
      expect(find.text(hint), findsOneWidget);
      expect(controller.activeMeasurementMetric, isNull);
      await tester.tap(
        find.text(locale.languageCode == 'zh' ? '取消' : 'Cancel'),
      );
      await tester.pumpAndSettle();
      expect(controller.activeMeasurementMetric, isNull);
    }
  });

  testWidgets('home and all-data hide old physiology while keeping activity', (
    tester,
  ) async {
    final controller = _controller();
    addTearDown(controller.dispose);
    final ecg = _record(HealthMetric.ecg);
    final steps = _record(HealthMetric.steps);
    controller.connectedDevice = const DeviceInfo(
      id: 'synthetic-ring',
      name: 'Confirmed test ring',
    );
    controller.deviceCapabilityState = DeviceCapabilityState.ready;
    controller.capabilities = const DeviceCapabilities(
      metrics: {HealthMetric.ecg, HealthMetric.steps},
      manualMetrics: {},
    );
    controller.healthRecords = [ecg, steps];
    await _pump(tester, Scaffold(body: DashboardPage(controller: controller)));
    expect(find.byKey(const ValueKey('health-metric-steps')), findsOneWidget);
    expect(find.byKey(const ValueKey('health-metric-ecg')), findsNothing);
    expect(find.text('健康百科'), findsNothing);
    await _pump(tester, AllHealthDataPage(controller: controller));
    expect(find.text('心电图'), findsNothing);
    expect(find.textContaining('校准'), findsNothing);
    expect(controller.healthRecords, [ecg, steps]);
  });

  testWidgets(
    'old physiological detail routes remain stored but are unavailable',
    (tester) async {
      final controller = _controller();
      addTearDown(controller.dispose);
      final record = _record(HealthMetric.ecg);
      controller.healthRecords = [record];
      await _pump(
        tester,
        HealthRecordDetailPage(controller: controller, record: record),
      );
      expect(find.byType(WellnessReleaseUnavailablePage), findsOneWidget);
      expect(find.text('风险分析'), findsNothing);
      expect(controller.healthRecords.single, same(record));
    },
  );

  testWidgets('direct blocked trend cannot expose old data', (tester) async {
    final controller = _controller();
    addTearDown(controller.dispose);
    await _pump(
      tester,
      HealthTrendPage(
        controller: controller,
        metric: HealthMetric.bloodPressure,
      ),
    );
    expect(find.byType(WellnessReleaseUnavailablePage), findsOneWidget);
    expect(find.byKey(const Key('health-trend-blood_pressure')), findsNothing);
  });

  testWidgets(
    'sleep history preserves duration and hides existing device scores',
    (tester) async {
      final controller = _controller();
      addTearDown(controller.dispose);
      final record = _record(HealthMetric.sleep);
      await _pump(
        tester,
        HealthRecordDetailPage(
          controller: controller,
          record: record,
          readOnly: true,
        ),
      );
      expect(find.text('7小时0分'), findsOneWidget);
      expect(find.text('设备睡眠评分'), findsNothing);
      expect(find.text('睡眠效率'), findsNothing);
      expect(record.values['score'], 91);
    },
  );

  testWidgets('Android-compatible sleep structure still shows device scores', (
    tester,
  ) async {
    final controller = _controller(wellness: false);
    addTearDown(controller.dispose);
    await _pump(
      tester,
      Scaffold(
        body: SleepStructureCard(
          record: _record(HealthMetric.sleep),
          controller: controller,
        ),
      ),
    );
    expect(find.text('设备睡眠评分'), findsOneWidget);
    expect(find.text('91 分'), findsOneWidget);
  });

  testWidgets('iOS monitoring settings open with honest disconnected state', (
    tester,
  ) async {
    final controller = _controller();
    addTearDown(controller.dispose);
    await _pump(
      tester,
      PermissionManagementPage(controller: controller, healthOnly: true),
    );
    expect(find.text('健康监测'), findsOneWidget);
    expect(find.byType(WellnessReleaseUnavailablePage), findsNothing);
    expect(
      find.byKey(const ValueKey('device-health-interval-heartRate')),
      findsNothing,
    );
  });

  testWidgets('sport history hides physiology and retains activity', (
    tester,
  ) async {
    final controller = _controller();
    addTearDown(controller.dispose);
    const record = SportRecord(
      id: 'synthetic-workout',
      mode: SportMode.walking,
      startedAt: null,
      durationSeconds: 600,
      distanceKm: 1,
      calories: 40,
      steps: 1000,
      heartRate: 88,
      heartRateSamples: [SportHeartRateSample(elapsedSeconds: 10, bpm: 88)],
    );
    await _pump(
      tester,
      SportRecordDetailPage(controller: controller, record: record),
    );
    expect(find.text('1000 步'), findsOneWidget);
    expect(find.textContaining('bpm'), findsNothing);
    expect(find.text('心率记录'), findsNothing);
    expect(record.heartRate, 88);
  });

  testWidgets(
    'urgent reminder help is available while physiological and AI routes remain closed',
    (tester) async {
      final controller = _controller();
      addTearDown(controller.dispose);
      await _pump(tester, HealthWarningPage(controller: controller));
      expect(find.byKey(const Key('health-reminder-center')), findsOneWidget);
      expect(controller.automaticHealthRemindersAvailable, isFalse);
      final pages = <Widget>[
        SleepAiReportPage(
          controller: controller,
          record: _record(HealthMetric.sleep),
        ),
        HealthCalibrationPage(
          controller: controller,
          metric: HealthMetric.bloodGlucose,
        ),
        ArticleCategoryPage(controller: controller),
        GlobalArticleLibraryPage(controller: controller),
      ];
      for (final page in pages) {
        await _pump(tester, page);
        expect(
          find.byType(WellnessReleaseUnavailablePage),
          findsOneWidget,
          reason: '${page.runtimeType}',
        );
        expect(tester.takeException(), isNull);
      }
    },
  );
}
