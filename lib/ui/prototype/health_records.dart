part of '../prototype_pages.dart';

class HealthCalibrationPage extends StatefulWidget {
  const HealthCalibrationPage({
    required this.controller,
    required this.metric,
    super.key,
  });

  final AppController controller;
  final HealthMetric metric;

  @override
  State<HealthCalibrationPage> createState() => _HealthCalibrationPageState();
}

class _HealthCalibrationPageState extends State<HealthCalibrationPage> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _primary;
  late final TextEditingController _secondary;
  bool _enabled = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _primary = TextEditingController(
      text: widget.metric == HealthMetric.bloodPressure ? '120' : '5.5',
    );
    _secondary = TextEditingController(text: '80');
  }

  @override
  void dispose() {
    _primary.dispose();
    _secondary.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!widget.controller.isMetricAvailableInRelease(widget.metric)) return;
    if (_saving || !(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _saving = true);
    final values = widget.metric == HealthMetric.bloodPressure
        ? <String, Object?>{
            'operation': 'bp_calibration',
            'enabled': _enabled,
            'systolic': int.tryParse(_primary.text.trim()) ?? 0,
            'diastolic': int.tryParse(_secondary.text.trim()) ?? 0,
          }
        : <String, Object?>{
            'operation': 'glucose_calibration',
            'enabled': _enabled,
            'value': double.tryParse(_primary.text.trim()) ?? 0,
          };
    final saved = await widget.controller.writeDeviceFeature(
      DeviceFeature.healthMonitoring,
      values,
    );
    if (!mounted) return;
    setState(() => _saving = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          saved
              ? uiCopy(
                  context,
                  "{p0}校准已保存到戒指",
                  parameters: [uiCopy(context, widget.metric.label)],
                )
              : widget.controller.errorMessage ??
                    uiCopy(context, "校准保存失败，请稍后重试"),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.controller.isMetricAvailableInRelease(widget.metric)) {
      return const WellnessReleaseUnavailablePage();
    }
    final isBloodPressure = widget.metric == HealthMetric.bloodPressure;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          context.l10n.metricCalibration(
            context.l10n.metricName(widget.metric),
          ),
        ),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            FeatureStateCard(
              message: context.l10n.calibrationReferenceHint,
              detail: context.l10n.calibrationWearerHint,
              icon: Icons.verified_user_outlined,
              color: SaydianColors.info,
            ),
            const SizedBox(height: 14),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(context.l10n.enableCalibration),
                      subtitle: Text(
                        devicePromptLabel(
                          context,
                          context.l10n.calibrationDisabledHint,
                        ),
                      ),
                      value: _enabled,
                      onChanged: _saving
                          ? null
                          : (value) => setState(() => _enabled = value),
                    ),
                    const SizedBox(height: 8),
                    TextFormField(
                      controller: _primary,
                      enabled: _enabled && !_saving,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: InputDecoration(
                        labelText: isBloodPressure
                            ? uiCopy(context, "收缩压（高压）")
                            : uiCopy(context, "血糖校准值"),
                        suffixText: isBloodPressure ? 'mmHg' : 'mmol/L',
                      ),
                      validator: (value) {
                        if (!_enabled) return null;
                        final number = double.tryParse(value?.trim() ?? '');
                        if (number == null) return uiCopy(context, "请输入有效数值");
                        if (isBloodPressure && (number < 60 || number > 300)) {
                          return uiCopy(context, "收缩压需在 60–300 mmHg");
                        }
                        if (!isBloodPressure && (number < 1 || number > 30)) {
                          return uiCopy(context, "血糖值需在 1.0–30.0 mmol/L");
                        }
                        return null;
                      },
                    ),
                    if (isBloodPressure) ...[
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _secondary,
                        enabled: _enabled && !_saving,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                          labelText: context.l10n.diastolicLowerLabel,
                          suffixText: 'mmHg',
                        ),
                        validator: (value) {
                          if (!_enabled) return null;
                          final low = int.tryParse(value?.trim() ?? '');
                          final high = int.tryParse(_primary.text.trim());
                          if (low == null || low < 20 || low > 200) {
                            return uiCopy(context, "舒张压需在 20–200 mmHg");
                          }
                          if (high != null && low >= high) {
                            return uiCopy(context, "舒张压必须低于收缩压");
                          }
                          return null;
                        },
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              key: Key('health-calibration-${widget.metric.wireName}'),
              onPressed: _saving ? null : _save,
              icon: _saving
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.save_outlined),
              label: Text(
                _saving ? uiCopy(context, "正在写入戒指") : uiCopy(context, "保存校准"),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class HealthRecordDetailPage extends StatefulWidget {
  HealthRecordDetailPage({
    required this.controller,
    required this.record,
    this.readOnly = false,
    super.key,
  }) : _owner = healthUiOwnerKey(controller);

  final AppController controller;
  final HealthRecord record;
  final bool readOnly;
  final (bool, String?, String?) _owner;

  @override
  State<HealthRecordDetailPage> createState() => _HealthRecordDetailPageState();
}

class _HealthRecordDetailPageState extends State<HealthRecordDetailPage> {
  bool _ownerChanged = false;
  AppController get controller => widget.controller;
  HealthRecord get record => widget.record;
  bool get readOnly => widget.readOnly;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) => _buildContent(context),
  );

  Widget _buildContent(BuildContext context) {
    _ownerChanged =
        _ownerChanged || widget._owner != healthUiOwnerKey(controller);
    if (_ownerChanged ||
        !controller.isMetricAvailableInRelease(record.metric)) {
      return const WellnessReleaseUnavailablePage();
    }
    final policy = controller.healthReleasePolicy;
    final watchMeasurementRecord =
        policy.hasWatchMeasurementScope &&
        WellnessReleasePolicy.watchMeasurementMetrics.contains(record.metric);
    if (watchMeasurementRecord &&
        !policy.isCurrentWatchMeasurementRecord(record)) {
      return const WellnessReleaseUnavailablePage();
    }
    if (record.metric == HealthMetric.sleep && readOnly) {
      return Scaffold(
        appBar: AppBar(
          title: Text(context.l10n.metricDetails(context.l10n.sleep)),
        ),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              DateFormat(
                'yyyy-MM-dd HH:mm',
              ).format(HealthAnalysisService.displayTime(record)),
            ),
            SleepStructureCard(
              record: record,
              wellnessOnly: controller.isWellnessOnly,
            ),
            const SizedBox(height: 12),
            UsageInfoButton(message: context.l10n.healthDisclaimer),
          ],
        ),
      );
    }
    if (record.metric == HealthMetric.sleep && !readOnly) {
      final date = DateTime.parse(sleepRecordSdkDate(record));
      return Scaffold(
        appBar: AppBar(title: Text(uiCopy(context, "睡眠详情"))),
        body: SleepDayDetails(
          controller: controller,
          initialDate: date,
          onOpenTrend: (selected) => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => HealthTrendPage(
                controller: controller,
                metric: HealthMetric.sleep,
                initialDate: selected,
              ),
            ),
          ),
        ),
      );
    }
    if (record.metric == HealthMetric.ecg) {
      return _EcgRecordDetailPage(
        record: record,
        showInterpretation: !watchMeasurementRecord,
      );
    }
    final time = HealthAnalysisService.displayTime(record);
    final date =
        '${time.year}-${time.month.toString().padLeft(2, '0')}-${time.day.toString().padLeft(2, '0')} '
        '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';
    final isRriHrv =
        record.metric == HealthMetric.hrv &&
        record.sourceVendor == 'coolwear' &&
        record.rawVersion >= 2;
    final entries = record.metric == HealthMetric.bloodPressure
        ? {
            for (final key in const ['systolic', 'diastolic', 'pulse'])
              if (record.values[key] case final num value) key: value,
            ...record.values,
          }.entries
        : record.values.entries;
    final values = entries
        .where(
          (entry) =>
              (!controller.isWellnessOnly ||
                  watchMeasurementRecord ||
                  entry.key == 'value') &&
              (!isRriHrv || (entry.key != 'value' && entry.key != 'sdkFlags')),
        )
        .toList(growable: false);
    return Scaffold(
      appBar: AppBar(
        title: Text(
          context.l10n.metricDetails(context.l10n.metricName(record.metric)),
        ),
        actions: [
          if (!readOnly)
            RingShareButton(
              controller: controller,
              compact: true,
              snapshot: ringHealthSnapshot(record),
              canRead: () =>
                  controller.isMetricAvailableInRelease(record.metric),
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                children: [
                  Text(
                    hasUnconfirmedCalorieUnit(record)
                        ? '--'
                        : record.displayValue,
                    style: const TextStyle(
                      fontSize: 36,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  Text(
                    hasUnconfirmedCalorieUnit(record)
                        ? uiCopy(context, "单位待确认")
                        : record.unit,
                    style: const TextStyle(color: SaydianColors.muted),
                  ),
                  if (isRriHrv) Text(uiCopy(context, "HRV 指标：SDNN")),
                  const SizedBox(height: 12),
                  Text(
                    date,
                    style: const TextStyle(color: SaydianColors.muted),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    uiCopy(
                      context,
                      "数据来源：{p0}",
                      parameters: [uiCopy(context, record.origin.label)],
                    ),
                    style: const TextStyle(
                      color: SaydianColors.techBlue,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (values.length > 1 && !hasUnconfirmedCalorieUnit(record)) ...[
            const SizedBox(height: 12),
            Card(
              child: Column(
                children: [
                  for (var index = 0; index < values.length; index++) ...[
                    ListTile(
                      title: Text(
                        isRriHrv && values[index].key == 'rri'
                            ? uiCopy(context, "平均 NN 间期")
                            : uiCopy(
                                context,
                                healthValueLabel(
                                  values[index].key,
                                  record.metric,
                                ),
                              ),
                      ),
                      trailing: Text(
                        '${_formatRecordNumber(values[index].value)} ${healthValueUnit(values[index].key, record)}',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                    if (index != values.length - 1) const Divider(indent: 16),
                  ],
                ],
              ),
            ),
          ],
          if (record.metric == HealthMetric.ecg &&
              record.samples.length > 1) ...[
            const SizedBox(height: 12),
            _EcgWaveformCard(
              samples: record.samples,
              sampleFrequency: record.values['sampleFrequency']?.toInt() ?? 250,
              calibrated: record.rawVersion >= 2,
            ),
          ],
          if (!controller.isWellnessOnly) ...[
            const SizedBox(height: 12),
            Builder(
              builder: (context) {
                final interpretation = interpretHealthRecord(record);
                return FeatureStateCard(
                  message: interpretation.title,
                  detail: interpretation.detail,
                  icon: record.metric == HealthMetric.ecg
                      ? Icons.monitor_heart_outlined
                      : Icons.insights_rounded,
                  color: SaydianColors.brandRed,
                );
              },
            ),
          ],
          const SizedBox(height: 12),
          FeatureStateCard(
            message: context.l10n.longTermTrendHint,
            detail: context.l10n.measurementVariationHint,
            icon: Icons.health_and_safety_outlined,
            color: SaydianColors.green,
          ),
        ],
      ),
    );
  }

  String _formatRecordNumber(num value) =>
      value is int || value == value.round()
      ? value.toInt().toString()
      : value
            .toStringAsFixed(2)
            .replaceFirst(RegExp(r'0+$'), '')
            .replaceFirst(RegExp(r'\.$'), '');
}

class _EcgRecordDetailPage extends StatefulWidget {
  const _EcgRecordDetailPage({
    required this.record,
    required this.showInterpretation,
  });

  final HealthRecord record;
  final bool showInterpretation;

  @override
  State<_EcgRecordDetailPage> createState() => _EcgRecordDetailPageState();
}

class _EcgRecordDetailPageState extends State<_EcgRecordDetailPage> {
  int _section = 0;

  @override
  Widget build(BuildContext context) {
    final record = widget.record;
    return Scaffold(
      appBar: AppBar(title: Text(context.l10n.ecgDetailTitle)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _EcgSummaryCard(record: record),
          const SizedBox(height: 12),
          _EcgWaveformCard(
            samples: record.samples,
            sampleFrequency: record.values['sampleFrequency']?.toInt() ?? 250,
            calibrated: record.rawVersion >= 2,
          ),
          if (widget.showInterpretation) ...[
            const SizedBox(height: 14),
            SegmentedButton<int>(
              segments: [
                ButtonSegment(
                  value: 0,
                  icon: Icon(Icons.monitor_heart_outlined),
                  label: Text(uiCopy(context, "测量指标")),
                ),
                ButtonSegment(
                  value: 1,
                  icon: Icon(Icons.health_and_safety_outlined),
                  label: Text(uiCopy(context, "风险分析")),
                ),
              ],
              selected: {_section},
              onSelectionChanged: (value) =>
                  setState(() => _section = value.first),
            ),
            const SizedBox(height: 12),
            if (_section == 0)
              _EcgMedicalSection(record: record)
            else
              _EcgRiskSection(record: record),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  settings: const RouteSettings(name: 'ecg-full-report'),
                  builder: (_) => _EcgFullReportPage(record: record),
                ),
              ),
              icon: const Icon(Icons.description_outlined),
              label: Text(context.l10n.viewFullReport),
            ),
          ],
          const SizedBox(height: 12),
          FeatureStateCard(
            message: context.l10n.ecgReferenceHint,
            detail: context.l10n.ecgVariationSafety,
            icon: Icons.info_outline_rounded,
            color: SaydianColors.brandRed,
          ),
        ],
      ),
    );
  }
}

class _EcgSummaryCard extends StatelessWidget {
  const _EcgSummaryCard({required this.record});

  final HealthRecord record;

  @override
  Widget build(BuildContext context) {
    final measuredAt = record.measuredAt.toLocal();
    final date = DateFormat('yyyy-MM-dd HH:mm').format(measuredAt);
    return Card(
      color: const Color(0xFF9D1830),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.monitor_heart_rounded, color: Colors.white),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    uiCopy(context, "本次心电记录"),
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 4,
              children: [
                Text(date, style: const TextStyle(color: Color(0xFFEECBD2))),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: .14),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    uiCopy(context, record.origin.label),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: _EcgSummaryValue(
                    label: uiCopy(context, "心率"),
                    value: _ecgValue(record, const ['meanHeartRate', 'value']),
                    unit: 'bpm',
                  ),
                ),
                Expanded(
                  child: _EcgSummaryValue(
                    label: 'QT',
                    value: _ecgValue(record, const ['averageTimeInterval']),
                    unit: 'ms',
                  ),
                ),
                Expanded(
                  child: _EcgSummaryValue(
                    label: 'HRV',
                    value: _ecgValue(record, const ['averageHRV']),
                    unit: 'ms',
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

class _EcgSummaryValue extends StatelessWidget {
  const _EcgSummaryValue({
    required this.label,
    required this.value,
    required this.unit,
  });

  final String label;
  final num? value;
  final String unit;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Text(label, style: const TextStyle(color: Color(0xFFEECBD2))),
      const SizedBox(height: 4),
      Text(
        value == null ? '--' : _formatEcgNumber(value!),
        style: const TextStyle(
          color: Colors.white,
          fontSize: 24,
          fontWeight: FontWeight.w900,
        ),
      ),
      Text(
        unit,
        style: const TextStyle(color: Color(0xFFEECBD2), fontSize: 12),
      ),
    ],
  );
}

class _EcgMedicalSection extends StatelessWidget {
  const _EcgMedicalSection({required this.record});

  final HealthRecord record;

  @override
  Widget build(BuildContext context) {
    final definitions = <(String, String, String)>[
      ('meanHeartRate', uiCopy(context, "平均心率"), 'bpm'),
      ('averageHRV', uiCopy(context, "心率变异性（HRV）"), 'ms'),
      ('averageTimeInterval', uiCopy(context, "QT 间期"), 'ms'),
      ('respiratoryRate', uiCopy(context, "呼吸频率"), uiCopy(context, "次/分")),
      ('sdnn', 'SDNN', 'ms'),
      ('rmssd', 'RMSSD', 'ms'),
      ('qrsTime', uiCopy(context, "QRS 时限"), 'ms'),
      ('qrsAmplitude', uiCopy(context, "QRS 振幅"), ''),
      ('stAmplitude', uiCopy(context, "ST 振幅"), ''),
      ('pulseWaveVelocity', uiCopy(context, "脉搏波速度"), ''),
    ];
    final values = definitions
        .where((item) => record.values[item.$1] != null)
        .toList(growable: false);
    if (values.isEmpty) {
      return FeatureStateCard(
        message: context.l10n.ecgBasicOnly,
        icon: Icons.monitor_heart_outlined,
      );
    }
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              context.l10n.measurementIndicators,
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 12),
            LayoutBuilder(
              builder: (context, constraints) {
                const spacing = 10.0;
                final itemWidth = (constraints.maxWidth - spacing) / 2;
                return Wrap(
                  spacing: spacing,
                  runSpacing: spacing,
                  children: [
                    for (final item in values)
                      SizedBox(
                        width: itemWidth,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: SaydianColors.canvas,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  item.$2,
                                  style: const TextStyle(
                                    color: SaydianColors.muted,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  '${_formatEcgNumber(record.values[item.$1]!)} ${item.$3}'
                                      .trim(),
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                              ],
                            ),
                          ),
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

class _EcgRiskSection extends StatelessWidget {
  const _EcgRiskSection({required this.record});

  final HealthRecord record;

  @override
  Widget build(BuildContext context) {
    final definitions = <(String, String)>[
      ('diseaseRisk', uiCopy(context, "综合异常风险")),
      ('myocarditisRisk', uiCopy(context, "心肌健康风险")),
      ('chdRisk', uiCopy(context, "冠心病相关风险")),
      ('angioscleroticRisk', uiCopy(context, "血管硬化相关风险")),
      ('pressureIndex', uiCopy(context, "压力指数")),
      ('fatigueIndex', uiCopy(context, "疲劳指数")),
      ('deviceAbnormalFlags', uiCopy(context, "设备识别异常项")),
    ];
    final values = definitions
        .where((item) => record.values[item.$1] != null)
        .toList(growable: false);
    final hasAnalysis =
        (record.values['riskAnalysisAvailable'] ?? 0) > 0 ||
        values.any((item) => (record.values[item.$1] ?? 0) > 0);
    if (!hasAnalysis) {
      return FeatureStateCard(
        message: devicePromptLabel(context, context.l10n.riskIndicatorsMissing),
        icon: Icons.health_and_safety_outlined,
      );
    }
    final highestRisk = values
        .where(
          (item) => const {
            'diseaseRisk',
            'myocarditisRisk',
            'chdRisk',
            'angioscleroticRisk',
          }.contains(item.$1),
        )
        .map((item) => record.values[item.$1] ?? 0)
        .fold<num>(0, math.max);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              context.l10n.riskAnalysisTitle,
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 6),
            Text(
              devicePromptLabel(context, context.l10n.watchAlgorithmReference),
              style: TextStyle(color: SaydianColors.muted, height: 1.45),
            ),
            const SizedBox(height: 12),
            _EcgRiskOverview(value: highestRisk),
            const SizedBox(height: 14),
            for (var index = 0; index < values.length; index++) ...[
              _EcgRiskRow(
                riskKey: values[index].$1,
                label: values[index].$2,
                value: record.values[values[index].$1]!,
              ),
              if (index != values.length - 1) const Divider(height: 22),
            ],
          ],
        ),
      ),
    );
  }
}

class _EcgRiskRow extends StatelessWidget {
  const _EcgRiskRow({
    required this.riskKey,
    required this.label,
    required this.value,
  });

  final String riskKey;
  final String label;
  final num value;

  @override
  Widget build(BuildContext context) {
    final normalized = value >= 0 && value <= 100 ? value / 100 : null;
    final level = _ecgRiskLevel(riskKey, value);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
              decoration: BoxDecoration(
                color: level.color.withValues(alpha: .11),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                '${level.label} · ${_formatEcgNumber(value)}',
                style: TextStyle(
                  color: level.color,
                  fontWeight: FontWeight.w900,
                  fontSize: 12,
                ),
              ),
            ),
          ],
        ),
        if (normalized != null) ...[
          const SizedBox(height: 7),
          LinearProgressIndicator(
            value: normalized.toDouble(),
            minHeight: 7,
            borderRadius: BorderRadius.circular(8),
          ),
        ],
        const SizedBox(height: 7),
        Text(
          _ecgRiskDescription(riskKey, value),
          style: const TextStyle(
            color: SaydianColors.muted,
            fontSize: 13,
            height: 1.45,
          ),
        ),
      ],
    );
  }
}

class _EcgRiskOverview extends StatelessWidget {
  const _EcgRiskOverview({required this.value});

  final num value;

  @override
  Widget build(BuildContext context) {
    final level = _ecgRiskLevel('diseaseRisk', value);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: level.color.withValues(alpha: .08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: level.color.withValues(alpha: .18)),
      ),
      child: Row(
        children: [
          Icon(Icons.health_and_safety_rounded, color: level.color),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  uiCopy(
                    context,
                    "本次风险等级：{p0}",
                    parameters: [uiCopy(context, level.label)],
                  ),
                  style: const TextStyle(fontWeight: FontWeight.w900),
                ),
                const SizedBox(height: 3),
                Text(
                  value < 30
                      ? uiCopy(context, "本次设备算法未提示明显高风险，建议继续保持规律监测。")
                      : uiCopy(context, "建议在静息状态复测；如多次提示异常或伴随不适，请及时就医。"),
                  style: const TextStyle(fontSize: 13, height: 1.45),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

({String label, Color color}) _ecgRiskLevel(String key, num value) {
  if (key == 'pressureIndex' || key == 'fatigueIndex') {
    if (value < 30) {
      return (label: uiCopy(null, "较低"), color: SaydianColors.green);
    }
    if (value < 60) {
      return (label: uiCopy(null, "中等"), color: SaydianColors.orange);
    }
    return (label: uiCopy(null, "偏高"), color: SaydianColors.danger);
  }
  if (value < 30) {
    return (label: uiCopy(null, "低风险"), color: SaydianColors.green);
  }
  if (value < 60) {
    return (label: uiCopy(null, "需关注"), color: SaydianColors.orange);
  }
  return (label: uiCopy(null, "风险较高"), color: SaydianColors.danger);
}

String _ecgRiskDescription(String key, num value) {
  if (key == 'pressureIndex') {
    return value < 30
        ? uiCopy(null, "压力指标较低，当前状态相对放松。")
        : value < 60
        ? uiCopy(null, "压力指标处于中等范围，建议适当休息并保持规律作息。")
        : uiCopy(null, "压力指标偏高，建议静息后复测，并关注近期睡眠与情绪变化。");
  }
  if (key == 'fatigueIndex') {
    return value < 30
        ? uiCopy(null, "疲劳指标较低，当前恢复状态较好。")
        : value < 60
        ? uiCopy(null, "存在一定疲劳，建议减少高强度活动并保证休息。")
        : uiCopy(null, "疲劳指标偏高，建议充分休息后复测。");
  }
  final names = {
    'diseaseRisk': uiCopy(null, "综合异常"),
    'myocarditisRisk': uiCopy(null, "心肌健康"),
    'chdRisk': uiCopy(null, "冠心病相关"),
    'angioscleroticRisk': uiCopy(null, "血管硬化相关"),
    'deviceAbnormalFlags': uiCopy(null, "设备识别异常"),
  };
  final name = names[key] ?? uiCopy(null, "该项");
  if (key == 'deviceAbnormalFlags') {
    return value <= 0
        ? uiCopy(null, "设备未识别到异常标记。")
        : uiCopy(
            null,
            "设备识别到 {p0} 项异常标记，建议在静息状态规范佩戴后复测。",
            parameters: [_formatEcgNumber(value)],
          );
  }
  return value < 30
      ? uiCopy(null, "{p0}风险较低，建议继续观察长期趋势。", parameters: [name])
      : value < 60
      ? uiCopy(null, "{p0}指标需要关注，建议在静息状态规范复测。", parameters: [name])
      : uiCopy(null, "{p0}指标偏高；若复测仍高或伴有胸闷、心悸等不适，请及时就医。", parameters: [name]);
}

class _EcgFullReportPage extends StatefulWidget {
  const _EcgFullReportPage({required this.record});

  final HealthRecord record;

  @override
  State<_EcgFullReportPage> createState() => _EcgFullReportPageState();
}

class _EcgFullReportPageState extends State<_EcgFullReportPage> {
  static const _channel = MethodChannel('cc.saidian/wearable_methods');
  final _reportKey = GlobalKey();
  bool _saving = false;

  Future<void> _save() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await WidgetsBinding.instance.endOfFrame;
      final boundary =
          _reportKey.currentContext?.findRenderObject()
              as RenderRepaintBoundary?;
      if (boundary == null) throw StateError('report boundary unavailable');
      final image = await boundary.toImage(pixelRatio: 2);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      if (data == null) throw StateError('report encoding failed');
      final stamp = DateFormat('yyyyMMdd-HHmmss').format(DateTime.now());
      await _channel.invokeMethod<Object?>('saveReportImage', {
        'bytes': data.buffer.asUint8List(),
        'fileName': 'saidian-ecg-report-$stamp.png',
      });
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(uiCopy(context, "心电报告已保存到手机相册"))));
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(uiCopy(context, "报告保存失败，请稍后重试"))),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(context.l10n.ecgHealthReport)),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: RepaintBoundary(
          key: _reportKey,
          child: ColoredBox(
            color: const Color(0xFFF0F6FF),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    context.l10n.brandedEcgReport,
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900),
                  ),
                  const SizedBox(height: 14),
                  _EcgSummaryCard(record: widget.record),
                  const SizedBox(height: 12),
                  _EcgWaveformCard(
                    samples: widget.record.samples,
                    sampleFrequency:
                        widget.record.values['sampleFrequency']?.toInt() ?? 250,
                    calibrated: widget.record.rawVersion >= 2,
                  ),
                  const SizedBox(height: 12),
                  _EcgMedicalSection(record: widget.record),
                  const SizedBox(height: 12),
                  _EcgRiskSection(record: widget.record),
                  const SizedBox(height: 12),
                  Text(
                    context.l10n.ecgReportSafety,
                    textAlign: TextAlign.center,
                    style: TextStyle(color: SaydianColors.muted, height: 1.5),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        child: FilledButton.icon(
          onPressed: _saving ? null : _save,
          icon: _saving
              ? const SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.download_rounded),
          label: Text(
            _saving ? uiCopy(context, "正在保存报告") : uiCopy(context, "保存报告图片"),
          ),
        ),
      ),
    );
  }
}

num? _ecgValue(HealthRecord record, List<String> keys) {
  for (final key in keys) {
    final value = record.values[key];
    if (value != null) return value;
  }
  return null;
}

String _formatEcgNumber(num value) => value == value.round()
    ? value.toInt().toString()
    : value
          .toStringAsFixed(2)
          .replaceFirst(RegExp(r'0+$'), '')
          .replaceFirst(RegExp(r'\.$'), '');
