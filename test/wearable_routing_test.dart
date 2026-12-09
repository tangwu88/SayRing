import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saydian_app/domain/models.dart';
import 'package:saydian_app/domain/wearable_sync_result.dart';
import 'package:saydian_app/services/wearable_bridge.dart';
import 'package:saydian_app/services/wearable_routing.dart';

void main() {
  test(
    'W9 series routes manual BLE events to the exact active operation',
    () async {
      final provider = _VeepooWatchMeasurementBridge();
      final bridge = RoutedWearableBridge(veepoo: provider);
      addTearDown(provider.emitter.close);
      addTearDown(bridge.dispose);
      final supported = await bridge.scanDevices();
      await bridge.connect(supported.single.id, profile: _profile);
      final events = <WearableEvent>[];
      final subscription = bridge.events.listen(events.add);
      addTearDown(subscription.cancel);

      const metric = HealthMetric.ecg;
      await bridge.startMeasurement(metric);
      final first = provider.commands.single;
      expect(first, (metric: metric, target: 'target', id: 1, start: true));
      await bridge.stopMeasurement(metric);
      expect(provider.commands.last, (
        metric: metric,
        target: 'target',
        id: 1,
        start: false,
      ));
      await bridge.startMeasurement(metric);
      final second = provider.commands.last;
      expect(second.id, isNot(first.id));

      void send(
        int id, {
        String device = 'veepoo:target',
        String type = 'measurementProgress',
      }) {
        provider.emitter.add(
          WearableEvent(
            type: type,
            payload: {
              'metric': metric.wireName,
              'deviceId': device,
              'w9MeasurementId': id,
            },
          ),
        );
      }

      send(first.id);
      send(second.id, device: 'veepoo:another');
      send(second.id);
      await pumpEventQueue();
      expect(events.map((event) => event.payload['w9MeasurementId']), [
        second.id,
      ]);

      send(second.id, type: 'error');
      await pumpEventQueue();
      expect(events.last.type, 'error');
      await bridge.startMeasurement(metric);
      final third = provider.commands.last;
      send(second.id, type: 'error');
      send(third.id);
      await pumpEventQueue();
      expect(events.map((event) => event.payload['w9MeasurementId']), [
        second.id,
        second.id,
        third.id,
      ]);
    },
  );

  for (final entry in const {
    'R8': WearableTransport.qring,
    'R8 Pro': WearableTransport.qring,
    'R21': WearableTransport.qring,
    'R22': WearableTransport.qring,
    'R7C': WearableTransport.qring,
    'R7': WearableTransport.coolwear,
    'R7y': WearableTransport.coolwear,
    'R7 Pro': WearableTransport.coolwear,
    'R7 Ultra': WearableTransport.coolwear,
    'HR05': WearableTransport.coolwear,
  }.entries) {
    test(
      '${entry.key} remains on the original ring transport even when reported by U19 discovery',
      () async {
        final ring = DeviceInfo(id: 'ring-01', name: entry.key);
        final original = _FakeWearableBridge(
          scanned: [ring],
          connectedDetails: ring,
        );
        final watch = _FakeWearableBridge(
          scanned: [
            ring,
            const DeviceInfo(id: 'watch-01', name: 'U19S'),
          ],
        );
        final bridge = RoutedWearableBridge(
          qring: entry.value == WearableTransport.qring ? original : null,
          coolwear: entry.value == WearableTransport.coolwear ? original : null,
          urion: watch,
        );
        addTearDown(bridge.dispose);
        final events = <WearableEvent>[];
        final subscription = bridge.events.listen(events.add);
        addTearDown(subscription.cancel);
        watch.scanResult = Completer<List<DeviceInfo>>();
        final scan = bridge.scanDevices();
        await pumpEventQueue();
        watch.emitScan(ring);
        await pumpEventQueue();
        expect(
          events.where((e) => e.payload['id'] == 'urion:ring-01'),
          isEmpty,
        );
        watch.scanResult!.complete(watch.scanned);
        final found = await scan;
        expect(found.map((d) => d.id), contains('${entry.value.name}:ring-01'));
        expect(found.map((d) => d.id), isNot(contains('urion:ring-01')));
        expect(found.map((d) => d.id), contains('urion:watch-01'));
        await bridge.connect('${entry.value.name}:ring-01', profile: _profile);
        await bridge.startMeasurement(HealthMetric.heartRate);
        expect(original.measurementCalls, [HealthMetric.heartRate]);
        expect(watch.connectCalls, isEmpty);
        expect(watch.measurementCalls, isEmpty);
        expect(
          WearableDeviceClassifier.transportFor('${entry.key}_U19'),
          entry.value,
        );
      },
    );
  }

  for (final name in ['R8', 'R7 Ultra', 'HR05']) {
    test('incorrect U19 cache for $name is not adopted or erased', () async {
      final saved = SavedWearableBinding(
        WearableTransport.urion,
        'ring-01',
        deviceName: name,
        ownerKey: 'owner',
      );
      final preference = _MemoryBoundPreference(saved);
      final native = _FakeWearableBridge(scanned: const []);
      final bridge = RoutedWearableBridge(
        urion: native,
        preferenceStore: preference,
        requireOwnerScopedBinding: true,
        restoreOnlyBoundDevice: true,
      );
      addTearDown(bridge.dispose);
      await bridge.setRecoveryContext(ownerKey: 'owner', profile: _profile);
      expect(await bridge.readRememberedDevice(), isNull);
      expect(await bridge.canAutomaticallyRecoverRememberedDevice(), isFalse);
      expect(native.connectCalls, isEmpty);
      expect(preference.binding, same(saved));
    });
  }

  test(
    'U19 routing retains watch source, pressure pair and daily provenance',
    () async {
      const watch = DeviceInfo(id: 'watch-01', name: 'U19S');
      final native = _FakeWearableBridge(
        scanned: const [watch],
        connectedDetails: watch,
      );
      final bridge = RoutedWearableBridge(urion: native);
      addTearDown(bridge.dispose);
      await bridge.scanDevices();
      await bridge.connect('urion:watch-01', profile: _profile);
      final at = DateTime.utc(2026, 11, 10);
      native.history = [
        HealthRecord(
          id: 'bp',
          deviceId: watch.id,
          metric: HealthMetric.bloodPressure,
          values: const {'systolic': 120, 'diastolic': 80, 'pulse': 65},
          unit: 'mmHg',
          measuredAt: at,
          firmwareVersion: 'verified-fw',
          timezone: '+08:00',
          quality: 'valid',
          source: MeasurementSource.wearable,
          rawVersion: 1,
          sourceDeviceCategory: 'watch',
          sourceVendor: 'urion',
        ),
        HealthRecord(
          id: 'steps',
          deviceId: watch.id,
          metric: HealthMetric.steps,
          values: const {'value': 52},
          unit: '步',
          measuredAt: at,
          firmwareVersion: 'verified-fw',
          timezone: '+08:00',
          quality: 'valid',
          source: MeasurementSource.wearable,
          rawVersion: 1,
          provenance: const {
            'timePrecision': 'day',
            'aggregationLocalDate': '2026-11-10',
          },
        ),
      ];
      final result = await bridge.syncHealthData();
      expect(
        result.every(
          (record) =>
              record.sourceDeviceCategory == 'watch' &&
              record.sourceVendor == 'urion',
        ),
        true,
      );
      expect(
        result.every((record) => record.deviceId == 'urion:watch-01'),
        true,
      );
      expect(result.first.values, native.history.first.values);
      expect(result.first.firmwareVersion, 'verified-fw');
      expect(result.last.provenance, native.history.last.provenance);
    },
  );
  test(
    'verified U19 provider keeps its custom name across saved recovery',
    () async {
      const watch = DeviceInfo(id: 'AA:BB:CC:DD:EE:01', name: 'Custom watch');
      final native = _FakeWearableBridge(
        scanned: const [watch],
        connectedDetails: watch,
      );
      final preference = _MemoryBoundPreference(null);
      final bridge = RoutedWearableBridge(
        urion: native,
        preferenceStore: preference,
        restoreOnlyBoundDevice: true,
        requireOwnerScopedBinding: true,
      );
      addTearDown(bridge.dispose);
      await bridge.setRecoveryContext(
        ownerKey: 'fixture-owner',
        profile: _profile,
      );
      final scanned = (await bridge.scanDevices()).single;
      expect(scanned.id, 'urion:AA:BB:CC:DD:EE:01');
      await bridge.connect(scanned.id, profile: _profile);
      expect(preference.binding?.transport, WearableTransport.urion);
      expect((await bridge.readRememberedDevice())?.name, 'Custom watch');
      expect(await bridge.canAutomaticallyRecoverRememberedDevice(), isTrue);
      await bridge.disconnect();
      expect(
        (await bridge.restoreConnection(profile: _profile))?.id,
        scanned.id,
      );
    },
  );

  test(
    'routing preserves unknown RRI protocol evidence after scoping records',
    () async {
      final fixture = await _connectedCoolWearFixture();
      addTearDown(fixture.bridge.dispose);
      fixture.coolwear.history = WearableSyncResult(
        [],
        {'heart_rate': 'no_data'},
        protocolChecks: {'hrv'},
      );
      final result =
          await fixture.bridge.syncHealthData() as WearableSyncResult;
      expect(result.confirmedRanges, isTrue);
      expect(result.complete, isFalse);
      expect(result.protocolChecks, {'hrv'});
    },
  );
  test(
    'fresh native snapshot confirms binding without waiting for optional reads',
    () async {
      final native = _SnapshotBridge();
      final preference = _MemoryBoundPreference(null);
      final bridge = RoutedWearableBridge(
        qring: native,
        preferenceStore: preference,
      );
      addTearDown(bridge.dispose);
      final device = (await bridge.scanDevices()).single;
      await bridge.connect(device.id, profile: _profile);
      expect(native.snapshotCalls, 1);
      expect(native.optionalReads, 0);
      expect(preference.binding?.nativeIdentifier, 'ring-id');
      expect(preference.binding?.deviceName, 'R8');
    },
  );

  test(
    'bound recovery discovers only its saved target; new-device search stays full',
    () async {
      const target = DeviceInfo(id: 'AA:BB:CC:DD:EE:FF', name: 'R7 Pro');
      final native = _TargetDiscoveryBridge(target);
      final bridge = RoutedWearableBridge(
        coolwear: native,
        preferenceStore: _MemoryBoundPreference(
          const SavedWearableBinding(
            WearableTransport.coolwear,
            'AA:BB:CC:DD:EE:FF',
            deviceName: 'R7 Pro',
          ),
        ),
        restoreOnlyBoundDevice: true,
      );
      addTearDown(bridge.dispose);
      expect(
        (await bridge.restoreConnection(profile: _profile))?.id,
        'coolwear:AA:BB:CC:DD:EE:FF',
      );
      expect(native.targets, ['AA:BB:CC:DD:EE:FF']);
      expect(native.scanCalls, 0);
      expect(native.connectCalls, ['AA:BB:CC:DD:EE:FF']);
      await bridge.scanDevices();
      expect(native.scanCalls, 1);
      expect(native.targets, hasLength(1));
    },
  );

  test('target discovery cannot substitute a same-name ring', () async {
    final native = _TargetDiscoveryBridge(
      const DeviceInfo(id: '11:22:33:44:55:66', name: 'R7 Pro'),
    );
    final bridge = RoutedWearableBridge(
      coolwear: native,
      preferenceStore: _MemoryBoundPreference(
        const SavedWearableBinding(
          WearableTransport.coolwear,
          'AA:BB:CC:DD:EE:FF',
          deviceName: 'R7 Pro',
        ),
      ),
      restoreOnlyBoundDevice: true,
    );
    addTearDown(bridge.dispose);
    expect(await bridge.restoreConnection(profile: _profile), isNull);
    expect(native.connectCalls, isEmpty);
  });

  test('a canceled scan failure cannot stop its replacement round', () async {
    final firstReply = Completer<List<DeviceInfo>>();
    final nextReply = Completer<List<DeviceInfo>>();
    final native = _FakeWearableBridge(scanned: const [])
      ..scanResult = firstReply;
    final bridge = RoutedWearableBridge(qring: native);
    final first = bridge.scanDevices();
    await pumpEventQueue();
    await bridge.stopScan();
    final stops = native.stopScanCalls;
    native.scanResult = nextReply;
    final next = bridge.scanDevices();
    await pumpEventQueue();
    firstReply.completeError(PlatformException(code: 'QRING_SCAN_FAILED'));
    expect(await first, isEmpty);
    expect(native.stopScanCalls, stops);
    nextReply.complete([const DeviceInfo(id: 'ring', name: 'R22_C493')]);
    expect((await next).single.id, 'qring:ring');
    await bridge.dispose();
  });

  test(
    'overlapping scans share one round; stop rejects late results and allows retry',
    () async {
      final native = _FakeWearableBridge(scanned: const [])
        ..scanResult = Completer<List<DeviceInfo>>();
      final bridge = RoutedWearableBridge(qring: native);
      final events = <WearableEvent>[];
      final subscription = bridge.events.listen(events.add);
      final first = bridge.scanDevices();
      final same = bridge.scanDevices();
      expect(identical(first, same), isTrue);
      await pumpEventQueue();
      expect(native.scanCalls, 1);
      await bridge.stopScan();
      native.emitScan(const DeviceInfo(id: 'late', name: 'R22_C493'));
      native.scanResult!.complete([
        const DeviceInfo(id: 'late', name: 'R22_C493'),
      ]);
      expect(await first, isEmpty);
      await pumpEventQueue();
      expect(events, isEmpty);
      native.scanResult = null;
      expect(await bridge.scanDevices(), isEmpty);
      expect(native.scanCalls, 2);
      await subscription.cancel();
      await bridge.dispose();
    },
  );

  test(
    'scan failures are not reported as no nearby rings and the next scan can succeed',
    () async {
      final native = _FakeWearableBridge(
        scanned: const [DeviceInfo(id: 'ring', name: 'R22_C493')],
      )..scanError = PlatformException(code: 'QRING_SCAN_FAILED');
      final bridge = RoutedWearableBridge(qring: native);
      await expectLater(
        bridge.scanDevices(),
        throwsA(isA<PlatformException>()),
      );
      native.scanError = null;
      expect((await bridge.scanDevices()).single.id, 'qring:ring');
      await bridge.dispose();
    },
  );
  test(
    'vibrating models route consistently with explicit-prefix safeguards',
    () {
      for (final entry in {
        'R7 Pro': 'R7Pro',
        'r7 ultra': 'R7Ultra',
        'Hr05': 'HR05',
      }.entries) {
        expect(
          WearableDeviceClassifier.transportFor(entry.key),
          WearableTransport.coolwear,
          reason: entry.key,
        );
        expect(
          WearableDeviceClassifier.coolwearModelForName(entry.key),
          entry.value,
        );
      }
      for (final name in [
        'R8',
        'R8 Pro',
        'r8PRO',
        'SD-RING-r8_pro-123',
        'R8-Pro',
        'R8_Pro',
        'R8Pro-R21',
        'R8Pro-R8',
        'R8Protein',
        'R12-R8Pro',
        'R7C-R8 Pro',
      ]) {
        expect(
          WearableDeviceClassifier.transportFor(name),
          WearableTransport.qring,
        );
        expect(WearableDeviceClassifier.coolwearModelForName(name), isNull);
      }
      for (final name in ['HR05-R8', 'R8 Pro-HR05', 'R8Pro-K80', 'R8Pro-R7']) {
        expect(WearableDeviceClassifier.transportFor(name), isNull);
        expect(WearableDeviceClassifier.coolwearModelForName(name), isNull);
      }
    },
  );

  test(
    'production router forwards Vep native market and download only',
    () async {
      final vep = _NativeMarketBridge();
      final yuc = _NativeMarketBridge(name: 'YC Ring', id: 'fixture-yuc');
      final bridge = RoutedWearableBridge(
        veepoo: vep,
        yucheng: yuc,
        preferenceStore: _MemoryTransportPreference(),
      );
      await bridge.scanDevices();
      await bridge.connect('veepoo:fixture-watch', profile: _profile);
      expect(await bridge.getNativeWatchFaceCatalog(), isEmpty);
      expect(
        (await bridge.downloadNativeWatchFace('fixture-dial')).catalogId,
        'fixture-dial',
      );
      expect(vep.catalogCalls, 1);
      await bridge.connect('yucheng:fixture-yuc', profile: _profile);
      await expectLater(
        bridge.getNativeWatchFaceCatalog(),
        throwsA(isA<PlatformException>()),
      );
      expect(yuc.catalogCalls, 0);
    },
  );

  test(
    'late native market result is rejected after same-SDK reconnect',
    () async {
      final vep = _NativeMarketBridge()
        ..pending = Completer<List<NativeWatchFaceCatalogItem>>();
      final bridge = RoutedWearableBridge(
        veepoo: vep,
        yucheng: _FakeWearableBridge(scanned: const []),
        preferenceStore: _MemoryTransportPreference(),
      );
      await bridge.scanDevices();
      await bridge.connect('veepoo:fixture-watch', profile: _profile);
      final result = bridge.getNativeWatchFaceCatalog();
      final rejected = expectLater(
        result,
        throwsA(
          isA<PlatformException>().having(
            (error) => error.code,
            'code',
            'DEVICE_CHANGED',
          ),
        ),
      );
      await bridge.connect('veepoo:fixture-watch', profile: _profile);
      vep.pending!.complete([]);
      await rejected;
    },
  );

  test('routes ring name prefixes without guessing unknown devices', () {
    expect(
      WearableDeviceClassifier.transportFor(' YC Ring'),
      WearableTransport.yucheng,
    );
    expect(
      WearableDeviceClassifier.transportFor('yc-01'),
      WearableTransport.yucheng,
    );
    expect(
      WearableDeviceClassifier.transportFor('V Ring'),
      WearableTransport.veepoo,
    );
    expect(
      WearableDeviceClassifier.transportFor('tk-ring'),
      WearableTransport.veepoo,
    );
    expect(
      WearableDeviceClassifier.transportFor('D Ring'),
      WearableTransport.moyoung,
    );
    expect(
      WearableDeviceClassifier.transportFor('HR01'),
      WearableTransport.coolwear,
    );
    expect(
      WearableDeviceClassifier.transportFor('hr01-1'),
      WearableTransport.coolwear,
    );
    expect(
      WearableDeviceClassifier.transportFor(' hr05 '),
      WearableTransport.coolwear,
    );
    expect(
      WearableDeviceClassifier.transportFor(' sd-ring-r7ultra '),
      WearableTransport.coolwear,
    );
    expect(
      WearableDeviceClassifier.transportFor('Q_Ring 1024'),
      WearableTransport.qring,
    );
    expect(
      WearableDeviceClassifier.transportFor(' o_ring'),
      WearableTransport.qring,
    );
    expect(
      WearableDeviceClassifier.transportFor(' r22_c493'),
      WearableTransport.qring,
    );
    expect(
      WearableDeviceClassifier.transportFor('R22_C493 '),
      WearableTransport.qring,
    );
    for (final name in [
      'R2',
      'R21',
      ' r210 ',
      'R22_',
      'R22_C493_extra',
      'R22_Z493',
    ]) {
      expect(
        WearableDeviceClassifier.transportFor(name),
        WearableTransport.qring,
      );
    }
    expect(
      WearableDeviceClassifier.transportFor('R1'),
      WearableTransport.qring,
    );
    expect(
      WearableDeviceClassifier.transportFor('R3'),
      WearableTransport.qring,
    );
    expect(WearableDeviceClassifier.transportFor('Q Ring'), isNull);
    expect(WearableDeviceClassifier.transportFor('Oura Ring'), isNull);
    for (final name in [
      'HR010',
      'HR050',
      'HR05-unknown',
      'SD-RING-R7ULTRA-UNKNOWN',
    ]) {
      expect(
        WearableDeviceClassifier.transportFor(name),
        WearableTransport.coolwear,
      );
    }
    for (final name in [
      'W8',
      'SD-Watch-W8S',
      'w8_pro',
      'W8 Ultra-R',
      'W8-ultra 3B24',
      'W8 Plus 549D',
      'YC W8 Plus 549D',
      'W8 Pro Max',
    ]) {
      expect(
        WearableDeviceClassifier.transportFor(name),
        WearableTransport.yucheng,
        reason: name,
      );
    }
    for (final name in [
      'W9',
      'SD-Watch-W9',
      'sd_watch_w9s',
      'W9S ABCD',
      'SD-Watch-W9Pro',
      'W9 Pro',
      'sd_watch_w9_pro 12AB',
    ]) {
      expect(
        WearableDeviceClassifier.transportFor(name),
        WearableTransport.veepoo,
        reason: name,
      );
    }
    for (final name in [
      'W80',
      'W90',
      'UNKNOWN W9',
      'SD-Watch-W90',
      'W8 W9',
      'UNKNOWN W9 Pro',
      'SD-Watch-W9Pro Max',
      'W9Prose',
    ]) {
      final discovered = DeviceInfo.fromMap({'name': name});
      expect(
        WearableDeviceClassifier.transportFor(discovered.name),
        isNull,
        reason: name,
      );
    }
    expect(
      WearableDeviceClassifier.transportFor('Ring'),
      WearableTransport.qring,
    );
    expect(WearableDeviceClassifier.transportFor(''), isNull);
    expect(
      WearableDeviceClassifier.transportForScopedId(' yucheng:A1-B2 '),
      WearableTransport.yucheng,
    );
    expect(WearableDeviceClassifier.transportForScopedId('VEP:A1-B2'), isNull);
    expect(
      WearableDeviceClassifier.transportForScopedId('coolwear:A1-B2'),
      WearableTransport.coolwear,
    );
    expect(
      WearableDeviceClassifier.transportForScopedId('qring:A1-B2'),
      WearableTransport.qring,
    );
    expect(
      WearableDeviceClassifier.transportForScopedId('ring-without-scope'),
      isNull,
    );
  });

  test(
    'explicit QRing prefixes override LuckRing and unmatched R names fall back',
    () {
      for (final name in [
        'R12',
        'R18',
        'R20',
        'R21',
        'R22',
        ' r7c ',
        'R7C_123',
        'SD-RING-R7C',
        'YC-R7C',
        'R21-K80',
        'R12-HR01',
        'R7C-HR05',
        'R30',
        'R99',
        'Ring',
      ]) {
        expect(
          WearableDeviceClassifier.transportFor(name),
          WearableTransport.qring,
          reason: name,
        );
        expect(
          WearableDeviceClassifier.coolwearModelForName(name),
          isNull,
          reason: name,
        );
      }
      for (final name in [
        'R7',
        'R7Ultra',
        'SD-RING-R7 Ultra',
        'R7Pro',
        'K80',
        'HR01',
        'HR05',
      ]) {
        expect(
          WearableDeviceClassifier.transportFor(name),
          WearableTransport.coolwear,
          reason: name,
        );
      }
    },
  );

  test('user-confirmed model markers match anywhere before SDK prefixes', () {
    for (final marker in ['R8', 'R21', 'R22']) {
      for (final name in [
        marker,
        ' sd-$marker-123 ',
        'yc-${marker.toLowerCase()}',
      ]) {
        expect(
          WearableDeviceClassifier.transportFor(name),
          WearableTransport.qring,
          reason: name,
        );
      }
    }
    for (final marker in ['R7', 'K80', 'HR01', 'HR05']) {
      for (final name in [
        marker,
        ' sd-$marker-123 ',
        'Q_${marker.toLowerCase()}',
      ]) {
        expect(
          WearableDeviceClassifier.transportFor(name),
          WearableTransport.coolwear,
          reason: name,
        );
      }
    }
    for (final name in ['R8-R7', 'YC-R21-K80', 'Q_R22-HR05', 'unknown-R 8']) {
      expect(WearableDeviceClassifier.transportFor(name), isNull, reason: name);
    }
  });

  test('each confirmed model connects only through its selected SDK', () async {
    const families = {
      'prefix-r8-001': WearableTransport.qring,
      'YC-R21-002': WearableTransport.qring,
      'device-R22-003': WearableTransport.qring,
      'SD-RING-r8_pro-123': WearableTransport.qring,
      'Q_R7-004': WearableTransport.coolwear,
      'prefix-k80-005': WearableTransport.coolwear,
      'device-HR01-006': WearableTransport.coolwear,
      'V-HR05-007': WearableTransport.coolwear,
    };
    final scanned = [
      for (final name in families.keys) DeviceInfo(id: name, name: name),
      const DeviceInfo(id: 'ambiguous', name: 'R8-R7'),
    ];
    final qring = _FakeWearableBridge(scanned: scanned);
    final coolwear = _FakeWearableBridge(scanned: scanned);
    final veepoo = _FakeWearableBridge(scanned: scanned);
    final yucheng = _FakeWearableBridge(scanned: scanned);
    final bridge = RoutedWearableBridge(
      veepoo: veepoo,
      yucheng: yucheng,
      qring: qring,
      coolwear: coolwear,
      preferenceStore: _MemoryTransportPreference(),
    );
    addTearDown(bridge.dispose);

    final devices = await bridge.scanDevices();
    expect(devices, hasLength(families.length));
    for (final entry in families.entries) {
      final device = devices.singleWhere((item) => item.name == entry.key);
      expect(device.id, '${entry.value.name}:${entry.key}');
      await bridge.connect(device.id, profile: _profile);
      await bridge.startMeasurement(HealthMetric.heartRate);
    }
    expect(veepoo.connectCalls, isEmpty);
    expect(yucheng.connectCalls, isEmpty);
    expect(qring.connectCalls, families.keys.take(4).toList());
    expect(coolwear.connectCalls, families.keys.skip(4).toList());
    expect(qring.measurementCalls, hasLength(4));
    expect(coolwear.measurementCalls, hasLength(4));
  });

  test('scopes IDs without losing the vendor identifier', () {
    final routed = RoutedDevice.fromScan(
      transport: WearableTransport.yucheng,
      nativeIdentifier: 'A1-B2',
      name: 'YC Ring',
    );

    expect(routed.display.id, 'yucheng:A1-B2');
    expect(routed.nativeIdentifier, 'A1-B2');
    expect(routed.transport, WearableTransport.yucheng);
  });

  test('accepts a ring only from the SDK selected by its prefix', () async {
    final veepoo = _FakeWearableBridge(
      scanned: const [
        DeviceInfo(id: 'AA:01', name: 'YC Ring'),
        DeviceInfo(id: 'AA:02', name: 'V Ring'),
      ],
    );
    final yucheng = _FakeWearableBridge(
      scanned: const [
        DeviceInfo(id: 'IOS-UUID-01', name: 'YC Ring'),
        DeviceInfo(id: 'IOS-UUID-02', name: 'V Ring'),
      ],
    );
    final bridge = RoutedWearableBridge(veepoo: veepoo, yucheng: yucheng);

    final devices = await bridge.scanDevices();

    expect(devices.map((item) => item.id), contains('yucheng:IOS-UUID-01'));
    expect(devices.map((item) => item.id), isNot(contains('veepoo:AA:01')));
    expect(devices.map((item) => item.id), contains('veepoo:AA:02'));
    expect(
      devices.map((item) => item.id),
      isNot(contains('yucheng:IOS-UUID-02')),
    );
  });

  test('locks every later operation to the transport that connected', () async {
    final veepoo = _FakeWearableBridge(scanned: const []);
    final yucheng = _FakeWearableBridge(
      scanned: const [DeviceInfo(id: 'YC-1', name: 'YC Ring')],
    );
    final bridge = RoutedWearableBridge(veepoo: veepoo, yucheng: yucheng);

    await bridge.scanDevices();
    await bridge.connect('yucheng:YC-1', profile: _profile);
    await bridge.startMeasurement(HealthMetric.heartRate);

    expect(yucheng.connectCalls, ['YC-1']);
    expect(yucheng.measurementCalls, [HealthMetric.heartRate]);
    expect(veepoo.connectCalls, isEmpty);
    expect(veepoo.measurementCalls, isEmpty);
  });

  test(
    'switching transport retires non-exact recovery before new connect',
    () async {
      final fixture = await _connectedCoolWearFixture();
      final bridge = fixture.bridge;
      addTearDown(bridge.dispose);
      final oldBinding = fixture.preference.binding;
      final events = <WearableEvent>[];
      final subscription = bridge.events.listen(events.add);
      addTearDown(subscription.cancel);
      fixture.coolwear.disconnectResult = Completer<void>();

      final switching = bridge.connect('qring:QR-A', profile: _profile);
      await pumpEventQueue();
      expect(fixture.coolwear.disconnectCalls, 1);
      expect(fixture.qring.connectCalls, isEmpty);
      expect(fixture.preference.binding, same(oldBinding));

      // 普通断开不解绑；旧 SDK 在退出期间的断开/恢复不能夺回路由归属。
      fixture.coolwear.emit(
        const WearableEvent(type: 'disconnected', payload: {}),
      );
      fixture.coolwear.emit(
        const WearableEvent(
          type: 'reconnected',
          payload: {'id': 'CW-1', 'name': 'R7 Ultra'},
        ),
      );
      await pumpEventQueue();
      expect(events, isEmpty);
      fixture.coolwear.disconnectResult!.complete();
      await switching;
      expect(fixture.qring.connectCalls, ['QR-A']);
      expect(fixture.preference.binding?.nativeIdentifier, 'QR-A');
      expect(fixture.preference.binding?.ownerKey, 'owner-a');

      fixture.coolwear.emit(
        const WearableEvent(type: 'disconnected', payload: {}),
      );
      fixture.qring.emit(
        const WearableEvent(
          type: 'deviceDetails',
          payload: {'id': 'QR-A', 'name': 'R8', 'battery': 80},
        ),
      );
      await pumpEventQueue();
      expect(events.map((event) => event.type), ['deviceDetails']);
      expect(events.single.payload['id'], 'qring:QR-A');
      await bridge.startMeasurement(HealthMetric.heartRate);
      expect(fixture.qring.measurementCalls, [HealthMetric.heartRate]);
    },
  );

  test('same transport reconnect does not retire its non-exact SDK', () async {
    final fixture = await _connectedCoolWearFixture();
    addTearDown(fixture.bridge.dispose);
    final events = <WearableEvent>[];
    final subscription = fixture.bridge.events.listen(events.add);
    addTearDown(subscription.cancel);
    fixture.coolwear.emit(
      const WearableEvent(
        type: 'reconnected',
        payload: {'id': 'CW-1', 'name': 'R7 Ultra'},
      ),
    );
    await pumpEventQueue();
    expect(events.single.type, 'reconnected');
    expect(events.single.payload['id'], 'coolwear:CW-1');
    expect(fixture.coolwear.disconnectCalls, 0);
    await fixture.bridge.connect('coolwear:CW-1', profile: _profile);
    expect(fixture.coolwear.disconnectCalls, 0);
    expect(fixture.coolwear.connectCalls, ['CW-1', 'CW-1']);
    expect(fixture.preference.binding?.nativeIdentifier, 'CW-1');
  });

  test(
    'timed-out transport shutdown keeps its native barrier until completion',
    () async {
      final fixture = await _connectedCoolWearFixture(
        recoveryOperationTimeout: const Duration(milliseconds: 10),
      );
      addTearDown(fixture.bridge.dispose);
      final oldBinding = fixture.preference.binding;
      fixture.coolwear.disconnectResult = Completer<void>();
      await expectLater(
        fixture.bridge.connect('qring:QR-A', profile: _profile),
        throwsA(isA<TimeoutException>()),
      );
      expect(fixture.qring.connectCalls, isEmpty);
      expect(fixture.preference.binding, same(oldBinding));
      await expectLater(
        fixture.bridge.connect('coolwear:CW-1', profile: _profile),
        throwsA(
          isA<PlatformException>().having(
            (error) => error.code,
            'code',
            'RECOVERY_PENDING',
          ),
        ),
      );
      expect(fixture.coolwear.disconnectCalls, 1);
      expect(fixture.coolwear.connectCalls, ['CW-1']);
      fixture.coolwear.disconnectResult!.complete();
      await pumpEventQueue();
      await fixture.bridge.connect('coolwear:CW-1', profile: _profile);
      expect(fixture.coolwear.connectCalls, ['CW-1', 'CW-1']);
      expect(fixture.preference.binding?.nativeIdentifier, 'CW-1');
    },
  );

  test('explicit disconnect cancels a waiting transport switch', () async {
    final fixture = await _connectedCoolWearFixture();
    addTearDown(fixture.bridge.dispose);
    final oldBinding = fixture.preference.binding;
    fixture.coolwear.disconnectResult = Completer<void>();
    final switching = fixture.bridge.connect('qring:QR-A', profile: _profile);
    await pumpEventQueue();
    expect(fixture.coolwear.disconnectCalls, 1);
    await fixture.bridge.disconnect();
    fixture.coolwear.disconnectResult!.complete();
    await switching;
    expect(fixture.qring.connectCalls, isEmpty);
    expect(fixture.preference.binding, same(oldBinding));
  });

  for (final nextOwner in <String?>['owner-b', null]) {
    test(
      'transport switch cannot continue after owner becomes $nextOwner',
      () async {
        final fixture = await _connectedCoolWearFixture();
        addTearDown(fixture.bridge.dispose);
        final oldBinding = fixture.preference.binding;
        fixture.coolwear.disconnectResult = Completer<void>();
        final switching = fixture.bridge.connect(
          'qring:QR-A',
          profile: _profile,
        );
        await pumpEventQueue();
        expect(fixture.coolwear.disconnectCalls, 1);
        await fixture.bridge.setRecoveryContext(
          ownerKey: nextOwner,
          profile: _profile,
        );
        fixture.coolwear.disconnectResult!.complete();
        await switching;
        expect(fixture.qring.connectCalls, isEmpty);
        expect(fixture.preference.binding, same(oldBinding));
      },
    );
  }

  test(
    'late transport shutdown cannot replace a newer selected target',
    () async {
      final fixture = await _connectedCoolWearFixture();
      addTearDown(fixture.bridge.dispose);
      fixture.coolwear.disconnectResult = Completer<void>();
      final switching = fixture.bridge.connect('qring:QR-A', profile: _profile);
      await pumpEventQueue();
      expect(fixture.coolwear.disconnectCalls, 1);
      await fixture.bridge.connect('qring:QR-B', profile: _profile);
      expect(fixture.preference.binding?.nativeIdentifier, 'QR-B');
      fixture.coolwear.disconnectResult!.complete();
      await switching;
      expect(fixture.qring.connectCalls, ['QR-B']);
      expect(fixture.preference.binding?.nativeIdentifier, 'QR-B');
      await fixture.bridge.startMeasurement(HealthMetric.heartRate);
      expect(fixture.qring.measurementCalls, [HealthMetric.heartRate]);
    },
  );

  test(
    'failed old transport shutdown preserves binding and blocks switching',
    () async {
      final fixture = await _connectedCoolWearFixture();
      addTearDown(fixture.bridge.dispose);
      final oldBinding = fixture.preference.binding;
      fixture.coolwear.disconnectError = PlatformException(code: 'STOP_FAILED');
      await expectLater(
        fixture.bridge.connect('qring:QR-A', profile: _profile),
        throwsA(
          isA<PlatformException>().having(
            (error) => error.code,
            'code',
            'STOP_FAILED',
          ),
        ),
      );
      expect(fixture.coolwear.disconnectCalls, 1);
      expect(fixture.qring.connectCalls, isEmpty);
      expect(fixture.preference.binding, same(oldBinding));
    },
  );

  test('hides a Yucheng-prefix ring returned only by Veepoo', () async {
    final bridge = RoutedWearableBridge(
      veepoo: _FakeWearableBridge(
        scanned: const [DeviceInfo(id: 'YC-1', name: 'YC Ring')],
      ),
      yucheng: _FakeWearableBridge(scanned: const []),
    );

    expect(await bridge.scanDevices(), isEmpty);
  });

  test('keeps V and TK prefix rings on the Veepoo transport', () async {
    final bridge = RoutedWearableBridge(
      veepoo: _FakeWearableBridge(
        scanned: const [
          DeviceInfo(id: 'V-1', name: 'V Ring 1001'),
          DeviceInfo(id: 'TK-1', name: 'TK Ring'),
        ],
      ),
      yucheng: _FakeWearableBridge(scanned: const []),
    );

    final devices = await bridge.scanDevices();

    expect(devices, hasLength(2));
    expect(devices.map((device) => device.id), contains('veepoo:V-1'));
    expect(devices.map((device) => device.id), contains('veepoo:TK-1'));
  });

  test('routes LuckRing names only through CoolWear', () async {
    final coolwear = _FakeWearableBridge(
      scanned: const [
        DeviceInfo(id: 'CW-1', name: 'HR01'),
        DeviceInfo(id: 'CW-5', name: 'HR05', model: 'HR05'),
        DeviceInfo(id: 'CW-7', name: 'SD-RING-R7Ultra', model: 'R7Ultra'),
      ],
    );
    final bridge = RoutedWearableBridge(
      veepoo: _FakeWearableBridge(
        scanned: const [
          DeviceInfo(id: 'VP-1', name: 'HR01'),
          DeviceInfo(id: 'VP-5', name: 'HR05'),
          DeviceInfo(id: 'VP-7', name: 'SD-RING-R7Ultra'),
        ],
      ),
      yucheng: _FakeWearableBridge(scanned: const []),
      coolwear: coolwear,
      preferenceStore: _MemoryTransportPreference(),
    );

    final devices = await bridge.scanDevices();
    expect(devices.map((device) => device.id), [
      'coolwear:CW-1',
      'coolwear:CW-5',
      'coolwear:CW-7',
    ]);
    expect(
      devices.every((device) => device.sdkSource == WearableSdkSource.coolwear),
      isTrue,
    );

    await bridge.connect('coolwear:CW-7', profile: _profile);
    await bridge.startMeasurement(HealthMetric.heartRate);
    expect(coolwear.connectCalls, ['CW-7']);
    expect(coolwear.measurementCalls, [HealthMetric.heartRate]);
  });

  test('confirmed LuckRing models route only through CoolWear', () async {
    const names = ['hr01', 'hr05', 'k80', 'R7', 'R7y', 'R7Pro'];
    final coolwear = _FakeWearableBridge(
      scanned: [
        for (var i = 0; i < names.length; i++)
          DeviceInfo(id: 'CW-$i', name: names[i]),
      ],
    );
    final qring = _FakeWearableBridge(
      scanned: [
        for (var i = 0; i < names.length; i++)
          DeviceInfo(id: 'WRONG-$i', name: names[i]),
        const DeviceInfo(id: 'QR-1', name: 'R21_4F5F'),
      ],
    );
    final bridge = RoutedWearableBridge(
      veepoo: _FakeWearableBridge(scanned: const []),
      yucheng: _FakeWearableBridge(scanned: const []),
      coolwear: coolwear,
      qring: qring,
      preferenceStore: _MemoryTransportPreference(),
    );
    final devices = await bridge.scanDevices();
    expect(devices.length, 7);
    for (var i = 0; i < names.length; i++) {
      final device = devices.singleWhere((device) => device.name == names[i]);
      expect(device.id, 'coolwear:CW-$i');
      expect(device.sdkSource, WearableSdkSource.coolwear);
      await bridge.connect(device.id, profile: _profile);
    }
    expect(coolwear.connectCalls, [
      'CW-0',
      'CW-1',
      'CW-2',
      'CW-3',
      'CW-4',
      'CW-5',
    ]);
    expect(qring.connectCalls, isEmpty);
    expect(
      devices.singleWhere((device) => device.name == 'R21_4F5F').id,
      'qring:QR-1',
    );
  });

  test('CoolWear aliases preserve model boundaries and canonical model', () {
    const names = {
      'hr01': 'HR01',
      'hr05': 'HR05',
      'k80': 'K80',
      'R7': 'R7',
      'R7y': 'R7Y',
      ' r7Pro ': 'R7Pro',
      'HR05_4F5F': 'HR05',
      'HR05-1': 'HR05',
      'K80_ABCD': 'K80',
      'R7_1234': 'R7',
      'R7Y_A1B2': 'R7Y',
      'R7Pro_001122AABBCC': 'R7Pro',
      'R7Pro_00:11:22:AA:BB:CC': 'R7Pro',
    };
    for (final entry in names.entries) {
      expect(
        WearableDeviceClassifier.coolwearModelForName(entry.key),
        entry.value,
      );
      expect(
        WearableDeviceClassifier.transportFor(entry.key),
        WearableTransport.coolwear,
      );
    }
    for (final name in [
      'K800',
      'K80Pro',
      'R70',
      'R7Y2',
      'R7Pro2',
      'R7Protein',
      'R7_',
      'R7_ABCZ',
      'R7Pro_123456789ABCDE',
      'HR050',
      'HR05-unknown',
      'Q_R7',
      'YC_R7',
      'SD-RING-R7Ultra',
    ]) {
      expect(WearableDeviceClassifier.coolwearModelForName(name), isNotNull);
      expect(
        WearableDeviceClassifier.transportFor(name),
        WearableTransport.coolwear,
      );
    }
    for (final name in ['', 'R8-R7', 'YC-R21-K80', 'HR01-R22']) {
      expect(WearableDeviceClassifier.coolwearModelForName(name), isNull);
      expect(
        WearableDeviceClassifier.transportFor(name),
        isNot(WearableTransport.coolwear),
      );
    }
  });

  test('routes Q_, O_ and R2 rings only through the QRing SDK', () async {
    final qring = _FakeWearableBridge(
      scanned: const [
        DeviceInfo(id: 'QR-1', name: 'Q_Ring'),
        DeviceInfo(id: 'OR-1', name: 'O_Ring'),
        DeviceInfo(id: 'R22-1', name: 'R22_C493'),
        DeviceInfo(id: 'R21-1', name: ' r21 '),
        DeviceInfo(id: 'WRONG-SDK', name: 'HR05'),
      ],
    );
    final bridge = RoutedWearableBridge(
      veepoo: _FakeWearableBridge(
        scanned: const [
          DeviceInfo(id: 'VP-1', name: 'Q_Ring'),
          DeviceInfo(id: 'R21-1', name: 'R21'),
        ],
      ),
      yucheng: _FakeWearableBridge(scanned: const []),
      qring: qring,
      preferenceStore: _MemoryTransportPreference(),
    );

    final devices = await bridge.scanDevices();
    expect(devices.map((device) => device.id), [
      'qring:QR-1',
      'qring:OR-1',
      'qring:R22-1',
      'qring:R21-1',
    ]);

    await bridge.connect('qring:R21-1', profile: _profile);
    await bridge.startMeasurement(HealthMetric.hrv);
    expect(qring.connectCalls, ['R21-1']);
    expect(qring.measurementCalls, [HealthMetric.hrv]);
  });

  test(
    'clears the saved QRing binding only after native unbind completes',
    () async {
      final preference = _MemoryBoundPreference(null);
      final qring = _FakeWearableBridge(
        scanned: const [DeviceInfo(id: 'QR-1', name: 'Q_Ring 1024')],
      )..disconnectResult = Completer<void>();
      final bridge = RoutedWearableBridge(
        veepoo: _FakeWearableBridge(scanned: const []),
        yucheng: _FakeWearableBridge(scanned: const []),
        qring: qring,
        preferenceStore: preference,
      );
      addTearDown(bridge.dispose);

      await bridge.scanDevices();
      await bridge.connect('qring:QR-1', profile: _profile);
      final disconnecting = bridge.disconnect();
      await pumpEventQueue();

      expect(qring.disconnectCalls, 1);
      expect(preference.binding?.nativeIdentifier, 'QR-1');

      qring.disconnectResult!.complete();
      await disconnecting;
      expect(preference.binding, isNull);
    },
  );

  test('keeps the QRing binding when native unbind fails', () async {
    final preference = _MemoryBoundPreference(null);
    final qring = _FakeWearableBridge(
      scanned: const [DeviceInfo(id: 'QR-1', name: 'Q_Ring 1024')],
    )..disconnectError = PlatformException(code: 'QRING_DISCONNECT_TIMEOUT');
    final bridge = RoutedWearableBridge(
      veepoo: _FakeWearableBridge(scanned: const []),
      yucheng: _FakeWearableBridge(scanned: const []),
      qring: qring,
      preferenceStore: preference,
    );
    addTearDown(bridge.dispose);

    await bridge.scanDevices();
    await bridge.connect('qring:QR-1', profile: _profile);
    await expectLater(
      bridge.disconnect(),
      throwsA(
        isA<PlatformException>().having(
          (error) => error.code,
          'code',
          'QRING_DISCONNECT_TIMEOUT',
        ),
      ),
    );

    expect(preference.binding?.nativeIdentifier, 'QR-1');
    await bridge.startMeasurement(HealthMetric.heartRate);
    expect(qring.measurementCalls, [HealthMetric.heartRate]);
  });

  test('lists an OS-bonded R22 only after explicit selection lookup', () async {
    final preference = _MemoryBoundPreference(null);
    final qring = _BondedQRingBridge(
      const DeviceInfo(
        id: 'AA:BB:CC:DD:EE:FF',
        name: 'R22_C493',
        hardwareAddress: 'AA:BB:CC:DD:EE:FF',
      ),
    );
    final bridge = RoutedWearableBridge(
      veepoo: _FakeWearableBridge(scanned: const []),
      yucheng: _FakeWearableBridge(scanned: const []),
      qring: qring,
      preferenceStore: preference,
      restoreOnlyBoundDevice: true,
    );
    addTearDown(bridge.dispose);

    expect(await bridge.scanDevices(), isEmpty);
    expect(preference.binding, isNull);

    final bonded = await bridge.listBondedDevicesForSelection();
    expect(bonded.single.id, 'qring:AA:BB:CC:DD:EE:FF');
    expect(qring.selectionLookupCalls, 1);
    expect(preference.binding, isNull);

    await bridge.connect(bonded.single.id, profile: _profile);
    expect(qring.connectCalls, ['AA:BB:CC:DD:EE:FF']);
    expect(preference.binding?.transport, WearableTransport.qring);
    expect(preference.binding?.nativeIdentifier, 'AA:BB:CC:DD:EE:FF');
    expect(preference.binding?.deviceName, 'R22_C493');
  });

  test(
    'lists and connects the exact remembered QRing only after explicit lookup',
    () async {
      final preference = _MemoryBoundPreference(
        const SavedWearableBinding(
          WearableTransport.qring,
          'AA:BB:CC:DD:EE:FF',
        ),
      );
      final qring = _BondedQRingBridge(
        null,
        remembered: const DeviceInfo(
          id: 'AA:BB:CC:DD:EE:FF',
          name: '上次连接的 QRing 戒指',
        ),
      );
      final bridge = RoutedWearableBridge(
        veepoo: _FakeWearableBridge(scanned: const []),
        yucheng: _FakeWearableBridge(scanned: const []),
        qring: qring,
        preferenceStore: preference,
        restoreOnlyBoundDevice: true,
      );
      addTearDown(bridge.dispose);

      expect(await bridge.scanDevices(), isEmpty);
      expect(qring.rememberedLookupCalls, isEmpty);

      final remembered = await bridge.listBondedDevicesForSelection();
      expect(remembered.single.id, 'qring:AA:BB:CC:DD:EE:FF');
      expect(qring.rememberedLookupCalls, ['AA:BB:CC:DD:EE:FF']);

      await bridge.connect(remembered.single.id, profile: _profile);
      expect(qring.connectCalls, ['AA:BB:CC:DD:EE:FF']);
    },
  );

  test(
    'iOS UUID recovery requires explicit selection, not auto adoption',
    () async {
      const uuid = '11111111-2222-4333-8444-555555555555';
      final preference = _MemoryBoundPreference(
        const SavedWearableBinding(
          WearableTransport.qring,
          uuid,
          deviceName: 'R21_TEST',
        ),
      );
      final qring = _BondedQRingBridge(
        null,
        remembered: const DeviceInfo(id: uuid, name: 'R21_TEST'),
      );
      final bridge = RoutedWearableBridge(
        veepoo: _FakeWearableBridge(scanned: const []),
        yucheng: _FakeWearableBridge(scanned: const []),
        qring: qring,
        preferenceStore: preference,
        restoreOnlyBoundDevice: true,
      );
      addTearDown(bridge.dispose);
      expect(await bridge.restoreConnection(profile: _profile), isNull);
      expect(qring.rememberedLookupCalls, isEmpty);
      final devices = await bridge.listBondedDevicesForSelection();
      expect(devices.single.id, 'qring:$uuid');
      expect(qring.connectCalls, isEmpty);
      await bridge.connect(devices.single.id, profile: _profile);
      expect(qring.connectCalls, [uuid]);
      expect(preference.binding?.nativeIdentifier, uuid);
    },
  );

  test('rejects remembered selection when native returns another id', () async {
    final qring = _BondedQRingBridge(
      null,
      remembered: const DeviceInfo(
        id: '11:22:33:44:55:66',
        name: '上次连接的 QRing 戒指',
      ),
    );
    final bridge = RoutedWearableBridge(
      veepoo: _FakeWearableBridge(scanned: const []),
      yucheng: _FakeWearableBridge(scanned: const []),
      qring: qring,
      preferenceStore: _MemoryBoundPreference(
        const SavedWearableBinding(
          WearableTransport.qring,
          'AA:BB:CC:DD:EE:FF',
          deviceName: 'R22_C493',
        ),
      ),
    );
    addTearDown(bridge.dispose);

    expect(await bridge.listBondedDevicesForSelection(), isEmpty);
    expect(qring.connectCalls, isEmpty);
  });

  test(
    'filters a non-QRing name returned by bonded selection lookup',
    () async {
      final bridge = RoutedWearableBridge(
        veepoo: _FakeWearableBridge(scanned: const []),
        yucheng: _FakeWearableBridge(scanned: const []),
        qring: _BondedQRingBridge(
          const DeviceInfo(id: 'AA:BB', name: 'V Ring'),
        ),
      );
      addTearDown(bridge.dispose);

      expect(await bridge.listBondedDevicesForSelection(), isEmpty);
    },
  );

  test(
    'restores only the saved QRing bond when it stops advertising',
    () async {
      final preference = _MemoryBoundPreference(
        const SavedWearableBinding(WearableTransport.qring, 'R22-1'),
      );
      final qring = _BondedQRingBridge(
        const DeviceInfo(id: 'R22-1', name: 'R22_C493'),
      );
      final bridge = RoutedWearableBridge(
        veepoo: _FakeWearableBridge(scanned: const []),
        yucheng: _FakeWearableBridge(scanned: const []),
        qring: qring,
        preferenceStore: preference,
        restoreOnlyBoundDevice: true,
      );
      addTearDown(bridge.dispose);

      expect(
        (await bridge.restoreConnection(profile: _profile))?.id,
        'qring:R22-1',
      );
      expect(qring.lookupCalls, ['R22-1']);
      expect(qring.connectCalls, ['R22-1']);
    },
  );

  test('rejects a bonded lookup for a different identifier', () async {
    final qring = _BondedQRingBridge(
      const DeviceInfo(id: 'other-ring', name: 'R22_C493'),
    );
    final bridge = RoutedWearableBridge(
      veepoo: _FakeWearableBridge(scanned: const []),
      yucheng: _FakeWearableBridge(scanned: const []),
      qring: qring,
      preferenceStore: _MemoryBoundPreference(
        const SavedWearableBinding(WearableTransport.qring, 'R22-1'),
      ),
      restoreOnlyBoundDevice: true,
    );
    addTearDown(bridge.dispose);

    expect(await bridge.restoreConnection(profile: _profile), isNull);
    expect(qring.lookupCalls, ['R22-1']);
    expect(qring.connectCalls, isEmpty);
  });

  test('scopes pulled V ring details and live metadata events', () async {
    final veepoo = _FakeWearableBridge(
      scanned: const [DeviceInfo(id: 'V-1', name: 'V Ring')],
      connectedDetails: const DeviceInfo(
        id: 'V-1',
        name: 'V Ring',
        firmwareVersion: '00.20.01',
      ),
    );
    final bridge = RoutedWearableBridge(
      veepoo: veepoo,
      yucheng: _FakeWearableBridge(scanned: const []),
    );
    final received = <WearableEvent>[];
    final subscription = bridge.events.listen(received.add);

    await bridge.scanDevices();
    await bridge.connect('veepoo:V-1', profile: _profile);
    final details = await bridge.getConnectedDeviceDetails();
    veepoo.emit(
      const WearableEvent(
        type: 'deviceDetails',
        payload: {'id': 'V-1', 'name': 'V Ring', 'firmwareVersion': '00.20.01'},
      ),
    );
    veepoo.emit(
      const WearableEvent(
        type: 'syncProgress',
        payload: {'deviceId': 'V-1', 'progress': 0.5},
      ),
    );
    veepoo.emit(
      const WearableEvent(
        type: 'syncRecords',
        payload: {'deviceId': 'V-1', 'receivedRecords': 12},
      ),
    );
    await pumpEventQueue();

    expect(details?.id, 'veepoo:V-1');
    expect(details?.firmwareVersion, '00.20.01');
    expect(received[0].payload['id'], 'veepoo:V-1');
    expect(received[1].payload['deviceId'], 'veepoo:V-1');
    expect(received[2].payload['deviceId'], 'veepoo:V-1');
    expect(received[2].payload['receivedRecords'], 12);
    await subscription.cancel();
    await bridge.dispose();
  });

  test('drops a live ring from the wrong SDK and forwards its owner', () async {
    final veepoo = _FakeWearableBridge(scanned: const [])
      ..scanResult = Completer<List<DeviceInfo>>();
    final yucheng = _FakeWearableBridge(scanned: const []);
    final bridge = RoutedWearableBridge(veepoo: veepoo, yucheng: yucheng);
    final received = <WearableEvent>[];
    final subscription = bridge.events.listen(received.add);

    final pending = bridge.scanDevices();
    await pumpEventQueue();

    veepoo.emitScan(const DeviceInfo(id: '07:43:00:00:4D:E9', name: 'YC Ring'));
    yucheng.emitScan(
      const DeviceInfo(id: '07:43:00:00:4D:E9', name: 'YC Ring'),
    );
    await pumpEventQueue();

    expect(received, hasLength(1));
    expect(received.single.payload['id'], 'yucheng:07:43:00:00:4D:E9');
    veepoo.scanResult!.complete([]);
    await pending;
    await subscription.cancel();
    await bridge.dispose();
  });

  test(
    'can connect a live scan result before the scan future completes',
    () async {
      final veepoo = _FakeWearableBridge(scanned: const [])
        ..scanResult = Completer<List<DeviceInfo>>();
      final bridge = RoutedWearableBridge(
        veepoo: veepoo,
        yucheng: _FakeWearableBridge(scanned: const []),
      );
      final subscription = bridge.events.listen((_) {});
      final pending = bridge.scanDevices();
      await pumpEventQueue();

      veepoo.emitScan(
        const DeviceInfo(id: '38:23:A4:5E:CA:69', name: 'V Ring'),
      );
      await pumpEventQueue();
      await bridge.connect('veepoo:38:23:A4:5E:CA:69', profile: _profile);

      expect(veepoo.connectCalls, ['38:23:A4:5E:CA:69']);
      veepoo.scanResult!.complete([]);
      await pending;
      await subscription.cancel();
      await bridge.dispose();
    },
  );

  test(
    'hides a D-prefix ring until a Moyoung ring SDK is integrated',
    () async {
      final bridge = RoutedWearableBridge(
        veepoo: _FakeWearableBridge(
          scanned: const [DeviceInfo(id: 'VP-D', name: 'D Ring')],
        ),
        yucheng: _FakeWearableBridge(
          scanned: const [DeviceInfo(id: 'YC-D', name: 'D Ring')],
        ),
      );

      final devices = await bridge.scanDevices();

      expect(devices, isEmpty);
    },
  );

  test(
    'routes a D-prefix ring only when a Moyoung bridge is supplied',
    () async {
      final bridge = RoutedWearableBridge(
        veepoo: _FakeWearableBridge(
          scanned: const [DeviceInfo(id: 'VP-D', name: 'D Ring')],
        ),
        yucheng: _FakeWearableBridge(
          scanned: const [DeviceInfo(id: 'YC-D', name: 'D Ring')],
        ),
        moyoung: _FakeWearableBridge(
          scanned: const [DeviceInfo(id: 'MOY-D', name: 'D Ring')],
        ),
      );

      final devices = await bridge.scanDevices();

      expect(devices, hasLength(1));
      expect(devices.single.id, 'moyoung:MOY-D');
      expect(devices.single.sdkSource, WearableSdkSource.moyoung);
    },
  );

  test(
    'restores a V-prefix ring and locks later operations to Veepoo',
    () async {
      final veepoo = _FakeWearableBridge(
        scanned: const [],
        connectedDetails: const DeviceInfo(
          id: '38:23:A4:5E:CA:69',
          name: 'V Ring',
        ),
      );
      final yucheng = _FakeWearableBridge(scanned: const []);
      final bridge = RoutedWearableBridge(veepoo: veepoo, yucheng: yucheng);

      final restored = await bridge.restoreConnection(profile: _profile);
      await bridge.startMeasurement(HealthMetric.heartRate);

      expect(restored?.id, 'veepoo:38:23:A4:5E:CA:69');
      expect(veepoo.restoreCalls, 1);
      expect(veepoo.measurementCalls, [HealthMetric.heartRate]);
      expect(yucheng.measurementCalls, isEmpty);
    },
  );

  test('restores only the last selected SDK transport', () async {
    final preference = _MemoryTransportPreference()
      ..value = WearableTransport.yucheng;
    final veepoo = _FakeWearableBridge(
      scanned: const [],
      connectedDetails: const DeviceInfo(id: 'VP-1', name: 'V Ring'),
    );
    final yucheng = _FakeWearableBridge(
      scanned: const [],
      connectedDetails: const DeviceInfo(id: 'YC-1', name: 'YC Ring'),
    );
    final bridge = RoutedWearableBridge(
      veepoo: veepoo,
      yucheng: yucheng,
      preferenceStore: preference,
    );

    final restored = await bridge.restoreConnection(profile: _profile);

    expect(restored?.id, 'yucheng:YC-1');
    expect(yucheng.restoreCalls, 1);
    expect(veepoo.restoreCalls, 0);
  });
}

const _profile = WearableUserProfile(
  gender: 1,
  heightCm: 175,
  weightKg: 70,
  birthYear: 1996,
  age: 30,
  targetSteps: 10000,
);

Future<
  ({
    RoutedWearableBridge bridge,
    _FakeWearableBridge coolwear,
    _FakeWearableBridge qring,
    _MemoryBoundPreference preference,
  })
>
_connectedCoolWearFixture({
  Duration recoveryOperationTimeout = const Duration(seconds: 30),
}) async {
  final coolwear = _FakeWearableBridge(
    scanned: const [DeviceInfo(id: 'CW-1', name: 'R7 Ultra')],
  );
  final qring = _FakeWearableBridge(
    scanned: const [
      DeviceInfo(id: 'QR-A', name: 'R8'),
      DeviceInfo(id: 'QR-B', name: 'R21'),
    ],
  );
  final preference = _MemoryBoundPreference(null);
  final bridge = RoutedWearableBridge(
    coolwear: coolwear,
    qring: qring,
    preferenceStore: preference,
    requireOwnerScopedBinding: true,
    recoveryOperationTimeout: recoveryOperationTimeout,
  );
  await bridge.setRecoveryContext(ownerKey: 'owner-a', profile: _profile);
  await bridge.scanDevices();
  await bridge.connect('coolwear:CW-1', profile: _profile);
  return (
    bridge: bridge,
    coolwear: coolwear,
    qring: qring,
    preference: preference,
  );
}

class _FakeWearableBridge extends Fake
    implements
        WearableBridge,
        WearableDeviceDetailsBridge,
        WearableConnectionRecoveryBridge {
  _FakeWearableBridge({required this.scanned, this.connectedDetails});

  final List<DeviceInfo> scanned;
  final DeviceInfo? connectedDetails;
  final _events = StreamController<WearableEvent>.broadcast();
  final List<String> connectCalls = [];
  final List<HealthMetric> measurementCalls = [];
  Completer<void>? disconnectResult;
  Object? disconnectError;
  Completer<List<DeviceInfo>>? scanResult;
  Object? scanError;
  int scanCalls = 0;
  int stopScanCalls = 0;
  int disconnectCalls = 0;
  int restoreCalls = 0;
  List<HealthRecord> history = const [];
  @override
  Future<List<HealthRecord>> syncHealthData({String? cursor}) async => history;

  @override
  Stream<WearableEvent> get events => _events.stream;

  @override
  Future<List<DeviceInfo>> scanDevices() async {
    scanCalls++;
    if (scanError != null) throw scanError!;
    return scanResult != null ? scanResult!.future : scanned;
  }

  @override
  Future<void> stopScan() async {
    stopScanCalls++;
  }

  void emitScan(DeviceInfo device) {
    _events.add(WearableEvent(type: 'scanDevice', payload: device.toJson()));
  }

  void emit(WearableEvent event) => _events.add(event);

  @override
  Future<void> connect(
    String deviceId, {
    required WearableUserProfile profile,
  }) async {
    connectCalls.add(deviceId);
  }

  @override
  Future<void> disconnect() async {
    disconnectCalls++;
    final error = disconnectError;
    if (error != null) throw error;
    await disconnectResult?.future;
  }

  @override
  Future<DeviceInfo?> getConnectedDeviceDetails() async => connectedDetails;

  @override
  Future<DeviceInfo?> restoreConnection({
    required WearableUserProfile profile,
  }) async {
    restoreCalls += 1;
    return connectedDetails;
  }

  @override
  Future<void> startMeasurement(HealthMetric metric) async {
    measurementCalls.add(metric);
  }
}

class _MemoryTransportPreference implements WearableTransportPreferenceStore {
  WearableTransport? value;

  @override
  Future<WearableTransport?> read() async => value;

  @override
  Future<void> write(WearableTransport transport) async {
    value = transport;
  }

  @override
  Future<void> clear() async {
    value = null;
  }
}

class _MemoryBoundPreference extends _MemoryTransportPreference
    implements WearableBindingPreferenceStore {
  _MemoryBoundPreference(this.binding);

  SavedWearableBinding? binding;

  @override
  Future<SavedWearableBinding?> readBinding() async => binding;

  @override
  Future<void> writeBinding(SavedWearableBinding value) async {
    binding = value;
    await write(value.transport);
  }

  @override
  Future<void> clear() async {
    binding = null;
    await super.clear();
  }
}

class _BondedQRingBridge extends _FakeWearableBridge
    implements
        WearableBoundDeviceLookupBridge,
        WearableBondedDeviceSelectionBridge,
        WearableRememberedDeviceSelectionBridge {
  _BondedQRingBridge(this.bonded, {this.remembered}) : super(scanned: const []);

  final DeviceInfo? bonded;
  final DeviceInfo? remembered;
  final List<String> lookupCalls = [];
  final List<String> rememberedLookupCalls = [];
  int selectionLookupCalls = 0;

  @override
  Future<DeviceInfo?> lookupPreviouslyBoundDevice(
    String nativeIdentifier,
  ) async {
    lookupCalls.add(nativeIdentifier);
    return bonded;
  }

  @override
  Future<List<DeviceInfo>> listBondedDevicesForSelection() async {
    selectionLookupCalls++;
    return bonded == null ? const [] : [bonded!];
  }

  @override
  Future<DeviceInfo?> prepareRememberedDeviceForSelection(
    String nativeIdentifier, {
    String? knownName,
    bool cacheOnly = false,
  }) async {
    rememberedLookupCalls.add(nativeIdentifier);
    return remembered;
  }
}

class _NativeMarketBridge extends _FakeWearableBridge
    implements WearableNativeWatchFaceBridge {
  _NativeMarketBridge({String name = 'V Ring', String id = 'fixture-watch'})
    : super(
        scanned: [DeviceInfo(id: id, name: name)],
      );

  int catalogCalls = 0;
  Completer<List<NativeWatchFaceCatalogItem>>? pending;

  @override
  Future<List<NativeWatchFaceCatalogItem>> getNativeWatchFaceCatalog() async {
    catalogCalls++;
    return pending?.future ?? Future.value([]);
  }

  @override
  Future<NativeWatchFaceDownload> downloadNativeWatchFace(
    String catalogId,
  ) async => NativeWatchFaceDownload(
    catalogId: catalogId,
    filePath: '/fixture.bin',
    fileLength: 32,
  );
}

class _TargetDiscoveryBridge extends _FakeWearableBridge
    implements WearableBoundTargetDiscoveryBridge {
  _TargetDiscoveryBridge(DeviceInfo target)
    : super(scanned: [target], connectedDetails: target);
  final List<String> targets = [];
  @override
  Future<List<DeviceInfo>> scanForBoundDevice(String nativeIdentifier) async {
    targets.add(nativeIdentifier);
    return scanned;
  }
}

class _SnapshotBridge extends _FakeWearableBridge
    implements WearableConnectionSnapshotBridge {
  _SnapshotBridge()
    : super(
        scanned: const [DeviceInfo(id: 'ring-id', name: 'R8')],
      );
  int snapshotCalls = 0;
  int optionalReads = 0;
  @override
  Future<DeviceInfo?> getConnectedDeviceSnapshot() async {
    snapshotCalls++;
    return const DeviceInfo(id: 'ring-id', name: 'R8');
  }

  @override
  Future<DeviceInfo?> getConnectedDeviceDetails() async {
    optionalReads++;
    throw StateError('Optional battery did not reply');
  }
}

class _VeepooWatchMeasurementBridge extends VeepooIosWearableBridge {
  final emitter = StreamController<WearableEvent>.broadcast();
  final commands =
      <({HealthMetric metric, String target, int id, bool start})>[];
  @override
  Stream<WearableEvent> get events => emitter.stream;

  @override
  Future<List<DeviceInfo>> scanDevices() async => const [
    DeviceInfo(id: 'target', name: 'SD-Watch-W9S'),
  ];

  @override
  Future<void> connect(
    String deviceId, {
    required WearableUserProfile profile,
  }) async {}

  @override
  Future<void> stopScan() async {}

  @override
  Future<void> setW9Measurement(
    HealthMetric metric, {
    required String expectedDeviceId,
    required int measurementId,
    required bool start,
  }) async => commands.add((
    metric: metric,
    target: expectedDeviceId,
    id: measurementId,
    start: start,
  ));
}
