part of 'cardiovascular_health_page.dart';

Future<T?> _cardioForm<T>(
  BuildContext context, {
  required String title,
  required Widget Function(BuildContext, VoidCallback) content,
  required T? Function() result,
}) => showDialog<T>(
  context: context,
  builder: (context) {
    final form = GlobalKey<FormState>();
    return StatefulBuilder(
      builder: (context, setState) => AlertDialog(
        scrollable: true,
        title: Text(title),
        content: SizedBox(
          width: 420,
          child: Form(
            key: form,
            child: content(context, () => setState(() {})),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(ringText(context, '取消', 'Cancel')),
          ),
          FilledButton(
            onPressed: () {
              if (!form.currentState!.validate()) return;
              final value = result();
              if (value != null) Navigator.pop(context, value);
            },
            child: Text(ringText(context, '保存', 'Save')),
          ),
        ],
      ),
    );
  },
);

Widget _cardioValueField(
  BuildContext context, {
  required String label,
  String? initial,
  required num min,
  required num max,
  required ValueChanged<num> onChanged,
}) => TextFormField(
  initialValue: initial,
  keyboardType: const TextInputType.numberWithOptions(decimal: true),
  decoration: InputDecoration(labelText: label),
  onChanged: (value) => onChanged(num.tryParse(value.trim()) ?? double.nan),
  validator: (value) {
    final number = num.tryParse(value?.trim() ?? '');
    if (number == null || !number.isFinite || number < min || number > max) {
      return ringText(
        context,
        '请输入 $min 至 $max 的数值',
        'Enter a value from $min to $max',
      );
    }
    return null;
  },
);

Future<Map<String, Object?>?> _showCardioBasics(
  BuildContext context,
  Map<String, Object?> info,
) {
  final profile = ringMap(info['profile']);
  final today = ringDate(DateTime.now());
  final first = DateTime(today.year - 130, today.month, today.day);
  var name = '${profile['name'] ?? ''}'.trim();
  if (name.isEmpty) name = '${info['suggestedName'] ?? ''}';
  final initialName = name;
  var birthday = DateTime.tryParse('${profile['birthday'] ?? ''}');
  String? gender = switch (profile['gender']) {
    'MALE' => 'MALE',
    'FEMALE' => 'FEMALE',
    _ => null,
  };
  var weight = profile['weightKg'] as num?;
  var height = profile['heightCm'] as num?;
  return _cardioForm(
    context,
    title: ringText(context, '基本资料', 'My profile'),
    content: (context, redraw) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          ringText(
            context,
            '这份资料与健康大屏共用。',
            'These details are shared with your member dashboard.',
          ),
        ),
        const SizedBox(height: 6),
        TextFormField(
          initialValue: initialName,
          maxLength: 40,
          decoration: InputDecoration(
            labelText: ringText(context, '称呼', 'Preferred name'),
          ),
          onChanged: (value) => name = value.trim(),
          validator: (value) =>
              name.isEmpty ||
                  name.contains('@') ||
                  RegExp(r'^\+?[\d\s-]{7,}$').hasMatch(name)
              ? ringText(context, '请输入称呼', 'Enter a name')
              : null,
        ),
        DropdownButtonFormField<String>(
          initialValue: gender,
          isExpanded: true,
          decoration: InputDecoration(
            labelText: ringText(context, '性别', 'Sex'),
          ),
          items: [
            DropdownMenuItem(
              value: 'MALE',
              child: Text(ringText(context, '男', 'Male')),
            ),
            DropdownMenuItem(
              value: 'FEMALE',
              child: Text(ringText(context, '女', 'Female')),
            ),
          ],
          onChanged: (value) => gender = value,
          validator: (value) => value == null
              ? ringText(context, '请选择', 'Choose an option')
              : null,
        ),
        FormField<DateTime>(
          initialValue: birthday,
          validator: (date) => date == null
              ? ringText(context, '请选择出生日期', 'Choose a date of birth')
              : null,
          builder: (field) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextButton.icon(
                onPressed: () async {
                  final date = await showDatePicker(
                    context: context,
                    initialDate:
                        birthday ??
                        DateTime(today.year - 40, today.month, today.day),
                    firstDate: first,
                    lastDate: today,
                    initialDatePickerMode: DatePickerMode.year,
                  );
                  if (!context.mounted || date == null) return;
                  birthday = date;
                  field.didChange(date);
                },
                icon: const Icon(Icons.cake_outlined),
                label: Text(
                  birthday == null
                      ? ringText(context, '选择出生日期', 'Choose date of birth')
                      : _cardioDate(context, birthday!),
                ),
              ),
              if (field.errorText case final error?)
                Text(
                  error,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
            ],
          ),
        ),
        _cardioValueField(
          context,
          label: ringText(context, '身高（cm）', 'Height (cm)'),
          initial: height?.toString(),
          min: 50,
          max: 250,
          onChanged: (value) => height = value,
        ),
        _cardioValueField(
          context,
          label: ringText(context, '体重（kg）', 'Weight (kg)'),
          initial: weight?.toString(),
          min: .1,
          max: 500,
          onChanged: (value) => weight = value,
        ),
      ],
    ),
    result: () => {
      'expectedRevision': info['revision'],
      'name': name,
      'gender': gender,
      'birthday': ringDateText(birthday!),
      'heightCm': (height! * 100).round() / 100,
      'weightKg': (weight! * 100).round() / 100,
    },
  );
}

Future<Map<String, Object?>?> _showCardioQuestions(
  BuildContext context,
  Map<String, Object?> info,
) {
  const questions = {
    'smoking': ('目前是否吸烟？', 'Do you currently smoke?'),
    'diabetes': ('是否已确诊糖尿病？', 'Have you been diagnosed with diabetes?'),
    'treated': (
      '是否正在服用降压药？',
      'Do you currently take blood pressure medication?',
    ),
    'priorCvd': (
      '是否曾确诊心血管疾病？',
      'Have you ever been diagnosed with cardiovascular disease?',
    ),
  };
  final saved = ringMap(info['answers']);
  final answers = {
    for (final question in questions.keys) question: saved[question] as bool?,
  };
  return _cardioForm(
    context,
    title: ringText(context, '四项风险资料', 'Four risk factors'),
    content: (context, redraw) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final question in questions.entries)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(ringText(context, question.value.$1, question.value.$2)),
                DropdownButtonFormField<String>(
                  key: ValueKey('cardio-question-${question.key}'),
                  initialValue: '${answers[question.key] ?? 'unknown'}',
                  isExpanded: true,
                  items: [
                    DropdownMenuItem(
                      value: 'unknown',
                      child: Text(ringText(context, '不清楚', 'Not sure')),
                    ),
                    DropdownMenuItem(
                      value: 'true',
                      child: Text(ringText(context, '是', 'Yes')),
                    ),
                    DropdownMenuItem(
                      value: 'false',
                      child: Text(ringText(context, '否', 'No')),
                    ),
                  ],
                  onChanged: (value) => answers[question.key] = switch (value) {
                    'true' => true,
                    'false' => false,
                    _ => null,
                  },
                ),
              ],
            ),
          ),
      ],
    ),
    result: () => {'expectedRevision': info['revision'], 'answers': answers},
  );
}

Future<PressureSample?> _showCardioReference(
  BuildContext context,
  List<PressureSample> prior,
) async {
  final selected = prior.isEmpty
      ? -1
      : await showDialog<int>(
          context: context,
          builder: (context) => SimpleDialog(
            title: Text(
              ringText(context, '选择上臂血压计参考值', 'Choose a cuff reading'),
            ),
            children: [
              SimpleDialogOption(
                onPressed: () => Navigator.pop(context, -1),
                child: Text(ringText(context, '录入新读数', 'Enter a new reading')),
              ),
              for (final (index, sample) in prior.indexed)
                SimpleDialogOption(
                  onPressed: () => Navigator.pop(context, index),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text(
                      '${_cardioDate(context, sample.at)} ${TimeOfDay.fromDateTime(sample.at).format(context)}\n${_cardioNumber(context, sample.systolic)} / ${_cardioNumber(context, sample.diastolic)} mmHg',
                    ),
                  ),
                ),
            ],
          ),
        );
  if (!context.mounted || selected == null) return null;
  final existing = selected < 0 ? null : prior[selected];
  final now = DateTime.now();
  var at = existing?.at ?? now;
  var upper = existing?.systolic, lower = existing?.diastolic;
  var confirmed = false;
  return _cardioForm(
    context,
    title: ringText(context, '录入静息血压', 'Resting blood pressure'),
    content: (context, redraw) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          ringText(
            context,
            '保存后同步到健康大屏。',
            'Saved readings sync to your member dashboard.',
          ),
        ),
        if (existing == null) ...[
          _cardioValueField(
            context,
            label: ringText(context, '收缩压（mmHg）', 'Systolic (mmHg)'),
            min: 1,
            max: 400,
            onChanged: (value) => upper = value,
          ),
          _cardioValueField(
            context,
            label: ringText(context, '舒张压（mmHg）', 'Diastolic (mmHg)'),
            min: 1,
            max: 300,
            onChanged: (value) => lower = value,
          ),
        ] else
          Text(
            '${existing.systolic} / ${existing.diastolic} mmHg',
            style: Theme.of(context).textTheme.titleLarge,
          ),
        if (existing == null)
          TextButton.icon(
            onPressed: () async {
              final day = await showDatePicker(
                context: context,
                initialDate: at,
                firstDate: ringAddDays(ringDate(now), -89),
                lastDate: now,
              );
              if (!context.mounted || day == null) return;
              final clock = await showTimePicker(
                context: context,
                initialTime: TimeOfDay.fromDateTime(at),
              );
              if (!context.mounted || clock == null) return;
              at = DateTime(
                day.year,
                day.month,
                day.day,
                clock.hour,
                clock.minute,
              );
              redraw();
            },
            icon: const Icon(Icons.schedule_rounded),
            label: Text(
              '${_cardioDate(context, at)} ${TimeOfDay.fromDateTime(at).format(context)}',
            ),
          )
        else
          Text(
            '${_cardioDate(context, at)} ${TimeOfDay.fromDateTime(at).format(context)}',
          ),
        FormField<bool>(
          initialValue: false,
          validator: (value) {
            if (value != true) {
              return ringText(
                context,
                '请确认测量方式',
                'Confirm how the reading was taken',
              );
            }
            if (at.isAfter(DateTime.now())) {
              return ringText(context, '请核对测量时间', 'Check the reading time');
            }
            if (upper != null && lower != null && upper! <= lower!) {
              return ringText(
                context,
                '收缩压需大于舒张压',
                'Systolic pressure must be above diastolic pressure',
              );
            }
            return null;
          },
          builder: (field) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: field.value ?? false,
                title: Text(
                  ringText(
                    context,
                    '我确认这是静息时的上臂血压计读数',
                    'I took this resting reading with an upper-arm cuff',
                  ),
                ),
                onChanged: (value) {
                  confirmed = value == true;
                  field.didChange(confirmed);
                },
              ),
              if (field.errorText case final error?)
                Text(
                  error,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
            ],
          ),
        ),
      ],
    ),
    result: () => confirmed && upper != null && lower != null
        ? PressureSample(
            at: at,
            systolic: upper!,
            diastolic: lower!,
            source: 'reference',
          )
        : null,
  );
}

Future<CardioSelection?> _showCardioPressure(
  BuildContext context,
  List<CardioPressure> choices,
  CardioPressure? current,
) async {
  final selectedKey = await showDialog<String>(
    context: context,
    builder: (context) => SimpleDialog(
      title: Text(
        ringText(context, '选择评估用的血压', 'Choose a blood pressure reading'),
      ),
      children: [
        SimpleDialogOption(
          onPressed: () => Navigator.pop(context, ''),
          child: Text(
            ringText(context, '自动选择最近记录', 'Use latest eligible reading'),
          ),
        ),
        for (final item in choices)
          SimpleDialogOption(
            onPressed: () => Navigator.pop(context, item.key),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _pressureReading(context, item),
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  Text(
                    '${_pressureSource(context, item)} · ${_cardioDate(context, item.at)} ${TimeOfDay.fromDateTime(item.at).format(context)}',
                  ),
                  if (current?.key == item.key)
                    Text(
                      ringText(context, '当前记录', 'Current reading'),
                      style: Theme.of(context).textTheme.labelMedium,
                    ),
                ],
              ),
            ),
          ),
      ],
    ),
  );
  if (selectedKey == null || !context.mounted) return null;
  if (selectedKey.isEmpty) return defaultCardioSelection;
  final selected = choices.firstWhere((item) => item.key == selectedKey);
  if (selected.watch) {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          ringText(context, '核对手表袖带读数', 'Confirm watch cuff reading'),
        ),
        content: Text(
          '${_pressureReading(context, selected)}\n${_cardioDate(context, selected.at)} ${TimeOfDay.fromDateTime(selected.at).format(context)}\n\n${ringText(context, '这组读数是在静息时用手表袖带测量的吗？', 'Were these readings taken at rest using your watch cuff?')}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(ringText(context, '返回', 'Go back')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(
              ringText(context, '确认静息测量', 'Confirm resting measurement'),
            ),
          ),
        ],
        scrollable: true,
      ),
    );
    if (confirmed != true) return null;
  }
  return (key: selected.key, restingConfirmed: selected.watch);
}

Future<String?> _editCardioNote(BuildContext context, String original) {
  var note = original;
  return _cardioForm(
    context,
    title: ringText(context, '写给亲友的话', 'A note for your loved ones'),
    content: (context, redraw) => TextFormField(
      initialValue: original,
      maxLength: 140,
      maxLines: 2,
      decoration: InputDecoration(
        hintText: ringText(
          context,
          '一起留意每天的小变化',
          'Let’s notice the little changes together',
        ),
      ),
      onChanged: (value) => note = value.trim(),
      validator: (value) =>
          note.length > 140 || RegExp(r'[\x00-\x1f\x7f]').hasMatch(note)
          ? ringText(
              context,
              '请填写一行、最多 140 字',
              'Use one line, up to 140 characters',
            )
          : null,
    ),
    result: () => note,
  );
}

Future<bool?> _requestCardioPermission(
  BuildContext context,
  PublishedHealthAiNotice notice,
) => showModalBottomSheet<bool>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  builder: (sheet) => SafeArea(
    top: false,
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(22, 0, 22, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            ringText(sheet, '健康数据授权', 'Health data permission'),
            style: Theme.of(sheet).textTheme.titleLarge,
          ),
          const SizedBox(height: 10),
          Text(
            ringText(
              sheet,
              '允许将健康摘要和评估资料（含病史、用药情况）发送至阿里千问，用于你主动发起的分析。可随时撤回。',
              'Allow Alibaba Qwen to receive health summaries and assessment details, including medical history and medication use, for analyses you request. You can withdraw permission at any time.',
            ),
          ),
          HealthAiNoticeDetails(notice: notice),
          const SizedBox(height: 12),
          FilledButton(
            key: const Key('cardio-first-use-grant'),
            onPressed: () => Navigator.pop(sheet, true),
            child: _analysisActionLabel(
              sheet,
              ringText(sheet, '同意并分析', 'Allow and analyze'),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.pop(sheet, false),
            child: Text(ringText(sheet, '取消', 'Cancel')),
          ),
        ],
      ),
    ),
  ),
);
