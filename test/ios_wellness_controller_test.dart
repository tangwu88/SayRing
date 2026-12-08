import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:saydian_app/domain/feature_models.dart';
import 'package:saydian_app/domain/models.dart';
import 'package:saydian_app/domain/read_only_health_features.dart';
import 'package:saydian_app/domain/wellness_release_policy.dart';
import 'package:saydian_app/services/api_client.dart';
import 'package:saydian_app/services/app_controller.dart';
import 'package:saydian_app/services/local_health_store.dart';
import 'package:saydian_app/services/notification_route_service.dart';
import 'package:saydian_app/services/secure_vault.dart';
import 'package:saydian_app/services/wearable_bridge.dart';

// Synthetic records only; these tests validate product boundaries, not sensors.
HealthRecord _record(String id, HealthMetric metric, {DateTime? at}) =>
    HealthRecord(
      id: id,
      metric: metric,
      values: metric == HealthMetric.sleep
          ? const {'value': 7, 'deepHours': 2, 'lightHours': 5, 'score': 91}
          : const {'value': 72},
      unit: metric.defaultUnit,
      measuredAt: at ?? DateTime.utc(2026, 10, 1),
      timezone: '+08:00',
      deviceId: _Wearable.device.id,
      firmwareVersion: 'synthetic',
      quality: 'device_reported',
      source: MeasurementSource.wearable,
      rawVersion: 1,
    );

Future<void> _settle() async {
  for (var i = 0; i < 15; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

class _Api extends Fake
    implements
        SaydianApi,
        GlobalCareApi,
        GlobalCareRangeApi,
        SayRingReadOnlyHealthApi {
  int careReads = 0;
  bool failFeatures = false;
  final uploads = <HealthRecord>[];
  @override
  Future<ReadOnlyHealthFeatureSnapshot> getReadOnlyHealthFeatures() async {
    if (failFeatures) throw const ApiException('synthetic-offline');
    return const ReadOnlyHealthFeatureSnapshot(
      metrics: {
        HealthMetric.heartRate,
        HealthMetric.hrv,
        HealthMetric.bloodOxygen,
      },
      validity: Duration(minutes: 5),
    );
  }

  @override
  Future<Session> login(String username, String password) async => Session(
    accessToken: 'synthetic-token',
    refreshToken: 'synthetic-refresh',
    expiresAt: DateTime.utc(2030),
    memberId: username,
    displayName: 'Synthetic',
  );
  @override
  Future<List<Map<String, Object?>>> getCareMembers() async => const [];
  @override
  Future<Map<String, Object?>> getMemberProfile() async => const {};
  @override
  Future<Map<String, Object?>> getActivityGoals() async => const {};
  @override
  Future<List<Map<String, Object?>>> getArticles() async => const [];
  @override
  Future<List<Map<String, Object?>>> getNotifications({int page = 1}) async =>
      const [];
  @override
  Future<BatchUploadResult> uploadHealthBatch(SyncBatch batch) async {
    uploads.addAll(batch.records);
    return BatchUploadResult(
      nextCursor: null,
      acceptedIds: batch.records.map((record) => record.id).toSet(),
      rejected: const {},
    );
  }

  @override
  Future<List<Map<String, Object?>>> globalCareRecords(
    String id,
    String metric,
    DateTime day,
  ) async {
    careReads++;
    return const [];
  }

  @override
  Future<List<Map<String, Object?>>> globalCareRecordsRange(
    String id,
    String metric,
    DateTime start,
    DateTime end,
  ) async {
    careReads++;
    return const [];
  }
}

class _Wearable extends Fake
    implements
        WearableBridge,
        WearableReadOnlyHealthPolicyBridge,
        WearableManualHealthPolicyBridge {
  static const device = DeviceInfo(id: 'qring:SYNTHETIC', name: 'R21_TEST');
  final emitter = StreamController<WearableEvent>.broadcast();
  final calls = <String>[];
  @override
  Stream<WearableEvent> get events => emitter.stream;
  @override
  Future<void> connect(
    String deviceId, {
    required WearableUserProfile profile,
  }) async {}
  @override
  Future<void> disconnect() async {}
  @override
  Future<void> stopScan() async {}
  @override
  Future<void> configureReadOnlyHealthMetrics(
    Set<HealthMetric> metrics, {
    required Duration validity,
  }) async {}
  @override
  Future<void> configureManualHealthMetrics(
    Set<HealthMetric> metrics, {
    required Duration validity,
  }) async {}
  @override
  Future<DeviceCapabilities> getCapabilities() async =>
      const DeviceCapabilities(
        metrics: {
          HealthMetric.steps,
          HealthMetric.heartRate,
          HealthMetric.sleep,
        },
        manualMetrics: {HealthMetric.heartRate},
        features: {
          DeviceFeature.healthMonitoring,
          DeviceFeature.healthReminders,
        },
        integratedFeatures: {
          DeviceFeature.healthMonitoring,
          DeviceFeature.healthReminders,
        },
        supportsHistorySync: false,
      );
  @override
  Future<List<HealthRecord>> syncHealthData({String? cursor}) async => const [];
  @override
  Future<void> startMeasurement(HealthMetric metric) async =>
      calls.add('measure');
  @override
  Future<void> stopMeasurement(HealthMetric metric) async => calls.add('stop');
  @override
  Future<Map<String, bool>> readAutoMeasureSettings() async {
    calls.add('readMonitoring');
    return const {};
  }

  @override
  Future<int?> readHeartRateWarning() async {
    calls.add('readWarning');
    return null;
  }

  @override
  Future<void> setAutoMeasureSetting(String type, bool enabled) async =>
      calls.add('writeMonitoring');
  @override
  Future<void> setHeartRateWarning(int value) async =>
      calls.add('writeWarning');
  @override
  Future<Map<String, Object?>> readDeviceFeature(DeviceFeature feature) async {
    calls.add('readFeature');
    return const {};
  }

  @override
  Future<List<SportRecord>> readSportRecords() async => const [];
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<
    ({
      AppController controller,
      MemoryHealthStore store,
      _Wearable ring,
      _Api api,
    })
  >
  setup({
    bool wellness = true,
    bool connect = false,
    WellnessReleasePolicy? policy,
    DeviceInfo target = _Wearable.device,
  }) async {
    final store = MemoryHealthStore();
    final ring = _Wearable();
    final api = _Api();
    final controller = AppController(
      MemorySessionVault(),
      api,
      store,
      ring,
      wellnessOnly: wellness,
      healthReadPolicy: policy,
      allowAutomaticWearableRestore: false,
    );
    addTearDown(controller.dispose);
    addTearDown(ring.emitter.close);
    await controller.initialize();
    expect(
      await controller.login('synthetic-owner', 'synthetic-password'),
      isTrue,
    );
    if (connect) {
      await controller.connectDevice(target);
      await _settle();
      expect(controller.connectedDevice?.id, target.id);
    }
    return (controller: controller, store: store, ring: ring, api: api);
  }

  test(
    'ordinary LuckRing reminders are narrow and require real capabilities',
    () async {
      final qring = await setup(connect: true);
      expect(
        qring.controller.visibleDeviceFeatures,
        isNot(contains(DeviceFeature.healthReminders)),
      );
      final luckring = await setup(
        connect: true,
        target: const DeviceInfo(id: 'coolwear:SYNTHETIC', name: 'HR05_TEST'),
      );
      expect(
        luckring.controller.visibleDeviceFeatures,
        contains(DeviceFeature.healthReminders),
      );
      expect(
        luckring.controller.visibleDeviceFeatures,
        isNot(contains(DeviceFeature.healthAssessment)),
      );
      expect(
        luckring.controller.shouldShowHealthMetric(HealthMetric.heartRate),
        false,
      );
    },
  );

  WellnessReleasePolicy manualPolicy() => WellnessReleasePolicy(
    enabled: true,
    readOnlyFeatures: ReadOnlyHealthFeatures(),
    manualFeatures: ManualHealthFeatures(),
  );

  test(
    'new iOS manual scope uses actual capability and never promotes passive history',
    () async {
      final fixture = await setup(connect: true, policy: manualPolicy());
      final controller = fixture.controller;
      expect(controller.canMeasureHealthMetric(HealthMetric.heartRate), isTrue);
      expect(
        controller.canMeasureHealthMetric(HealthMetric.bloodOxygen),
        isFalse,
      );
      expect(await controller.startMeasurement(HealthMetric.heartRate), isTrue);
      final history = _record('synthetic-passive', HealthMetric.heartRate);
      fixture.ring.emitter.add(
        WearableEvent(type: 'healthRecord', payload: history.toJson()),
      );
      await _settle();
      expect(controller.activeMeasurementMetric, HealthMetric.heartRate);
      expect(controller.measurementResult, isNull);
      final stale = _record(
        'synthetic-stale',
        HealthMetric.heartRate,
      ).copyWith(origin: MeasurementOrigin.appMeasurement);
      fixture.ring.emitter.add(
        WearableEvent(type: 'healthRecord', payload: stale.toJson()),
      );
      await _settle();
      expect(controller.measurementResult, isNull);
      expect(controller.activeMeasurementMetric, HealthMetric.heartRate);
      final live = _record(
        'synthetic-live',
        HealthMetric.heartRate,
        at: DateTime.now(),
      ).copyWith(origin: MeasurementOrigin.appMeasurement);
      fixture.ring.emitter.add(
        WearableEvent(type: 'healthRecord', payload: live.toJson()),
      );
      await _settle();
      expect(controller.measurementResult?.id, live.id);
      expect(controller.activeMeasurementMetric, isNull);
      expect(
        (await fixture.store.recent()).map((r) => r.id),
        contains(live.id),
      );
      expect(
        fixture.api.uploads.where((r) => r.metric == HealthMetric.heartRate),
        isNotEmpty,
      );
    },
  );

  test('manual withdrawal stops SDK and rejects its late result', () async {
    final fixture = await setup(connect: true, policy: manualPolicy());
    expect(
      await fixture.controller.startMeasurement(HealthMetric.heartRate),
      isTrue,
    );
    fixture.api.failFeatures = true;
    await fixture.controller.refreshReadOnlyHealthFeatures();
    await _settle();
    expect(fixture.controller.activeMeasurementMetric, isNull);
    expect(fixture.ring.calls, contains('stop'));
    final late = _record(
      'synthetic-late',
      HealthMetric.heartRate,
    ).copyWith(origin: MeasurementOrigin.appMeasurement);
    fixture.ring.emitter.add(
      WearableEvent(type: 'healthRecord', payload: late.toJson()),
    );
    await _settle();
    expect(fixture.controller.measurementResult, isNull);
    expect(
      (await fixture.store.recent()).where((r) => r.id == late.id),
      isEmpty,
    );
  });

  test(
    'W9 Pro manual records require an active operation and the exact watch',
    () async {
      const watch = DeviceInfo(id: 'veepoo:SYNTHETIC', name: 'SD-Watch-W9Pro');
      final fixture = await setup(
        connect: true,
        policy: manualPolicy(),
        target: watch,
      );
      final controller = fixture.controller;
      controller.capabilities = const DeviceCapabilities(
        metrics: {HealthMetric.bloodPressure, HealthMetric.ecg},
        manualMetrics: {HealthMetric.bloodPressure, HealthMetric.ecg},
      );
      for (final metric in [HealthMetric.bloodPressure, HealthMetric.ecg]) {
        expect(await controller.startMeasurement(metric), isTrue);
        HealthRecord reading(
          String name, {
          String? deviceId,
          MeasurementOrigin origin = MeasurementOrigin.appMeasurement,
          DateTime? at,
        }) => _record('$name-${metric.name}', metric, at: at ?? DateTime.now())
            .copyWith(
              deviceId: deviceId ?? watch.id,
              sourceVendor: 'veepoo',
              sourceDeviceCategory: 'watch',
              origin: origin,
              values: metric == HealthMetric.bloodPressure
                  ? const {'systolic': 120, 'diastolic': 78}
                  : const {'meanHeartRate': 70, 'sampleFrequency': 250},
              samples: metric == HealthMetric.ecg
                  ? List.generate(600, (i) => ((i % 25) - 12) / 100)
                  : const [],
              rawVersion: metric == HealthMetric.ecg ? 2 : 1,
            );
        void emit(HealthRecord record) => fixture.ring.emitter.add(
          WearableEvent(type: 'healthRecord', payload: record.toJson()),
        );
        emit(reading('other', deviceId: 'veepoo:OTHER'));
        emit(
          reading(
            'passive',
            origin: MeasurementOrigin.watchHistory,
            at: DateTime.now().subtract(const Duration(minutes: 1)),
          ),
        );
        await _settle();
        expect(controller.measurementResult, isNull);
        expect(controller.activeMeasurementMetric, metric);
        final completed = reading('live');
        emit(completed);
        await _settle();
        expect(controller.measurementResult?.id, completed.id);
        expect(controller.measurementResult?.samples, completed.samples);
        expect(controller.activeMeasurementMetric, isNull);
        emit(reading('late'));
        await _settle();
        final saved = (await fixture.store.recent()).map((record) => record.id);
        expect(saved, contains(completed.id));
        expect(saved, isNot(contains('late-${metric.name}')));
        expect(saved, isNot(contains('other-${metric.name}')));
      }
      expect(
        fixture.api.uploads.where(
          (record) => record.metric == HealthMetric.ecg,
        ),
        isEmpty,
      );
    },
  );

  test(
    'old physiology is inaccessible without deleting stored history',
    () async {
      final fixture = await setup();
      final old = _record('old-heart', HealthMetric.heartRate);
      final steps = _record('old-steps', HealthMetric.steps);
      await fixture.store.upsert([old, steps]);
      fixture.controller.healthRecords = [old, steps];
      expect(
        fixture.controller.shouldShowHealthMetric(HealthMetric.heartRate),
        isFalse,
      );
      expect(fixture.controller.latestByMetric.keys, [HealthMetric.steps]);
      expect(
        await fixture.controller.loadHealthRecords(
          metric: HealthMetric.heartRate,
          start: DateTime.utc(2026),
          end: DateTime.utc(2027),
        ),
        isEmpty,
      );
      expect(
        (await fixture.store.recent()).map((record) => record.id),
        containsAll(['old-heart', 'old-steps']),
      );
      expect(
        await fixture.controller.loadHealthRecords(
          metric: HealthMetric.steps,
          start: DateTime.utc(2026),
          end: DateTime.utc(2027),
        ),
        hasLength(1),
      );
    },
  );

  test(
    'manual measurement remains blocked while monitoring settings read SDK',
    () async {
      final fixture = await setup(connect: true);
      fixture.ring.calls.clear();
      expect(
        await fixture.controller.startMeasurement(HealthMetric.heartRate),
        isFalse,
      );
      await fixture.controller.refreshDeviceSettings();
      expect(fixture.ring.calls, contains('readMonitoring'));
      fixture.controller.autoMeasureSettings = {'heartRate': false};
      await fixture.controller.setAutoMeasureSetting('heartRate', true);
      await expectLater(
        fixture.controller.setHeartRateWarning(130),
        throwsA(isA<FeatureNotConfiguredException>()),
      );
      expect(
        await fixture.controller.readDeviceFeature(
          DeviceFeature.healthMonitoring,
        ),
        isEmpty,
      );
      expect(
        fixture.controller.visibleDeviceFeatures,
        contains(DeviceFeature.healthMonitoring),
      );
      expect(
        fixture.controller.canMeasureHealthMetric(HealthMetric.heartRate),
        isFalse,
      );
      expect(fixture.ring.calls, isNot(contains('measure')));
    },
  );

  test('warning notification route is consumed without opening it', () async {
    final fixture = await setup();
    fixture.controller.pendingNotificationRoute = const NotificationRouteIntent(
      target: NotificationRouteTarget.healthWarningHistory,
      eventId: 'synthetic-warning',
    );
    expect(fixture.controller.consumePendingNotificationRoute(), isNull);
    expect(fixture.controller.pendingNotificationRoute, isNull);
    expect(fixture.controller.healthAlertsAvailable, isFalse);
    fixture.controller.pendingNotificationRoute = const NotificationRouteIntent(
      target: NotificationRouteTarget.notificationInbox,
      eventId: 'synthetic-system',
    );
    expect(
      fixture.controller.consumePendingNotificationRoute()?.target,
      NotificationRouteTarget.notificationInbox,
    );
  });

  test(
    'type-based health events save activity and reject HR and unknown types',
    () async {
      final fixture = await setup(connect: true);
      final activity = _record('new-steps', HealthMetric.steps);
      final heart = _record('new-heart', HealthMetric.heartRate);
      fixture.ring.emitter.add(
        WearableEvent(type: 'healthRecord', payload: activity.toJson()),
      );
      fixture.ring.emitter.add(
        WearableEvent(type: 'healthRecord', payload: heart.toJson()),
      );
      fixture.ring.emitter.add(
        WearableEvent(
          type: 'healthRecord',
          payload: {
            ...activity.toJson(),
            'id': 'unknown',
            'type': 'unknown_sensor',
          },
        ),
      );
      await _settle();
      expect((await fixture.store.recent()).map((record) => record.id), [
        'new-steps',
      ]);
      expect(fixture.controller.latestByMetric.keys, [HealthMetric.steps]);
    },
  );

  test(
    'sleep projections omit score while raw legacy store retains it',
    () async {
      final fixture = await setup();
      await fixture.store.upsert([_record('old-sleep', HealthMetric.sleep)]);
      final latest = await fixture.controller.loadLatestSleepDay();
      expect(latest?.values['value'], 7);
      expect(latest?.values.containsKey('score'), isFalse);
      final rows = await fixture.controller.loadSleepDays(
        start: DateTime(2026, 10, 1),
        end: DateTime(2026, 10, 1),
      );
      expect(rows.single.values.containsKey('score'), isFalse);
      expect((await fixture.store.recent()).single.values['score'], 91);
      expect(fixture.controller.sleepAiEnabled, isFalse);
      expect(fixture.controller.hideAiContent, isTrue);
    },
  );

  test(
    'restricted care requests stop before API but activity still loads',
    () async {
      final fixture = await setup();
      final day = DateTime(2026, 10, 1);
      expect(
        await fixture.controller.globalCareRecords(
          'synthetic',
          'heart_rate',
          day,
        ),
        isEmpty,
      );
      expect(
        await fixture.controller.globalCareRecordsRange(
          'synthetic',
          'ecg',
          day,
          day,
        ),
        isEmpty,
      );
      expect(
        await fixture.controller.globalCareRecords(
          'synthetic',
          'unknown_sensor',
          day,
        ),
        isEmpty,
      );
      expect(fixture.api.careReads, 0);
      await fixture.controller.globalCareRecords('synthetic', 'steps', day);
      await fixture.controller.globalCareRecordsRange(
        'synthetic',
        'sleep',
        day,
        day,
      );
      expect(fixture.api.careReads, 2);
    },
  );

  test(
    'non-wellness release keeps historical physiology and SDK measurements',
    () async {
      final fixture = await setup(wellness: false, connect: true);
      final heart = _record('android-heart', HealthMetric.heartRate);
      fixture.ring.emitter.add(
        WearableEvent(type: 'healthRecord', payload: heart.toJson()),
      );
      await _settle();
      expect((await fixture.store.recent()).single.id, 'android-heart');
      expect(
        fixture.controller.shouldShowHealthMetric(HealthMetric.heartRate),
        isTrue,
      );
      expect(
        await fixture.controller.startMeasurement(HealthMetric.heartRate),
        isTrue,
      );
      expect(fixture.ring.calls, contains('measure'));
      await fixture.controller.stopMeasurement(HealthMetric.heartRate);
      expect(fixture.controller.healthAlertsAvailable, isTrue);
    },
  );
}
