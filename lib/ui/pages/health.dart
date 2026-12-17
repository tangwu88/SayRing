part of '../pages.dart';

class HealthPage extends StatelessWidget {
  const HealthPage({required this.controller, super.key});

  final AppController controller;

  static const coreMetrics = [
    HealthMetric.heartRate,
    HealthMetric.bloodOxygen,
    HealthMetric.bloodPressure,
    HealthMetric.bloodGlucose,
    HealthMetric.bodyTemperature,
    HealthMetric.ecg,
    HealthMetric.hrv,
    HealthMetric.stress,
    HealthMetric.bodyComposition,
    HealthMetric.bloodComposition,
    HealthMetric.sleep,
  ];

  @override
  Widget build(BuildContext context) {
    final latest = controller.latestByMetric;
    final releaseMetrics = controller.isWellnessOnly
        ? WellnessReleasePolicy.displayMetricOrder
        : coreMetrics;
    final visibleMetrics = releaseMetrics
        .where(controller.shouldShowHealthMetric)
        .toList(growable: false);
    final calibrationMetrics = <HealthMetric>[
      if (!controller.healthReleasePolicy.hasWatchMeasurementScope &&
          controller.canMeasureHealthMetric(HealthMetric.bloodPressure))
        HealthMetric.bloodPressure,
      if (controller.canMeasureHealthMetric(HealthMetric.bloodGlucose))
        HealthMetric.bloodGlucose,
    ];
    return RefreshIndicator(
      onRefresh: () async {
        await controller.refreshReadOnlyHealthFeatures();
        await Future.wait([
          controller.synchronizeCloud(),
          controller.refreshSportRecords(),
        ]);
      },
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          if (visibleMetrics.isNotEmpty)
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: TextButton.icon(
                key: const Key('edit-home-health-cards'),
                onPressed: controller.homeHealthCardsLoading
                    ? null
                    : () => openHomeCardEditor(context, controller),
                icon: const Icon(Icons.tune_rounded, size: 20),
                label: Text(uiCopy(context, '编辑首页')),
              ),
            ),
          if (visibleMetrics.isEmpty) ...[
            InlineNotice(
              message: controller.connectedDevice == null
                  ? uiCopy(context, "连接戒指后可查看支持的健康数据")
                  : controller.deviceCapabilityState ==
                        DeviceCapabilityState.loading
                  ? uiCopy(context, '正在读取设备功能')
                  : uiCopy(context, "暂无可显示的健康数据"),
              icon: Icons.circle_outlined,
              color: SaydianColors.blue,
              compact: true,
            ),
            const SizedBox(height: 10),
          ],
          for (final metric in visibleMetrics) ...[
            _HealthRow(
              controller: controller,
              metric: metric,
              record: latest[metric],
              supported: controller.capabilities?.supports(metric),
              connected: controller.connectedDevice != null,
            ),
            const SizedBox(height: 10),
          ],
          if (calibrationMetrics.isNotEmpty) ...[
            const SizedBox(height: 4),
            Card(
              child: Column(
                children: [
                  for (
                    var index = 0;
                    index < calibrationMetrics.length;
                    index++
                  ) ...[
                    if (index > 0) const Divider(indent: 56),
                    ListTile(
                      onTap: () {
                        final metric = calibrationMetrics[index];
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            settings: RouteSettings(
                              name: metric == HealthMetric.bloodPressure
                                  ? 'bp-calibration'
                                  : 'glucose-calibration',
                            ),
                            builder: (_) => HealthCalibrationPage(
                              controller: controller,
                              metric: metric,
                            ),
                          ),
                        );
                      },
                      leading: const Icon(Icons.tune_rounded),
                      title: Text(
                        uiCopy(
                          context,
                          '{p0}校准',
                          parameters: [
                            context.l10n.metricName(calibrationMetrics[index]),
                          ],
                        ),
                      ),
                      subtitle: Text(
                        devicePromptLabel(
                          context,
                          context.l10n.calibrateOnWatchHint,
                        ),
                      ),
                      trailing: const Icon(Icons.chevron_right_rounded),
                    ),
                  ],
                ],
              ),
            ),
          ],
          if (controller.canOpenCardiovascularTrends)
            Card(
              margin: EdgeInsets.zero,
              child: ListTile(
                key: const Key('all-health-cardiovascular-trends'),
                leading: const Icon(
                  Icons.monitor_heart_outlined,
                  color: SaydianColors.blue,
                ),
                title: Text(cardiovascularTitle(context)),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => openCardiovascularHealth(context, controller),
              ),
            ),
        ],
      ),
    );
  }
}

class AllHealthDataPage extends StatelessWidget {
  const AllHealthDataPage({
    required this.controller,
    this.title = '全部健康数据',
    super.key,
  });

  final AppController controller;
  final String title;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(uiCopy(context, title))),
      body: ListenableBuilder(
        listenable: controller,
        builder: (context, _) => HealthPage(controller: controller),
      ),
    );
  }
}

Future<bool> _confirmU19Reading(
  BuildContext context,
  AppController controller,
  HealthMetric metric,
) async {
  final zh = Localizations.localeOf(context).languageCode == 'zh';
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialog) => AlertDialog(
      key: const Key('u19-measurement-confirmation'),
      scrollable: true,
      title: Text(
        context.l10n.metricMeasurement(context.l10n.metricName(metric)),
      ),
      content: Text(
        zh
            ? '请确认手表已结束上一次测量，正确佩戴并保持手臂静止。血压测量时手表会充气；不适时请在手表上结束测量。'
            : 'End any previous reading on your watch. Wear it correctly and keep your arm still. Blood pressure readings inflate the band; stop on your watch if uncomfortable.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialog, false),
          child: Text(context.l10n.cancel),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(dialog, true),
          child: Text(zh ? '开始测量' : 'Start reading'),
        ),
      ],
    ),
  );
  if (confirmed != true || !context.mounted) return false;
  return await controller.confirmU19MeasurementIdle() && context.mounted;
}

Future<bool> _confirmWatchReading(
  BuildContext context,
  AppController controller,
  HealthMetric metric,
) async {
  final owner = healthUiOwnerKey(controller);
  final target = controller.connectedDevice?.id;
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialog) => AlertDialog(
      key: const Key('watch-measurement-confirmation'),
      scrollable: true,
      title: Text(
        context.l10n.metricMeasurement(context.l10n.metricName(metric)),
      ),
      content: Text(
        uiCopy(
          context,
          metric == HealthMetric.ecg
              ? '戴好手表，将另一只手的手指持续贴在心电电极上。'
              : '戴好手表，放松并保持手臂静止。若表带充气时感到不适，请结束测量。',
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialog, false),
          child: Text(context.l10n.cancel),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(dialog, true),
          child: Text(uiCopy(context, '开始测量')),
        ),
      ],
    ),
  );
  return confirmed == true &&
      context.mounted &&
      healthUiOwnerKey(controller) == owner &&
      controller.connectedDevice?.id == target &&
      controller.canMeasureHealthMetric(metric);
}

Future<void> _showHealthMeasurementDialog(
  BuildContext context,
  AppController controller,
  HealthMetric metric,
) async {
  if (!controller.canMeasureHealthMetric(metric)) return;
  if (controller.connectedDevice?.sdkSource == WearableSdkSource.urion &&
      !await _confirmU19Reading(context, controller, metric)) {
    return;
  }
  if (!context.mounted) return;
  final isSupportedWatch =
      controller.healthReleasePolicy.hasWatchMeasurementScope &&
      WellnessReleasePolicy.watchMeasurementMetrics.contains(metric);
  if (isSupportedWatch &&
      !await _confirmWatchReading(context, controller, metric)) {
    return;
  }
  if (!context.mounted) return;
  await showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _HealthMeasurementDialog(
      controller: controller,
      metric: metric,
      isSupportedWatch: isSupportedWatch,
    ),
  );
}

class _HealthMeasurementDialog extends StatefulWidget {
  const _HealthMeasurementDialog({
    required this.controller,
    required this.metric,
    required this.isSupportedWatch,
  });

  final AppController controller;
  final HealthMetric metric;
  final bool isSupportedWatch;

  @override
  State<_HealthMeasurementDialog> createState() =>
      _HealthMeasurementDialogState();
}

class _HealthMeasurementDialogState extends State<_HealthMeasurementDialog> {
  // Completion comes from the active SDK operation, not a newer passive
  // history timestamp or an old home-cache value.
  bool _stopping = false;
  String? _startFailure;
  int _startRequest = 0;
  int? _ownedOperation;
  Timer? _waitTicker;
  Stopwatch? _waitStopwatch;
  late final (bool, String?, String?) _readingOwner;
  late final String? _readingDevice;

  bool get _ownsMeasurement =>
      _ownedOperation == widget.controller.measurementOperationToken;

  @override
  void initState() {
    super.initState();
    if (widget.isSupportedWatch) {
      // Take the snapshot before the first frame or any wearer input.
      _readingOwner = healthUiOwnerKey(widget.controller);
      _readingDevice = widget.controller.connectedDevice?.id;
    }
    // 拒绝启动不是测量中；先建立对话框，再展示控制器返回的明确失败。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_stopping) unawaited(_start());
    });
  }

  Future<void> _start() async {
    if (!mounted || _stopping) return;
    if (widget.isSupportedWatch &&
        (_readingOwner != healthUiOwnerKey(widget.controller) ||
            _readingDevice != widget.controller.connectedDevice?.id)) {
      setState(() => _startFailure = '手表连接已变化，请重新打开测量');
      return;
    }
    final request = ++_startRequest;
    setState(() => _startFailure = null);
    _stopWaitClock();
    _waitStopwatch = Stopwatch()..start();
    // 只刷新已用时间，不把时间推移伪装成设备百分比或有效 HRV 样本。
    _waitTicker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted ||
          !_ownsMeasurement ||
          widget.controller.activeMeasurementMetric != widget.metric) {
        _stopWaitClock();
        return;
      }
      setState(() {});
    });
    final previousOperation = widget.controller.measurementOperationToken;
    final pending = widget.controller.startMeasurement(widget.metric);
    final operation = widget.controller.measurementOperationToken;
    _ownedOperation = operation != previousOperation ? operation : null;
    final started = await pending;
    if (!mounted || request != _startRequest) return;
    if (!started &&
        !(_ownsMeasurement &&
            widget.controller.measurementResult?.metric == widget.metric)) {
      _stopWaitClock();
      setState(() {
        _startFailure =
            widget.controller.measurementErrorMessage ??
            widget.controller.errorMessage ??
            uiCopy(context, "本次测量未能开始，请稍后重试");
      });
    }
  }

  Future<void> _finish() async {
    if (_stopping) return;
    _stopWaitClock();
    _startRequest++;
    setState(() => _stopping = true);
    final record = widget.controller.measurementResult;
    final completed = _ownsMeasurement && record?.metric == widget.metric;
    if (completed) {
      if (mounted) Navigator.of(context).pop();
      return;
    }
    // A few vendor firmwares do not acknowledge a stop command promptly.
    // Close the dialog first so the user never gets trapped on a spinner;
    // AppController still performs the bounded stop in the background.
    if (mounted) Navigator.of(context).pop();
    if (_ownsMeasurement &&
        widget.controller.activeMeasurementMetric == widget.metric) {
      await widget.controller.stopMeasurement(widget.metric);
    }
  }

  Future<void> _retry() async {
    if (_stopping) return;
    _stopWaitClock();
    _startRequest++;
    setState(() => _stopping = true);
    if (_ownsMeasurement &&
        widget.controller.activeMeasurementMetric == widget.metric) {
      await widget.controller.stopMeasurement(widget.metric);
    }
    if (!mounted) return;
    setState(() => _stopping = false);
    if (widget.controller.connectedDevice?.sdkSource ==
        WearableSdkSource.urion) {
      if (!await _confirmU19Reading(
        context,
        widget.controller,
        widget.metric,
      )) {
        return;
      }
    }
    await _start();
  }

  void _stopWaitClock() {
    _waitTicker?.cancel();
    _waitTicker = null;
    _waitStopwatch?.stop();
  }

  @override
  void dispose() {
    _startRequest++;
    _stopWaitClock();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_finish());
      },
      child: ListenableBuilder(
        listenable: widget.controller,
        builder: (context, _) {
          if (!widget.controller.healthReleasePolicy.allowsManualMeasurement(
            widget.metric,
          )) {
            return AlertDialog(
              content: Text(uiCopy(context, "测量已停止")),
              actions: [
                TextButton(onPressed: _finish, child: Text(context.l10n.close)),
              ],
            );
          }
          final record = widget.controller.measurementResult;
          final isNew =
              _ownsMeasurement &&
              record != null &&
              record.metric == widget.metric;
          // 会话清理或其他入口停止后可能没有错误文本。旧窗口失去操作归属时
          // 必须进入终态，不能继续等，更不能显示/停止另一轮的进度和结果。
          final interrupted =
              _ownedOperation != null &&
              (!_ownsMeasurement ||
                  widget.controller.activeMeasurementMetric != widget.metric);
          final failure =
              _startFailure ??
              (_ownsMeasurement
                  ? widget.controller.measurementErrorMessage
                  : null) ??
              (interrupted ? uiCopy(context, "测量已停止，请重新开始") : null);
          final failed = !isNew && failure != null;
          final isU19 =
              widget.controller.connectedDevice?.sdkSource ==
              WearableSdkSource.urion;
          final waitingMessage = widget.isSupportedWatch
              ? uiCopy(
                  context,
                  widget.metric == HealthMetric.bloodPressure
                      ? '请戴好手表，保持手臂静止，等待测量完成'
                      : widget.controller.measurementWearConfirmed
                      ? '戴好手表，将另一只手的手指持续贴在心电电极上。'
                      : '未检测到电极接触，请让手指贴紧手表电极。',
                )
              : isU19
              ? uiCopy(
                  context,
                  widget.controller.measurementAwaitingResult
                      ? '手表已测完，正在获取结果'
                      : '请戴好手表，保持手臂静止，等待测量完成',
                )
              : !widget.controller.measurementWearConfirmed
              ? switch (widget.metric) {
                  HealthMetric.ecg => uiCopy(
                    context,
                    "未检测到电极接触，请正确佩戴戒指并将手指持续贴在心电电极上",
                  ),
                  HealthMetric.bodyComposition ||
                  HealthMetric.bloodComposition => uiCopy(
                    context,
                    "未检测到正确接触，请确认戒指贴合手指并按页面指引调整接触位置",
                  ),
                  _ => uiCopy(context, "未检测到正确佩戴，请将戒指贴合手指后继续测量"),
                }
              : switch (widget.metric) {
                  HealthMetric.bloodPressure =>
                    widget.controller.connectedDevice?.sdkSource ==
                            WearableSdkSource.urion
                        ? (Localizations.localeOf(context).languageCode == 'zh'
                              ? '请保持手臂静止，等待手表测量完成'
                              : 'Keep your arm still while your watch measures.')
                        : uiCopy(context, "正在测量血压，请保持戒指贴合手指、手臂静止并等待结果"),
                  HealthMetric.ecg => uiCopy(context, "请正确佩戴戒指，并将手指持续贴在心电电极上"),
                  HealthMetric.hrv => uiCopy(
                    context,
                    "请将戒指贴合手指并保持静止，等待 HRV 测量结果",
                  ),
                  HealthMetric.stress => uiCopy(
                    context,
                    "请将戒指贴合手指并保持静止，等待压力测量结果",
                  ),
                  HealthMetric.bodyComposition ||
                  HealthMetric.bloodComposition => uiCopy(
                    context,
                    "请保持戒指正确贴合，测量完成前不要移动",
                  ),
                  _ => uiCopy(context, "请戴好戒指并保持静止\n等待戒指返回测量结果"),
                };
          final hasWatchEcgResult =
              widget.isSupportedWatch &&
              isNew &&
              widget.metric == HealthMetric.ecg;
          final waveform = hasWatchEcgResult
              ? record.samples
              : widget.controller.measurementSamples;
          return AlertDialog(
            title: Text(
              context.l10n.metricMeasurement(
                context.l10n.metricName(widget.metric),
              ),
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    isNew
                        ? Icons.check_circle_rounded
                        : failed
                        ? Icons.error_outline_rounded
                        : Icons.monitor_heart_rounded,
                    color: isNew
                        ? SaydianColors.green
                        : failed
                        ? SaydianColors.danger
                        : SaydianColors.pink,
                    size: 54,
                  ),
                  const SizedBox(height: 14),
                  Text(
                    hasWatchEcgResult
                        ? uiCopy(context, '测量完成')
                        : isNew
                        ? '${_healthDisplayValue(record, widget.controller)} ${_healthDisplayUnit(widget.metric, record, widget.controller)}'
                        : failed
                        ? appStatusCopy(
                            failure,
                            context: context,
                            genericDevice: isU19 || widget.isSupportedWatch,
                          )
                        : waitingMessage,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: isNew ? 24 : 16,
                      fontWeight: isNew ? FontWeight.w900 : FontWeight.w600,
                      height: 1.5,
                    ),
                  ),
                  if (isNew && !widget.controller.isWellnessOnly) ...[
                    const SizedBox(height: 12),
                    Builder(
                      builder: (context) {
                        final interpretation = interpretHealthRecord(record);
                        return Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: SaydianColors.brandRedSoft,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                interpretation.title,
                                style: const TextStyle(
                                  color: SaydianColors.brandRedDark,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                interpretation.detail,
                                style: const TextStyle(
                                  fontSize: 13,
                                  height: 1.45,
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ],
                  if ((!isNew || hasWatchEcgResult) &&
                      !failed &&
                      widget.metric == HealthMetric.ecg &&
                      waveform.length > 1) ...[
                    const SizedBox(height: 14),
                    Container(
                      height: 160,
                      width: double.infinity,
                      clipBehavior: Clip.antiAlias,
                      decoration: BoxDecoration(
                        color: const Color(0xFF08090B),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: CustomPaint(
                        painter: _LiveEcgPainter(
                          waveform,
                          sampleFrequency: hasWatchEcgResult
                              ? (record.values['sampleFrequency']?.toInt() ??
                                    widget
                                        .controller
                                        .measurementSampleFrequency)
                              : widget.controller.measurementSampleFrequency,
                        ),
                      ),
                    ),
                  ],
                  if (!isNew && !failed) ...[
                    if (widget.metric == HealthMetric.bloodPressure) ...[
                      const SizedBox(height: 14),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: SaydianColors.brandGoldSoft,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          context.l10n.spotCheckCuffHint,
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 13, height: 1.45),
                        ),
                      ),
                    ],
                    const SizedBox(height: 16),
                    LinearProgressIndicator(
                      value: widget.controller.measurementProgress > 0
                          ? widget.controller.measurementProgress / 100
                          : null,
                    ),
                    if (widget.metric == HealthMetric.hrv) ...[
                      const SizedBox(height: 8),
                      Builder(
                        builder: (context) {
                          final limit = widget.controller
                              .measurementTimeLimitFor(widget.metric);
                          final elapsed =
                              (_waitStopwatch?.elapsed.inSeconds ?? 0).clamp(
                                0,
                                limit.inSeconds,
                              );
                          String clock(int seconds) =>
                              '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';
                          return Text(
                            uiCopy(
                              context,
                              "已等待 {p0} · 最长 {p1}",
                              parameters: [
                                clock(elapsed),
                                clock(limit.inSeconds),
                              ],
                            ),
                            style: const TextStyle(
                              color: SaydianColors.muted,
                              fontSize: 13,
                            ),
                          );
                        },
                      ),
                    ],
                    if (widget.controller.measurementProgress > 0) ...[
                      const SizedBox(height: 6),
                      Text(
                        uiCopy(
                          context,
                          "测量进度 {p0}%",
                          parameters: [widget.controller.measurementProgress],
                        ),
                        style: const TextStyle(
                          color: SaydianColors.muted,
                          fontSize: 14,
                        ),
                      ),
                    ],
                  ],
                ],
              ),
            ),
            actions: [
              if (failed)
                FilledButton(
                  onPressed: _stopping ? null : _retry,
                  child: Text(context.l10n.measureAgain),
                ),
              TextButton(
                onPressed: _stopping ? null : _finish,
                child: Text(
                  _stopping
                      ? uiCopy(context, "正在停止")
                      : isNew
                      ? uiCopy(context, "完成")
                      : failed
                      ? uiCopy(context, "关闭")
                      : isU19
                      ? context.l10n.close
                      : uiCopy(context, "结束测量"),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

String _healthDisplayValue(HealthRecord? record, AppController controller) {
  if (record == null) return '--';
  if (hasUnconfirmedCalorieUnit(record)) return '--';
  final value =
      record.values['value'] ??
      (record.values.isEmpty ? null : record.values.values.first);
  if (value == null) return record.displayValue;
  if (record.metric == HealthMetric.distance &&
      controller.distanceUnit == '英里') {
    return (value * 0.621371).toStringAsFixed(2);
  }
  if (record.metric == HealthMetric.bodyTemperature &&
      controller.temperatureUnit == '华氏度（℉）') {
    return (value * 9 / 5 + 32).toStringAsFixed(1);
  }
  return record.displayValue;
}

String _healthDisplayUnit(
  HealthMetric metric,
  HealthRecord? record,
  AppController controller,
) {
  if (record != null && hasUnconfirmedCalorieUnit(record)) return '';
  if (metric == HealthMetric.distance && controller.distanceUnit == '英里') {
    return 'mi';
  }
  if (metric == HealthMetric.bodyTemperature &&
      controller.temperatureUnit == '华氏度（℉）') {
    return '℉';
  }
  return record?.unit ?? metric.defaultUnit;
}

class _HealthRow extends StatelessWidget {
  const _HealthRow({
    required this.controller,
    required this.metric,
    required this.record,
    required this.supported,
    required this.connected,
  });

  final AppController controller;
  final HealthMetric metric;
  final HealthRecord? record;
  final bool? supported;
  final bool connected;

  @override
  Widget build(BuildContext context) {
    final status = record != null
        ? uiCopy(
            context,
            "最近 {p0}",
            parameters: [
              DateFormat('MM-dd HH:mm').format(record!.measuredAt.toLocal()),
            ],
          )
        : !connected
        ? uiCopy(context, "连接戒指后使用")
        : supported == false
        ? uiCopy(context, "当前戒指暂不支持在 App 中测量")
        : uiCopy(context, "暂无测量记录");
    final recordedEcg =
        record != null &&
        metric == HealthMetric.ecg &&
        controller.healthReleasePolicy.isCurrentWatchMeasurementRecord(record!);
    final unit = _healthDisplayUnit(metric, record, controller);
    final icon = switch (metric) {
      HealthMetric.heartRate => Icons.favorite_rounded,
      HealthMetric.bloodOxygen => Icons.water_drop_rounded,
      HealthMetric.bloodPressure => Icons.speed_rounded,
      HealthMetric.bloodGlucose => Icons.water_drop_outlined,
      HealthMetric.bodyTemperature => Icons.thermostat_rounded,
      HealthMetric.ecg => Icons.monitor_heart_outlined,
      HealthMetric.hrv => Icons.show_chart_rounded,
      HealthMetric.stress => Icons.spa_rounded,
      HealthMetric.bodyComposition => Icons.accessibility_new_rounded,
      HealthMetric.bloodComposition => Icons.bloodtype_outlined,
      HealthMetric.steps => Icons.directions_walk_rounded,
      HealthMetric.distance => Icons.location_on_rounded,
      HealthMetric.calories => Icons.local_fire_department_rounded,
      HealthMetric.sleep => Icons.bedtime_rounded,
    };
    final color = switch (metric) {
      HealthMetric.heartRate => SaydianColors.pink,
      HealthMetric.bloodOxygen => SaydianColors.blue,
      HealthMetric.bloodPressure => SaydianColors.orange,
      HealthMetric.bloodGlucose => SaydianColors.green,
      HealthMetric.bodyTemperature => SaydianColors.cyan,
      HealthMetric.ecg => const Color(0xFF6E8DF5),
      HealthMetric.hrv => const Color(0xFF8C7CF0),
      HealthMetric.stress => const Color(0xFF5E9B78),
      HealthMetric.bodyComposition => SaydianColors.cyan,
      HealthMetric.bloodComposition => SaydianColors.pink,
      HealthMetric.sleep => const Color(0xFF8C7CF0),
      _ => SaydianColors.green,
    };
    final largeText = MediaQuery.textScalerOf(context).scale(14) > 18;
    final reading = [
      Text(
        recordedEcg
            ? uiCopy(context, '已记录')
            : _healthDisplayValue(record, controller),
        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
      ),
      if (unit.isNotEmpty)
        Text(
          unit,
          style: const TextStyle(color: SaydianColors.muted, fontSize: 14),
        ),
    ];
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) =>
                HealthHistoryPage(controller: controller, metric: metric),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 14),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.13),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(icon, color: color, size: 23),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.l10n.metricName(metric),
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    if (largeText)
                      Wrap(
                        spacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: reading,
                      ),
                    const SizedBox(height: 4),
                    Text(
                      status,
                      maxLines: largeText ? null : 2,
                      style: const TextStyle(
                        color: SaydianColors.muted,
                        fontSize: 14,
                      ),
                    ),
                  ],
                ),
              ),
              if (!largeText) ...[
                const SizedBox(width: 8),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: reading,
                ),
              ],
              const SizedBox(width: 8),
              const Icon(Icons.chevron_right_rounded),
            ],
          ),
        ),
      ),
    );
  }
}

class HealthHistoryPage extends StatelessWidget {
  const HealthHistoryPage({
    required this.controller,
    required this.metric,
    super.key,
  });

  final AppController controller;
  final HealthMetric metric;

  @override
  Widget build(BuildContext context) {
    return HealthTrendPage(
      controller: controller,
      metric: metric,
      onMeasure: (trendContext) =>
          _showHealthMeasurementDialog(trendContext, controller, metric),
    );
  }
}

class _LiveEcgPainter extends CustomPainter {
  const _LiveEcgPainter(this.samples, {required this.sampleFrequency});

  final List<num> samples;
  final int sampleFrequency;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = const Color(0xFF08090B),
    );
    // Match the watch's black-grid live view while retaining medical-paper
    // timing (25 mm/s) and voltage (10 mm/mV). This path intentionally uses
    // the calibrated ADC samples directly: history denoising would deform a
    // short, still-growing live window.
    // Match HBandSDK's EcgHeartRealthView: 16 major vertical squares, each
    // split into five minor squares. The previous 32-row grid magnified the
    // same calibrated mV samples by 2.5x and clipped W9S traces to the rails.
    final smallGrid = liveEcgMinorGridSize(size.height);
    final thinGrid = Paint()
      ..color = const Color(0x334B1B22)
      ..strokeWidth = .7;
    final boldGrid = Paint()
      ..color = const Color(0x665F202A)
      ..strokeWidth = 1;
    for (var index = 0, x = 0.0; x <= size.width; index++, x += smallGrid) {
      canvas.drawLine(
        Offset(x, 0),
        Offset(x, size.height),
        index % 5 == 0 ? boldGrid : thinGrid,
      );
    }
    for (var index = 0, y = 0.0; y <= size.height; index++, y += smallGrid) {
      canvas.drawLine(
        Offset(0, y),
        Offset(size.width, y),
        index % 5 == 0 ? boldGrid : thinGrid,
      );
    }
    final frequency = sampleFrequency.clamp(50, 1000);
    final xStep = smallGrid * 25 / frequency;
    final capacity = math.max(2, (size.width / xStep).ceil() + 1);
    final visible = samples.length > capacity
        ? samples.sublist(samples.length - capacity)
        : samples;
    if (visible.length < 2) return;
    final displaySamples = prepareLiveEcgTrace(
      visible,
      sampleFrequency: frequency,
    );
    final baseline = size.height * .58;
    final path = Path();
    final firstX = size.width - (displaySamples.length - 1) * xStep;
    var drawing = false;
    for (var index = 0; index < displaySamples.length; index++) {
      final sample = displaySamples[index];
      if (sample == null) {
        drawing = false;
        continue;
      }
      final x = firstX + index * xStep;
      final y = baseline - sample * 10 * smallGrid;
      if (drawing) {
        path.lineTo(x, y);
      } else {
        path.moveTo(x, y);
        drawing = true;
      }
    }
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.drawPath(
      path,
      Paint()
        ..color = SaydianColors.techViolet
        ..strokeWidth = 1.6
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _LiveEcgPainter oldDelegate) =>
      oldDelegate.samples != samples ||
      oldDelegate.sampleFrequency != sampleFrequency;
}
