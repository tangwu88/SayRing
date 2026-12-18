part of '../pages.dart';

Map<HealthMetric, num> _todayActivityValues(
  Iterable<HealthRecord> records,
  DateTime now,
) {
  final day = now.toLocal();
  final result = <HealthMetric, num>{};
  for (final record in records) {
    if (!hasSaneWearableTransportValues(record)) continue;
    if (hasUnconfirmedCalorieUnit(record)) continue;
    if (record.metric != HealthMetric.steps &&
        record.metric != HealthMetric.distance) {
      continue;
    }
    final measured = record.measuredAt.toLocal();
    if (measured.year != day.year ||
        measured.month != day.month ||
        measured.day != day.day) {
      continue;
    }
    final value = record.values['value'];
    if (value == null || !value.isFinite || value < 0) continue;
    result.update(
      record.metric,
      (current) => current + value,
      ifAbsent: () => value,
    );
  }
  return result;
}

class SportOverviewPage extends StatefulWidget {
  const SportOverviewPage({required this.controller, super.key});

  final AppController controller;

  @override
  State<SportOverviewPage> createState() => _SportOverviewPageState();
}

class _SportOverviewPageState extends State<SportOverviewPage> {
  Map<HealthMetric, num> _activityValues = const {};
  bool _loading = true;
  bool _loadFailed = false;
  int _loadGeneration = 0;
  bool _wasDeviceSyncing = false;

  @override
  void initState() {
    super.initState();
    _wasDeviceSyncing = widget.controller.isDeviceSyncing;
    widget.controller.addListener(_onDeviceSyncChanged);
    // Opening the page must not start a new device history transfer immediately
    // before the user starts a workout. Reconnect sync remains automatic;
    // pulling to refresh remains an explicit device read.
    unawaited(_refreshActivity(synchronize: false));
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onDeviceSyncChanged);
    super.dispose();
  }

  void _onDeviceSyncChanged() {
    final syncing = widget.controller.isDeviceSyncing;
    if (_wasDeviceSyncing && !syncing) unawaited(_loadActivity());
    _wasDeviceSyncing = syncing;
  }

  Future<void> _refreshActivity({bool synchronize = true}) async {
    // Show already saved activity immediately. HR05 history can wait for a
    // vendor completion event that some firmware never sends.
    await _loadActivity();
    try {
      if (synchronize &&
          widget.controller.connectedDevice != null &&
          !widget.controller.isDeviceSyncing &&
          widget.controller.activeSport == null) {
        await widget.controller.syncDeviceData();
      }
      await widget.controller.refreshSportRecords(includeDevice: false);
    } catch (_) {
      // A failed remote sync must not hide already saved local activity.
    } finally {
      await _loadActivity();
    }
  }

  Future<void> _loadActivity() async {
    final generation = ++_loadGeneration;
    if (mounted) {
      setState(() {
        _loading = true;
        _loadFailed = false;
      });
    }
    final now = DateTime.now();
    final start = DateTime(now.year, now.month, now.day);
    final end = DateTime(now.year, now.month, now.day + 1);
    try {
      final batches = await Future.wait([
        for (final metric in const [HealthMetric.steps, HealthMetric.distance])
          widget.controller.loadHealthRecords(
            metric: metric,
            start: start,
            end: end,
          ),
      ]);
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        _activityValues = _todayActivityValues(
          batches.expand((batch) => batch),
          now,
        );
        _loading = false;
      });
    } catch (_) {
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        _activityValues = const {};
        _loading = false;
        _loadFailed = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    key: const Key('sport-overview-page'),
    appBar: AppBar(title: Text(uiCopy(context, "运动"))),
    body: ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) => RefreshIndicator(
        onRefresh: _refreshActivity,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
          children: [
            if (_loading) const LinearProgressIndicator(),
            if (_loadFailed)
              InlineNotice(
                message: uiCopy(context, "今日活动读取失败，请下拉重试"),
                icon: Icons.refresh_rounded,
                color: SaydianColors.orange,
                onTap: _loadActivity,
              ),
            _SportEntryPanel(
              controller: widget.controller,
              latest: _activityValues,
            ),
          ],
        ),
      ),
    ),
  );
}

class _SportEntryPanel extends StatelessWidget {
  const _SportEntryPanel({required this.controller, required this.latest});

  final AppController controller;
  final Map<HealthMetric, num> latest;

  @override
  Widget build(BuildContext context) {
    // 整个运动操作区只跟随本次真实可用模式；无能力时不留标题、说明或占位提示。
    final modes = controller.availableSportModes;
    return Padding(
      key: const Key('health-sport-entries'),
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          _TodayHealthOverview(
            latest: latest,
            stepTarget: controller.stepGoal.toDouble(),
            distanceTarget: controller.distanceGoal,
            onSetGoal: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                settings: const RouteSettings(name: 'activity-goals'),
                builder: (_) => GoalSettingsPage(controller: controller),
              ),
            ),
            onOpenMetric: (metric) => Navigator.of(context).push(
              MaterialPageRoute<void>(
                settings: RouteSettings(name: 'activity-${metric.wireName}'),
                builder: (_) =>
                    HealthTrendPage(controller: controller, metric: metric),
              ),
            ),
          ),
          if (latest.isEmpty &&
              controller.connectedDevice != null &&
              (controller.isDeviceSyncing ||
                  controller.deviceHistoryNeedsRetry))
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                controller.isDeviceSyncing
                    ? uiCopy(context, "正在同步活动记录")
                    : uiCopy(context, "同步未完成，请保持连接后重试"),
                style: const TextStyle(color: SaydianColors.muted),
              ),
            ),
          const SizedBox(height: 14),
          if (modes.isNotEmpty)
            Column(
              key: const Key('sport-start-section'),
              children: [
                Row(
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: SaydianColors.brandRedSoft,
                        borderRadius: BorderRadius.circular(11),
                      ),
                      child: const Icon(
                        Icons.directions_run_rounded,
                        color: SaydianColors.brandRed,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            context.l10n.startWorkoutToday,
                            style: const TextStyle(fontWeight: FontWeight.w900),
                          ),
                          Text(
                            context.l10n.selectWorkoutPhoneHint,
                            style: const TextStyle(
                              color: SaydianColors.muted,
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                LayoutBuilder(
                  builder: (context, constraints) {
                    const previewCount = 4;
                    final hasMore = modes.length > previewCount;
                    final visibleModes = modes
                        .take(previewCount)
                        .toList(growable: false);
                    final width = constraints.maxWidth / previewCount;
                    return Column(
                      children: [
                        Wrap(
                          key: const Key('sport-mode-grid'),
                          children: [
                            for (final mode in visibleModes)
                              SizedBox(
                                width: width,
                                child: _SportEntry(
                                  mode: mode,
                                  onTap: () => _openSportSession(
                                    context,
                                    controller,
                                    mode,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        if (hasMore) ...[
                          const SizedBox(height: 8),
                          SizedBox(
                            width: double.infinity,
                            child: TextButton.icon(
                              key: const Key('sport-mode-more'),
                              onPressed: () => Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  settings: const RouteSettings(
                                    name: 'sport-mode-selection',
                                  ),
                                  builder: (_) => SportModeSelectionPage(
                                    controller: controller,
                                  ),
                                ),
                              ),
                              iconAlignment: IconAlignment.end,
                              icon: const Icon(Icons.chevron_right_rounded),
                              label: Text(context.l10n.showMoreSports),
                            ),
                          ),
                        ],
                      ],
                    );
                  },
                ),
                const SizedBox(height: 12),
              ],
            ),
          Material(
            color: SaydianColors.brandRedSoft,
            borderRadius: BorderRadius.circular(17),
            clipBehavior: Clip.antiAlias,
            child: ListTile(
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => SportRecordsPage(controller: controller),
                ),
              ),
              leading: const _SettingsIcon(
                icon: Icons.history_rounded,
                color: SaydianColors.brandRed,
              ),
              title: Text(
                context.l10n.workoutRecords,
                style: TextStyle(
                  color: SaydianColors.ink,
                  fontWeight: FontWeight.w800,
                ),
              ),
              subtitle: Text(
                controller.connectedDevice == null
                    ? uiCopy(context, "连接戒指后读取运动记录")
                    : uiCopy(
                        context,
                        "已读取 {p0} 条记录",
                        parameters: [controller.sportRecords.length],
                      ),
                style: const TextStyle(
                  color: SaydianColors.muted,
                  fontSize: 13,
                ),
              ),
              trailing: const Icon(
                Icons.chevron_right_rounded,
                color: SaydianColors.brandRed,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

void _openSportSession(
  BuildContext context,
  AppController controller,
  SportMode mode,
) {
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      settings: RouteSettings(name: 'sport-session-${mode.name}'),
      builder: (_) => SportSessionPage(controller: controller, mode: mode),
    ),
  );
}

class SportModeSelectionPage extends StatelessWidget {
  const SportModeSelectionPage({required this.controller, super.key});

  final AppController controller;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      key: const Key('sport-mode-selection-page'),
      appBar: AppBar(title: Text(context.l10n.allSports)),
      body: ListenableBuilder(
        listenable: controller,
        builder: (context, _) {
          final modes = controller.availableSportModes;
          if (modes.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: InlineNotice(
                  message: context.l10n.workoutStartOnWatch,
                  icon: Icons.circle_outlined,
                  color: SaydianColors.orange,
                ),
              ),
            );
          }
          final textScale = MediaQuery.textScalerOf(context).scale(1);
          return CustomScrollView(
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 18, 16, 12),
                sliver: SliverLayoutBuilder(
                  builder: (context, constraints) {
                    final columns = constraints.crossAxisExtent >= 720
                        ? 6
                        : constraints.crossAxisExtent >= 480
                        ? 4
                        : 3;
                    return SliverGrid.builder(
                      key: const Key('all-sport-mode-grid'),
                      itemCount: modes.length,
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: columns,
                        mainAxisExtent: 108 + (textScale - 1).clamp(0, 1) * 30,
                        crossAxisSpacing: 8,
                        mainAxisSpacing: 8,
                      ),
                      itemBuilder: (context, index) {
                        final mode = modes[index];
                        return _SportEntry(
                          key: ValueKey('all-sport-mode-${mode.name}'),
                          mode: mode,
                          onTap: () =>
                              _openSportSession(context, controller, mode),
                        );
                      },
                    );
                  },
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 28),
                sliver: SliverToBoxAdapter(
                  child: Material(
                    color: SaydianColors.brandRedSoft,
                    borderRadius: BorderRadius.circular(17),
                    clipBehavior: Clip.antiAlias,
                    child: ListTile(
                      key: const Key('all-sport-records'),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) =>
                              SportRecordsPage(controller: controller),
                        ),
                      ),
                      leading: const Icon(
                        Icons.history_rounded,
                        color: SaydianColors.brandRed,
                      ),
                      title: Text(
                        context.l10n.workoutRecords,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                      trailing: const Icon(Icons.chevron_right_rounded),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _SportEntry extends StatelessWidget {
  const _SportEntry({required this.mode, required this.onTap, super.key});

  final SportMode mode;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final icon = switch (mode) {
      SportMode.running => Icons.directions_run_rounded,
      SportMode.indoorRunning => Icons.directions_run_rounded,
      SportMode.walking => Icons.directions_walk_rounded,
      SportMode.cycling => Icons.directions_bike_rounded,
      SportMode.indoorCycling => Icons.pedal_bike_rounded,
      SportMode.basketball => Icons.sports_basketball_rounded,
      SportMode.football => Icons.sports_soccer_rounded,
      SportMode.badminton => Icons.sports_tennis_rounded,
      SportMode.swimming => Icons.pool_rounded,
      SportMode.jumpRope => Icons.sync_rounded,
      SportMode.yoga => Icons.self_improvement_rounded,
      SportMode.hiking => Icons.hiking_rounded,
      SportMode.mountaineering => Icons.landscape_rounded,
    };
    final color = switch (mode) {
      SportMode.running => SaydianColors.brandRed,
      SportMode.indoorRunning => SaydianColors.techIndigo,
      SportMode.walking => SaydianColors.brandGoldDark,
      SportMode.cycling => SaydianColors.techCyan,
      SportMode.indoorCycling => const Color(0xFF397AC7),
      SportMode.basketball => const Color(0xFF6373D9),
      SportMode.football => const Color(0xFF3E9663),
      SportMode.badminton => const Color(0xFF4285B8),
      SportMode.swimming => const Color(0xFF2B9EB3),
      SportMode.jumpRope => const Color(0xFF8B5CB5),
      SportMode.yoga => SaydianColors.techViolet,
      SportMode.hiking => const Color(0xFF338C82),
      SportMode.mountaineering => const Color(0xFF536C9F),
    };
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Column(
          children: [
            Container(
              width: 54,
              height: 54,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: color.withValues(alpha: 0.18)),
              ),
              child: Icon(icon, color: color, size: 28),
            ),
            const SizedBox(height: 8),
            Text(
              context.l10n.sportModeName(mode),
              textAlign: TextAlign.center,
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
            ),
          ],
        ),
      ),
    );
  }
}

class SportSessionPage extends StatefulWidget {
  const SportSessionPage({
    required this.controller,
    required this.mode,
    super.key,
  });

  final AppController controller;
  final SportMode mode;

  @override
  State<SportSessionPage> createState() => _SportSessionPageState();
}

String _sportPaceLabel(int durationSeconds, double distanceKm) {
  if (durationSeconds <= 0 || distanceKm <= 0) return '--';
  final seconds = (durationSeconds / distanceKm).round();
  if (seconds <= 0 || seconds > 3599) return '--';
  return uiCopy(
    null,
    "{p0}:{p1} /公里",
    parameters: [
      (seconds ~/ 60).toString().padLeft(2, '0'),
      (seconds % 60).toString().padLeft(2, '0'),
    ],
  );
}

class _SportSessionPageState extends State<SportSessionPage> {
  Timer? _timer;
  StreamSubscription<Position>? _positionSubscription;
  int _elapsedSeconds = 0;
  DateTime? _startedAt;
  final List<SportRoutePoint> _routePoints = [];
  final List<SportHeartRateSample> _heartRateSamples = [];
  double _routeDistanceKm = 0;
  String _locationStatus = '开始后可记录前台户外轨迹';
  bool _allowPop = false;
  bool _finalizingSport = false;
  bool _hadConnectionGap = false;
  int _trackingGeneration = 0;

  @override
  void initState() {
    super.initState();
    _locationStatus = _usesPhoneRoute ? '开始后可记录前台户外轨迹' : '本运动由戒指记录，不启用手机轨迹';
    widget.controller.addListener(_handleControllerChange);
  }

  bool get _usesPhoneRoute => switch (widget.mode) {
    SportMode.running ||
    SportMode.walking ||
    SportMode.cycling ||
    SportMode.hiking ||
    SportMode.mountaineering => true,
    _ => false,
  };

  void _handleControllerChange() {
    if (_startedAt != null && widget.controller.sportConnectionInterrupted) {
      _hadConnectionGap = true;
    }
    if (widget.controller.isMetricAvailableInRelease(HealthMetric.heartRate) &&
        _startedAt != null &&
        widget.controller.activeSport == widget.mode &&
        !widget.controller.sportPaused) {
      final bpm = widget.controller.liveSportHeartRate ?? 0;
      if (bpm >= 20 &&
          bpm <= 250 &&
          (_heartRateSamples.isEmpty ||
              _elapsedSeconds - _heartRateSamples.last.elapsedSeconds >= 10 ||
              _heartRateSamples.last.bpm != bpm)) {
        _heartRateSamples.add(
          SportHeartRateSample(elapsedSeconds: _elapsedSeconds, bpm: bpm),
        );
      }
    }
    if (_startedAt != null &&
        widget.controller.activeSport != widget.mode &&
        !_finalizingSport) {
      _finalizingSport = true;
      unawaited(_finalizeSport(requestDeviceStop: false));
    }
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    widget.controller.removeListener(_handleControllerChange);
    widget.controller.cancelPendingSportStart(widget.mode);
    _timer?.cancel();
    unawaited(_positionSubscription?.cancel());
    super.dispose();
  }

  Future<void> _toggleSport() async {
    if (widget.controller.activeSport == widget.mode) {
      await _stopAndSaveSport();
      return;
    }
    if (widget.controller.activeSport != null) return;
    final started = await widget.controller.startSport(widget.mode);
    if (!started || !mounted) return;
    _timer?.cancel();
    await _positionSubscription?.cancel();
    _positionSubscription = null;
    _startedAt = DateTime.now();
    _elapsedSeconds = 0;
    _routePoints.clear();
    _heartRateSamples.clear();
    _routeDistanceKm = 0;
    _hadConnectionGap = false;
    _locationStatus = _usesPhoneRoute
        ? uiCopy(null, "正在准备前台户外轨迹")
        : uiCopy(null, "本运动由戒指记录，不启用手机轨迹");
    final trackingGeneration = ++_trackingGeneration;
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted &&
          widget.controller.activeSport == widget.mode &&
          !widget.controller.sportPaused) {
        setState(() => _elapsedSeconds += 1);
      }
    });
    setState(() {});
    if (_usesPhoneRoute) {
      unawaited(_startLocationTracking(trackingGeneration));
    }
  }

  Future<void> _stopAndSaveSport() async {
    if (_finalizingSport) return;
    _finalizingSport = true;
    await _finalizeSport(requestDeviceStop: true);
  }

  Future<void> _finalizeSport({required bool requestDeviceStop}) async {
    final startedAt = _startedAt;
    final previousLocationStatus = _locationStatus;
    var recordSaved = false;
    if (mounted) {
      setState(() {
        _locationStatus = requestDeviceStop
            ? uiCopy(context, "正在结束运动并保存记录")
            : uiCopy(context, "戒指已结束运动，正在保存记录");
      });
    }
    try {
      if (requestDeviceStop) {
        await widget.controller.stopSport();
        if (widget.controller.activeSport == widget.mode) {
          _locationStatus = previousLocationStatus;
          return;
        }
      }

      _timer?.cancel();
      _timer = null;
      _trackingGeneration++;
      await _positionSubscription?.cancel();
      _positionSubscription = null;

      final watchData = Map<String, num>.from(widget.controller.liveSportData);
      final watchDuration = (watchData['durationSeconds'] ?? 0).toInt();
      final watchDistanceMeters = (watchData['distanceMeters'] ?? 0).toDouble();
      final durationSeconds = watchDuration > 0 && !_hadConnectionGap
          ? watchDuration
          : _elapsedSeconds;
      if (startedAt != null && durationSeconds > 0) {
        await widget.controller.saveLocalSportRecord(
          SportRecord(
            id: 'local:${startedAt.toUtc().toIso8601String()}',
            mode: widget.mode,
            startedAt: startedAt,
            durationSeconds: durationSeconds,
            distanceKm:
                watchDistanceMeters > 0 &&
                    !(_hadConnectionGap && _routePoints.length >= 2)
                ? watchDistanceMeters / 1000
                : _routeDistanceKm,
            calories: (watchData['calories'] ?? 0).toDouble(),
            missingMetrics: {
              if (!watchData.containsKey('distanceMeters') &&
                  _routePoints.length < 2)
                'distanceKm',
              if (!watchData.containsKey('calories')) 'calories',
              if (!watchData.containsKey('steps')) 'steps',
              if (!widget.controller.isMetricAvailableInRelease(
                    HealthMetric.heartRate,
                  ) ||
                  ((watchData['heartRate'] ?? 0) <= 0 &&
                      _heartRateSamples.isEmpty))
                'heartRate',
            },
            steps: (watchData['steps'] ?? 0).toInt(),
            heartRate:
                !widget.controller.isMetricAvailableInRelease(
                  HealthMetric.heartRate,
                )
                ? 0
                : (watchData['heartRate'] ??
                          (_heartRateSamples.isEmpty
                              ? 0
                              : _heartRateSamples.last.bpm))
                      .toInt(),
            routePoints: List.unmodifiable(_routePoints),
            heartRateSamples:
                !widget.controller.isMetricAvailableInRelease(
                  HealthMetric.heartRate,
                )
                ? const []
                : List.unmodifiable(_heartRateSamples),
          ),
        );
        recordSaved = true;
        _elapsedSeconds = durationSeconds;
      }
      _startedAt = null;
      _locationStatus = recordSaved
          ? requestDeviceStop
                ? uiCopy(null, "本次运动已结束，记录已保存")
                : uiCopy(null, "戒指已结束本次运动，记录已保存")
          : uiCopy(null, "本次运动已结束");
    } finally {
      _finalizingSport = false;
      if (mounted) setState(() {});
    }
  }

  Future<void> _togglePause() async {
    await widget.controller.setSportPaused(!widget.controller.sportPaused);
  }

  Future<void> _confirmExit() async {
    if (widget.controller.activeSport != widget.mode) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.l10n.finishWorkoutConfirm),
        content: Text(context.l10n.finishLeaveWorkoutHint),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(context.l10n.resumeWorkout),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(context.l10n.finishAndLeave),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await _stopAndSaveSport();
    if (!mounted) return;
    setState(() => _allowPop = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Navigator.of(context).pop();
    });
  }

  bool _isCurrentTrackingGeneration(int generation) =>
      mounted && generation == _trackingGeneration && _startedAt != null;

  void _recordPosition(Position position, int generation) {
    if (!_isCurrentTrackingGeneration(generation) ||
        widget.controller.sportPaused) {
      return;
    }
    if (!position.latitude.isFinite ||
        !position.longitude.isFinite ||
        position.latitude.abs() > 90 ||
        position.longitude.abs() > 180 ||
        (position.latitude == 0 && position.longitude == 0) ||
        !position.accuracy.isFinite ||
        position.accuracy < 0 ||
        position.accuracy > 80) {
      if (_routePoints.isEmpty) {
        setState(() => _locationStatus = uiCopy(context, "定位信号较弱，请在开阔处继续运动"));
      }
      return;
    }
    final point = SportRoutePoint(
      latitude: position.latitude,
      longitude: position.longitude,
      recordedAt: position.timestamp,
      accuracy: position.accuracy,
    );
    if (_routePoints.isNotEmpty) {
      final previous = _routePoints.last;
      if (!point.recordedAt.isAfter(previous.recordedAt)) return;
      final meters = Geolocator.distanceBetween(
        previous.latitude,
        previous.longitude,
        point.latitude,
        point.longitude,
      );
      if (meters < 5 || meters >= 500) return;
      _routeDistanceKm += meters / 1000;
    }
    setState(() {
      _routePoints.add(point);
      _locationStatus = uiCopy(context, "正在记录前台户外轨迹");
    });
  }

  Future<void> _startLocationTracking(int generation) async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      if (_isCurrentTrackingGeneration(generation)) {
        setState(() => _locationStatus = uiCopy(context, "定位服务未开启，仍会记录戒指运动数据"));
      }
      return;
    }
    if (!_isCurrentTrackingGeneration(generation)) return;
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (!_isCurrentTrackingGeneration(generation)) return;
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      setState(() => _locationStatus = uiCopy(context, "未允许位置权限，仍会记录戒指运动数据"));
      return;
    }
    setState(() => _locationStatus = uiCopy(context, "正在记录前台户外轨迹"));
    _positionSubscription =
        Geolocator.getPositionStream(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.high,
            distanceFilter: 5,
          ),
        ).listen(
          (position) => _recordPosition(position, generation),
          onError: (_) {
            if (_isCurrentTrackingGeneration(generation)) {
              setState(
                () => _locationStatus = uiCopy(context, "轨迹读取中断，戒指运动仍在继续"),
              );
            }
          },
        );
    try {
      final first = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 20),
        ),
      );
      _recordPosition(first, generation);
    } catch (_) {
      if (_isCurrentTrackingGeneration(generation) && _routePoints.isEmpty) {
        setState(() => _locationStatus = uiCopy(context, "正在获取位置，请在开阔处继续运动"));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final active = widget.controller.activeSport == widget.mode;
    final anotherSportActive = widget.controller.activeSport != null && !active;
    final paused = active && widget.controller.sportPaused;
    final liveData = widget.controller.liveSportData;
    final watchDistanceKm = (liveData['distanceMeters'] ?? 0).toDouble() / 1000;
    final liveDistanceKm =
        watchDistanceKm > 0 && !(_hadConnectionGap && _routePoints.length >= 2)
        ? watchDistanceKm
        : _routeDistanceKm;
    final pace = _sportPaceLabel(_elapsedSeconds, liveDistanceKm);
    final duration = Duration(seconds: _elapsedSeconds);
    final time = [
      duration.inHours,
      duration.inMinutes.remainder(60),
      duration.inSeconds.remainder(60),
    ].map((value) => value.toString().padLeft(2, '0')).join(':');
    return PopScope(
      canPop: _allowPop || !active,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && active) unawaited(_confirmExit());
      },
      child: Scaffold(
        appBar: AppBar(title: Text(context.l10n.sportModeName(widget.mode))),
        body: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Container(
              padding: const EdgeInsets.symmetric(vertical: 34, horizontal: 20),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF1D3B6F), Color(0xFF385D9C)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(28),
              ),
              child: Column(
                children: [
                  Icon(
                    active ? Icons.directions_run_rounded : Icons.route_rounded,
                    color: Colors.white,
                    size: 70,
                  ),
                  const SizedBox(height: 22),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      time,
                      maxLines: 1,
                      softWrap: false,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 46,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 2,
                      ),
                    ),
                  ),
                  const SizedBox(height: 7),
                  Text(
                    active
                        ? (paused
                              ? context.l10n.workoutPaused(
                                  context.l10n.sportModeName(widget.mode),
                                )
                              : context.l10n.workoutInProgress(
                                  context.l10n.sportModeName(widget.mode),
                                ))
                        : context.l10n.workoutReady(
                            context.l10n.sportModeName(widget.mode),
                          ),
                    style: const TextStyle(color: Colors.white70),
                  ),
                ],
              ),
            ),
            if (active) ...[
              const SizedBox(height: 14),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  _SportLiveMetric(
                    label: uiCopy(context, "运动距离"),
                    value: liveDistanceKm > 0
                        ? '${liveDistanceKm.toStringAsFixed(2)} km'
                        : '--',
                  ),
                  _SportLiveMetric(
                    label: devicePromptLabel(context, context.l10n.watchSteps),
                    value: liveData['steps'] == null
                        ? '--'
                        : context.l10n.stepCount(liveData['steps']!.toInt()),
                  ),
                  if (widget.controller.isMetricAvailableInRelease(
                    HealthMetric.heartRate,
                  ))
                    _SportLiveMetric(
                      label: context.l10n.liveHeartRate,
                      value: widget.controller.liveSportHeartRate != null
                          ? '${widget.controller.liveSportHeartRate} bpm'
                          : '等待读数',
                    ),
                  _SportLiveMetric(label: uiCopy(context, "平均配速"), value: pace),
                ],
              ),
            ],
            const SizedBox(height: 18),
            InlineNotice(
              message: active && widget.controller.sportConnectionInterrupted
                  ? (widget.controller.connectedDevice == null
                        ? (_usesPhoneRoute
                              ? uiCopy(context, "正在恢复戒指连接，运动计时和轨迹继续记录")
                              : uiCopy(context, "正在恢复戒指连接，运动计时继续记录"))
                        : uiCopy(context, "戒指已连接，正在恢复运动数据"))
                  : widget.controller.connectedDevice == null
                  ? devicePromptLabel(context, context.l10n.connectForWorkout)
                  : uiCopy(
                      context,
                      "已连接 {p0}。{p1}",
                      parameters: [
                        widget.controller.connectedDevice!.displayName,
                        uiCopy(context, _locationStatus),
                      ],
                    ),
              icon: Icons.watch_rounded,
              color: SaydianColors.blue,
            ),
            if (_routePoints.isNotEmpty || (_usesPhoneRoute && active)) ...[
              const SizedBox(height: 14),
              SportRoutePreview(
                points: _routePoints,
                distanceKm: _routeDistanceKm,
                controller: widget.controller,
              ),
            ],
            const SizedBox(height: 24),
          ],
        ),
        bottomNavigationBar: SafeArea(
          minimum: const EdgeInsets.fromLTRB(20, 8, 20, 14),
          child: Row(
            children: [
              if (active &&
                  widget.controller.capabilities?.supportsSportPause ==
                      true) ...[
                Expanded(
                  child: OutlinedButton.icon(
                    key: const Key('sport-session-pause'),
                    onPressed: _togglePause,
                    icon: Icon(
                      paused ? Icons.play_arrow_rounded : Icons.pause_rounded,
                    ),
                    label: Text(
                      paused
                          ? context.l10n.resumeWorkout
                          : context.l10n.pauseWorkout,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: SizedBox(
                  height: 52,
                  child: FilledButton.icon(
                    key: const Key('sport-session-toggle'),
                    onPressed:
                        widget.controller.connectedDevice == null ||
                            widget.controller.isSportStarting ||
                            anotherSportActive ||
                            _finalizingSport
                        ? null
                        : _toggleSport,
                    style: FilledButton.styleFrom(
                      backgroundColor: active
                          ? SaydianColors.danger
                          : SaydianColors.techBlue,
                    ),
                    icon: Icon(
                      _finalizingSport
                          ? Icons.hourglass_top_rounded
                          : active
                          ? Icons.stop_rounded
                          : Icons.play_arrow_rounded,
                    ),
                    label: Text(
                      _finalizingSport
                          ? context.l10n.saving
                          : widget.controller.isSportStarting
                          ? context.l10n.loading
                          : anotherSportActive
                          ? context.l10n.finishOtherWorkout(
                              context.l10n.sportModeName(
                                widget.controller.activeSport!,
                              ),
                            )
                          : active
                          ? context.l10n.finishWorkout
                          : context.l10n.startWorkout(
                              context.l10n.sportModeName(widget.mode),
                            ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SportLiveMetric extends StatelessWidget {
  const _SportLiveMetric({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Container(
    width: (MediaQuery.sizeOf(context).width - 50) / 2,
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    decoration: BoxDecoration(
      color: const Color(0xFFF4F7FC),
      borderRadius: BorderRadius.circular(14),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(color: SaydianColors.muted)),
        const SizedBox(height: 3),
        Text(value, style: const TextStyle(fontWeight: FontWeight.w800)),
      ],
    ),
  );
}

class SportRecordsPage extends StatefulWidget {
  const SportRecordsPage({required this.controller, super.key});

  final AppController controller;

  @override
  State<SportRecordsPage> createState() => _SportRecordsPageState();
}

class _SportRecordsPageState extends State<SportRecordsPage> {
  Future<void>? _reading;
  bool _loadFailed = false;

  @override
  void initState() {
    super.initState();
    unawaited(_refresh());
  }

  Future<void> _refresh() {
    final active = _reading;
    if (active != null) return active;
    _loadFailed = false;
    // 页面自动读取、按钮和下拉共用一次请求，不重复向戒指发指令。
    final next = widget.controller
        .refreshSportRecords()
        .catchError((Object _) {
          _loadFailed = true;
        })
        .whenComplete(() {
          if (mounted) setState(() => _reading = null);
        });
    setState(() {
      _reading = next;
    });
    return next;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(context.l10n.workoutRecords)),
      body: ListenableBuilder(
        listenable: widget.controller,
        builder: (context, _) {
          final records = widget.controller.sportRecords;
          final notice = _reading != null
              ? null
              : switch (widget.controller.sportHistoryReadStatus) {
                  SportHistoryReadStatus.partial =>
                    context.l10n.workoutReadPartial,
                  SportHistoryReadStatus.incomplete =>
                    context.l10n.workoutReadIncomplete,
                  SportHistoryReadStatus.failed =>
                    context.l10n.workoutReadFailed,
                  _ => null,
                };
          if (records.isEmpty) {
            final connected = widget.controller.connectedDevice != null;
            final loading = _reading != null;
            return Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (loading)
                      const SizedBox.square(
                        dimension: 26,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    else
                      const Icon(
                        Icons.directions_run_rounded,
                        size: 34,
                        color: SaydianColors.muted,
                      ),
                    const SizedBox(height: 12),
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        loading
                            ? context.l10n.readingData
                            : notice != null || _loadFailed
                            ? notice ?? context.l10n.workoutReadFailed
                            : context.l10n.noSavedWorkouts,
                        textAlign: TextAlign.center,
                      ),
                    ),
                    if (!loading && !connected) ...[
                      const SizedBox(height: 6),
                      Text(
                        devicePromptLabel(
                          context,
                          context.l10n.connectWatchToUse,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ],
                    if (!loading &&
                        (connected || _loadFailed || notice != null)) ...[
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        onPressed: _refresh,
                        icon: const Icon(Icons.refresh_rounded),
                        label: Text(
                          notice != null
                              ? context.l10n.retry
                              : context.l10n.refresh,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            );
          }
          return RefreshIndicator(
            onRefresh: _refresh,
            child: ListView.separated(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              itemCount: records.length + (notice == null ? 0 : 1),
              separatorBuilder: (_, _) => const SizedBox(height: 10),
              itemBuilder: (context, index) {
                if (notice != null && index == 0) {
                  return Semantics(
                    liveRegion: true,
                    child: Card(
                      key: const Key('sport-history-read-notice'),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 8,
                        ),
                        child: Wrap(
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 8,
                          children: [
                            Text(notice),
                            TextButton(
                              onPressed: _refresh,
                              child: Text(context.l10n.retry),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }
                final position = index - (notice == null ? 0 : 1);
                final record = records[position];
                final start = record.startedAt?.toLocal();
                final previous = position > 0
                    ? records[position - 1].startedAt?.toLocal()
                    : null;
                final tile = _SportRecordTile(
                  controller: widget.controller,
                  record: record,
                );
                if (start == null || DateUtils.isSameDay(start, previous)) {
                  return tile;
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(4, 6, 4, 8),
                      child: Semantics(
                        header: true,
                        child: Text(
                          MaterialLocalizations.of(
                            context,
                          ).formatMediumDate(start),
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                      ),
                    ),
                    tile,
                  ],
                );
              },
            ),
          );
        },
      ),
    );
  }
}

class _SportRecordTile extends StatelessWidget {
  const _SportRecordTile({required this.controller, required this.record});

  final AppController controller;
  final SportRecord record;

  @override
  Widget build(BuildContext context) {
    final duration = Duration(seconds: record.durationSeconds);
    final durationText = duration.inHours > 0
        ? uiCopy(
            context,
            "{p0}小时{p1}分钟",
            parameters: [duration.inHours, duration.inMinutes.remainder(60)],
          )
        : duration.inMinutes > 0
        ? uiCopy(
            context,
            "{p0}分钟{p1}",
            parameters: [
              duration.inMinutes,
              duration.inSeconds.remainder(60) > 0
                  ? uiCopy(
                      context,
                      '{p0}秒',
                      parameters: [duration.inSeconds.remainder(60)],
                    )
                  : '',
            ],
          )
        : uiCopy(context, "{p0}秒", parameters: [duration.inSeconds]);
    final usesMiles = controller.distanceUnit == '英里';
    final distance = usesMiles
        ? record.distanceKm * 0.621371
        : record.distanceKm;
    final distanceUnit = usesMiles
        ? uiCopy(context, "英里")
        : uiCopy(context, "公里");
    return Card(
      child: ListTile(
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) =>
                SportRecordDetailPage(controller: controller, record: record),
          ),
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        leading: const CircleAvatar(
          backgroundColor: SaydianColors.techBlueSoft,
          foregroundColor: SaydianColors.techBlue,
          child: Icon(Icons.route_rounded),
        ),
        title: Text(
          context.l10n.sportModeName(record.mode),
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
        subtitle: Text(
          '${record.missingMetrics.contains('distanceKm') ? '--' : distance.toStringAsFixed(2)} $distanceUnit · $durationText',
        ),
        trailing: Text(
          record.startedAt == null
              ? '--'
              : DateFormat('HH:mm').format(record.startedAt!.toLocal()),
          style: const TextStyle(color: SaydianColors.muted),
        ),
      ),
    );
  }
}

class SportRecordDetailPage extends StatelessWidget {
  const SportRecordDetailPage({
    required this.controller,
    required this.record,
    super.key,
  });

  final AppController controller;
  final SportRecord record;

  @override
  Widget build(BuildContext context) {
    final duration = Duration(seconds: record.durationSeconds);
    final distance = controller.distanceUnit == '英里'
        ? record.distanceKm * 0.621371
        : record.distanceKm;
    final unit = controller.distanceUnit == '英里'
        ? uiCopy(context, "英里")
        : uiCopy(context, "公里");
    return Scaffold(
      appBar: AppBar(
        actions: [
          RingShareButton(
            controller: controller,
            compact: true,
            snapshot: ringWorkoutSnapshot(context, record),
          ),
        ],
        title: Text(
          context.l10n.workoutDetails(context.l10n.sportModeName(record.mode)),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (record.routePoints.length >= 2)
            SportRoutePreview(
              points: record.routePoints,
              distanceKm: record.distanceKm,
              controller: controller,
            )
          else
            InlineNotice(
              message: devicePromptLabel(
                context,
                context.l10n.workoutRouteMissing,
              ),
              icon: Icons.route_outlined,
              color: SaydianColors.orange,
            ),
          const SizedBox(height: 14),
          Card(
            child: Column(
              children: [
                ListTile(
                  title: Text(context.l10n.workoutDuration),
                  trailing: Text(
                    '${duration.inHours.toString().padLeft(2, '0')}:${duration.inMinutes.remainder(60).toString().padLeft(2, '0')}:${duration.inSeconds.remainder(60).toString().padLeft(2, '0')}',
                  ),
                ),
                const Divider(indent: 16),
                ListTile(
                  title: Text(context.l10n.distance),
                  trailing: Text(
                    record.missingMetrics.contains('distanceKm')
                        ? uiCopy(context, "未收到戒指距离或定位轨迹")
                        : '${distance.toStringAsFixed(2)} $unit',
                  ),
                ),
                if (record.steps > 0) ...[
                  const Divider(indent: 16),
                  ListTile(
                    title: Text(context.l10n.steps),
                    trailing: Text(
                      uiCopy(context, "{p0} 步", parameters: [record.steps]),
                    ),
                  ),
                ],
                if (controller.isMetricAvailableInRelease(
                      HealthMetric.heartRate,
                    ) &&
                    record.heartRate > 0) ...[
                  const Divider(indent: 16),
                  ListTile(
                    title: Text(
                      devicePromptLabel(
                        context,
                        context.l10n.workoutWatchHeartRate,
                      ),
                    ),
                    trailing: Text('${record.heartRate} bpm'),
                  ),
                ],
                if (record.paceSecondsPerKm != null) ...[
                  const Divider(indent: 16),
                  ListTile(
                    title: Text(uiCopy(context, "平均配速")),
                    trailing: Text(
                      _sportPaceLabel(
                        record.durationSeconds,
                        record.distanceKm,
                      ),
                    ),
                  ),
                ],
                if (controller.isMetricAvailableInRelease(
                      HealthMetric.heartRate,
                    ) &&
                    record.heartRateSamples.isNotEmpty) ...[
                  const Divider(indent: 16),
                  ListTile(
                    title: Text(uiCopy(context, "心率记录")),
                    subtitle: Text(
                      record.heartRateSamples
                          .map(
                            (sample) =>
                                '${(sample.elapsedSeconds ~/ 60).toString().padLeft(2, '0')}:${(sample.elapsedSeconds % 60).toString().padLeft(2, '0')}  ${sample.bpm} bpm',
                          )
                          .join(' · '),
                    ),
                  ),
                ],
                if (record.startedAt != null) ...[
                  const Divider(indent: 16),
                  ListTile(
                    title: Text(context.l10n.startTime),
                    trailing: Text(
                      DateFormat(
                        'yyyy-MM-dd HH:mm',
                      ).format(record.startedAt!.toLocal()),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class SportRoutePreview extends StatefulWidget {
  const SportRoutePreview({
    required this.points,
    required this.distanceKm,
    this.controller,
    super.key,
  });

  final List<SportRoutePoint> points;
  final double distanceKm;
  final AppController? controller;

  @override
  State<SportRoutePreview> createState() => _SportRoutePreviewState();
}

class _SportRoutePreviewState extends State<SportRoutePreview> {
  Future<Uint8List?>? _map;
  Timer? _mapRefresh;
  String _requestedRoute = '';

  String get _routeKey => widget.points.isEmpty
      ? ''
      : '${widget.points.length}:${widget.points.last.latitude}:${widget.points.last.longitude}';

  void _loadMap() {
    _requestedRoute = _routeKey;
    final controller = widget.controller;
    final points = List<SportRoutePoint>.unmodifiable(widget.points);
    _map = controller == null
        ? null
        : Future<Uint8List?>.sync(() => controller.loadSportRouteMap(points));
    // A retry can fail before the next frame attaches FutureBuilder. This
    // handles that window without hiding the error from FutureBuilder.
    _map?.ignore();
  }

  @override
  void initState() {
    super.initState();
    _loadMap();
  }

  @override
  void didUpdateWidget(covariant SportRoutePreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      _mapRefresh?.cancel();
      _mapRefresh = null;
      _loadMap();
    } else if (_requestedRoute != _routeKey) {
      // Live GPS mutates the same list. Refresh at a bounded cadence instead
      // of comparing list identity or issuing a map request every timer tick.
      _mapRefresh ??= Timer(const Duration(seconds: 10), () {
        _mapRefresh = null;
        if (mounted) setState(_loadMap);
      });
    }
  }

  @override
  void dispose() {
    _mapRefresh?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _map == null
      ? _content(null, uiCopy(context, "运动轨迹示意"))
      : FutureBuilder<Uint8List?>(
          future: _map,
          builder: (context, snapshot) => _content(
            snapshot.data,
            snapshot.connectionState != ConnectionState.done
                ? uiCopy(context, "正在加载地图")
                : snapshot.hasError || snapshot.data == null
                ? (widget.points.isEmpty
                      ? uiCopy(context, "正在获取运动位置")
                      : widget.points.length >= 2
                      ? uiCopy(context, "地图暂不可用，已显示轨迹")
                      : uiCopy(context, "地图暂不可用，请稍后重试"))
                : uiCopy(context, "地图来源：高德地图"),
          ),
        );

  Widget _content(Uint8List? mapImage, String status) => Card(
    clipBehavior: Clip.antiAlias,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          height: 210,
          width: double.infinity,
          child: mapImage == null
              ? CustomPaint(
                  painter: _RoutePainter(widget.points),
                  child: const SizedBox.expand(),
                )
              : Image.memory(mapImage, fit: BoxFit.contain),
        ),
        Padding(
          padding: const EdgeInsets.all(13),
          child: Text(
            uiCopy(
              context,
              "{p0} 个定位点 · {p1} 公里\n{p2}",
              parameters: [
                widget.points.length,
                widget.distanceKm.toStringAsFixed(2),
                status,
              ],
            ),
            style: const TextStyle(
              color: SaydianColors.muted,
              fontSize: 12,
              height: 1.5,
            ),
          ),
        ),
        if (widget.controller != null && widget.points.isNotEmpty)
          TextButton.icon(
            key: const Key('sport-route-map-retry'),
            onPressed: () => setState(_loadMap),
            icon: const Icon(Icons.refresh),
            label: Text(uiCopy(context, "重新加载地图")),
          ),
      ],
    ),
  );
}

class _RoutePainter extends CustomPainter {
  const _RoutePainter(this.points);

  final List<SportRoutePoint> points;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = const Color(0xFFF0F4F3),
    );
    if (points.length < 2) return;
    final minLat = points.map((point) => point.latitude).reduce(math.min);
    final maxLat = points.map((point) => point.latitude).reduce(math.max);
    final minLng = points.map((point) => point.longitude).reduce(math.min);
    final maxLng = points.map((point) => point.longitude).reduce(math.max);
    final latSpan = math.max(maxLat - minLat, 0.00001);
    final lngSpan = math.max(maxLng - minLng, 0.00001);
    const padding = 24.0;
    final path = Path();
    for (var index = 0; index < points.length; index++) {
      final point = points[index];
      final x =
          padding +
          (point.longitude - minLng) / lngSpan * (size.width - padding * 2);
      final y =
          size.height -
          padding -
          (point.latitude - minLat) / latSpan * (size.height - padding * 2);
      index == 0 ? path.moveTo(x, y) : path.lineTo(x, y);
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = SaydianColors.blue
        ..strokeWidth = 5
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..style = PaintingStyle.stroke,
    );
  }

  @override
  bool shouldRepaint(covariant _RoutePainter oldDelegate) =>
      oldDelegate.points != points;
}
