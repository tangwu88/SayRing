import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saydian_app/domain/models.dart';
import 'package:saydian_app/domain/wearable_sync_result.dart';
import 'package:saydian_app/services/api_client.dart';
import 'package:saydian_app/services/app_controller.dart';
import 'package:saydian_app/services/local_health_store.dart';
import 'package:saydian_app/services/secure_vault.dart';
import 'package:saydian_app/services/wearable_bridge.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<
    ({AppController controller, _Wearable wearable, MemoryHealthStore store})
  >
  setup({
    bool rri = false,
    bool recentHistory = false,
    DeviceInfo? ring,
  }) async {
    final wearable = _Wearable();
    wearable.supportsRecentHistorySync = recentHistory;
    if (recentHistory) {
      wearable.nextHistory = WearableSyncResult([], {
        'steps': 'no_data',
      }, historyDays: 7);
    }
    if (rri) {
      wearable.capabilities = const DeviceCapabilities(
        metrics: {HealthMetric.hrv, HealthMetric.bodyTemperature},
        manualMetrics: {HealthMetric.hrv},
        supportsHistorySync: false,
      );
    }
    final store = _HistoryStore();
    final controller = AppController(
      MemorySessionVault(),
      _Api(),
      store,
      wearable,
    );
    addTearDown(controller.dispose);
    addTearDown(wearable.eventsController.close);
    await controller.initialize();
    expect(await controller.login('owner-a', 'test-password'), isTrue);
    await controller.connectDevice(
      rri
          ? const DeviceInfo(id: 'coolwear:WATCH', name: 'HR01')
          : ring ?? _Wearable.watch,
    );
    await _settle();
    return (controller: controller, wearable: wearable, store: store);
  }

  test(
    'QRing switch evidence during sync updates cards and persists only matching samples',
    () async {
      const ring = DeviceInfo(id: 'qring:AA', name: 'R21');
      final fixture = await setup(ring: ring, recentHistory: true);
      final c = fixture.controller;
      final w = fixture.wearable;
      expect(c.connectedDevice?.id, ring.id);
      expect(c.shouldShowHealthMetric(HealthMetric.hrv), isFalse);
      expect(c.shouldShowHealthMetric(HealthMetric.stress), isFalse);
      final history = Completer<List<HealthRecord>>();
      // Force a full read whose starting capability snapshot has neither metric.
      await fixture.store.writeDeviceHistorySync(ring.id, 'null');
      w.historyResult = history.future;
      final syncing = c.syncDeviceData();
      await _settle();
      w.eventsController.add(
        const WearableEvent(
          type: 'capabilitiesUpdated',
          payload: {
            'deviceId': 'qring:AA',
            'metrics': ['heart_rate', 'hrv', 'stress'],
            'manualMetrics': ['heart_rate'],
            'features': ['health_monitoring'],
            'integratedFeatures': ['health_monitoring'],
            'supportsHistorySync': true,
          },
        ),
      );
      await _settle();
      const trends = [HealthMetric.hrv, HealthMetric.stress];
      final now = DateTime.now().subtract(const Duration(minutes: 10));
      history.complete(
        WearableSyncResult(
          [
            for (final metric in trends)
              HealthRecord(
                id: 'test-${metric.wireName}',
                metric: metric,
                values: {'value': metric == HealthMetric.hrv ? 53 : 32},
                unit: metric.defaultUnit,
                measuredAt: now,
                timezone: 'UTC',
                deviceId: ring.id,
                firmwareVersion: 'test',
                quality: 'device_reported',
                source: MeasurementSource.wearable,
                origin: MeasurementOrigin.watchHistory,
                rawVersion: 2,
              ),
          ],
          {'hrv': 'complete', 'stress': 'complete'},
          historyDays: 7,
        ),
      );
      expect(await syncing, isTrue);
      final stored = await fixture.store.recent();
      for (final metric in trends) {
        expect(stored.where((r) => r.metric == metric).single.measuredAt, now);
        expect(c.homeHealthCardMetrics, contains(metric));
        expect(c.canMeasureHealthMetric(metric), isFalse);
        expect(c.latestByMetric[metric]?.deviceId, ring.id);
        expect(
          c.latestByMetric[metric]?.values['value'],
          metric == HealthMetric.hrv ? 53 : 32,
        );
      }
      w.nextRecent = WearableSyncResult([], {
        'hrv': 'no_data',
        'stress': 'no_data',
      }, historyDays: 2);
      expect(await c.syncDeviceData(), isTrue);
      expect(w.recentDays, [2]);
      expect((await fixture.store.recent()).length, stored.length);
    },
  );

  test(
    'confirmed durable full history enables recent refresh; failed refresh forces full retry',
    () async {
      final fixture = await setup(recentHistory: true);
      final c = fixture.controller;
      final w = fixture.wearable;
      expect(w.syncCount, 1);
      expect(
        jsonDecode(
          (await fixture.store.readDeviceHistorySync(_Wearable.watch.id))!,
        )['version'],
        1,
      );
      w.nextRecent = WearableSyncResult([], {
        'steps': 'no_data',
      }, historyDays: 2);
      expect(await c.syncDeviceData(), isTrue);
      expect(w.recentDays, [2]);
      expect(w.syncCount, 1);
      final completedRead = c.lastDeviceReadAt;
      expect(completedRead, isNotNull);
      w.nextRecent = WearableSyncResult([], {
        'steps': 'failed',
      }, historyDays: 2);
      expect(await c.syncDeviceData(), isFalse);
      expect(c.lastDeviceReadAt, completedRead);
      expect(
        await fixture.store.readDeviceHistorySync(_Wearable.watch.id),
        'null',
      );
      expect(await c.syncDeviceData(), isTrue);
      expect(w.syncCount, 2);
      expect(w.recentDays, [2, 2]);
    },
  );

  test(
    'mixed history batch retains only the current ring and cannot advance its checkpoint',
    () async {
      final fixture = await setup(recentHistory: true);
      final c = fixture.controller;
      final w = fixture.wearable;
      w.nextRecent = WearableSyncResult(
        [
          _record('owned'),
          _record('other-ring', deviceId: 'veepoo:OTHER'),
          _record('other-provider', deviceId: 'qring:WATCH'),
          _record('missing-id', deviceId: ''),
        ],
        {'steps': 'complete'},
        historyDays: 2,
      );
      final succeeded = await c.syncDeviceData();
      expect((await fixture.store.recent()).map((r) => r.id), ['owned']);
      expect(succeeded, isFalse);
      expect(
        await fixture.store.readDeviceHistorySync(_Wearable.watch.id),
        'null',
      );
    },
  );

  test(
    'interrupted refresh is invalidated before SDK call and account change rejects late checkpoint',
    () async {
      final fixture = await setup(recentHistory: true);
      final pending = Completer<List<HealthRecord>>();
      fixture.wearable.recentResult = pending.future;
      final sync = fixture.controller.syncDeviceData();
      await _settle();
      expect(
        await fixture.store.readDeviceHistorySync(_Wearable.watch.id),
        'null',
      );
      expect(
        await fixture.controller.login('owner-b', 'test-password'),
        isTrue,
      );
      pending.complete(
        WearableSyncResult([], {'steps': 'no_data'}, historyDays: 2),
      );
      expect(await sync, isFalse);
      expect(
        await fixture.store.readDeviceHistorySync(_Wearable.watch.id),
        isNull,
      );
    },
  );

  test(
    'confirmed ranges with unknown RRI update records without a full checkpoint',
    () async {
      final fixture = await setup(recentHistory: true);
      final result = WearableSyncResult(
        [_record('negotiated-history')],
        {'heart_rate': 'complete', 'sleep': 'no_data'},
        historyDays: 2,
        protocolChecks: {'hrv'},
      );
      fixture.wearable.nextRecent = result;
      expect(await fixture.controller.syncDeviceData(), isTrue);
      expect(fixture.controller.errorMessage, isNull);
      expect(fixture.controller.syncStatus, '已更新 1 条');
      expect((await fixture.store.recent()).map((r) => r.id), [
        'negotiated-history',
      ]);
      expect(result.complete, isFalse);
      expect(
        await fixture.store.readDeviceHistorySync(_Wearable.watch.id),
        'null',
      );

      fixture.wearable.nextHistory = WearableSyncResult(
        [],
        {'heart_rate': 'not_received'},
        protocolChecks: {'hrv'},
      );
      expect(await fixture.controller.syncDeviceData(), isFalse);
      expect(fixture.controller.errorMessage, isNull);
      expect(fixture.controller.deviceHistoryNeedsRetry, isTrue);
      expect((await fixture.store.recent()).map((r) => r.id), [
        'negotiated-history',
      ]);
    },
  );

  test(
    'late cache snapshot cannot replace newer persisted ring history',
    () async {
      final fixture = await setup();
      final store = fixture.store as _HistoryStore;
      final oldRead = Completer<List<HealthRecord>>();
      store.delayedLatest = oldRead;
      fixture.wearable.emitRecord(_record('same-sample'));
      await _settle();
      expect(store.delayedLatest, isNull);
      fixture.wearable.emitRecord(
        HealthRecord.fromJson({
          ..._record('newer-sample').toJson(),
          'measuredAt': '2026-10-03T00:00:00.000Z',
          'values': {'value': 88},
        }),
      );
      await _settle();
      expect(
        fixture
            .controller
            .latestByMetric[HealthMetric.heartRate]
            ?.values['value'],
        88,
      );
      oldRead.complete([_record('same-sample')]);
      await _settle();
      expect((await store.recent()).first.values['value'], 88);
      expect(
        fixture
            .controller
            .latestByMetric[HealthMetric.heartRate]
            ?.values['value'],
        88,
      );
    },
  );

  test('unconfirmed legacy result cannot authorize skipping history', () async {
    final fixture = await setup(recentHistory: true);
    fixture.wearable.nextHistory = [];
    await fixture.store.writeDeviceHistorySync(_Wearable.watch.id, 'null');
    expect(await fixture.controller.syncDeviceData(), isTrue);
    expect(
      await fixture.store.readDeviceHistorySync(_Wearable.watch.id),
      'null',
    );
    expect(await fixture.controller.syncDeviceData(), isTrue);
    expect(fixture.wearable.syncCount, 3);
    expect(fixture.wearable.recentDays, isEmpty);
  });

  test(
    'workout start drains an existing background sport read without SDK overlap',
    () async {
      final fixture = await setup();
      final pending = Completer<List<SportRecord>>();
      fixture.wearable.sportResult = pending.future;
      final read = fixture.controller.refreshSportRecords();
      await _settle();
      final start = fixture.controller.startSport(SportMode.walking);
      await _settle();
      expect(fixture.controller.isSportStarting, isTrue);
      expect(fixture.wearable.operations, isNot(contains('start:walking')));
      pending.complete([]);
      await read;
      expect(await start, isTrue);
      expect(fixture.controller.activeSport, SportMode.walking);
      expect(fixture.controller.isSportStarting, isFalse);
      expect(
        fixture.wearable.operations.where((op) => op == 'start:walking'),
        hasLength(1),
      );
    },
  );

  test(
    'leaving workout preparation cancels the delayed start without stopping a read',
    () async {
      final fixture = await setup();
      final pending = Completer<List<SportRecord>>();
      fixture.wearable.sportResult = pending.future;
      final read = fixture.controller.refreshSportRecords();
      await _settle();
      final start = fixture.controller.startSport(SportMode.walking);
      await _settle();
      fixture.controller.cancelPendingSportStart(SportMode.walking);
      pending.complete([]);
      await read;
      expect(await start, isFalse);
      expect(fixture.controller.activeSport, isNull);
      expect(fixture.wearable.operations, isNot(contains('start:walking')));
    },
  );

  test(
    'workout start drains the current health read and blocks new sync while recording',
    () async {
      final fixture = await setup();
      final pending = Completer<List<HealthRecord>>();
      fixture.wearable.historyResult = pending.future;
      final read = fixture.controller.syncDeviceData();
      await _settle();
      final start = fixture.controller.startSport(SportMode.walking);
      await _settle();
      expect(fixture.wearable.operations, isNot(contains('start:walking')));
      pending.complete([]);
      await read;
      expect(await start, isTrue);
      final reads = fixture.wearable.syncCount;
      expect(await fixture.controller.syncDeviceData(), isFalse);
      expect(fixture.wearable.syncCount, reads);
    },
  );

  test(
    'account change cancels a workout queued behind a history read',
    () async {
      final fixture = await setup();
      final pending = Completer<List<SportRecord>>();
      fixture.wearable.sportResult = pending.future;
      final read = fixture.controller.refreshSportRecords();
      await _settle();
      final start = fixture.controller.startSport(SportMode.walking);
      await _settle();
      expect(
        await fixture.controller.login('owner-b', 'test-password'),
        isTrue,
      );
      pending.complete([]);
      await read;
      expect(await start, isFalse);
      expect(fixture.controller.activeSport, isNull);
      expect(fixture.wearable.operations, isNot(contains('start:walking')));
    },
  );

  test(
    'local persistence failure cannot create a successful checkpoint',
    () async {
      final fixture = await setup(recentHistory: true);
      final store = fixture.store as _HistoryStore;
      store.failWrites = true;
      fixture.wearable.nextRecent = WearableSyncResult(
        [_record('received-not-persisted')],
        {'steps': 'complete'},
        historyDays: 2,
      );
      expect(await fixture.controller.syncDeviceData(), isFalse);
      expect(await store.readDeviceHistorySync(_Wearable.watch.id), 'null');
      store.failWrites = false;
      expect(await fixture.controller.syncDeviceData(), isTrue);
      expect(fixture.wearable.syncCount, 2);
      expect(await store.recent(), isEmpty);
    },
  );

  test(
    'camera notifications reject a different device and disconnected owner',
    () async {
      final fixture = await setup();
      final controller = fixture.controller;
      void emit(String type, String id) => fixture.wearable.eventsController
          .add(WearableEvent(type: type, payload: {'deviceId': id}));
      emit('cameraShutter', 'qring:other');
      emit('cameraRemoteStopped', 'qring:other');
      await _settle();
      expect(controller.cameraShutterSequence, 0);
      expect(controller.cameraRemoteStopSequence, 0);
      emit('cameraShutter', _Wearable.watch.id);
      emit('cameraRemoteStopped', _Wearable.watch.id);
      await _settle();
      expect(controller.cameraShutterSequence, 1);
      expect(controller.cameraRemoteStopSequence, 1);
      await controller.disconnectDevice();
      emit('cameraShutter', _Wearable.watch.id);
      emit('cameraRemoteStopped', _Wearable.watch.id);
      await _settle();
      expect(controller.cameraShutterSequence, 1);
      expect(controller.cameraRemoteStopSequence, 1);
    },
  );

  test(
    'same account reauthentication drains disconnect and freshly connects before sync',
    () async {
      final test = await setup();
      test.wearable.nextHistory = [_record('owned-before-login')];
      await test.controller.syncDeviceData();
      await _settle();
      final syncsBefore = test.wearable.syncCount;
      test.wearable.disconnectResult = Completer<void>();
      final login = test.controller.login('owner-a', 'test-password');
      await test.wearable.disconnectStarted.future;
      expect(test.wearable.connectCount, 1);
      test.wearable.emitRecord(_record('during-disconnect'));
      test.wearable.disconnectResult!.complete();
      expect(await login, isTrue);
      await _settle();
      expect(test.wearable.connectCount, 2);
      expect(test.controller.connectedDevice?.id, _Wearable.watch.id);
      await test.controller.syncDeviceData();
      expect(test.wearable.syncCount, greaterThan(syncsBefore));
      expect(
        (await test.store.recent()).map((r) => r.id),
        contains('owned-before-login'),
      );
      expect(
        (await test.store.recent()).map((r) => r.id),
        isNot(contains('during-disconnect')),
      );
    },
  );

  test(
    'different account rejects stale history, orphan results and native reconnects',
    () async {
      final test = await setup();
      final lateHistory = Completer<List<HealthRecord>>();
      test.wearable.historyResult = lateHistory.future;
      final syncing = test.controller.syncDeviceData();
      expect(await test.controller.login('owner-b', 'test-password'), isTrue);
      lateHistory.complete([_record('old-account-history')]);
      await syncing;
      test.wearable.emitRecord(_record('old-account-event'));
      test.wearable.eventsController.add(
        WearableEvent(type: 'reconnected', payload: _Wearable.watch.toJson()),
      );
      await _settle();
      await test.controller.restoreWearableConnection();
      expect(test.controller.connectedDevice, isNull);
      expect(test.wearable.connectCount, 1);
      test.wearable.eventsController.add(
        const WearableEvent(
          type: 'sportState',
          payload: {'value': 'running', 'mode': 'walking'},
        ),
      );
      await _settle();
      expect(test.controller.activeSport, isNull);
      expect(await test.store.recent(), isEmpty);
      expect(test.controller.healthRecords, isEmpty);
    },
  );

  test(
    'logout fences native callbacks and stops an active measurement before disconnect',
    () async {
      final test = await setup();
      expect(
        await test.controller.startMeasurement(HealthMetric.heartRate),
        isTrue,
      );
      await test.controller.logout();
      expect(
        test.wearable.operations,
        containsAllInOrder(['measure', 'stop', 'disconnect']),
      );
      test.wearable.emitRecord(_record('orphan-after-logout'));
      test.wearable.eventsController.add(
        WearableEvent(type: 'reconnected', payload: _Wearable.watch.toJson()),
      );
      await _settle();
      expect(test.controller.connectedDevice, isNull);
      expect(await test.store.recent(), isEmpty);
    },
  );

  test(
    'a failed disconnect cannot silently adopt the old connection',
    () async {
      final test = await setup();
      test.wearable.failDisconnect = true;
      expect(await test.controller.login('owner-a', 'test-password'), isTrue);
      expect(test.controller.connectedDevice, isNull);
      expect(test.wearable.connectCount, 1);
      await test.controller.connectDevice(_Wearable.watch);
      expect(test.wearable.connectCount, 1);
      test.wearable.failDisconnect = false;
      await test.controller.connectDevice(_Wearable.watch);
      await _settle();
      expect(test.wearable.connectCount, 2);
      expect(test.controller.deviceState, DeviceConnectionState.ready);
    },
  );

  test(
    'explicit unbind failure keeps the connected device for retry',
    () async {
      final test = await setup();
      test.wearable.failDisconnect = true;

      await expectLater(
        test.controller.disconnectDevice(),
        throwsA(
          isA<PlatformException>().having(
            (error) => error.code,
            'code',
            'DISCONNECT_FAILED',
          ),
        ),
      );

      expect(test.controller.connectedDevice, _Wearable.watch);
      expect(test.controller.deviceState, DeviceConnectionState.ready);
      expect(test.controller.errorMessage, isNotEmpty);
    },
  );

  test(
    'another device result is rejected while the active native identifier is accepted',
    () async {
      final test = await setup();
      test.wearable.emitRecord(_record('wrong-watch', deviceId: 'OTHER'));
      test.wearable.emitRecord(_record('right-watch'));
      await _settle();
      expect((await test.store.recent()).map((r) => r.id), ['right-watch']);
    },
  );

  test(
    'old connect completion is drained before another account can select a watch',
    () async {
      final test = await setup();
      await test.controller.disconnectDevice();
      test.wearable.connectResult = Completer<void>();
      final connecting = test.controller.connectDevice(_Wearable.watch);
      await _settle();
      var loginFinished = false;
      final login = test.controller.login('owner-b', 'test-password').then((
        value,
      ) {
        loginFinished = true;
        return value;
      });
      await _settle();
      expect(loginFinished, isFalse);
      test.wearable.connectResult!.complete();
      await connecting;
      expect(await login, isTrue);
      expect(test.controller.connectedDevice, isNull);
      test.wearable.connectResult = null;
      await test.controller.connectDevice(_Wearable.watch);
      await _settle();
      expect(test.controller.deviceState, DeviceConnectionState.ready);
    },
  );
  test(
    'RRI history cannot finish or masquerade as the active measurement',
    () async {
      final test = await setup(rri: true);
      expect(await test.controller.startMeasurement(HealthMetric.hrv), isTrue);
      test.wearable.emitRecord(_rriRecord('passive'));
      await _settle();
      expect(test.controller.deviceState, DeviceConnectionState.measuring);
      expect(
        test.wearable.operations.where((value) => value == 'stop'),
        isEmpty,
      );
      expect(
        (await test.store.recent()).single.origin,
        MeasurementOrigin.watchHistory,
      );
      test.wearable.emitRecord(_rriRecord('active', manual: true));
      await _settle();
      expect(test.controller.deviceState, DeviceConnectionState.ready);
      expect(
        test.wearable.operations.where((value) => value == 'stop'),
        hasLength(1),
      );
      final records = await test.store.recent();
      expect(
        records.singleWhere((value) => value.id == 'passive').origin,
        MeasurementOrigin.watchHistory,
      );
      expect(
        records.singleWhere((value) => value.id == 'active').origin,
        MeasurementOrigin.appMeasurement,
      );
    },
  );

  test(
    'invalid passive RRI quality neither saves nor aborts current measurement',
    () async {
      final test = await setup(rri: true);
      expect(await test.controller.startMeasurement(HealthMetric.hrv), isTrue);
      final invalid = _rriRecord('bad-history');
      test.wearable.emitRecord(
        invalid.copyWith(values: {...invalid.values, 'sdkQuality': 0}),
      );
      await _settle();
      expect(test.controller.deviceState, DeviceConnectionState.measuring);
      expect(test.controller.measurementErrorMessage, isNull);
      expect(await test.store.recent(), isEmpty);
      test.wearable.emitRecord(_rriRecord('valid-active', manual: true));
      await _settle();
      expect(test.controller.deviceState, DeviceConnectionState.ready);
    },
  );

  test('passive RRI is deduplicated and rejected after logout', () async {
    final test = await setup(rri: true);
    test.wearable.emitRecord(_rriRecord('same-history'));
    await _settle();
    test.wearable.emitRecord(_rriRecord('same-history'));
    await _settle();
    expect(await test.store.recent(), hasLength(1));
    await test.controller.logout();
    test.wearable.emitRecord(_rriRecord('late-history'));
    await _settle();
    expect(await test.store.recent(), isEmpty);
  });
}

class _HistoryStore extends MemoryHealthStore {
  bool failWrites = false;
  Completer<List<HealthRecord>>? delayedLatest;
  @override
  Future<List<HealthRecord>> latestForEachMetric() {
    final delay = delayedLatest;
    delayedLatest = null;
    return delay?.future ?? super.latestForEachMetric();
  }

  @override
  Future<void> upsert(List<HealthRecord> records) async {
    if (failWrites) throw StateError('test persistence failure');
    await super.upsert(records);
  }
}

HealthRecord _rriRecord(String id, {bool manual = false}) => HealthRecord(
  id: id,
  metric: HealthMetric.hrv,
  values: const {
    'value': 42,
    'sdnn': 42,
    'rmssd': 35,
    'sdkQuality': 3,
    'validCount': 80,
  },
  unit: 'ms',
  measuredAt: DateTime.utc(2026, 10, 3, manual ? 2 : 1),
  timezone: '+08:00',
  deviceId: 'coolwear:WATCH',
  firmwareVersion: 'test',
  quality: 'device_reported',
  source: MeasurementSource.wearable,
  origin: manual
      ? MeasurementOrigin.appMeasurement
      : MeasurementOrigin.watchHistory,
  rawVersion: 2,
  sourceVendor: 'coolwear',
);

Future<void> _settle() async {
  for (var i = 0; i < 12; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

HealthRecord _record(String id, {String deviceId = 'WATCH'}) => HealthRecord(
  id: id,
  metric: HealthMetric.heartRate,
  values: const {'value': 72},
  unit: 'bpm',
  measuredAt: DateTime.utc(2026, 9, 6),
  timezone: '+08:00',
  deviceId: deviceId,
  firmwareVersion: 'test',
  quality: 'device_reported',
  source: MeasurementSource.wearable,
  rawVersion: 1,
);

class _Api extends Fake implements SaydianApi {
  @override
  Future<Session> login(String username, String password) async => Session(
    accessToken: 'test-token',
    refreshToken: 'test-refresh',
    expiresAt: DateTime.utc(2030),
    memberId: username,
    displayName: username,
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
  Future<BatchUploadResult> uploadHealthBatch(SyncBatch batch) async =>
      BatchUploadResult(
        nextCursor: null,
        acceptedIds: batch.records.map((r) => r.id).toSet(),
        rejected: const {},
      );
  @override
  Future<void> logout() async {}
}

class _Wearable extends Fake
    implements WearableBridge, WearableRecentHistoryBridge {
  static const watch = DeviceInfo(id: 'veepoo:WATCH', name: 'W9S');
  final eventsController = StreamController<WearableEvent>.broadcast();
  final disconnectStarted = Completer<void>();
  final operations = <String>[];
  Completer<void>? disconnectResult;
  Completer<void>? connectResult;
  Future<List<HealthRecord>>? historyResult;
  Future<List<SportRecord>>? sportResult;
  List<HealthRecord> nextHistory = const [];
  int connectCount = 0;
  int syncCount = 0;
  @override
  bool supportsRecentHistorySync = false;
  List<HealthRecord> nextRecent = const [];
  Future<List<HealthRecord>>? recentResult;
  final recentDays = <int>[];
  @override
  Future<List<HealthRecord>> syncRecentHealthData({required int days}) async {
    recentDays.add(days);
    return recentResult ?? nextRecent;
  }

  bool failDisconnect = false;
  DeviceCapabilities capabilities = const DeviceCapabilities(
    metrics: {HealthMetric.heartRate},
  );

  void emitRecord(HealthRecord record) => eventsController.add(
    WearableEvent(type: 'healthRecord', payload: record.toJson()),
  );
  @override
  Stream<WearableEvent> get events => eventsController.stream;
  @override
  Future<void> connect(
    String deviceId, {
    required WearableUserProfile profile,
  }) async {
    connectCount++;
    await connectResult?.future;
  }

  @override
  Future<void> disconnect() async {
    operations.add('disconnect');
    if (!disconnectStarted.isCompleted) disconnectStarted.complete();
    if (failDisconnect) throw PlatformException(code: 'DISCONNECT_FAILED');
    await disconnectResult?.future;
  }

  @override
  Future<void> stopScan() async {}
  @override
  Future<DeviceCapabilities> getCapabilities() async => capabilities;
  @override
  Future<List<HealthRecord>> syncHealthData({String? cursor}) async {
    syncCount++;
    return historyResult ?? nextHistory;
  }

  @override
  Future<void> startMeasurement(HealthMetric metric) async =>
      operations.add('measure');
  @override
  Future<void> stopMeasurement(HealthMetric metric) async =>
      operations.add('stop');
  @override
  Future<List<SportRecord>> readSportRecords() async => sportResult ?? const [];
  @override
  Future<void> startSport(SportMode mode) async =>
      operations.add('start:${mode.wireName}');
}
