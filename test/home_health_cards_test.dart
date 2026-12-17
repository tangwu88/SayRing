import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:saydian_app/domain/feature_models.dart';
import 'package:saydian_app/domain/home_health_cards.dart';
import 'package:saydian_app/domain/models.dart';
import 'package:saydian_app/domain/read_only_health_features.dart';
import 'package:saydian_app/domain/wellness_release_policy.dart';
import 'package:saydian_app/services/api_client.dart';
import 'package:saydian_app/services/app_controller.dart';
import 'package:saydian_app/services/local_health_store.dart';
import 'package:saydian_app/services/secure_vault.dart';
import 'package:saydian_app/services/wearable_bridge.dart';
import 'package:saydian_app/ui/app_theme.dart';
import 'package:saydian_app/ui/health_trend_page.dart';
import 'package:saydian_app/ui/home_health_cards_page.dart';
import 'package:saydian_app/ui/pages.dart';

Session _session(String id) => Session(
  accessToken: 'synthetic',
  refreshToken: 'synthetic',
  expiresAt: DateTime.utc(2099),
  memberId: id,
  accountKey: id,
  displayName: 'Test',
);

AppController _controller(
  MemorySessionVault vault, {
  WellnessReleasePolicy? policy,
}) => AppController(
  vault,
  SaydianApiClient(
    vault,
    client: MockClient(
      (_) async => http.Response(jsonEncode({'code': 200, 'data': []}), 200),
    ),
  ),
  MemoryHealthStore(),
  MethodChannelWearableBridge(),
  healthReadPolicy: policy,
);

void _setRingMetrics(AppController controller, Set<HealthMetric> metrics) {
  controller.connectedDevice = const DeviceInfo(
    id: 'qring:synthetic-ring',
    name: 'R22_test',
  );
  controller.deviceCapabilityState = DeviceCapabilityState.ready;
  controller.capabilities = DeviceCapabilities(metrics: metrics);
}

HealthRecord _oldMetricRecord(HealthMetric metric) => HealthRecord(
  id: 'old-${metric.wireName}',
  metric: metric,
  measuredAt: DateTime.utc(2026, 10, 8),
  values: const {'value': 80},
  unit: metric.defaultUnit,
  timezone: 'UTC',
  deviceId: 'previous-device',
  firmwareVersion: '',
  quality: 'valid',
  source: MeasurementSource.wearable,
  rawVersion: 1,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => initializeDateFormatting('zh_Hans'));

  test(
    'old records cannot grant unsupported ring cards or remove history',
    () async {
      final controller = _controller(MemorySessionVault());
      addTearDown(controller.dispose);
      final records = [
        for (final metric in HomeHealthCardLayout.defaultOrder)
          _oldMetricRecord(metric),
      ];
      controller.healthRecords = records;
      _setRingMetrics(controller, {
        HealthMetric.heartRate,
        HealthMetric.bloodOxygen,
      });
      expect(controller.homeHealthCardMetrics, [
        HealthMetric.heartRate,
        HealthMetric.bloodOxygen,
      ]);
      expect(
        controller.shouldShowHealthMetric(HealthMetric.bloodPressure),
        isFalse,
      );
      expect(controller.shouldShowHealthMetric(HealthMetric.ecg), isFalse);
      expect(
        controller.shouldShowHealthMetric(HealthMetric.bloodGlucose),
        isFalse,
      );
      expect(
        controller.latestByMetric[HealthMetric.bloodPressure],
        same(records.first),
      );
      expect(controller.healthRecords, same(records));
      final layout = controller.homeHealthCardLayout;
      _setRingMetrics(controller, {
        HealthMetric.hrv,
        HealthMetric.bodyTemperature,
      });
      expect(controller.homeHealthCardMetrics, [
        HealthMetric.bodyTemperature,
        HealthMetric.hrv,
      ]);
      expect(controller.homeHealthCardLayout, same(layout));
      expect(controller.healthRecords, same(records));
    },
  );

  test('unresolved or missing ring cannot reuse historical visibility', () {
    final controller = _controller(MemorySessionVault());
    addTearDown(controller.dispose);
    controller.healthRecords = [_oldMetricRecord(HealthMetric.heartRate)];
    _setRingMetrics(controller, {HealthMetric.heartRate});
    for (final state in DeviceCapabilityState.values) {
      controller.deviceCapabilityState = state;
      expect(
        controller.shouldShowHealthMetric(HealthMetric.heartRate),
        state == DeviceCapabilityState.ready ||
            state == DeviceCapabilityState.disconnected,
        reason:
            'Only confirmed capabilities, including the same saved disconnected ring, are usable: $state',
      );
    }
    controller.deviceCapabilityState = DeviceCapabilityState.ready;
    controller.connectedDevice = null;
    expect(controller.homeHealthCardMetrics, isEmpty);
    expect(controller.healthRecords, hasLength(1));
  });

  for (final page in ['home', 'catalogue', 'editor']) {
    testWidgets(
      '$page hides unsupported history and updates for replacement ring',
      (tester) async {
        final controller = _controller(MemorySessionVault());
        addTearDown(controller.dispose);
        controller.healthRecords = [
          for (final metric in HomeHealthCardLayout.defaultOrder)
            _oldMetricRecord(metric),
        ];
        _setRingMetrics(controller, {
          HealthMetric.heartRate,
          HealthMetric.bloodOxygen,
        });
        Future<void> showPage() async {
          await tester.pumpWidget(
            MaterialApp(
              theme: buildSaydianTheme(),
              home: page == 'editor'
                  ? HomeHealthCardsPage(controller: controller)
                  : Scaffold(
                      body: page == 'home'
                          ? DashboardPage(controller: controller)
                          : HealthPage(controller: controller),
                    ),
            ),
          );
          await tester.pumpAndSettle();
        }

        await showPage();
        for (final label in ['血压', '心电', '血糖', '体成分', '血液成分']) {
          expect(find.text(label), findsNothing);
        }
        expect(find.text('心率'), findsWidgets);
        expect(
          controller.healthRecords,
          hasLength(HomeHealthCardLayout.defaultOrder.length),
        );
        _setRingMetrics(controller, {HealthMetric.hrv});
        await showPage();
        expect(find.text('心率'), findsNothing);
        expect(controller.homeHealthCardMetrics, [HealthMetric.hrv]);
        expect(find.text('压力'), findsNothing);
        _setRingMetrics(controller, {HealthMetric.hrv, HealthMetric.stress});
        await showPage();
        expect(find.text('心率变异性（HRV）'), findsWidgets);
        expect(find.text('压力'), findsWidgets);
        expect(controller.homeHealthCardMetrics, [
          HealthMetric.hrv,
          HealthMetric.stress,
        ]);
        if (page == 'home') {
          for (final metric in ['hrv', 'stress']) {
            expect(
              find.byKey(ValueKey('home-health-card-$metric')),
              findsOneWidget,
            );
          }
        }
        expect(
          controller.healthRecords,
          hasLength(HomeHealthCardLayout.defaultOrder.length),
        );
      },
    );
  }

  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    testWidgets(
      'QRing $platform opens HRV and stress from home and all data without requiring a measurement',
      (tester) async {
        final readOnly = ReadOnlyHealthFeatures()
          ..replace({
            HealthMetric.hrv,
            HealthMetric.stress,
          }, const Duration(minutes: 5));
        final c =
            _controller(
                MemorySessionVault(),
                policy: WellnessReleasePolicy(
                  enabled: platform == TargetPlatform.iOS,
                  readOnlyFeatures: readOnly,
                ),
              )
              ..connectedDevice = const DeviceInfo(id: 'qring:AA', name: 'R21')
              ..deviceCapabilityState = DeviceCapabilityState.ready
              ..capabilities = const DeviceCapabilities(
                metrics: {HealthMetric.hrv, HealthMetric.stress},
                manualMetrics: {},
              );
        addTearDown(c.dispose);
        await tester.binding.setSurfaceSize(const Size(360, 780));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await tester.pumpWidget(
          MaterialApp(
            theme: buildSaydianTheme().copyWith(platform: platform),
            home: Scaffold(body: DashboardPage(controller: c)),
          ),
        );
        await tester.pumpAndSettle();
        Future<void> open(Finder target, HealthMetric metric) async {
          await tester.ensureVisible(target);
          await tester.pumpAndSettle();
          await tester.tap(target);
          await tester.pumpAndSettle();
          final detail = find.byType(HealthTrendPage);
          expect(tester.widget<HealthTrendPage>(detail).metric, metric);
          expect(
            find.byKey(ValueKey('health-measure-${metric.wireName}')),
            findsNothing,
          );
          expect(c.latestByMetric[metric], isNull);
          Navigator.of(tester.element(detail)).pop();
          await tester.pumpAndSettle();
        }

        for (final metric in [HealthMetric.hrv, HealthMetric.stress]) {
          await open(
            find.byKey(ValueKey('home-health-card-${metric.wireName}')),
            metric,
          );
        }
        await tester.ensureVisible(find.text('全部数据'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('全部数据'));
        await tester.pumpAndSettle();
        expect(find.byType(AllHealthDataPage), findsOneWidget);
        expect(find.text('暂无测量记录'), findsNWidgets(2));
        await open(find.text('心率变异性（HRV）'), HealthMetric.hrv);
        await open(find.text('压力'), HealthMetric.stress);
        readOnly.close();
        if (platform == TargetPlatform.iOS) {
          expect(c.homeHealthCardMetrics, isEmpty);
        }
        _setRingMetrics(c, {HealthMetric.heartRate});
        expect(c.shouldShowHealthMetric(HealthMetric.stress), isFalse);
        expect(c.shouldShowHealthMetric(HealthMetric.hrv), isFalse);
      },
    );
  }

  testWidgets(
    'QRing HRV and stress retain the full reading time at 2x on a small phone',
    (tester) async {
      final c = _controller(MemorySessionVault());
      addTearDown(c.dispose);
      await tester.binding.setSurfaceSize(const Size(320, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      _setRingMetrics(c, {HealthMetric.hrv, HealthMetric.stress});
      c.healthRecords = [
        for (final metric in [HealthMetric.hrv, HealthMetric.stress])
          HealthRecord(
            id: 'qa-${metric.wireName}',
            metric: metric,
            measuredAt: DateTime(2026, 12, 10, 19, 23),
            values: const {'value': 48},
            unit: metric.defaultUnit,
            timezone: 'UTC',
            deviceId: c.connectedDevice!.id,
            firmwareVersion: '',
            quality: 'device_reported',
            source: MeasurementSource.wearable,
            rawVersion: 2,
          ),
      ];
      await tester.pumpWidget(
        MaterialApp(
          theme: buildSaydianTheme(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(2)),
            child: child!,
          ),
          home: AllHealthDataPage(controller: c),
        ),
      );
      await tester.pumpAndSettle();
      final times = find.textContaining('12-10 19:23');
      expect(times, findsNWidgets(2));
      for (final element in times.evaluate()) {
        final paragraph = element.findRenderObject()! as RenderParagraph;
        expect(paragraph.didExceedMaxLines, isFalse);
      }
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'iOS edits from all data and keeps layout after restart per member',
    (tester) async {
      final vault = MemorySessionVault();
      Future<AppController> launch(String owner) async {
        final c = _controller(
          vault,
          policy: WellnessReleasePolicy(
            enabled: true,
            readOnlyFeatures: ReadOnlyHealthFeatures()
              ..replace({
                HealthMetric.hrv,
                HealthMetric.bloodOxygen,
              }, const Duration(minutes: 5)),
          ),
        )..session = _session(owner);
        addTearDown(c.dispose);
        _setRingMetrics(c, {
          HealthMetric.heartRate,
          HealthMetric.hrv,
          HealthMetric.bloodOxygen,
        });
        await c.loadHomeHealthCards();
        return c;
      }

      final c = await launch('ios-user');
      final original = c.homeHealthCardMetrics;
      expect(
        original,
        containsAll([HealthMetric.hrv, HealthMetric.bloodOxygen]),
      );
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        MaterialApp(
          theme: buildSaydianTheme().copyWith(platform: TargetPlatform.iOS),
          home: Scaffold(body: DashboardPage(controller: c)),
        ),
      );
      await tester.pumpAndSettle();
      Future<void> tap(Finder target) async {
        await tester.ensureVisible(target);
        await tester.pumpAndSettle();
        await tester.tap(target);
        await tester.pumpAndSettle();
      }

      await tap(find.text('全部数据'));
      await tap(find.byKey(const Key('edit-home-health-cards')));
      final list = tester.widget<ReorderableListView>(
        find.byKey(const Key('home-health-cards-reorder')),
      );
      list.onReorderItem!(original.indexOf(HealthMetric.hrv), 0);
      await tester.pumpAndSettle();
      await tap(
        find.byKey(
          ValueKey('hide-home-card-${HealthMetric.bloodOxygen.wireName}'),
        ),
      );
      await tap(find.byKey(const Key('save-home-health-cards')));
      expect(c.homeHealthCardMetrics.first, HealthMetric.hrv);
      expect(
        c.homeHealthCardMetrics,
        isNot(contains(HealthMetric.bloodOxygen)),
      );
      expect(c.shouldShowHealthMetric(HealthMetric.bloodOxygen), isTrue);
      expect(
        (await launch('ios-user')).homeHealthCardMetrics,
        c.homeHealthCardMetrics,
      );
      expect((await launch('other-user')).homeHealthCardMetrics, original);
      await tap(find.byKey(const Key('edit-home-health-cards')));
      await tap(find.byKey(const Key('reset-home-health-cards')));
      await tap(find.byKey(const Key('save-home-health-cards')));
      expect((await launch('ios-user')).homeHealthCardMetrics, original);
      expect(tester.takeException(), isNull);
    },
  );

  test('defaults and corrupt schema preserve existing card order', () {
    expect(HomeHealthCardLayout().visible, HomeHealthCardLayout.defaultOrder);
    for (final raw in [
      null,
      [],
      {'schemaVersion': 99},
      'bad',
    ]) {
      expect(
        HomeHealthCardLayout.fromJson(raw).visible,
        HomeHealthCardLayout.defaultOrder,
      );
    }
    final layout = HomeHealthCardLayout.fromJson({
      'schemaVersion': 1,
      'order': [
        'blood_oxygen',
        'unknown',
        'blood_oxygen',
        'steps',
        'heart_rate',
      ],
      'hidden': ['stress', 'unknown', 'steps'],
    });
    expect(layout.order.take(2), [
      HealthMetric.bloodOxygen,
      HealthMetric.heartRate,
    ]);
    expect(
      layout.order.toSet().length,
      HomeHealthCardLayout.defaultOrder.length,
    );
    expect(layout.hidden, {HealthMetric.stress});
    expect(HomeHealthCardLayout.fromJson(layout.toJson()).order, layout.order);
  });

  test(
    'reordering subset retains hidden and unavailable metric preferences',
    () {
      final layout = HomeHealthCardLayout().setVisible(
        HealthMetric.stress,
        false,
      );
      final reordered = layout.reorderVisible([
        HealthMetric.bloodOxygen,
        HealthMetric.heartRate,
      ]);
      expect(
        reordered.visible.indexOf(HealthMetric.bloodOxygen),
        lessThan(reordered.visible.indexOf(HealthMetric.heartRate)),
      );
      expect(reordered.hidden, {HealthMetric.stress});
      expect(reordered.order.length, layout.order.length);
      expect(
        layout.reorderVisible([HealthMetric.heartRate, HealthMetric.heartRate]),
        same(layout),
      );
      expect(layout.reorderVisible([HealthMetric.stress]), same(layout));
      expect(layout.setVisible(HealthMetric.stress, true).hidden, isEmpty);
    },
  );

  test('secure persistence is isolated by account and environment', () async {
    FlutterSecureStorage.setMockInitialValues({});
    final first = SecureSessionVault.global(
      storageNamespace: List.filled(64, 'a').join(),
    );
    final otherEnvironment = SecureSessionVault.global(
      storageNamespace: List.filled(64, 'b').join(),
    );
    final layout = HomeHealthCardLayout().setVisible(
      HealthMetric.heartRate,
      false,
    );
    await first.writeHomeHealthCards('synthetic-owner-a', layout);
    expect(
      (await first.readHomeHealthCards('synthetic-owner-a')).hidden,
      layout.hidden,
    );
    expect(
      (await first.readHomeHealthCards('synthetic-owner-b')).hidden,
      isEmpty,
    );
    expect(
      (await otherEnvironment.readHomeHealthCards('synthetic-owner-a')).hidden,
      isEmpty,
    );
    final storage = const FlutterSecureStorage();
    final keys = (await storage.readAll()).keys.toList();
    expect(keys.single.contains('synthetic-owner-a'), isFalse);
    await storage.write(key: keys.single, value: '{bad');
    expect(
      (await first.readHomeHealthCards('synthetic-owner-a')).visible,
      HomeHealthCardLayout.defaultOrder,
    );
  });

  test(
    'save and restart retain layout while account and guest remain separate',
    () async {
      final vault = MemorySessionVault();
      final controller = _controller(vault)..session = _session('a');
      addTearDown(controller.dispose);
      await controller.loadHomeHealthCards();
      final owner = controller.homeHealthCardOwner;
      final draft = HomeHealthCardLayout(
        order: [HealthMetric.bloodOxygen, HealthMetric.heartRate],
      ).setVisible(HealthMetric.heartRate, false);
      expect(
        await controller.saveHomeHealthCards(draft, expectedOwner: owner),
        isTrue,
      );
      final restarted = _controller(vault)..session = _session('a');
      addTearDown(restarted.dispose);
      await restarted.loadHomeHealthCards();
      expect(
        restarted.homeHealthCardLayout.order.first,
        HealthMetric.bloodOxygen,
      );
      expect(restarted.homeHealthCardLayout.hidden, {HealthMetric.heartRate});
      restarted.session = _session('b');
      await restarted.loadHomeHealthCards();
      expect(restarted.homeHealthCardLayout.hidden, isEmpty);
      expect(
        await restarted.saveHomeHealthCards(draft, expectedOwner: owner),
        isFalse,
      );
      restarted.session = null;
      await restarted.loadHomeHealthCards();
      expect(restarted.homeHealthCardLayout.hidden, isEmpty);
    },
  );

  test(
    'failed save retains current layout and late reads cannot overwrite another account',
    () async {
      final failing = _FailingVault();
      final controller = _controller(failing);
      addTearDown(controller.dispose);
      expect(
        await controller.saveHomeHealthCards(
          HomeHealthCardLayout(hidden: HomeHealthCardLayout.defaultOrder),
          expectedOwner: controller.homeHealthCardOwner,
        ),
        isFalse,
      );
      expect(controller.homeHealthCardLayout.hidden, isEmpty);
      final delayed = _DelayedVault();
      final other = _controller(delayed)..session = _session('a');
      addTearDown(other.dispose);
      final pending = other.loadHomeHealthCards();
      other.session = _session('b');
      final second = other.loadHomeHealthCards();
      delayed.reads[1].complete(
        HomeHealthCardLayout(hidden: [HealthMetric.bloodOxygen]),
      );
      await second;
      delayed.reads[0].complete(
        HomeHealthCardLayout(hidden: [HealthMetric.heartRate]),
      );
      await pending;
      expect(other.homeHealthCardLayout.hidden, {HealthMetric.bloodOxygen});
    },
  );

  test('in-flight save cannot change a switched account', () async {
    final vault = _DelayedWriteVault();
    final controller = _controller(vault)..session = _session('a');
    addTearDown(controller.dispose);
    final owner = controller.homeHealthCardOwner;
    final draft = HomeHealthCardLayout(hidden: [HealthMetric.heartRate]);
    final save = controller.saveHomeHealthCards(draft, expectedOwner: owner);
    controller.session = _session('b');
    await controller.loadHomeHealthCards();
    vault.pending.complete();
    expect(await save, isFalse);
    expect(controller.homeHealthCardLayout.hidden, isEmpty);
    expect((await vault.readHomeHealthCards(owner)).hidden, draft.hidden);
  });

  testWidgets('failed save leaves editor open and reports unsaved settings', (
    tester,
  ) async {
    final controller = _controller(_FailingVault());
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildSaydianTheme(),
        home: HomeHealthCardsPage(controller: controller),
      ),
    );
    await tester.tap(find.byKey(const Key('save-home-health-cards')));
    await tester.pumpAndSettle();
    expect(find.text('设置未保存，请重试'), findsOneWidget);
    expect(find.text('编辑首页'), findsOneWidget);
    expect(controller.homeHealthCardLayout.hidden, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'editor cancels draft and saves hidden cards; unavailable metrics stay absent',
    (tester) async {
      final vault = MemorySessionVault();
      final controller = _controller(vault);
      addTearDown(controller.dispose);
      _setRingMetrics(controller, {
        HealthMetric.heartRate,
        HealthMetric.bloodOxygen,
      });
      controller.healthRecords = [
        for (final metric in [HealthMetric.heartRate, HealthMetric.bloodOxygen])
          HealthRecord(
            id: metric.wireName,
            metric: metric,
            measuredAt: DateTime.utc(2026, 10, 8),
            values: {'value': 80},
            unit: metric.defaultUnit,
            timezone: 'UTC',
            deviceId: 'synthetic',
            firmwareVersion: '',
            quality: 'valid',
            source: MeasurementSource.wearable,
            rawVersion: 1,
          ),
      ];
      await tester.pumpWidget(
        MaterialApp(
          theme: buildSaydianTheme(),
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => HomeHealthCardsPage(controller: controller),
                  ),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('edit-home-card-stress')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('hide-home-card-heart_rate')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('show-home-card-heart_rate')),
        findsOneWidget,
      );
      expect(controller.homeHealthCardLayout.hidden, isEmpty);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(controller.homeHealthCardLayout.hidden, isEmpty);
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      final reorder = tester.widget<ReorderableListView>(
        find.byKey(const Key('home-health-cards-reorder')),
      );
      reorder.onReorderItem!(0, 1);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('hide-home-card-heart_rate')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('save-home-health-cards')));
      await tester.pumpAndSettle();
      expect(controller.homeHealthCardLayout.hidden, {HealthMetric.heartRate});
      expect(controller.homeHealthCardMetrics, [HealthMetric.bloodOxygen]);
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('show-home-card-heart_rate')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('save-home-health-cards')));
      await tester.pumpAndSettle();
      expect(controller.homeHealthCardMetrics, [
        HealthMetric.bloodOxygen,
        HealthMetric.heartRate,
      ]);
      expect(controller.healthRecords.length, 2);
    },
  );

  testWidgets(
    'homepage all-hidden empty state and editor render on narrow enlarged screen',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 780));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final controller = _controller(MemorySessionVault());
      addTearDown(controller.dispose);
      _setRingMetrics(controller, {HealthMetric.heartRate});
      controller.healthRecords = [
        HealthRecord(
          id: 'synthetic',
          metric: HealthMetric.heartRate,
          measuredAt: DateTime.utc(2026, 10, 8),
          values: {'value': 72},
          unit: 'bpm',
          timezone: 'UTC',
          deviceId: 'synthetic',
          firmwareVersion: '',
          quality: 'valid',
          source: MeasurementSource.wearable,
          rawVersion: 1,
        ),
      ];
      controller.homeHealthCardLayout = HomeHealthCardLayout(
        hidden: HomeHealthCardLayout.defaultOrder,
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: buildSaydianTheme(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(1.5)),
            child: child!,
          ),
          home: Scaffold(body: DashboardPage(controller: controller)),
        ),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const Key('edit-home-health-cards')),
      );
      await tester.pumpAndSettle();
      expect(find.text('添加首页卡片'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('home-health-card-heart_rate')),
        findsNothing,
      );
      await tester.tap(find.byKey(const Key('edit-home-health-cards')));
      await tester.pumpAndSettle();
      expect(find.text('编辑首页'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('show-home-card-heart_rate')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );
}

class _FailingVault extends MemorySessionVault {
  @override
  Future<void> writeHomeHealthCards(
    String owner,
    HomeHealthCardLayout layout,
  ) async => throw StateError('synthetic failure');
}

class _DelayedVault extends MemorySessionVault {
  final reads = <Completer<HomeHealthCardLayout>>[];
  @override
  Future<HomeHealthCardLayout> readHomeHealthCards(String owner) {
    final pending = Completer<HomeHealthCardLayout>();
    reads.add(pending);
    return pending.future;
  }
}

class _DelayedWriteVault extends MemorySessionVault {
  final pending = Completer<void>();
  @override
  Future<void> writeHomeHealthCards(
    String owner,
    HomeHealthCardLayout layout,
  ) async {
    await pending.future;
    await super.writeHomeHealthCards(owner, layout);
  }
}
