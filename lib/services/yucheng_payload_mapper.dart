import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../domain/feature_models.dart';
import '../domain/wellness_release_policy.dart';
import '../domain/models.dart';
import 'yucheng_product_client.dart';

class YuchengPayloadMapper {
  const YuchengPayloadMapper._();

  static DeviceCapabilities capabilities(
    Map<String, Object?> f, {
    bool activitySleepOnly = false,
    bool watchMeasurements = false,
  }) {
    final metrics = <HealthMetric>{};
    if (f['isSupportStep'] == true) {
      metrics.addAll([
        HealthMetric.steps,
        HealthMetric.distance,
        HealthMetric.calories,
      ]);
    }
    if (f['isSupportSleep'] == true) metrics.add(HealthMetric.sleep);
    if (f['isSupportHeartRate'] == true) metrics.add(HealthMetric.heartRate);
    if (f['isSupportBloodPressure'] == true) {
      metrics.add(HealthMetric.bloodPressure);
    }
    if (f['isSupportBloodOxygen'] == true) {
      metrics.add(HealthMetric.bloodOxygen);
    }
    if (f['isSupportTemperature'] == true) {
      metrics.add(HealthMetric.bodyTemperature);
    }
    if (f['isSupportBloodGlucose'] == true) {
      metrics.add(HealthMetric.bloodGlucose);
    }
    if (f['isSupportHRV'] == true) metrics.add(HealthMetric.hrv);
    if (watchMeasurements && f['isSupportRealTimeECG'] == true) {
      metrics.add(HealthMetric.ecg);
    }
    final manualMetrics = <HealthMetric>{};
    void addManual(String key, HealthMetric metric) {
      if (f[key] == true) manualMetrics.add(metric);
    }

    addManual('isSupportStartHeartRateMeasurement', HealthMetric.heartRate);
    addManual(
      'isSupportStartBloodPressureMeasurement',
      HealthMetric.bloodPressure,
    );
    addManual('isSupportStartBloodOxygenMeasurement', HealthMetric.bloodOxygen);
    addManual(
      'isSupportStartBodyTemperatureMeasurement',
      HealthMetric.bodyTemperature,
    );
    addManual(
      'isSupportStartBloodGlucoseMeasurement',
      HealthMetric.bloodGlucose,
    );
    if (watchMeasurements) {
      addManual('isSupportRealTimeECG', HealthMetric.ecg);
      if (manualMetrics.contains(HealthMetric.bloodPressure)) {
        metrics.add(HealthMetric.bloodPressure);
      }
    }
    final features = <DeviceFeature>{};
    void add(String key, DeviceFeature feature) {
      if (f[key] == true) features.add(feature);
    }

    add('isSupportFindDevice', DeviceFeature.findWatch);
    add('isSupportCamera', DeviceFeature.camera);
    add('isSupportCall', DeviceFeature.phoneCalls);
    add('isSupportAddressBook', DeviceFeature.contacts);
    add('isSupportAlarm', DeviceFeature.alarms);
    add('isSupportWeather', DeviceFeature.weather);
    if (!activitySleepOnly) {
      add('isSupportHealthMonitoring', DeviceFeature.healthMonitoring);
    }
    final hasWatchMonitoring =
        watchMeasurements && f['hasMonitoringReadback'] == true;
    if (hasWatchMonitoring) features.add(DeviceFeature.healthMonitoring);
    add('isSupportScreen', DeviceFeature.screenDisplay);
    add('isSupportWatchFace', DeviceFeature.watchFaces);
    final implementedFeatures = {
      if (hasWatchMonitoring) DeviceFeature.healthMonitoring,
      DeviceFeature.findWatch,
      DeviceFeature.camera,
      DeviceFeature.watchFaces,
    };
    final sportModes = <SportMode>{};
    if (f['isSupportOutdoorRunning'] == true) {
      sportModes.add(SportMode.running);
    }
    if (f['isSupportOutdoorWalking'] == true) {
      sportModes.add(SportMode.walking);
    }
    if (f['isSupportRiding'] == true) sportModes.add(SportMode.cycling);
    if (f['isSupportOnFoot'] == true) sportModes.add(SportMode.hiking);
    if (f['isSupportMountaineering'] == true) {
      sportModes.add(SportMode.mountaineering);
    }
    final allowedWatch = watchMeasurements
        ? WellnessReleasePolicy.watchMeasurementMetrics
        : const <HealthMetric>{};
    return DeviceCapabilities(
      metrics: activitySleepOnly
          ? metrics.intersection({
              ...WellnessReleasePolicy.activitySleepMetrics,
              ...allowedWatch,
            })
          : metrics,
      manualMetrics: activitySleepOnly
          ? manualMetrics.intersection(allowedWatch)
          : manualMetrics,
      sportModes: sportModes,
      features: features,
      integratedFeatures: features.intersection(implementedFeatures),
      supportsSportPause: f['isSupportSportPause'] == true,
      supportsBackgroundSync: true,
      supportsWatchFaces: features.contains(DeviceFeature.watchFaces),
      supportsOta: f['isSupportOta'] == true,
    );
  }

  static List<HealthRecord> healthRecords({
    required String deviceId,
    required String firmwareVersion,
    required Map<int, List<Map<String, Object?>>> rowsByType,
  }) {
    final output = <HealthRecord>[];
    final deviceFingerprint = _deviceFingerprint(deviceId);
    for (final entry in rowsByType.entries) {
      for (final row in entry.value) {
        final seconds = _num(row['startTimeStamp'])?.toInt();
        if (seconds == null || seconds <= 0) continue;
        final at = DateTime.fromMillisecondsSinceEpoch(
          seconds * 1000,
          isUtc: true,
        );
        final timezone = _localTimezone(at);
        void add(HealthMetric metric, Map<String, num> values) {
          if (values.isEmpty || values.values.any((v) => v <= 0)) return;
          output.add(
            HealthRecord(
              id: 'yc-$deviceFingerprint-${metric.wireName}-$seconds',
              metric: metric,
              values: values,
              unit: metric.defaultUnit,
              measuredAt: at,
              timezone: timezone,
              deviceId: deviceId,
              firmwareVersion: firmwareVersion,
              quality: 'sdk',
              source: MeasurementSource.wearable,
              rawVersion: 1,
            ),
          );
        }

        if (entry.key == YuchengHealthDataType.step) {
          final steps = _num(row['step']);
          if (steps != null) add(HealthMetric.steps, {'value': steps});
          final distance = _num(row['distance']);
          if (distance != null) {
            add(HealthMetric.distance, {'value': distance / 1000});
          }
          final calories = _num(row['calories']);
          if (calories != null) add(HealthMetric.calories, {'value': calories});
        } else if (entry.key == YuchengHealthDataType.sleep) {
          final total =
              (_num(row['deepSleepSeconds']) ?? 0) +
              (_num(row['lightSleepSeconds']) ?? 0) +
              (_num(row['remSleepSeconds']) ?? 0);
          add(HealthMetric.sleep, {'value': total / 3600});
        } else if (entry.key == YuchengHealthDataType.heartRate) {
          final v = _num(row['heartRate']);
          if (v != null) add(HealthMetric.heartRate, {'value': v});
        } else if (entry.key == YuchengHealthDataType.bloodPressure) {
          final s = _num(row['systolicBloodPressure']),
              d = _num(row['diastolicBloodPressure']);
          if (s != null && d != null) {
            add(HealthMetric.bloodPressure, {'systolic': s, 'diastolic': d});
          }
        } else if (entry.key == YuchengHealthDataType.combined) {
          final values = <Object?, HealthMetric>{
            'bloodOxygen': HealthMetric.bloodOxygen,
            'bloodGlucose': HealthMetric.bloodGlucose,
            'temperature': HealthMetric.bodyTemperature,
            'hrv': HealthMetric.hrv,
          };
          for (final e in values.entries) {
            final v = _num(row[e.key]);
            if (v != null) add(e.value, {'value': v});
          }
        }
      }
    }
    return output;
  }

  static List<SportRecord> sportRecords({
    required String deviceId,
    required List<Map<String, Object?>> rows,
  }) {
    final deviceFingerprint = _deviceFingerprint(deviceId);
    return rows.map((row) {
      final seconds = _num(row['startTimeStamp'])?.toInt() ?? 0;
      final mode = switch (_num(row['sportType'])?.toInt()) {
        0x03 => SportMode.cycling,
        0x0B => SportMode.mountaineering,
        0x10 => SportMode.walking,
        0x1B => SportMode.hiking,
        _ => SportMode.running,
      };
      return SportRecord(
        id: 'yc-$deviceFingerprint-sport-${mode.wireName}-$seconds',
        mode: mode,
        startedAt: seconds > 0
            ? DateTime.fromMillisecondsSinceEpoch(seconds * 1000, isUtc: true)
            : null,
        durationSeconds: _num(row['sportTime'])?.toInt() ?? 0,
        distanceKm: (_num(row['distance']) ?? 0) / 1000,
        calories: (_num(row['calories']) ?? 0).toDouble(),
        steps: _num(row['steps'] ?? row['step'])?.toInt() ?? 0,
        heartRate: _num(row['heartRate'])?.toInt() ?? 0,
        minimumHeartRate: _num(row['minimumHeartRate'])?.toInt() ?? 0,
        maximumHeartRate: _num(row['maximumHeartRate'])?.toInt() ?? 0,
      );
    }).toList();
  }

  static String _deviceFingerprint(String deviceId) => sha256
      .convert(utf8.encode(deviceId.trim().toLowerCase()))
      .toString()
      .substring(0, 16);

  static num? _num(Object? value) =>
      value is num ? value : num.tryParse('$value');

  static String _localTimezone(DateTime instant) {
    final offset = instant.toLocal().timeZoneOffset;
    final totalMinutes = offset.inMinutes;
    final absoluteMinutes = totalMinutes.abs();
    final hours = (absoluteMinutes ~/ 60).toString().padLeft(2, '0');
    final minutes = (absoluteMinutes % 60).toString().padLeft(2, '0');
    return '${totalMinutes < 0 ? '-' : '+'}$hours:$minutes';
  }
}
