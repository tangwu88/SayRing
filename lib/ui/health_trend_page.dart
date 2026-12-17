import '../l10n/global_locale_controller.dart';
import '../l10n/ui_labels.dart';
import 'dart:async';
import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../domain/models.dart';
import '../domain/health_record_units.dart';
import '../domain/wellness_release_policy.dart';
import '../services/app_controller.dart';
import '../services/health_analysis.dart';
import '../services/health_view_data_source.dart';
import 'app_theme.dart';
import 'health_ui_owner.dart';
import 'prototype_pages.dart';
import 'sleep_detail_widgets.dart' show SleepTimelineCard, sleepMinutesLabel;
import 'sleep_ai_report_page.dart';
import 'wellness_release.dart';
import 'widgets/usage_info_button.dart';

class HealthMetricMiniChart extends StatefulWidget {
  const HealthMetricMiniChart({
    required this.controller,
    required this.metric,
    required this.color,
    this.showEmptyLabel = true,
    this.height = 38,
    this.fitToSamples = false,
    this.records,
    super.key,
  });

  final AppController controller;
  final HealthMetric metric;
  final Color color;
  final bool showEmptyLabel;
  final double height;

  /// Fits the plot to actual samples and shows their time bounds below it.
  /// [height] remains the plotting height; time labels use natural text height.
  final bool fitToSamples;
  final List<HealthRecord>? records;

  @override
  State<HealthMetricMiniChart> createState() => _HealthMetricMiniChartState();
}

class _HealthMetricMiniChartState extends State<HealthMetricMiniChart> {
  AppController get controller => widget.controller;
  HealthMetric get metric => widget.metric;
  Color get color => widget.color;
  bool get showEmptyLabel => widget.showEmptyLabel;
  double get height => widget.height;
  bool get fitToSamples => widget.fitToSamples;
  List<HealthRecord>? get records => widget.records;
  Future<List<HealthRecord>>? _future;
  AppController? _source;
  List<HealthRecord>? _revision;
  List<HealthRecord>? _provided;
  String? _owner, _device;
  HealthMetric? _metric;
  DateTime? _day;

  Future<List<HealthRecord>> _samples(DateTime start, DateTime end) {
    // Rebuilds for battery/scan/progress are not new health data. Keep the
    // in-flight/completed read; invalidate on records, owner, device or day.
    final revision = records == null ? controller.healthRecords : null;
    final owner = records == null ? controller.session?.memberId : null;
    final device = records == null ? controller.connectedDevice?.id : null;
    if (_future == null ||
        !identical(_source, controller) ||
        !identical(_revision, revision) ||
        !identical(_provided, records) ||
        _owner != owner ||
        _device != device ||
        _metric != metric ||
        _day != start) {
      _source = controller;
      _revision = revision;
      _provided = records;
      _owner = owner;
      _device = device;
      _metric = metric;
      _day = start;
      _future = records != null
          ? Future.value(records)
          : controller.loadHealthRecords(
              metric: metric,
              start: start,
              end: end,
            );
    }
    return _future!;
  }

  @override
  Widget build(BuildContext context) {
    if (!controller.isMetricAvailableInRelease(metric)) {
      _future = null;
      return const SizedBox.shrink();
    }
    final now = DateTime.now();
    final start = DateTime(now.year, now.month, now.day);
    final end = DateTime(now.year, now.month, now.day + 1);
    Widget bounded(Widget child) => SizedBox(height: height, child: child);
    return SizedBox(
      // Reserve the same chart/time-label height while loading and after data
      // arrives, so a two-column row cannot jump under a scrolling finger.
      height: fitToSamples
          ? height +
                6 +
                (MediaQuery.textScalerOf(context).scale(13) * 1.5).ceil()
          : height,
      child: FutureBuilder<List<HealthRecord>>(
        future: _samples(start, end),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return SizedBox(height: height);
          }
          if (snapshot.hasError) {
            return bounded(
              Text(
                context.l10n.trendUnavailable,
                style: TextStyle(color: SaydianColors.muted),
              ),
            );
          }
          // A mini chart only shows one displayed day. Explicit records can come from
          // a larger local/remote history; never join different dates at the
          // same clock hour or accidentally chart another metric.
          final records = (snapshot.data ?? const <HealthRecord>[]).where((
            record,
          ) {
            final at = HealthAnalysisService.displayTime(record);
            return record.metric == metric &&
                !at.isBefore(start) &&
                at.isBefore(end);
          }).toList();
          final pending = records.any(hasUnconfirmedCalorieUnit);
          records.removeWhere(hasUnconfirmedCalorieUnit);
          if (pending && records.isEmpty) {
            return bounded(
              Text(
                uiCopy(context, "单位待确认"),
                style: TextStyle(color: SaydianColors.muted),
              ),
            );
          }
          if (records.isEmpty && !showEmptyLabel) {
            return SizedBox(height: height);
          }
          if (records.length < 2) {
            return bounded(
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  records.isEmpty
                      ? uiCopy(context, "暂无数据")
                      : uiCopy(context, "仅 1 条记录"),
                  style: const TextStyle(
                    color: SaydianColors.muted,
                    fontSize: 13,
                  ),
                ),
              ),
            );
          }
          final data = const HealthAnalysisService().analyze(
            metric: metric,
            records: records,
            previousRecords: const [],
            period: HealthTrendPeriod.day,
            anchor: now,
          );
          if (data.points.length < 2) return SizedBox(height: height);
          double clockHour(DateTime at) =>
              at.hour +
              at.minute / 60 +
              at.second / 3600 +
              at.millisecond / 3600000;
          final first = data.points.first.at;
          final last = data.points.last.at;
          final firstX = clockHour(first);
          final lastX = clockHour(last);
          if (fitToSamples && lastX <= firstX) {
            // A time range needs distinct instants; keep the existing empty
            // plot rather than manufacturing horizontal spacing.
            return SizedBox(height: height);
          }
          final timeFormat = DateFormat(
            last.difference(first) < const Duration(minutes: 1)
                ? 'HH:mm:ss'
                : 'HH:mm',
          );
          final firstLabel = timeFormat.format(first);
          final lastLabel = timeFormat.format(last);
          final chart = LineChart(
            LineChartData(
              minX: fitToSamples ? firstX : 0,
              maxX: fitToSamples ? lastX : 24,
              gridData: const FlGridData(show: false),
              borderData: FlBorderData(show: false),
              titlesData: const FlTitlesData(show: false),
              lineTouchData: const LineTouchData(enabled: false),
              lineBarsData: [
                LineChartBarData(
                  spots: data.points
                      .map((point) => FlSpot(clockHour(point.at), point.value))
                      .toList(),
                  isCurved: false,
                  color: color,
                  barWidth: 2.6,
                  dotData: const FlDotData(show: false),
                  belowBarData: BarAreaData(
                    show: true,
                    gradient: LinearGradient(
                      colors: [
                        color.withValues(alpha: 0.17),
                        color.withValues(alpha: 0.01),
                      ],
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                    ),
                  ),
                ),
              ],
            ),
            duration: Duration.zero,
          );
          return Semantics(
            label: fitToSamples
                ? uiCopy(
                    context,
                    "{p0}今日趋势，{p1} 至 {p2}，共{p3}个数据点",
                    parameters: [
                      uiCopy(context, metric.label),
                      firstLabel,
                      lastLabel,
                      data.points.length,
                    ],
                  )
                : uiCopy(
                    context,
                    "{p0}今日趋势，共{p1}个数据点",
                    parameters: [
                      uiCopy(context, metric.label),
                      data.points.length,
                    ],
                  ),
            child: fitToSamples
                ? Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      bounded(chart),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Expanded(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Text(
                                firstLabel,
                                key: const Key('health-mini-first-time'),
                                maxLines: 1,
                                softWrap: false,
                                style: const TextStyle(
                                  color: SaydianColors.muted,
                                  fontSize: 13,
                                  height: 1.5,
                                ),
                              ),
                            ),
                          ),
                          Expanded(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerRight,
                              child: Text(
                                lastLabel,
                                key: const Key('health-mini-last-time'),
                                textAlign: TextAlign.end,
                                maxLines: 1,
                                softWrap: false,
                                style: const TextStyle(
                                  color: SaydianColors.muted,
                                  fontSize: 13,
                                  height: 1.5,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  )
                : bounded(chart),
          );
        },
      ),
    );
  }
}

class HealthTrendPage extends StatefulWidget {
  const HealthTrendPage({
    required this.controller,
    required this.metric,
    this.onMeasure,
    this.initialDate,
    this.initialPeriod = HealthTrendPeriod.day,
    this.dataSource,
    super.key,
  });

  final AppController controller;
  final HealthMetric metric;
  final DateTime? initialDate;
  final HealthTrendPeriod initialPeriod;
  final HealthViewDataSource? dataSource;

  /// Receives this page's live context, not the context of the card that
  /// opened it (which can be disposed during a device reconnect).
  final Future<void> Function(BuildContext)? onMeasure;

  @override
  State<HealthTrendPage> createState() => _HealthTrendPageState();
}

class _HealthTrendPageState extends State<HealthTrendPage> {
  static const _analysis = HealthAnalysisService();

  late HealthTrendPeriod _period;
  late DateTime _anchor;
  String? _selectedValueKey;
  bool _loading = true;
  Object? _error;
  bool _measuring = false;
  List<HealthRecord> _records = const [];
  List<HealthRecord> _previousRecords = const [];
  int _loadGeneration = 0;
  late (bool, String?, String?) _account;
  Timer? _sleepRefresh;

  HealthTrendData get _data => _analysis.analyze(
    metric: widget.metric,
    records: _records,
    previousRecords: _previousRecords,
    period: _period,
    anchor: _anchor,
    selectedValueKey: _selectedValueKey,
  );

  @override
  void initState() {
    super.initState();
    _period = widget.initialPeriod;
    _anchor = widget.initialDate?.toLocal() ?? DateTime.now();
    _account = healthUiOwnerKey(widget.controller);
    _readFeatureGeneration = _featureGeneration;
    widget.controller.addListener(_onControllerChanged);
    widget.dataSource?.addListener(_onSourceChanged);
    _load();
  }

  @override
  void dispose() {
    _loadGeneration++;
    _sleepRefresh?.cancel();
    widget.controller.removeListener(_onControllerChanged);
    widget.dataSource?.removeListener(_onSourceChanged);
    super.dispose();
  }

  int? _readFeatureGeneration;
  int? get _featureGeneration => widget.controller.isWellnessOnly
      ? widget.controller.healthReleasePolicy.readOnlyFeatures?.generation
      : null;

  void _onControllerChanged() {
    if (!mounted) return;
    final account = healthUiOwnerKey(widget.controller);
    final featureGeneration = _featureGeneration;
    if (_account != account || _readFeatureGeneration != featureGeneration) {
      _loadGeneration++;
      _account = account;
      _readFeatureGeneration = featureGeneration;
      setState(() {
        _records = const [];
        _previousRecords = const [];
        _loading = false;
      });
      unawaited(_load());
      return;
    }
    setState(() {});
    if (widget.dataSource == null &&
        widget.metric == HealthMetric.sleep &&
        !widget.controller.isDeviceSyncing) {
      _sleepRefresh?.cancel();
      _sleepRefresh = Timer(const Duration(milliseconds: 250), () {
        if (mounted) unawaited(_load(showLoading: false));
      });
    }
  }

  void _onSourceChanged() {
    if (!mounted || widget.dataSource?.valid != false) return;
    _loadGeneration++;
    setState(() {
      _records = const [];
      _previousRecords = const [];
      _loading = false;
      _error = StateError('permission');
    });
  }

  Future<void> _load({bool showLoading = true}) async {
    if (!widget.controller.isMetricAvailableInRelease(widget.metric)) return;
    final generation = ++_loadGeneration;
    if (showLoading) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    final range = HealthTrendRange.forPeriod(_period, _anchor);
    Future<List<HealthRecord>> load(DateTime start, DateTime end) =>
        widget.dataSource != null
        ? widget.dataSource!.load(widget.metric, start, end)
        : widget.metric == HealthMetric.sleep
        ? widget.controller.loadSleepDays(
            start: start,
            end: DateTime(end.year, end.month, end.day - 1),
          )
        : widget.controller.loadHealthRecords(
            metric: widget.metric,
            start: start,
            end: end,
          );
    try {
      final values = await Future.wait([
        load(range.start, range.end),
        load(range.previousStart, range.previousEnd),
      ]);
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        _records = values[0];
        _previousRecords = values[1];
        final keys = HealthAnalysisService.availableValueKeys(
          widget.metric,
          _records,
        );
        if (_selectedValueKey != null && !keys.contains(_selectedValueKey)) {
          _selectedValueKey = null;
        }
        _loading = false;
      });
    } catch (error) {
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        if (widget.dataSource != null) {
          _records = const [];
          _previousRecords = const [];
        }
        _error = error;
        _loading = false;
      });
    }
  }

  void _shift(int direction) {
    setState(() {
      _anchor = HealthTrendRange.shiftAnchor(
        _period,
        _anchor,
        direction,
        today: DateTime.now(),
      );
    });
    _load();
  }

  Future<void> _pickDate() async {
    final today = DateUtils.dateOnly(DateTime.now());
    final initial = _anchor.isAfter(today) ? today : _anchor;
    final earliest = DateTime(2020);
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: initial.isBefore(earliest) ? initial : earliest,
      lastDate: today,
      helpText: uiCopy(context, "选择查看日期"),
    );
    if (picked == null || !mounted) return;
    setState(() => _anchor = picked);
    _load();
  }

  Future<void> _measure() async {
    final onMeasure = widget.onMeasure;
    if (onMeasure == null || _measuring) return;
    setState(() => _measuring = true);
    try {
      final previousResult = widget.controller.measurementResult;
      await onMeasure(context);
      if (!mounted) return;
      var range = HealthTrendRange.forPeriod(_period, _anchor);
      final result = widget.controller.measurementResult;
      if (result != null &&
          !identical(result, previousResult) &&
          result.metric == widget.metric &&
          (result.measuredAt.isBefore(range.start) ||
              !result.measuredAt.isBefore(range.end))) {
        // Follow only the actual new measurement, not a cached/passive value
        // or the wall clock after a cancelled/failed operation.
        _anchor = result.measuredAt.toLocal();
        _records = [];
        _previousRecords = [];
        range = HealthTrendRange.forPeriod(_period, _anchor);
      }
      final cached =
          widget.controller.healthRecords
              .where(
                (record) =>
                    record.metric == widget.metric &&
                    !record.measuredAt.isBefore(range.start) &&
                    record.measuredAt.isBefore(range.end),
              )
              .toList()
            ..sort((a, b) => a.measuredAt.compareTo(b.measuredAt));
      final merged = <String, HealthRecord>{
        for (final record in _records) record.id: record,
        for (final record in cached) record.id: record,
      }.values.toList()..sort((a, b) => a.measuredAt.compareTo(b.measuredAt));
      setState(() {
        if (merged.isNotEmpty) _records = merged;
        _measuring = false;
        _loading = false;
        _error = null;
      });
      // The controller already exposes a valid result in memory. Refresh the
      // encrypted store silently so a busy SQLCipher queue cannot leave the
      // visible measurement button spinning after the result dialog closes.
      unawaited(_load(showLoading: false));
    } finally {
      if (mounted && _measuring) setState(() => _measuring = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.controller.isMetricAvailableInRelease(widget.metric)) {
      return const WellnessReleaseUnavailablePage();
    }
    final range = HealthTrendRange.forPeriod(_period, _anchor);
    final rangeLabel = switch (_period) {
      HealthTrendPeriod.day => DateFormat(
        uiCopy(context, "yyyy年M月d日"),
      ).format(range.start),
      HealthTrendPeriod.week =>
        '${DateFormat(uiCopy(context, "M月d日")).format(range.start)} - ${DateFormat(uiCopy(context, "M月d日")).format(DateTime(range.end.year, range.end.month, range.end.day - 1))}',
      HealthTrendPeriod.month => DateFormat(
        uiCopy(context, "yyyy年M月"),
      ).format(range.start),
    };
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.dataSource == null
              ? context.l10n.metricAnalysis(
                  context.l10n.metricName(widget.metric),
                )
              : '${widget.dataSource!.label} · ${context.l10n.metricName(widget.metric)}',
        ),
      ),
      body: widget.dataSource?.valid == false
          ? Center(
              child: Text(
                widget.dataSource is SavedRingActivitySource
                    ? devicePromptLabel(
                        context,
                        context.l10n.activitySourceChanged,
                      )
                    : context.l10n.carePermissionDenied,
              ),
            )
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                key: Key('health-trend-${widget.metric.wireName}'),
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
                children: [
                  Card(
                    key: const Key('health-trend-controls'),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(12, 12, 12, 14),
                      child: Column(
                        children: [
                          SizedBox(
                            width: double.infinity,
                            child: SegmentedButton<HealthTrendPeriod>(
                              segments: [
                                for (final period in HealthTrendPeriod.values)
                                  ButtonSegment(
                                    value: period,
                                    label: Text(uiCopy(context, period.label)),
                                  ),
                              ],
                              selected: {_period},
                              showSelectedIcon: false,
                              style: ButtonStyle(
                                minimumSize: const WidgetStatePropertyAll(
                                  Size(48, 48),
                                ),
                                backgroundColor:
                                    WidgetStateProperty.resolveWith(
                                      (states) =>
                                          states.contains(WidgetState.selected)
                                          ? SaydianColors.techBlue
                                          : SaydianColors.canvas,
                                    ),
                                foregroundColor:
                                    WidgetStateProperty.resolveWith(
                                      (states) =>
                                          states.contains(WidgetState.selected)
                                          ? Colors.white
                                          : SaydianColors.ink,
                                    ),
                                side: const WidgetStatePropertyAll(
                                  BorderSide.none,
                                ),
                                shape: WidgetStatePropertyAll(
                                  RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                ),
                              ),
                              onSelectionChanged: (selection) {
                                setState(() => _period = selection.single);
                                _load();
                              },
                            ),
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              IconButton(
                                tooltip: uiCopy(
                                  context,
                                  "上一{p0}",
                                  parameters: [uiCopy(context, _period.label)],
                                ),
                                onPressed: () => _shift(-1),
                                icon: const Icon(Icons.chevron_left_rounded),
                              ),
                              Expanded(
                                child: OutlinedButton.icon(
                                  onPressed: _pickDate,
                                  style: OutlinedButton.styleFrom(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 12,
                                    ),
                                  ),
                                  icon: const Icon(
                                    Icons.calendar_month_outlined,
                                    size: 18,
                                  ),
                                  label: Text(
                                    rangeLabel,
                                    textAlign: TextAlign.center,
                                  ),
                                ),
                              ),
                              IconButton(
                                tooltip: uiCopy(
                                  context,
                                  "下一{p0}",
                                  parameters: [uiCopy(context, _period.label)],
                                ),
                                onPressed: range.end.isAfter(DateTime.now())
                                    ? null
                                    : () => _shift(1),
                                icon: const Icon(Icons.chevron_right_rounded),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (widget.dataSource == null && widget.onMeasure != null)
                    ListenableBuilder(
                      listenable: widget.controller,
                      builder: (context, _) {
                        // Recheck the live lease and handshake here. The route
                        // may have opened while disconnected or unsupported.
                        final controller = widget.controller;
                        final policy = controller.healthReleasePolicy;
                        final capabilities = controller.capabilities;
                        final watchBloodPressureSync =
                            policy.hasWatchMeasurementScope &&
                            widget.metric == HealthMetric.bloodPressure &&
                            capabilities?.manualMetrics?.contains(
                                  widget.metric,
                                ) ==
                                false &&
                            capabilities?.supportsHistoryMetric(
                                  widget.metric,
                                ) ==
                                true;
                        if (watchBloodPressureSync) {
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Text(uiCopy(context, '在手表上测完血压后，可同步到这里。')),
                                const SizedBox(height: 8),
                                OutlinedButton.icon(
                                  key: const Key('sync-watch-blood-pressure'),
                                  onPressed: controller.isDeviceHistorySyncing
                                      ? null
                                      : () async {
                                          await controller.syncDeviceData();
                                          if (mounted) await _load();
                                        },
                                  icon: const Icon(Icons.sync_rounded),
                                  label: Text(uiCopy(context, '同步手表血压')),
                                ),
                              ],
                            ),
                          );
                        }
                        if (!policy.allowsManualMeasurement(widget.metric) ||
                            (policy.hasWatchMeasurementScope &&
                                WellnessReleasePolicy.watchMeasurementMetrics
                                    .contains(widget.metric) &&
                                !widget.controller.canMeasureHealthMetric(
                                  widget.metric,
                                )) ||
                            capabilities?.supportsManualMeasurement(
                                  widget.metric,
                                ) !=
                                true) {
                          return const SizedBox.shrink();
                        }
                        return Column(
                          children: [
                            SizedBox(
                              width: double.infinity,
                              child: FilledButton.icon(
                                key: Key(
                                  'health-measure-${widget.metric.wireName}',
                                ),
                                onPressed:
                                    _measuring ||
                                        !widget.controller
                                            .canMeasureHealthMetric(
                                              widget.metric,
                                            )
                                    ? null
                                    : _measure,
                                icon: _measuring
                                    ? const SizedBox.square(
                                        dimension: 18,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                        ),
                                      )
                                    : const Icon(Icons.monitor_heart_outlined),
                                label: Text(
                                  _measuring
                                      ? uiCopy(context, "测量中")
                                      : uiCopy(context, "手动测量"),
                                ),
                              ),
                            ),
                            const SizedBox(height: 14),
                          ],
                        );
                      },
                    ),
                  if (_loading)
                    const Card(
                      child: Padding(
                        padding: EdgeInsets.all(36),
                        child: Center(child: CircularProgressIndicator()),
                      ),
                    )
                  else if (_error != null)
                    _MessageCard(
                      icon: Icons.error_outline_rounded,
                      title: uiCopy(context, "数据读取失败"),
                      detail: uiCopy(context, "请稍后重试。"),
                      action: _load,
                    )
                  else
                    ..._content(_data),
                ],
              ),
            ),
    );
  }

  List<Widget> _content(HealthTrendData data) {
    final keys = HealthAnalysisService.availableValueKeys(
      widget.metric,
      _records,
    );
    return [
      if ((widget.metric == HealthMetric.bodyComposition ||
              widget.metric == HealthMetric.bloodComposition) &&
          keys.isNotEmpty) ...[
        _MetricFieldSelector(
          keys: keys,
          selected: data.valueKey,
          onSelected: (value) => setState(() => _selectedValueKey = value),
        ),
        const SizedBox(height: 12),
      ],
      if (data.records.isEmpty)
        _MessageCard(
          icon: Icons.show_chart_rounded,
          title: uiCopy(context, "该时间段暂无数据"),
        )
      else ...[
        if (data.records.any(hasUnconfirmedCalorieUnit)) ...[
          _MessageCard(
            key: Key('calorie-unit-unconfirmed'),
            icon: Icons.info_outline_rounded,
            title: uiCopy(context, "热量单位待确认"),
            detail: uiCopy(context, "这条记录不计入千卡总量。"),
          ),
          const SizedBox(height: 12),
        ],
        if (widget.metric == HealthMetric.sleep) ...[
          SleepStructureCard(
            record: data.records.first,
            controller: widget.dataSource == null ? widget.controller : null,
            wellnessOnly: widget.controller.isWellnessOnly,
          ),
          if (data.records.first.sleepTimeline?.hasSegments == true)
            SleepTimelineCard(timeline: data.records.first.sleepTimeline!),
          const SizedBox(height: 12),
        ],
        if (widget.metric == HealthMetric.bodyTemperature) ...[
          UsageInfoButton(
            title: uiCopy(context, "皮温说明"),
            message: uiCopy(context, "皮温用于观察个人变化，不等于核心体温。确认体温请使用体温计。"),
          ),
          const SizedBox(height: 12),
        ],
        if (widget.metric == HealthMetric.stress &&
            !widget.controller.isWellnessOnly) ...[
          const _StressRangeCard(),
          const SizedBox(height: 12),
        ],
        _SummaryCard(
          metric: widget.metric,
          summary: data.summary,
          unit: _unit(widget.metric, data.records.first, data.valueKey),
          valueKey: data.valueKey,
        ),
        const SizedBox(height: 12),
        if (widget.metric != HealthMetric.ecg)
          _TrendChartCard(metric: widget.metric, data: data),
        if (widget.metric != HealthMetric.ecg) const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: Text(
                context.l10n.recentData,
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
              ),
            ),
            const SizedBox(width: 12),
            Text(
              uiCopy(context, "{p0} 条", parameters: [data.records.length]),
              style: const TextStyle(color: SaydianColors.muted),
            ),
          ],
        ),
        const SizedBox(height: 10),
        for (final record in data.records.take(6))
          Padding(
            padding: const EdgeInsets.only(bottom: 9),
            child: _RecordTile(
              controller: widget.controller,
              record: record,
              valueKey: data.valueKey,
              readOnly: widget.dataSource != null,
              dataSource: widget.dataSource,
            ),
          ),
        if (data.records.length > 6)
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              key: Key('health-all-records-${widget.metric.wireName}'),
              onPressed: () => _showAllRecords(data),
              icon: const Icon(Icons.list_alt_rounded),
              label: Text(
                uiCopy(
                  context,
                  "查看全部 {p0} 条数据",
                  parameters: [data.records.length],
                ),
              ),
            ),
          ),
      ],
      if (!const {
        HealthMetric.steps,
        HealthMetric.distance,
        HealthMetric.calories,
      }.contains(widget.metric)) ...[
        const SizedBox(height: 8),
        Card(
          child: ExpansionTile(
            key: const Key('health-trend-reference'),
            leading: const Icon(Icons.info_outline_rounded),
            title: Text(context.l10n.trendReferenceOnly),
            childrenPadding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            children: [
              Text(
                context.l10n.trendVariationSafety,
                style: const TextStyle(color: SaydianColors.muted, height: 1.6),
              ),
            ],
          ),
        ),
      ],
    ];
  }

  Future<void> _showAllRecords(HealthTrendData data) =>
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (context) => _permissionGuard(
          FractionallySizedBox(
            heightFactor: .86,
            child: SafeArea(
              top: false,
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 4, 12, 10),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            context.l10n.metricAllData(
                              context.l10n.metricName(widget.metric),
                            ),
                            style: const TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                        Text(
                          uiCopy(
                            context,
                            "{p0} 条",
                            parameters: [data.records.length],
                          ),
                          style: const TextStyle(color: SaydianColors.muted),
                        ),
                        IconButton(
                          tooltip: uiCopy(context, "关闭"),
                          onPressed: () => Navigator.of(context).pop(),
                          icon: const Icon(Icons.close_rounded),
                        ),
                      ],
                    ),
                  ),
                  const Divider(),
                  Expanded(
                    child: ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                      itemCount: data.records.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 9),
                      itemBuilder: (context, index) => _RecordTile(
                        controller: widget.controller,
                        record: data.records[index],
                        valueKey: data.valueKey,
                        readOnly: widget.dataSource != null,
                        dataSource: widget.dataSource,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );

  Widget _permissionGuard(Widget child) {
    final source = widget.dataSource;
    if (source == null) return child;
    return AnimatedBuilder(
      animation: source,
      builder: (context, _) => source.valid
          ? child
          : Center(
              child: Text(
                source is SavedRingActivitySource
                    ? devicePromptLabel(
                        context,
                        context.l10n.activitySourceChanged,
                      )
                    : context.l10n.carePermissionDenied,
              ),
            ),
    );
  }
}

class SleepStructureCard extends StatelessWidget {
  const SleepStructureCard({
    required this.record,
    this.controller,
    this.wellnessOnly = false,
    super.key,
  });

  final HealthRecord record;
  final AppController? controller;
  final bool wellnessOnly;

  @override
  Widget build(BuildContext context) {
    final values = record.values;
    String hours(String key) {
      final value = values[key];
      if (value == null) return '--';
      return sleepMinutesLabel(value.toDouble() * 60);
    }

    String count(String key, String unit) {
      final value = values[key];
      return value == null ? '--' : '${_number(value)} $unit';
    }

    final rows = <(String, String)>[
      (uiCopy(context, "总睡眠"), hours('value')),
      (uiCopy(context, "深睡"), hours('deepHours')),
      (uiCopy(context, "浅睡"), hours('lightHours')),
      (
        uiCopy(context, "快速眼动"),
        values.containsKey('remHours')
            ? hours('remHours')
            : uiCopy(context, "暂未记录"),
      ),
      if (values.containsKey('awakeMinutes'))
        (uiCopy(context, "清醒时长"), count('awakeMinutes', '分钟')),
      (uiCopy(context, "体动"), count('movementMinutes', '分钟')),
      (uiCopy(context, "清醒次数"), count('wakeCount', '次')),
      if (!wellnessOnly && controller?.isWellnessOnly != true)
        (
          uiCopy(context, "设备睡眠评分"),
          values.containsKey('score')
              ? count('score', '分')
              : uiCopy(context, "暂未记录"),
        ),
      if (!wellnessOnly &&
          controller?.isWellnessOnly != true &&
          values.containsKey('efficiency'))
        (uiCopy(context, "睡眠效率"), count('efficiency', '%')),
    ];
    return Card(
      key: const Key('sleep-structure-card'),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              uiCopy(context, "睡眠结构"),
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 18),
            LayoutBuilder(
              builder: (context, constraints) {
                final columns = MediaQuery.textScalerOf(context).scale(16) > 22
                    ? 1
                    : constraints.maxWidth >= 600
                    ? 3
                    : constraints.maxWidth >= 300
                    ? 2
                    : 1;
                final width =
                    (constraints.maxWidth - (columns - 1) * 12) / columns;
                return Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    for (var index = 0; index < rows.length; index++)
                      Container(
                        width: width,
                        constraints: BoxConstraints(
                          minHeight: columns > 1 ? 108 : 0,
                        ),
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF7F6FA),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              rows[index].$1,
                              style: const TextStyle(
                                color: SaydianColors.muted,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              rows[index].$2,
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                height: 1.4,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                );
              },
            ),
            if (controller?.sleepAiEnabled == true) ...[
              const Divider(height: 24),
              SleepAiReportCard(
                key: ValueKey(
                  '${record.id}:${record.sleepTimeline?.contentHash ?? record.values}',
                ),
                controller: controller!,
                record: record,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _StressRangeCard extends StatelessWidget {
  const _StressRangeCard();

  @override
  Widget build(BuildContext context) {
    final ranges = <(String, String, Color)>[
      (uiCopy(context, "放松"), '1–29', Color(0xFF66B99B)),
      (uiCopy(context, "正常"), '30–59', Color(0xFF72AEE6)),
      (uiCopy(context, "中等"), '60–79', Color(0xFFE3A54D)),
      (uiCopy(context, "偏高"), '80–100', Color(0xFFE56565)),
    ];
    return Card(
      key: const Key('stress-range-card'),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              uiCopy(context, "压力分级"),
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                for (final range in ranges)
                  Expanded(
                    child: Container(
                      margin: const EdgeInsets.symmetric(horizontal: 2),
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      decoration: BoxDecoration(
                        color: range.$3.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Column(
                        children: [
                          Text(
                            range.$1,
                            style: TextStyle(
                              color: range.$3,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            range.$2,
                            style: const TextStyle(
                              color: SaydianColors.muted,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _MetricFieldSelector extends StatelessWidget {
  const _MetricFieldSelector({
    required this.keys,
    required this.selected,
    required this.onSelected,
  });

  final List<String> keys;
  final String selected;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final key in keys)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ChoiceChip(
                label: Text(_fieldLabel(key)),
                selected: selected == key,
                onSelected: (_) => onSelected(key),
              ),
            ),
        ],
      ),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({
    required this.metric,
    required this.summary,
    required this.unit,
    required this.valueKey,
  });

  final HealthMetric metric;
  final HealthMetricSummary summary;
  final String unit;
  final String valueKey;

  @override
  Widget build(BuildContext context) {
    final values = <(String, String, IconData)>[
      (
        uiCopy(context, "最大值"),
        _format(summary.maximum, unit),
        Icons.arrow_upward_rounded,
      ),
      (
        uiCopy(context, "最小值"),
        _format(summary.minimum, unit),
        Icons.arrow_downward_rounded,
      ),
      (
        uiCopy(context, "记录数"),
        uiCopy(context, "{p0} 条", parameters: [summary.recordCount]),
        Icons.data_usage_rounded,
      ),
    ];
    var averageLabel = uiCopy(context, "平均值");
    var average = _format(summary.average, unit);
    if (metric == HealthMetric.bloodPressure &&
        summary.secondaryAverage != null) {
      averageLabel = uiCopy(context, "平均血压");
      average =
          '${_number(summary.average)}/${_number(summary.secondaryAverage)} $unit';
    }
    final change = summary.changeFromPrevious;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 10,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  valueKey == 'value'
                      ? context.l10n.metricName(metric)
                      : _fieldLabel(valueKey),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                Text(
                  averageLabel,
                  style: const TextStyle(color: SaydianColors.muted),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              average,
              key: const Key('health-trend-average'),
              style: const TextStyle(
                color: SaydianColors.techBlue,
                fontSize: 34,
                fontWeight: FontWeight.w800,
                height: 1.2,
              ),
            ),
            if (change != null) ...[
              const SizedBox(height: 13),
              Text(
                uiCopy(
                  context,
                  "较上一周期 {p0}{p1} {p2}",
                  parameters: [
                    change >= 0 ? '+' : '',
                    change.toStringAsFixed(1),
                    unit,
                  ],
                ),
                style: const TextStyle(
                  color: SaydianColors.muted,
                  fontSize: 14,
                ),
              ),
            ],
            const SizedBox(height: 14),
            const Divider(),
            const SizedBox(height: 12),
            LayoutBuilder(
              builder: (context, constraints) {
                final largeText =
                    MediaQuery.textScalerOf(context).scale(16) > 22;
                final columns = largeText || constraints.maxWidth < 280 ? 1 : 3;
                final width =
                    (constraints.maxWidth - (columns - 1) * 12) / columns;
                return Wrap(
                  spacing: 12,
                  runSpacing: 16,
                  children: [
                    for (final value in values)
                      SizedBox(
                        width: width,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              value.$3,
                              size: 20,
                              color: _metricColor(metric),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              value.$1,
                              style: const TextStyle(
                                color: SaydianColors.muted,
                              ),
                            ),
                            const SizedBox(height: 5),
                            Text(
                              value.$2,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _TrendChartCard extends StatelessWidget {
  const _TrendChartCard({required this.metric, required this.data});

  final HealthMetric metric;
  final HealthTrendData data;

  @override
  Widget build(BuildContext context) {
    if (data.points.isEmpty) {
      return _MessageCard(
        icon: Icons.show_chart_rounded,
        title: uiCopy(context, "暂无可绘制数据"),
        detail: uiCopy(context, "记录中没有该指标的有效数值。"),
      );
    }
    final isBar =
        metric == HealthMetric.steps ||
        metric == HealthMetric.distance ||
        metric == HealthMetric.calories ||
        metric == HealthMetric.sleep;
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 20, 18, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              uiCopy(context, "变化趋势"),
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 24),
            Semantics(
              label: uiCopy(
                context,
                "{p0}趋势图，{p1}个数据点，平均{p2}",
                parameters: [
                  uiCopy(context, metric.label),
                  data.points.length,
                  _number(data.summary.average),
                ],
              ),
              child: SizedBox(
                height: 280,
                child: isBar
                    ? _barChart(context, data, metric)
                    : _lineChart(context: context, metric: metric, data: data),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Widget _lineChart({
  required BuildContext context,
  required HealthMetric metric,
  required HealthTrendData data,
}) {
  final primary = data.points
      .asMap()
      .entries
      .map((entry) => FlSpot(entry.key.toDouble(), entry.value.value))
      .toList();
  final secondary = data.points
      .asMap()
      .entries
      .where((entry) => entry.value.secondaryValue != null)
      .map((entry) => FlSpot(entry.key.toDouble(), entry.value.secondaryValue!))
      .toList();
  final allValues = [
    ...primary.map((spot) => spot.y),
    ...secondary.map((spot) => spot.y),
  ];
  final min = allValues.reduce(math.min);
  final max = allValues.reduce(math.max);
  final padding = math.max((max - min) * 0.18, max == 0 ? 1.0 : max * 0.04);
  final minY = math.max(0, min - padding).toDouble();
  final maxY = (max + padding).toDouble();
  return LineChart(
    LineChartData(
      minY: minY,
      maxY: maxY,
      borderData: FlBorderData(show: false),
      gridData: FlGridData(
        drawVerticalLine: false,
        getDrawingHorizontalLine: (_) =>
            const FlLine(color: SaydianColors.line, strokeWidth: 1),
      ),
      titlesData: _titles(context, data, minY: minY, maxY: maxY),
      lineTouchData: LineTouchData(
        touchTooltipData: LineTouchTooltipData(
          fitInsideHorizontally: true,
          fitInsideVertically: true,
          getTooltipItems: (spots) => spots
              .map(
                (spot) => LineTooltipItem(
                  spot.y.toStringAsFixed(1),
                  const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              )
              .toList(),
        ),
      ),
      lineBarsData: [
        LineChartBarData(
          spots: primary,
          color: _metricColor(metric),
          isCurved: false,
          barWidth: 3,
          dotData: FlDotData(show: primary.length < 16),
          belowBarData: BarAreaData(
            show: true,
            gradient: LinearGradient(
              colors: [
                _metricColor(metric).withValues(alpha: 0.16),
                _metricColor(metric).withValues(alpha: 0.01),
              ],
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
            ),
          ),
        ),
        if (secondary.isNotEmpty)
          LineChartBarData(
            spots: secondary,
            color: SaydianColors.blue,
            isCurved: false,
            barWidth: 3,
            dotData: FlDotData(show: secondary.length < 16),
          ),
      ],
    ),
  );
}

Widget _barChart(
  BuildContext context,
  HealthTrendData data,
  HealthMetric metric,
) {
  final maximum = data.points.map((point) => point.value).reduce(math.max);
  final maxY = math.max(maximum * 1.15, 1).toDouble();
  return BarChart(
    BarChartData(
      minY: 0,
      maxY: maxY,
      borderData: FlBorderData(show: false),
      gridData: FlGridData(
        drawVerticalLine: false,
        getDrawingHorizontalLine: (_) =>
            const FlLine(color: SaydianColors.line, strokeWidth: 1),
      ),
      titlesData: _titles(context, data, minY: 0, maxY: maxY),
      barTouchData: BarTouchData(
        touchTooltipData: BarTouchTooltipData(
          fitInsideHorizontally: true,
          fitInsideVertically: true,
          getTooltipItem: (group, groupIndex, rod, rodIndex) => BarTooltipItem(
            rod.toY.toStringAsFixed(1),
            const TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
          ),
        ),
      ),
      barGroups: data.points
          .asMap()
          .entries
          .map(
            (entry) => BarChartGroupData(
              x: entry.key,
              barRods: [
                BarChartRodData(
                  toY: entry.value.value,
                  color: _metricColor(metric),
                  width: data.points.length > 14 ? 8 : 18,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(7),
                  ),
                ),
              ],
            ),
          )
          .toList(),
    ),
  );
}

FlTitlesData _titles(
  BuildContext context,
  HealthTrendData data, {
  required double minY,
  required double maxY,
}) {
  final interval = _niceAxisInterval(maxY - minY);
  final textScale = MediaQuery.textScalerOf(context).scale(1);
  final longest = math.max(
    _axisLabel(minY, interval).length,
    _axisLabel(maxY, interval).length,
  );
  final reservedSize = (longest * 8.2 * textScale + 12).clamp(44.0, 108.0);
  final divisions = MediaQuery.sizeOf(context).width < 400 || textScale > 1.4
      ? 2
      : 4;
  return FlTitlesData(
    topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
    rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
    leftTitles: AxisTitles(
      sideTitles: SideTitles(
        showTitles: true,
        reservedSize: reservedSize,
        interval: interval,
        minIncluded: false,
        maxIncluded: false,
        getTitlesWidget: (value, meta) => Padding(
          padding: const EdgeInsets.only(right: 6),
          child: Text(
            _axisLabel(value, interval),
            maxLines: 1,
            style: const TextStyle(fontSize: 14, color: SaydianColors.muted),
          ),
        ),
      ),
    ),
    bottomTitles: AxisTitles(
      sideTitles: SideTitles(
        showTitles: true,
        reservedSize: 14 * textScale * 1.5 + 14,
        interval: math.max(1, (data.points.length / divisions).ceilToDouble()),
        maxIncluded: data.points.length == 1,
        getTitlesWidget: (value, meta) {
          final index = value.round();
          if (index < 0 || index >= data.points.length) {
            return const SizedBox.shrink();
          }
          final point = data.points[index];
          final text = data.range.end.difference(data.range.start).inDays <= 1
              ? DateFormat('HH:mm').format(point.at)
              : DateFormat('M/d').format(point.at);
          return SideTitleWidget(
            meta: meta,
            space: 7,
            fitInside: SideTitleFitInsideData.fromTitleMeta(meta),
            child: Text(
              text,
              style: const TextStyle(fontSize: 14, color: SaydianColors.muted),
            ),
          );
        },
      ),
    ),
  );
}

double _niceAxisInterval(double span) {
  if (!span.isFinite || span <= 0) return 1;
  final raw = span / 4;
  final magnitude = math
      .pow(10, (math.log(raw) / math.ln10).floor())
      .toDouble();
  final normalized = raw / magnitude;
  final step = normalized <= 1
      ? 1
      : normalized <= 2
      ? 2
      : normalized <= 5
      ? 5
      : 10;
  return step * magnitude;
}

String _axisLabel(double value, double interval) {
  final decimals = interval >= 1
      ? 0
      : (-math.log(interval) / math.ln10).ceil().clamp(0, 6);
  return value.toStringAsFixed(decimals);
}

class _RecordTile extends StatelessWidget {
  const _RecordTile({
    required this.controller,
    required this.record,
    required this.valueKey,
    this.readOnly = false,
    this.dataSource,
  });

  final AppController controller;
  final HealthRecord record;
  final String valueKey;
  final bool readOnly;
  final HealthViewDataSource? dataSource;

  @override
  Widget build(BuildContext context) {
    final value = hasUnconfirmedCalorieUnit(record)
        ? '--'
        : record.metric == HealthMetric.bloodPressure
        ? record.displayValue
        : _number(record.values[valueKey] ?? record.values['value']);
    return Card(
      child: ListTile(
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            settings: const RouteSettings(name: 'health-record-detail'),
            builder: (_) => dataSource == null
                ? HealthRecordDetailPage(
                    controller: controller,
                    record: record,
                    readOnly: readOnly,
                  )
                : AnimatedBuilder(
                    animation: dataSource!,
                    builder: (context, _) => dataSource!.valid
                        ? HealthRecordDetailPage(
                            controller: controller,
                            record: record,
                            readOnly: true,
                          )
                        : Scaffold(
                            appBar: AppBar(
                              title: Text(uiCopy(context, dataSource!.label)),
                            ),
                            body: Center(
                              child: Text(
                                dataSource is SavedRingActivitySource
                                    ? devicePromptLabel(
                                        context,
                                        context.l10n.activitySourceChanged,
                                      )
                                    : context.l10n.carePermissionDenied,
                              ),
                            ),
                          ),
                  ),
          ),
        ),
        leading: CircleAvatar(
          backgroundColor: _metricColor(record.metric).withValues(alpha: 0.12),
          foregroundColor: _metricColor(record.metric),
          child: const Icon(Icons.monitor_heart_outlined),
        ),
        title: Text(
          '$value ${_unit(record.metric, record, valueKey)}',
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
        subtitle: Text(
          DateFormat(
            'yyyy-MM-dd HH:mm:ss',
          ).format(HealthAnalysisService.displayTime(record)),
        ),
        trailing: const Icon(Icons.chevron_right_rounded),
      ),
    );
  }
}

class _MessageCard extends StatelessWidget {
  const _MessageCard({
    required this.icon,
    required this.title,
    this.detail,
    this.action,
    super.key,
  });

  final IconData icon;
  final String title;
  final String? detail;
  final Future<void> Function()? action;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            Icon(icon, size: 36, color: SaydianColors.muted),
            const SizedBox(height: 10),
            Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
            if (detail != null) ...[
              const SizedBox(height: 6),
              Text(
                detail!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: SaydianColors.muted, height: 1.5),
              ),
            ],
            if (action != null) ...[
              const SizedBox(height: 12),
              TextButton(
                onPressed: action,
                child: Text(context.l10n.readAgain),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

Color _metricColor(HealthMetric metric) => switch (metric) {
  HealthMetric.bloodPressure => SaydianColors.orange,
  HealthMetric.bloodGlucose => SaydianColors.green,
  HealthMetric.bloodOxygen => SaydianColors.blue,
  HealthMetric.bodyTemperature => SaydianColors.cyan,
  HealthMetric.heartRate || HealthMetric.bloodComposition => SaydianColors.pink,
  HealthMetric.hrv || HealthMetric.sleep => const Color(0xFF7164C5),
  HealthMetric.steps || HealthMetric.distance => const Color(0xFF298D81),
  HealthMetric.calories => const Color(0xFFC27B41),
  HealthMetric.stress => const Color(0xFF5E9B78),
  HealthMetric.ecg => const Color(0xFF6E8DF5),
  _ => SaydianColors.green,
};

String _fieldLabel(String key) => switch (key) {
  'value' => uiCopy(null, "趋势概况"),
  'systolic' => uiCopy(null, "收缩压"),
  'diastolic' => uiCopy(null, "舒张压"),
  'pulse' => uiCopy(null, "脉搏"),
  'meanHeartRate' || 'averageHeartRate' => uiCopy(null, "平均心率"),
  'averageTimeInterval' || 'qt' => uiCopy(null, "QT间期"),
  'averageHRV' || 'hrv' => HealthMetric.hrv.label,
  'BMI' || 'bmi' => 'BMI',
  'bodyFatRate' || 'bodyFatPercentage' => uiCopy(null, "体脂率"),
  'fatMass' => uiCopy(null, "脂肪量"),
  'fatFreeMass' => uiCopy(null, "去脂体重"),
  'muscleRate' => uiCopy(null, "肌肉率"),
  'muscleMass' => uiCopy(null, "肌肉量"),
  'subcutaneousFat' => uiCopy(null, "皮下脂肪率"),
  'bodyWaterRate' || 'bodyMoisture' => uiCopy(null, "体水分率"),
  'waterMass' => uiCopy(null, "水分量"),
  'skeletalMuscleRate' => uiCopy(null, "骨骼肌率"),
  'boneMass' => uiCopy(null, "骨量"),
  'proteinRate' => uiCopy(null, "蛋白质率"),
  'proteinMass' => uiCopy(null, "蛋白质量"),
  'basalMetabolicRate' || 'basalMetabolism' => uiCopy(null, "基础代谢"),
  'uricAcid' => uiCopy(null, "尿酸"),
  'totalCholesterol' => uiCopy(null, "总胆固醇"),
  'triglycerides' => uiCopy(null, "甘油三酯"),
  'highDensityLipoprotein' => uiCopy(null, "高密度脂蛋白"),
  'lowDensityLipoprotein' => uiCopy(null, "低密度脂蛋白"),
  _ => key,
};

String _unit(HealthMetric metric, HealthRecord record, String key) {
  if (hasUnconfirmedCalorieUnit(record)) return uiCopy(null, "单位待确认");
  if (metric == HealthMetric.bodyComposition) {
    if (const {
      'bodyFatRate',
      'bodyFatPercentage',
      'muscleRate',
      'subcutaneousFat',
      'bodyWaterRate',
      'bodyMoisture',
      'skeletalMuscleRate',
      'proteinRate',
    }.contains(key)) {
      return '%';
    }
    if (const {
      'fatMass',
      'fatFreeMass',
      'muscleMass',
      'waterMass',
      'boneMass',
      'proteinMass',
    }.contains(key)) {
      return 'kg';
    }
    if (key == 'basalMetabolicRate' || key == 'basalMetabolism') {
      return uiCopy(null, "kcal/日");
    }
    return '';
  }
  if (metric == HealthMetric.bloodComposition) {
    return key == 'uricAcid' ? 'μmol/L' : 'mmol/L';
  }
  return record.unit.isEmpty ? metric.defaultUnit : record.unit;
}

String _format(double? value, String unit) =>
    value == null ? '--' : '${_number(value)} $unit'.trim();

String _number(num? value) {
  if (value == null || !value.isFinite) return '--';
  return value % 1 == 0 ? value.toInt().toString() : value.toStringAsFixed(1);
}
