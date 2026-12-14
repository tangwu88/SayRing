import 'ring_experience.dart';

class CardioPressure {
  CardioPressure.fromJson(Map<String, Object?> json)
    : key = json['key'] as String,
      at = DateTime.parse(json['observedAt'] as String).toLocal(),
      watch = json['source'] == 'cuff_watch',
      model = json['model'] as String?,
      systolic = json['systolic'] as num,
      diastolic = json['diastolic'] as num,
      count = ringRows(json['readings']).length;

  final String key;
  final DateTime at;
  final bool watch;
  final String? model;
  final num systolic, diastolic;
  final int count;
}

class CardioRisk {
  CardioRisk.fromJson(Map<String, Object?> json)
    : status = json['status'] as String,
      on = DateTime.parse(json['evaluatedOn'] as String),
      actualAge = json['actualAge'] as num?,
      longTerm = json['horizonYears'] == 30,
      age = switch (ringMap(json['riskAge'])) {
        {'kind': 'estimate', 'years': final num years} => years,
        {'kind': 'below_range'} => '<30',
        {'kind': 'above_range'} => '>74',
        _ => null,
      },
      riskPercent =
          (json['horizonYears'] == 30
                  ? json['risk30yPercent']
                  : json['risk10yPercent'])
              as num?,
      issues = (json['issues'] as List).whereType<String>().toSet(),
      pressure = json['pressure'] == null
          ? null
          : CardioPressure.fromJson(ringMap(json['pressure']));

  final String status;
  final bool longTerm;
  final DateTime on;
  final num? actualAge, riskPercent;
  final Object? age;
  final Set<String> issues;
  final CardioPressure? pressure;
  bool get ready =>
      status == 'READY' && (longTerm || age != null) && riskPercent != null;
}

class CardioTrend {
  CardioTrend.fromJson(Map<String, Object?> json)
    : key = json['key'] as String,
      metric = json['metric'] as String,
      unit = json['unit'] as String,
      reference = json['kind'] == 'reference',
      points = {
        for (final point in ringRows(json['points']))
          if (point['date'] case final String date)
            if (point[json['kind'] == 'reference' ? 'value' : 'eligibleValue']
                case final num value when value.isFinite)
              date: value,
      };

  final String key, metric, unit;
  final bool reference;
  final Map<String, num> points;
}

class CardioReport {
  CardioReport.fromJson(Map<String, Object?> json)
    : id = json['id'] as String,
      status = json['status'] as String,
      on = DateTime.parse(
        (json['generatedAt'] ?? json['createdAt']) as String,
      ).toLocal(),
      digest = json['inputDigest'] as String,
      risk = CardioRisk.fromJson(ringMap(json['risk'])),
      content = ringMap(json['content']),
      english = ringMap(json['english']),
      evidence = ringRows(json['evidence']);

  final String id, status, digest;
  final DateTime on;
  final CardioRisk risk;
  final Map<String, Object?> content, english;
  final List<Map<String, Object?>> evidence;
  bool get running => status == 'QUEUED' || status == 'GENERATING';
  bool get ready => status == 'READY' && content.isNotEmpty;
  bool get failed => status == 'FAILED' || status == 'REVOKED';

  // Older reports can include provider/formula descriptions in result rows.
  // Select complete observations without rewriting any of the health claims.
  static final _methodText = RegExp(
    r'Framingham|弗雷明[汉翰]|千问|Qwen|模型|\b(?:AI|language|risk|statistical) models?\b',
    caseSensitive: false,
  );

  static final _sentenceBreak = RegExp(r'(?<=[。！？])|(?<=[.!?])\s+|[\r\n]+');

  ({String? summary, String? step, Set<String> more}) insights({
    required bool useEnglish,
  }) {
    final body = useEnglish && english.isNotEmpty ? english : content;
    Iterable<String> lines(String key) => ringRows(body[key])
        .map((row) => row['text'])
        .whereType<String>()
        .expand(
          (line) => _methodText.hasMatch(line)
              ? line
                    .split(_sentenceBreak)
                    .where((s) => !_methodText.hasMatch(s))
              : [line],
        )
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty);
    final findings = {...lines('summary'), ...lines('insights')};
    final summary = findings.firstOrNull;
    final suggestions = lines('suggestions').toSet()..remove(summary);
    final step = suggestions.firstOrNull;
    final more = {...findings, ...suggestions}..removeAll([summary, step]);
    return (summary: summary, step: step, more: more);
  }
}

class CardioView {
  CardioView.fromJson(Map<String, Object?> json)
    : risk = CardioRisk.fromJson(ringMap(json['risk'])),
      pressures = ringRows(
        json['pressureOptions'],
      ).map(CardioPressure.fromJson).toList(growable: false),
      digest = json['inputDigest'] as String,
      report = json['report'] == null
          ? null
          : CardioReport.fromJson(ringMap(json['report'])),
      window = ringMap(ringMap(json['trends'])['period']),
      trends = ringRows(ringMap(json['trends'])['series'])
          .map(CardioTrend.fromJson)
          .where((series) => series.points.isNotEmpty)
          .toList(growable: false),
      availability = ringMap(json['availability']),
      share = ringMap(json['shareCard']);

  final CardioRisk risk;
  final List<CardioPressure> pressures;
  final String digest;
  final CardioReport? report;
  final List<CardioTrend> trends;
  final Map<String, Object?> window, availability, share;

  bool get stale => report != null && report!.digest != digest;
  bool get needsAnalysis => stale || report == null || report!.failed;
  bool get canGenerate => availability['canGenerate'] == true;
  int get credits => availability['credits'] as int? ?? 0;
  bool get canGenerateAfterPermission =>
      !canGenerate &&
      credits > 0 &&
      blocks.difference({'consent'}).isEmpty &&
      blocks.contains('consent');
  Set<String> get blocks {
    if (availability['blocks'] case final List<Object?> values) {
      return values.whereType<String>().toSet();
    }
    // The deployed dashboard returned human-readable reasons before adding codes.
    return {
      for (final reason
          in (availability['reasons'] as List? ?? const []).whereType<String>())
        if (reason.contains('健康 AI 分析说明'))
          'consent'
        else if (reason.contains('健康报告次数'))
          'credits'
        else if (reason.contains('3天'))
          'data'
        else
          'service',
    };
  }

  List<String> get dates => (window['dates'] as List? ?? const [])
      .whereType<String>()
      .toList(growable: false);
}

typedef CardioSelection = ({String? key, bool restingConfirmed});

const CardioSelection defaultCardioSelection = (
  key: null,
  restingConfirmed: false,
);

Map<String, Object?> cardioPeriodInput(
  int days,
  CardioSelection selection, {
  bool? cancerHistory,
}) => {
  'days': days,
  if (selection.key != null) 'pressureKey': selection.key,
  if (selection.restingConfirmed) 'restingConfirmed': true,
  'cancerHistory': ?cancerHistory,
};

String cardioRiskPercent(num value, String Function(num) format) {
  if (value < .01) return '<${format(.01)}%';
  if (value > 99.99) return '>${format(99.99)}%';
  return '${format(value)}%';
}
