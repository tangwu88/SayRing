import 'package:flutter_test/flutter_test.dart';
import 'package:saydian_app/domain/health_source_policy.dart';
import 'package:saydian_app/domain/models.dart';

HealthRecord _record(
  String id, {
  HealthMetric metric = HealthMetric.heartRate,
  num value = 72,
  String category = 'ring',
  String deviceId = 'ring-a',
  String measuredAt = '2026-09-13T01:00:00Z',
  String timezone = '+00:00',
}) => HealthRecord(
  id: id,
  metric: metric,
  values: {'value': value},
  unit: metric.defaultUnit,
  measuredAt: DateTime.parse(measuredAt),
  timezone: timezone,
  deviceId: deviceId,
  firmwareVersion: '',
  quality: 'valid',
  source: MeasurementSource.wearable,
  rawVersion: 1,
  sourceDeviceCategory: category,
);

void main() {
  test(
    'selected U19 uses its valid history without summing another device',
    () {
      final selected = ringPreferredHealthRecords([
        _record('ring-steps', metric: HealthMetric.steps, value: 100),
        _record(
          'watch-steps',
          metric: HealthMetric.steps,
          value: 50,
          category: 'watch',
          deviceId: 'urion:watch-a',
        ),
        _record(
          'invalid-watch',
          category: 'watch',
          deviceId: 'urion:watch-a',
        ).copyWith(quality: 'invalid'),
        _record('valid-ring-heart'),
      ], preferredDeviceId: 'urion:watch-a');
      expect(selected.map((r) => r.id), ['watch-steps', 'valid-ring-heart']);
    },
  );
  for (final vendor in ['yucheng', 'veepoo']) {
    test(
      'selected $vendor watch takes priority over a ring for the same day',
      () {
        final rows = [
          _record('ring'),
          _record('selected', category: 'watch', deviceId: '$vendor:one'),
          _record('other', category: 'watch', deviceId: '$vendor:two'),
        ];
        expect(
          ringPreferredHealthRecords(
            rows,
            preferredDeviceId: '$vendor:one',
          ).map((r) => r.id),
          ['selected'],
        );
        expect(ringPreferredHealthRecords(rows).map((r) => r.id), ['ring']);
      },
    );
  }
  test('ring wins per metric and missing ring metric falls back to watch', () {
    final selected = ringPreferredHealthRecords([
      _record('ring-heart'),
      _record('watch-heart', category: 'watch', deviceId: 'watch-a'),
      _record(
        'watch-oxygen',
        metric: HealthMetric.bloodOxygen,
        value: 98,
        category: 'watch',
        deviceId: 'watch-a',
      ),
    ]);
    expect(selected.map((record) => record.id), ['ring-heart', 'watch-oxygen']);
  });

  test('real zero is retained and latest cumulative snapshot wins', () {
    final selected = ringPreferredHealthRecords([
      _record(
        'zero',
        metric: HealthMetric.steps,
        value: 0,
        measuredAt: '2026-09-13T01:00:00Z',
      ),
      _record(
        'latest',
        metric: HealthMetric.steps,
        value: 12,
        measuredAt: '2026-09-13T02:00:00Z',
      ),
      _record(
        'watch',
        metric: HealthMetric.steps,
        value: 99,
        category: 'watch',
        deviceId: 'watch-a',
        measuredAt: '2026-09-13T03:00:00Z',
      ),
    ]);
    expect(selected.map((record) => record.id), ['latest']);
  });

  test('unknown historical source is retained without model guessing', () {
    final selected = ringPreferredHealthRecords([
      _record('ring'),
      _record('watch', category: 'watch', deviceId: 'watch-a'),
      _record('legacy', category: '', deviceId: ''),
    ]);
    expect(selected.map((record) => record.id), ['ring', 'legacy']);
  });

  test('daily activity keeps the growing SDK snapshot before id ordering', () {
    for (final vendor in ['coolwear', 'qring']) {
      final first = _record('a-old', metric: HealthMetric.steps, value: 100)
          .copyWith(
            sourceVendor: vendor,
            rawVersion: vendor == 'coolwear' ? 2 : 3,
          );
      final next = _record('z-new', metric: HealthMetric.steps, value: 160)
          .copyWith(
            sourceVendor: vendor,
            rawVersion: vendor == 'coolwear' ? 2 : 3,
          );
      for (final rows in [
        [first, next],
        [next, first],
      ]) {
        final selected = ringPreferredHealthRecords(rows);
        expect(selected, hasLength(1));
        expect(selected.single.id, 'z-new');
        expect(selected.single.values['value'], 160);
      }
    }
  });

  test(
    'record timezone separates local dates and preferred device is honored',
    () {
      final selected = ringPreferredHealthRecords([
        _record(
          'day-one-watch',
          category: 'watch',
          deviceId: 'watch-a',
          measuredAt: '2026-09-12T23:30:00Z',
        ),
        _record(
          'day-two-ring-a',
          deviceId: 'ring-a',
          measuredAt: '2026-09-12T23:30:00Z',
          timezone: '+02:00',
        ),
        _record(
          'day-two-ring-b',
          deviceId: 'ring-b',
          measuredAt: '2026-09-12T23:31:00Z',
          timezone: '+02:00',
        ),
      ], preferredDeviceId: 'ring-a');
      expect(selected.map((record) => record.id), [
        'day-one-watch',
        'day-two-ring-a',
      ]);
    },
  );
}
