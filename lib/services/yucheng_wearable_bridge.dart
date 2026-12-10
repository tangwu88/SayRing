import 'dart:async';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter/services.dart';

import '../domain/ecg_waveform.dart';
import '../domain/feature_models.dart';
import '../domain/models.dart';
import '../domain/wellness_release_policy.dart';
import 'global_storage_scope.dart';
import 'safe_secure_storage.dart';
import 'wearable_bridge.dart';
import 'wearable_routing.dart';
import 'yucheng_payload_mapper.dart';
import 'yucheng_product_client.dart';

class YuchengWearableBridge
    implements
        WearableBridge,
        WearableDeviceDetailsBridge,
        WearableAutoMeasureIntervalBridge,
        WearableSportPauseBridge,
        WearableConnectionRecoveryBridge {
  YuchengWearableBridge({
    YuchengProductClient? client,
    this.activitySleepOnly = false,
    this.healthReadTimeout = const Duration(seconds: 8),
    this.ecgReadingDuration = const Duration(seconds: 60),
    this.initialHealthSettleDelay = const Duration(seconds: 3),
    this.capabilityRetryDelay = const Duration(milliseconds: 500),
    this.deviceInfoSettleDelay = const Duration(seconds: 2),
    this.deviceInfoReadTimeout = const Duration(seconds: 3),
    this.deviceInfoRetryDelay = const Duration(milliseconds: 500),
    YuchengSavedDeviceStore? savedDeviceStore,
  }) : _client = client ?? PluginYuchengProductClient(),
       _savedDeviceStore =
           savedDeviceStore ?? const SecureYuchengSavedDeviceStore();
  final bool activitySleepOnly;
  final YuchengProductClient _client;
  final YuchengSavedDeviceStore _savedDeviceStore;
  final Duration healthReadTimeout;
  final Duration ecgReadingDuration;
  final Duration initialHealthSettleDelay;
  final Duration capabilityRetryDelay;
  final Duration deviceInfoSettleDelay;
  final Duration deviceInfoReadTimeout;
  final Duration deviceInfoRetryDelay;
  final _events = StreamController<WearableEvent>.broadcast();
  Future<void>? _initialization;
  String? _deviceId;
  String _firmware = '';
  String? _hardwareAddress;
  DeviceBatteryInfo? _battery;
  Future<void>? _deviceInfoLoad;
  int _connectionGeneration = 0;
  DeviceCapabilities? _capabilities;
  Future<DeviceCapabilities>? _capabilityLoad;
  final Map<String, String> _scannedNames = {};
  final Map<String, String> _scannedHardwareAddresses = {};
  bool _needsInitialHealthSettle = false;
  bool _capabilitiesResolved = false;
  YuchengMonitoringSetting? _monitoring;
  HealthMetric? _activeMeasurementMetric;
  DateTime? _measurementStartedAt;
  int? _activeSportType;

  Timer? _ecgTimer;
  bool _ecgStarted = false;
  bool _ecgFinishing = false;
  int? _ecgFrequency;
  final _ecgSamples = <num>[];
  final _ecgValues = <String, num>{};

  bool get _isW8 =>
      _deviceId != null &&
      WearableSdkSource.watchFamilyForName(_scannedNames[_deviceId] ?? '') ==
          WearableSdkSource.yucheng;

  bool _isW8SpotMetric(HealthMetric metric) =>
      _isW8 && WellnessReleasePolicy.watchMeasurementMetrics.contains(metric);

  @override
  Stream<WearableEvent> get events => _events.stream;

  Future<void> _initialize() => _initialization ??= _initializeClient()
      .catchError((Object error, StackTrace stack) {
        _initialization = null;
        Error.throwWithStackTrace(error, stack);
      });

  Future<void> _initializeClient() async {
    // The vendor's automatic reconnect can establish a hidden GATT session
    // before this bridge knows the device identifier. The bound watch then
    // disappears from scans while the UI still reports it as disconnected.
    // Keep connection ownership in the app so native and visible state agree.
    await _client.initialize(reconnectEnabled: false, logEnabled: false);
    _client.events.listen(_handleEvent);
  }

  @override
  Future<List<DeviceInfo>> scanDevices() async {
    await _initialize();
    final devices = (await _client.scan())
        .map(
          (row) => DeviceInfo(
            id: '${row['identifier'] ?? ''}',
            name: '${row['name'] ?? ''}',
            rssi: (row['rssi'] as num?)?.toInt(),
            hardwareAddress: row['hardwareAddress']?.toString(),
            firmwareVersion: row['firmwareVersion']?.toString(),
          ),
        )
        .where((d) => d.id.isNotEmpty)
        .toList();
    _scannedNames
      ..clear()
      ..addEntries(devices.map((device) => MapEntry(device.id, device.name)));
    _scannedHardwareAddresses
      ..clear()
      ..addEntries(
        devices
            .where(
              (device) => device.hardwareAddress?.trim().isNotEmpty ?? false,
            )
            .map(
              (device) => MapEntry(device.id, device.hardwareAddress!.trim()),
            ),
      );
    return devices;
  }

  @override
  Future<void> stopScan() async {
    await _initialize();
    await _client.stopScan();
  }

  @override
  Future<void> connect(
    String deviceId, {
    required WearableUserProfile profile,
  }) async {
    await _initialize();
    final scannedName = _scannedNames[deviceId] ?? '';
    if (!WearableDeviceClassifier.routesTo(
      scannedName,
      WearableTransport.yucheng,
    )) {
      throw PlatformException(
        code: 'YUCHENG_MODEL_MISMATCH',
        message: '此设备无法使用当前连接方式，请重新选择设备',
      );
    }
    _invalidateDeviceSession();
    final connected = await _client
        .connect(deviceId)
        .timeout(const Duration(seconds: 30), onTimeout: () => false);
    if (!connected) {
      throw PlatformException(
        code: 'YUCHENG_CONNECT_FAILED',
        message: '连接失败，请将设备靠近手机后重试',
      );
    }
    await _rememberDevice(
      deviceId: deviceId,
      name: scannedName,
      hardwareAddress: _scannedHardwareAddresses[deviceId],
    );
    // The plugin starts its own model/MCU/feature queries when BLE reaches the
    // ready state. Issuing another model and setup sequence here can leave its
    // native command queue waiting forever. BLE authentication is therefore
    // the connection boundary; optional metadata is loaded separately.
    final generation = ++_connectionGeneration;
    _deviceId = deviceId;
    _hardwareAddress = _scannedHardwareAddresses[deviceId];
    _capabilities = null;
    _capabilitiesResolved = false;
    _monitoring = null;
    _needsInitialHealthSettle = true;
    unawaited(_publishCapabilitiesWhenReady());
    unawaited(_loadDeviceInfo(generation, deviceId, publish: true));
  }

  @override
  Future<void> disconnect() async {
    _invalidateDeviceSession();
    try {
      await _client.disconnect();
    } finally {
      try {
        await _savedDeviceStore.clear();
      } catch (_) {
        // Disconnect is already complete; storage cleanup is best-effort.
      }
    }
  }

  @override
  Future<DeviceInfo?> restoreConnection({
    required WearableUserProfile profile,
  }) async {
    await _initialize();
    YuchengSavedDevice? saved;
    try {
      saved = await _savedDeviceStore.read();
    } catch (_) {
      return null;
    }
    if (saved == null ||
        saved.identifier.trim().isEmpty ||
        !WearableDeviceClassifier.routesTo(
          saved.name,
          WearableTransport.yucheng,
        )) {
      return null;
    }
    _invalidateDeviceSession();
    final connected = await _client
        .connectSaved(
          identifier: saved.identifier,
          name: saved.name,
          hardwareAddress: saved.hardwareAddress,
        )
        .timeout(const Duration(seconds: 30), onTimeout: () => false);
    if (!connected) return null;
    _scannedNames[saved.identifier] = saved.name;
    final hardwareAddress = saved.hardwareAddress?.trim();
    if (hardwareAddress != null && hardwareAddress.isNotEmpty) {
      _scannedHardwareAddresses[saved.identifier] = hardwareAddress;
    }
    final generation = ++_connectionGeneration;
    _deviceId = saved.identifier;
    _capabilities = null;
    _capabilitiesResolved = false;
    _monitoring = null;
    _needsInitialHealthSettle = true;
    unawaited(_publishCapabilitiesWhenReady());
    unawaited(_loadDeviceInfo(generation, saved.identifier, publish: true));
    return _deviceDetails();
  }

  Future<void> _rememberDevice({
    required String deviceId,
    required String name,
    String? hardwareAddress,
  }) async {
    try {
      await _savedDeviceStore.write(
        YuchengSavedDevice(
          identifier: deviceId,
          name: name,
          hardwareAddress: hardwareAddress,
        ),
      );
    } catch (_) {
      // A storage failure must not turn a successful BLE connection into an
      // apparent connection failure. The next launch will simply rescan.
    }
  }

  @override
  Future<DeviceInfo?> getConnectedDeviceDetails() async {
    final deviceId = _deviceId;
    if (deviceId == null) return null;
    final generation = _connectionGeneration;
    final updatedAt = _battery?.updatedAt;
    final isFresh =
        updatedAt != null &&
        DateTime.now().toUtc().difference(updatedAt) <
            const Duration(minutes: 5);
    if (!isFresh) {
      await _loadDeviceInfo(generation, deviceId, publish: false);
    }
    if (!_isCurrentDeviceSession(generation, deviceId)) return null;
    final name = _scannedNames[deviceId] ?? 'Say Ring';
    return DeviceInfo(
      id: deviceId,
      name: name,
      model: name,
      hardwareAddress: _hardwareAddress ?? _scannedHardwareAddresses[deviceId],
      firmwareVersion: _firmware.isEmpty ? null : _firmware,
      battery: _battery,
      batteryPercent: _battery?.percent,
    );
  }

  Future<void> _loadDeviceInfo(
    int generation,
    String deviceId, {
    required bool publish,
  }) async {
    if (!_isCurrentDeviceSession(generation, deviceId)) return;
    final activeLoad = _deviceInfoLoad;
    if (activeLoad != null) {
      await activeLoad;
      return;
    }
    late final Future<void> load;
    load = _readDeviceInfo(generation, deviceId, publish: publish);
    _deviceInfoLoad = load;
    try {
      await load;
    } finally {
      if (identical(_deviceInfoLoad, load)) _deviceInfoLoad = null;
    }
  }

  Future<void> _readDeviceInfo(
    int generation,
    String deviceId, {
    required bool publish,
  }) async {
    if (deviceInfoSettleDelay > Duration.zero) {
      await Future<void>.delayed(deviceInfoSettleDelay);
    }
    await _readHardwareAddress(generation, deviceId);
    for (var attempt = 0; attempt < 4; attempt += 1) {
      if (!_isCurrentDeviceSession(generation, deviceId)) return;
      try {
        final result = await _client.basicInfo().timeout(deviceInfoReadTimeout);
        if (!_isCurrentDeviceSession(generation, deviceId)) return;
        final info = result.data;
        if (result.status == 0 && info != null) {
          final firmware = info.firmwareVersion.trim();
          if (firmware.isNotEmpty) _firmware = firmware;
          if (info.batteryPercent >= 0 && info.batteryPercent <= 100) {
            _battery = DeviceBatteryInfo(
              value: info.batteryPercent,
              scale: 100,
              isPercent: true,
              low: info.batteryStatus == 1,
              chargeState: info.batteryStatus == 2
                  ? DeviceBatteryChargeState.charging
                  : DeviceBatteryChargeState.normal,
              updatedAt: DateTime.now().toUtc(),
            );
          }
          if (publish && _isCurrentDeviceSession(generation, deviceId)) {
            _events.add(
              WearableEvent(
                type: 'deviceDetails',
                payload: _deviceDetails().toJson(),
              ),
            );
          }
          return;
        }
        if (result.status == 2) return;
      } catch (_) {
        // Device information can share the vendor command queue with the
        // post-connect feature handshake. Retry without clearing an older
        // valid value, and never guess a percentage from another field.
      }
      if (attempt < 3 && deviceInfoRetryDelay > Duration.zero) {
        await Future<void>.delayed(deviceInfoRetryDelay);
      }
    }
  }

  Future<void> _readHardwareAddress(int generation, String deviceId) async {
    if (_hardwareAddress != null ||
        !_isCurrentDeviceSession(generation, deviceId)) {
      return;
    }
    try {
      final result = await _client.macAddress().timeout(deviceInfoReadTimeout);
      if (result.status != 0 ||
          !_isCurrentDeviceSession(generation, deviceId)) {
        return;
      }
      final address = _normalizeHardwareAddress(result.data);
      if (address == null) return;
      _hardwareAddress = address;
      _scannedHardwareAddresses[deviceId] = address;
    } catch (_) {
      // iOS scan results often omit the vendor MAC. Keep the CoreBluetooth
      // identifier as a transparent fallback when the explicit query fails.
    }
  }

  static String? _normalizeHardwareAddress(Object? raw) {
    final separated = '${raw ?? ''}'.trim().replaceAll('-', ':').toUpperCase();
    if (RegExp(r'^(?:[0-9A-F]{2}:){5}[0-9A-F]{2}$').hasMatch(separated)) {
      return separated;
    }
    final compact = separated.replaceAll(RegExp(r'[^0-9A-F]'), '');
    if (compact.length != 12) return null;
    return List.generate(
      6,
      (index) => compact.substring(index * 2, index * 2 + 2),
    ).join(':');
  }

  DeviceInfo _deviceDetails() {
    final deviceId = _connectedId;
    final name = _scannedNames[deviceId] ?? 'Say Ring';
    return DeviceInfo(
      id: deviceId,
      name: name,
      model: name,
      hardwareAddress: _hardwareAddress ?? _scannedHardwareAddresses[deviceId],
      firmwareVersion: _firmware.isEmpty ? null : _firmware,
      battery: _battery,
      batteryPercent: _battery?.percent,
    );
  }

  bool _isCurrentDeviceSession(int generation, String deviceId) =>
      _connectionGeneration == generation && _deviceId == deviceId;

  void _requireDeviceSession(int generation, String id) {
    if (!_isCurrentDeviceSession(generation, id)) {
      throw PlatformException(code: 'CONNECTION_DROPPED', message: '设备连接已断开');
    }
  }

  void _invalidateDeviceSession() {
    _clearEcg();
    _connectionGeneration += 1;
    _deviceId = null;
    _firmware = '';
    _hardwareAddress = null;
    _battery = null;
    _deviceInfoLoad = null;
    _capabilities = null;
    _capabilityLoad = null;
    _capabilitiesResolved = false;
    _monitoring = null;
    _needsInitialHealthSettle = false;
    _activeMeasurementMetric = null;
    _measurementStartedAt = null;
    _activeSportType = null;
  }

  @override
  Future<DeviceCapabilities> getCapabilities() async {
    _connectedId;
    if (_capabilitiesResolved && _capabilities != null) return _capabilities!;
    final activeLoad = _capabilityLoad;
    if (activeLoad != null) return activeLoad;
    final load = _readCapabilities(_connectionGeneration, _connectedId);
    _capabilityLoad = load;
    try {
      return await load;
    } finally {
      if (identical(_capabilityLoad, load)) _capabilityLoad = null;
    }
  }

  Future<DeviceCapabilities> _readCapabilities(
    int generation,
    String id,
  ) async {
    // W8/JL reports the BLE connection before its device-info and watch-face
    // handshake has finished. Keep retrying through that real-device window;
    // the native failure response is safe after the Android patch below.
    for (var attempt = 0; attempt < 12; attempt += 1) {
      if (attempt > 0) {
        await Future<void>.delayed(capabilityRetryDelay);
      }
      _requireDeviceSession(generation, id);
      try {
        final flags = await _client.capabilities().timeout(
          const Duration(seconds: 2),
        );
        _requireDeviceSession(generation, id);
        final reported = YuchengPayloadMapper.capabilities(
          flags,
          activitySleepOnly: activitySleepOnly,
          watchMeasurements: _isW8,
        );
        if (reported.metrics.isNotEmpty || reported.features.isNotEmpty) {
          _capabilities = reported;
          _capabilitiesResolved = true;
          return reported;
        }
      } catch (_) {
        _requireDeviceSession(generation, id);
        // The device may still be completing its feature handshake.
      }
    }
    throw PlatformException(
      code: 'CAPABILITIES_UNAVAILABLE',
      message: '暂时无法读取设备功能',
    );
  }

  Future<void> _publishCapabilitiesWhenReady() async {
    final generation = _connectionGeneration;
    try {
      final reported = await getCapabilities();
      if (generation != _connectionGeneration ||
          _deviceId == null ||
          _events.isClosed) {
        return;
      }
      _events.add(
        WearableEvent(type: 'capabilitiesUpdated', payload: reported.toJson()),
      );
    } catch (_) {
      // The page keeps a retry action; no guessed capability is published.
    }
  }

  @override
  Future<List<HealthRecord>> syncHealthData({String? cursor}) async {
    final id = _connectedId;
    final generation = _connectionGeneration;
    if (_needsInitialHealthSettle) {
      _needsInitialHealthSettle = false;
      // Yuc/JL finishes its device-info handshake shortly after BLE reports
      // ready. Keep this vendor-specific delay inside the Yuc bridge so Vep
      // devices and unrelated UI flows are never held back.
      await Future<void>.delayed(initialHealthSettleDelay);
      _requireDeviceSession(generation, id);
    }
    final rows = <int, List<Map<String, Object?>>>{};
    for (final type in [
      YuchengHealthDataType.step,
      YuchengHealthDataType.sleep,
      if (!activitySleepOnly) ...[
        YuchengHealthDataType.heartRate,
        YuchengHealthDataType.bloodPressure,
        YuchengHealthDataType.combined,
      ] else if (_isW8 &&
          _capabilities?.supportsHistoryMetric(HealthMetric.bloodPressure) ==
              true)
        YuchengHealthDataType.bloodPressure,
    ]) {
      final result = await _client
          .health(type)
          .timeout(
            healthReadTimeout,
            onTimeout: () => throw PlatformException(
              code: 'YUCHENG_SYNC_TIMEOUT',
              message: '设备数据读取超时，请稍后重试',
            ),
          );
      _requireDeviceSession(generation, id);
      if (result.status == 0) {
        rows[type] = result.data ?? const [];
      } else if (result.status != 2) {
        _require(result);
      }
    }
    return YuchengPayloadMapper.healthRecords(
      deviceId: id,
      firmwareVersion: _firmware,
      rowsByType: rows,
    );
  }

  static const _measurements = {
    HealthMetric.heartRate: YuchengMeasurementType.heartRate,
    HealthMetric.bloodPressure: YuchengMeasurementType.bloodPressure,
    HealthMetric.bloodOxygen: YuchengMeasurementType.bloodOxygen,
    HealthMetric.bodyTemperature: YuchengMeasurementType.bodyTemperature,
    HealthMetric.bloodGlucose: YuchengMeasurementType.bloodGlucose,
  };
  @override
  Future<void> startMeasurement(HealthMetric metric) async {
    final id = _connectedId;
    final watchSpotCheck = _isW8SpotMetric(metric);
    if (activitySleepOnly && !watchSpotCheck) throw _unsupported();
    if (watchSpotCheck &&
        _capabilities?.manualMetrics?.contains(metric) != true) {
      throw _unsupported();
    }
    if (_activeMeasurementMetric != null) {
      throw PlatformException(
        code: 'MEASUREMENT_DEVICE_BUSY',
        message: '手表正忙，请稍后再测量',
      );
    }
    final generation = _connectionGeneration;
    final startedAt = DateTime.now().toUtc();
    _activeMeasurementMetric = metric;
    _measurementStartedAt = startedAt;
    try {
      if (watchSpotCheck && metric == HealthMetric.ecg) {
        await _startEcg(id, generation, startedAt);
      } else {
        final type = _measurements[metric];
        if (type == null) throw _unsupported();
        _require(await _client.measure(enabled: true, type: type));
      }
      _requireDeviceSession(generation, id);
    } catch (_) {
      if (_ownsMeasurement(id, generation, metric, startedAt)) {
        _clearEcg();
        _activeMeasurementMetric = null;
        _measurementStartedAt = null;
      }
      rethrow;
    }
  }

  @override
  Future<void> stopMeasurement(HealthMetric metric) async {
    _connectedId;
    final watchSpotCheck = _isW8SpotMetric(metric);
    if (activitySleepOnly && !watchSpotCheck) throw _unsupported();
    if (watchSpotCheck && _activeMeasurementMetric != metric) return;
    if (_activeMeasurementMetric == metric) {
      _activeMeasurementMetric = null;
      _measurementStartedAt = null;
    }
    if (metric == HealthMetric.ecg) {
      final client = _client;
      final shouldStop = _ecgStarted && !_ecgFinishing;
      _clearEcg();
      if (shouldStop && client is YuchengEcgClient) {
        _require(await (client as YuchengEcgClient).stopEcg());
      }
      return;
    }
    final type = _measurements[metric];
    if (type == null) throw _unsupported();
    _require(await _client.measure(enabled: false, type: type));
  }

  bool _ownsMeasurement(
    String id,
    int generation,
    HealthMetric metric,
    DateTime? startedAt,
  ) =>
      _isCurrentDeviceSession(generation, id) &&
      _activeMeasurementMetric == metric &&
      startedAt != null &&
      startedAt == _measurementStartedAt;

  void _clearEcg() {
    _ecgTimer?.cancel();
    _ecgTimer = null;
    _ecgStarted = false;
    _ecgFinishing = false;
    _ecgFrequency = null;
    _ecgSamples.clear();
    _ecgValues.clear();
  }

  Future<int?> _readEcgFrequency(YuchengEcgClient client, String id) async {
    try {
      final rate = await client
          .ecgSampleRate(id)
          .timeout(deviceInfoReadTimeout);
      if (rate.status == 0) return rate.data;
    } catch (_) {
      // A later read can recover the genuine frequency after recording stops.
    }
    return null;
  }

  Future<void> _startEcg(String id, int generation, DateTime startedAt) async {
    final client = _client;
    if (client is! YuchengEcgClient) throw _unsupported();
    final ecg = client as YuchengEcgClient;
    final rate = await _readEcgFrequency(ecg, id);
    if (!_ownsMeasurement(id, generation, HealthMetric.ecg, startedAt)) return;
    _ecgFrequency = rate;
    _ecgStarted = true;
    _require(await ecg.startEcg().timeout(healthReadTimeout));
    if (!_ownsMeasurement(id, generation, HealthMetric.ecg, startedAt)) return;
    _ecgTimer = Timer(ecgReadingDuration, () {
      if (_ownsMeasurement(id, generation, HealthMetric.ecg, startedAt)) {
        unawaited(_finishEcg());
      }
    });
  }

  bool _handleEcgEvent(String type, Map<String, Object?> event) {
    if (_activeMeasurementMetric != HealthMetric.ecg) return false;
    final filter =
        event['deviceRealECGFilteredData'] ??
        (type == 'deviceRealECGFilteredData' ? event['data'] : null);
    if (filter is List) {
      if (!_ecgStarted || _ecgFinishing) return true;
      if (filter.isEmpty || filter.any((v) => v is! num || !v.isFinite)) {
        return true;
      }
      final samples = filter.cast<num>();
      if (_ecgSamples.length + samples.length > 120000) return true;
      _ecgSamples.addAll(samples);
      final rate = _ecgFrequency;
      _events.add(
        WearableEvent(
          type: 'measurementProgress',
          payload: {
            'metric': HealthMetric.ecg.wireName,
            'deviceId': _connectedId,
            if (rate != null) ...{
              'frequency': rate,
              'progress':
                  (_ecgSamples.length *
                          100000 ~/
                          (rate * ecgReadingDuration.inMilliseconds))
                      .clamp(0, 99),
              'samples': samples,
            },
          },
        ),
      );
      return true;
    }
    if (type == 'deviceRealBloodPressure') {
      final values = event['deviceRealBloodPressure'] ?? event['data'];
      if (_ecgStarted && !_ecgFinishing && values is Map) {
        _readEcgSummaries(values['heartRate'], values['hrv']);
      }
      return true;
    }
    if (_ecgStarted && !_ecgFinishing) {
      _readEcgSummaries(null, event['deviceRealECGAlgorithmHRV']);
      if (event.containsKey('deviceEndECG') || type == 'deviceEndECG') {
        unawaited(_finishEcg());
      }
    }
    return type.startsWith('deviceRealECG') || type == 'deviceEndECG';
  }

  void _readEcgSummaries(Object? rawHeart, Object? rawHrv) {
    final heart = _number(rawHeart);
    final hrv = _number(rawHrv);
    if (heart != null && heart >= 30 && heart <= 210) {
      _ecgValues['meanHeartRate'] = heart;
    }
    if (hrv != null && hrv >= 1 && hrv <= 250) {
      _ecgValues['averageHRV'] = hrv;
    }
  }

  Future<void> _finishEcg() async {
    final id = _deviceId;
    final generation = _connectionGeneration;
    final startedAt = _measurementStartedAt;
    final client = _client;
    if (id == null || _ecgFinishing || client is! YuchengEcgClient) return;
    bool current() =>
        _ownsMeasurement(id, generation, HealthMetric.ecg, startedAt);
    if (!current()) return;
    final ecg = client as YuchengEcgClient;
    _ecgFinishing = true;
    _ecgTimer?.cancel();
    try {
      _require(await ecg.stopEcg().timeout(healthReadTimeout));
      if (!current()) return;
      final rate = _ecgFrequency ?? await _readEcgFrequency(ecg, id);
      if (!current()) return;
      if (rate == null ||
          !hasUsableEcgSignal(_ecgSamples, sampleFrequency: rate)) {
        _emitW8MeasurementFailure(
          id,
          HealthMetric.ecg,
          '心电信号不完整，请正确佩戴并持续接触电极后重试',
        );
        return;
      }
      try {
        final result = await ecg.ecgResult().timeout(healthReadTimeout);
        if (!current()) return;
        if (result.status == 0) {
          _readEcgSummaries(
            result.data?['meanHeartRate'],
            result.data?['averageHRV'],
          );
        }
      } catch (_) {
        // Genuine live summaries can accompany the confirmed waveform.
      }
      if (!current()) return;
      if (_ecgValues.isEmpty) {
        _emitW8MeasurementFailure(id, HealthMetric.ecg, '心电测量未返回有效结果，请重试');
        return;
      }
      final now = DateTime.now();
      final record = HealthRecord(
        id: 'yc-ecg-${startedAt!.microsecondsSinceEpoch}',
        metric: HealthMetric.ecg,
        values: {..._ecgValues, 'sampleFrequency': rate},
        unit: '',
        measuredAt: now.toUtc(),
        timezone: _timezoneOffset(now.timeZoneOffset),
        deviceId: id,
        firmwareVersion: _firmware,
        quality: 'device_reported',
        source: MeasurementSource.wearable,
        origin: MeasurementOrigin.appMeasurement,
        rawVersion: 2,
        samples: List<num>.of(_ecgSamples),
      );
      _events.add(
        WearableEvent(type: 'healthRecord', payload: record.toJson()),
      );
    } catch (_) {
      if (current()) {
        _emitW8MeasurementFailure(id, HealthMetric.ecg, '本次心电测量未完成，请正确佩戴后重试');
      }
    } finally {
      if (current()) {
        _clearEcg();
        _activeMeasurementMetric = null;
        _measurementStartedAt = null;
      }
    }
  }

  void _emitW8MeasurementFailure(
    String id,
    HealthMetric metric,
    String message,
  ) {
    _events.add(
      WearableEvent(
        type: 'error',
        payload: {
          'code': 'MEASUREMENT_FAILED',
          'metric': metric.wireName,
          'deviceId': id,
          'message': message,
        },
      ),
    );
  }

  static const _sports = {
    SportMode.running: 0x0F,
    SportMode.walking: 0x10,
    SportMode.cycling: 0x03,
    SportMode.hiking: 0x1B,
    SportMode.mountaineering: 0x0B,
  };
  @override
  Future<void> startSport(SportMode mode) async {
    _connectedId;
    final type = _sports[mode];
    if (type == null) throw _unsupported();
    _require(await _client.sport(state: YuchengSportState.start, type: type));
    _activeSportType = type;
  }

  @override
  Future<void> stopSport() async {
    _connectedId;
    _require(
      await _client.sport(
        state: YuchengSportState.stop,
        type: _activeSportType ?? 0,
      ),
    );
    _activeSportType = null;
  }

  @override
  Future<void> pauseSport() async {
    _connectedId;
    final type = _activeSportType;
    if (_capabilities?.supportsSportPause != true || type == null) {
      throw _unsupported('当前戒指不支持暂停运动');
    }
    _require(await _client.sport(state: YuchengSportState.pause, type: type));
  }

  @override
  Future<void> resumeSport() async {
    _connectedId;
    final type = _activeSportType;
    if (_capabilities?.supportsSportPause != true || type == null) {
      throw _unsupported('当前戒指不支持暂停运动');
    }
    _require(await _client.sport(state: YuchengSportState.resume, type: type));
  }

  @override
  Future<List<SportRecord>> readSportRecords() async {
    final deviceId = _connectedId;
    final r = await _client.health(YuchengHealthDataType.sportHistory);
    _require(r);
    final records = YuchengPayloadMapper.sportRecords(
      deviceId: deviceId,
      rows: r.data ?? const [],
    );
    return activitySleepOnly
        ? records
              .map(const WellnessReleasePolicy(enabled: true).projectSport)
              .toList()
        : records;
  }

  bool get _canReadWatchMonitoring =>
      _isW8 &&
      _capabilities?.integratedFeatures.contains(
            DeviceFeature.healthMonitoring,
          ) ==
          true;

  @override
  Future<Map<String, bool>> readAutoMeasureSettings() async {
    final target = _connectedId;
    final generation = _connectionGeneration;
    final client = _client;
    if (_isW8 && client is YuchengMonitoringClient && !_capabilitiesResolved) {
      await getCapabilities();
      _requireDeviceSession(generation, target);
    }
    if (!_canReadWatchMonitoring || client is! YuchengMonitoringClient) {
      if (_isW8) return const {};
      throw _unsupported();
    }
    final setting = await (client as YuchengMonitoringClient)
        .readMonitoring(target)
        .timeout(healthReadTimeout);
    if (!_isCurrentDeviceSession(generation, target)) {
      throw PlatformException(code: 'NOT_CONNECTED');
    }
    _monitoring = setting;
    return setting == null ? const {} : {'heartRate': setting.enabled};
  }

  @override
  Future<Map<String, AutoMeasureIntervalSetting>>
  readAutoMeasureIntervals() async {
    final minutes = _monitoring?.minutes;
    if (!_canReadWatchMonitoring ||
        minutes == null ||
        minutes < 1 ||
        minutes > 60) {
      return const {};
    }
    return {
      'heartRate': AutoMeasureIntervalSetting(
        minutes: minutes,
        stepMinutes: 1,
        canModify: false,
      ),
    };
  }

  @override
  Future<void> setAutoMeasureInterval(String type, int minutes) async =>
      throw _unsupported();

  @override
  Future<void> setAutoMeasureSetting(String type, bool enabled) async {
    final target = _connectedId;
    if (_isW8 && type == 'heartRate') {
      final client = _client;
      final minutes = _monitoring?.minutes;
      if (!_canReadWatchMonitoring ||
          client is! YuchengMonitoringClient ||
          minutes == null ||
          minutes < 1 ||
          minutes > 60) {
        throw _unsupported();
      }
      await (client as YuchengMonitoringClient)
          .writeMonitoring(target, enabled, minutes)
          .timeout(healthReadTimeout);
      return;
    }
    if (activitySleepOnly || type != 'heart_rate') throw _unsupported();
    _require(await _client.setHealthMonitoring(enabled));
  }

  @override
  Future<int?> readHeartRateWarning() async {
    if (_canReadWatchMonitoring) return null;
    throw _unsupported();
  }

  @override
  Future<void> setHeartRateWarning(int value) async {
    _connectedId;
    if (activitySleepOnly) throw _unsupported();
    _require(await _client.setHeartRateAlarm(value));
  }

  @override
  Future<Map<String, Object?>> readDeviceFeature(DeviceFeature feature) async {
    _connectedId;
    if (feature != DeviceFeature.watchFaces) {
      throw _unsupported();
    }
    final result = await _client.watchFaces();
    _require(result);
    return <String, Object?>{
      'items': result.data ?? const <Map<String, Object?>>[],
      // The Vep online catalogue uses another binary/profile protocol. Keep
      // it hidden until a Yuc-compatible catalogue is configured.
      'onlineMarketSupported': false,
      'source': 'Yuc',
    };
  }

  @override
  Future<void> writeDeviceFeature(
    DeviceFeature feature,
    Map<String, Object?> values,
  ) async {
    _connectedId;
    if (feature != DeviceFeature.watchFaces ||
        values['operation'] != 'switch') {
      throw _unsupported();
    }
    final dialId = int.tryParse('${values['id'] ?? values['index'] ?? ''}');
    if (dialId == null) {
      throw PlatformException(code: 'INVALID_ARGUMENT', message: '显示样式标识无效');
    }
    _require(await _client.changeWatchFace(dialId));
  }

  @override
  Future<void> triggerDeviceAction(
    DeviceFeature feature, {
    bool enabled = true,
  }) async {
    _connectedId;
    if (feature == DeviceFeature.findWatch) {
      // Yucheng exposes findDevice as a one-shot reminder, not a persistent
      // mode. The UI's stop action must therefore be a local state reset;
      // calling the SDK again would make the watch ring a second time.
      if (!enabled) return;
      _require(await _client.findDevice());
    } else if (feature == DeviceFeature.camera) {
      _require(await _client.camera(enabled));
    } else {
      throw _unsupported();
    }
  }

  String get _connectedId =>
      _deviceId ??
      (throw PlatformException(code: 'NOT_CONNECTED', message: '请先连接戒指'));
  void _require(YuchengOperationResult<Object?> result) {
    if (result.status == 2) throw _unsupported();
    if (result.status != 0) {
      throw PlatformException(
        code: 'YUCHENG_OPERATION_FAILED',
        message: '戒指操作失败，请稍后重试',
      );
    }
  }

  static PlatformException _unsupported([
    String message = '当前戒指暂不支持在 App 中设置',
  ]) => PlatformException(code: 'FEATURE_UNSUPPORTED', message: message);

  void _handleEvent(Map<String, Object?> event) {
    const nativeEventTypes = <String>{
      'bluetoothStateChange',
      'deviceRealHeartRate',
      'deviceRealBloodPressure',
      'deviceRealBloodOxygen',
      'deviceRealTemperature',
      'deviceRealBloodGlucose',
      'deviceRealHRV',
      'deviceRealECGFilteredData',
      'deviceRealECGData',
      'deviceEndECG',
      'deviceHealthDataMeasureStateChange',
      'deviceSportStateChange',
      'deviceRealSport',
      'deviceControlPhotoStateChange',
      'deviceWatchFaceChange',
      'deviceJieLiWatchFaceChange',
    };
    final declaredType = '${event['type'] ?? event['eventType'] ?? ''}';
    final type = declaredType.isNotEmpty
        ? declaredType
        : event.keys.cast<String?>().firstWhere(
                nativeEventTypes.contains,
                orElse: () => null,
              ) ??
              '';
    final rawPayload = event['data'] ?? event[type];
    final payload = rawPayload is Map
        ? rawPayload.map((k, v) => MapEntry('$k', v))
        : <String, Object?>{'value': rawPayload};
    final bluetoothState = payload['state'] ?? payload['value'];
    if (type == 'bluetoothStateChange' && bluetoothState == 4) {
      // Invalidate pending basic-info reads before forwarding the disconnect.
      // A late callback from the old W8 must never populate the next watch's
      // battery value.
      _invalidateDeviceSession();
    }
    if (_handleEcgEvent(type, event)) return;
    final w8Pressure =
        _isW8SpotMetric(HealthMetric.bloodPressure) &&
        _activeMeasurementMetric == HealthMetric.bloodPressure &&
        (type == 'deviceRealBloodPressure' ||
            type == 'deviceHealthDataMeasureStateChange');
    if (activitySleepOnly &&
        !w8Pressure &&
        (type == 'deviceHealthDataMeasureStateChange' ||
            (type.startsWith('deviceReal') && type != 'deviceRealSport'))) {
      return;
    }
    if (type == 'deviceHealthDataMeasureStateChange') {
      _handleMeasurementState(payload);
      return;
    }
    final mapped = switch (type) {
      'bluetoothStateChange' => WearableEvent(
        type: bluetoothState == 4 ? 'disconnected' : 'state',
        payload: {'value': bluetoothState == 2 ? 'ready' : 'connecting'},
      ),
      'deviceRealHeartRate' => _liveHealthRecord(HealthMetric.heartRate, {
        'value': _number(payload['value']),
      }),
      'deviceRealBloodPressure' when !activitySleepOnly || w8Pressure =>
        _liveHealthRecord(HealthMetric.bloodPressure, {
          'systolic': _number(payload['systolicBloodPressure']),
          'diastolic': _number(payload['diastolicBloodPressure']),
          'pulse': _number(payload['heartRate']),
        }),
      'deviceRealBloodOxygen' => _liveHealthRecord(HealthMetric.bloodOxygen, {
        'value': _number(payload['value']),
      }),
      'deviceRealTemperature' => _liveHealthRecord(
        HealthMetric.bodyTemperature,
        {'value': _number(payload['value'])},
      ),
      'deviceRealBloodGlucose' => _liveHealthRecord(HealthMetric.bloodGlucose, {
        'value': _number(payload['value']),
      }),
      'deviceRealHRV' => _liveHealthRecord(HealthMetric.hrv, {
        'value': _number(payload['value']),
      }),
      'deviceSportStateChange' => _sportStateEvent(payload),
      'deviceRealSport' => _sportDataEvent(payload),
      'deviceControlPhotoStateChange' when _isPhotoCaptureState(payload) =>
        WearableEvent(type: 'cameraShutter', payload: payload),
      'deviceWatchFaceChange' || 'deviceJieLiWatchFaceChange' => WearableEvent(
        type: 'deviceFeatureProgress',
        payload: {'feature': 'watch_faces', ...payload},
      ),
      _ => null,
    };
    if (mapped != null) {
      _events.add(mapped);
      final recordMetric = HealthMetric.fromWire('${mapped.payload['type']}');
      if (mapped.type == 'healthRecord' &&
          _activeMeasurementMetric == recordMetric) {
        _activeMeasurementMetric = null;
        _measurementStartedAt = null;
      }
    }
  }

  static bool _isPhotoCaptureState(Map<String, Object?> payload) {
    final raw = payload['value'] ?? payload['state'] ?? payload['index'];
    if (raw is num) return raw.toInt() == 2;
    final normalized = '${raw ?? ''}'.trim().toLowerCase();
    return normalized == '2' ||
        normalized == 'photo' ||
        normalized == 'take_photo';
  }

  WearableEvent _sportStateEvent(Map<String, Object?> payload) {
    final state = _number(payload['state'] ?? payload['value'])?.toInt() ?? -1;
    final type = _number(payload['sportType'])?.toInt();
    if (state == YuchengSportState.stop) {
      _activeSportType = null;
    } else if (type != null && type > 0) {
      _activeSportType = type;
    }
    final mode = _modeForSportType(type);
    final eventPayload = <String, Object?>{
      'value': switch (state) {
        YuchengSportState.stop => 'stopped',
        YuchengSportState.pause => 'paused',
        _ => 'running',
      },
      'state': state,
    };
    if (type != null) eventPayload['sportType'] = type;
    if (mode != null) eventPayload['mode'] = mode.wireName;
    return WearableEvent(type: 'sportState', payload: eventPayload);
  }

  WearableEvent _sportDataEvent(Map<String, Object?> payload) {
    final normalized = <String, Object?>{};
    void add(String key, Object? raw) {
      final value = _number(raw);
      if (value != null && value.isFinite && value >= 0) {
        normalized[key] = value;
      }
    }

    add('durationSeconds', payload['time']);
    if (!activitySleepOnly) add('heartRate', payload['heartRate']);
    add('steps', payload['step']);
    add('distanceMeters', payload['distance']);
    add('calories', payload['calories']);
    if (!activitySleepOnly) add('vo2max', payload['vo2max']);
    return WearableEvent(type: 'sportData', payload: normalized);
  }

  static SportMode? _modeForSportType(int? type) => switch (type) {
    0x0F => SportMode.running,
    0x10 => SportMode.walking,
    0x03 => SportMode.cycling,
    0x1B => SportMode.hiking,
    0x0B => SportMode.mountaineering,
    _ => null,
  };

  WearableEvent? _liveHealthRecord(
    HealthMetric metric,
    Map<String, num?> rawValues,
  ) {
    final values = <String, num>{
      for (final entry in rawValues.entries)
        if (entry.value != null && entry.value!.isFinite && entry.value! > 0)
          entry.key: entry.value!,
    };
    final hasRequiredValues = switch (metric) {
      HealthMetric.bloodPressure =>
        values.containsKey('systolic') && values.containsKey('diastolic'),
      _ => values.containsKey('value'),
    };
    if (!hasRequiredValues) return null;
    final watchSpotCheck =
        _isW8SpotMetric(metric) && _activeMeasurementMetric == metric;
    if (watchSpotCheck) {
      final high = values['systolic'];
      final low = values['diastolic'];
      if (high == null ||
          high < 60 ||
          high > 300 ||
          low == null ||
          low < 20 ||
          low > 200 ||
          high <= low) {
        return null;
      }
    }
    final now = DateTime.now();
    final record = HealthRecord(
      id: 'yc-live-${metric.wireName}-${now.toUtc().microsecondsSinceEpoch}',
      metric: metric,
      values: values,
      unit: metric.defaultUnit,
      measuredAt: now.toUtc(),
      timezone: _timezoneOffset(now.timeZoneOffset),
      deviceId: _deviceId ?? '',
      firmwareVersion: _firmware,
      quality: 'device_reported',
      source: MeasurementSource.wearable,
      origin: watchSpotCheck ? MeasurementOrigin.appMeasurement : null,
      rawVersion: 1,
    );
    return WearableEvent(type: 'healthRecord', payload: record.toJson());
  }

  void _handleMeasurementState(Map<String, Object?> payload) {
    final metric = _activeMeasurementMetric;
    if (metric == null || metric == HealthMetric.ecg) return;
    final state = _number(payload['state'])?.toInt();
    if (state == 0) {
      unawaited(_finishMeasurementFromHistory(metric));
      return;
    }
    _events.add(
      WearableEvent(
        type: 'measurementProgress',
        payload: {
          'metric': metric.wireName,
          'deviceId': _deviceId,
          'progress': 0,
        },
      ),
    );
  }

  Future<void> _finishMeasurementFromHistory(HealthMetric metric) async {
    final startedAt = _measurementStartedAt;
    final id = _deviceId;
    final generation = _connectionGeneration;
    if (id == null) return;
    bool current() => _ownsMeasurement(id, generation, metric, startedAt);
    if (!current()) return;
    final watchSpotCheck = _isW8SpotMetric(metric);
    final type = switch (metric) {
      HealthMetric.heartRate => YuchengHealthDataType.heartRate,
      HealthMetric.bloodPressure => YuchengHealthDataType.bloodPressure,
      HealthMetric.bloodOxygen ||
      HealthMetric.bodyTemperature ||
      HealthMetric.bloodGlucose ||
      HealthMetric.hrv => YuchengHealthDataType.combined,
      _ => null,
    };
    if (type == null) return;
    try {
      final result = await _client.health(type).timeout(healthReadTimeout);
      if (!current()) return;
      _require(result);
      final records =
          YuchengPayloadMapper.healthRecords(
              deviceId: id,
              firmwareVersion: _firmware,
              rowsByType: {type: result.data ?? const []},
            ).where((record) => record.metric == metric).toList()
            ..sort((a, b) => b.measuredAt.compareTo(a.measuredAt));
      final record = records.firstOrNull;
      final earliest = watchSpotCheck
          ? DateTime.fromMillisecondsSinceEpoch(
              startedAt!.millisecondsSinceEpoch ~/ 1000 * 1000,
              isUtc: true,
            )
          : startedAt!.subtract(const Duration(minutes: 2));
      if (record != null && !record.measuredAt.isBefore(earliest)) {
        _activeMeasurementMetric = null;
        _measurementStartedAt = null;
        _events.add(
          WearableEvent(
            type: 'healthRecord',
            payload:
                (watchSpotCheck
                        ? record.copyWith(
                            origin: MeasurementOrigin.appMeasurement,
                          )
                        : record)
                    .toJson(),
          ),
        );
        return;
      }
    } catch (_) {
      if (!current()) return;
    }
    if (watchSpotCheck) {
      // A real-time result can still follow the stopped status.
      return;
    }
    _activeMeasurementMetric = null;
    _measurementStartedAt = null;
    _events.add(
      const WearableEvent(
        type: 'error',
        payload: {
          'code': 'MEASUREMENT_STOP_FAILED',
          'message': '未收到有效测量结果，请确认戒指已贴合手指后重试',
        },
      ),
    );
  }

  static num? _number(Object? value) =>
      value is num ? value : num.tryParse('$value');

  static String _timezoneOffset(Duration offset) {
    final sign = offset.isNegative ? '-' : '+';
    final totalMinutes = offset.inMinutes.abs();
    final hours = (totalMinutes ~/ 60).toString().padLeft(2, '0');
    final minutes = (totalMinutes % 60).toString().padLeft(2, '0');
    return '$sign$hours:$minutes';
  }
}

class YuchengSavedDevice {
  const YuchengSavedDevice({
    required this.identifier,
    required this.name,
    this.hardwareAddress,
  });

  final String identifier;
  final String name;
  final String? hardwareAddress;
}

abstract interface class YuchengSavedDeviceStore {
  Future<YuchengSavedDevice?> read();
  Future<void> write(YuchengSavedDevice device);
  Future<void> clear();
}

class SecureYuchengSavedDeviceStore implements YuchengSavedDeviceStore {
  const SecureYuchengSavedDeviceStore({this.storageNamespace});

  final String? storageNamespace;
  String get _prefix =>
      'saydian.global.env.${globalStorageNamespace(storageNamespace)}.wearable.yuc';
  String get _identifierKey => '$_prefix.last.identifier';
  String get _nameKey => '$_prefix.last.name';
  String get _hardwareAddressKey => '$_prefix.last.hardware_address';
  final FlutterSecureStorage _storage = safeSecureStorage;

  @override
  Future<YuchengSavedDevice?> read() async {
    final identifier = (await _storage.read(key: _identifierKey))?.trim() ?? '';
    final name = (await _storage.read(key: _nameKey))?.trim() ?? '';
    if (identifier.isEmpty || name.isEmpty) return null;
    final hardwareAddress = (await _storage.read(
      key: _hardwareAddressKey,
    ))?.trim();
    return YuchengSavedDevice(
      identifier: identifier,
      name: name,
      hardwareAddress: hardwareAddress?.isEmpty == true
          ? null
          : hardwareAddress,
    );
  }

  @override
  Future<void> write(YuchengSavedDevice device) async {
    await _storage.write(key: _identifierKey, value: device.identifier);
    await _storage.write(key: _nameKey, value: device.name);
    await _storage.write(
      key: _hardwareAddressKey,
      value: device.hardwareAddress,
    );
  }

  @override
  Future<void> clear() => Future.wait([
    _storage.delete(key: _identifierKey),
    _storage.delete(key: _nameKey),
    _storage.delete(key: _hardwareAddressKey),
  ]).then((_) {});
}
