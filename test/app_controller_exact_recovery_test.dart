import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saydian_app/domain/models.dart';
import 'package:saydian_app/services/api_client.dart';
import 'package:saydian_app/services/app_controller.dart';
import 'package:saydian_app/services/local_health_store.dart';
import 'package:saydian_app/services/secure_vault.dart';
import 'package:saydian_app/services/wearable_bridge.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'Android CoolWear misses retry, back off and stop in background',
    (tester) async {
      final ring = _CoolWearRetryRing();
      final controller = AppController(
        MemorySessionVault()..privacyConsentGranted = true,
        _Api(),
        MemoryHealthStore(),
        ring,
      );
      addTearDown(controller.dispose);
      addTearDown(ring.source.close);
      final initial = controller.initialize();
      for (var i = 0; i < 60; i++) {
        await tester.pump();
      }
      await initial;
      expect(ring.restoreCount, 1);
      expect(controller.rememberedDevice?.id, _CoolWearRetryRing.saved.id);
      await tester.pump(const Duration(seconds: 8));
      for (var i = 0; i < 10; i++) {
        await tester.pump();
      }
      expect(ring.restoreCount, 2);
      await tester.pump(const Duration(seconds: 14));
      expect(ring.restoreCount, 2);
      await tester.pump(const Duration(seconds: 1));
      for (var i = 0; i < 10; i++) {
        await tester.pump();
      }
      expect(ring.restoreCount, 3);
      controller.setAppForeground(false);
      await tester.pump(const Duration(minutes: 2));
      expect(ring.restoreCount, 3);
      expect(ring.operations, isNot(contains('forget')));
      expect(controller.connectedDevice, isNull);
      controller.setAppForeground(true);
      final resuming = controller.restoreWearableConnection();
      for (var i = 0; i < 10; i++) {
        await tester.pump();
      }
      await resuming;
      expect(ring.restoreCount, 4);
      ring.restorationResult = _CoolWearRetryRing.saved;
      await tester.pump(const Duration(seconds: 8));
      for (var i = 0; i < 30; i++) {
        await tester.pump();
      }
      expect(ring.restoreCount, 5);
      expect(controller.connectedDevice?.id, _CoolWearRetryRing.saved.id);
      await tester.pump(const Duration(minutes: 2));
      expect(ring.restoreCount, 5);
      final disconnecting = controller.disconnectDevice();
      for (var i = 0; i < 10; i++) {
        await tester.pump();
      }
      await disconnecting;
      await tester.pump(const Duration(minutes: 2));
      expect(ring.restoreCount, 5);
      expect(controller.rememberedDevice?.id, _CoolWearRetryRing.saved.id);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  Future<({AppController controller, _Ring ring, MemoryHealthStore store})>
  setup({bool consent = true, bool legacy = false, _Ring? providedRing}) async {
    final ring = providedRing ?? (legacy ? _LegacyRing() : _Ring());
    final store = MemoryHealthStore();
    final controller = AppController(
      MemorySessionVault()..privacyConsentGranted = consent,
      _Api(),
      store,
      ring,
    );
    addTearDown(controller.dispose);
    addTearDown(ring.source.close);
    await controller.initialize();
    await _settle();
    return (controller: controller, ring: ring, store: store);
  }

  HealthRecord activity(
    String id, {
    String deviceId = _Ring.id,
    DateTime? measuredAt,
  }) => HealthRecord(
    id: id,
    metric: HealthMetric.steps,
    values: const {'value': 100},
    unit: '步',
    measuredAt: measuredAt ?? DateTime.now().toUtc(),
    timezone: '+00:00',
    deviceId: deviceId,
    firmwareVersion: 'synthetic',
    quality: 'device_reported',
    source: MeasurementSource.wearable,
    origin: MeasurementOrigin.watchHistory,
    sourceVendor: 'qring',
    sourceModel: 'R12',
    sourceApp: 'say-ring',
    sourceDeviceCategory: 'ring',
    rawVersion: 3,
  );

  test(
    'today activity is visible and saved while full history is pending',
    () async {
      final state = await setup();
      state.ring.history = Completer<List<HealthRecord>>();
      await state.controller.connectDevice(_Ring.device);
      await _settle();
      expect(state.controller.isDeviceSyncing, isTrue);
      final preview = activity('synthetic-today');
      state.ring.source.add(
        WearableEvent(type: 'healthRecord', payload: preview.toJson()),
      );
      await _settle();
      expect(state.controller.healthRecords.single.id, preview.id);
      expect((await state.store.recent()).single.id, preview.id);
      expect(state.controller.isDeviceSyncing, isTrue);
      expect(state.controller.syncStatus, isNot(contains('已同步')));
      final older = activity(
        'synthetic-older',
        measuredAt: preview.measuredAt.subtract(const Duration(days: 2)),
      );
      state.ring.history!.complete([preview, older]);
      await _settle();
      expect(state.controller.isDeviceSyncing, isFalse);
      expect((await state.store.recent()).map((record) => record.id).toSet(), {
        preview.id,
        older.id,
      });
      expect(state.controller.syncStatus, '已同步 2 条');
    },
  );

  test(
    'future history does not inflate displayed sync count or block completion',
    () async {
      final state = await setup();
      state.ring.history = Completer<List<HealthRecord>>();
      await state.controller.connectDevice(_Ring.device);
      await _settle();
      final valid = activity('valid-current');
      final future = activity(
        'future-history',
        measuredAt: DateTime.now().toUtc().add(const Duration(hours: 7)),
      );
      state.ring.source.add(
        WearableEvent(type: 'healthRecord', payload: future.toJson()),
      );
      await _settle();
      expect(state.controller.healthRecords, isEmpty);
      state.ring.history!.complete([valid, future]);
      await _settle();
      expect(state.controller.isDeviceSyncing, isFalse);
      expect(state.controller.syncStatus, '已同步 1 条');
      expect(state.controller.healthRecords.map((r) => r.id), [valid.id]);
      expect((await state.store.recent()).map((r) => r.id), [valid.id]);
      expect(state.controller.healthWarningAlerts, isEmpty);
    },
  );

  test(
    'background history failure retains early activity without a prompt',
    () async {
      final state = await setup();
      state.ring.history = Completer<List<HealthRecord>>();
      await state.controller.connectDevice(_Ring.device);
      final preview = activity('synthetic-before-timeout');
      state.ring.source.add(
        WearableEvent(type: 'healthRecord', payload: preview.toJson()),
      );
      await _settle();
      state.ring.history!.completeError(
        PlatformException(code: 'QRING_SYNC_TIMEOUT', message: '同步超时'),
      );
      await _settle();
      expect((await state.store.recent()).single.id, preview.id);
      expect(state.controller.isDeviceSyncing, isFalse);
      expect(state.controller.syncStatus, isEmpty);
      expect(state.controller.errorMessage, isNull);
      expect(state.controller.deviceHistoryNeedsRetry, isTrue);
    },
  );

  test(
    'other targets and late activity after disconnect cannot enter the cache',
    () async {
      final state = await setup();
      state.ring.history = Completer<List<HealthRecord>>();
      await state.controller.connectDevice(_Ring.device);
      state.ring.source.add(
        WearableEvent(
          type: 'healthRecord',
          payload: activity(
            'synthetic-other',
            deviceId: 'qring:other',
          ).toJson(),
        ),
      );
      await _settle();
      expect(await state.store.recent(), isEmpty);
      state.ring.source.add(
        const WearableEvent(
          type: 'disconnected',
          payload: {'deviceId': _Ring.id},
        ),
      );
      await _settle();
      state.ring.source.add(
        WearableEvent(
          type: 'healthRecord',
          payload: activity('synthetic-late').toJson(),
        ),
      );
      state.ring.history!.complete([activity('synthetic-late-full')]);
      await _settle();
      expect(await state.store.recent(), isEmpty);
      expect(state.controller.connectedDevice, isNull);
    },
  );

  test(
    'privacy denial only cancels existing restoration, never starts recovery',
    () async {
      final state = await setup(consent: false);
      expect(state.ring.contexts, [null]);
      expect(state.ring.restoreCount, 0);
      expect(state.controller.rememberedDevice, isNull);
    },
  );

  test(
    'late empty battery poll cannot disconnect a fresh link to the same device',
    () async {
      final ring = _PolledRing();
      final state = await setup(providedRing: ring);
      await state.controller.connectDevice(_Ring.device);
      await _settle();
      final old = Completer<DeviceInfo?>();
      ring.details = old;
      final pending = state.controller.refreshConnectedDeviceDetails();
      await _settle();
      ring.details = null;
      ring.source.add(
        const WearableEvent(
          type: 'disconnected',
          payload: {'deviceId': _Ring.id},
        ),
      );
      await _settle();
      ring.source.add(
        WearableEvent(type: 'reconnected', payload: _Ring.device.toJson()),
      );
      await _settle();
      final restores = ring.restoreCount;
      expect(state.controller.connectedDevice?.id, _Ring.id);
      old.complete(null);
      await pending;
      await _settle();
      expect(state.controller.connectedDevice?.id, _Ring.id);
      expect(state.controller.deviceState, DeviceConnectionState.ready);
      expect(ring.restoreCount, restores);
    },
  );

  for (final lateResult in ['battery', 'error']) {
    test(
      'stale $lateResult cannot release the next connection’s poll',
      () async {
        final ring = _PolledRing();
        final state = await setup(providedRing: ring);
        final controller = state.controller;
        await controller.connectDevice(_Ring.device);
        await _settle();
        final old = Completer<DeviceInfo?>();
        ring.details = old;
        final staleRead = controller.refreshConnectedDeviceDetails();
        await _settle();
        ring.details = null;
        ring.source.add(
          const WearableEvent(
            type: 'disconnected',
            payload: {'deviceId': _Ring.id},
          ),
        );
        await _settle();
        ring.source.add(
          WearableEvent(type: 'reconnected', payload: _Ring.device.toJson()),
        );
        await _settle();
        final fresh = Completer<DeviceInfo?>();
        ring.details = fresh;
        final before = ring.polls;
        final currentRead = controller.refreshConnectedDeviceDetails();
        await _settle();
        expect(ring.polls, before + 1);
        final restores = ring.restoreCount;
        final previousError = controller.errorMessage;
        if (lateResult == 'error') {
          old.completeError(PlatformException(code: 'READ_FAILED'));
        } else {
          old.complete(
            const DeviceInfo(
              id: _Ring.id,
              name: 'R21',
              batteryPercent: 5,
              firmwareVersion: 'stale',
            ),
          );
        }
        expect(await staleRead, isFalse);
        expect(controller.connectedDevice?.batteryPercent, isNot(5));
        expect(controller.connectedDevice?.firmwareVersion, isNot('stale'));
        expect(controller.errorMessage, previousError);
        final repeated = List.generate(
          20,
          (_) => controller.refreshConnectedDeviceDetails(),
        );
        await _settle();
        expect(ring.polls, before + 1);
        fresh.complete(
          const DeviceInfo(
            id: _Ring.id,
            name: 'R21',
            batteryPercent: 81,
            firmwareVersion: 'current',
          ),
        );
        expect(await currentRead, isTrue);
        await Future.wait(repeated);
        expect(controller.connectedDevice?.batteryPercent, 81);
        expect(controller.connectedDevice?.firmwareVersion, 'current');
        expect(controller.deviceState, DeviceConnectionState.ready);
        expect(ring.restoreCount, restores);
      },
    );
  }

  for (final watch in const [
    DeviceInfo(id: 'veepoo:watch', name: 'W9 Pro'),
    DeviceInfo(id: 'urion:watch', name: 'U19M'),
  ]) {
    test(
      '${watch.name} merges new history notices during a read into one follow-up',
      () async {
        final ring = _WatchRing();
        final state = await setup(providedRing: ring);
        await state.controller.connectDevice(watch);
        await _settle();
        final initial = ring.reads;
        final pending = Completer<List<HealthRecord>>();
        ring.history = pending;
        final manual = state.controller.syncDeviceData();
        await _settle();
        expect(ring.reads, initial + 1);
        final event = WearableEvent(
          type: 'healthDataReady',
          payload: {
            'deviceId': watch.id,
            if (watch.name == 'W9 Pro') 'metric': 'ecg',
          },
        );
        for (var i = 0; i < 5; i++) {
          ring.source.add(event);
        }
        await _settle();
        expect(ring.reads, initial + 1);
        final next = Completer<List<HealthRecord>>();
        ring.history = next;
        pending.complete([]);
        await _settle();
        expect(ring.reads, initial + 2);
        ring.source.add(event);
        await _settle();
        next.complete([activity('fresh-steps', deviceId: watch.id)]);
        await manual;
        await _settle();
        expect(ring.reads, initial + 2);
        expect((await state.store.recent()).single.id, 'fresh-steps');
        expect(state.controller.isDeviceSyncing, isFalse);
      },
    );
  }

  for (final reason in ['foreign', 'offline', 'background', 'read error']) {
    test('watch follow-up is discarded on $reason', () async {
      const watch = DeviceInfo(id: 'veepoo:watch', name: 'W9 Pro');
      final ring = _WatchRing();
      final state = await setup(providedRing: ring);
      await state.controller.connectDevice(watch);
      await _settle();
      final pending = Completer<List<HealthRecord>>();
      ring.history = pending;
      final manual = state.controller.syncDeviceData();
      await _settle();
      final reads = ring.reads;
      ring.source.add(
        WearableEvent(
          type: 'healthDataReady',
          payload: {
            'deviceId': reason == 'foreign' ? 'veepoo:previous' : watch.id,
            'metric': 'ecg',
          },
        ),
      );
      await _settle();
      if (reason == 'background') state.controller.setAppForeground(false);
      if (reason == 'offline') {
        ring.source.add(
          WearableEvent(type: 'disconnected', payload: {'deviceId': watch.id}),
        );
        await _settle();
      }
      if (reason == 'read error') {
        pending.completeError(PlatformException(code: 'READ_FAILED'));
      } else {
        pending.complete([]);
      }
      await manual;
      await _settle();
      expect(ring.reads, reads);
      expect(state.controller.isDeviceSyncing, isFalse);
    });
  }

  test('a dropped ring starts recovery without another app resume', () async {
    final state = await setup();
    await state.controller.connectDevice(_Ring.device);
    await _settle();
    final restores = state.ring.restoreCount;
    state.ring.source.add(
      const WearableEvent(
        type: 'disconnected',
        payload: {'deviceId': _Ring.id},
      ),
    );
    await _settle();
    expect(state.controller.connectedDevice, isNull);
    expect(state.controller.rememberedDevice?.id, _Ring.id);
    expect(state.controller.isWearableRecovering, isTrue);
    expect(state.ring.restoreCount, greaterThan(restores));
    state.ring.source.add(
      WearableEvent(type: 'reconnected', payload: _Ring.device.toJson()),
    );
    await _settle();
    expect(state.controller.connectedDevice?.id, _Ring.id);
    expect(state.controller.deviceState, DeviceConnectionState.ready);
    expect(state.controller.isWearableRecovering, isFalse);
  });

  test(
    'exact saved ring distinguishes pairing, pairing failure and radio wait',
    () async {
      final state = await setup();
      for (final entry in const {
        'pairing': '请确认系统蓝牙配对',
        'pairingFailed': '蓝牙配对未完成，请确认系统提示',
        'bluetoothOff': '蓝牙已关闭，打开后自动连接',
        'connecting': '正在连接戒指',
        'waiting': '等待戒指靠近，靠近后会自动连接',
      }.entries) {
        state.ring.source.add(
          WearableEvent(
            type: 'recoveryState',
            payload: {'status': entry.key, 'deviceId': _Ring.id},
          ),
        );
        await _settle();
        expect(state.controller.wearableRecoveryMessage, entry.value);
        expect(state.controller.isWearableRecovering, isTrue);
        expect(state.controller.connectedDevice, isNull);
      }
    },
  );

  test(
    'another or missing target cannot replace the saved recovery state',
    () async {
      final state = await setup();
      final message = state.controller.wearableRecoveryMessage;
      for (final id in ['qring:other-synthetic-ring', null]) {
        state.ring.source.add(
          WearableEvent(
            type: 'recoveryState',
            payload: {'status': 'pairing', 'deviceId': id},
          ),
        );
        await _settle();
        expect(state.controller.wearableRecoveryMessage, message);
      }
    },
  );

  test(
    'late pairing state cannot turn a ready ring back into recovery',
    () async {
      final state = await setup();
      await state.controller.connectDevice(_Ring.device);
      state.ring.source.add(
        const WearableEvent(
          type: 'recoveryState',
          payload: {'status': 'pairing', 'deviceId': _Ring.id},
        ),
      );
      await _settle();
      expect(state.controller.deviceState, DeviceConnectionState.ready);
      expect(state.controller.isWearableRecovering, isFalse);
      expect(state.controller.wearableRecoveryMessage, isNull);
    },
  );

  test(
    'legacy binding is visible but never promises or starts automatic recovery',
    () async {
      final state = await setup(legacy: true);
      expect(state.controller.rememberedDevice?.id, _Ring.id);
      expect(state.controller.isWearableRecovering, isFalse);
      expect(state.controller.wearableRecoveryMessage, '保存的戒指需要确认，请点重新连接');
      expect(state.ring.restoreCount, 0);
      state.ring.source.add(
        WearableEvent(type: 'reconnected', payload: _Ring.device.toJson()),
      );
      state.ring.source.add(
        const WearableEvent(
          type: 'recoveryState',
          payload: {'status': 'waiting', 'deviceId': _Ring.id},
        ),
      );
      await _settle();
      expect(state.controller.connectedDevice, isNull);
      expect(state.controller.isWearableRecovering, isFalse);
      await state.controller.handleAppResumed();
      expect(state.ring.restoreCount, 0);
      expect(state.controller.wearableRecoveryMessage, '保存的戒指需要确认，请点重新连接');
    },
  );

  test(
    'legacy successful explicit confirmation enables later automatic recovery',
    () async {
      final state = await setup(legacy: true);
      await state.controller.reconnectDevice();
      expect(state.controller.connectedDevice?.id, _Ring.id);
      expect(state.controller.wearableRecoveryMessage, isNull);
      state.ring.source.add(
        const WearableEvent(
          type: 'disconnected',
          payload: {'deviceId': _Ring.id},
        ),
      );
      await _settle();
      expect(state.controller.isWearableRecovering, isTrue);
      expect(state.ring.restoreCount, 1);
      expect(state.controller.wearableRecoveryMessage, contains('靠近后会自动连接'));
    },
  );

  test(
    'legacy failed explicit handshake still requires manual confirmation',
    () async {
      final state = await setup(legacy: true);
      (state.ring as _LegacyRing).failHandshake = true;
      await state.controller.reconnectDevice();
      expect(state.controller.connectedDevice, isNull);
      expect(state.controller.isWearableRecovering, isFalse);
      expect(state.controller.wearableRecoveryMessage, '保存的戒指需要确认，请点重新连接');
      expect(state.ring.restoreCount, 0);
    },
  );

  test('the visible reconnect action drains then freshly connects', () async {
    final state = await setup();
    await state.controller.connectDevice(_Ring.device);
    await state.controller.reconnectDevice();
    expect(
      state.ring.operations,
      containsAllInOrder(['connect', 'disconnect', 'prepare', 'connect']),
    );
    expect(state.controller.connectedDevice?.id, _Ring.id);
    expect(state.controller.rememberedDevice?.id, _Ring.id);
    expect(state.ring.forgotten, isFalse);
  });

  test(
    'confirmed direct reconnect waits for real native completion without scanning',
    () async {
      final ring = _DirectRing();
      final state = await setup(providedRing: ring);
      await state.controller.connectDevice(_Ring.device);
      ring.operations.clear();
      await state.controller.reconnectDevice();
      expect(ring.operations, ['disconnect', 'direct']);
      expect(ring.expectedId, _Ring.id);
      expect(state.controller.connectedDevice, isNull);
      expect(state.controller.isWearableRecovering, isTrue);
      expect(state.controller.deviceState, DeviceConnectionState.disconnected);
      ring.source.add(
        WearableEvent(type: 'reconnected', payload: _Ring.device.toJson()),
      );
      await _settle();
      expect(state.controller.connectedDevice?.id, _Ring.id);
      expect(state.controller.deviceState, DeviceConnectionState.ready);
      expect(ring.forgotten, isFalse);
    },
  );

  test(
    'unconfirmed direct binding preserves explicit prepare and handshake',
    () async {
      final ring = _DirectRing()..eligible = false;
      final state = await setup(providedRing: ring);
      await state.controller.reconnectDevice();
      expect(ring.operations, ['disconnect', 'prepare', 'connect']);
      expect(ring.expectedId, isNull);
      expect(state.controller.connectedDevice?.id, _Ring.id);
    },
  );

  test(
    'unsupported direct recovery falls back without pretending it connected',
    () async {
      final ring = _DirectRing()..directSupported = false;
      final state = await setup(providedRing: ring);
      await state.controller.reconnectDevice();
      expect(ring.operations, ['disconnect', 'direct', 'prepare', 'connect']);
      expect(state.controller.deviceState, DeviceConnectionState.ready);
    },
  );

  test(
    'concurrent reconnect and app restore share the in-flight direct operation',
    () async {
      final ring = _DirectRing()..directPending = Completer<void>();
      final state = await setup(providedRing: ring);
      ring.operations.clear();
      final first = state.controller.reconnectDevice();
      await ring.directStarted.future;
      final second = state.controller.reconnectDevice();
      final restoring = state.controller.restoreWearableConnection();
      expect(state.controller.connectedDevice, isNull);
      ring.directPending!.complete();
      await Future.wait([first, second, restoring]);
      expect(ring.operations, ['disconnect', 'direct']);
      expect(state.controller.isWearableRecovering, isTrue);
    },
  );

  test('unbind clears the saved target and rejects a late reconnect', () async {
    final state = await setup();
    await state.controller.connectDevice(_Ring.device);
    await state.controller.unbindDevice();
    state.ring.source.add(
      WearableEvent(type: 'reconnected', payload: _Ring.device.toJson()),
    );
    await _settle();
    expect(state.ring.forgotten, isTrue);
    expect(state.controller.rememberedDevice, isNull);
    expect(state.controller.connectedDevice, isNull);
    expect(state.controller.isWearableRecovering, isFalse);
  });

  test(
    'double reconnect taps share one native disconnect and handshake',
    () async {
      final state = await setup();
      await state.controller.connectDevice(_Ring.device);
      state.ring.delayedDisconnect = Completer<void>();
      final first = state.controller.reconnectDevice();
      await state.ring.disconnectStarted.future;
      expect(state.controller.isDeviceReconnecting, isTrue);
      final second = state.controller.reconnectDevice();
      await _settle();
      expect(
        state.ring.operations.where((value) => value == 'disconnect').length,
        1,
      );
      state.ring.delayedDisconnect!.complete();
      await Future.wait([first, second]);
      expect(state.controller.isDeviceReconnecting, isFalse);
      expect(
        state.ring.operations.where((value) => value == 'connect').length,
        2,
      );
      expect(state.controller.deviceState, DeviceConnectionState.ready);
    },
  );

  test(
    'native disconnect failure does not escape or permanently suspend reconnect',
    () async {
      final state = await setup();
      await state.controller.connectDevice(_Ring.device);
      state.ring.failDisconnect = true;
      await state.controller.reconnectDevice();
      expect(state.controller.connectedDevice, isNull);
      expect(state.controller.isDeviceReconnecting, isFalse);
      expect(state.controller.rememberedDevice?.id, _Ring.id);
      expect(state.controller.wearableRecoveryMessage, contains('结束上次连接'));
      state.ring.failDisconnect = false;
      await state.controller.reconnectDevice();
      expect(state.controller.connectedDevice?.id, _Ring.id);
      expect(state.controller.isWearableRecovering, isFalse);
      expect(
        state.ring.operations.where((value) => value == 'connect').length,
        2,
      );
    },
  );

  test(
    'search suspends recovery and leaving it resumes the saved target',
    () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      final state = await setup();
      final restores = state.ring.restoreCount;
      await state.controller.scanDevices();
      state.ring.source.add(
        WearableEvent(type: 'reconnected', payload: _Ring.device.toJson()),
      );
      await _settle();
      expect(state.controller.connectedDevice, isNull);
      expect(state.ring.restoreCount, restores);
      await state.controller.stopDeviceScan();
      await _settle();
      expect(state.ring.restoreCount, greaterThan(restores));
      expect(state.controller.isWearableRecovering, isTrue);
    },
  );
}

Future<void> _settle() async {
  for (var index = 0; index < 8; index++) {
    await Future<void>.delayed(Duration.zero);
  }
}

class _Api extends Fake implements SaydianApi {
  @override
  Future<List<Map<String, Object?>>> getArticles() async => const [];
}

class _Ring extends Fake
    implements
        WearableBridge,
        WearableConnectionRecoveryBridge,
        WearableBindingManagementBridge {
  static const id = 'qring:11111111-2222-4333-8444-555555555555';
  static const device = DeviceInfo(id: id, name: 'R21');
  final source = StreamController<WearableEvent>.broadcast();
  final operations = <String>[];
  final contexts = <String?>[];
  bool forgotten = false;
  int restoreCount = 0;
  bool failDisconnect = false;
  Completer<List<HealthRecord>>? history;
  Completer<void>? delayedDisconnect;
  final disconnectStarted = Completer<void>();
  @override
  Stream<WearableEvent> get events => source.stream;
  @override
  Future<void> setRecoveryContext({
    required String? ownerKey,
    required WearableUserProfile profile,
  }) async {
    contexts.add(ownerKey);
  }

  @override
  Future<DeviceInfo?> readRememberedDevice() async => forgotten ? null : device;
  @override
  Future<DeviceInfo?> prepareRememberedDevice() async {
    operations.add('prepare');
    return forgotten ? null : device;
  }

  @override
  Future<void> forgetRememberedDevice() async {
    operations.add('forget');
    forgotten = true;
  }

  @override
  Future<DeviceInfo?> restoreConnection({
    required WearableUserProfile profile,
  }) async {
    restoreCount++;
    return null;
  }

  @override
  Future<List<DeviceInfo>> scanDevices() async => const [];
  @override
  Future<void> stopScan() async {}
  @override
  Future<void> connect(
    String deviceId, {
    required WearableUserProfile profile,
  }) async {
    operations.add('connect');
  }

  @override
  Future<void> disconnect() async {
    operations.add('disconnect');
    if (!disconnectStarted.isCompleted) disconnectStarted.complete();
    if (failDisconnect) throw StateError('native disconnect failed');
    await delayedDisconnect?.future;
  }

  @override
  Future<DeviceCapabilities> getCapabilities() async =>
      const DeviceCapabilities(metrics: {});
  @override
  Future<List<HealthRecord>> syncHealthData({String? cursor}) async =>
      history == null ? const [] : await history!.future;
  @override
  Future<List<SportRecord>> readSportRecords() async => const [];
}

class _PolledRing extends _Ring implements WearableDeviceDetailsBridge {
  Completer<DeviceInfo?>? details;
  int polls = 0;
  @override
  Future<DeviceInfo?> getConnectedDeviceDetails() async {
    polls++;
    return details == null ? _Ring.device : await details!.future;
  }
}

class _WatchRing extends _Ring {
  int reads = 0;
  @override
  Future<List<HealthRecord>> syncHealthData({String? cursor}) {
    reads++;
    return super.syncHealthData(cursor: cursor);
  }
}

class _LegacyRing extends _Ring
    implements WearableRememberedRecoveryEligibilityBridge {
  bool confirmed = false;
  bool failHandshake = false;
  @override
  Future<bool> canAutomaticallyRecoverRememberedDevice() async => confirmed;
  @override
  Future<void> connect(
    String deviceId, {
    required WearableUserProfile profile,
  }) async {
    if (failHandshake) throw StateError('legacy handshake failed');
    await super.connect(deviceId, profile: profile);
    confirmed = true;
  }
}

class _CoolWearRetryRing extends _Ring {
  DeviceInfo? restorationResult;
  static const saved = DeviceInfo(
    id: 'coolwear:AA:BB:CC:DD:EE:FF',
    name: 'SD-RING-R7 Ultra',
  );
  @override
  Future<DeviceInfo?> readRememberedDevice() async => saved;
  @override
  Future<DeviceInfo?> restoreConnection({
    required WearableUserProfile profile,
  }) async {
    restoreCount++;
    return restorationResult;
  }
}

class _DirectRing extends _Ring
    implements
        WearableDirectRememberedRecoveryBridge,
        WearableRememberedRecoveryEligibilityBridge {
  bool eligible = true;
  bool directSupported = true;
  String? expectedId;
  Completer<void>? directPending;
  final directStarted = Completer<void>();
  @override
  Future<bool> canAutomaticallyRecoverRememberedDevice() async => eligible;
  @override
  Future<({bool started, DeviceInfo? device})> restoreRememberedDeviceDirectly({
    required String expectedDeviceId,
    required WearableUserProfile profile,
  }) async {
    operations.add('direct');
    expectedId = expectedDeviceId;
    if (!directStarted.isCompleted) directStarted.complete();
    await directPending?.future;
    return (started: directSupported, device: null);
  }
}
