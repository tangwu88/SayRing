part of 'cardiovascular_health_page.dart';

class _CardioPanel extends StatelessWidget {
  const _CardioPanel({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.white,
    shape: RoundedRectangleBorder(
      side: const BorderSide(color: SaydianColors.line),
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

class _CardioHeading extends StatelessWidget {
  const _CardioHeading(this.icon, this.title);

  final IconData icon;
  final String title;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Icon(icon, size: 21, color: SaydianColors.techBlue),
      const SizedBox(width: 9),
      Expanded(
        child: Text(title, style: Theme.of(context).textTheme.titleMedium),
      ),
    ],
  );
}

class _CardioRiskPanel extends StatelessWidget {
  const _CardioRiskPanel({
    required this.view,
    required this.automaticPressure,
    required this.busy,
    required this.onBasics,
    required this.onQuestions,
    required this.onYoungEligibility,
    required this.onReference,
    required this.onPressure,
  });

  final CardioView view;
  final bool busy, automaticPressure;
  final VoidCallback onBasics, onQuestions, onReference, onPressure;
  final VoidCallback onYoungEligibility;

  @override
  Widget build(BuildContext context) {
    final risk = view.risk;
    return _CardioPanel(
      children: [
        if (risk.ready)
          _CardioRiskResults(risk: risk)
        else
          ..._pendingAssessment(context, risk),
        const SizedBox(height: 14),
        const Divider(height: 1),
        const SizedBox(height: 4),
        _CardioAssessmentActions(
          showModelAction: risk.ready,
          longTerm: risk.longTerm,
          onDetails: busy ? null : () => _showDetails(context),
        ),
      ],
    );
  }

  Future<void> _showDetails(BuildContext context) async {
    final action = await showModalBottomSheet<VoidCallback>(
      context: context,
      useSafeArea: true,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheet) => ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(sheet).height * .75,
        ),
        child: SafeArea(
          top: false,
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            children: [
              Text(
                ringText(sheet, '评估资料', 'Assessment details'),
                style: Theme.of(sheet).textTheme.titleLarge,
              ),
              if (view.risk.pressure case final pressure?) ...[
                const SizedBox(height: 12),
                Text(
                  _pressureReading(sheet, pressure),
                  style: Theme.of(sheet).textTheme.titleMedium,
                ),
                Text(
                  '${_pressureSource(sheet, pressure)} · ${_cardioDate(sheet, pressure.at)} ${TimeOfDay.fromDateTime(pressure.at).format(sheet)}',
                ),
                if (pressure.count > 1)
                  Text(
                    ringText(
                      sheet,
                      '${pressure.count} 次同源读数均值',
                      'Average of ${pressure.count} readings from one source',
                    ),
                  ),
                const SizedBox(height: 12),
              ],
              if (view.pressures.isNotEmpty)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    automaticPressure
                        ? ringText(sheet, '选择评估用血压', 'Choose a reading')
                        : ringText(sheet, '更换血压记录', 'Change reading'),
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => Navigator.pop(sheet, onPressure),
                ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  ringText(sheet, '录入静息血压', 'Add resting blood pressure'),
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => Navigator.pop(sheet, onReference),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(ringText(sheet, '编辑基本资料', 'Edit profile')),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => Navigator.pop(sheet, onBasics),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(ringText(sheet, '编辑风险资料', 'Edit risk factors')),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => Navigator.pop(sheet, onQuestions),
              ),
              if (view.risk.longTerm)
                ListTile(
                  title: Text(
                    ringText(sheet, '长期风险适用条件', 'Long-term risk eligibility'),
                  ),
                  onTap: () => Navigator.pop(sheet, onYoungEligibility),
                ),
            ],
          ),
        ),
      ),
    );
    if (context.mounted) action?.call();
  }

  List<Widget> _pendingAssessment(BuildContext context, CardioRisk risk) {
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
            (issues.contains('priorCvd') ||
                issues.contains('cancer_history')) &&
            risk.actualAge != null);
    final (caption, label, action) = switch (issues) {
      _ when unsupported => (
        ringText(
          context,
          '当前资料不适用此模型',
          'This model does not apply to your profile',
        ),
        null,
        null,
      ),
      _ when missing.isNotEmpty => (
        ringText(
          context,
          '缺少${missing.join('、')}',
          'Missing ${missing.join(', ')}',
        ),
        ringText(context, '完善基本资料', 'Complete my profile'),
        onBasics,
      ),
      _ when issues.contains('cancer_history') => (
        ringText(
          context,
          '20～29岁使用30年长期风险模型，请补充本次评估适用条件。',
          'Ages 20–29 use a 30-year model. Please confirm eligibility for this assessment.',
        ),
        ringText(context, '确认适用条件', 'Confirm eligibility'),
        onYoungEligibility,
      ),
      _
          when issues.any(
            {'smoking', 'diabetes', 'treated', 'priorCvd'}.contains,
          ) =>
        (
          null,
          ringText(context, '填写风险问卷', 'Answer risk questions'),
          onQuestions,
        ),
      _ when issues.contains('resting_confirmation') => (
        null,
        ringText(context, '核对静息读数', 'Confirm resting reading'),
        onPressure,
      ),
      _ => (
        null,
        ringText(context, '录入静息血压', 'Add resting blood pressure'),
        onReference,
      ),
    };
    return [
      _CardioHeading(
        Icons.monitor_heart_outlined,
        ringText(context, '心血管评估', 'Cardiovascular assessment'),
      ),
      if (caption != null) ...[const SizedBox(height: 7), Text(caption)],
      if (label != null) ...[
        const SizedBox(height: 10),
        FilledButton(onPressed: busy ? null : action, child: Text(label)),
      ],
    ];
  }
}

class _CardioAssessmentActions extends StatefulWidget {
  const _CardioAssessmentActions({
    required this.showModelAction,
    required this.onDetails,
    this.longTerm = false,
  });

  final bool showModelAction;
  final bool longTerm;
  final VoidCallback? onDetails;

  @override
  State<_CardioAssessmentActions> createState() =>
      _CardioAssessmentActionsState();
}

class _CardioAssessmentActionsState extends State<_CardioAssessmentActions> {
  bool _showBasis = false;

  @override
  Widget build(BuildContext context) {
    final expanded = widget.showModelAction && _showBasis;
    final basisStyle = Theme.of(
      context,
    ).textTheme.bodySmall?.copyWith(fontSize: 13, color: SaydianColors.muted);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (widget.showModelAction)
              Semantics(
                expanded: expanded,
                child: TextButton.icon(
                  key: const Key('cardio-model-disclosure'),
                  icon: Icon(
                    expanded
                        ? Icons.keyboard_arrow_up_rounded
                        : Icons.keyboard_arrow_down_rounded,
                    size: 19,
                  ),
                  onPressed: () => setState(() => _showBasis = !_showBasis),
                  label: Text(ringText(context, '评估依据', 'Assessment basis')),
                ),
              ),
            TextButton.icon(
              key: const Key('cardio-assessment-inputs'),
              icon: const Icon(Icons.tune_rounded, size: 18),
              onPressed: widget.onDetails,
              label: Text(ringText(context, '评估资料', 'Assessment details')),
            ),
          ],
        ),
        if (expanded) ...[
          TextButton(
            key: const Key('cardio-model-source'),
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 10),
            ),
            onPressed: () => launchUrl(
              Uri.parse(
                widget.longTerm
                    ? 'https://www.framinghamheartstudy.org/fhs-for-researchers/fhs-risk-functions/cardiovascular-disease-30-year-risk/'
                    : _cardioSource,
              ),
              mode: LaunchMode.externalApplication,
            ),
            child: Text(
              ringText(
                context,
                widget.longTerm
                    ? '根据美国 Framingham 30年长期风险模型计算，AI 模型解读趋势'
                    : '根据美国 Framingham 模型计算，AI 模型解读趋势',
                widget.longTerm
                    ? 'U.S. Framingham 30-year risk model, AI model for trends'
                    : 'U.S. Framingham model for risk, AI model for trends',
              ),
              style: basisStyle,
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
            child: Text(
              ringText(
                context,
                '为使评估更具参考价值，请连续配戴一周以上',
                'For a more informative assessment, wear your device consistently for at least one week.',
              ),
              style: basisStyle,
            ),
          ),
        ],
      ],
    );
  }
}

class _CardioRiskResults extends StatelessWidget {
  const _CardioRiskResults({required this.risk});

  final CardioRisk risk;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    if (risk.longTerm) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _CardioHeading(
            Icons.monitor_heart_outlined,
            ringText(context, '30年长期风险评估', '30-year risk assessment'),
          ),
          const SizedBox(height: 12),
          Text(
            ringText(
              context,
              '未来30年首次心血管事件风险',
              '30-year risk of a first cardiovascular event',
            ),
            style: text.titleSmall,
          ),
          const SizedBox(height: 6),
          Text(
            cardioRiskPercent(
              risk.riskPercent!,
              NumberFormat(
                '0.00',
                Localizations.localeOf(context).toLanguageTag(),
              ).format,
            ),
            key: const Key('cardio-risk-percent'),
            style: text.displaySmall?.copyWith(
              color: SaydianColors.techBlue,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            ringText(
              context,
              '此结果为长期风险估算，不用于估算心血管年龄。',
              'This is a long-term risk estimate; it does not estimate heart age.',
            ),
          ),
        ],
      );
    }
    final numberStyle = text.displayLarge?.copyWith(
      color: SaydianColors.techBlue,
      fontSize: 38,
      height: 1.12,
      fontWeight: FontWeight.w800,
      letterSpacing: -.7,
    );
    final ageTitle = Text(
      ringText(context, '估算心血管年龄', 'Estimated heart age'),
      style: text.titleSmall,
    );
    final riskTitle = Text(
      ringText(context, '10 年首次心血管事件风险', '10-year first-event risk'),
      semanticsLabel: ringText(
        context,
        '未来 10 年首次心血管事件风险',
        '10-year risk of a first cardiovascular event',
      ),
      style: text.titleSmall,
    );
    final ageValue = FittedBox(
      fit: BoxFit.scaleDown,
      alignment: AlignmentDirectional.centerStart,
      child: Text(
        _cardioAge(context, risk.age!),
        key: const Key('cardio-heart-age'),
        maxLines: 1,
        style: numberStyle,
      ),
    );
    final accuracy = NumberFormat(
      '0.00',
      Localizations.localeOf(context).toLanguageTag(),
    );
    final riskValue = FittedBox(
      fit: BoxFit.scaleDown,
      alignment: AlignmentDirectional.centerStart,
      child: Text(
        cardioRiskPercent(risk.riskPercent!, accuracy.format),
        key: const Key('cardio-risk-percent'),
        maxLines: 1,
        style: numberStyle?.copyWith(color: _cardioInk),
      ),
    );
    final ageChart = risk.actualAge != null
        ? _CardioAgeRuler(risk: risk)
        : const SizedBox.shrink();
    final riskChart = ExcludeSemantics(
      child: CustomPaint(
        key: const Key('cardio-hundred-dots'),
        size: const Size.square(69),
        painter: _HundredDots(risk.riskPercent!.toDouble()),
      ),
    );
    return LayoutBuilder(
      builder: (context, limits) {
        if (limits.maxWidth < 280 ||
            MediaQuery.textScalerOf(context).scale(1) > 1.2) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ageTitle,
              const SizedBox(height: 5),
              ageValue,
              ageChart,
              const SizedBox(height: 13),
              const Divider(height: 1),
              const SizedBox(height: 13),
              riskTitle,
              const SizedBox(height: 6),
              Wrap(
                spacing: 16,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [riskValue, riskChart],
              ),
            ],
          );
        }
        return Table(
          columnWidths: const {1: FixedColumnWidth(18)},
          children: [
            TableRow(children: [ageTitle, const SizedBox(), riskTitle]),
            TableRow(
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: ageValue,
                ),
                const SizedBox(),
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: riskValue,
                ),
              ],
            ),
            TableRow(
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: ageChart,
                ),
                const SizedBox(),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: riskChart,
                  ),
                ),
              ],
            ),
          ],
        );
      },
    );
  }
}

class _CardioAgeRuler extends StatelessWidget {
  const _CardioAgeRuler({required this.risk});
  final CardioRisk risk;
  static const _actualInk = SaydianColors.muted;

  @override
  Widget build(BuildContext context) {
    final age = switch (risk.age) {
      final num value => value,
      '<30' => 30,
      _ => 74,
    };
    final actual = risk.actualAge!;
    double position(num value) => (value.clamp(30, 74) - 30) / 44;
    return Column(
      key: const Key('cardio-age-ruler'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ExcludeSemantics(
          child: SizedBox(
            height: 27,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Container(
                  height: 8,
                  decoration: BoxDecoration(
                    color: SaydianColors.techBlueSoft,
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                Align(
                  alignment: Alignment(position(actual) * 2 - 1, 0),
                  child: const SizedBox.square(
                    dimension: 22,
                    child: Center(
                      child: Icon(Icons.circle, color: _actualInk, size: 11),
                    ),
                  ),
                ),
                Align(
                  alignment: Alignment(position(age) * 2 - 1, 0),
                  child: const SizedBox.square(
                    dimension: 22,
                    child: Center(
                      child: Icon(
                        Icons.circle_outlined,
                        color: SaydianColors.techBlue,
                        size: 22,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 5),
        Row(
          children: [
            const Icon(Icons.circle, color: _actualInk, size: 9),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                ringText(
                  context,
                  '实际 ${_cardioAge(context, actual)}',
                  'Actual ${_cardioAge(context, actual)}',
                ),
              ),
            ),
          ],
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
    final radius = math.min(dx, dy) * .32;
    for (var row = 0; row < 10; row++) {
      for (var col = 0; col < 10; col++) {
        final portion = (value - 10 * row - col).clamp(0.0, 1.0);
        final center = Offset(dx * (col + .5), dy * (row + .5));
        canvas.drawCircle(
          center,
          radius,
          paint..color = const Color(0xffead6de),
        );
        if (portion == 1) {
          canvas.drawCircle(center, radius, paint..color = _cardioInk);
        } else if (portion > 0) {
          canvas.drawArc(
            Rect.fromCircle(center: center, radius: radius),
            -math.pi / 2,
            math.pi * 2 * portion,
            true,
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
      'Systolic',
    ),
    'BLOOD_PRESSURE' when series.key.contains('diastolic') => ringText(
      context,
      '舒张压',
      'Diastolic',
    ),
    'HEART_RATE' => ringText(context, '心率', 'Heart rate'),
    'SLEEP' => ringText(context, '睡眠', 'Sleep'),
    'STEPS' => ringText(context, '步数', 'Steps'),
    'BLOOD_OXYGEN' => ringText(context, '血氧', 'Blood oxygen'),
    'HRV' => 'HRV',
    _ => null,
  };
  return name == null
      ? null
      : series.reference
      ? '$name · ${ringText(context, '参考', 'Reference')}'
      : name;
}

class _CardioTrendsPanel extends StatelessWidget {
  const _CardioTrendsPanel({
    required this.view,
    required this.days,
    required this.busy,
    required this.onDay,
  });

  final CardioView view;
  final int days;
  final bool busy;
  final ValueChanged<int> onDay;

  @override
  Widget build(BuildContext context) {
    final dates = view.dates;
    final charts = [
      for (final series in view.trends)
        if (dates.any(series.points.containsKey))
          if (_cardioTrendName(context, series) case final name?)
            _CardioTrendRow(name: name, series: series, dates: dates),
    ];
    return _CardioPanel(
      children: [
        _CardioHeading(
          Icons.show_chart_rounded,
          ringText(context, '健康趋势', 'Health trends'),
        ),
        const SizedBox(height: 8),
        SegmentedButton<int>(
          expandedInsets: EdgeInsets.zero,
          showSelectedIcon: false,
          selected: {days},
          style: SegmentedButton.styleFrom(
            foregroundColor: SaydianColors.ink,
            selectedForegroundColor: SaydianColors.techBlue,
            selectedBackgroundColor: SaydianColors.techBlueSoft,
            side: const BorderSide(color: SaydianColors.line),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
          ),
          onSelectionChanged: busy
              ? null
              : (selection) {
                  if (selection.single != days) onDay(selection.single);
                },
          segments: [
            for (final period in [7, 30, 90])
              ButtonSegment(
                value: period,
                label: Text(
                  ringText(context, '$period 天', '$period days'),
                  key: ValueKey('cardio-days-$period'),
                  textAlign: TextAlign.center,
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        if (charts.isEmpty)
          Text(ringText(context, '暂无趋势记录', 'No trend records'))
        else
          for (var index = 0; index < charts.length; index++) ...[
            if (index > 0) const Divider(height: 1),
            charts[index],
          ],
      ],
    );
  }
}

class _CardioTrendRow extends StatelessWidget {
  const _CardioTrendRow({
    required this.name,
    required this.series,
    required this.dates,
  });

  final String name;
  final CardioTrend series;
  final List<String> dates;

  @override
  Widget build(BuildContext context) {
    final values = [for (final date in dates) series.points[date]?.toDouble()];
    final latest = values.lastIndexWhere((value) => value != null);
    final value = values[latest]!;
    final date = DateTime.tryParse(dates[latest]);
    final unit = series.unit == 'steps'
        ? ringText(context, '步', 'steps')
        : series.unit;
    final (icon, color) = switch (series.metric) {
      'BLOOD_PRESSURE' => (Icons.monitor_heart_outlined, _cardioInk),
      'HEART_RATE' => (Icons.favorite_border_rounded, _cardioInk),
      'SLEEP' => (Icons.bedtime_outlined, SaydianColors.techViolet),
      'STEPS' => (Icons.directions_walk_rounded, SaydianColors.techBlue),
      'BLOOD_OXYGEN' => (Icons.water_drop_outlined, SaydianColors.techCyanDark),
      _ => (Icons.show_chart_rounded, SaydianColors.techBlue),
    };
    final reading = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 3),
          child: Icon(icon, size: 18, color: color),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(name),
              Text(
                '${_cardioNumber(context, value)}${unit == '%' ? '' : ' '}$unit'
                    .trim(),
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ],
          ),
        ),
      ],
    );
    final chart = ExcludeSemantics(
      child: SizedBox(
        height: 34,
        child: CustomPaint(painter: _CardioSparkline(values, color)),
      ),
    );
    final content = Padding(
      key: ValueKey('cardio-trend-${series.key}'),
      padding: const EdgeInsets.symmetric(vertical: 9),
      child: LayoutBuilder(
        builder: (context, limits) {
          if (limits.maxWidth < 248 ||
              MediaQuery.textScalerOf(context).scale(1) >= 1.5) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [reading, const SizedBox(height: 6), chart],
            );
          }
          return Row(
            children: [
              Expanded(child: reading),
              const SizedBox(width: 12),
              SizedBox(width: limits.maxWidth * .37, child: chart),
            ],
          );
        },
      ),
    );
    if (date == null) return content;
    return Tooltip(message: _cardioDate(context, date), child: content);
  }
}

class _CardioSparkline extends CustomPainter {
  _CardioSparkline(this.values, this.color);

  final List<double?> values;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final low = values.nonNulls.reduce(math.min),
        high = values.nonNulls.reduce(math.max);
    canvas.drawLine(
      Offset(0, size.height - 1),
      Offset(size.width, size.height - 1),
      Paint()..color = color.withValues(alpha: .18),
    );
    final ink = Paint()
      ..color = color
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    final latest = values.lastIndexWhere((value) => value != null);
    Offset? previous;
    for (var i = 0; i < values.length; i++) {
      final value = values[i];
      if (value == null) {
        previous = null;
        continue;
      }
      final fraction = high == low ? .5 : (value - low) / (high - low);
      final point = Offset(
        4 +
            (size.width - 8) *
                (values.length == 1 ? .5 : i / (values.length - 1)),
        size.height - 4 - (size.height - 8) * fraction,
      );
      if (previous != null) canvas.drawLine(previous, point, ink);
      canvas.drawCircle(point, i == latest ? 3.25 : 1.6, ink);
      previous = point;
    }
  }

  @override
  bool shouldRepaint(_CardioSparkline oldDelegate) =>
      oldDelegate.color != color || oldDelegate.values != values;
}

class _CardioAiPanel extends StatelessWidget {
  const _CardioAiPanel({
    required this.view,
    required this.busy,
    required this.notice,
    required this.readingNotice,
    required this.pollPaused,
    required this.onRefresh,
    required this.onGenerate,
    required this.onWithdraw,
  });

  final CardioView view;
  final PublishedHealthAiNotice? notice;
  final bool busy, readingNotice, pollPaused;
  final VoidCallback onRefresh, onGenerate, onWithdraw;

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
    final ready = report?.ready == true;
    final running = !view.stale && report?.running == true;
    final blocks = view.blocks;
    final firstUse = view.canGenerateAfterPermission;
    final disclosure = firstUse ? notice : null;
    final canWithdraw =
        !blocks.contains('consent') && (!blocks.contains('service') || ready);
    final unavailable = [
      if (firstUse && notice == null && !readingNotice)
        ringText(
          context,
          '数据使用说明暂不可用，请刷新后重试',
          'The data use notice is unavailable. Refresh to try again.',
        ),
      if (blocks.contains('credits'))
        ringText(context, '可用分析次数为 0', 'No analysis credits left'),
      if (blocks.contains('data'))
        ringText(
          context,
          '需 3 天记录或完成风险评估',
          'Add 3 days of records or complete the assessment',
        ),
      if (blocks.contains('service'))
        ringText(context, '在线分析服务暂不可用', 'Online analysis unavailable'),
    ];
    final details = [
      for (final row in ringRows(body['insights']))
        if (row['text'] case final String insight
            when insight != summary && insight != step)
          insight,
      ...(body['limitations'] as List? ?? const []).whereType<String>(),
    ];
    return _CardioPanel(
      children: [
        Row(
          children: [
            Expanded(
              child: _CardioHeading(
                Icons.auto_awesome_outlined,
                ringText(context, 'AI 分析', 'AI analysis'),
              ),
            ),
            if (canWithdraw)
              PopupMenuButton<void>(
                tooltip: ringText(context, '分析选项', 'Analysis options'),
                icon: const Icon(Icons.more_horiz_rounded),
                enabled: !busy,
                itemBuilder: (context) => [
                  PopupMenuItem(
                    onTap: onWithdraw,
                    child: Text(
                      ringText(
                        context,
                        '撤回分析授权',
                        'Withdraw analysis permission',
                      ),
                    ),
                  ),
                ],
              ),
          ],
        ),
        if (ready && summary is String) ...[
          if (view.stale)
            Text(
              ringText(
                context,
                '上次分析 · ${_cardioDate(context, report!.on)}',
                'Previous analysis · ${_cardioDate(context, report.on)}',
              ),
              style: Theme.of(context).textTheme.titleSmall,
            ),
          const SizedBox(height: 5),
          Text(summary),
          if (step is String) ...[const SizedBox(height: 5), Text(step)],
        ],
        if (running) ...[
          const SizedBox(height: 10),
          if (pollPaused)
            OutlinedButton.icon(
              onPressed: busy ? null : onRefresh,
              icon: const Icon(Icons.refresh_rounded),
              label: Text(ringText(context, '查看分析进度', 'Check analysis status')),
            )
          else
            LinearProgressIndicator(
              semanticsLabel: ringText(context, '分析中', 'Analyzing'),
            ),
        ] else ...[
          if (report?.failed == true && !view.stale)
            Text(
              ringText(
                context,
                '分析失败，次数已退回',
                'Analysis failed. Credit returned.',
              ),
            ),
          if ((view.canGenerate || disclosure != null) &&
              (!ready || view.stale)) ...[
            const SizedBox(height: 8),
            if (disclosure != null) ...[
              Text(
                ringText(
                  context,
                  '通义千问（Qwen）将收到同期健康摘要及本次风险评估所用的相关因素，如年龄、BMI、吸烟、糖尿病和降压药使用情况。',
                  'Qwen receives health trends and the relevant factors in your assessment, such as age, BMI, smoking, diabetes, and blood pressure medication use.',
                ),
                style: Theme.of(context).textTheme.bodySmall,
              ),
              HealthAiNoticeDetails(notice: disclosure),
            ],
            FilledButton.tonalIcon(
              onPressed: busy ? null : onGenerate,
              icon: const Icon(Icons.auto_awesome_rounded),
              label: Text(
                disclosure == null
                    ? ringText(context, '生成分析 · 1 次', 'Generate · 1 credit')
                    : ringText(
                        context,
                        '同意并生成 · 1 次',
                        'Agree and generate · 1 credit',
                      ),
              ),
            ),
            Text(
              ringText(
                context,
                '剩余 ${view.credits} 次',
                '${view.credits} credits left',
              ),
            ),
          ] else if (firstUse && readingNotice)
            const LinearProgressIndicator()
          else if (!ready || view.stale)
            if (unavailable.isEmpty)
              Text(ringText(context, '暂无分析', 'No analysis yet'))
            else
              for (final reason in unavailable) Text(reason),
        ],
        if (ready && details.isNotEmpty)
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            title: Text(ringText(context, '分析详情', 'Analysis details')),
            expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final detail in details)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(detail),
                ),
            ],
          ),
      ],
    );
  }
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
    final insight = ringMap(card['insight']).values.whereType<String>();
    final fields = [
      if (card['age'] != null) ringText(context, '估算年龄', 'Estimated heart age'),
      if (card['risk10yPercent'] != null)
        ringText(context, '10 年风险', '10-year risk'),
      if (card['risk30yPercent'] != null)
        ringText(context, '30 年长期风险', '30-year risk'),
      if (insight.any((text) => text.trim().isNotEmpty))
        ringText(context, 'AI 解读', 'AI insight'),
    ];
    final canShare = fields.isNotEmpty;
    final detail = canShare
        ? ringText(
            context,
            '${fields.join('、')} · 持链接可见 7 天',
            '${fields.join(', ')} · Anyone with the link can view for 7 days',
          )
        : view.risk.ready || (!view.stale && view.report?.ready == true)
        ? ringText(
            context,
            '这份报告暂时无法分享',
            'Sharing is currently unavailable for this report.',
          )
        : ringText(
            context,
            '有评估结果或 AI 解读后即可分享',
            'You can share once an estimate or AI insight is ready.',
          );
    return Material(
      color: Theme.of(context).colorScheme.surface,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Builder(
                      builder: (anchor) => FilledButton.icon(
                        key: const Key('cardio-share-report'),
                        onPressed: busy || !canShare
                            ? null
                            : () => onShare(anchor),
                        icon: const Icon(Icons.ios_share_rounded),
                        label: Text(ringText(context, '分享给亲友', 'Share report')),
                      ),
                    ),
                  ),
                  if (canShare) ...[
                    const SizedBox(width: 8),
                    IconButton(
                      tooltip: note.isEmpty
                          ? ringText(context, '加留言', 'Add a note')
                          : ringText(context, '修改留言', 'Edit note'),
                      onPressed: busy ? null : onNote,
                      icon: Icon(
                        note.isEmpty
                            ? Icons.edit_note_outlined
                            : Icons.edit_note_rounded,
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 4),
              Text(
                detail,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
