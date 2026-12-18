import 'support/home_actions.dart';
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:saydian_app/domain/feature_models.dart';
import 'package:saydian_app/domain/models.dart';
import 'package:saydian_app/domain/read_only_health_features.dart';
import 'package:saydian_app/domain/wearable_sync_result.dart';
import 'package:saydian_app/domain/wellness_release_policy.dart';
import 'package:saydian_app/l10n/generated/app_localizations.dart';
import 'package:saydian_app/services/api_client.dart';
import 'package:saydian_app/services/app_controller.dart';
import 'package:saydian_app/services/local_health_store.dart';
import 'package:saydian_app/services/secure_vault.dart';
import 'package:saydian_app/services/wearable_bridge.dart';
import 'package:saydian_app/ui/app_theme.dart';
import 'package:saydian_app/ui/u19_device_page.dart';
import 'package:saydian_app/ui/brand_assets.dart';
import 'package:saydian_app/ui/health_trend_page.dart';
import 'package:saydian_app/ui/pages.dart';
import 'package:saydian_app/ui/prototype_pages.dart';
import 'package:saydian_app/ui/shop_pages.dart' show ShopHomePage;
import 'package:saydian_app/ui/widgets/safe_network_image.dart';

void main() {
  for (final entry in const {
    'R8': 'qring',
    'R8 Pro': 'qring',
    'R21': 'qring',
    'R22': 'qring',
    'R7C': 'qring',
    'R7': 'coolwear',
    'R7y': 'coolwear',
    'R7 Pro': 'coolwear',
    'R7 Ultra': 'coolwear',
    'HR05': 'coolwear',
    'U19S': 'urion',
  }.entries) {
    testWidgets('${entry.key} keeps its own device interface', (tester) async {
      final app =
          AppController(
              MemorySessionVault(),
              _NoopApi(),
              MemoryHealthStore(),
              _NoopWearable(),
            )
            ..connectedDevice = DeviceInfo(
              id: '${entry.value}:test-device',
              name: entry.key,
            )
            ..capabilities = const DeviceCapabilities(
              metrics: {},
              features: {DeviceFeature.findWatch},
              integratedFeatures: {DeviceFeature.findWatch},
            );
      addTearDown(app.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: DeviceFeaturePage(
            controller: app,
            feature: DeviceFeature.findWatch,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.byType(U19DevicePage),
        entry.value == 'urion' ? findsOneWidget : findsNothing,
      );
      expect(tester.takeException(), isNull);
    });
  }

  test(
    'U19 completed BP stage and missing-result failure end only the owned wait',
    () async {
      final wearable = _EventMeasurementWearable();
      final app = _measurementController(wearable);
      addTearDown(app.dispose);
      addTearDown(wearable.close);
      await app.initialize();
      app.connectedDevice = const DeviceInfo(
        id: 'urion:test-watch',
        name: 'U19S',
      );
      app.capabilities = const DeviceCapabilities(
        metrics: {HealthMetric.bloodPressure},
        manualMetrics: {HealthMetric.bloodPressure},
        stoppableManualMetrics: {},
      );
      expect(await app.startMeasurement(HealthMetric.bloodPressure), isTrue);
      Map<String, Object?> data(String code, DateTime at) => {
        'code': code,
        'metric': 'blood_pressure',
        'deviceId': 'urion:test-watch',
        'measurementStartedAt': at.toIso8601String(),
      };
      wearable.emit(
        WearableEvent(
          type: 'measurementProgress',
          payload: {
            ...data('', DateTime.now()),
            'deviceState': 'READING_RESULT',
          },
        ),
      );
      expect(app.measurementAwaitingResult, isTrue);
      wearable.emit(
        WearableEvent(
          type: 'error',
          payload: data(
            'BLOOD_PRESSURE_RESULT_MISSING',
            DateTime.now().subtract(const Duration(days: 1)),
          ),
        ),
      );
      expect(app.activeMeasurementMetric, HealthMetric.bloodPressure);
      wearable.emit(
        WearableEvent(
          type: 'error',
          payload: data('BLOOD_PRESSURE_RESULT_MISSING', DateTime.now()),
        ),
      );
      expect(app.activeMeasurementMetric, isNull);
      expect(app.measurementAwaitingResult, isFalse);
      expect(app.measurementErrorMessage, contains('手表已测完'));
      expect(app.healthRecords, isEmpty);
      expect(wearable.stops, 0);
    },
  );
  // Legacy page hosts deliberately retain Chinese copy. DateFormat now uses
  // the explicit page locale rather than a hard-coded numeric pattern.
  setUpAll(() => initializeDateFormatting('zh_Hans'));

  for (final scale in [1.0, 2.0]) {
    testWidgets('332dp device name stays on one visible line at scale $scale', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(332, 740);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final controller =
          AppController(
              MemorySessionVault(),
              _NoopApi(),
              MemoryHealthStore(),
              _NoopWearable(),
            )
            ..connectedDevice = const DeviceInfo(
              id: 'coolwear:synthetic',
              name: 'SD-RING-R7 Ultra',
            );
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        MaterialApp(
          theme: buildSaydianTheme(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: Scaffold(body: DevicePage(controller: controller)),
        ),
      );
      await tester.pumpAndSettle();
      final paragraph = tester.renderObject<RenderParagraph>(
        find.byKey(const Key('device-overview-name')),
      );
      expect(
        paragraph.getBoxesForSelection(
          TextSelection(
            baseOffset: 0,
            extentOffset: paragraph.text.toPlainText().length,
          ),
        ),
        hasLength(1),
      );
      expect(paragraph.didExceedMaxLines, isFalse);
      final bounds = tester.getRect(
        find.byKey(const Key('device-overview-name')),
      );
      expect(bounds.left, greaterThanOrEqualTo(16));
      expect(bounds.right, lessThanOrEqualTo(316));
      expect(tester.takeException(), isNull);
    });
  }
  testWidgets(
    'shell hides a diagnostic and preserves the next actionable error',
    (tester) async {
      final controller = AppController(
        MemorySessionVault(),
        _NoopApi(),
        MemoryHealthStore(),
        _NoopWearable(),
      )..isBooting = false;
      addTearDown(controller.dispose);
      Widget host() => MaterialApp(
        theme: buildSaydianTheme(),
        home: AppShell(controller: controller),
      );
      controller.errorMessage = 'HTTP 503: unsafe_fixture_trace';
      await tester.pumpWidget(host());
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.textContaining('unsafe_fixture_trace'), findsNothing);
      expect(find.text('操作未完成，请重试'), findsOneWidget);
      controller.errorMessage = 'AI_PROVIDER_AUTH';
      WidgetsBinding.instance.addPostFrameCallback((_) {
        controller.errorMessage = '请先打开手机蓝牙';
      });
      await tester.pumpWidget(host());
      expect(controller.errorMessage, '请先打开手机蓝牙');
      await tester.pumpWidget(host());
      await tester.pumpAndSettle();
      expect(find.text('请先打开手机蓝牙'), findsOneWidget);
      expect(find.text('AI_PROVIDER_AUTH'), findsNothing);
    },
  );

  for (final example in <(String, Map<String, Object?>, String)>[
    ('canonical', {'memberNo': '29', 'promo_code': '30'}, '29'),
    ('legacy', {'promo_code': 30}, '30'),
    ('missing', {}, '--'),
    ('invalid', {'memberNo': 'synthetic-uuid', 'promo_code': '00'}, '--'),
  ]) {
    testWidgets('care member ID on my page uses ${example.$1} profile number', (
      tester,
    ) async {
      final controller = AppController(
        MemorySessionVault(),
        _NoopApi(),
        MemoryHealthStore(),
        _NoopWearable(),
      );
      addTearDown(controller.dispose);
      controller.session = Session(
        accessToken: 'synthetic',
        refreshToken: '',
        expiresAt: DateTime.utc(2030),
        memberId: 'synthetic-owner-uuid',
        accountKey: 'global:synthetic-owner-uuid',
        displayName: 'Synthetic',
      );
      controller.memberProfile = example.$2;
      await tester.pumpWidget(
        MaterialApp(
          theme: buildSaydianTheme(),
          home: Scaffold(body: SettingsPage(controller: controller)),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('synthetic-owner-uuid'), findsNothing);
      expect(
        find.textContaining(RegExp('(?:ID|编号).*${RegExp.escape(example.$3)}')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });
  }

  for (final viewport in const [
    (width: 360.0, scale: 1.0),
    (width: 320.0, scale: 1.0),
    (width: 320.0, scale: 1.5),
    (width: 320.0, scale: 2.0),
  ]) {
    testWidgets(
      'health section stays readable at ${viewport.width}px x${viewport.scale}',
      (tester) async {
        tester.view.physicalSize = Size(viewport.width, 1000);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final controller = AppController(
          MemorySessionVault(),
          _NoopApi(),
          MemoryHealthStore(),
          _NoopWearable(),
        );
        addTearDown(controller.dispose);
        await tester.pumpWidget(
          MaterialApp(
            theme: buildSaydianTheme(),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(viewport.scale)),
              child: child!,
            ),
            home: AppShell(controller: controller),
          ),
        );
        await tester.pumpAndSettle();
        final title = find.text('健康数据');
        await tester.ensureVisible(title);
        await tester.pumpAndSettle();
        for (final label in ['健康数据', '全部数据']) {
          expect(find.text(label), findsOneWidget);
          expect(
            tester
                .renderObject<RenderParagraph>(find.text(label))
                .didExceedMaxLines,
            isFalse,
            reason: '$label must not be ellipsized',
          );
        }
        expect(tester.takeException(), isNull);
        await tester.tap(find.text('全部数据'));
        await tester.pumpAndSettle();
        expect(find.text('全部健康数据'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'CoolWear RRI detail identifies SDNN and separates auxiliary units',
    (tester) async {
      tester.view.physicalSize = const Size(320, 1100);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final controller = AppController(
        MemorySessionVault(),
        _NoopApi(),
        MemoryHealthStore(),
        _NoopWearable(),
      );
      addTearDown(controller.dispose);
      final record = HealthRecord(
        id: 'synthetic-rri',
        metric: HealthMetric.hrv,
        values: const {
          'value': 42,
          'sdnn': 42,
          'rmssd': 35,
          'rri': 800,
          'pnn': 0,
          'heartRate': 75,
          'validCount': 80,
          'rejectedCount': 0,
          'sdkQuality': 3,
          'sdkFlags': 0,
        },
        unit: 'ms',
        measuredAt: DateTime.utc(2026, 10, 3, 1),
        timezone: '+08:00',
        deviceId: 'coolwear:TEST',
        firmwareVersion: 'test',
        quality: 'device_reported',
        source: MeasurementSource.wearable,
        rawVersion: 2,
        sourceVendor: 'coolwear',
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: buildSaydianTheme(),
          home: HealthRecordDetailPage(controller: controller, record: record),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('HRV 指标：SDNN'), findsOneWidget);
      expect(find.text('平均 NN 间期'), findsOneWidget);
      expect(find.text('42 ms'), findsOneWidget);
      expect(find.text('0 %'), findsOneWidget);
      expect(find.text('75 bpm'), findsOneWidget);
      expect(find.text('sdkFlags'), findsNothing);
      await tester.scrollUntilVisible(find.text('信号质量（1–3）'), 200);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );

  test('commerce is hidden in the default release configuration', () {
    final controller = AppController(
      MemorySessionVault(),
      _NoopApi(),
      MemoryHealthStore(),
      _NoopWearable(),
    );
    addTearDown(controller.dispose);
    expect(controller.commerceEnabled, isFalse);
  });

  testWidgets(
    'home does not suggest sleep sync when history transport is explicitly unavailable',
    (tester) async {
      final controller =
          AppController(
              MemorySessionVault(),
              _NoopApi(),
              MemoryHealthStore(),
              _NoopWearable(),
            )
            ..capabilities = const DeviceCapabilities(
              metrics: {HealthMetric.heartRate},
              supportsHistorySync: false,
            );
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        MaterialApp(
          theme: buildSaydianTheme(),
          home: Scaffold(body: DashboardPage(controller: controller)),
        ),
      );
      await tester.pumpAndSettle();
      final entry = find.byKey(const Key('home-sleep-overview-entry'));
      expect(entry, findsOneWidget);
      expect(find.textContaining('佩戴戒指睡眠后同步'), findsNothing);
      await tester.ensureVisible(entry);
      await tester.tap(entry);
      await tester.pumpAndSettle();
      expect(find.text('最近一次睡眠'), findsOneWidget);
      expect(find.text('0小时0分'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'unmapped history has no placeholder and manual measurement remains',
    (tester) async {
      tester.view.physicalSize = const Size(320, 700);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final controller =
          AppController(
              MemorySessionVault(),
              _NoopApi(),
              MemoryHealthStore(),
              _NoopWearable(),
            )
            ..connectedDevice = const DeviceInfo(
              id: 'coolwear:synthetic',
              name: 'HR01',
            )
            ..capabilities = const DeviceCapabilities(
              metrics: {HealthMetric.heartRate, HealthMetric.bloodOxygen},
              manualMetrics: {HealthMetric.heartRate, HealthMetric.bloodOxygen},
              supportsHistorySync: false,
            );
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        MaterialApp(
          theme: buildSaydianTheme(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(1.5)),
            child: child!,
          ),
          home: Scaffold(body: DevicePage(controller: controller)),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('device-sync-data')), findsNothing);
      expect(find.byKey(const Key('device-sync-diagnostics')), findsNothing);
      expect(find.text('同步诊断与恢复'), findsNothing);
      expect(find.text('此戒指历史同步暂未开放'), findsNothing);
      expect(
        find.byKey(const Key('device-connection-details')),
        findsOneWidget,
      );
      expect(
        controller.capabilities!.supportsManualMeasurement(
          HealthMetric.heartRate,
        ),
        isTrue,
      );
      expect(
        controller.capabilities!.supportsManualMeasurement(
          HealthMetric.bloodOxygen,
        ),
        isTrue,
      );
      expect(tester.takeException(), isNull);

      controller.capabilities = const DeviceCapabilities(metrics: {});
      await tester.pumpWidget(
        MaterialApp(
          theme: buildSaydianTheme(),
          home: Scaffold(body: DevicePage(controller: controller)),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<FilledButton>(find.byKey(const Key('device-sync-data')))
            .onPressed,
        isNotNull,
      );
      expect(find.text('同步数据'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('empty device history finishes without a snackbar', (
    tester,
  ) async {
    final controller = AppController(
      MemorySessionVault(),
      _NoopApi(),
      MemoryHealthStore(),
      _NoopWearable(),
    )..connectedDevice = const DeviceInfo(id: 'qring:synthetic', name: 'R12');
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildSaydianTheme(),
        home: Scaffold(body: DevicePage(controller: controller)),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('device-sync-data')));
    await tester.pumpAndSettle();
    expect(controller.isDeviceSyncing, isFalse);
    expect(controller.syncStatus, isEmpty);
    expect(controller.errorMessage, isNull);
    expect(find.byType(SnackBar), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('U19 sync saves steps but reports an empty BP history', (
    tester,
  ) async {
    final store = MemoryHealthStore();
    final controller = AppController(
      MemorySessionVault(),
      _NoopApi(),
      store,
      _U19ActivityWithoutPressure(),
    )..connectedDevice = const DeviceInfo(id: 'urion:synthetic', name: 'U19M');
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildSaydianTheme(),
        home: Scaffold(body: DevicePage(controller: controller)),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('device-sync-data')));
    await tester.pumpAndSettle();

    expect((await store.recent()).single.values['value'], 42);
    expect(find.text('本次未从手表读到血压记录'), findsOneWidget);
    expect(find.text('数据同步完成'), findsNothing);
    expect(controller.isDeviceHistorySyncing, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('U19 history read failure follows the English UI locale', (
    tester,
  ) async {
    final controller = AppController(
      MemorySessionVault(),
      _NoopApi(),
      MemoryHealthStore(),
      _DeviceReadFailureWearable(),
    )..connectedDevice = const DeviceInfo(id: 'urion:synthetic', name: 'U19M');
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: Scaffold(body: DevicePage(controller: controller)),
      ),
    );
    await tester.tap(find.byKey(const Key('device-sync-data')));
    await tester.pumpAndSettle();

    expect(
      find.text('Device connected. Could not read data. Try again shortly.'),
      findsOneWidget,
    );
    expect(find.text('设备已连接，但数据读取失败，请稍后重试'), findsNothing);
    expect(controller.isDeviceHistorySyncing, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('connected pending initialization retains safe sync recovery', (
    tester,
  ) async {
    final controller = _PendingInitializationController()
      ..connectedDevice = const DeviceInfo(id: 'qring:synthetic', name: 'R8')
      ..capabilities = const DeviceCapabilities(
        metrics: {},
        supportsHistorySync: false,
      );
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildSaydianTheme(),
        home: Scaffold(body: DevicePage(controller: controller)),
      ),
    );
    await tester.pump();
    expect(find.byKey(const Key('device-sync-data')), findsOneWidget);
    expect(find.text('恢复同步'), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(find.byKey(const Key('device-sync-data')))
          .onPressed,
      isNotNull,
    );
    expect(find.byKey(const Key('device-reconnect')), findsNothing);
    expect(find.text('重新连接'), findsNothing);
    expect(controller.isRingInitializationPending, isTrue);
    expect(controller.reconnects, 0);
    expect(find.textContaining('首次绑定'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'connected ring retains a usable sync retry while history proof is pending',
    (tester) async {
      final controller = _PendingInitializationController()
        ..connectedDevice = const DeviceInfo(id: 'qring:synthetic', name: 'R8')
        ..capabilities = const DeviceCapabilities(
          metrics: {},
          supportsHistorySync: true,
        );
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        MaterialApp(
          theme: buildSaydianTheme(),
          home: Scaffold(body: DevicePage(controller: controller)),
        ),
      );
      await tester.pump();
      expect(find.byKey(const Key('device-sync-data')), findsOneWidget);
      expect(find.byKey(const Key('device-reconnect')), findsNothing);
      final button = tester.widget<FilledButton>(
        find.byKey(const Key('device-sync-data')),
      );
      expect(button.onPressed, isNotNull);
      await tester.tap(find.byKey(const Key('device-sync-data')));
      expect(controller.syncRequests, 1);
      expect(controller.reconnects, 0);
    },
  );

  testWidgets(
    'disconnected pending initialization retains a usable reconnect action',
    (tester) async {
      final controller = _PendingInitializationController()
        ..rememberedDevice = const DeviceInfo(id: 'qring:synthetic', name: 'R8')
        ..capabilities = const DeviceCapabilities(
          metrics: {},
          supportsHistorySync: false,
        );
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        MaterialApp(
          theme: buildSaydianTheme(),
          home: Scaffold(body: DevicePage(controller: controller)),
        ),
      );
      await tester.pump();
      expect(find.byKey(const Key('device-sync-data')), findsNothing);
      expect(find.byKey(const Key('device-reconnect')), findsOneWidget);
      expect(find.text('重新连接'), findsOneWidget);
      final button = tester.widget<OutlinedButton>(
        find.byKey(const Key('device-reconnect')),
      );
      expect(button.onPressed, isNotNull);
      await tester.tap(find.byKey(const Key('device-reconnect')));
      expect(controller.reconnects, 1);
      expect(find.textContaining('首次绑定'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'device overview keeps binding diagnostics private and sync legible',
    (tester) async {
      tester.view.physicalSize = const Size(320, 700);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final controller = AppController(
        MemorySessionVault(),
        _NoopApi(),
        MemoryHealthStore(),
        _NoopWearable(),
      )..connectedDevice = const DeviceInfo(id: 'qring:synthetic', name: 'R21');
      addTearDown(controller.dispose);
      for (final status in [
        '首次绑定记录暂未确认，未清空戒指数据',
        '首次绑定，正在清空戒指历史数据',
        '恢复出厂指令已发送，重连后将初始化设置；结果待确认',
        '已有绑定记录，保留戒指数据',
      ]) {
        controller.firstRingBindingStatus = status;
        await tester.pumpWidget(
          MaterialApp(
            theme: buildSaydianTheme(),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: const TextScaler.linear(1.5)),
              child: child!,
            ),
            home: Scaffold(body: DevicePage(controller: controller)),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text(status), findsNothing);
        expect(
          find.byKey(const Key('first-ring-binding-status')),
          findsNothing,
        );
        expect(find.text('同步数据'), findsOneWidget);
        final button = tester.widget<FilledButton>(
          find.byKey(const Key('device-sync-data')),
        );
        final disabled = <WidgetState>{WidgetState.disabled};
        final foreground = button.style!.foregroundColor!.resolve(disabled)!;
        final background = button.style!.backgroundColor!.resolve(disabled)!;
        final contrast =
            (background.computeLuminance() + 0.05) /
            (foreground.computeLuminance() + 0.05);
        expect(contrast, greaterThanOrEqualTo(3));
        expect(tester.takeException(), isNull);
      }
    },
  );

  testWidgets('home avatar and greeting follow saved personal profile', (
    tester,
  ) async {
    final api = _EditableProfileApi();
    final controller = AppController(
      MemorySessionVault(),
      api,
      MemoryHealthStore(),
      _NoopWearable(),
    );
    addTearDown(controller.dispose);
    controller.session = Session(
      accessToken: 'test-token',
      refreshToken: 'test-refresh',
      expiresAt: DateTime.now().add(const Duration(days: 1)),
      memberId: 'test-member',
      displayName: '登录名',
    );
    await controller.refreshMemberProfile();
    await tester.pumpWidget(
      MaterialApp(
        theme: buildSaydianTheme(),
        home: Scaffold(body: DashboardPage(controller: controller)),
      ),
    );
    expect(find.text('你好，登录名'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const Key('dashboard-profile-avatar')),
        matching: find.byType(SaydianBrandMark),
      ),
      findsOneWidget,
    );

    final saved = await controller.saveMemberProfile(
      nickname: '新昵称',
      gender: 1,
      birthday: '1990-01-01',
      height: 170,
      weight: 65,
      avatarFilePath: '/test/new-avatar.png',
    );
    expect(saved, isTrue);
    await tester.pump();
    expect(find.text('你好，新昵称'), findsOneWidget);
    final homeAvatar = tester.widget<SafeNetworkImage>(
      find.descendant(
        of: find.byKey(const Key('dashboard-profile-avatar')),
        matching: find.byType(SafeNetworkImage),
      ),
    );
    expect(
      (homeAvatar.image as SafeNetworkImageProvider).url,
      _EditableProfileApi.uploadedAvatarUrl,
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: buildSaydianTheme(),
        home: Scaffold(body: SettingsPage(controller: controller)),
      ),
    );
    expect(find.text('新昵称'), findsOneWidget);
    final profileAvatar = tester.widget<SafeNetworkImage>(
      find.descendant(
        of: find.byKey(const Key('profile-header-card')),
        matching: find.byType(SafeNetworkImage),
      ),
    );
    expect(
      (profileAvatar.image as SafeNetworkImageProvider).url,
      _EditableProfileApi.uploadedAvatarUrl,
    );

    api.profile = {'nickname': ' ', 'head_portrait': ''};
    await controller.refreshMemberProfile();
    await tester.pumpWidget(
      MaterialApp(
        theme: buildSaydianTheme(),
        home: Scaffold(body: DashboardPage(controller: controller)),
      ),
    );
    expect(find.text('你好，登录名'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const Key('dashboard-profile-avatar')),
        matching: find.byType(SaydianBrandMark),
      ),
      findsOneWidget,
    );
  });

  test('Say Ring avatar-only save reads back the new URL', () async {
    final api = _AvatarOnlyGlobalApi();
    final controller = AppController(
      MemorySessionVault(),
      api,
      MemoryHealthStore(),
      _NoopWearable(),
    );
    addTearDown(controller.dispose);
    controller.session = Session(
      accessToken: 'test-token',
      refreshToken: 'test-refresh',
      expiresAt: DateTime.now().add(const Duration(days: 1)),
      memberId: 'test-member',
      displayName: '测试用户',
    );

    expect(await controller.saveMemberAvatar('/test/avatar.jpg'), isTrue);
    expect(api.savedUrl, _AvatarOnlyGlobalApi.uploadedAvatarUrl);
    expect(
      controller.memberProfile['head_portrait'],
      _AvatarOnlyGlobalApi.uploadedAvatarUrl,
    );

    api.persistAvatar = false;
    expect(await controller.saveMemberAvatar('/test/avatar2.jpg'), isFalse);
    expect(controller.errorMessage, contains('读取不一致'));
  });

  test(
    'Say Ring profile and avatar save also requires avatar readback',
    () async {
      final api = _AvatarOnlyGlobalApi()..persistAvatar = false;
      final controller = AppController(
        MemorySessionVault(),
        api,
        MemoryHealthStore(),
        _NoopWearable(),
      );
      addTearDown(controller.dispose);
      controller.session = Session(
        accessToken: 'test-token',
        refreshToken: 'test-refresh',
        expiresAt: DateTime.now().add(const Duration(days: 1)),
        memberId: 'test-member',
        displayName: '测试用户',
      );

      expect(
        await controller.saveMemberProfile(
          nickname: '测试用户',
          gender: 1,
          birthday: '1990-01-01',
          height: 170,
          weight: 65,
          avatarFilePath: '/test/avatar.jpg',
        ),
        isFalse,
      );
      expect(controller.errorMessage, contains('读取不一致'));
      api.persistAvatar = true;
      expect(
        await controller.saveMemberProfile(
          nickname: '测试用户',
          gender: 1,
          birthday: '1990-01-01',
          height: 170,
          weight: 65,
          avatarFilePath: '/test/avatar.jpg',
        ),
        isTrue,
      );
    },
  );

  testWidgets('Say Ring care entry has a single title bar', (tester) async {
    final controller = AppController(
      MemorySessionVault(),
      _AvatarOnlyGlobalApi(),
      MemoryHealthStore(),
      _NoopWearable(),
    );
    addTearDown(controller.dispose);
    controller.session = Session(
      accessToken: 'test-token',
      refreshToken: 'test-refresh',
      expiresAt: DateTime.now().add(const Duration(days: 1)),
      memberId: 'test-member',
      displayName: '测试用户',
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: buildSaydianTheme(),
        home: Scaffold(body: DashboardPage(controller: controller)),
      ),
    );
    await tester.tap(find.text('远程关爱'));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('global-care-page')), findsOneWidget);
    expect(find.byType(AppBar), findsOneWidget);
  });

  testWidgets('Say Ring About page does not repeat its brand heading', (
    tester,
  ) async {
    final controller = AppController(
      MemorySessionVault(),
      _AvatarOnlyGlobalApi(),
      MemoryHealthStore(),
      _NoopWearable(),
    );
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildSaydianTheme(),
        home: AboutSaydianPage(controller: controller),
      ),
    );
    await tester.pump();

    expect(find.text('Say Ring 健康'), findsNothing);
    expect(find.byType(SaydianBrandLockup), findsOneWidget);
  });

  testWidgets('iOS permissions show only available Say Ring uses', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    try {
      final controller = AppController(
        MemorySessionVault(),
        _AvatarOnlyGlobalApi(),
        MemoryHealthStore(),
        _NoopWearable(),
      );
      addTearDown(controller.dispose);
      controller.session = Session(
        accessToken: 'test-token',
        refreshToken: 'test-refresh',
        expiresAt: DateTime.now().add(const Duration(days: 1)),
        memberId: 'test-member',
        displayName: '测试用户',
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: buildSaydianTheme(),
          home: PermissionManagementPage(controller: controller),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('蓝牙'), findsOneWidget);
      expect(find.text('位置（户外运动轨迹）'), findsOneWidget);
      expect(find.text('相册（修改头像）'), findsNothing);
      expect(find.text('相机（戒指遥控拍照）'), findsNothing);
      expect(find.text('通知'), findsNothing);
      expect(find.text('未允许'), findsNothing);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets(
    'iOS permission rows reflect real plugin status, not device names',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      try {
        const permissionsChannel = MethodChannel(
          'flutter.baseflow.com/permissions/methods',
        );
        final checked = <int>[];
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          permissionsChannel,
          (call) async {
            if (call.method == 'checkPermissionStatus') {
              checked.add(call.arguments as int);
              // Actual channel enum: Bluetooth=21, locationWhenInUse=5.
              return call.arguments == 21 ? 1 : 0;
            }
            throw StateError(
              'Read-only permission test must not request access',
            );
          },
        );
        addTearDown(() {
          debugDefaultTargetPlatformOverride = null;
          tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
            permissionsChannel,
            null,
          );
        });
        final controller = AppController(
          MemorySessionVault(),
          _NoopApi(),
          MemoryHealthStore(),
          _NoopWearable(),
        );
        addTearDown(controller.dispose);
        await tester.pumpWidget(
          MaterialApp(
            theme: buildSaydianTheme(),
            home: PermissionManagementPage(controller: controller),
          ),
        );
        await tester.pumpAndSettle();
        expect(checked, [21, 5, 1]);
        final bluetooth = find.ancestor(
          of: find.text('蓝牙'),
          matching: find.byType(ListTile),
        );
        final location = find.ancestor(
          of: find.text('位置（户外运动轨迹）'),
          matching: find.byType(ListTile),
        );
        expect(
          find.descendant(of: bluetooth, matching: find.text('已允许')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: location, matching: find.text('未允许')),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    },
  );

  for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
    testWidgets('camera permission survives a late $platform handshake', (
      tester,
    ) async {
      debugDefaultTargetPlatformOverride = platform;
      try {
        const channel = MethodChannel(
          'flutter.baseflow.com/permissions/methods',
        );
        final checked = <int>[];
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          channel,
          (call) async {
            if (call.method != 'checkPermissionStatus') {
              throw StateError('Permission inspection must not request access');
            }
            checked.add(call.arguments as int);
            return call.arguments == 1 ? 1 : 0;
          },
        );
        addTearDown(() {
          debugDefaultTargetPlatformOverride = null;
          tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
            channel,
            null,
          );
        });
        final controller = AppController(
          MemorySessionVault(),
          _NoopApi(),
          MemoryHealthStore(),
          _NoopWearable(),
        );
        addTearDown(controller.dispose);
        await tester.pumpWidget(
          MaterialApp(home: PermissionManagementPage(controller: controller)),
        );
        await tester.pumpAndSettle();
        expect(find.text('相机（戒指遥控拍照）'), findsNothing);
        expect(checked.where((permission) => permission == 1), hasLength(1));

        controller.connectedDevice = const DeviceInfo(
          id: 'qring:test-target',
          name: 'R21_TEST',
        );
        controller.capabilities = const DeviceCapabilities(
          metrics: {},
          features: {DeviceFeature.camera},
          integratedFeatures: {DeviceFeature.camera},
        );
        controller.deviceCapabilityState = DeviceCapabilityState.ready;
        controller.notifyListeners();
        await tester.pumpAndSettle();
        final camera = find.ancestor(
          of: find.text('相机（戒指遥控拍照）'),
          matching: find.byType(ListTile),
        );
        expect(camera, findsOneWidget);
        expect(
          find.descendant(of: camera, matching: find.text('已允许')),
          findsOneWidget,
        );
        expect(find.text('状态暂不可读取'), findsNothing);

        controller.connectedDevice = null;
        controller.capabilities = null;
        controller.deviceCapabilityState = DeviceCapabilityState.disconnected;
        controller.notifyListeners();
        await tester.pumpAndSettle();
        expect(find.text('相机（戒指遥控拍照）'), findsNothing);
        expect(checked.where((permission) => permission == 1), hasLength(1));
        expect(tester.takeException(), isNull);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });
  }

  for (final enabled in [false, true]) {
    testWidgets('commerce visibility $enabled covers all external entry points', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final controller = AppController(
        MemorySessionVault(),
        _NoopApi(),
        MemoryHealthStore(),
        _NoopWearable(),
        commerceEnabled: enabled,
      )..enterPreview();
      addTearDown(controller.dispose);
      Future<void> show(Widget page) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: buildSaydianTheme(),
            home: Scaffold(body: page),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }

      await show(DashboardPage(controller: controller));
      expect(find.text('赛电商城'), enabled ? findsOneWidget : findsNothing);
      expect(find.text('远程关爱'), findsOneWidget);
      expect(find.text('运动'), findsOneWidget);
      await show(SettingsPage(controller: controller));
      expect(
        find.byKey(const Key('profile-orders-card')),
        enabled ? findsOneWidget : findsNothing,
      );
      expect(
        find.text('登录后可保存健康数据和设备信息'),
        enabled ? findsNothing : findsOneWidget,
      );
      await show(AccountSettingsPage(controller: controller));
      expect(find.text('收货地址'), enabled ? findsOneWidget : findsNothing);
      expect(find.text('个人资料'), findsOneWidget);
      await show(DeviceSearchPage(controller: controller));
      expect(
        find.byKey(const Key('device-shop-entry')),
        enabled ? findsOneWidget : findsNothing,
      );
      await show(FeedbackPage(controller: controller));
      final dropdown = tester.widget<DropdownButtonFormField<String>>(
        find.byType(DropdownButtonFormField<String>),
      );
      // Inspect the actual rendered dropdown, not a duplicate flag calculation.
      expect(dropdown, isNotNull);
      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();
      expect(find.text('商城订单'), enabled ? findsOneWidget : findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  testWidgets('hidden commerce rejects a stale direct shop entry', (
    tester,
  ) async {
    final controller = AppController(
      MemorySessionVault(),
      _NoopApi(),
      MemoryHealthStore(),
      _NoopWearable(),
    );
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(home: ShopHomePage(controller: controller)),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('commerce-unavailable-page')), findsOneWidget);
    expect(find.byKey(const Key('shop-page')), findsNothing);
    expect(find.byKey(const Key('global-shop-page')), findsNothing);
    expect(controller.errorMessage, isNull);
  });

  test('app theme uses a cool technology palette', () {
    final theme = buildSaydianTheme();

    expect(theme.colorScheme.primary, SaydianColors.techBlue);
    expect(theme.scaffoldBackgroundColor, SaydianColors.canvas);
    expect(SaydianColors.brandRed, SaydianColors.techBlue);
    expect(SaydianColors.brandGold, SaydianColors.techCyan);
    expect(SaydianColors.brandRed, isNot(SaydianColors.danger));
    expect(
      theme.navigationBarTheme.iconTheme?.resolve({
        WidgetState.selected,
      })?.color,
      SaydianColors.techBlue,
    );
    expect(theme.navigationBarTheme.indicatorColor, SaydianColors.techBlueSoft);
    expect(saydianSoftGradient.colors, const [
      Color(0xFFEAF5F2),
      SaydianColors.canvas,
      SaydianColors.techCyanSoft,
    ]);
    expect(saydianPanelGradient.colors, const [
      Colors.white,
      Color(0xFFF1F8F7),
    ]);
  });

  testWidgets('home mini chart does not duplicate its parent empty status', (
    tester,
  ) async {
    final controller = AppController(
      MemorySessionVault(),
      _NoopApi(),
      MemoryHealthStore(),
      _NoopWearable(),
    );
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: HealthMetricMiniChart(
          controller: controller,
          metric: HealthMetric.heartRate,
          color: Colors.red,
          showEmptyLabel: false,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(Text), findsNothing);
    expect(find.byType(LineChart), findsNothing);
  });

  testWidgets(
    'commerce-enabled three-tab shell keeps the existing shop flows',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final controller = AppController(
        MemorySessionVault(),
        _NoopApi(),
        MemoryHealthStore(),
        _NoopWearable(),
        commerceEnabled: true,
      )..enterPreview();
      controller.connectedDevice = const DeviceInfo(
        id: 'fixture-ring',
        name: 'Confirmed test ring',
      );
      controller.deviceCapabilityState = DeviceCapabilityState.ready;
      controller.capabilities = const DeviceCapabilities(
        metrics: {HealthMetric.heartRate},
        manualMetrics: {},
      );
      controller.healthRecords = [_historicalHeartRateRecord()];
      await tester.pumpWidget(
        MaterialApp(
          theme: buildSaydianTheme(),
          home: ListenableBuilder(
            listenable: controller,
            builder: (context, _) => AppShell(controller: controller),
          ),
        ),
      );

      expect(find.byKey(const Key('mind-body-readiness-card')), findsNothing);
      final shortcuts = find.byKey(const Key('dashboard-functions'));
      expect(shortcuts, findsOneWidget);
      expect(find.text('健康百科'), findsNothing);
      final shop = find.byKey(const Key('dashboard-shop'));
      expect(shop, findsOneWidget);
      expect(
        tester.getTopLeft(shop).dy,
        tester.getTopLeft(find.byKey(const Key('dashboard-more'))).dy,
      );
      expect(
        tester.getCenter(shop).dx,
        greaterThan(tester.getCenter(find.text('远程关爱')).dx),
      );
      await expandHomeActions(tester);
      expect(shop, findsOneWidget);
      expect(
        find.descendant(
          of: shortcuts,
          matching: find.byKey(const Key('dashboard-ai-ask')),
        ),
        findsOneWidget,
      );
      expect(
        tester.getBottomLeft(shortcuts).dy,
        lessThan(tester.getTopLeft(find.text('健康数据')).dy),
      );
      final functionDecoration =
          tester
                  .widget<Container>(
                    find.byKey(const Key('dashboard-functions')),
                  )
                  .decoration
              as BoxDecoration;
      expect(functionDecoration.color, Colors.white);
      expect(find.text('远程关爱'), findsOneWidget);
      expect(find.text('健康百科'), findsOneWidget);
      expect(find.text('运动'), findsOneWidget);
      expect(find.text('赛电商城'), findsOneWidget);
      expect(find.text('Say Ring 商城'), findsNothing);
      final shopEntryLabel = tester.widget<Text>(find.text('赛电商城'));
      expect(shopEntryLabel.maxLines, isNull);
      expect(shopEntryLabel.overflow, isNot(TextOverflow.ellipsis));
      expect(
        find.ancestor(of: find.text('赛电商城'), matching: find.byType(FittedBox)),
        findsNothing,
      );

      final navigationBar = tester.widget<NavigationBar>(
        find.byType(NavigationBar),
      );
      expect(navigationBar.destinations, hasLength(3));
      expect(
        navigationBar.destinations.cast<NavigationDestination>().map(
          (destination) => destination.label,
        ),
        ['健康', '设备', '我的'],
      );

      await tester.ensureVisible(find.text('健康百科'));
      await tester.tap(find.text('健康百科'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('article-category-page')), findsOneWidget);
      expect(find.byKey(const Key('article-category-all')), findsOneWidget);
      expect(find.text('心脑健康'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('赛电商城'));
      await tester.tap(find.text('赛电商城'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('shop-page')), findsOneWidget);
      expect(find.text('此功能暂时无法使用，请稍后再试'), findsWidgets);
      await tester.pageBack();
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('全部数据'));
      await tester.tap(find.text('全部数据'));
      await tester.pumpAndSettle();
      expect(find.text('全部健康数据'), findsOneWidget);
      expect(find.byKey(const Key('health-sport-entries')), findsNothing);
      await tester.pageBack();
      await tester.pumpAndSettle();

      expect(find.text('跑步'), findsNothing);
      expect(find.text('步行'), findsNothing);
      expect(find.text('骑行'), findsNothing);
      expect(find.text('徒步'), findsNothing);
      expect(find.text('运动记录'), findsNothing);

      expect(
        find.byKey(const ValueKey('health-metric-heartRate')),
        findsOneWidget,
      );
      for (final metric in const [
        'bloodPressure',
        'bloodOxygen',
        'bodyTemperature',
        'ecg',
        'hrv',
      ]) {
        expect(find.byKey(ValueKey('health-metric-$metric')), findsNothing);
      }
      expect(
        tester
            .getSize(find.byKey(const ValueKey('health-metric-heartRate')))
            .height,
        // 不同记录时区可能使最近一条属于昨日。卡片均需可点击；
        // 仅有真实今日数据才为曲线留空间，详细形态在首页专项测试中覆盖。
        greaterThanOrEqualTo(120),
      );
      expect(
        tester
            .getSize(find.byKey(const ValueKey('health-metric-heartRate')))
            .width,
        greaterThanOrEqualTo(350),
      );
      expect(
        find.byKey(const Key('dashboard-health-card-list')),
        findsOneWidget,
      );
      expect(find.text('健康数据'), findsOneWidget);
      final metricSurface = tester.widget<DecoratedBox>(
        find.byKey(const ValueKey('health-metric-surface-heartRate')),
      );
      final metricDecoration = metricSurface.decoration as BoxDecoration;
      expect(metricDecoration.color, Colors.white);
      expect(metricDecoration.borderRadius, BorderRadius.circular(20));
      expect(
        tester.getSize(find.byKey(const Key('dashboard-health-notice'))).height,
        lessThanOrEqualTo(60),
      );
      expect(
        find.byKey(const ValueKey('health-metric-bloodGlucose')),
        findsNothing,
      );

      await tester.ensureVisible(
        find.byKey(const ValueKey('health-metric-heartRate')),
      );
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('health-metric-heartRate')));
      await tester.pumpAndSettle();
      expect(find.text('心率分析'), findsOneWidget);
      expect(find.byKey(const Key('health-measure-heart_rate')), findsNothing);
      await tester.pageBack();
      await tester.pumpAndSettle();

      // The next assertions exercise the unbound-device page, independently
      // of the confirmed read-only capabilities used by the home checks.
      controller.connectedDevice = null;
      controller.capabilities = null;
      controller.deviceCapabilityState = DeviceCapabilityState.disconnected;
      controller.selectTab(1);
      await tester.pump();
      expect(find.widgetWithText(FilledButton, '开始查找'), findsOneWidget);
      expect(find.byKey(const Key('device-page')), findsOneWidget);
      final emptyDeviceDecoration =
          tester
                  .widget<Container>(
                    find.byKey(const Key('device-empty-card-surface')),
                  )
                  .decoration
              as BoxDecoration;
      expect(emptyDeviceDecoration.color, Colors.white);

      controller.selectTab(2);
      await tester.pump();
      expect(find.byKey(const Key('my-page')), findsOneWidget);
      expect(find.text('我的订单'), findsOneWidget);
      final profileGroup = find.ancestor(
        of: find.byKey(const Key('profile-header-card')),
        matching: find.byType(Card),
      );
      expect(profileGroup, findsOneWidget);
      expect(
        find.descendant(
          of: profileGroup,
          matching: find.byKey(const Key('profile-stat-device')),
        ),
        findsOneWidget,
      );
      expect(
        Theme.of(tester.element(profileGroup)).cardTheme.color,
        Colors.white,
      );
      expect(find.byKey(const Key('profile-orders-card')), findsOneWidget);
      // 新周期入口让下面的快捷操作进入懒加载区，先按真实滚动流程定位。
      await tester.scrollUntilVisible(
        find.byKey(const Key('profile-quick-actions-card')),
        180,
        scrollable: find.descendant(
          of: find.byKey(const Key('my-page')),
          matching: find.byType(Scrollable),
        ),
      );
      expect(
        find.byKey(const Key('profile-quick-actions-card')),
        findsOneWidget,
      );
      await tester.scrollUntilVisible(
        find.byKey(const Key('profile-services-card')),
        260,
        scrollable: find.descendant(
          of: find.byKey(const Key('my-page')),
          matching: find.byType(Scrollable),
        ),
      );
      expect(find.byKey(const Key('profile-services-card')), findsOneWidget);

      for (var tab = 0; tab < 3; tab++) {
        controller.selectTab(tab);
        await tester.pump();
        expect(tester.takeException(), isNull, reason: 'tab $tab overflowed');
      }
    },
  );

  testWidgets('connected device overview uses the unified technology surface', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final controller =
        AppController(
            MemorySessionVault(),
            _NoopApi(),
            MemoryHealthStore(),
            _NoopWearable(),
          )
          ..connectedDevice = const DeviceInfo(id: 'ring-1', name: 'HR01')
          ..deviceCapabilityState = DeviceCapabilityState.ready
          ..capabilities = const DeviceCapabilities(metrics: {});
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(
        theme: buildSaydianTheme(),
        home: Scaffold(body: DevicePage(controller: controller)),
      ),
    );
    await tester.pump();

    final overviewDecoration =
        tester
                .widget<Container>(
                  find.byKey(const Key('device-overview-card')),
                )
                .decoration
            as BoxDecoration;
    expect(overviewDecoration.color, Colors.white);
    expect(find.text('HR01'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('core tabs remain overflow-free at 375 x 812', (tester) async {
    await tester.binding.setSurfaceSize(const Size(375, 812));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final controller = AppController(
      MemorySessionVault(),
      _NoopApi(),
      MemoryHealthStore(),
      _NoopWearable(),
    )..enterPreview();
    controller.connectedDevice = const DeviceInfo(
      id: 'fixture-ring',
      name: 'Confirmed test ring',
    );
    controller.deviceCapabilityState = DeviceCapabilityState.ready;
    controller.capabilities = const DeviceCapabilities(
      metrics: {HealthMetric.heartRate},
    );
    controller.healthRecords = [_historicalHeartRateRecord()];
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(
        theme: buildSaydianTheme(),
        home: ListenableBuilder(
          listenable: controller,
          builder: (context, _) => AppShell(controller: controller),
        ),
      ),
    );

    for (var tab = 0; tab < 3; tab++) {
      controller.selectTab(tab);
      await tester.pump();
      expect(tester.takeException(), isNull, reason: 'tab $tab overflowed');
    }
  });

  testWidgets('dashboard exposes every supported health metric including HRV', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final controller =
        AppController(
            MemorySessionVault(),
            _NoopApi(),
            MemoryHealthStore(),
            _NoopWearable(),
          )
          ..connectedDevice = const DeviceInfo(id: 'et488', name: 'ET488')
          ..deviceCapabilityState = DeviceCapabilityState.ready
          ..capabilities = const DeviceCapabilities(
            metrics: {
              HealthMetric.bloodGlucose,
              HealthMetric.bodyComposition,
              HealthMetric.bloodComposition,
              HealthMetric.sleep,
              HealthMetric.stress,
              HealthMetric.hrv,
            },
          );
    controller.healthRecords = [
      HealthRecord(
        id: 'stored-hrv',
        metric: HealthMetric.hrv,
        values: const {'value': 52},
        unit: 'ms',
        measuredAt: DateTime(2026, 9, 24, 8),
        timezone: '+08:00',
        deviceId: 'et488',
        firmwareVersion: 'test',
        quality: 'device_reported',
        source: MeasurementSource.wearable,
        origin: MeasurementOrigin.watchHistory,
        rawVersion: 1,
      ),
    ];
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(
        theme: buildSaydianTheme(),
        home: Scaffold(body: DashboardPage(controller: controller)),
      ),
    );
    await tester.pump();

    for (final metric in const [
      'bloodGlucose',
      'bodyComposition',
      'bloodComposition',
      'sleep',
      'stress',
      'hrv',
    ]) {
      expect(find.byKey(ValueKey('health-metric-$metric')), findsOneWidget);
    }
    expect(controller.latestByMetric[HealthMetric.hrv]?.values['value'], 52);
    expect(find.byKey(const ValueKey('health-metric-heartRate')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'home sport entry shows activity and four modes before all sports',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(430, 932));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final controller =
          AppController(
              MemorySessionVault(),
              _NoopApi(),
              MemoryHealthStore(),
              _NoopWearable(),
            )
            ..connectedDevice = const DeviceInfo(id: 'hr01', name: 'HR01')
            ..deviceCapabilityState = DeviceCapabilityState.ready
            ..capabilities = DeviceCapabilities(
              metrics: const {
                HealthMetric.steps,
                HealthMetric.distance,
                HealthMetric.calories,
                HealthMetric.sleep,
              },
              sportModes: SportMode.values.toSet(),
              supportsSportPause: true,
            );
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MaterialApp(
          theme: buildSaydianTheme(),
          home: Scaffold(body: DashboardPage(controller: controller)),
        ),
      );
      await tester.pump();

      expect(find.byKey(const Key('health-sport-entries')), findsNothing);
      expect(find.byKey(const Key('dashboard-today-health')), findsOneWidget);
      await tester.ensureVisible(find.text('运动'));
      await tester.tap(find.text('运动'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('sport-overview-page')), findsOneWidget);
      expect(find.byKey(const Key('dashboard-today-health')), findsOneWidget);
      expect(find.byKey(const Key('sport-start-section')), findsOneWidget);
      expect(find.text('开始今日运动'), findsOneWidget);
      expect(find.byKey(const Key('sport-mode-grid')), findsOneWidget);
      expect(
        tester
            .widget<Wrap>(find.byKey(const Key('sport-mode-grid')))
            .children
            .length,
        4,
      );
      await tester.ensureVisible(find.byKey(const Key('sport-mode-more')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('sport-mode-more')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('sport-mode-selection-page')),
        findsOneWidget,
      );
      expect(find.text('全部运动'), findsOneWidget);
      final allGrid = tester.widget<SliverGrid>(
        find.byKey(const Key('all-sport-mode-grid')),
      );
      expect(allGrid.delegate.estimatedChildCount, SportMode.values.length);
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('all-sport-mode-mountaineering')),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('登山'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('compact screens keep the complete sport page usable', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 760));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final controller =
        AppController(
            MemorySessionVault(),
            _NoopApi(),
            MemoryHealthStore(),
            _NoopWearable(),
          )
          ..connectedDevice = const DeviceInfo(id: 'hr01', name: 'HR01')
          ..deviceCapabilityState = DeviceCapabilityState.ready
          ..capabilities = DeviceCapabilities(
            metrics: const {},
            sportModes: SportMode.values.toSet(),
          );
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(
        theme: buildSaydianTheme(),
        home: Scaffold(body: DashboardPage(controller: controller)),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('health-sport-entries')), findsNothing);
    await tester.tap(find.text('运动'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('sport-overview-page')), findsOneWidget);
    expect(find.byKey(const Key('dashboard-today-health')), findsOneWidget);
    await tester.ensureVisible(find.byKey(const Key('sport-mode-more')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('sport-mode-more')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('all-sport-mode-grid')), findsOneWidget);
    expect(find.text('跑步'), findsOneWidget);
    expect(find.text('室内跑'), findsOneWidget);
    expect(find.text('步行'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('all-sport-mode-mountaineering')),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('登山'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('activity overview never labels yesterday values as today', (
    tester,
  ) async {
    final now = DateTime.now();
    final dayStart = DateTime(now.year, now.month, now.day);
    final elapsed = now.difference(dayStart).inMicroseconds;
    HealthRecord steps(String id, DateTime measuredAt, int value) =>
        HealthRecord(
          id: id,
          metric: HealthMetric.steps,
          values: {'value': value},
          unit: '步',
          measuredAt: measuredAt,
          timezone: '+08:00',
          deviceId: 'ring',
          firmwareVersion: 'test',
          quality: 'device_reported',
          source: MeasurementSource.wearable,
          rawVersion: 1,
        );
    final records = [
      steps('old', DateTime(now.year, now.month, now.day - 1, 23), 999),
      steps('legacy', now, 777).copyWith(sourceVendor: 'qring'),
      steps('today', dayStart.add(Duration(microseconds: elapsed ~/ 3)), 155),
      steps(
        'today-later',
        dayStart.add(Duration(microseconds: elapsed * 2 ~/ 3)),
        45,
      ),
    ];
    final store = MemoryHealthStore();
    await store.initialize();
    await store.upsert(records);
    final controller = AppController(
      MemorySessionVault(),
      _NoopApi(),
      store,
      _NoopWearable(),
    )..healthRecords = records;
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(
        theme: buildSaydianTheme(),
        home: SportOverviewPage(controller: controller),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('200'), findsOneWidget);
    expect(find.text('/10000步'), findsOneWidget);
    expect(find.text('999'), findsNothing);
    expect(find.byKey(const Key('sport-start-section')), findsNothing);
    expect(find.text('开始今日运动'), findsNothing);
    expect(find.text('在手机选择运动，佩戴戒指并保持连接'), findsNothing);
    expect(find.textContaining('暂不支持由 App'), findsNothing);
    expect(find.text('运动记录'), findsOneWidget);
    expect(find.byKey(const Key('sport-mode-grid')), findsNothing);
    expect(find.byKey(const Key('all-sport-records')), findsNothing);
  });

  testWidgets('activity total reads the full day beyond the recent cache', (
    tester,
  ) async {
    final now = DateTime.now();
    final start = DateTime(now.year, now.month, now.day);
    final records = List.generate(
      96,
      (slot) => HealthRecord(
        id: 'slot-$slot',
        metric: HealthMetric.steps,
        values: const {'value': 1},
        unit: '步',
        measuredAt: start.add(Duration(minutes: slot * 15)),
        timezone: '+08:00',
        deviceId: 'qring:test',
        firmwareVersion: 'test',
        quality: 'device_reported',
        source: MeasurementSource.wearable,
        sourceVendor: 'qring',
        rawVersion: 2,
      ),
    );
    // 完整日有 96 个真实 15 分钟槽；将接收时钟固定到当日结束，避免 UTC
    // 早间运行时把尚未到达的槽当成合法历史，生产日期校验仍保持不变。
    final store = MemoryHealthStore(
      clock: () => start.add(const Duration(days: 1)),
    );
    await store.initialize();
    await store.upsert(records);
    final controller = AppController(
      MemorySessionVault(),
      _NoopApi(),
      store,
      _NoopWearable(),
    )..healthRecords = records.take(10).toList();
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(
        theme: buildSaydianTheme(),
        home: SportOverviewPage(controller: controller),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('96'), findsOneWidget);
    expect(find.text('/10000步'), findsOneWidget);
  });

  for (final (transport, model) in const [
    ('coolwear', 'R7Pro'),
    ('coolwear', 'HR05'),
    ('coolwear', 'R7Ultra'),
    ('coolwear', 'R7Y'),
    ('coolwear', 'K80'),
    ('qring', 'R8'),
    ('qring', 'R21'),
    ('qring', 'R7C'),
    ('yucheng', 'Other'),
    ('veepoo', 'Other'),
    ('moyoung', 'Other'),
    ('coolwear', null),
  ]) {
    testWidgets(
      '$transport/$model sleep overview opens before the first sleep packet',
      (tester) async {
        final store = MemoryHealthStore();
        await store.initialize();
        final controller =
            AppController(
                MemorySessionVault(),
                _NoopApi(),
                store,
                _NoopWearable(),
              )
              ..connectedDevice = DeviceInfo(
                id: '$transport:test',
                name: model == 'R7Y' ? 'R7y' : 'Test ring',
                model: model,
              )
              ..deviceCapabilityState = DeviceCapabilityState.ready
              ..capabilities = const DeviceCapabilities(
                metrics: {HealthMetric.heartRate},
                historyMetrics: {HealthMetric.heartRate},
              );
        addTearDown(controller.dispose);
        await tester.pumpWidget(
          MaterialApp(
            theme: buildSaydianTheme(),
            home: Scaffold(body: DashboardPage(controller: controller)),
          ),
        );
        await tester.pumpAndSettle();
        final entry = find.byKey(const Key('home-sleep-overview-entry'));
        expect(entry, findsOneWidget);
        expect(
          find.descendant(of: entry, matching: find.textContaining('暂无睡眠记录')),
          findsOneWidget,
        );
        expect(controller.shouldShowHealthMetric(HealthMetric.sleep), isFalse);
        expect(controller.canMeasureHealthMetric(HealthMetric.sleep), isFalse);
        expect(
          controller.capabilities!.supportsHistoryMetric(HealthMetric.sleep),
          isFalse,
        );
        await tester.ensureVisible(entry);
        await tester.tap(entry);
        await tester.pumpAndSettle();
        expect(find.text('最近一次睡眠'), findsOneWidget);
        await tester.tap(find.byKey(const Key('sleep-previous-day')));
        await tester.pumpAndSettle();
        expect(find.text('按日期查看'), findsOneWidget);
        expect(find.text('这一天暂无睡眠记录，你可以选择其他日期查看'), findsOneWidget);
        expect(find.text('0小时0分'), findsNothing);

        final saved = HealthRecord(
          id: 'saved-sleep',
          metric: HealthMetric.sleep,
          values: const {'value': 6.5},
          unit: 'h',
          measuredAt: DateTime.now().subtract(const Duration(days: 2)),
          timezone: '+08:00',
          deviceId: '$transport:test',
          firmwareVersion: 'test',
          quality: 'device_reported',
          source: MeasurementSource.wearable,
          rawVersion: 1,
        );
        await store.upsert([saved]);
        await tester.tap(find.byKey(const Key('sleep-latest-day')));
        await tester.pumpAndSettle();
        expect(find.text('6小时30分'), findsWidgets);
        expect(
          controller.capabilities!.supportsHistoryMetric(HealthMetric.sleep),
          isFalse,
        );
      },
      variant: TargetPlatformVariant({
        TargetPlatform.iOS,
        TargetPlatform.android,
      }),
    );
  }

  testWidgets(
    'W8, W9 and U19 hide only the home sleep overview, including on reconnect',
    (tester) async {
      final controller = AppController(
        MemorySessionVault(),
        _NoopApi(),
        MemoryHealthStore(),
        _NoopWearable(),
        wellnessOnly: defaultTargetPlatform == TargetPlatform.iOS,
      );
      addTearDown(controller.dispose);
      const entry = Key('home-sleep-overview-entry');

      Future<void> showDashboard() async {
        await tester.pumpWidget(
          MaterialApp(
            theme: buildSaydianTheme(),
            home: Scaffold(body: DashboardPage(controller: controller)),
          ),
        );
        await tester.pumpAndSettle();
      }

      for (final watch in const [
        DeviceInfo(id: 'yucheng:w8', name: 'W8'),
        DeviceInfo(id: 'yucheng:w8s', name: 'SD-Watch-W8S'),
        DeviceInfo(id: 'yucheng:ultra', name: 'W8 Ultra-R 7372'),
        DeviceInfo(id: 'yucheng:w8pro', name: 'Watch', model: 'W8 Pro Max'),
        DeviceInfo(id: 'veepoo:w9', name: 'SD-Watch-W9'),
        DeviceInfo(id: 'veepoo:w9s', name: 'SD-Watch-W9S'),
        DeviceInfo(id: 'veepoo:w9pro', name: 'SD-Watch-W9Pro'),
        DeviceInfo(id: 'veepoo:watch', name: 'Watch', model: 'W9S'),
        DeviceInfo(id: 'urion:u19', name: 'U19'),
        DeviceInfo(id: 'urion:u19m', name: 'U19M_ZX_00B8'),
        DeviceInfo(id: 'urion:u19s', name: 'U19S'),
      ]) {
        controller
          ..connectedDevice = watch
          ..rememberedDevice = watch
          ..deviceCapabilityState = DeviceCapabilityState.ready
          ..capabilities = const DeviceCapabilities(
            metrics: {HealthMetric.steps},
          );
        await showDashboard();
        expect(find.byKey(entry), findsNothing, reason: watch.name);
        expect(controller.shouldShowHealthMetric(HealthMetric.steps), isTrue);

        controller.capabilities = const DeviceCapabilities(
          metrics: {HealthMetric.sleep},
          manualMetrics: {},
        );
        await showDashboard();
        expect(find.byKey(entry), findsNothing, reason: watch.name);
        expect(controller.shouldShowHealthMetric(HealthMetric.steps), isFalse);
        expect(controller.shouldShowHealthMetric(HealthMetric.sleep), isTrue);
        expect(controller.canMeasureHealthMetric(HealthMetric.sleep), isFalse);
        expect(
          find.byKey(const ValueKey('home-health-card-sleep')),
          findsOneWidget,
        );

        controller
          ..connectedDevice = null
          ..deviceCapabilityState = DeviceCapabilityState.disconnected;
        await showDashboard();
        expect(find.byKey(entry), findsNothing, reason: watch.name);
        controller
          ..connectedDevice = watch
          ..deviceCapabilityState = DeviceCapabilityState.ready;
        await showDashboard();
        expect(find.byKey(entry), findsNothing, reason: watch.name);
      }

      final allData = find.text('全部数据');
      await tester.ensureVisible(allData);
      await tester.tap(allData);
      await tester.pumpAndSettle();
      final sleep = find.descendant(
        of: find.byType(AllHealthDataPage),
        matching: find.text('睡眠'),
      );
      await tester.tap(sleep);
      await tester.pumpAndSettle();
      expect(find.byType(HealthHistoryPage), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();

      for (final state in [
        DeviceCapabilityState.loading,
        DeviceCapabilityState.unavailable,
        DeviceCapabilityState.disconnected,
      ]) {
        controller.deviceCapabilityState = state;
        await showDashboard();
        expect(find.byKey(entry), findsNothing, reason: state.name);
      }
      controller.connectedDevice = null;
      await showDashboard();
      expect(find.byKey(entry), findsNothing);

      controller.connectedDevice = const DeviceInfo(
        id: 'qring:r8',
        name: 'SD_RING_R8',
      );
      await showDashboard();
      expect(find.byKey(entry), findsOneWidget);
    },
    variant: TargetPlatformVariant({
      TargetPlatform.iOS,
      TargetPlatform.android,
    }),
  );

  testWidgets(
    'switching watches keeps the overview hidden and sleep records device-specific',
    (tester) async {
      const w8 = DeviceInfo(id: 'yucheng:watch1', name: 'W8 Ultra-R');
      const w9 = DeviceInfo(id: 'veepoo:watch2', name: 'W9S');
      const sleep = DeviceCapabilities(
        metrics: {HealthMetric.sleep},
        manualMetrics: {},
      );
      final store = MemoryHealthStore();
      await store.initialize();
      await store.upsert([
        HealthRecord(
          id: 'w8-sleep',
          metric: HealthMetric.sleep,
          values: const {'value': 6.5, 'durationMinutes': 390},
          unit: 'h',
          measuredAt: DateTime.now().subtract(const Duration(days: 1)),
          timezone: '+08:00',
          deviceId: w8.id,
          firmwareVersion: 'test',
          quality: 'device_reported',
          source: MeasurementSource.wearable,
          rawVersion: 1,
        ),
      ]);
      final controller =
          AppController(
              MemorySessionVault(),
              _NoopApi(),
              store,
              _NoopWearable(),
              wellnessOnly: defaultTargetPlatform == TargetPlatform.iOS,
            )
            ..healthRecords = await store.recent()
            ..connectedDevice = w8
            ..rememberedDevice = w8
            ..deviceCapabilityState = DeviceCapabilityState.ready
            ..capabilities = sleep;
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        MaterialApp(
          theme: buildSaydianTheme(),
          home: Scaffold(body: DashboardPage(controller: controller)),
        ),
      );
      await tester.pumpAndSettle();
      final entry = find.byKey(const Key('home-sleep-overview-entry'));
      expect(entry, findsNothing);
      expect((await controller.loadLatestSleepDay())?.id, 'w8-sleep');
      expect(controller.latestByMetric[HealthMetric.sleep]?.deviceId, w8.id);

      controller
        ..connectedDevice = w9
        ..notifyListeners();
      await tester.pumpAndSettle();
      expect(entry, findsNothing);
      expect(controller.latestByMetric[HealthMetric.sleep], isNull);
      expect(await controller.loadLatestSleepDay(), isNull);
      controller
        ..capabilities = const DeviceCapabilities(metrics: {HealthMetric.steps})
        ..notifyListeners();
      await tester.pumpAndSettle();
      expect(entry, findsNothing);
      controller
        ..connectedDevice = w8
        ..capabilities = sleep
        ..notifyListeners();
      await tester.pumpAndSettle();
      expect(entry, findsNothing);
      expect((await controller.loadLatestSleepDay())?.id, 'w8-sleep');
    },
    variant: TargetPlatformVariant({
      TargetPlatform.iOS,
      TargetPlatform.android,
    }),
  );

  test(
    'sleep browsing remains available without a model or history capability',
    () {
      const ring = DeviceInfo(
        id: 'coolwear:test',
        name: 'SD-RING-R7 Pro',
        model: 'R7Pro',
      );
      final controller =
          AppController(
              MemorySessionVault(),
              _NoopApi(),
              MemoryHealthStore(),
              _NoopWearable(),
            )
            ..rememberedDevice = ring
            ..capabilities = const DeviceCapabilities(
              metrics: {HealthMetric.heartRate},
            );
      addTearDown(controller.dispose);
      expect(controller.canOpenSleepOverview, isTrue);
      controller.connectedDevice = ring;
      for (final state in [
        DeviceCapabilityState.disconnected,
        DeviceCapabilityState.loading,
        DeviceCapabilityState.unavailable,
      ]) {
        controller.deviceCapabilityState = state;
        expect(controller.canOpenSleepOverview, isTrue);
      }
      controller.deviceCapabilityState = DeviceCapabilityState.ready;
      for (final device in const [
        DeviceInfo(id: 'coolwear:test', name: 'SD-RING-R7 Pro'),
        DeviceInfo(id: 'coolwear:test', name: 'R7y'),
        DeviceInfo(id: 'qring:test', name: 'R7 Pro', model: 'R7Pro'),
        DeviceInfo(id: 'qring:test', name: 'R7y', model: 'R7Y'),
        DeviceInfo(id: 'coolwear:test', name: 'Other', model: 'K80'),
      ]) {
        controller.connectedDevice = device;
        expect(controller.canOpenSleepOverview, isTrue);
      }
      controller.connectedDevice = ring;
      controller.capabilities = const DeviceCapabilities(
        metrics: {},
        supportsHistorySync: false,
      );
      expect(controller.canOpenSleepOverview, isTrue);
      expect(controller.shouldShowHealthMetric(HealthMetric.sleep), isFalse);
      expect(controller.canMeasureHealthMetric(HealthMetric.sleep), isFalse);
      expect(controller.capabilities!.supportsHistorySync, isFalse);
    },
  );

  testWidgets('health reminder opens from device and profile only', (
    tester,
  ) async {
    final controller =
        AppController(
            MemorySessionVault(),
            _NoopApi(),
            MemoryHealthStore(),
            _NoopWearable(),
          )
          ..connectedDevice = const DeviceInfo(
            id: 'coolwear:test',
            name: 'R7 Pro',
            model: 'R7Pro',
          )
          ..deviceCapabilityState = DeviceCapabilityState.ready
          ..capabilities = const DeviceCapabilities(
            metrics: {HealthMetric.heartRate},
            features: {DeviceFeature.healthReminders},
            integratedFeatures: {DeviceFeature.healthReminders},
          );
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildSaydianTheme(),
        home: ListenableBuilder(
          listenable: controller,
          builder: (context, _) => AppShell(controller: controller),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final profileEntry = find.byKey(const Key('health-reminder-entry'));
    expect(profileEntry, findsNothing);
    for (final tab in [1, 2]) {
      controller.selectTab(tab);
      await tester.pumpAndSettle();
      final entry = tab == 1
          ? find.byKey(
              Key('device-feature-${DeviceFeature.healthReminders.wireName}'),
            )
          : profileEntry;
      await Scrollable.ensureVisible(tester.element(entry), alignment: .5);
      await tester.pumpAndSettle();
      await tester.tap(entry.hitTestable());
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('health-reminder-center')), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
    }
  });

  testWidgets('home sleep entry opens real stages and the same dated trend', (
    tester,
  ) async {
    final now = DateTime.now();
    // 使用已结束的一天；UTC 凌晨不能把尚未发生的 07:00 当成真实睡眠。
    final recordedAt = now.subtract(const Duration(days: 1));
    final record = HealthRecord(
      id: 'sleep-home',
      metric: HealthMetric.sleep,
      values: const {'value': 7.5, 'deepHours': 2, 'remHours': 1},
      unit: 'h',
      measuredAt: recordedAt,
      timezone: '+08:00',
      deviceId: 'qring:test',
      firmwareVersion: 'test',
      quality: 'device_reported',
      source: MeasurementSource.wearable,
      rawVersion: 1,
    );
    final store = MemoryHealthStore();
    await store.initialize();
    await store.upsert([record]);
    final controller =
        AppController(MemorySessionVault(), _NoopApi(), store, _NoopWearable())
          ..connectedDevice = const DeviceInfo(
            id: 'qring:test',
            name: 'Confirmed test ring',
          )
          ..deviceCapabilityState = DeviceCapabilityState.ready
          ..capabilities = const DeviceCapabilities(
            metrics: {HealthMetric.sleep},
          )
          ..healthRecords = [
            record.copyWith(values: {'value': 395}),
            record,
          ];
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(
        theme: buildSaydianTheme(),
        home: Scaffold(body: DashboardPage(controller: controller)),
      ),
    );
    await tester.pumpAndSettle();
    final entry = find.byKey(const Key('home-sleep-overview-entry'));
    expect(entry, findsOneWidget);
    // The in-memory generic metric intentionally disagrees with persisted
    // sleep. Both the home card and detail must use the same stored day.
    expect(
      find.descendant(of: entry, matching: find.text('7小时30分')),
      findsOneWidget,
    );
    await tester.ensureVisible(entry);
    await tester.tap(entry);
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('sleep-overview-page')), findsOneWidget);
    expect(find.text('7小时30分'), findsOneWidget);
    expect(find.text('快速眼动'), findsOneWidget);
    expect(find.text('1小时0分'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.byKey(const Key('sleep-open-trend')),
      200,
      scrollable: find
          .descendant(
            of: find.byKey(const Key('sleep-overview-page')),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('sleep-open-trend')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('sleep-open-trend')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('health-trend-sleep')), findsOneWidget);
    expect(find.byKey(const Key('sleep-structure-card')), findsOneWidget);
  });

  testWidgets(
    'empty health notice opens search and health explanation stays available on demand',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(430, 932));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final controller = AppController(
        MemorySessionVault(),
        _NoopApi(),
        MemoryHealthStore(),
        _NoopWearable(),
      )..enterPreview();
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MaterialApp(
          theme: buildSaydianTheme(),
          home: ListenableBuilder(
            listenable: controller,
            builder: (context, _) => AppShell(controller: controller),
          ),
        ),
      );
      await tester.pump();

      final emptyNotice = find.byKey(
        const Key('dashboard-health-empty-notice'),
      );
      final emptyMessage = find.text('连接戒指后可查看支持的健康数据');
      expect(emptyNotice, findsOneWidget);
      expect(emptyMessage, findsOneWidget);
      final emptyText = tester.widget<Text>(emptyMessage);
      expect(emptyText.textAlign, TextAlign.center);
      expect(emptyText.style?.fontSize, 15);
      expect(emptyText.style?.fontWeight, FontWeight.w600);

      final legalNotice = find.byKey(const Key('dashboard-health-notice'));
      final navigationBar = find.byType(NavigationBar);
      await tester.scrollUntilVisible(
        legalNotice,
        300,
        scrollable: find.descendant(
          of: find.byType(CustomScrollView),
          matching: find.byType(Scrollable),
        ),
      );
      expect(legalNotice, findsOneWidget);
      expect(
        tester.getTopLeft(navigationBar).dy -
            tester.getBottomLeft(legalNotice).dy,
        inInclusiveRange(16, 32),
      );

      const explanation = '测量结果仅供健康管理参考，如有不适请咨询专业医务人员。';
      expect(find.text(explanation), findsNothing);
      await tester.tap(legalNotice);
      await tester.pumpAndSettle();
      expect(find.text(explanation), findsOneWidget);
      await tester.tap(find.byKey(const Key('usage-info-close')));
      await tester.pumpAndSettle();
      expect(find.text(explanation), findsNothing);

      await tester.tap(emptyNotice);
      await tester.pumpAndSettle();
      expect(find.text('添加设备'), findsOneWidget);
    },
  );

  testWidgets(
    'unsupported historical metric stays stored without advertising a ring function',
    (tester) async {
      final controller =
          AppController(
              MemorySessionVault(),
              _NoopApi(),
              MemoryHealthStore(),
              _NoopWearable(),
            )
            ..connectedDevice = const DeviceInfo(
              id: 'watch-1',
              name: 'Test Watch',
            )
            ..deviceCapabilityState = DeviceCapabilityState.ready
            ..capabilities = const DeviceCapabilities(
              metrics: {HealthMetric.heartRate},
              manualMetrics: {HealthMetric.heartRate},
            )
            ..healthRecords = [
              HealthRecord(
                id: 'history-glucose',
                metric: HealthMetric.bloodGlucose,
                values: const {'value': 5.4},
                unit: 'mmol/L',
                measuredAt: DateTime.now().toUtc(),
                timezone: '+08:00',
                deviceId: 'previous-watch',
                firmwareVersion: '1.0',
                quality: 'device_reported',
                source: MeasurementSource.wearable,
                rawVersion: 1,
              ),
            ];
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MaterialApp(
          theme: buildSaydianTheme(),
          home: HealthPage(controller: controller),
        ),
      );
      await tester.pump();

      expect(find.text('血糖'), findsNothing);
      expect(find.text('血糖校准'), findsNothing);
      expect(controller.healthRecords.single.metric, HealthMetric.bloodGlucose);
      expect(
        controller.latestByMetric.containsKey(HealthMetric.bloodGlucose),
        isTrue,
      );
      expect(
        controller.canMeasureHealthMetric(HealthMetric.bloodGlucose),
        isFalse,
      );
      expect(
        find.byKey(const Key('health-measure-blood_glucose')),
        findsNothing,
      );
    },
  );

  testWidgets('P40 Pro viewport and enlarged text remain overflow-free', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(362, 797));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final controller = AppController(
      MemorySessionVault(),
      _NoopApi(),
      MemoryHealthStore(),
      _NoopWearable(),
    )..enterPreview();
    controller.connectedDevice = const DeviceInfo(
      id: 'fixture-ring',
      name: 'Confirmed test ring',
    );
    controller.deviceCapabilityState = DeviceCapabilityState.ready;
    controller.capabilities = const DeviceCapabilities(
      metrics: {HealthMetric.heartRate, HealthMetric.bloodPressure},
    );
    controller.healthRecords = [
      _historicalHeartRateRecord(),
      _historicalBloodPressureRecord(),
    ];
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(
        theme: buildSaydianTheme(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: const TextScaler.linear(1.5)),
          child: child!,
        ),
        home: ListenableBuilder(
          listenable: controller,
          builder: (context, _) => AppShell(controller: controller),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await expandHomeActions(tester);
    expect(find.byKey(const Key('dashboard-ai-assistant')), findsOneWidget);
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('health-metric-heartRate')),
      260,
      scrollable: find.byType(Scrollable).first,
    );
    expect(
      find.byKey(const ValueKey('health-metric-heartRate')),
      findsOneWidget,
    );
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('health-metric-bloodPressure')),
      120,
      scrollable: find.byType(Scrollable).first,
    );
    expect(
      find.byKey(const ValueKey('health-metric-bloodPressure')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('three tabs remain usable at 2x system text size', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(362, 797));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final controller = AppController(
      MemorySessionVault(),
      _NoopApi(),
      MemoryHealthStore(),
      _NoopWearable(),
    )..enterPreview();
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(
        theme: buildSaydianTheme(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: const TextScaler.linear(2)),
          child: child!,
        ),
        home: ListenableBuilder(
          listenable: controller,
          builder: (context, _) => AppShell(controller: controller),
        ),
      ),
    );

    for (var tab = 0; tab < 3; tab++) {
      controller.selectTab(tab);
      await tester.pump();
      expect(
        tester.takeException(),
        isNull,
        reason: '2x text tab $tab overflowed',
      );
    }
  });

  testWidgets('article HTML keeps text and inline images', (tester) async {
    final controller = AppController(
      MemorySessionVault(),
      _NoopApi(),
      MemoryHealthStore(),
      _NoopWearable(),
    );
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(
        theme: buildSaydianTheme(),
        home: ArticleDetailPage(
          controller: controller,
          article: const {
            'title': '百科图片测试',
            'content':
                '<p>第一段说明</p><img src="https://example.invalid/one.png"><p>第二段说明</p><img src="/two.png">',
          },
        ),
      ),
    );
    await tester.pump();

    expect(find.text('第一段说明'), findsOneWidget);
    expect(find.text('第二段说明'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('article-content-image-0')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('article-content-image-1')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('article pages distinguish loading failures from empty data', (
    tester,
  ) async {
    final controller = AppController(
      MemorySessionVault(),
      _FailingArticleApi(),
      MemoryHealthStore(),
      _NoopWearable(),
    );
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(
        theme: buildSaydianTheme(),
        home: ArticleListPage(controller: controller, title: '健康百科'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('健康百科加载失败'), findsOneWidget);
    expect(find.byKey(const Key('article-retry')), findsOneWidget);
    expect(find.text('该分类暂无百科内容'), findsNothing);

    await tester.pumpWidget(
      MaterialApp(
        theme: buildSaydianTheme(),
        home: ArticleDetailPage(
          controller: controller,
          article: const {'id': 7, 'title': '详情加载测试'},
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('健康百科加载失败'), findsOneWidget);
    expect(find.byKey(const Key('article-retry')), findsOneWidget);
    expect(find.text('文章详情暂未返回正文内容。'), findsNothing);
  });

  testWidgets('health analysis remains usable at 2x system text size', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(362, 797));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final controller = AppController(
      MemorySessionVault(),
      _NoopApi(),
      MemoryHealthStore(),
      _NoopWearable(),
    );
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(
        theme: buildSaydianTheme(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: const TextScaler.linear(2)),
          child: child!,
        ),
        home: HealthTrendPage(
          controller: controller,
          metric: HealthMetric.heartRate,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('心率分析'), findsOneWidget);
    expect(find.byIcon(Icons.calendar_month_outlined), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final metric in ManualHealthFeatures.supportedMetrics) {
    testWidgets(
      'iOS manual ${metric.wireName} uses the independent scope and can cancel',
      (tester) async {
        final wearable = _TrackingMeasurementWearable();
        final policy = WellnessReleasePolicy(
          enabled: true,
          readOnlyFeatures: ReadOnlyHealthFeatures()
            ..replace({metric}, const Duration(minutes: 5)),
          manualFeatures: ManualHealthFeatures()
            ..replace({metric}, const Duration(minutes: 5)),
        );
        final controller =
            AppController(
                MemorySessionVault(),
                _NoopApi(),
                MemoryHealthStore(),
                wearable,
                wellnessOnly: true,
                healthReadPolicy: policy,
              )
              ..connectedDevice = const DeviceInfo(
                id: 'synthetic-ring',
                name: 'Synthetic',
              )
              ..capabilities = DeviceCapabilities(
                metrics: {metric},
                manualMetrics: {metric},
              );
        for (final state in const [
          DeviceConnectionState.scanning,
          DeviceConnectionState.connecting,
          DeviceConnectionState.authenticating,
          DeviceConnectionState.syncing,
          DeviceConnectionState.ready,
        ]) {
          controller.deviceMachine.transition(state);
        }
        addTearDown(controller.dispose);
        await tester.pumpWidget(
          MaterialApp(
            theme: buildSaydianTheme(),
            home: HealthHistoryPage(controller: controller, metric: metric),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(Key('health-measure-${metric.wireName}')));
        await tester.pump();
        expect(wearable.starts, 1);
        expect(find.byType(AlertDialog), findsOneWidget);
        expect(find.textContaining('心电电极'), findsNothing);
        expect(find.textContaining('风险分析'), findsNothing);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(wearable.stops, 1);
        expect(controller.deviceState, DeviceConnectionState.ready);
      },
    );
  }

  for (final metric in ManualHealthFeatures.supportedMetrics) {
    for (final fromCard in [true, false]) {
      testWidgets(
        'manual action recovers on open ${fromCard ? 'card' : 'history'} ${metric.wireName}',
        (tester) async {
          final wearable = _TrackingMeasurementWearable();
          final policy = WellnessReleasePolicy(
            enabled: true,
            readOnlyFeatures: ReadOnlyHealthFeatures()
              ..replace({metric}, const Duration(minutes: 5)),
            manualFeatures: ManualHealthFeatures()
              ..replace({metric}, const Duration(minutes: 5)),
          );
          final controller = _ReconnectedManualController(wearable, policy);
          addTearDown(controller.dispose);
          await tester.pumpWidget(
            MaterialApp(
              theme: buildSaydianTheme(),
              home: fromCard
                  ? Scaffold(
                      body: HealthMetricCard(
                        controller: controller,
                        metric: metric,
                        record: null,
                      ),
                    )
                  : HealthHistoryPage(controller: controller, metric: metric),
            ),
          );
          if (fromCard) {
            await tester.tap(
              find.byKey(ValueKey('health-metric-${metric.name}')),
            );
          }
          await tester.pumpAndSettle();
          final button = find.byKey(Key('health-measure-${metric.wireName}'));
          expect(button, findsNothing);

          controller.publishConnection(metric);
          await tester.pumpAndSettle();
          expect(button, findsOneWidget);
          await tester.tap(button);
          await tester.pump();
          expect(wearable.starts, 1);
          await tester.tap(find.text('结束测量'));
          await tester.pumpAndSettle();
          expect(wearable.stops, 1);

          controller.publishConnection(null);
          await tester.pumpAndSettle();
          expect(button, findsNothing);
          controller.publishConnection(metric, supported: false);
          await tester.pumpAndSettle();
          expect(button, findsNothing);
          controller.publishConnection(metric);
          await tester.pumpAndSettle();
          expect(button, findsOneWidget);
          policy.manualFeatures!.close();
          controller.publishConnection(metric);
          await tester.pumpAndSettle();
          expect(button, findsNothing);
          policy.manualFeatures!.replace({metric}, const Duration(minutes: 5));
          controller.publishConnection(metric);
          await tester.pumpAndSettle();
          expect(button, findsOneWidget);
          expect(wearable.starts, 1);
          expect(tester.takeException(), isNull);
        },
      );
    }
  }

  for (final metric in ManualHealthFeatures.supportedMetrics) {
    testWidgets('read-only card never adds manual ${metric.wireName}', (
      tester,
    ) async {
      final policy = WellnessReleasePolicy(
        enabled: true,
        readOnlyFeatures: ReadOnlyHealthFeatures()
          ..replace({metric}, const Duration(minutes: 5)),
        manualFeatures: ManualHealthFeatures()
          ..replace({metric}, const Duration(minutes: 5)),
      );
      final wearable = _TrackingMeasurementWearable();
      final controller = _ReconnectedManualController(wearable, policy);
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        MaterialApp(
          theme: buildSaydianTheme(),
          home: Scaffold(
            body: HealthMetricCard(
              controller: controller,
              metric: metric,
              record: null,
              readOnly: true,
            ),
          ),
        ),
      );
      await tester.tap(find.byKey(ValueKey('health-metric-${metric.name}')));
      await tester.pumpAndSettle();
      controller.publishConnection(metric);
      await tester.pumpAndSettle();
      expect(
        find.byKey(Key('health-measure-${metric.wireName}')),
        findsNothing,
      );
      expect(wearable.starts, 0);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('system back stops an active watch measurement', (tester) async {
    final wearable = _TrackingMeasurementWearable();
    final controller =
        AppController(
            MemorySessionVault(),
            _NoopApi(),
            MemoryHealthStore(),
            wearable,
          )
          ..connectedDevice = const DeviceInfo(id: 'watch-1', name: 'QA Watch')
          ..capabilities = const DeviceCapabilities(
            metrics: {HealthMetric.heartRate},
          );
    for (final state in const [
      DeviceConnectionState.scanning,
      DeviceConnectionState.connecting,
      DeviceConnectionState.authenticating,
      DeviceConnectionState.syncing,
      DeviceConnectionState.ready,
    ]) {
      controller.deviceMachine.transition(state);
    }
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(
        theme: buildSaydianTheme(),
        home: AllHealthDataPage(controller: controller),
      ),
    );
    await tester.pump();
    await tester.tap(find.text('心率').first);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('health-measure-heart_rate')));
    await tester.pump();
    await tester.pump();
    expect(find.text('心率测量'), findsOneWidget);
    expect(wearable.starts, 1);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('心率测量'), findsNothing);
    expect(wearable.stops, 1);
    expect(controller.deviceState, DeviceConnectionState.ready);
  });

  test(
    'measurement startup failure returns false and restores ready state',
    () async {
      final controller =
          AppController(
              MemorySessionVault(),
              _NoopApi(),
              MemoryHealthStore(),
              _FailingMeasurementWearable(),
            )
            ..connectedDevice = const DeviceInfo(
              id: 'watch-1',
              name: 'QA Watch',
            )
            ..capabilities = const DeviceCapabilities(
              metrics: {HealthMetric.heartRate},
            );
      for (final state in const [
        DeviceConnectionState.scanning,
        DeviceConnectionState.connecting,
        DeviceConnectionState.authenticating,
        DeviceConnectionState.syncing,
        DeviceConnectionState.ready,
      ]) {
        controller.deviceMachine.transition(state);
      }
      addTearDown(controller.dispose);

      expect(
        await controller.startMeasurement(HealthMetric.heartRate),
        isFalse,
      );
      expect(controller.deviceState, DeviceConnectionState.ready);
      expect(controller.errorMessage, contains('心率测量失败'));
    },
  );

  for (final rejection in ['disconnected', 'unsupported', 'release']) {
    test(
      'manual rejection $rejection has a terminal measurement message',
      () async {
        final ring = _TrackingMeasurementWearable();
        final app = _measurementController(
          ring,
          wellnessOnly: rejection == 'release',
        );
        addTearDown(app.dispose);
        if (rejection == 'disconnected') app.connectedDevice = null;
        if (rejection == 'unsupported') {
          app.capabilities = const DeviceCapabilities(metrics: {});
        }
        expect(await app.startMeasurement(HealthMetric.hrv), isFalse);
        expect(app.measurementErrorMessage, isNotEmpty);
        expect(app.activeMeasurementMetric, isNull);
        expect(ring.starts, 0);
      },
    );
  }

  testWidgets('rejected HRV dialog shows failure instead of endless waiting', (
    tester,
  ) async {
    final app = _RejectedMeasurementController();
    addTearDown(app.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildSaydianTheme(),
        home: HealthHistoryPage(controller: app, metric: HealthMetric.hrv),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('health-measure-hrv')));
    await tester.pump();
    await tester.pump();
    expect(find.text('请先连接戒指'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsNothing);
    await tester.tap(find.text('关闭').last);
    await tester.pumpAndSettle();
    expect(app.stops, 0);
  });

  testWidgets(
    'R8 disconnect ends a pending measurement dialog before startup ACK',
    (tester) async {
      final ring = _PendingEventMeasurementWearable();
      final app = AppController(
        MemorySessionVault(),
        _NoopApi(),
        MemoryHealthStore(),
        ring,
      );
      await app.initialize();
      addTearDown(() async {
        app.dispose();
        await ring.close();
      });
      app.connectedDevice = const DeviceInfo(id: 'qring:TEST', name: 'R8_TEST');
      app.capabilities = const DeviceCapabilities(
        metrics: {HealthMetric.heartRate},
      );
      for (final state in const [
        DeviceConnectionState.connecting,
        DeviceConnectionState.authenticating,
        DeviceConnectionState.syncing,
        DeviceConnectionState.ready,
      ]) {
        app.deviceMachine.transition(state);
      }
      await tester.pumpWidget(
        MaterialApp(
          theme: buildSaydianTheme(),
          home: HealthHistoryPage(
            controller: app,
            metric: HealthMetric.heartRate,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('health-measure-heart_rate')));
      await tester.pump();
      await tester.pump();
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      ring.emit(
        const WearableEvent(
          type: 'disconnected',
          payload: {'deviceId': 'qring:TEST'},
        ),
      );
      await tester.pump();
      expect(find.byType(LinearProgressIndicator), findsNothing);
      expect(find.textContaining('连接中断'), findsOneWidget);
      expect(app.activeMeasurementMetric, isNull);
      ring.pending.complete();
      await tester.pump();
      expect(app.activeMeasurementMetric, isNull);
      expect(find.byType(LinearProgressIndicator), findsNothing);
      await tester.tap(find.text('关闭').last);
      await tester.pumpAndSettle();
      expect(ring.stops, 0);
    },
  );

  testWidgets('pending HRV start is bounded before native acknowledgement', (
    tester,
  ) async {
    final ring = _HeldMeasurementWearable()..holdStart = true;
    final app = _measurementController(ring);
    addTearDown(app.dispose);
    final start = app.startMeasurement(HealthMetric.hrv);
    await tester.pump(const Duration(seconds: 181));
    expect(app.activeMeasurementMetric, isNull);
    expect(app.deviceState, DeviceConnectionState.ready);
    expect(app.measurementErrorMessage, contains('长时间未检测到有效结果'));
    expect(await start, isFalse);
    expect(ring.stops, 1);
    ring.pendingStarts.single.complete();
    await tester.pump();
    expect(app.activeMeasurementMetric, isNull);
  });

  testWidgets(
    'an externally stopped HRV dialog ends waiting and does not own a newer round',
    (tester) async {
      final ring = _TrackingMeasurementWearable();
      final app = _measurementController(ring);
      addTearDown(app.dispose);
      await tester.pumpWidget(
        MaterialApp(
          theme: buildSaydianTheme(),
          home: HealthHistoryPage(controller: app, metric: HealthMetric.hrv),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('health-measure-hrv')));
      await tester.pump();
      await tester.pump();
      expect(app.activeMeasurementMetric, HealthMetric.hrv);
      expect(find.byType(LinearProgressIndicator), findsOneWidget);

      await app.stopMeasurement(HealthMetric.hrv);
      await tester.pump();
      expect(app.measurementResult, isNull);
      expect(app.measurementErrorMessage, isNull);
      expect(find.byType(LinearProgressIndicator), findsNothing);
      expect(find.text('测量已停止，请重新开始'), findsOneWidget);

      expect(await app.startMeasurement(HealthMetric.hrv), isTrue);
      await tester.pump();
      expect(find.byType(LinearProgressIndicator), findsNothing);
      await tester.tap(find.text('关闭').last);
      await tester.pumpAndSettle();
      expect(app.activeMeasurementMetric, HealthMetric.hrv);
      expect(ring.stops, 1);
      await app.stopMeasurement(HealthMetric.hrv);
    },
  );

  testWidgets(
    'late HRV start acknowledgement does not restart its total deadline',
    (tester) async {
      final ring = _HeldMeasurementWearable()..holdStart = true;
      final app = _measurementController(ring);
      addTearDown(app.dispose);
      final start = app.startMeasurement(HealthMetric.hrv);
      await tester.pump(const Duration(seconds: 100));
      ring.pendingStarts.single.complete();
      await tester.pump();
      expect(await start, isTrue);
      await tester.pump(const Duration(seconds: 81));
      expect(app.activeMeasurementMetric, isNull);
      expect(app.measurementErrorMessage, contains('长时间未检测到有效结果'));
      expect(ring.stops, 1);
    },
  );

  testWidgets(
    'HRV dialog shows its wait limit and exits on the total deadline',
    (tester) async {
      final ring = _HeldMeasurementWearable()..holdStart = true;
      final app = _measurementController(ring);
      addTearDown(app.dispose);
      await tester.pumpWidget(
        MaterialApp(
          theme: buildSaydianTheme(),
          home: HealthHistoryPage(controller: app, metric: HealthMetric.hrv),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('health-measure-hrv')));
      await tester.pump();
      expect(find.text('已等待 0:00 · 最长 3:00'), findsOneWidget);
      expect(find.textContaining('测量进度'), findsNothing);
      expect(app.measurementProgress, 0);
      await tester.pump(const Duration(seconds: 181));
      await tester.pump();
      expect(find.byType(LinearProgressIndicator), findsNothing);
      expect(find.textContaining('长时间未检测到有效结果'), findsOneWidget);
      expect(find.textContaining('已等待'), findsNothing);
      expect(app.activeMeasurementMetric, isNull);
      expect(app.measurementResult, isNull);
      expect(ring.stops, 1);
      ring.pendingStarts.single.complete();
      await tester.tap(find.text('关闭').last);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'HRV wait clock is disposed while native start is still pending',
    (tester) async {
      final ring = _HeldMeasurementWearable()..holdStart = true;
      final app = _measurementController(ring);
      addTearDown(app.dispose);
      await tester.pumpWidget(
        MaterialApp(
          theme: buildSaydianTheme(),
          home: HealthHistoryPage(controller: app, metric: HealthMetric.hrv),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('health-measure-hrv')));
      await tester.pump();
      await app.stopMeasurement(HealthMetric.hrv);
      await tester.pump();
      expect(find.byType(LinearProgressIndicator), findsNothing);
      await tester.tap(find.text('关闭').last);
      await tester.pumpAndSettle();
      ring.pendingStarts.single.complete();
      await tester.pump(const Duration(seconds: 181));
      expect(app.activeMeasurementMetric, isNull);
      expect(ring.stops, 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'closing HRV while native start is pending cancels without a timer leak',
    (tester) async {
      final ring = _HeldMeasurementWearable()..holdStart = true;
      final app = _measurementController(ring);
      addTearDown(app.dispose);
      await tester.pumpWidget(
        MaterialApp(
          theme: buildSaydianTheme(),
          home: HealthHistoryPage(controller: app, metric: HealthMetric.hrv),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('health-measure-hrv')));
      await tester.pump();
      await tester.tap(find.text('结束测量'));
      await tester.pumpAndSettle();
      expect(app.activeMeasurementMetric, isNull);
      expect(app.deviceState, DeviceConnectionState.ready);
      expect(ring.stops, 1);
      ring.pendingStarts.single.completeError(
        StateError('synthetic cancelled start'),
      );
      await tester.pump();
      expect(app.measurementErrorMessage, isNull);
      expect(find.text('心率变异性（HRV）测量'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  for (final fail in [false, true]) {
    test(
      'late native start ${fail ? 'failure' : 'success'} cannot change a newer same-metric measurement',
      () async {
        final ring = _HeldMeasurementWearable()..holdStart = true;
        final app = _measurementController(ring);
        addTearDown(app.dispose);
        final oldStart = app.startMeasurement(HealthMetric.hrv);
        await app.stopMeasurement(HealthMetric.hrv);
        ring.holdStart = false;
        expect(await app.startMeasurement(HealthMetric.hrv), isTrue);
        if (fail) {
          ring.pendingStarts.single.completeError(
            PlatformException(code: 'HRV_MEASUREMENT_FAILED'),
          );
        } else {
          ring.pendingStarts.single.complete();
        }
        expect(await oldStart, isFalse);
        expect(app.activeMeasurementMetric, HealthMetric.hrv);
        expect(app.deviceState, DeviceConnectionState.measuring);
        expect(app.measurementErrorMessage, isNull);
      },
    );
  }

  test(
    'pending native stop blocks a new measurement until bounded cleanup finishes',
    () async {
      final ring = _HeldMeasurementWearable()..holdStop = true;
      final app = _measurementController(ring);
      addTearDown(app.dispose);
      expect(await app.startMeasurement(HealthMetric.hrv), isTrue);
      final oldStop = app.stopMeasurement(HealthMetric.hrv);
      expect(app.deviceState, DeviceConnectionState.ready);
      ring.holdStop = false;
      expect(await app.startMeasurement(HealthMetric.hrv), isFalse);
      expect(app.measurementErrorMessage, contains('正在结束上一次测量'));
      expect(ring.starts, 1);
      ring.pendingStops.single.completeError(
        StateError('synthetic old stop failure'),
      );
      await oldStop;
      expect(await app.startMeasurement(HealthMetric.hrv), isTrue);
      expect(app.activeMeasurementMetric, HealthMetric.hrv);
      expect(app.deviceState, DeviceConnectionState.measuring);
      expect(app.measurementErrorMessage, isNull);
      expect(app.errorMessage, isNull);
    },
  );

  testWidgets(
    'closing a rejected same-metric dialog never stops the original measurement',
    (tester) async {
      final ring = _TrackingMeasurementWearable();
      final app = _measurementController(ring);
      addTearDown(app.dispose);
      expect(await app.startMeasurement(HealthMetric.hrv), isTrue);
      await tester.pumpWidget(
        MaterialApp(
          theme: buildSaydianTheme(),
          home: HealthHistoryPage(controller: app, metric: HealthMetric.hrv),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('health-measure-hrv')));
      await tester.pump();
      await tester.pump();
      expect(find.text('另一项戒指测量尚未结束，请稍后重试'), findsOneWidget);
      await tester.tap(find.text('关闭').last);
      await tester.pumpAndSettle();
      expect(app.activeMeasurementMetric, HealthMetric.hrv);
      expect(ring.stops, 0);
      await app.stopMeasurement(HealthMetric.hrv);
    },
  );

  testWidgets(
    'native stop timeout releases its barrier without replaying a late stop',
    (tester) async {
      final ring = _HeldMeasurementWearable()..holdStop = true;
      final app = _measurementController(ring);
      addTearDown(app.dispose);
      await app.startMeasurement(HealthMetric.hrv);
      final stopping = app.stopMeasurement(HealthMetric.hrv);
      expect(await app.startMeasurement(HealthMetric.hrv), isFalse);
      await tester.pump(const Duration(seconds: 6));
      await stopping;
      ring.holdStop = false;
      expect(await app.startMeasurement(HealthMetric.hrv), isTrue);
      ring.pendingStops.single.completeError(StateError('synthetic late stop'));
      await tester.pump();
      expect(app.activeMeasurementMetric, HealthMetric.hrv);
      expect(app.measurementErrorMessage, isNull);
      expect(ring.stops, 1);
      await app.stopMeasurement(HealthMetric.hrv);
    },
  );

  test(
    'HRV native timeout ends only the matching active measurement',
    () async {
      final ring = _EventMeasurementWearable();
      final app = _measurementController(ring);
      addTearDown(app.dispose);
      addTearDown(ring.close);
      await app.initialize();
      expect(await app.startMeasurement(HealthMetric.hrv), isTrue);
      ring.emit(
        WearableEvent(
          type: 'error',
          payload: const {
            'code': 'MEASUREMENT_TIMEOUT',
            'metric': 'blood_oxygen',
            'message': 'synthetic foreign metric',
          },
        ),
      );
      expect(app.activeMeasurementMetric, HealthMetric.hrv);
      ring.emit(
        WearableEvent(
          type: 'error',
          payload: const {
            'code': 'HRV_MEASUREMENT_FAILED',
            'deviceId': 'another-target',
            'metric': 'hrv',
            'message': 'synthetic foreign target',
          },
        ),
      );
      expect(app.activeMeasurementMetric, HealthMetric.hrv);
      ring.emit(
        WearableEvent(
          type: 'error',
          payload: const {
            'code': 'HISTORY_SYNC_FAILED',
            'message': 'synthetic unrelated history read',
          },
        ),
      );
      expect(app.activeMeasurementMetric, HealthMetric.hrv);
      ring.emit(
        WearableEvent(
          type: 'error',
          payload: const {
            'code': 'MEASUREMENT_TIMEOUT',
            'metric': 'hrv',
            'message': '戒指未返回有效HRV结果',
          },
        ),
      );
      expect(app.activeMeasurementMetric, isNull);
      expect(app.deviceState, DeviceConnectionState.ready);
      expect(app.measurementErrorMessage, contains('未返回有效HRV'));
      expect(app.healthRecords, isEmpty);
      final finishedError = app.measurementErrorMessage;
      ring.emit(
        WearableEvent(
          type: 'error',
          payload: const {
            'code': 'HRV_MEASUREMENT_FAILED',
            'metric': 'hrv',
            'message': 'synthetic late failure',
          },
        ),
      );
      expect(app.measurementErrorMessage, finishedError);
    },
  );

  test(
    'a second manual measurement is blocked until the first one stops',
    () async {
      final wearable = _TrackingMeasurementWearable();
      final controller =
          AppController(
              MemorySessionVault(),
              _NoopApi(),
              MemoryHealthStore(),
              wearable,
            )
            ..connectedDevice = const DeviceInfo(id: 'watch-1', name: 'W9S')
            ..capabilities = const DeviceCapabilities(
              metrics: {HealthMetric.heartRate, HealthMetric.hrv},
            );
      for (final state in const [
        DeviceConnectionState.scanning,
        DeviceConnectionState.connecting,
        DeviceConnectionState.authenticating,
        DeviceConnectionState.syncing,
        DeviceConnectionState.ready,
      ]) {
        controller.deviceMachine.transition(state);
      }
      addTearDown(controller.dispose);

      expect(await controller.startMeasurement(HealthMetric.heartRate), isTrue);
      expect(await controller.startMeasurement(HealthMetric.hrv), isFalse);
      expect(wearable.starts, 1);
      expect(controller.errorMessage, contains('另一项戒指测量尚未结束'));

      await controller.stopMeasurement(HealthMetric.heartRate);
      expect(controller.deviceState, DeviceConnectionState.ready);
      expect(wearable.stops, 1);
    },
  );

  test(
    'a failed stop still releases the controller for the next measurement',
    () async {
      final wearable = _FailingStopMeasurementWearable();
      final controller =
          AppController(
              MemorySessionVault(),
              _NoopApi(),
              MemoryHealthStore(),
              wearable,
            )
            ..connectedDevice = const DeviceInfo(id: 'watch-1', name: 'W9S')
            ..capabilities = const DeviceCapabilities(
              metrics: {HealthMetric.ecg, HealthMetric.hrv},
            );
      for (final state in const [
        DeviceConnectionState.scanning,
        DeviceConnectionState.connecting,
        DeviceConnectionState.authenticating,
        DeviceConnectionState.syncing,
        DeviceConnectionState.ready,
      ]) {
        controller.deviceMachine.transition(state);
      }
      addTearDown(controller.dispose);

      expect(await controller.startMeasurement(HealthMetric.ecg), isTrue);
      await controller.stopMeasurement(HealthMetric.ecg);
      expect(controller.deviceState, DeviceConnectionState.ready);
      expect(controller.errorMessage, '停止测量失败');
      expect(await controller.startMeasurement(HealthMetric.hrv), isTrue);
      expect(wearable.starts, 2);
    },
  );

  testWidgets('ECG measurement waits for the full watch cycle', (tester) async {
    final wearable = _TrackingMeasurementWearable();
    final controller =
        AppController(
            MemorySessionVault(),
            _NoopApi(),
            MemoryHealthStore(),
            wearable,
          )
          ..connectedDevice = const DeviceInfo(id: 'watch-1', name: 'W9S')
          ..capabilities = const DeviceCapabilities(
            metrics: {HealthMetric.ecg},
          );
    for (final state in const [
      DeviceConnectionState.scanning,
      DeviceConnectionState.connecting,
      DeviceConnectionState.authenticating,
      DeviceConnectionState.syncing,
      DeviceConnectionState.ready,
    ]) {
      controller.deviceMachine.transition(state);
    }
    addTearDown(controller.dispose);

    expect(await controller.startMeasurement(HealthMetric.ecg), isTrue);
    await tester.pump(const Duration(seconds: 76));
    expect(controller.deviceState, DeviceConnectionState.measuring);
    expect(controller.measurementErrorMessage, isNull);

    await tester.pump(const Duration(seconds: 74));
    expect(controller.deviceState, DeviceConnectionState.measuring);
    expect(controller.measurementErrorMessage, isNull);

    await tester.pump(const Duration(seconds: 11));
    expect(controller.deviceState, DeviceConnectionState.ready);
    expect(controller.measurementErrorMessage, contains('长时间未检测到有效结果'));
    expect(wearable.stops, 1);
  });

  for (final device in const [
    DeviceInfo(id: 'coolwear:hr05-label-fixture', name: 'HR05'),
    DeviceInfo(id: 'qring:r21-label-fixture', name: 'R21'),
  ]) {
    testWidgets('${device.name} metric labels fit narrow large-text pages', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(320, 700));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final controller =
          AppController(
              MemorySessionVault(),
              _NoopApi(),
              MemoryHealthStore(),
              _NoopWearable(),
            )
            ..connectedDevice = device
            ..deviceCapabilityState = DeviceCapabilityState.ready
            ..capabilities = const DeviceCapabilities(
              metrics: {HealthMetric.hrv, HealthMetric.bodyTemperature},
            );
      addTearDown(controller.dispose);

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
      final hrvCard = find.byKey(const ValueKey('health-metric-hrv'));
      await tester.scrollUntilVisible(
        hrvCard,
        150,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: hrvCard, matching: find.text('心率变异性（HRV）')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
      await tester.tap(hrvCard);
      await tester.pumpAndSettle();
      expect(find.byType(HealthTrendPage), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(AppBar),
          matching: find.textContaining('心率变异性（HRV）'),
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
      Navigator.of(tester.element(find.byType(HealthTrendPage))).pop();
      await tester.pumpAndSettle();
      final temperatureCard = find.byKey(
        const ValueKey('health-metric-bodyTemperature'),
      );
      await tester.scrollUntilVisible(
        temperatureCard,
        -150,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: temperatureCard, matching: find.text('皮肤温度')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
      await tester.tap(temperatureCard);
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(AppBar),
          matching: find.textContaining('皮肤温度'),
        ),
        findsOneWidget,
      );
      expect(find.text('该时间段暂无数据'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('HRV manual measurement does not ask for ECG electrode contact', (
    tester,
  ) async {
    final wearable = _TrackingMeasurementWearable();
    final controller =
        AppController(
            MemorySessionVault(),
            _NoopApi(),
            MemoryHealthStore(),
            wearable,
          )
          ..connectedDevice = const DeviceInfo(id: 'watch-1', name: 'W9S')
          ..capabilities = const DeviceCapabilities(
            metrics: {HealthMetric.hrv},
          );
    for (final state in const [
      DeviceConnectionState.scanning,
      DeviceConnectionState.connecting,
      DeviceConnectionState.authenticating,
      DeviceConnectionState.syncing,
      DeviceConnectionState.ready,
    ]) {
      controller.deviceMachine.transition(state);
    }
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(
        theme: buildSaydianTheme(),
        home: HealthHistoryPage(
          controller: controller,
          metric: HealthMetric.hrv,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('health-measure-hrv')));
    await tester.pump();

    expect(find.text('心率变异性（HRV）测量'), findsOneWidget);
    expect(find.text('请将戒指贴合手指并保持静止，等待 HRV 测量结果'), findsOneWidget);
    expect(find.textContaining('心电电极'), findsNothing);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(wearable.starts, 1);
    expect(wearable.stops, 1);
  });

  test('measurement waits until the device history sync is complete', () async {
    final wearable = _TrackingMeasurementWearable();
    final controller =
        AppController(
            MemorySessionVault(),
            _NoopApi(),
            MemoryHealthStore(),
            wearable,
          )
          ..connectedDevice = const DeviceInfo(id: 'watch-1', name: 'QA Watch')
          ..capabilities = const DeviceCapabilities(
            metrics: {HealthMetric.heartRate},
          )
          ..isDeviceSyncing = true;
    for (final state in const [
      DeviceConnectionState.scanning,
      DeviceConnectionState.connecting,
      DeviceConnectionState.authenticating,
      DeviceConnectionState.syncing,
      DeviceConnectionState.ready,
    ]) {
      controller.deviceMachine.transition(state);
    }
    addTearDown(controller.dispose);

    expect(await controller.startMeasurement(HealthMetric.heartRate), isFalse);
    expect(wearable.starts, 0);
    expect(controller.deviceState, DeviceConnectionState.ready);
    expect(controller.errorMessage, contains('正在同步'));
  });

  test('blood pressure wear failure keeps the native guidance', () async {
    final controller =
        AppController(
            MemorySessionVault(),
            _NoopApi(),
            MemoryHealthStore(),
            _NotWornBloodPressureWearable(),
          )
          ..connectedDevice = const DeviceInfo(id: 'watch-1', name: 'QA Watch')
          ..capabilities = const DeviceCapabilities(
            metrics: {HealthMetric.bloodPressure},
          );
    for (final state in const [
      DeviceConnectionState.scanning,
      DeviceConnectionState.connecting,
      DeviceConnectionState.authenticating,
      DeviceConnectionState.syncing,
      DeviceConnectionState.ready,
    ]) {
      controller.deviceMachine.transition(state);
    }
    addTearDown(controller.dispose);

    expect(
      await controller.startMeasurement(HealthMetric.bloodPressure),
      isFalse,
    );
    expect(controller.deviceState, DeviceConnectionState.ready);
    expect(controller.errorMessage, contains('贴合手指'));
  });

  testWidgets(
    'health reminders offer urgent help without activating legacy defaults',
    (tester) async {
      final vault = MemorySessionVault();
      final controller = AppController(
        vault,
        _NoopApi(),
        MemoryHealthStore(),
        _NoopWearable(),
      );
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        MaterialApp(
          theme: buildSaydianTheme(),
          home: HealthWarningPage(controller: controller),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('health-reminder-center')), findsOneWidget);
      expect(
        find.byKey(const Key('health-reminder-urgent-help')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('warning-heart-rate-switch')), findsNothing);
      expect(controller.automaticHealthRemindersAvailable, isFalse);
      expect(vault.healthWarningSettings.heartRateEnabled, isFalse);
      await tester.tap(find.byKey(const Key('health-reminder-urgent-help')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('emergency-help-page')), findsOneWidget);
    },
  );

  testWidgets('device health monitoring hides unsupported model features', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final controller = AppController(
      MemorySessionVault(),
      _NoopApi(),
      MemoryHealthStore(),
      _PartialHealthMonitoringWearable(),
    )..connectedDevice = const DeviceInfo(id: 'watch-1', name: 'D9');
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(
        theme: buildSaydianTheme(),
        home: PermissionManagementPage(
          controller: controller,
          healthOnly: true,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('device-health-auto-heartRate')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('device-health-auto-bloodGlucose')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('device-health-heart-warning')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('device-health-auto-bloodPressure')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey('device-health-auto-bodyTemperature')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey('device-health-auto-hrv')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('device-health-auto-stress')),
      findsOneWidget,
    );
    expect(find.text('心率变异性（HRV）自动检测'), findsOneWidget);
    expect(find.text('压力自动检测'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('device-health-auto-heartRate24h')),
      findsOneWidget,
    );
    expect(find.text('24 小时心率'), findsOneWidget);
    expect(find.text('当前设备不支持此功能'), findsNothing);
    expect(find.text('查找设备'), findsOneWidget);
    expect(
      tester
          .widget<TextButton>(
            find.byKey(const ValueKey('health-monitoring-find-device')),
          )
          .onPressed,
      isNull,
    );
  });

  for (final size in [(332.0, 2.0), (390.0, 1.0)]) {
    for (final switches in [
      (true, true),
      (true, false),
      (false, true),
      (false, false),
    ]) {
      testWidgets(
        'shared monitoring interval appears once at $size with $switches',
        (tester) async {
          await tester.binding.setSurfaceSize(Size(size.$1, 844));
          addTearDown(() => tester.binding.setSurfaceSize(null));
          final bridge = _SharedHealthMonitoringWearable(
            switches.$1,
            switches.$2,
          );
          final controller =
              AppController(
                  MemorySessionVault(),
                  _NoopApi(),
                  MemoryHealthStore(),
                  bridge,
                )
                ..connectedDevice = const DeviceInfo(
                  id: 'coolwear:synthetic-monitoring',
                  name: 'Synthetic',
                );
          addTearDown(controller.dispose);
          await tester.pumpWidget(
            MaterialApp(
              theme: buildSaydianTheme(),
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: TextScaler.linear(size.$2)),
                child: child!,
              ),
              home: PermissionManagementPage(
                controller: controller,
                healthOnly: true,
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(
            find.byKey(const ValueKey('device-health-auto-heartRate')),
            findsOneWidget,
          );
          expect(
            find.byKey(const ValueKey('device-health-auto-bloodOxygen')),
            findsOneWidget,
          );
          expect(
            find.byKey(const ValueKey('device-health-interval-heartRate')),
            findsNothing,
          );
          expect(
            find.byKey(const ValueKey('device-health-interval-bloodOxygen')),
            findsNothing,
          );
          final shared = find.byKey(
            const ValueKey('device-health-interval-shared'),
          );
          await tester.ensureVisible(shared);
          await tester.pumpAndSettle();
          expect(find.text('共同监测间隔'), findsOneWidget);
          final dropdown = tester.widget<DropdownButton<int>>(shared);
          expect(dropdown.value, 30);
          expect(dropdown.onChanged != null, switches.$1 || switches.$2);
          if (dropdown.onChanged != null) {
            dropdown.onChanged!(60);
            await tester.pumpAndSettle();
            expect(
              bridge.writtenType,
              switches.$1 ? 'heartRate' : 'bloodOxygen',
            );
            expect(controller.autoMeasureIntervals['heartRate']!.minutes, 60);
            expect(controller.autoMeasureIntervals['bloodOxygen']!.minutes, 60);
          }
          expect(tester.takeException(), isNull);
        },
      );
    }
  }

  testWidgets(
    'independent monitoring intervals are not collapsed by equal values',
    (tester) async {
      final bridge = _SharedHealthMonitoringWearable(true, true);
      final controller =
          AppController(
              MemorySessionVault(),
              _NoopApi(),
              MemoryHealthStore(),
              bridge,
            )
            ..connectedDevice = const DeviceInfo(
              id: 'qring:synthetic-monitoring',
              name: 'Synthetic',
            );
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        MaterialApp(
          theme: buildSaydianTheme(),
          home: PermissionManagementPage(
            controller: controller,
            healthOnly: true,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('device-health-interval-heartRate')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('device-health-interval-bloodOxygen')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('device-health-interval-shared')),
        findsNothing,
      );
    },
  );

  testWidgets('monitoring find entry uses resolved device capability', (
    tester,
  ) async {
    final controller = AppController(
      MemorySessionVault(),
      _NoopApi(),
      MemoryHealthStore(),
      _PartialHealthMonitoringWearable(),
    )..connectedDevice = const DeviceInfo(id: 'ring-test', name: 'R21');
    addTearDown(controller.dispose);
    controller.capabilities = const DeviceCapabilities(
      metrics: {},
      features: {DeviceFeature.findWatch},
      integratedFeatures: {DeviceFeature.findWatch},
    );
    await tester.pumpWidget(
      MaterialApp(
        home: PermissionManagementPage(
          controller: controller,
          healthOnly: true,
        ),
      ),
    );
    await tester.pumpAndSettle();
    final action = find.byKey(const ValueKey('health-monitoring-find-device'));
    expect(tester.widget<TextButton>(action).onPressed, isNotNull);
    await tester.tap(action);
    await tester.pumpAndSettle();
    expect(find.byType(DeviceFeaturePage), findsOneWidget);
    expect(
      tester.widget<DeviceFeaturePage>(find.byType(DeviceFeaturePage)).feature,
      DeviceFeature.findWatch,
    );
    await tester.pageBack();
    await tester.pumpAndSettle();
    controller.connectedDevice = null;
    controller.notifyListeners();
    await tester.pump();
    expect(tester.widget<TextButton>(action).onPressed, isNull);
  });

  testWidgets('permissions page does not expose a ring find action', (
    tester,
  ) async {
    final controller = AppController(
      MemorySessionVault(),
      _NoopApi(),
      MemoryHealthStore(),
      _NoopWearable(),
    );
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(home: PermissionManagementPage(controller: controller)),
    );
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('health-monitoring-find-device')),
      findsNothing,
    );
  });

  testWidgets('CoolWear stale controls cannot overwrite a replaced device', (
    tester,
  ) async {
    final bridge = _DelayedControlWearable();
    final controller =
        AppController(
            MemorySessionVault(),
            _NoopApi(),
            MemoryHealthStore(),
            bridge,
          )
          ..connectedDevice = const DeviceInfo(id: 'coolwear:old', name: 'HR01')
          ..capabilities = const DeviceCapabilities(
            metrics: {},
            features: {DeviceFeature.gestureControl},
            integratedFeatures: {DeviceFeature.gestureControl},
          );
    addTearDown(controller.dispose);
    final read = controller.readDeviceFeature(DeviceFeature.gestureControl);
    final write = controller.writeDeviceFeature(DeviceFeature.gestureControl, {
      'mode': 1,
    });
    final action = controller.triggerDeviceAction(DeviceFeature.gestureControl);
    controller.connectedDevice = const DeviceInfo(
      id: 'coolwear:new',
      name: 'HR05',
    );
    controller.deviceFeatureData = {
      DeviceFeature.gestureControl: {'confirmedMode': 5},
    };
    controller.deviceFeatureBusy = {DeviceFeature.gestureControl};
    bridge.read.complete({'confirmedMode': 1});
    bridge.write.complete();
    bridge.action.complete();
    expect(await read, isEmpty);
    expect(await write, isFalse);
    expect(await action, isFalse);
    expect(controller.deviceFeatureData[DeviceFeature.gestureControl], {
      'confirmedMode': 5,
    });
    expect(
      controller.deviceFeatureBusy,
      contains(DeviceFeature.gestureControl),
    );
  });

  testWidgets(
    'CoolWear gesture selection confirms a command, not a physical action',
    (tester) async {
      final bridge = _ControlTrackingWearable();
      final controller =
          AppController(
              MemorySessionVault(),
              _NoopApi(),
              MemoryHealthStore(),
              bridge,
            )
            ..connectedDevice = const DeviceInfo(
              id: 'coolwear:test-device',
              name: 'HR01',
            )
            ..capabilities = const DeviceCapabilities(
              metrics: {},
              features: {DeviceFeature.gestureControl},
              integratedFeatures: {DeviceFeature.gestureControl},
            );
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: DeviceFeaturePage(
            controller: controller,
            feature: DeviceFeature.gestureControl,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.check_circle_rounded), findsNothing);
      await tester.ensureVisible(find.text('拍照'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('拍照'));
      await tester.pumpAndSettle();
      expect(bridge.lastWrite, {'mode': 4});
      expect(find.byIcon(Icons.check_circle_rounded), findsOneWidget);
      expect(find.text('戒指已收到设置'), findsOneWidget);
    },
  );

  testWidgets(
    'QRing gestures show reported modes and send raw expected state',
    (tester) async {
      final bridge = _QRingControlWearable();
      final controller =
          AppController(
              MemorySessionVault(),
              _NoopApi(),
              MemoryHealthStore(),
              bridge,
            )
            ..connectedDevice = const DeviceInfo(id: 'qring:owned', name: 'R21')
            ..capabilities = const DeviceCapabilities(
              metrics: {},
              features: {DeviceFeature.gestureControl},
              integratedFeatures: {DeviceFeature.gestureControl},
            );
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: DeviceFeaturePage(
            controller: controller,
            feature: DeviceFeature.gestureControl,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('gesture-mode-1')), findsOneWidget);
      expect(find.byKey(const ValueKey('gesture-mode-2')), findsNothing);
      expect(find.byKey(const ValueKey('gesture-mode-5')), findsNothing);
      await tester.ensureVisible(find.byKey(const ValueKey('gesture-mode-4')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('gesture-mode-4')));
      await tester.pumpAndSettle();
      expect(bridge.lastWrite, {'mode': 4, 'expectedMode': 2});
      expect(find.text('手势模式已保存'), findsOneWidget);
      expect(find.byIcon(Icons.check_circle_rounded), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'gesture timeout removes old confirmation and blocks unsafe retry',
    (tester) async {
      final bridge = _TimeoutControlWearable();
      final controller =
          AppController(
              MemorySessionVault(),
              _NoopApi(),
              MemoryHealthStore(),
              bridge,
            )
            ..connectedDevice = const DeviceInfo(
              id: 'coolwear:one',
              name: 'HR01',
            )
            ..capabilities = const DeviceCapabilities(
              metrics: {},
              features: {DeviceFeature.gestureControl},
              integratedFeatures: {DeviceFeature.gestureControl},
            );
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: DeviceFeaturePage(
            controller: controller,
            feature: DeviceFeature.gestureControl,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.check_circle_rounded), findsOneWidget);
      await tester.ensureVisible(find.text('拍照'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('拍照'));
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.check_circle_rounded), findsNothing);
      expect(find.text('手势设置尚未确认'), findsOneWidget);
      final photoTile = tester.widget<InkWell>(
        find.byKey(const ValueKey('gesture-mode-4')),
      );
      expect(photoTile.onTap, isNull);
      expect(tester.takeException(), isNull);
    },
  );

  for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
    testWidgets(
      'QRing photo opens preview; firmware is only in About Device: $platform',
      (tester) async {
        debugDefaultTargetPlatformOverride = platform;
        addTearDown(() => debugDefaultTargetPlatformOverride = null);
        final controller =
            AppController(
                MemorySessionVault(),
                _NoopApi(),
                MemoryHealthStore(),
                _QRingCameraWearable(),
              )
              ..connectedDevice = const DeviceInfo(id: 'qring:one', name: 'R21')
              ..deviceCapabilityState = DeviceCapabilityState.ready
              ..capabilities = const DeviceCapabilities(
                metrics: {},
                features: {DeviceFeature.camera},
                integratedFeatures: {DeviceFeature.camera},
              );
        addTearDown(controller.dispose);
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(body: DevicePage(controller: controller)),
          ),
        );
        await tester.pumpAndSettle();
        final firmware = find.byKey(const Key('device-functions-firmware'));
        expect(firmware, findsNothing);
        final about = find.text('关于设备');
        await tester.scrollUntilVisible(about, 180);
        await tester.pumpAndSettle();
        await Scrollable.ensureVisible(tester.element(about), alignment: 0.5);
        await tester.pumpAndSettle();
        await tester.tap(about);
        await tester.pumpAndSettle();
        final aboutFirmware = find.byKey(const Key('device-firmware-upgrade'));
        await tester.ensureVisible(aboutFirmware);
        await tester.tap(aboutFirmware);
        await tester.pumpAndSettle();
        expect(find.byType(DeviceFirmwarePage), findsOneWidget);
        expect(find.text('暂不支持在线升级。'), findsOneWidget);
        expect(controller.capabilities!.supportsOta, isFalse);
        await tester.pageBack();
        await tester.pumpAndSettle();
        await tester.pageBack();
        await tester.pumpAndSettle();
        await tester.drag(find.byType(ListView).first, const Offset(0, 600));
        await tester.pumpAndSettle();
        final camera = find.byKey(const Key('device-feature-camera'));
        await tester.ensureVisible(camera);
        await tester.tap(camera);
        // This navigation test has no phone camera plugin. Do not wait for an
        // indeterminate platform camera spinner or claim a real preview.
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.byType(DeviceFeaturePage), findsOneWidget);
        expect(
          find.byKey(const ValueKey('camera-shutter-button')),
          findsOneWidget,
        );
        expect(find.byType(QRingCameraPage), findsNothing);
        expect(tester.takeException(), isNull);
        debugDefaultTargetPlatformOverride = null;
      },
    );
  }

  testWidgets(
    'QRing camera saves only after readback and clears on device change',
    (tester) async {
      final bridge = _QRingCameraWearable();
      final controller =
          AppController(
              MemorySessionVault(),
              _NoopApi(),
              MemoryHealthStore(),
              bridge,
            )
            ..connectedDevice = const DeviceInfo(id: 'qring:one', name: 'R21')
            ..deviceCapabilityState = DeviceCapabilityState.ready
            ..capabilities = const DeviceCapabilities(
              metrics: {},
              features: {DeviceFeature.camera},
              integratedFeatures: {DeviceFeature.camera},
            );
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        MaterialApp(home: QRingCameraPage(controller: controller)),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('qring-camera-enabled')));
      await tester.pumpAndSettle();
      expect(bridge.writes, [
        {'enabled': true, 'expectedMode': 0},
      ]);
      expect(find.text('已开启'), findsOneWidget);
      bridge.failWrite = true;
      await tester.tap(find.byKey(const Key('qring-camera-enabled')));
      await tester.pumpAndSettle();
      expect(find.text('已开启'), findsNothing);
      expect(find.text('状态未知'), findsOneWidget);
      expect(
        tester
            .widget<SwitchListTile>(
              find.byKey(const Key('qring-camera-enabled')),
            )
            .onChanged,
        isNull,
      );
      controller.connectedDevice = const DeviceInfo(
        id: 'coolwear:two',
        name: 'HR01',
      );
      controller.notifyListeners();
      await tester.pumpAndSettle();
      expect(find.text('请连接支持相机遥控的戒指'), findsOneWidget);
      expect(find.text('拍照状态未确认，请重新连接'), findsNothing);
    },
  );

  testWidgets('QRing camera rejects stale read and fits large narrow screens', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final delayed = Completer<Map<String, Object?>>();
    final bridge = _QRingCameraWearable()..delayedRead = delayed;
    final controller =
        AppController(
            MemorySessionVault(),
            _NoopApi(),
            MemoryHealthStore(),
            bridge,
          )
          ..connectedDevice = const DeviceInfo(id: 'qring:one', name: 'R21')
          ..deviceCapabilityState = DeviceCapabilityState.ready
          ..capabilities = const DeviceCapabilities(
            metrics: {},
            features: {DeviceFeature.camera},
            integratedFeatures: {DeviceFeature.camera},
          );
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: const TextScaler.linear(2)),
          child: child!,
        ),
        home: QRingCameraPage(controller: controller),
      ),
    );
    await tester.pump();
    controller.connectedDevice = null;
    controller.notifyListeners();
    delayed.complete({'mode': 5, 'enabled': true, 'touch': false});
    await tester.pumpAndSettle();
    expect(find.text('已开启'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('firmware entry opens without claiming an available upgrade', (
    tester,
  ) async {
    final controller =
        AppController(
            MemorySessionVault(),
            _NoopApi(),
            MemoryHealthStore(),
            _NoopWearable(),
          )
          ..connectedDevice = const DeviceInfo(
            id: 'coolwear:test-device',
            name: 'HR01',
            firmwareVersion: '758.2.1.9.0',
          )
          ..capabilities = const DeviceCapabilities(
            metrics: {},
            supportsOta: true,
          );
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(home: DeviceInfoPage(controller: controller)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('device-firmware-upgrade')));
    await tester.pumpAndSettle();
    expect(find.byType(DeviceFirmwarePage), findsOneWidget);
    expect(find.text('当前固件：758.2.1.9.0'), findsOneWidget);
    expect(find.text('暂不支持在线升级。'), findsOneWidget);
    expect(find.textContaining('已是最新'), findsNothing);
    expect(find.text('立即升级'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('firmware page clears disconnected device and refresh failures', (
    tester,
  ) async {
    final bridge = _FirmwareDetailsWearable();
    final controller = AppController(
      MemorySessionVault(),
      _NoopApi(),
      MemoryHealthStore(),
      bridge,
    )..connectedDevice = const DeviceInfo(id: 'coolwear:one', name: 'HR01');
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(home: DeviceFirmwarePage(controller: controller)),
    );
    await tester.pumpAndSettle();
    expect(find.text('未读到固件版本'), findsOneWidget);
    await tester.tap(find.byKey(const Key('firmware-refresh-device')));
    await tester.pumpAndSettle();
    expect(find.text('设备信息刷新失败，重试'), findsOneWidget);
    controller.connectedDevice = null;
    controller.notifyListeners();
    await tester.pumpAndSettle();
    expect(find.text('设备信息刷新失败，重试'), findsNothing);
    expect(find.text('未连接设备'), findsOneWidget);
    expect(find.text('连接戒指后可查看最新的固件信息。'), findsOneWidget);
    expect(find.byKey(const Key('firmware-refresh-device')), findsNothing);
    expect(bridge.reads, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'firmware page shows refreshed version and fits narrow large text',
    (tester) async {
      tester.view.physicalSize = const Size(320, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final bridge = _FirmwareDetailsWearable()
        ..details = const DeviceInfo(
          id: 'coolwear:one',
          name: 'HR01',
          firmwareVersion: '758.2.1.9.0',
        );
      final controller = AppController(
        MemorySessionVault(),
        _NoopApi(),
        MemoryHealthStore(),
        bridge,
      )..connectedDevice = const DeviceInfo(id: 'coolwear:one', name: 'HR01');
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(2)),
            child: child!,
          ),
          home: DeviceFirmwarePage(controller: controller),
        ),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const Key('firmware-refresh-device')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('firmware-refresh-device')));
      await tester.pumpAndSettle();
      expect(find.text('当前固件：758.2.1.9.0'), findsOneWidget);
      expect(bridge.reads, 1);
      expect(tester.takeException(), isNull);
    },
  );

  for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
    testWidgets('gesture usage guide is shared: $platform', (tester) async {
      debugDefaultTargetPlatformOverride = platform;
      try {
        final bridge = _ControlTrackingWearable();
        final controller =
            AppController(
                MemorySessionVault(),
                _NoopApi(),
                MemoryHealthStore(),
                bridge,
              )
              ..connectedDevice = const DeviceInfo(
                id: 'coolwear:test-device',
                name: 'HR01',
              )
              ..capabilities = const DeviceCapabilities(
                metrics: {},
                features: {DeviceFeature.gestureControl},
                integratedFeatures: {DeviceFeature.gestureControl},
              );
        addTearDown(controller.dispose);
        await tester.pumpWidget(
          MaterialApp(
            home: DeviceFeaturePage(
              controller: controller,
              feature: DeviceFeature.gestureControl,
            ),
          ),
        );
        await tester.pumpAndSettle();
        final guide = find.byKey(const ValueKey('ring-gesture-guide'));
        expect(guide, findsOneWidget);
        await tester.ensureVisible(find.text('使用说明'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('使用说明'));
        await tester.pumpAndSettle();
        expect(find.text('操作方法'), findsOneWidget);
        expect(find.text('没有反应？'), findsOneWidget);
        expect(
          find.textContaining(
            platform == TargetPlatform.iOS
                ? '到iPhone“设置 → 蓝牙”确认配对'
                : '到安卓手机“设置 → 蓝牙”确认配对',
          ),
          findsOneWidget,
        );
        expect(find.textContaining('晃动手指或双击戒指'), findsOneWidget);
        expect(
          find.textContaining('打开“${DeviceFeature.camera.label}”'),
          findsOneWidget,
        );
        expect(bridge.lastWrite, isNull);
        expect(find.byIcon(Icons.check_rounded), findsNothing);
        expect(tester.takeException(), isNull);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });
  }

  testWidgets(
    'CoolWear call reminder separates device switch from iOS authorization',
    (tester) async {
      final bridge = _ControlTrackingWearable();
      final controller =
          AppController(
              MemorySessionVault(),
              _NoopApi(),
              MemoryHealthStore(),
              bridge,
            )
            ..connectedDevice = const DeviceInfo(
              id: 'coolwear:test-device',
              name: 'HR01',
            )
            ..capabilities = const DeviceCapabilities(
              metrics: {},
              features: {DeviceFeature.callReminder},
              integratedFeatures: {DeviceFeature.callReminder},
            );
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: DeviceFeaturePage(
            controller: controller,
            feature: DeviceFeature.callReminder,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('蓝牙通知未授权'), findsOneWidget);
      expect(
        tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value,
        isFalse,
      );
      await tester.tap(find.byType(SwitchListTile));
      await tester.pumpAndSettle();
      expect(bridge.lastWrite?['incomingCall'], isTrue);
      expect(
        tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value,
        isTrue,
      );
      expect(find.text('蓝牙通知未授权'), findsOneWidget);
      expect(find.text('通知使用权已允许'), findsNothing);
    },
  );

  testWidgets(
    'Android phone call relay shows notification access rather than iPhone pairing help',
    (tester) async {
      final bridge = _PhoneRelayTrackingWearable();
      final controller =
          AppController(
              MemorySessionVault(),
              _NoopApi(),
              MemoryHealthStore(),
              bridge,
            )
            ..connectedDevice = const DeviceInfo(
              id: 'coolwear:relay',
              name: 'R7Pro',
            )
            ..capabilities = const DeviceCapabilities(
              metrics: {},
              features: {
                DeviceFeature.callReminder,
                DeviceFeature.notifications,
              },
              integratedFeatures: {
                DeviceFeature.callReminder,
                DeviceFeature.notifications,
              },
            );
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: DeviceFeaturePage(
            controller: controller,
            feature: DeviceFeature.callReminder,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('还需允许通知使用权'), findsOneWidget);
      expect(find.textContaining('这不是“允许发送通知”'), findsOneWidget);
      expect(find.text('去设置'), findsOneWidget);
      expect(find.textContaining('iPhone'), findsNothing);
      expect(
        tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value,
        false,
      );
      await tester.tap(find.byType(SwitchListTile));
      await tester.pumpAndSettle();
      expect(bridge.lastWrite?['incomingCall'], true);
      expect(find.text('通知使用权已允许'), findsNothing);
    },
  );

  for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
    testWidgets('CoolWear find controls match $platform transport', (
      tester,
    ) async {
      debugDefaultTargetPlatformOverride = platform;
      try {
        final bridge = _FindTrackingWearable();
        final controller =
            AppController(
                MemorySessionVault(),
                _NoopApi(),
                MemoryHealthStore(),
                bridge,
              )
              ..connectedDevice = const DeviceInfo(
                id: 'coolwear:test-device',
                name: 'HR01',
              );
        controller.capabilities = const DeviceCapabilities(
          metrics: {},
          features: {DeviceFeature.findWatch},
          integratedFeatures: {DeviceFeature.findWatch},
        );
        addTearDown(controller.dispose);
        await tester.pumpWidget(
          MaterialApp(
            home: DeviceFeaturePage(
              controller: controller,
              feature: DeviceFeature.findWatch,
            ),
          ),
        );
        await tester.pumpAndSettle();
        final button = find.byType(FilledButton);
        await tester.tap(button);
        await tester.pumpAndSettle();
        expect(bridge.commands, [true]);
        expect(find.text('戒指正在响铃或振动'), findsNothing);
        if (platform == TargetPlatform.iOS) {
          expect(tester.widget<FilledButton>(button).onPressed, isNotNull);
          await tester.tap(button);
          await tester.pumpAndSettle();
          expect(bridge.commands, [true, false]);
        } else {
          expect(tester.widget<FilledButton>(button).onPressed, isNull);
          await tester.pump(const Duration(seconds: 7));
          await tester.pumpAndSettle();
          expect(tester.widget<FilledButton>(button).onPressed, isNotNull);
          expect(bridge.commands, [true]);
        }
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });
  }

  for (final errorCode in [
    'HEART_NOT_WORN',
    'MEASUREMENT_NOT_WORN',
    'MEASUREMENT_FAILED',
  ]) {
    testWidgets('$errorCode stops progress and offers retry', (tester) async {
      final wearable = _EventMeasurementWearable();
      final controller = AppController(
        MemorySessionVault(),
        _NoopApi(),
        MemoryHealthStore(),
        wearable,
      );
      await controller.initialize();
      controller.connectedDevice = const DeviceInfo(id: 'watch-1', name: 'W9S');
      controller.capabilities = const DeviceCapabilities(
        metrics: {HealthMetric.heartRate},
      );
      for (final state in const [
        DeviceConnectionState.scanning,
        DeviceConnectionState.connecting,
        DeviceConnectionState.authenticating,
        DeviceConnectionState.syncing,
        DeviceConnectionState.ready,
      ]) {
        controller.deviceMachine.transition(state);
      }
      addTearDown(() async {
        controller.dispose();
        await wearable.close();
      });

      await tester.pumpWidget(
        MaterialApp(
          theme: buildSaydianTheme(),
          home: AllHealthDataPage(controller: controller),
        ),
      );
      await tester.pump();
      await tester.tap(find.text('心率').first);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('health-measure-heart_rate')));
      await tester.pump();
      wearable.emit(
        WearableEvent(
          type: 'error',
          payload: {'code': errorCode, 'message': '请正确佩戴戒指后重新测量心率'},
        ),
      );
      await tester.pump();

      expect(find.text('请正确佩戴戒指后重新测量心率'), findsOneWidget);
      expect(find.text('重新测量'), findsOneWidget);
      expect(find.byType(LinearProgressIndicator), findsNothing);
      expect(controller.deviceState, DeviceConnectionState.ready);
    });
  }

  testWidgets('body composition contact progress shows wearable guidance', (
    tester,
  ) async {
    final wearable = _EventMeasurementWearable();
    final controller = AppController(
      MemorySessionVault(),
      _NoopApi(),
      MemoryHealthStore(),
      wearable,
    );
    await controller.initialize();
    controller.connectedDevice = const DeviceInfo(id: 'watch-1', name: 'W9S');
    controller.capabilities = const DeviceCapabilities(
      metrics: {HealthMetric.bodyComposition},
    );
    for (final state in const [
      DeviceConnectionState.scanning,
      DeviceConnectionState.connecting,
      DeviceConnectionState.authenticating,
      DeviceConnectionState.syncing,
      DeviceConnectionState.ready,
    ]) {
      controller.deviceMachine.transition(state);
    }
    addTearDown(() async {
      controller.dispose();
      await wearable.close();
    });

    await tester.pumpWidget(
      MaterialApp(
        theme: buildSaydianTheme(),
        home: HealthHistoryPage(
          controller: controller,
          metric: HealthMetric.bodyComposition,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('health-measure-body_composition')));
    await tester.pump();
    wearable.emit(
      const WearableEvent(
        type: 'measurementProgress',
        payload: {
          'metric': 'body_composition',
          'progress': 12,
          'deviceState': 'UNPASS_WEAR',
        },
      ),
    );
    await tester.pump();

    expect(find.text('未检测到正确接触，请确认戒指贴合手指并按页面指引调整接触位置'), findsOneWidget);
    expect(find.text('测量进度 12%'), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(wearable.stops, 1);
  });

  testWidgets('ECG wear flag keeps measurement open and asks for contact', (
    tester,
  ) async {
    final wearable = _EventMeasurementWearable();
    final controller = AppController(
      MemorySessionVault(),
      _NoopApi(),
      MemoryHealthStore(),
      wearable,
    );
    await controller.initialize();
    controller.connectedDevice = const DeviceInfo(id: 'watch-1', name: 'W9S');
    controller.capabilities = const DeviceCapabilities(
      metrics: {HealthMetric.ecg},
    );
    for (final state in const [
      DeviceConnectionState.scanning,
      DeviceConnectionState.connecting,
      DeviceConnectionState.authenticating,
      DeviceConnectionState.syncing,
      DeviceConnectionState.ready,
    ]) {
      controller.deviceMachine.transition(state);
    }
    addTearDown(() async {
      controller.dispose();
      await wearable.close();
    });

    await tester.pumpWidget(
      MaterialApp(
        theme: buildSaydianTheme(),
        home: HealthHistoryPage(
          controller: controller,
          metric: HealthMetric.ecg,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('health-measure-ecg')));
    await tester.pump();
    wearable.emit(
      const WearableEvent(
        type: 'measurementProgress',
        payload: {
          'metric': 'ecg',
          'progress': 2,
          'deviceState': 'FREE',
          'wear': 1,
        },
      ),
    );
    await tester.pump();

    expect(find.text('未检测到电极接触，请正确佩戴戒指并将手指持续贴在心电电极上'), findsOneWidget);
    expect(find.text('测量进度 2%'), findsOneWidget);
    expect(controller.deviceState, DeviceConnectionState.measuring);
    expect(controller.measurementErrorMessage, isNull);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(wearable.stops, 1);
  });

  testWidgets('watch-side ECG metrics do not claim a missing waveform', (
    tester,
  ) async {
    final controller = AppController(
      MemorySessionVault(),
      _NoopApi(),
      MemoryHealthStore(),
      _NoopWearable(),
    );
    await controller.initialize();
    addTearDown(controller.dispose);
    final record = HealthRecord(
      id: 'watch-ecg-history-1',
      metric: HealthMetric.ecg,
      values: const {
        'meanHeartRate': 79,
        'averageHRV': 52,
        'averageTimeInterval': 372,
        'sampleFrequency': 500,
      },
      unit: '',
      measuredAt: DateTime.utc(2026, 8, 28, 15, 8, 22),
      timezone: '+08:00',
      deviceId: 'W9S',
      firmwareVersion: '00.16.06',
      quality: 'device_reported',
      source: MeasurementSource.wearable,
      rawVersion: 1,
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: buildSaydianTheme(),
        home: HealthRecordDetailPage(controller: controller, record: record),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('戒指未返回可用心电波形'), findsOneWidget);
    expect(find.byType(LineChart), findsNothing);
  });

  testWidgets('health record detail honors the stored measurement timezone', (
    tester,
  ) async {
    final controller = AppController(
      MemorySessionVault(),
      _NoopApi(),
      MemoryHealthStore(),
      _NoopWearable(),
    );
    await controller.initialize();
    addTearDown(controller.dispose);
    final record = HealthRecord(
      id: 'timezone-heart-rate',
      metric: HealthMetric.heartRate,
      values: const {'value': 80},
      unit: 'bpm',
      measuredAt: DateTime.utc(2026, 8, 13, 1, 5),
      timezone: '+08:00',
      deviceId: 'watch',
      firmwareVersion: '1.0',
      quality: 'sdk',
      source: MeasurementSource.wearable,
      rawVersion: 1,
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: buildSaydianTheme(),
        home: HealthRecordDetailPage(controller: controller, record: record),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('2026-08-13 09:05'), findsOneWidget);
  });

  testWidgets('sleep record detail never labels awake minutes as hours', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(430, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final store = MemoryHealthStore();
    final controller = AppController(
      MemorySessionVault(),
      _NoopApi(),
      store,
      _NoopWearable(),
    );
    addTearDown(controller.dispose);
    final record = HealthRecord(
      id: 'qring-sleep-detail-units',
      metric: HealthMetric.sleep,
      values: const {
        'value': 7,
        'awakeMinutes': 20,
        'deepHours': 2,
        'lightHours': 4,
        'remHours': 1,
        'score': 85,
        'efficiency': 92,
      },
      unit: 'h',
      measuredAt: DateTime.utc(2026, 9, 30),
      timezone: '+08:00',
      deviceId: 'qring:test',
      firmwareVersion: 'test',
      quality: 'device_reported',
      source: MeasurementSource.wearable,
      rawVersion: 1,
    );
    await store.initialize();
    await store.upsert([record]);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildSaydianTheme(),
        locale: const Locale('zh'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: HealthRecordDetailPage(controller: controller, record: record),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('清醒'), findsOneWidget);
    expect(find.text('20分钟'), findsOneWidget);
    expect(find.text('20 h'), findsNothing);
    expect(find.text('awakeMinutes'), findsNothing);
    expect(find.text('深睡'), findsOneWidget);
    expect(find.text('2小时0分'), findsOneWidget);
    expect(find.text('快速眼动'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('85 分'), 220);
    expect(find.text('85 分'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('92 %'), 220);
    expect(find.text('92 %'), findsOneWidget);
    expect(find.text('建议结合长期趋势观察'), findsNothing);
    expect(find.text('查看长期趋势更有参考价值'), findsNothing);
  });

  test('repeated watch ECG history is shown once after later syncs', () async {
    final store = MemoryHealthStore();
    await store.initialize();
    final measuredAt = DateTime.utc(2026, 8, 28, 15, 8, 22, 100);
    await store.upsert([
      HealthRecord(
        id: 'watch-ecg-first-read',
        metric: HealthMetric.ecg,
        values: const {'meanHeartRate': 79},
        unit: '',
        measuredAt: measuredAt,
        timezone: '+08:00',
        deviceId: 'W9S',
        firmwareVersion: '00.16.06',
        quality: 'device_reported',
        source: MeasurementSource.wearable,
        rawVersion: 1,
      ),
      HealthRecord(
        id: 'watch-ecg-later-read',
        metric: HealthMetric.ecg,
        values: const {'meanHeartRate': 79, 'averageHRV': 52},
        unit: '',
        measuredAt: measuredAt.add(const Duration(milliseconds: 700)),
        timezone: '+08:00',
        deviceId: 'W9S',
        firmwareVersion: '00.16.06',
        quality: 'device_reported',
        source: MeasurementSource.wearable,
        rawVersion: 1,
      ),
    ]);
    final controller = AppController(
      MemorySessionVault(),
      _NoopApi(),
      store,
      _NoopWearable(),
    );
    addTearDown(controller.dispose);

    final records = await controller.loadHealthRecords(
      metric: HealthMetric.ecg,
      start: DateTime.utc(2026, 8, 28),
      end: DateTime.utc(2026, 8, 29),
    );

    expect(records, hasLength(1));
    expect(records.single.id, 'watch-ecg-later-read');
  });

  test(
    'legacy threshold alone cannot activate unreviewed physiological reminders',
    () async {
      final wearable = _EventMeasurementWearable();
      final vault = MemorySessionVault()
        ..healthWarningSettings = const HealthWarningSettings(
          heartRateEnabled: true,
          heartRateUpper: 100,
        );
      final controller = AppController(
        vault,
        _NoopApi(),
        MemoryHealthStore(),
        wearable,
      );
      await controller.initialize();
      await controller.connectDevice(const DeviceInfo(id: 'W9S', name: 'W9S'));
      await Future<void>.delayed(Duration.zero);
      addTearDown(() async {
        controller.dispose();
        await wearable.close();
      });

      wearable.emit(
        WearableEvent(
          type: 'healthRecord',
          payload: HealthRecord(
            id: 'warning-heart-1',
            metric: HealthMetric.heartRate,
            values: const {'value': 128},
            unit: 'bpm',
            measuredAt: DateTime.now().toUtc(),
            timezone: '+08:00',
            deviceId: 'W9S',
            firmwareVersion: '00.20.01',
            quality: 'good',
            source: MeasurementSource.wearable,
            rawVersion: 1,
          ).toJson(),
        ),
      );
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);

      expect(controller.activeHealthWarningAlert, isNull);
      expect(controller.healthWarningAlerts, isEmpty);
      expect(controller.automaticHealthRemindersAvailable, isFalse);
    },
  );

  test(
    'valid wearable result is visible before encrypted storage finishes',
    () async {
      final wearable = _EventMeasurementWearable();
      final store = _DelayedUpsertHealthStore();
      final controller = AppController(
        MemorySessionVault(),
        _NoopApi(),
        store,
        wearable,
      );
      await controller.initialize();
      controller.connectedDevice = const DeviceInfo(id: 'watch-1', name: 'W9S');
      controller.capabilities = const DeviceCapabilities(
        metrics: {HealthMetric.bloodOxygen},
      );
      for (final state in const [
        DeviceConnectionState.scanning,
        DeviceConnectionState.connecting,
        DeviceConnectionState.authenticating,
        DeviceConnectionState.syncing,
        DeviceConnectionState.ready,
      ]) {
        controller.deviceMachine.transition(state);
      }
      await controller.startMeasurement(HealthMetric.bloodOxygen);
      addTearDown(() async {
        if (!store.release.isCompleted) store.release.complete();
        controller.dispose();
        await wearable.close();
      });

      wearable.emit(
        WearableEvent(
          type: 'healthRecord',
          payload: HealthRecord(
            id: 'oxygen-immediate-1',
            metric: HealthMetric.bloodOxygen,
            values: const {'value': 97},
            unit: '%',
            measuredAt: DateTime.now().toUtc(),
            timezone: '+08:00',
            deviceId: 'watch-1',
            firmwareVersion: '00.20.01',
            quality: 'good',
            source: MeasurementSource.wearable,
            origin: MeasurementOrigin.appMeasurement,
            rawVersion: 1,
          ).toJson(),
        ),
      );

      expect(controller.deviceState, DeviceConnectionState.ready);
      expect(controller.healthRecords.single.values['value'], 97);
      expect(store.persistedRecords, isEmpty);

      store.release.complete();
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      expect(store.persistedRecords.single.values['value'], 97);
    },
  );

  testWidgets(
    'health trend stops spinning while the encrypted refresh is queued',
    (tester) async {
      final store = _DelayedRangeHealthStore();
      final controller = AppController(
        MemorySessionVault(),
        _NoopApi(),
        store,
        _NoopWearable(),
      );
      await controller.initialize();
      controller.connectedDevice = const DeviceInfo(id: 'watch-1', name: 'W9S');
      controller.capabilities = const DeviceCapabilities(
        metrics: {HealthMetric.ecg},
        manualMetrics: {HealthMetric.ecg},
      );
      for (final state in const [
        DeviceConnectionState.scanning,
        DeviceConnectionState.connecting,
        DeviceConnectionState.authenticating,
        DeviceConnectionState.syncing,
        DeviceConnectionState.ready,
      ]) {
        controller.deviceMachine.transition(state);
      }
      addTearDown(controller.dispose);
      final now = DateTime.now();
      final measuredAt = DateTime(now.year, now.month, now.day - 1, 12);
      await store.upsert([
        for (var index = 0; index < 4; index++)
          HealthRecord(
            id: 'ecg-existing-$index',
            metric: HealthMetric.ecg,
            values: {'meanHeartRate': 77 + index},
            unit: '',
            measuredAt: measuredAt.subtract(Duration(minutes: 20 - index)),
            timezone: '+08:00',
            deviceId: 'W9S',
            firmwareVersion: '00.20.01',
            quality: 'device_reported',
            source: MeasurementSource.wearable,
            rawVersion: 1,
          ),
      ]);

      await tester.pumpWidget(
        MaterialApp(
          theme: buildSaydianTheme(),
          home: HealthTrendPage(
            controller: controller,
            metric: HealthMetric.ecg,
            initialDate: measuredAt,
            onMeasure: (_) async {
              controller.healthRecords = [
                HealthRecord(
                  id: 'ecg-visible-before-disk',
                  metric: HealthMetric.ecg,
                  values: const {'meanHeartRate': 82},
                  unit: '',
                  measuredAt: measuredAt,
                  timezone: '+08:00',
                  deviceId: 'W9S',
                  firmwareVersion: '00.20.01',
                  quality: 'device_reported',
                  source: MeasurementSource.wearable,
                  rawVersion: 1,
                ),
              ];
              store.blockRanges();
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('手动测量'));
      await tester.pump();
      await tester.pump();

      expect(find.text('测量中'), findsNothing);
      expect(find.text('手动测量'), findsOneWidget);
      expect(find.text('82'), findsWidgets);
      expect(find.text('5 条'), findsWidgets);

      store.releaseRanges();
      await tester.pumpAndSettle();
    },
  );

  for (final completes in [true, false]) {
    testWidgets(
      'historical trend ${completes ? 'follows an actual result date' : 'keeps its date when measurement is cancelled'}',
      (tester) async {
        final wearable = _EventMeasurementWearable();
        final controller = AppController(
          MemorySessionVault(),
          _NoopApi(),
          MemoryHealthStore(),
          wearable,
        );
        await controller.initialize();
        controller.connectedDevice = const DeviceInfo(
          id: 'synthetic-ring',
          name: 'R21',
        );
        controller.capabilities = const DeviceCapabilities(
          metrics: {HealthMetric.heartRate},
          manualMetrics: {HealthMetric.heartRate},
        );
        for (final state in const [
          DeviceConnectionState.scanning,
          DeviceConnectionState.connecting,
          DeviceConnectionState.authenticating,
          DeviceConnectionState.syncing,
          DeviceConnectionState.ready,
        ]) {
          controller.deviceMachine.transition(state);
        }
        addTearDown(() async {
          controller.dispose();
          await wearable.close();
        });
        final resultDate = DateTime.now();
        final historicalDate = resultDate.subtract(const Duration(days: 3));
        String label(DateTime date) =>
            '${date.year}年${date.month}月${date.day}日';
        await tester.pumpWidget(
          MaterialApp(
            theme: buildSaydianTheme(),
            home: HealthTrendPage(
              controller: controller,
              metric: HealthMetric.heartRate,
              initialDate: historicalDate,
              onMeasure: (_) async {
                await controller.startMeasurement(HealthMetric.heartRate);
                if (!completes) {
                  await controller.stopMeasurement(HealthMetric.heartRate);
                  return;
                }
                wearable.emit(
                  WearableEvent(
                    type: 'healthRecord',
                    payload: HealthRecord(
                      id: 'synthetic-date-result',
                      metric: HealthMetric.heartRate,
                      values: const {'value': 73},
                      unit: 'bpm',
                      measuredAt: resultDate.toUtc(),
                      timezone: '+08:00',
                      deviceId: 'synthetic-ring',
                      firmwareVersion: 'synthetic',
                      quality: 'good',
                      source: MeasurementSource.wearable,
                      origin: MeasurementOrigin.appMeasurement,
                      rawVersion: 1,
                    ).toJson(),
                  ),
                );
              },
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text(label(historicalDate)), findsOneWidget);
        await tester.tap(find.text('手动测量'));
        await tester.pumpAndSettle();
        expect(
          find.text(label(completes ? resultDate : historicalDate)),
          findsOneWidget,
        );
        expect(
          controller.measurementResult?.id,
          completes ? 'synthetic-date-result' : null,
        );
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('health trend passes its live context to manual measurement', (
    tester,
  ) async {
    final controller = AppController(
      MemorySessionVault(),
      _NoopApi(),
      MemoryHealthStore(),
      _NoopWearable(),
    );
    await controller.initialize();
    controller.connectedDevice = const DeviceInfo(id: 'watch-1', name: 'W9S');
    controller.capabilities = const DeviceCapabilities(
      metrics: {HealthMetric.heartRate},
      manualMetrics: {HealthMetric.heartRate},
    );
    for (final state in const [
      DeviceConnectionState.scanning,
      DeviceConnectionState.connecting,
      DeviceConnectionState.authenticating,
      DeviceConnectionState.syncing,
      DeviceConnectionState.ready,
    ]) {
      controller.deviceMachine.transition(state);
    }
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(
        theme: buildSaydianTheme(),
        home: HealthTrendPage(
          controller: controller,
          metric: HealthMetric.heartRate,
          onMeasure: (pageContext) => showDialog<void>(
            context: pageContext,
            builder: (dialogContext) => AlertDialog(
              title: const Text('测量上下文有效'),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  child: const Text('完成'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('手动测量'));
    await tester.pump();
    expect(find.text('测量上下文有效'), findsOneWidget);
    await tester.tap(find.text('完成'));
    await tester.pumpAndSettle();
  });

  testWidgets('manual button enables when ring reconnects on an open trend', (
    tester,
  ) async {
    final controller = AppController(
      MemorySessionVault(),
      _NoopApi(),
      MemoryHealthStore(),
      _NoopWearable(),
    );
    await controller.initialize();
    addTearDown(controller.dispose);
    var opens = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildSaydianTheme(),
        home: HealthTrendPage(
          controller: controller,
          metric: HealthMetric.heartRate,
          onMeasure: (_) async {
            opens++;
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    final button = find.byKey(const Key('health-measure-heart_rate'));
    expect(button, findsNothing);

    controller.connectedDevice = const DeviceInfo(id: 'ring-1', name: 'HR01');
    controller.capabilities = const DeviceCapabilities(
      metrics: {HealthMetric.heartRate},
      manualMetrics: {HealthMetric.heartRate},
    );
    for (final state in const [
      DeviceConnectionState.scanning,
      DeviceConnectionState.connecting,
      DeviceConnectionState.authenticating,
      DeviceConnectionState.syncing,
      DeviceConnectionState.ready,
    ]) {
      controller.deviceMachine.transition(state);
    }
    controller.notifyListeners();
    await tester.pump();
    expect(button, findsOneWidget);
    expect(tester.widget<FilledButton>(button).onPressed, isNotNull);
    await tester.tap(button);
    await tester.pump();
    expect(opens, 1);
  });

  testWidgets('manual result arriving after dialog opens replaces spinner', (
    tester,
  ) async {
    final wearable = _EventMeasurementWearable();
    final controller = AppController(
      MemorySessionVault(),
      _NoopApi(),
      MemoryHealthStore(),
      wearable,
    );
    await controller.initialize();
    controller.connectedDevice = const DeviceInfo(id: 'watch-1', name: 'HR01');
    controller.capabilities = const DeviceCapabilities(
      metrics: {HealthMetric.heartRate},
      manualMetrics: {HealthMetric.heartRate},
    );
    for (final state in const [
      DeviceConnectionState.scanning,
      DeviceConnectionState.connecting,
      DeviceConnectionState.authenticating,
      DeviceConnectionState.syncing,
      DeviceConnectionState.ready,
    ]) {
      controller.deviceMachine.transition(state);
    }
    addTearDown(() async {
      controller.dispose();
      await wearable.close();
    });

    await tester.pumpWidget(
      MaterialApp(
        theme: buildSaydianTheme(),
        home: Scaffold(body: HealthPage(controller: controller)),
      ),
    );
    await tester.tap(find.text('心率').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('手动测量'));
    await tester.pump();
    expect(find.text('请戴好戒指并保持静止\n等待戒指返回测量结果'), findsOneWidget);

    wearable.emit(
      WearableEvent(
        type: 'healthRecord',
        payload: HealthRecord(
          id: 'heart-from-real-ring',
          metric: HealthMetric.heartRate,
          values: const {'value': 72},
          unit: 'bpm',
          measuredAt: DateTime.now().toUtc(),
          timezone: '+08:00',
          deviceId: 'watch-1',
          firmwareVersion: '758.1.1.8.0',
          quality: 'unknown',
          source: MeasurementSource.wearable,
          rawVersion: 1,
        ).toJson(),
      ),
    );
    await tester.pump();
    expect(find.text('72 bpm'), findsWidgets);
    expect(find.text('请戴好戒指并保持静止\n等待戒指返回测量结果'), findsNothing);
    expect(find.text('完成'), findsOneWidget);
  });

  test('a disconnected ring ends an in-flight manual measurement', () async {
    final wearable = _EventMeasurementWearable();
    final controller = AppController(
      MemorySessionVault(),
      _NoopApi(),
      MemoryHealthStore(),
      wearable,
    );
    await controller.initialize();
    controller.connectedDevice = const DeviceInfo(id: 'ring-1', name: 'HR01');
    controller.capabilities = const DeviceCapabilities(
      metrics: {HealthMetric.bloodOxygen},
      manualMetrics: {HealthMetric.bloodOxygen},
    );
    for (final state in const [
      DeviceConnectionState.scanning,
      DeviceConnectionState.connecting,
      DeviceConnectionState.authenticating,
      DeviceConnectionState.syncing,
      DeviceConnectionState.ready,
    ]) {
      controller.deviceMachine.transition(state);
    }
    addTearDown(() async {
      controller.dispose();
      await wearable.close();
    });

    expect(await controller.startMeasurement(HealthMetric.bloodOxygen), isTrue);
    wearable.emit(
      const WearableEvent(
        type: 'disconnected',
        payload: {'deviceId': 'ring-1'},
      ),
    );
    expect(controller.deviceState, DeviceConnectionState.disconnected);
    expect(controller.measurementErrorMessage, contains('连接中断'));
    await controller.stopMeasurement(HealthMetric.bloodOxygen);
    expect(wearable.stops, 0);
  });

  test(
    'rejected ECG record releases measurement with quality guidance',
    () async {
      final wearable = _EventMeasurementWearable();
      final controller = AppController(
        MemorySessionVault(),
        _NoopApi(),
        MemoryHealthStore(),
        wearable,
      );
      await controller.initialize();
      controller.connectedDevice = const DeviceInfo(id: 'watch-1', name: 'W9S');
      controller.capabilities = const DeviceCapabilities(
        metrics: {HealthMetric.ecg},
        manualMetrics: {HealthMetric.ecg},
      );
      for (final state in const [
        DeviceConnectionState.scanning,
        DeviceConnectionState.connecting,
        DeviceConnectionState.authenticating,
        DeviceConnectionState.syncing,
        DeviceConnectionState.ready,
      ]) {
        controller.deviceMachine.transition(state);
      }
      addTearDown(() async {
        controller.dispose();
        await wearable.close();
      });

      expect(await controller.startMeasurement(HealthMetric.ecg), isTrue);
      wearable.emit(
        WearableEvent(
          type: 'healthRecord',
          payload: HealthRecord(
            id: 'invalid-ecg',
            metric: HealthMetric.ecg,
            values: const {'meanHeartRate': 80, 'sampleFrequency': 250},
            unit: '',
            measuredAt: DateTime.now().toUtc(),
            timezone: '+08:00',
            deviceId: 'watch-1',
            firmwareVersion: '00.20.01',
            quality: 'device_reported',
            source: MeasurementSource.wearable,
            origin: MeasurementOrigin.appMeasurement,
            rawVersion: 2,
            samples: List<num>.generate(1000, (index) => index.isEven ? -8 : 8),
          ).toJson(),
        ),
      );

      expect(controller.deviceState, DeviceConnectionState.ready);
      expect(controller.measurementErrorMessage, contains('心电信号质量不足'));
      expect(controller.measurementProgress, 0);
      expect(controller.healthRecords, isEmpty);
    },
  );

  test(
    'unsupported health settings finish with a clear device state',
    () async {
      final controller = AppController(
        MemorySessionVault(),
        _NoopApi(),
        MemoryHealthStore(),
        _NoopWearable(),
      )..connectedDevice = const DeviceInfo(id: 'watch-1', name: 'QA Watch');
      addTearDown(controller.dispose);

      await controller.refreshDeviceSettings();

      expect(controller.autoMeasureSettings, isEmpty);
      expect(controller.heartRateWarningSupported, isFalse);
      expect(controller.deviceSettingsStatus, '当前戒指未提供可设置的健康检测项目');
    },
  );

  test(
    'an unconfirmed optional setting can be retried from an empty page',
    () async {
      final controller = AppController(
        MemorySessionVault(),
        _NoopApi(),
        MemoryHealthStore(),
        _UnconfirmedHealthWarningWearable(),
      )..connectedDevice = const DeviceInfo(id: 'watch-1', name: 'QA Watch');
      addTearDown(controller.dispose);
      await controller.refreshDeviceSettings();
      expect(controller.autoMeasureSettings, isEmpty);
      expect(controller.deviceSettingsStatus, '读取戒指设置失败，请点击重试');
    },
  );

  test(
    'health settings coalesce duplicate entry reads and retry capability startup',
    () async {
      final wearable = _TransientHealthMonitoringWearable();
      final controller = AppController(
        MemorySessionVault(),
        _NoopApi(),
        MemoryHealthStore(),
        wearable,
      )..connectedDevice = const DeviceInfo(id: 'watch-1', name: 'W9S');
      addTearDown(controller.dispose);

      final first = controller.refreshDeviceSettings();
      final duplicate = controller.refreshDeviceSettings();

      expect(identical(first, duplicate), isTrue);
      await Future.wait([first, duplicate]);

      expect(wearable.autoMeasureReads, 2);
      expect(controller.isDeviceSettingsLoading, isFalse);
      expect(controller.autoMeasureSettings, const {
        'heartRate': true,
        'bodyTemperature': true,
      });
      expect(controller.heartRateWarning, 145);
      expect(controller.deviceSettingsStatus, '设置已同步');
    },
  );

  testWidgets('temperature chart has unique ticks and contained time labels', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(375, 812));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final store = MemoryHealthStore();
    await store.initialize();
    await store.upsert([
      HealthRecord(
        id: 'temperature-chart-fixture',
        metric: HealthMetric.bodyTemperature,
        values: const {'value': 36.9},
        unit: '℃',
        measuredAt: DateTime.now(),
        timezone: '+08:00',
        deviceId: 'qring:fixture',
        firmwareVersion: 'test',
        quality: 'unknown',
        source: MeasurementSource.wearable,
        rawVersion: 1,
      ),
    ]);
    final controller = AppController(
      MemorySessionVault(),
      _NoopApi(),
      store,
      _NoopWearable(),
    );
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildSaydianTheme(),
        home: HealthTrendPage(
          controller: controller,
          metric: HealthMetric.bodyTemperature,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.byType(LineChart), 250);
    await tester.pumpAndSettle();
    final chart = tester.widget<LineChart>(find.byType(LineChart));
    expect(chart.data.titlesData.leftTitles.sideTitles.minIncluded, isFalse);
    expect(chart.data.titlesData.leftTitles.sideTitles.maxIncluded, isFalse);
    expect(chart.data.titlesData.bottomTitles.sideTitles.maxIncluded, isTrue);
    final ticks = tester
        .widgetList<Text>(
          find.descendant(
            of: find.byType(LineChart),
            matching: find.byType(Text),
          ),
        )
        .map((text) => text.data)
        .whereType<String>()
        .where((text) => num.tryParse(text) != null)
        .toList();
    expect(ticks, isNotEmpty);
    expect(ticks.toSet().length, ticks.length);
    final titles = tester.widgetList<SideTitleWidget>(
      find.descendant(
        of: find.byType(LineChart),
        matching: find.byType(SideTitleWidget),
      ),
    );
    expect(titles, isNotEmpty);
    expect(titles.every((title) => title.fitInside.enabled), isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('health trend supports period switching and record details', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(375, 812));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final now = DateTime.now();
    final day = DateTime(now.year, now.month, now.day - 1);
    final store = MemoryHealthStore();
    await store.initialize();
    await store.upsert([
      for (var index = 0; index < 3; index++)
        HealthRecord(
          id: 'heart-$index',
          metric: HealthMetric.heartRate,
          values: {'value': 68 + index * 4},
          unit: 'bpm',
          measuredAt: day.add(Duration(hours: 8 + index * 3)),
          timezone: '+08:00',
          deviceId: 'ET488',
          firmwareVersion: 'test',
          quality: 'good',
          source: MeasurementSource.wearable,
          rawVersion: 1,
        ),
    ]);
    final controller = AppController(
      MemorySessionVault(),
      _NoopApi(),
      store,
      _NoopWearable(),
    );
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(
        theme: buildSaydianTheme(),
        home: HealthTrendPage(
          controller: controller,
          metric: HealthMetric.heartRate,
          initialDate: day,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('心率分析'), findsOneWidget);
    expect(find.text('平均值'), findsOneWidget);
    expect(find.text('3 条'), findsWidgets);

    await tester.tap(find.text('周'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('月'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await tester.tap(find.byIcon(Icons.calendar_month_outlined));
    await tester.pumpAndSettle();
    expect(find.text('选择查看日期'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    final recordTiles = find.ancestor(
      of: find.text('72 bpm'),
      matching: find.byType(ListTile),
    );
    await tester.scrollUntilVisible(
      recordTiles,
      260,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(recordTiles.last);
    await tester.pumpAndSettle();
    expect(find.text('心率详情'), findsOneWidget);
  });

  testWidgets('sleep trend exposes SDK stages without inventing REM', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    // 固定同一SDK自然日，避免宿主UTC傍晚与记录+08:00跨日混用。
    final now = DateTime.utc(2026, 10, 29);
    final store = MemoryHealthStore();
    await store.initialize();
    await store.upsert([
      HealthRecord(
        id: 'sleep-structure',
        metric: HealthMetric.sleep,
        values: const {
          'value': 7,
          'deepHours': 2,
          'lightHours': 4.5,
          'movementMinutes': 30,
          'wakeCount': 2,
        },
        unit: 'h',
        measuredAt: now,
        timezone: '+08:00',
        deviceId: 'HR01',
        firmwareVersion: 'test',
        quality: 'device_reported',
        source: MeasurementSource.wearable,
        rawVersion: 1,
      ),
    ]);
    final controller = AppController(
      MemorySessionVault(),
      _NoopApi(),
      store,
      _NoopWearable(),
    );
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(
        theme: buildSaydianTheme(),
        home: HealthTrendPage(
          controller: controller,
          metric: HealthMetric.sleep,
          initialDate: DateTime(2026, 10, 29),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('sleep-structure-card')), findsOneWidget);
    expect(find.text('2小时0分'), findsOneWidget);
    expect(find.text('4小时30分'), findsOneWidget);
    expect(find.text('暂未记录'), findsNWidgets(2));
  });

  testWidgets('QRing sleep stages and score display only returned values', (
    tester,
  ) async {
    final now = DateTime.utc(2026, 10, 29);
    final store = MemoryHealthStore();
    await store.initialize();
    await store.upsert([
      HealthRecord(
        id: 'qring-sleep-structure',
        metric: HealthMetric.sleep,
        values: const {
          'value': 7,
          'deepHours': 2,
          'lightHours': 4,
          'remHours': 1,
          'awakeMinutes': 20,
          'score': 85,
          'efficiency': 92,
        },
        unit: 'h',
        measuredAt: now,
        timezone: '+08:00',
        deviceId: 'qring:test',
        firmwareVersion: 'test',
        quality: 'device_reported',
        source: MeasurementSource.wearable,
        rawVersion: 1,
      ),
    ]);
    final controller = AppController(
      MemorySessionVault(),
      _NoopApi(),
      store,
      _NoopWearable(),
    );
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(
        theme: buildSaydianTheme(),
        home: HealthTrendPage(
          controller: controller,
          metric: HealthMetric.sleep,
          initialDate: DateTime(2026, 10, 29),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('快速眼动'), findsOneWidget);
    expect(find.text('1小时0分'), findsOneWidget);
    expect(find.text('清醒时长'), findsOneWidget);
    expect(find.text('20 分钟'), findsOneWidget);
    expect(find.text('设备睡眠评分'), findsOneWidget);
    expect(find.text('85 分'), findsOneWidget);
    expect(find.text('睡眠效率'), findsOneWidget);
    expect(find.text('92 %'), findsOneWidget);
    expect(find.text('暂未记录'), findsNothing);
  });

  testWidgets('care blood composition detail uses readable Chinese fields', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        theme: buildSaydianTheme(),
        home: CareMetricDetailPage(
          day: DateTime(2026, 8, 26),
          item: const {
            'title': '血液成分',
            'records': [
              {
                'id': '1230',
                'member_id': '87',
                'date': '2026-08-26 17:56:29',
                'uricAcidVal': '206.80000305176',
                'cholesterol': '3.2999999523163',
                'triacylglycerol': '1.039999961853',
                'highDensity': '1.0800000429153',
                'lowDensity': '2.1099998950958',
                'status': '1',
                'created_at': '1787738189',
              },
            ],
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('尿酸'), findsOneWidget);
    expect(find.text('206.8 μmol/L'), findsOneWidget);
    expect(find.text('总胆固醇'), findsOneWidget);
    expect(find.text('3.3 mmol/L'), findsOneWidget);
    expect(find.text('uricAcidVal'), findsNothing);
    expect(find.text('created_at'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('care HRV detail hides unrelated raw row fields', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildSaydianTheme(),
        home: CareMetricDetailPage(
          day: DateTime(2026, 8, 29),
          item: const {
            'title': 'HRV',
            'unit': 'ms',
            'records': [
              {
                'time': -1,
                'HRVData': {'hrv': 47},
                'step': 9321,
                'heartReat': 84,
                'bloodPressure': {
                  'bloodPressureHigh': 136,
                  'bloodPressureLow': 81,
                },
                'bodyTemperature': 36.5,
                'englishNestedKey': {'value': 999},
              },
            ],
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('当日摘要'), findsOneWidget);
    expect(find.text('第 1 条记录'), findsOneWidget);
    expect(find.text('47 ms'), findsWidgets);
    expect(find.text('-1'), findsNothing);
    expect(find.text('step'), findsNothing);
    expect(find.text('heartReat'), findsNothing);
    expect(find.text('bloodPressure'), findsNothing);
    expect(find.text('bodyTemperature'), findsNothing);
    expect(find.text('englishNestedKey'), findsNothing);
    expect(find.text('84 次/分'), findsNothing);
    expect(find.text('136 mmHg'), findsNothing);
    expect(find.text('36.5 ℃'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('care blood pressure splits systolic diastolic and pulse', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildSaydianTheme(),
        home: CareMetricDetailPage(
          day: DateTime(2026, 8, 29),
          item: const {
            'title': '血压',
            'unit': 'mmHg',
            'records': [
              {
                'time': 10,
                'bloodPressure': {
                  'bloodPressureHigh': 136,
                  'bloodPressureLow': 81,
                },
                'pulseReat': 84,
                'HRVData': 47,
                'step': 9321,
              },
            ],
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('收缩压'), findsOneWidget);
    expect(find.text('136 mmHg'), findsOneWidget);
    expect(find.text('舒张压'), findsOneWidget);
    expect(find.text('81 mmHg'), findsOneWidget);
    expect(find.text('脉搏'), findsOneWidget);
    expect(find.text('84 次/分'), findsOneWidget);
    expect(find.textContaining('136/81 mmHg'), findsWidgets);
    expect(find.text('HRV'), findsNothing);
    expect(find.text('step'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('care temperature detail does not leak glucose or heart rate', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildSaydianTheme(),
        home: CareMetricDetailPage(
          day: DateTime(2026, 8, 29),
          item: const {
            'title': '体温',
            'unit': '℃',
            'records': [
              {
                'time': 'invalid-time',
                'bodyTemperature': 36.5,
                'bloodGlucose': 5.9,
                'heartReat': 84,
              },
            ],
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('第 1 条记录'), findsOneWidget);
    expect(find.text('体温'), findsWidgets);
    expect(find.text('36.5 ℃'), findsWidgets);
    expect(find.text('血糖'), findsNothing);
    expect(find.text('5.9 mmol/L'), findsNothing);
    expect(find.text('心率'), findsNothing);
    expect(find.text('84 次/分'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('care body composition keeps only related nested submetrics', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildSaydianTheme(),
        home: CareMetricDetailPage(
          day: DateTime(2026, 8, 29),
          item: const {
            'title': '身体成分',
            'records': [
              {
                'date': '2026-08-29 11:20:00',
                'data': {
                  'BMI': 21.3,
                  'bodyFatRate': 18.2,
                  'muscleMass': 48.1,
                  'bloodGlucose': 5.5,
                  'heartReat': 82,
                },
              },
            ],
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('BMI'), findsOneWidget);
    expect(find.text('21.3'), findsOneWidget);
    expect(find.text('体脂率'), findsOneWidget);
    expect(find.text('18.2 %'), findsOneWidget);
    expect(find.text('肌肉量'), findsOneWidget);
    expect(find.text('48.1 kg'), findsOneWidget);
    expect(find.text('血糖'), findsNothing);
    expect(find.text('5.5 mmol/L'), findsNothing);
    expect(find.text('心率'), findsNothing);
    expect(find.text('82 次/分'), findsNothing);
    expect(find.text('bodyFatRate'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('care metric detail formats hour categories as clock times', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildSaydianTheme(),
        home: CareMetricDetailPage(
          day: DateTime(2026, 8, 26),
          item: const {
            'title': '血氧',
            'records': [
              {'time': '18', 'bloodOxygen': 99},
              {'time': '19:30', 'bloodOxygen': 98},
              {'date': '2026-08-26 20:15:30', 'bloodOxygen': 96},
            ],
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('18:00'), findsOneWidget);
    expect(find.text('19:30'), findsOneWidget);
    expect(find.text('20:15:30'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('care metric detail keeps the API-normalized latest reading', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildSaydianTheme(),
        home: CareMetricDetailPage(
          day: DateTime(2026, 8, 30),
          item: const {
            'title': '心率',
            'latest': 75,
            'records': [
              {'time': '20:15', 'pulseReat': 75},
              {'time': '08:10', 'pulseReat': 68},
            ],
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('最近  75 次/分'), findsOneWidget);
    expect(find.text('最近  68 次/分'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('care pressure detail keeps the normalized latest pair', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildSaydianTheme(),
        home: CareMetricDetailPage(
          day: DateTime(2026, 8, 30),
          item: const {
            'title': '血压',
            'latest': '128/82',
            'records': [
              {
                'time': '21:30',
                'bloodPressureHigh': 128,
                'bloodPressureLow': 82,
              },
              {
                'time': '07:30',
                'bloodPressureHigh': 118,
                'bloodPressureLow': 76,
              },
            ],
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('最近  128/82 mmHg'), findsOneWidget);
    expect(find.text('最近  118/76 mmHg'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('care history labels authorized activity as selected-day data', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final controller = AppController(
      MemorySessionVault(),
      _CarePreviewApi(),
      MemoryHealthStore(),
      _NoopWearable(),
    );
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildSaydianTheme(),
        home: CareMemberPage(
          controller: controller,
          member: const {'nickname': '关爱成员', 'to_member_id': 87},
          careId: 59,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('今日活动'), findsOneWidget);
    await tester.tap(find.byTooltip('前一天'));
    await tester.pumpAndSettle();
    expect(find.text('当日活动'), findsOneWidget);
    expect(find.text('今日活动'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('care metric detail explains server-unavailable data', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildSaydianTheme(),
        home: CareMetricDetailPage(
          day: DateTime(2026, 8, 27),
          item: const {
            'title': '血压',
            'state': 'unavailable',
            'tips': '血压服务暂不可用，请稍后重试',
            'records': <Object?>[],
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('血压服务暂不可用，请稍后重试'), findsOneWidget);
    expect(find.text('这一天没有可展示的明细记录。'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'remote ECG shows objective fields without dumping raw payload keys',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: buildSaydianTheme(),
          home: CareMetricDetailPage(
            day: DateTime(2026, 8, 27),
            item: const {
              'title': '心电',
              'records': [
                {
                  'date': '2026-08-27 09:30:00',
                  'meanHeartRate': 79,
                  'averageHRV': 52,
                  'averageTimeInterval': 372,
                  'sampleFrequency': 250,
                  'rawVersion': 1,
                  'samples': [0, 120, -80, 180],
                  'origin': 'remote_member',
                },
              ],
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('远程成员数据'), findsOneWidget);
      expect(find.text('心率'), findsOneWidget);
      expect(find.text('79'), findsOneWidget);
      expect(find.text('QT'), findsOneWidget);
      expect(find.text('372'), findsOneWidget);
      expect(find.text('HRV'), findsOneWidget);
      expect(find.text('52'), findsOneWidget);
      expect(find.text('暂无可用心电波形'), findsOneWidget);
      expect(find.textContaining('服务端'), findsNothing);
      expect(find.byKey(const Key('care-ecg-waveform')), findsNothing);
      expect(find.text('samples'), findsNothing);
      expect(find.text('rawVersion'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'ECG detail stays readable on a narrow Android screen and does not invent risks',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 568));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final controller = AppController(
        MemorySessionVault(),
        _NoopApi(),
        MemoryHealthStore(),
        _NoopWearable(),
      );
      addTearDown(controller.dispose);
      final record = HealthRecord(
        id: 'narrow-ecg',
        metric: HealthMetric.ecg,
        values: const {
          'meanHeartRate': 83,
          'averageHRV': 24,
          'averageTimeInterval': 380,
          'respiratoryRate': 17,
          'sdnn': 38,
          'rmssd': 31,
        },
        unit: '',
        measuredAt: DateTime(2026, 8, 30, 12, 30),
        timezone: '+08:00',
        deviceId: 'ET488',
        firmwareVersion: 'test',
        quality: 'device_reported',
        source: MeasurementSource.wearable,
        origin: MeasurementOrigin.watchHistory,
        rawVersion: 1,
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
          home: HealthRecordDetailPage(controller: controller, record: record),
        ),
      );
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('心率变异性（HRV）'),
        220,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('83 bpm'), findsOneWidget);
      expect(find.text('24 ms'), findsOneWidget);
      expect(find.text('380 ms'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('风险分析').first);
      await tester.pumpAndSettle();
      expect(find.text('本次戒指未返回风险指标'), findsOneWidget);
      expect(find.textContaining('低风险 · 0'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  test(
    'repeated recent history sync never creates a current reminder',
    () async {
      final record = HealthRecord(
        id: 'watch-sync-warning-1',
        metric: HealthMetric.heartRate,
        values: const {'value': 126},
        unit: 'bpm',
        measuredAt: DateTime.now().toUtc(),
        timezone: '+08:00',
        deviceId: 'W9S',
        firmwareVersion: '00.20.01',
        quality: 'device_reported',
        source: MeasurementSource.wearable,
        origin: MeasurementOrigin.watchHistory,
        rawVersion: 1,
      );
      final wearable = _SyncHealthWearable([record]);
      final vault = MemorySessionVault()
        ..healthWarningSettings = const HealthWarningSettings(
          heartRateEnabled: true,
          heartRateUpper: 100,
        );
      final controller = AppController(
        vault,
        _NoopApi(),
        MemoryHealthStore(),
        wearable,
      )..connectedDevice = const DeviceInfo(id: 'watch-1', name: 'W9S');
      await controller.initialize();
      addTearDown(controller.dispose);

      await controller.syncDeviceData();
      await controller.syncDeviceData();

      expect(controller.healthWarningAlerts, isEmpty);
      expect(controller.activeHealthWarningAlert, isNull);
    },
  );
}

HealthRecord _historicalHeartRateRecord() => HealthRecord(
  id: 'history-heart-rate',
  metric: HealthMetric.heartRate,
  values: const {'value': 75},
  unit: 'bpm',
  measuredAt: DateTime.now().toUtc().subtract(const Duration(minutes: 5)),
  timezone: '+08:00',
  deviceId: 'previous-watch',
  firmwareVersion: '1.0',
  quality: 'device_reported',
  source: MeasurementSource.wearable,
  rawVersion: 1,
);

HealthRecord _historicalBloodPressureRecord() => HealthRecord(
  id: 'history-blood-pressure',
  metric: HealthMetric.bloodPressure,
  values: const {'systolic': 116, 'diastolic': 84},
  unit: 'mmHg',
  measuredAt: DateTime.now().toUtc().subtract(const Duration(minutes: 5)),
  timezone: '+08:00',
  deviceId: 'previous-watch',
  firmwareVersion: '1.0',
  quality: 'device_reported',
  source: MeasurementSource.wearable,
  rawVersion: 1,
);

class _EditableProfileApi extends _NoopApi implements SaydianFileApi {
  static const uploadedAvatarUrl =
      'https://app.saydian.cn/global/media/test-new-avatar.png';
  Map<String, Object?> profile = const {};

  @override
  Future<Map<String, Object?>> getMemberProfile() async => {...profile};

  @override
  Future<String> uploadImage(String filePath) async => uploadedAvatarUrl;

  @override
  Future<void> saveMemberProfile({
    required String nickname,
    required int gender,
    required String birthday,
    required double height,
    required double weight,
    String? headPortrait,
  }) async {
    profile = {...profile, 'nickname': nickname, 'head_portrait': headPortrait};
  }
}

class _AvatarOnlyGlobalApi extends Fake
    implements
        SaydianApi,
        SaydianFileApi,
        SaydianAvatarProfileApi,
        GlobalAccountApi {
  static const uploadedAvatarUrl =
      'https://app.saydian.cn/global/api/saydian-app/v2/files/avatar-test';
  String? savedUrl;
  bool persistAvatar = true;

  @override
  Future<String> uploadImage(String filePath) async => uploadedAvatarUrl;

  @override
  Future<void> saveAvatarUrl(String avatarUrl) async {
    savedUrl = avatarUrl;
  }

  @override
  Future<void> saveMemberProfile({
    required String nickname,
    required int gender,
    required String birthday,
    required double height,
    required double weight,
    String? headPortrait,
  }) async {
    savedUrl = headPortrait;
  }

  @override
  Future<Map<String, Object?>> getMemberProfile() async => {
    'nickname': '测试用户',
    'head_portrait': persistAvatar ? savedUrl : null,
  };
}

class _NoopApi implements SaydianApi, SaydianArticleApi {
  @override
  Future<List<Map<String, Object?>>> getArticleCategories({
    int parentId = 3,
  }) async => const [
    {'id': 31, 'pid': 3, 'title': '心脑健康'},
  ];

  @override
  Future<List<Map<String, Object?>>> getArticlesByCategory({
    int? categoryId,
    int page = 1,
  }) async => const [
    {'id': 7, 'title': 'QA 健康知识'},
  ];

  @override
  Future<Map<String, Object?>> addCare(String mobile) async => const {};

  @override
  Future<void> deleteAccount() async {}

  @override
  Future<List<Map<String, Object?>>> getCareMembers() async => const [];

  @override
  Future<Map<String, Object?>> getCareMemberPreview({
    required int id,
    required String day,
    int? memberId,
  }) async => const {};

  @override
  Future<Map<String, Object?>> getMemberProfile() async => const {};

  @override
  Future<void> saveMemberProfile({
    required String nickname,
    required int gender,
    required String birthday,
    required double height,
    required double weight,
    String? headPortrait,
  }) async {}

  @override
  Future<Map<String, Object?>> getActivityGoals() async => const {};

  @override
  Future<void> saveActivityGoals({
    required int steps,
    required double distance,
    required int calories,
  }) async {}

  @override
  Future<List<Map<String, Object?>>> getArticles() async => const [];

  @override
  Future<Map<String, Object?>> getArticle(int id) async => const {};

  @override
  Future<Map<String, Object?>> getSingleArticle(int id) async => const {};

  @override
  Future<List<Map<String, Object?>>> getNotifications({int page = 1}) async =>
      const [];

  @override
  Future<Map<String, Object?>> getNotification(int id) async => const {};

  @override
  Future<List<Map<String, Object?>>> getAiMessages({
    required int app,
    int page = 1,
  }) async => const [];

  @override
  Future<Map<String, Object?>> sendAiMessage({
    required int app,
    required String message,
    String? sessionId,
  }) async => const {};

  @override
  Future<List<Map<String, Object?>>> getOrders({int? status}) async => const [];

  @override
  Future<Map<String, Object?>> getOrderDetail(int id) async => const {};

  @override
  Future<List<Map<String, Object?>>> getAddresses() async => const [];

  @override
  Future<Session> login(String username, String password) =>
      throw UnimplementedError();

  @override
  Future<void> logout() async {}

  @override
  Future<Session> register(String mobile, String password) =>
      throw UnimplementedError();

  @override
  Future<BatchUploadResult> uploadHealthBatch(SyncBatch batch) =>
      throw UnimplementedError();
}

class _CarePreviewApi extends _NoopApi {
  @override
  Future<Map<String, Object?>> getCareMemberPreview({
    required int id,
    required String day,
    int? memberId,
  }) async => const {
    'jrjk': [
      {'title': '步数', 'num': 1234, 'unit': '步'},
    ],
    'daily': <Object?>[],
  };
}

class _QRingCameraWearable extends _NoopWearable {
  int mode = 0;
  bool failWrite = false;
  Completer<Map<String, Object?>>? delayedRead;
  final writes = <Map<String, Object?>>[];

  @override
  Future<Map<String, Object?>> readDeviceFeature(DeviceFeature feature) async =>
      delayedRead == null
      ? {'mode': mode, 'enabled': mode == 5, 'touch': false, 'strength': 7}
      : delayedRead!.future;

  @override
  Future<void> writeDeviceFeature(
    DeviceFeature feature,
    Map<String, Object?> values,
  ) async {
    writes.add(Map.of(values));
    if (failWrite) {
      throw PlatformException(
        code: 'QRING_CONTROL_UNCONFIRMED',
        message: '拍照状态未确认，请重新连接',
      );
    }
    mode = values['enabled'] == true ? 5 : 0;
  }
}

class _UnconfirmedHealthWarningWearable extends _NoopWearable {
  @override
  Future<int?> readHeartRateWarning() async =>
      throw PlatformException(code: 'READ_FAILED');
}

class _NoopWearable implements WearableBridge {
  @override
  Future<Map<String, Object?>> readDeviceFeature(DeviceFeature feature) async =>
      const {};

  @override
  Future<void> writeDeviceFeature(
    DeviceFeature feature,
    Map<String, Object?> values,
  ) async {}

  @override
  Future<void> triggerDeviceAction(
    DeviceFeature feature, {
    bool enabled = true,
  }) async {}

  @override
  Future<Map<String, bool>> readAutoMeasureSettings() async => const {};

  @override
  Future<int?> readHeartRateWarning() async => null;

  @override
  Future<void> setAutoMeasureSetting(String type, bool enabled) async {}

  @override
  Future<void> setHeartRateWarning(int value) async {}

  @override
  Future<void> connect(
    String deviceId, {
    required WearableUserProfile profile,
  }) async {}

  @override
  Future<void> disconnect() async {}

  @override
  Stream<WearableEvent> get events => const Stream.empty();

  @override
  Future<DeviceCapabilities> getCapabilities() async =>
      const DeviceCapabilities(metrics: {});

  @override
  Future<List<DeviceInfo>> scanDevices() async => const [];

  @override
  Future<void> stopScan() async {}

  @override
  Future<void> startMeasurement(HealthMetric metric) async {}

  @override
  Future<void> stopMeasurement(HealthMetric metric) async {}

  @override
  Future<void> startSport(SportMode mode) async {}

  @override
  Future<void> stopSport() async {}

  @override
  Future<List<SportRecord>> readSportRecords() async => const [];

  @override
  Future<List<HealthRecord>> syncHealthData({String? cursor}) async => const [];
}

class _U19ActivityWithoutPressure extends _NoopWearable {
  @override
  Future<List<HealthRecord>> syncHealthData({String? cursor}) async =>
      WearableSyncResult(
        [
          HealthRecord(
            id: 'synthetic-watch-steps',
            metric: HealthMetric.steps,
            values: const {'value': 42},
            unit: '步',
            measuredAt: DateTime.now().toUtc(),
            timezone: '+08:00',
            deviceId: 'urion:synthetic',
            firmwareVersion: '',
            quality: 'valid',
            source: MeasurementSource.wearable,
            origin: MeasurementOrigin.watchHistory,
            rawVersion: 1,
          ),
        ],
        const {'steps': 'complete', 'blood_pressure': 'no_data'},
      );
}

class _DeviceReadFailureWearable extends _NoopWearable {
  @override
  Future<List<HealthRecord>> syncHealthData({String? cursor}) async =>
      throw const FormatException('Synthetic unreadable history');
}

class _FindTrackingWearable extends _NoopWearable {
  final commands = <bool>[];

  @override
  Future<void> triggerDeviceAction(
    DeviceFeature feature, {
    bool enabled = true,
  }) async {
    expect(feature, DeviceFeature.findWatch);
    commands.add(enabled);
  }
}

class _ControlTrackingWearable extends _NoopWearable {
  Map<String, Object?>? lastWrite;
  @override
  Future<Map<String, Object?>> readDeviceFeature(DeviceFeature feature) async =>
      feature == DeviceFeature.gestureControl
      ? {if (lastWrite?['mode'] != null) 'confirmedMode': lastWrite!['mode']}
      : {
          'incomingCall': lastWrite?['incomingCall'] == true,
          'systemNotificationAuthorized': false,
        };
  @override
  Future<void> writeDeviceFeature(
    DeviceFeature feature,
    Map<String, Object?> values,
  ) async {
    lastWrite = values;
  }
}

class _PhoneRelayTrackingWearable extends _ControlTrackingWearable {
  @override
  Future<Map<String, Object?>> readDeviceFeature(DeviceFeature feature) async =>
      {
        'reminderStyle': 'phoneRelay',
        'incomingCall': lastWrite?['incomingCall'] == true,
        'supportedKeys': ['incomingCall'],
        'notificationAccess': false,
      };
}

class _FirmwareDetailsWearable extends _NoopWearable
    implements WearableDeviceDetailsBridge {
  int reads = 0;
  DeviceInfo? details;
  @override
  Future<DeviceInfo?> getConnectedDeviceDetails() async {
    reads++;
    if (details == null) throw PlatformException(code: 'READ_FAILED');
    return details;
  }
}

class _TimeoutControlWearable extends _ControlTrackingWearable {
  bool timedOut = false;
  @override
  Future<Map<String, Object?>> readDeviceFeature(DeviceFeature feature) async =>
      timedOut ? {'requiresReconnect': true} : {'confirmedMode': 2};
  @override
  Future<void> writeDeviceFeature(
    DeviceFeature feature,
    Map<String, Object?> values,
  ) async {
    timedOut = true;
    throw PlatformException(code: 'GESTURE_CONFIRMATION_TIMEOUT');
  }
}

class _DelayedControlWearable extends _NoopWearable {
  final read = Completer<Map<String, Object?>>();
  final write = Completer<void>();
  final action = Completer<void>();
  @override
  Future<Map<String, Object?>> readDeviceFeature(DeviceFeature feature) =>
      read.future;
  @override
  Future<void> writeDeviceFeature(
    DeviceFeature feature,
    Map<String, Object?> values,
  ) => write.future;
  @override
  Future<void> triggerDeviceAction(
    DeviceFeature feature, {
    bool enabled = true,
  }) => action.future;
}

class _SharedHealthMonitoringWearable extends _NoopWearable
    implements WearableAutoMeasureIntervalBridge {
  _SharedHealthMonitoringWearable(this.heart, this.oxygen);
  final bool heart, oxygen;
  int minutes = 30;
  String? writtenType;
  @override
  Future<Map<String, bool>> readAutoMeasureSettings() async => {
    'heartRate': heart,
    'bloodOxygen': oxygen,
  };
  @override
  Future<int?> readHeartRateWarning() async => null;
  @override
  Future<Map<String, AutoMeasureIntervalSetting>>
  readAutoMeasureIntervals() async => {
    for (final type in ['heartRate', 'bloodOxygen'])
      type: AutoMeasureIntervalSetting(
        minutes: minutes,
        stepMinutes: 1,
        canModify: true,
      ),
  };
  @override
  Future<void> setAutoMeasureInterval(String type, int minutes) async {
    writtenType = type;
    this.minutes = minutes;
  }
}

class _PartialHealthMonitoringWearable extends _NoopWearable {
  @override
  Future<Map<String, bool>> readAutoMeasureSettings() async => const {
    'heartRate': false,
    'heartRate24h': true,
    'bloodGlucose': false,
    'hrv': true,
    'stress': true,
  };

  @override
  Future<int?> readHeartRateWarning() async => 140;
}

class _SyncHealthWearable extends _NoopWearable {
  _SyncHealthWearable(this.records);

  final List<HealthRecord> records;

  @override
  Future<List<HealthRecord>> syncHealthData({String? cursor}) async => records;
}

class _TransientHealthMonitoringWearable extends _NoopWearable {
  int autoMeasureReads = 0;

  @override
  Future<Map<String, bool>> readAutoMeasureSettings() async {
    autoMeasureReads++;
    if (autoMeasureReads == 1) {
      throw PlatformException(
        code: 'AUTO_MEASURE_READ_TIMEOUT',
        message: '能力数据仍在初始化',
      );
    }
    return const {'heartRate': true, 'bodyTemperature': true};
  }

  @override
  Future<int?> readHeartRateWarning() async => 145;
}

class _ReconnectedManualController extends AppController {
  _ReconnectedManualController(
    WearableBridge wearable,
    WellnessReleasePolicy policy,
  ) : super(
        MemorySessionVault(),
        _NoopApi(),
        MemoryHealthStore(),
        wearable,
        wellnessOnly: true,
        healthReadPolicy: policy,
      );

  void publishConnection(HealthMetric? metric, {bool supported = true}) {
    connectedDevice = metric == null
        ? null
        : const DeviceInfo(id: 'synthetic-reconnected', name: 'Synthetic');
    capabilities = metric == null
        ? null
        : DeviceCapabilities(
            metrics: {metric},
            manualMetrics: supported ? {metric} : {},
          );
    if (metric == null) {
      deviceMachine.transition(DeviceConnectionState.disconnected);
    } else if (deviceState == DeviceConnectionState.disconnected) {
      for (final state in const [
        DeviceConnectionState.scanning,
        DeviceConnectionState.connecting,
        DeviceConnectionState.authenticating,
        DeviceConnectionState.syncing,
        DeviceConnectionState.ready,
      ]) {
        deviceMachine.transition(state);
      }
    }
    notifyListeners();
  }
}

AppController _measurementController(
  _NoopWearable wearable, {
  bool wellnessOnly = false,
}) {
  final app =
      AppController(
          MemorySessionVault(),
          _NoopApi(),
          MemoryHealthStore(),
          wearable,
          wellnessOnly: wellnessOnly,
        )
        ..connectedDevice = const DeviceInfo(id: 'watch-1', name: 'R7 Ultra')
        ..capabilities = const DeviceCapabilities(metrics: {HealthMetric.hrv});
  for (final state in const [
    DeviceConnectionState.scanning,
    DeviceConnectionState.connecting,
    DeviceConnectionState.authenticating,
    DeviceConnectionState.syncing,
    DeviceConnectionState.ready,
  ]) {
    app.deviceMachine.transition(state);
  }
  return app;
}

class _RejectedMeasurementController extends AppController {
  _RejectedMeasurementController()
    : super(
        MemorySessionVault(),
        _NoopApi(),
        MemoryHealthStore(),
        _NoopWearable(),
      ) {
    connectedDevice = const DeviceInfo(id: 'watch-1', name: 'R7 Ultra');
    capabilities = const DeviceCapabilities(metrics: {HealthMetric.hrv});
    deviceCapabilityState = DeviceCapabilityState.ready;
  }
  int stops = 0;
  @override
  Future<bool> startMeasurement(HealthMetric metric) async {
    errorMessage = '请先连接戒指';
    return false;
  }

  @override
  Future<void> stopMeasurement(HealthMetric metric) async {
    stops++;
  }
}

class _HeldMeasurementWearable extends _TrackingMeasurementWearable {
  bool holdStart = false;
  bool holdStop = false;
  final pendingStarts = <Completer<void>>[];
  final pendingStops = <Completer<void>>[];
  @override
  Future<void> startMeasurement(HealthMetric metric) {
    starts++;
    if (!holdStart) return Future.value();
    final pending = Completer<void>();
    pendingStarts.add(pending);
    return pending.future;
  }

  @override
  Future<void> stopMeasurement(HealthMetric metric) {
    stops++;
    if (!holdStop) return Future.value();
    final pending = Completer<void>();
    pendingStops.add(pending);
    return pending.future;
  }
}

class _TrackingMeasurementWearable extends _NoopWearable {
  int starts = 0;
  int stops = 0;

  @override
  Future<void> startMeasurement(HealthMetric metric) async {
    starts++;
  }

  @override
  Future<void> stopMeasurement(HealthMetric metric) async {
    stops++;
  }
}

class _PendingEventMeasurementWearable extends _EventMeasurementWearable {
  final pending = Completer<void>();
  @override
  Future<void> startMeasurement(HealthMetric metric) => pending.future;
}

class _EventMeasurementWearable extends _TrackingMeasurementWearable {
  final _events = StreamController<WearableEvent>.broadcast(sync: true);

  @override
  Stream<WearableEvent> get events => _events.stream;

  void emit(WearableEvent event) => _events.add(event);

  Future<void> close() => _events.close();
}

class _DelayedUpsertHealthStore extends MemoryHealthStore {
  final release = Completer<void>();
  final persistedRecords = <HealthRecord>[];

  @override
  Future<void> upsert(List<HealthRecord> records) async {
    await release.future;
    persistedRecords.addAll(records);
    await super.upsert(records);
  }

  @override
  Future<void> upsertImmediate(HealthRecord record) => upsert([record]);
}

class _DelayedRangeHealthStore extends MemoryHealthStore {
  Completer<void>? _rangeRelease;

  void blockRanges() => _rangeRelease = Completer<void>();

  void releaseRanges() => _rangeRelease?.complete();

  @override
  Future<List<HealthRecord>> range({
    required HealthMetric metric,
    required DateTime start,
    required DateTime end,
  }) async {
    await _rangeRelease?.future;
    return super.range(metric: metric, start: start, end: end);
  }
}

class _FailingArticleApi extends _NoopApi {
  @override
  Future<List<Map<String, Object?>>> getArticlesByCategory({
    int? categoryId,
    int page = 1,
  }) async {
    throw const ApiException('模拟网络不可用');
  }

  @override
  Future<Map<String, Object?>> getArticle(int id) async {
    throw const ApiException('模拟网络不可用');
  }
}

class _FailingMeasurementWearable extends _NoopWearable {
  @override
  Future<void> startMeasurement(HealthMetric metric) async {
    throw StateError('simulated start failure');
  }
}

class _FailingStopMeasurementWearable extends _TrackingMeasurementWearable {
  @override
  Future<void> stopMeasurement(HealthMetric metric) async {
    stops++;
    throw StateError('simulated stop failure');
  }
}

class _NotWornBloodPressureWearable extends _NoopWearable {
  @override
  Future<void> startMeasurement(HealthMetric metric) async {
    throw PlatformException(
      code: 'BLOOD_PRESSURE_NOT_WORN',
      message: '未检测到有效佩戴状态，请将戒指贴合手指后重新测量血压',
    );
  }
}

class _PendingInitializationController extends AppController {
  _PendingInitializationController()
    : super(
        MemorySessionVault(),
        _NoopApi(),
        MemoryHealthStore(),
        _NoopWearable(),
      );
  int reconnects = 0;
  int syncRequests = 0;
  @override
  bool get isRingInitializationPending => true;
  @override
  bool get canRetryDeviceSyncPreparation => true;
  @override
  Future<bool> syncDeviceData() async {
    syncRequests++;
    return false;
  }

  @override
  Future<void> reconnectDevice() async {
    reconnects++;
  }
}

class _QRingControlWearable extends _ControlTrackingWearable {
  @override
  Future<Map<String, Object?>> readDeviceFeature(DeviceFeature feature) async =>
      {
        'rawMode': lastWrite == null ? 2 : 5,
        'confirmedMode': lastWrite == null ? 1 : 4,
        'availableModes': [0, 1, 4],
        'readbackVerified': true,
      };
}
