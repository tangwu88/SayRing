import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:uuid/uuid.dart';

import '../domain/cardiovascular_health.dart';
import '../domain/models.dart';
import '../domain/ring_experience.dart';
import '../services/api_client.dart';
import '../services/app_controller.dart';
import '../services/health_analysis.dart';
import 'app_theme.dart';
import 'cardiovascular_trends_page.dart';
import 'global_code_login_page.dart';
import 'health_ai_notice.dart';
import 'ring_share_page.dart';

part 'cardiovascular_health_panels.dart';
part 'cardiovascular_health_forms.dart';

const _cardioInk = Color(0xff713c50);
const _cardioTint = Color(0xfff9edf0);
const _cardioSource =
    'https://www.framinghamheartstudy.org/fhs-for-researchers/fhs-risk-functions/cardiovascular-disease-10-year-risk/';

String cardiovascularTitle(BuildContext context) =>
    ringText(context, '心血管健康', 'Cardiovascular health');

String _cardioNumber(BuildContext context, num value) => NumberFormat(
  '0.##',
  Localizations.localeOf(context).toLanguageTag(),
).format(value);

String _cardioDate(BuildContext context, DateTime date) =>
    MaterialLocalizations.of(context).formatMediumDate(date);

String _cardioAge(BuildContext context, Object age) =>
    '${age is num ? _cardioNumber(context, age) : age}${ringText(context, ' 岁', ' years')}';

Future<int> _localCardioHeartDays(AppController controller) async {
  final today = ringDate(DateTime.now());
  final start = ringAddDays(today, -6);
  final records = await controller.loadCardioContext(
    HealthMetric.heartRate,
    start,
    today,
  );
  return records
      .map((record) => ringDate(HealthAnalysisService.displayTime(record)))
      .where((day) => !day.isBefore(start) && !day.isAfter(today))
      .toSet()
      .length;
}

typedef _CardioHomeData = ({
  CardioView? view,
  CardioSelection selection,
  int localDays,
});

Future<_CardioHomeData> _loadCardioHome(AppController controller) async {
  var selection = defaultCardioSelection;
  CardioView? view;
  if (controller.canLoadCardiovascularHealth) {
    try {
      selection = await controller.readCardioSelection();
      view = await controller.loadCardiovascularHealth(7, selection);
      if (view.risk.issues.contains('pressure_unavailable')) {
        selection = defaultCardioSelection;
        view = await controller.loadCardiovascularHealth(7, selection);
      }
    } catch (_) {
      // The entry stays usable with locally stored history during an outage.
    }
  }
  int localDays = 0;
  if (view == null || !view.risk.ready) {
    try {
      localDays = await _localCardioHeartDays(controller);
    } catch (_) {}
  }
  return (view: view, selection: selection, localDays: localDays);
}

class CardiovascularHomeCard extends StatefulWidget {
  const CardiovascularHomeCard({required this.controller, super.key});
  final AppController controller;

  @override
  State<CardiovascularHomeCard> createState() => _CardiovascularHomeCardState();
}

class _CardiovascularHomeCardState extends State<CardiovascularHomeCard>
    with WidgetsBindingObserver {
  late Future<_CardioHomeData> _data = _loadCardioHome(widget.controller);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      setState(() => _data = _loadCardioHome(widget.controller));
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<_CardioHomeData>(
    future: _data,
    builder: (context, snapshot) {
      final data = snapshot.data;
      final risk = data?.view?.risk;
      final cloudDays =
          data?.view?.trends
              .where((series) => series.metric == 'HEART_RATE')
              .expand((series) => series.points.keys)
              .toSet()
              .length ??
          0;
      final days = math.max(cloudDays, data?.localDays ?? 0);
      final caption = risk?.ready == true
          ? ringText(
              context,
              '${risk!.longTerm ? '30年长期风险' : '估算心血管年龄'} · ${_cardioDate(context, risk.on)}',
              '${risk.longTerm ? '30-year risk' : 'Estimated heart age'} · ${_cardioDate(context, risk.on)}',
            )
          : days > 0
          ? ringText(
              context,
              '近 7 天有 $days 天心率记录',
              'Heart rate recorded on $days of the last 7 days',
            )
          : ringText(context, '了解我的心血管健康', 'Explore my heart health');
      return Material(
        key: const Key('home-cardiovascular-health-entry'),
        color: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: SaydianColors.line),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () async {
            await openCardiovascularHealth(
              context,
              widget.controller,
              seed: data?.view,
              selection: data?.selection,
            );
            if (mounted) {
              setState(() => _data = _loadCardioHome(widget.controller));
            }
          },
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: _cardioTint,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.monitor_heart_outlined,
                    color: _cardioInk,
                    size: 21,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        cardiovascularTitle(context),
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      if (risk?.ready == true)
                        Text(
                          risk!.longTerm
                              ? cardioRiskPercent(
                                  risk.riskPercent!,
                                  (value) => _cardioNumber(context, value),
                                )
                              : _cardioAge(context, risk.age!),
                          style: Theme.of(context).textTheme.titleLarge
                              ?.copyWith(
                                color: _cardioInk,
                                fontWeight: FontWeight.w800,
                              ),
                        ),
                      Text(
                        caption,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right_rounded),
              ],
            ),
          ),
        ),
      );
    },
  );
}

Future<void> openCardiovascularHealth(
  BuildContext context,
  AppController controller, {
  CardioView? seed,
  CardioSelection? selection,
}) {
  final owner = controller.ringExperienceOwner;
  return Navigator.of(context).push(
    MaterialPageRoute<void>(
      settings: const RouteSettings(name: 'cardiovascular-health'),
      builder: (_) => CardiovascularHealthPage(
        controller: controller,
        seed: seed,
        selection: selection,
        seedOwner: owner,
      ),
    ),
  );
}

class CardiovascularHealthPage extends StatelessWidget {
  const CardiovascularHealthPage({
    required this.controller,
    this.seed,
    this.selection,
    this.seedOwner,
    super.key,
  });
  final AppController controller;
  final CardioView? seed;
  final CardioSelection? selection;
  final String? seedOwner;

  @override
  Widget build(BuildContext context) {
    final title = cardiovascularTitle(context);
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) => Scaffold(
        appBar: AppBar(
          title: Text(title),
          toolbarHeight: MediaQuery.textScalerOf(context).scale(1) >= 1.6
              ? 100
              : kToolbarHeight,
        ),
        body: _CardioBody(
          key: ValueKey((
            controller.ringExperienceOwner,
            controller.canLoadCardiovascularHealth,
          )),
          controller: controller,
          seed: seedOwner == controller.ringExperienceOwner ? seed : null,
          selection: seedOwner == controller.ringExperienceOwner
              ? selection
              : null,
        ),
      ),
    );
  }
}

class _CardioBody extends StatefulWidget {
  const _CardioBody({
    required this.controller,
    this.seed,
    this.selection,
    super.key,
  });
  final AppController controller;
  final CardioView? seed;
  final CardioSelection? selection;

  @override
  State<_CardioBody> createState() => _CardioBodyState();
}

class _CardioBodyState extends State<_CardioBody> with WidgetsBindingObserver {
  AppController get _controller => widget.controller;
  late final String _owner;
  late CardioView? _view = widget.seed;
  late CardioSelection _selection = widget.selection ?? defaultCardioSelection;
  int _days = 7, _request = 0, _pollAttempts = 0;
  bool _loading = true, _busy = false, _sharing = false, _offline = false;
  bool _pollPaused = false, _profileIncomplete = false;
  bool _readingAnalysisNotice = false;
  PublishedHealthAiNotice? _analysisNotice;
  Timer? _timer;
  String? _jobDigest, _jobKey, _shareToken;
  (String, int, CardioSelection, String?, String)? _shareRetryKey;
  String _note = '';
  bool? _cancerHistory;
  bool get _active => mounted && _owner == _controller.ringExperienceOwner;

  @override
  void initState() {
    super.initState();
    _owner = _controller.ringExperienceOwner;
    WidgetsBinding.instance.addObserver(this);
    unawaited(_load(initial: true));
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _active && !_busy && !_sharing) {
      unawaited(_load());
    }
  }

  Future<void> _load({bool initial = false}) async {
    final request = ++_request;
    _timer?.cancel();
    if (!_controller.canLoadCardiovascularHealth) {
      _loading = false;
      return;
    }
    if (!initial) setState(() => _loading = true);
    try {
      if (initial && widget.selection == null) {
        _selection = await _controller.readCardioSelection();
      }
      if (!_active || request != _request) return;
      var result = await _controller.loadCardiovascularHealth(
        _days,
        _selection,
        cancerHistory: _cancerHistory,
      );
      if (!_active || request != _request) return;
      if (result.risk.issues.contains('pressure_unavailable') &&
          _selection.key != null) {
        _selection = defaultCardioSelection;
        await _controller.saveCardioSelection(_selection);
        if (!_active || request != _request) return;
        result = await _controller.loadCardiovascularHealth(
          _days,
          _selection,
          cancerHistory: _cancerHistory,
        );
      }
      if (!_active || request != _request) return;
      setState(() {
        _view = result;
        _offline = false;
        _profileIncomplete = false;
        _loading = false;
        _pollPaused = false;
        _analysisNotice = null;
        _readingAnalysisNotice =
            result.canGenerateAfterPermission &&
            (result.report == null || result.report!.failed || result.stale);
      });
      _pollAttempts = 0;
      if (!result.stale && result.report?.running == true) {
        _poll(result.report!);
      }
      if (_readingAnalysisNotice) await _loadAnalysisNotice(request);
    } catch (error) {
      if (!_active || request != _request) return;
      setState(() {
        _loading = false;
        _profileIncomplete =
            error is ApiException && error.code == 'screen_profile_incomplete';
        _offline = !_profileIncomplete;
        _view = null;
      });
    }
  }

  Future<void> _loadAnalysisNotice(int request) async {
    PublishedHealthAiNotice? notice;
    try {
      final consent = await _controller.cardiovascularRequest('GET', 'consent');
      if (!_active || request != _request) return;
      notice = await loadPublishedHealthAiNotice(
        _controller,
        consent['document'],
        consent['availableVersion'],
      );
    } catch (_) {
      // Measurements and server eligibility remain available independently.
    }
    if (_active && request == _request) {
      setState(() {
        _analysisNotice = notice;
        _readingAnalysisNotice = false;
      });
    }
  }

  void _poll(CardioReport report) {
    final request = _request;
    if (_pollAttempts >= 24) {
      setState(() => _pollPaused = true);
      return;
    }
    _timer = Timer(const Duration(seconds: 5), () async {
      if (!_active || request != _request) return;
      _pollAttempts++;
      try {
        final result = CardioReport.fromJson(
          await _controller.cardiovascularRequest(
            'GET',
            'reports/${report.id}',
          ),
        );
        if (!_active || request != _request) return;
        if (result.running) {
          _poll(result);
        } else {
          await _load();
        }
      } catch (_) {
        if (_active && request == _request) setState(() => _pollPaused = true);
      }
    });
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy || !_active) return;
    setState(() => _busy = true);
    try {
      await action();
    } on ApiException catch (error) {
      if (!mounted || !_active) return;
      if (error.code == 'analysis_unavailable' ||
          error.code == 'consent_required' ||
          error.code == 'consent_outdated' ||
          error.code == 'analysis_consent_unavailable') {
        // Eligibility can change after the page was loaded. Refresh the actual
        // reasons and balance without asking the server to create another job.
        await _load();
      } else if (error.code == 'data_changed' ||
          error.code == 'request_key_conflict') {
        _toast(
          ringText(
            context,
            '资料或报告状态已更新，请刷新后重试',
            'Your report or its inputs changed. Refresh and try again.',
          ),
        );
        await _load();
      } else {
        showRingError(context, error);
      }
    } catch (error) {
      if (mounted && _active) showRingError(context, error);
    } finally {
      if (_active) setState(() => _busy = false);
    }
  }

  void _toast(String message) {
    if (_active) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
    }
  }

  Future<void> _generate(CardioView view) => _run(() async {
    if (_loading ||
        !identical(view, _view) ||
        (!view.stale && view.report?.running == true)) {
      return;
    }
    if (!view.canGenerate) {
      final notice = _analysisNotice;
      if (!view.canGenerateAfterPermission || notice == null) return;
      try {
        await _controller.cardiovascularRequest(
          'POST',
          'consent',
          data: {'granted': true, 'version': notice.version},
        );
      } finally {
        // If the grant was saved but the response was lost, a later tap must
        // reuse it. Re-granting changes the server's report consent snapshot.
        if (_active) await _load();
      }
      final updated = _view;
      if (!mounted || !_active || updated?.canGenerate != true) return;
      if (updated!.digest != view.digest) {
        _toast(
          ringText(
            context,
            '报告资料已更新，请查看后重试',
            'The report inputs changed. Review them and try again.',
          ),
        );
        return;
      }
      if (!updated.stale &&
          (updated.report?.running == true || updated.report?.ready == true)) {
        return;
      }
    }
    if (_jobDigest != view.digest) {
      _jobDigest = view.digest;
      _jobKey = const Uuid().v4();
    }
    try {
      await _controller.cardiovascularRequest(
        'POST',
        'reports',
        data: {
          ...cardioPeriodInput(
            _days,
            _selection,
            cancerHistory: _cancerHistory,
          ),
          'inputDigest': view.digest,
          'requestKey': _jobKey,
        },
      );
      _jobDigest = null;
    } finally {
      if (_active) await _load();
    }
  });

  Future<void> _withdrawAnalysisConsent() => _run(() async {
    final current = await _controller.cardiovascularRequest('GET', 'consent');
    if (!mounted || !_active || current['granted'] != true) return;
    final withdraw = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(
          ringText(dialog, '撤回健康 AI 分析授权？', 'Withdraw health AI permission?'),
        ),
        content: Text(
          ringText(
            dialog,
            '撤回后，你仍然可以查看测量记录和心血管风险评估。',
            'Your measurements and cardiovascular risk assessment remain available.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: Text(ringText(dialog, '取消', 'Cancel')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: Text(ringText(dialog, '撤回', 'Withdraw')),
          ),
        ],
      ),
    );
    if (!_active || withdraw != true) return;
    await _controller.cardiovascularRequest(
      'POST',
      'consent',
      data: {'granted': false},
    );
    if (_active) await _load();
  });

  Future<void> _addNote() async {
    final note = await _editCardioNote(context, _note);
    if (_active && note != null) setState(() => _note = note);
  }

  Future<void> _share(BuildContext anchor, CardioView view) async {
    if (!_active ||
        _loading ||
        _busy ||
        _sharing ||
        !_controller.ringSharingEnabled ||
        view.share.isEmpty) {
      return;
    }
    final reportId = !view.stale && view.report?.ready == true
        ? view.report!.id
        : null;
    final fingerprint = (view.digest, _days, _selection, reportId, _note);
    if (_shareRetryKey != fingerprint) {
      _shareRetryKey = fingerprint;
      _shareToken = newRingShareToken();
    }
    final token = _shareToken!;
    setState(() => _sharing = true);
    Uri? link;
    bool canPresent() =>
        _active &&
        _controller.ringSharingEnabled &&
        anchor.mounted &&
        ModalRoute.isCurrentOf(anchor) != false;
    try {
      await _controller.cardiovascularRequest(
        'POST',
        'shares',
        data: {
          ...cardioPeriodInput(
            _days,
            _selection,
            cancerHistory: _cancerHistory,
          ),
          'inputDigest': view.digest,
          'reportId': reportId,
          'token': token,
          'note': _note,
        },
      );
      if (!mounted || !anchor.mounted || !canPresent()) return;
      link = RingLink.url('share', token);
      await ringShareLink(
        anchor,
        _controller,
        link,
        title: 'Say Ring · ${cardiovascularTitle(anchor)}',
        description: ringText(
          anchor,
          '打开查看报告并回应',
          'Open the report and send a reply',
        ),
        canPresent: canPresent,
      );
      _shareRetryKey = null;
      _shareToken = null;
    } catch (error) {
      if (!mounted || !anchor.mounted || !canPresent()) return;
      if (link != null) {
        showRingShareError(
          anchor,
          error,
          link,
          title: 'Say Ring · ${cardiovascularTitle(anchor)}',
          canPresent: canPresent,
        );
      } else if (error is ApiException && error.statusCode == 409) {
        _shareRetryKey = null;
        _toast(
          ringText(
            context,
            '报告已更新，请刷新后分享',
            'Your report changed. Refresh before sharing.',
          ),
        );
        await _load();
      } else {
        showRingError(context, error);
      }
    } finally {
      if (_active) setState(() => _sharing = false);
    }
  }

  void _history() => Navigator.of(context).push(
    MaterialPageRoute<void>(
      settings: const RouteSettings(name: 'cardiovascular-trends'),
      builder: (_) =>
          CardiovascularTrendsPage(controller: _controller, recordsOnly: true),
    ),
  );

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_active) return const SizedBox.shrink();
    final view = _view;
    final tapLocked = _loading || _busy || _sharing;
    final report = RefreshIndicator(
      onRefresh: () async {
        if (!tapLocked) await _load();
      },
      child: ListView(
        key: const Key('cardiovascular-health-report'),
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
        children: [
          if (view != null) ...[
            _CardioRiskPanel(
              view: view,
              automaticPressure: _selection.key == null,
              busy: tapLocked,
              onBasics: _editBasics,
              onQuestions: _editQuestions,
              onYoungEligibility: _confirmYoungEligibility,
              onReference: _editReference,
              onPressure: _pickPressure,
            ),
            const SizedBox(height: 12),
            _CardioTrendsPanel(
              view: view,
              days: _days,
              busy: tapLocked,
              onDay: (days) {
                setState(() {
                  _days = days;
                  _view = null;
                });
                unawaited(_load());
              },
            ),
            const SizedBox(height: 12),
            _CardioAiPanel(
              view: view,
              busy: tapLocked,
              notice: _analysisNotice,
              readingNotice: _readingAnalysisNotice,
              pollPaused: _pollPaused,
              onRefresh: _load,
              onGenerate: () => _generate(view),
              onWithdraw: _withdrawAnalysisConsent,
            ),
          ] else if (_loading) ...[
            LinearProgressIndicator(
              semanticsLabel: ringText(
                context,
                '正在读取心血管健康报告',
                'Loading your cardiovascular report',
              ),
            ),
          ] else ...[
            _CardioPanel(
              children: [
                Text(
                  _profileIncomplete
                      ? ringText(
                          context,
                          '完善会员资料后查看报告',
                          'Complete your profile to view this report',
                        )
                      : _offline
                      ? ringText(
                          context,
                          '暂时读不到共享报告',
                          'Your shared report is unavailable',
                        )
                      : ringText(
                          context,
                          '登录后查看心血管健康报告',
                          'Sign in to view your cardiovascular report',
                        ),
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 12),
                if (_profileIncomplete)
                  FilledButton(
                    onPressed: tapLocked ? null : _editBasics,
                    child: Text(
                      ringText(context, '完善基本资料', 'Complete my profile'),
                    ),
                  )
                else if (_offline)
                  OutlinedButton(
                    onPressed: _load,
                    child: Text(ringText(context, '重新读取', 'Try again')),
                  )
                else
                  FilledButton(
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) =>
                            GlobalCodeLoginPage(controller: _controller),
                      ),
                    ),
                    child: Text(ringText(context, '登录', 'Sign in')),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 12),
          TextButton.icon(
            onPressed: _history,
            icon: const Icon(Icons.timeline_rounded),
            label: Text(
              ringText(
                context,
                '查看历史血压与趋势',
                'View blood pressure and trend history',
              ),
            ),
          ),
        ],
      ),
    );
    if (view == null || !_controller.ringSharingEnabled) return report;
    return Column(
      children: [
        Expanded(child: report),
        _CardioSharePanel(
          view: view,
          busy: tapLocked,
          note: _note,
          onNote: _addNote,
          onShare: (anchor) => _share(anchor, view),
        ),
      ],
    );
  }

  Future<void> _editBasics() => _run(() async {
    final info = await _controller.cardiovascularRequest('GET', 'profile');
    if (!mounted || !_active) return;
    final result = await _showCardioBasics(context, info);
    if (!_active || result == null) return;
    await _controller.cardiovascularRequest('POST', 'profile', data: result);
    if (_active) await _load();
  });

  Future<void> _confirmYoungEligibility() => _run(() async {
    final value = await showDialog<String>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(
          ringText(dialog, '长期风险评估适用条件', 'Long-term risk eligibility'),
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                ringText(
                  dialog,
                  '目前是否已被确诊癌症？此模型面向未患心血管疾病和癌症的人群。仅用于本次评估；不清楚时不输出风险。',
                  'Have you been diagnosed with cancer? This model is for people without cardiovascular disease or cancer. This answer is only used for this assessment; unknown eligibility does not produce an estimate.',
                ),
              ),
              for (final (key, zh, en) in [
                ('yes', '是', 'Yes'),
                ('no', '否', 'No'),
                ('unknown', '不清楚', 'Not sure'),
              ])
                TextButton(
                  onPressed: () => Navigator.pop(dialog, key),
                  child: Text(ringText(dialog, zh, en)),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: Text(ringText(dialog, '取消', 'Cancel')),
          ),
        ],
      ),
    );
    if (!_active || value == null) return;
    setState(() => _cancerHistory = value == 'unknown' ? null : value == 'yes');
    await _load();
  });

  Future<void> _editQuestions() => _run(() async {
    final info = await _controller.cardiovascularRequest('GET', 'risk-profile');
    if (!mounted || !_active) return;
    final result = await _showCardioQuestions(context, info);
    if (!_active || result == null) return;
    await _controller.cardiovascularRequest(
      'PATCH',
      'risk-profile',
      data: result,
    );
    if (_active) await _load();
  });

  Future<void> _editReference() => _run(() async {
    final today = ringDate(DateTime.now());
    List<PressureSample> prior;
    try {
      prior =
          (await _controller.loadPressureTrend(
                ringAddDays(today, -89),
                ringAddDays(today, 1),
              ))
              .where((sample) => sample.source == 'reference')
              .toList()
              .reversed
              .take(12)
              .toList();
    } catch (_) {
      prior = [];
    }
    if (!mounted || !_active) return;
    final result = await _showCardioReference(context, prior);
    if (!_active || result == null) return;
    final sample = result;
    final time = sample.at.toUtc().toIso8601String();
    final requestKey = const Uuid().v5(
      Namespace.url.value,
      'say-ring-resting-pressure:${_controller.homeHealthCardOwner}:$time:${sample.systolic}:${sample.diastolic}',
    );
    final receipt = await _controller.cardiovascularRequest(
      'POST',
      'references',
      data: {
        'measuredAt': time,
        'restingConfirmed': true,
        'values': {'systolic': sample.systolic, 'diastolic': sample.diastolic},
        'requestKey': requestKey,
      },
    );
    if (!mounted || !_active) return;
    final id = receipt['id'];
    if (id is! String) throw const FormatException('Missing reference receipt');
    _selection = (key: 'reference:$id', restingConfirmed: false);
    await _controller.saveCardioSelection(_selection);
    if (_active) await _load();
  });

  Future<void> _pickPressure() => _run(() async {
    final view = _view;
    if (view == null) return;
    final selection = await _showCardioPressure(
      context,
      view.pressures,
      view.risk.pressure,
    );
    if (!_active || selection == null) return;
    _selection = selection;
    await _controller.saveCardioSelection(selection);
    if (_active) await _load();
  });
}
