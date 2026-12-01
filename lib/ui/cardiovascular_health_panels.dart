part of 'cardiovascular_health_page.dart';

class _CardioPanel extends StatelessWidget {
  const _CardioPanel({required this.children, this.tinted = false});
  final List<Widget> children;
  final bool tinted;

  @override
  Widget build(BuildContext context) => Material(
    color: tinted ? _cardioTint : Colors.white,
    shape: RoundedRectangleBorder(
      side: BorderSide(
        color: tinted ? const Color(0xffebd3dc) : SaydianColors.line,
      ),
      borderRadius: BorderRadius.circular(23),
    ),
    clipBehavior: Clip.antiAlias,
    child: Padding(
      padding: const EdgeInsets.all(17),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    ),
  );
}

class _CardioRiskPanel extends StatelessWidget {
  const _CardioRiskPanel({
    required this.view,
    required this.automaticPressure,
    required this.busy,
    required this.onBasics,
    required this.onQuestions,
    required this.onReference,
    required this.onPressure,
  });
  final CardioView view;
  final bool busy, automaticPressure;
  final VoidCallback onBasics, onQuestions, onReference, onPressure;

  @override
  Widget build(BuildContext context) {
    final risk = view.risk;
    final text = Theme.of(context).textTheme;
    final issues = risk.issues;
    final missing = [
      if (risk.actualAge == null) ringText(context, '出生日期', 'date of birth'),
      if (issues.contains('sex')) ringText(context, '性别', 'sex'),
      if (issues.contains('height')) ringText(context, '身高', 'height'),
      if (issues.contains('weight')) ringText(context, '体重', 'weight'),
    ];
    final unsupported =
        (risk.actualAge != null && issues.contains('age_not_supported')) ||
        (risk.status == 'NOT_APPLICABLE' &&
            issues.contains('priorCvd') &&
            risk.actualAge != null);
    final missingBasics = missing.isNotEmpty;
    final missingAnswers = issues.any(
      {'smoking', 'diabetes', 'treated', 'priorCvd'}.contains,
    );
    final needsConfirmation = issues.contains('resting_confirmation');
    final (caption, action, callback) = unsupported
        ? (
            ringText(
              context,
              '仍可查看你的真实测量趋势。',
              'Your recorded trends are still available.',
            ),
            '',
            null,
          )
        : missingBasics
        ? (
            ringText(
              context,
              '补充${missing.join('、')}后即可继续评估。',
              'Add your ${missing.join(', ')} to continue your assessment.',
            ),
            ringText(context, '完善基本资料', 'Complete my profile'),
            onBasics,
          )
        : missingAnswers
        ? (
            ringText(
              context,
              '回答吸烟、用药、糖尿病和心血管病史四个问题。',
              'Answer four questions about smoking, medication, diabetes and cardiovascular history.',
            ),
            ringText(context, '回答四个问题', 'Answer four questions'),
            onQuestions,
          )
        : needsConfirmation
        ? (
            ringText(
              context,
              '请确认这组手表袖带读数是在静息时测量的。',
              'Confirm the watch cuff reading was taken at rest.',
            ),
            ringText(context, '核对血压记录', 'Check the reading'),
            onPressure,
          )
        : (
            ringText(
              context,
              '补一条静息血压，了解你的心血管年龄。',
              'Add a resting blood pressure reading to learn your estimated heart age.',
            ),
            ringText(context, '录入静息血压', 'Add resting blood pressure'),
            onReference,
          );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _CardioPanel(
          tinted: true,
          children: [
            Text(
              ringText(context, '估算心血管年龄', 'Estimated heart age'),
              style: text.titleMedium?.copyWith(
                color: _cardioInk,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            if (risk.ready) ...[
              Text(
                _cardioAge(context, risk.age!),
                key: const Key('cardio-heart-age'),
                style: text.displaySmall?.copyWith(
                  color: _cardioInk,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 9),
              _CardioAgeRuler(risk: risk),
              const SizedBox(height: 8),
              Text(
                ringText(
                  context,
                  '评估于 ${_cardioDate(context, risk.on)}',
                  'Estimated ${_cardioDate(context, risk.on)}',
                ),
                style: text.bodySmall,
              ),
            ] else ...[
              Text(
                unsupported
                    ? ringText(
                        context,
                        '当前资料不适用此模型',
                        'This model does not apply to your profile',
                      )
                    : caption,
                style: text.bodyLarge,
              ),
              if (unsupported) ...[
                const SizedBox(height: 5),
                Text(caption, style: text.bodySmall),
              ],
              if (callback != null) ...[
                const SizedBox(height: 10),
                FilledButton(
                  onPressed: busy ? null : callback,
                  child: Text(action),
                ),
              ],
            ],
            const SizedBox(height: 5),
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              childrenPadding: EdgeInsets.zero,
              title: Text(
                ringText(context, '查看计算依据', 'View calculation details'),
              ),
              expandedCrossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  ringText(
                    context,
                    'Framingham 2008 · BMI 版',
                    'Framingham 2008 · BMI',
                  ),
                  style: text.titleSmall,
                ),
                const SizedBox(height: 6),
                Text(
                  ringText(
                    context,
                    'Framingham BMI 模型用年龄、性别、身高体重、静息血压和四项风险资料估算首次事件风险，再换算成同等风险的参考年龄。适用于 30–74 岁、无既往心血管疾病的人群。模型依据美国人群，尚未针对中国会员校准，供健康管理参考。',
                    'Framingham BMI uses age, sex, height, weight, resting blood pressure and risk factors to estimate first-event risk. Heart age is the reference age with the same estimated risk. It applies to adults aged 30–74 with no prior cardiovascular disease. It was developed in a US population and has not been calibrated for Say Ring members in China.',
                  ),
                ),
                if (risk.pressure case final pressure?) ...[
                  const SizedBox(height: 10),
                  Text(
                    _pressureReading(context, pressure),
                    style: text.titleSmall,
                  ),
                  Text(
                    '${_pressureSource(context, pressure)} · ${_cardioDate(context, pressure.at)} · ${TimeOfDay.fromDateTime(pressure.at).format(context)}',
                  ),
                  Text(
                    pressure.count > 1
                        ? ringText(
                            context,
                            '同源静息读数均值',
                            'Average of readings from the same source',
                          )
                        : ringText(context, '单次测量', 'Single reading'),
                    style: text.bodySmall,
                  ),
                ],
                Wrap(
                  spacing: 4,
                  children: [
                    if (view.pressures.isNotEmpty)
                      TextButton(
                        onPressed: busy ? null : onPressure,
                        child: Text(
                          automaticPressure
                              ? ringText(
                                  context,
                                  '自动选择最近记录',
                                  'Use latest eligible reading',
                                )
                              : ringText(
                                  context,
                                  '更换血压记录',
                                  'Choose blood pressure',
                                ),
                        ),
                      ),
                    TextButton(
                      onPressed: busy ? null : onReference,
                      child: Text(
                        ringText(
                          context,
                          '录入静息血压',
                          'Add resting blood pressure',
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: busy ? null : onBasics,
                      child: Text(
                        ringText(context, '编辑基本资料', 'Edit my profile'),
                      ),
                    ),
                    TextButton(
                      onPressed: busy ? null : onQuestions,
                      child: Text(
                        ringText(context, '编辑风险资料', 'Edit risk factors'),
                      ),
                    ),
                    TextButton(
                      onPressed: () => launchUrl(
                        Uri.parse(_cardioSource),
                        mode: LaunchMode.externalApplication,
                      ),
                      child: const Text('Framingham Heart Study ↗'),
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
        if (risk.ready) ...[
          const SizedBox(height: 14),
          _CardioRiskProbability(value: risk.riskPercent!),
        ],
      ],
    );
  }
}

class _CardioAgeRuler extends StatelessWidget {
  const _CardioAgeRuler({required this.risk});
  final CardioRisk risk;

  @override
  Widget build(BuildContext context) {
    final age = switch (risk.age) {
      final num value => value,
      '<30' => 30,
      _ => 74,
    };
    final actual = risk.actualAge ?? age;
    double position(num value) => (value.clamp(30, 74) - 30) / 44;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ExcludeSemantics(
          child: SizedBox(
            height: 18,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Container(
                  height: 6,
                  decoration: BoxDecoration(
                    color: const Color(0xffead6de),
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                Align(
                  alignment: Alignment(position(actual) * 2 - 1, 0),
                  child: const Icon(
                    Icons.circle,
                    color: Color(0xff416970),
                    size: 13,
                  ),
                ),
                Align(
                  alignment: Alignment(position(age) * 2 - 1, 0),
                  child: const Icon(
                    Icons.circle_outlined,
                    color: _cardioInk,
                    size: 17,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 4),
        Wrap(
          spacing: 15,
          runSpacing: 6,
          children: [
            _CardioLegend(
              color: const Color(0xff416970),
              text: ringText(
                context,
                '实际 ${_cardioAge(context, actual)}',
                'Actual ${_cardioAge(context, actual)}',
              ),
            ),
            _CardioLegend(
              color: _cardioInk,
              hollow: true,
              text: ringText(
                context,
                '估算 ${_cardioAge(context, risk.age!)}',
                'Estimated ${_cardioAge(context, risk.age!)}',
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _CardioLegend extends StatelessWidget {
  const _CardioLegend({
    required this.color,
    required this.text,
    this.hollow = false,
  });
  final Color color;
  final String text;
  final bool hollow;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(
        hollow ? Icons.circle_outlined : Icons.circle,
        color: color,
        size: 12,
      ),
      const SizedBox(width: 5),
      Flexible(child: Text(text, style: Theme.of(context).textTheme.bodySmall)),
    ],
  );
}

class _CardioRiskProbability extends StatelessWidget {
  const _CardioRiskProbability({required this.value});
  final num value;

  @override
  Widget build(BuildContext context) {
    final precision = NumberFormat(
      '0.00',
      Localizations.localeOf(context).toLanguageTag(),
    );
    final riskText = cardioRiskPercent(value, precision.format);
    final perHundred = value < 1 && value > 0
        ? ringText(context, '少于 1 位', 'fewer than 1')
        : ringText(
            context,
            '约 ${_cardioNumber(context, value.round())} 位',
            'about ${_cardioNumber(context, value.round())}',
          );
    final style = Theme.of(context).textTheme;
    return _CardioPanel(
      children: [
        Text(
          ringText(
            context,
            '未来 10 年首次心血管事件风险',
            '10-year risk of a first cardiovascular event',
          ),
          style: style.titleMedium,
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 20,
          runSpacing: 10,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              riskText,
              key: const Key('cardio-risk-percent'),
              style: style.displaySmall?.copyWith(
                color: _cardioInk,
                fontWeight: FontWeight.w800,
              ),
            ),
            ExcludeSemantics(
              child: CustomPaint(
                key: const Key('cardio-hundred-dots'),
                size: const Size(70, 57),
                painter: _HundredDots(value.toDouble()),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          ringText(
            context,
            '每 100 位情况相近的人中，估计 $perHundred 在 10 年内首次发生心血管事件。',
            'Out of 100 people with similar risk factors, $perHundred would be expected to have a first cardiovascular event within 10 years.',
          ),
        ),
      ],
    );
  }
}

class _HundredDots extends CustomPainter {
  const _HundredDots(this.value);
  final double value;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint();
    final dx = size.width / 10, dy = size.height / 10;
    for (var row = 0; row < 10; row++) {
      for (var col = 0; col < 10; col++) {
        final portion = (value - 10 * row - col).clamp(0.0, 1.0);
        final center = Offset(dx * (col + .5), dy * (row + .5));
        canvas.drawCircle(center, 2.05, paint..color = const Color(0xffead6de));
        if (portion > 0) {
          canvas.drawCircle(
            center,
            2.05 * math.sqrt(portion),
            paint..color = _cardioInk,
          );
        }
      }
    }
  }

  @override
  bool shouldRepaint(_HundredDots oldDelegate) => oldDelegate.value != value;
}

String _pressureReading(BuildContext context, CardioPressure pressure) =>
    '${_cardioNumber(context, pressure.systolic)} / ${_cardioNumber(context, pressure.diastolic)} mmHg';

String _pressureSource(BuildContext context, CardioPressure pressure) =>
    pressure.watch
    ? '${ringText(context, '腕式气泵', 'Watch cuff')} · ${pressure.model ?? ringText(context, '袖带实测', 'Cuff reading')}'
    : ringText(
        context,
        '手动参考 · 血压计',
        'Manual reference · Blood pressure monitor',
      );

String? _cardioTrendName(BuildContext context, CardioTrend series) {
  final name = switch (series.metric) {
    'BLOOD_PRESSURE' when series.key.contains('systolic') => ringText(
      context,
      '收缩压',
      'Systolic pressure',
    ),
    'BLOOD_PRESSURE' when series.key.contains('diastolic') => ringText(
      context,
      '舒张压',
      'Diastolic pressure',
    ),
    'HEART_RATE' => ringText(context, '心率', 'Heart rate'),
    'SLEEP' => ringText(context, '睡眠时长', 'Sleep duration'),
    'STEPS' => ringText(context, '步数', 'Steps'),
    'BLOOD_OXYGEN' => ringText(context, '血氧', 'Blood oxygen'),
    'HRV' => ringText(context, '心率变异性', 'HRV'),
    _ => null,
  };
  return name == null
      ? null
      : series.reference
      ? '$name · ${ringText(context, '参考测量', 'Reference')}'
      : name;
}

class _CardioAiPanel extends StatelessWidget {
  const _CardioAiPanel({
    required this.view,
    required this.days,
    required this.busy,
    required this.pollPaused,
    required this.onDay,
    required this.onRefresh,
    required this.onGenerate,
    required this.onConsent,
  });
  final CardioView view;
  final int days;
  final bool busy, pollPaused;
  final ValueChanged<int> onDay;
  final VoidCallback onRefresh, onGenerate, onConsent;

  @override
  Widget build(BuildContext context) {
    final report = view.report;
    final english = Localizations.localeOf(context).languageCode != 'zh';
    final body =
        (english && report?.english.isNotEmpty == true
            ? report!.english
            : report?.content) ??
        const <String, Object?>{};
    final summary = ringRows(body['summary']).firstOrNull?['text'];
    final step = ringRows(body['suggestions']).firstOrNull?['text'];
    final running = !view.stale && report?.running == true;
    final blocks = view.blocks;
    final statuses = [
      if (blocks.contains('consent'))
        ringText(
          context,
          '请在 App 内同意当前健康 AI 分析说明。',
          'Review and accept the current health AI notice in the app.',
        ),
      if (blocks.contains('credits'))
        ringText(
          context,
          '没有可用的健康报告次数。',
          'You have no report credits remaining.',
        ),
      if (blocks.contains('data'))
        ringText(
          context,
          '有 3 天可分析的记录，或完成风险评估后，即可生成解读。',
          'Generate an analysis after logging three eligible days or completing your risk estimate.',
        ),
      if (blocks.contains('service'))
        ringText(
          context,
          'AI 分析暂不可用，可以查看本期趋势。',
          'AI analysis is unavailable. Your trends are available below.',
        ),
    ];
    return _CardioPanel(
      children: [
        Text(
          ringText(context, 'AI 心血管健康分析', 'AI cardiovascular analysis'),
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 5,
          children: [
            for (final value in [7, 30, 90])
              ChoiceChip(
                key: ValueKey('cardio-days-$value'),
                label: Text(ringText(context, '近 $value 天', '$value days')),
                selected: days == value,
                onSelected: busy || days == value ? null : (_) => onDay(value),
              ),
          ],
        ),
        if (report?.ready == true && summary is String) ...[
          const SizedBox(height: 11),
          Text(
            view.stale
                ? ringText(
                    context,
                    '上次分析 · ${_cardioDate(context, report!.on)}',
                    'Previous analysis · ${_cardioDate(context, report.on)}',
                  )
                : ringText(
                    context,
                    'AI 观察 · ${_cardioDate(context, report!.on)}',
                    'AI insight · ${_cardioDate(context, report.on)}',
                  ),
            style: Theme.of(
              context,
            ).textTheme.labelMedium?.copyWith(color: _cardioInk),
          ),
          if (english && report.english.isEmpty)
            Text(
              'Original report in Chinese',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          const SizedBox(height: 4),
          Text(summary),
          if (step is String) ...[
            const SizedBox(height: 7),
            Text(
              step,
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
            ),
          ],
        ],
        if (running) ...[
          const SizedBox(height: 10),
          if (!pollPaused) const LinearProgressIndicator(),
          const SizedBox(height: 6),
          Text(
            pollPaused
                ? ringText(
                    context,
                    '报告仍在处理，可以稍后刷新查看。',
                    'Your report is processing. Check again shortly.',
                  )
                : ringText(context, '正在分析本期记录…', 'Analyzing your records…'),
          ),
          if (pollPaused)
            TextButton(
              onPressed: busy ? null : onRefresh,
              child: Text(ringText(context, '刷新状态', 'Check status')),
            ),
        ] else ...[
          if (report?.failed == true && !view.stale)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                ringText(
                  context,
                  '上次分析未完成，已按规则返还次数。',
                  'The last analysis did not finish. Your credit was returned.',
                ),
              ),
            ),
          if (view.canGenerate && (report?.ready != true || view.stale)) ...[
            const SizedBox(height: 8),
            Text(
              ringText(
                context,
                '将使用 1 次 · 剩余 ${view.credits} 次',
                'Uses 1 credit · ${view.credits} available',
              ),
            ),
            FilledButton.tonal(
              onPressed: busy ? null : onGenerate,
              child: Text(ringText(context, '生成分析', 'Generate analysis')),
            ),
          ] else if (report?.ready != true || view.stale) ...[
            for (final status in statuses)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(status),
              ),
            if (blocks.contains('consent') &&
                !blocks.contains('service') &&
                !blocks.contains('data'))
              OutlinedButton(
                onPressed: busy ? null : onConsent,
                child: Text(ringText(context, '阅读分析说明', 'Review AI notice')),
              ),
          ],
        ],
        ExpansionTile(
          tilePadding: EdgeInsets.zero,
          title: Text(
            ringText(context, '查看依据与同期趋势', 'View evidence and trends'),
          ),
          expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (view.stale)
              Text(
                ringText(
                  context,
                  '以下图表为本期记录。上次分析保留其原评估日期与依据。',
                  'The charts show this period. The previous analysis keeps its original date and evidence.',
                ),
              ),
            if (report?.ready == true &&
                view.stale &&
                report!.risk.pressure != null)
              Text(
                ringText(
                  context,
                  '上次血压依据 ${_pressureReading(context, report.risk.pressure!)}',
                  'Previous assessment used ${_pressureReading(context, report.risk.pressure!)}',
                ),
              ),
            if (view.trends.isEmpty)
              Text(
                ringText(
                  context,
                  '本期暂无可绘制的记录',
                  'No trend records for this period',
                ),
              ),
            for (final series in view.trends)
              if (_cardioTrendName(context, series) case final name?)
                _CardioMiniTrend(name: name, series: series, dates: view.dates),
            for (final row in ringRows(body['insights']))
              if (row['text'] case final String insight)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(insight),
                ),
            for (final limitation
                in (body['limitations'] as List? ?? const [])
                    .whereType<String>())
              Padding(
                padding: const EdgeInsets.only(top: 5),
                child: Text(
                  limitation,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            if (report?.ready == true ||
                !blocks.contains('consent') && !blocks.contains('service'))
              TextButton(
                onPressed: busy ? null : onConsent,
                child: Text(
                  ringText(context, '管理分析授权', 'Manage analysis permission'),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class _CardioMiniTrend extends StatelessWidget {
  const _CardioMiniTrend({
    required this.name,
    required this.series,
    required this.dates,
  });
  final String name;
  final CardioTrend series;
  final List<String> dates;

  @override
  Widget build(BuildContext context) {
    if (dates.isEmpty || series.points.isEmpty) return const SizedBox.shrink();
    final values = [for (final date in dates) series.points[date]?.toDouble()];
    final value = values.nonNulls.lastOrNull;
    if (value == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 12, bottom: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(name, style: Theme.of(context).textTheme.titleSmall),
          Text(
            ringText(
              context,
              '${series.points.length} 天有记录 · 最近 ${_cardioNumber(context, value)} ${series.unit}',
              '${series.points.length} days recorded · Latest ${_cardioNumber(context, value)} ${series.unit}',
            ),
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 5),
          SizedBox(
            height: 42,
            child: CustomPaint(painter: _CardioSparkline(values)),
          ),
          Wrap(
            spacing: 10,
            alignment: WrapAlignment.spaceBetween,
            children: [
              Text(
                _cardioDate(context, DateTime.parse(dates.first)),
                style: Theme.of(context).textTheme.bodySmall,
              ),
              Text(
                _cardioDate(context, DateTime.parse(dates.last)),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _CardioSparkline extends CustomPainter {
  _CardioSparkline(this.values);
  final List<double?> values;

  @override
  void paint(Canvas canvas, Size size) {
    final low = values.nonNulls.reduce(math.min),
        high = values.nonNulls.reduce(math.max);
    canvas.drawLine(
      Offset(0, size.height - 1),
      Offset(size.width, size.height - 1),
      Paint()..color = SaydianColors.line,
    );
    final ink = Paint()
      ..color = _cardioInk
      ..strokeWidth = 2;
    Offset? previous;
    for (var i = 0; i < values.length; i++) {
      final value = values[i];
      if (value == null) {
        previous = null;
        continue;
      }
      final fraction = high == low ? .5 : (value - low) / (high - low);
      final point = Offset(
        3 + (size.width - 6) * i / math.max(1, values.length - 1),
        size.height - 4 - (size.height - 8) * fraction,
      );
      if (previous != null) canvas.drawLine(previous, point, ink);
      canvas.drawCircle(point, 2.25, ink);
      previous = point;
    }
  }

  @override
  bool shouldRepaint(_CardioSparkline oldDelegate) =>
      oldDelegate.values != values;
}

class _CardioSharePanel extends StatelessWidget {
  const _CardioSharePanel({
    required this.view,
    required this.busy,
    required this.note,
    required this.onNote,
    required this.onShare,
  });
  final CardioView view;
  final bool busy;
  final String note;
  final VoidCallback onNote;
  final ValueChanged<BuildContext> onShare;

  @override
  Widget build(BuildContext context) {
    final card = view.share;
    final age = card['age'],
        risk = card['risk10yPercent'],
        insight = ringMap(card['insight']);
    final output =
        insight[Localizations.localeOf(context).languageCode == 'zh'
            ? 'zh'
            : 'en'];
    final fields = [
      if (age != null) ringText(context, '估算年龄', 'estimated heart age'),
      if (risk != null) ringText(context, '10 年风险', '10-year risk'),
      if (output is String) ringText(context, '一句 AI 解读', 'one AI insight'),
    ];
    return _CardioPanel(
      children: [
        Text(
          ringText(context, '和关心你的人分享', 'Share with someone who cares'),
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 6),
        Text(
          ringText(
            context,
            '持链接的亲友可看${fields.join('、')}，链接 7 天有效。',
            'Anyone with the link can see ${fields.join(', ')} for seven days.',
          ),
        ),
        if (output is String)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(output, style: Theme.of(context).textTheme.bodySmall),
          ),
        if (note.isNotEmpty)
          Padding(padding: const EdgeInsets.only(top: 8), child: Text(note)),
        const SizedBox(height: 8),
        Builder(
          builder: (anchor) => FilledButton.icon(
            key: const Key('cardio-share-report'),
            onPressed: busy ? null : () => onShare(anchor),
            icon: const Icon(Icons.ios_share_rounded),
            label: Text(ringText(context, '分享给亲友', 'Share with loved ones')),
          ),
        ),
        TextButton(
          onPressed: busy ? null : onNote,
          child: Text(
            note.isEmpty
                ? ringText(context, '加一句留言（可选）', 'Add a note (optional)')
                : ringText(context, '修改留言', 'Edit note'),
          ),
        ),
      ],
    );
  }
}
