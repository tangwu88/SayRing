part of '../prototype_pages.dart';

enum RingReminderView { all, sedentary, other }

class DeviceFeaturePage extends StatefulWidget {
  const DeviceFeaturePage({
    required this.controller,
    required this.feature,
    this.reminderView = RingReminderView.all,
    super.key,
  });

  final AppController controller;
  final DeviceFeature feature;
  final RingReminderView reminderView;

  @override
  State<DeviceFeaturePage> createState() => _DeviceFeaturePageState();
}

class _DeviceFeaturePageState extends State<DeviceFeaturePage>
    with WidgetsBindingObserver {
  DeviceScreenSettings? _screen;
  Map<String, Object?> _featureData = const {};
  bool _finding = false;
  Timer? _findResetTimer;
  CameraController? _camera;
  Map<CameraLensDirection, CameraDescription> _cameraLenses = const {};
  CameraLensDirection _preferredCameraDirection = CameraLensDirection.back;
  Future<bool>? _cameraLensSwitch;
  XFile? _lastPhoto;
  String? _cameraMessage;
  bool _takingPhoto = false;
  bool _photoSaved = false;
  bool _cameraRemoteStarted = false;
  bool _cameraRemoteRequested = false;
  bool _cameraInitializing = false;
  bool _cameraSuspending = false;
  bool _cameraResumeAfterSuspend = false;
  bool _cameraPermissionRequesting = false;
  bool _cameraPermissionPermanentlyDenied = false;
  bool _galleryPermissionDenied = false;
  static const _cameraReadRetryDelays = [
    Duration(milliseconds: 500),
    Duration(seconds: 1),
    Duration(seconds: 2),
    Duration(seconds: 4),
    Duration(seconds: 4),
  ];
  Timer? _cameraReadRetryTimer;
  int _cameraGeneration = 0;
  late int _cameraRemoteStopSequence;
  String? _cameraOwner;
  late final CameraRemoteShutterGate _cameraShutterGate;
  XFile? _dialPhoto;
  int _dialTimePosition = 0;
  final DeviceWeatherService _weatherService = DeviceWeatherService();
  final DeviceWatchFaceMarketService _watchFaceMarketService =
      DeviceWatchFaceMarketService();
  bool _weatherRefreshing = false;
  String? _weatherMessage;
  bool _openingWatchFaceMarket = false;
  int _featureReadGeneration = 0;
  int? _gestureStrength;
  bool _gestureWriteUncertain = false;
  String _gestureWriteContext = '';
  bool _gestureRecovering = false;
  bool _gestureRecoveryMayControl = false;
  String? _gestureRecoveryTarget;
  String get _gestureOwnerTarget =>
      '${widget.controller.session?.accountKey}|${widget.controller.isLocalMode}|${widget.controller.connectedDevice?.id}';
  bool get _availableInRelease =>
      !widget.controller.isWellnessOnly ||
      !const {DeviceFeature.healthAssessment}.contains(widget.feature);
  late String _featureContext;
  String get _currentFeatureContext =>
      '${widget.controller.session?.accountKey}|${widget.controller.isLocalMode}|${widget.controller.connectedDevice?.id}|${widget.controller.availabilityFor(widget.feature).isReady}';

  bool get _filteredRingReminders =>
      widget.feature == DeviceFeature.healthReminders &&
      widget.reminderView != RingReminderView.all;

  String _pageTitle(BuildContext context) {
    if (!_filteredRingReminders) {
      return context.l10n.deviceFeatureName(widget.feature);
    }
    final zh = Localizations.localeOf(context).languageCode == 'zh';
    return widget.reminderView == RingReminderView.sedentary
        ? (zh ? '久坐提醒' : 'Sedentary reminder')
        : (zh ? '其他日常提醒' : 'Other daily reminders');
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _featureContext = _currentFeatureContext;
    _cameraRemoteStopSequence = widget.controller.cameraRemoteStopSequence;
    _cameraShutterGate = CameraRemoteShutterGate(
      initialSequence: widget.controller.cameraShutterSequence,
    );
    widget.controller.addListener(_handleControllerEvent);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (widget.controller.connectedDevice?.sdkSource ==
          WearableSdkSource.urion) {
        return;
      }
      if (!mounted ||
          !_availableInRelease ||
          !widget.controller.availabilityFor(widget.feature).isReady) {
        return;
      }
      if (widget.feature == DeviceFeature.screenDisplay) {
        unawaited(_loadScreen());
      } else if (widget.feature == DeviceFeature.healthMonitoring) {
        unawaited(widget.controller.refreshDeviceSettings());
      } else if (widget.feature == DeviceFeature.camera) {
        unawaited(_initializeCamera());
      } else if (widget.feature != DeviceFeature.findWatch) {
        unawaited(_loadFeature());
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.controller.removeListener(_handleControllerEvent);
    _findResetTimer?.cancel();
    _cancelCameraReadRetry();
    _cameraGeneration += 1;
    final camera = _camera;
    _camera = null;
    camera?.removeListener(_handleCameraState);
    _cameraShutterGate.disarm(
      currentSequence: widget.controller.cameraShutterSequence,
    );
    if (_cameraRemoteRequested) {
      unawaited(_stopCameraRemoteIgnoringErrors());
    }
    _cameraRemoteRequested = false;
    _cameraRemoteStarted = false;
    if (camera != null) {
      final lensSwitch = _cameraLensSwitch;
      unawaited(() async {
        await lensSwitch;
        await camera.dispose();
      }());
    }
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (widget.feature == DeviceFeature.camera) {
      _cameraShutterGate.setLifecycleState(
        state,
        currentSequence: widget.controller.cameraShutterSequence,
      );
      if (state == AppLifecycleState.resumed) {
        unawaited(_resumeCamera());
      } else {
        unawaited(_suspendCamera());
      }
      return;
    }
    if (state == AppLifecycleState.resumed &&
        (widget.feature == DeviceFeature.notifications ||
            widget.feature == DeviceFeature.callReminder) &&
        widget.controller.availabilityFor(widget.feature).isReady) {
      unawaited(_loadFeature());
    }
  }

  void _handleControllerEvent() {
    if (!mounted) return;
    final context = _currentFeatureContext;
    if (context != _featureContext) {
      _featureContext = context;
      _featureReadGeneration++;
      _featureData = {};
      _gestureStrength = null;
      if (widget.feature == DeviceFeature.camera) {
        _lastPhoto = null;
        _photoSaved = false;
        _galleryPermissionDenied = false;
        unawaited(_suspendCamera(message: uiCopy(context, "连接已改变，请重新打开相机")));
        return;
      }
      if ((widget.feature == DeviceFeature.gestureControl ||
              widget.feature == DeviceFeature.callReminder) &&
          widget.controller.availabilityFor(widget.feature).isReady) {
        unawaited(_loadFeature());
      }
    }
    if (widget.feature == DeviceFeature.findWatch &&
        !widget.controller.availabilityFor(widget.feature).isReady &&
        _finding) {
      _findResetTimer?.cancel();
      setState(() => _finding = false);
    }
    if (widget.feature == DeviceFeature.camera) {
      if (_cameraRemoteStopSequence !=
          widget.controller.cameraRemoteStopSequence) {
        _cameraRemoteStopSequence = widget.controller.cameraRemoteStopSequence;
        _cancelCameraReadRetry();
        _cameraRemoteStarted = false;
        _cameraShutterGate.disarm(
          currentSequence: widget.controller.cameraShutterSequence,
        );
        setState(() => _cameraMessage = uiCopy(context, "遥控已停止，可点击手机快门"));
      }
      final availability = widget.controller.availabilityFor(widget.feature);
      if (!availability.isReady) {
        _cameraShutterGate.disarm(
          currentSequence: widget.controller.cameraShutterSequence,
        );
        if (_camera != null || _cameraRemoteStarted || _cameraInitializing) {
          unawaited(_suspendCamera(message: uiCopy(context, "戒指已断开，请重新连接后使用")));
        }
        return;
      }
      if (_camera == null &&
          !_cameraInitializing &&
          !_cameraSuspending &&
          WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
        unawaited(_resumeCamera());
      }
      final sequence = widget.controller.cameraShutterSequence;
      if (_cameraShutterGate.shouldCapture(
        sequence: sequence,
        now: DateTime.now(),
      )) {
        unawaited(_takePhoto());
      }
    }
    final latest = widget.controller.deviceFeatureData[widget.feature];
    final progress = latest?['progress'];
    if (progress != null && progress != _featureData['progress']) {
      setState(() => _featureData = {..._featureData, 'progress': progress});
    }
  }

  Future<void> _recoverGestureConnection() async {
    if (!mounted ||
        _gestureRecovering ||
        ModalRoute.of(context)?.isCurrent != true ||
        !widget.controller.canRecoverGestureControlConnection) {
      return;
    }
    final owner = widget.controller.session?.accountKey;
    final local = widget.controller.isLocalMode;
    final target = widget.controller.connectedDevice?.id;
    setState(() {
      _gestureRecovering = true;
      _gestureRecoveryMayControl = true;
      _gestureRecoveryTarget = _gestureOwnerTarget;
    });
    try {
      // The old command cannot safely be replayed: only recover the exact
      // saved connection, then read its state without selecting any scene.
      await widget.controller.reconnectDevice();
      if (mounted &&
          owner == widget.controller.session?.accountKey &&
          local == widget.controller.isLocalMode &&
          target == widget.controller.connectedDevice?.id &&
          widget.controller.availabilityFor(widget.feature).isReady) {
        await _loadFeature();
      }
    } catch (_) {
      if (mounted &&
          owner == widget.controller.session?.accountKey &&
          local == widget.controller.isLocalMode &&
          target == widget.controller.connectedDevice?.id) {
        setState(
          () => _featureData = {
            'requiresReconnect': true,
            'errorMessage': uiCopy(context, "控制连接暂未准备好，可点击恢复控制重试"),
          },
        );
      }
    } finally {
      if (mounted) setState(() => _gestureRecovering = false);
    }
  }

  Future<void> _loadFeature() async {
    if (!_availableInRelease) return;
    _gestureStrength = null;
    final generation = ++_featureReadGeneration;
    final context = _currentFeatureContext;
    final value = await widget.controller.readDeviceFeature(widget.feature);
    if (mounted &&
        generation == _featureReadGeneration &&
        context == _currentFeatureContext &&
        (value.isNotEmpty ||
            widget.feature == DeviceFeature.gestureControl ||
            widget.feature == DeviceFeature.callReminder)) {
      setState(() => _featureData = value);
      if (widget.feature == DeviceFeature.watchFaces) {
        unawaited(_enrichWatchFacePreviews(value));
      }
    }
  }

  Future<void> _enrichWatchFacePreviews(Map<String, Object?> source) async {
    try {
      final profile = DeviceWatchFaceMarketProfile.fromMap(
        await widget.controller.readWatchFaceProfile(),
      );
      if (!profile.matchesDevice(widget.controller.connectedDevice?.id)) return;
      final catalogue = widget.controller.usesNativeWatchFaceMarket
          ? (await widget.controller.readNativeWatchFaceCatalog())
                .map(DeviceWatchFaceMarketItem.fromNative)
                .where(
                  (item) =>
                      item.available &&
                      item.dialShape == profile.dialShape &&
                      item.binProtocol == profile.binProtocol,
                )
                .take(200)
                .toList(growable: false)
          : await _watchFaceMarketService.loadIndex(profile: profile);
      final rawItems = source['items'];
      if (rawItems is! List) return;
      final enriched = rawItems
          .whereType<Map>()
          .map((raw) {
            final face = raw.map((key, value) => MapEntry('$key', value));
            final existingPreview = _watchFaceMarketService
                .hasUsablePreviewReference(face);
            if (existingPreview) return face;
            final installedPath =
                [face['path'], face['id'], face['filePath'], face['name']]
                    .map((value) => '${value ?? ''}'.trim())
                    .firstWhere((value) => value.isNotEmpty, orElse: () => '');
            final match = _watchFaceMarketService.matchInstalledPath(
              installedPath,
              catalogue,
            );
            return match == null
                ? face
                : {...face, 'previewUrl': match.previewUrl.toString()};
          })
          .toList(growable: false);
      if (mounted &&
          profile.matchesDevice(widget.controller.connectedDevice?.id)) {
        setState(() => _featureData = {...source, 'items': enriched});
      }
    } catch (_) {
      // Installed faces remain usable when the online index is unavailable.
    }
  }

  Future<void> _loadScreen() async {
    final value = await widget.controller.readDeviceFeature(widget.feature);
    if (mounted && value.isNotEmpty) {
      setState(() => _screen = DeviceScreenSettings.fromMap(value));
    }
  }

  Future<void> _saveScreen() async {
    final screen = _screen;
    if (screen == null) return;
    final saved = await widget.controller.writeDeviceFeature(
      widget.feature,
      screen.toMap(),
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          saved
              ? uiCopy(context, "屏幕设置已保存")
              : uiCopy(context, "屏幕设置保存失败，请稍后重试"),
        ),
      ),
    );
  }

  Future<bool> _saveFeature(
    Map<String, Object?> values,
    String successMessage, {
    bool reload = true,
  }) async {
    final contextKey = _currentFeatureContext;
    if (widget.feature == DeviceFeature.gestureControl) {
      setState(() {
        _featureData = {};
        _gestureWriteUncertain = true;
        _gestureWriteContext = contextKey;
      });
    }
    final saved = await widget.controller.writeDeviceFeature(widget.feature, {
      ...values,
      if (_featureData['snapshotRevision'] is String)
        'snapshotRevision': _featureData['snapshotRevision'],
    });
    if (!mounted || contextKey != _currentFeatureContext) return false;
    if (widget.feature == DeviceFeature.gestureControl) {
      setState(() {
        _gestureWriteUncertain = !saved;
        if (saved) _gestureRecoveryMayControl = false;
      });
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          saved
              ? successMessage
              : widget.controller.errorMessage ?? uiCopy(context, "保存失败，请稍后重试"),
        ),
      ),
    );
    final gestureFailure =
        widget.feature == DeviceFeature.gestureControl && !saved
        ? widget.controller.deviceFeatureData[DeviceFeature.gestureControl]
        : null;
    if (gestureFailure?['requiresReconnect'] == true) {
      setState(() => _featureData = Map<String, Object?>.of(gestureFailure!));
    } else if (reload &&
        (saved || widget.feature == DeviceFeature.gestureControl)) {
      await _loadFeature();
    }
    return saved;
  }

  Future<void> _initializeCamera() async {
    if (_cameraInitializing ||
        _cameraSuspending ||
        _cameraPermissionRequesting ||
        _camera != null) {
      return;
    }
    final lifecycleState = WidgetsBinding.instance.lifecycleState;
    if (lifecycleState != null && lifecycleState != AppLifecycleState.resumed) {
      return;
    }
    if (defaultTargetPlatform == TargetPlatform.android) {
      _cameraPermissionRequesting = true;
      try {
        var status = await Permission.camera.status;
        if (!status.isGranted) status = await Permission.camera.request();
        if (!mounted) return;
        _cameraPermissionPermanentlyDenied = status.isPermanentlyDenied;
        if (!status.isGranted) {
          setState(() {
            _cameraMessage = status.isPermanentlyDenied
                ? uiCopy(context, "相机权限已关闭，请在系统设置中开启")
                : uiCopy(context, "允许相机权限后使用");
          });
          return;
        }
      } on PlatformException {
        if (!mounted) return;
        setState(() => _cameraMessage = uiCopy(context, "无法读取相机权限，请稍后重试"));
        return;
      } finally {
        _cameraPermissionRequesting = false;
      }
      if (WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
        return;
      }
    }
    _cameraInitializing = true;
    _cameraPermissionPermanentlyDenied = false;
    final generation = ++_cameraGeneration;
    try {
      final cameras = await availableCameras();
      if (cameras.isEmpty) {
        if (mounted) {
          setState(() => _cameraMessage = uiCopy(context, "手机没有可用的相机"));
        }
        return;
      }
      final lenses = <CameraLensDirection, CameraDescription>{};
      for (final lens in cameras) {
        lenses.putIfAbsent(lens.lensDirection, () => lens);
      }
      final selected =
          lenses[_preferredCameraDirection] ??
          lenses[CameraLensDirection.back] ??
          cameras.first;
      final controller = CameraController(
        selected,
        ResolutionPreset.high,
        enableAudio: false,
      );
      await controller.initialize();
      if (!mounted ||
          generation != _cameraGeneration ||
          WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
        await controller.dispose();
        return;
      }
      _camera = controller;
      _cameraLenses = lenses;
      _preferredCameraDirection = selected.lensDirection;
      controller.addListener(_handleCameraState);
      _handleCameraState();
      if (controller.value.hasError) return;
      final owner = _currentFeatureContext;
      _cameraOwner = owner;
      await _startCameraRemote(
        controller,
        generation,
        owner,
        _cameraRemoteStopSequence,
      );
    } on CameraException catch (error) {
      if (!mounted) return;
      setState(() {
        _cameraPermissionPermanentlyDenied =
            error.code == 'CameraAccessDeniedWithoutPrompt';
        _cameraMessage = switch (error.code) {
          'CameraAccessDenied' => uiCopy(context, "允许相机权限后使用"),
          'CameraAccessDeniedWithoutPrompt' => uiCopy(
            context,
            "相机权限已关闭，请在系统设置中允许 Say Ring 使用相机",
          ),
          'CameraAccessRestricted' => uiCopy(
            context,
            "相机受到系统限制，请检查屏幕使用时间或设备管理设置",
          ),
          _ => uiCopy(context, "手机相机暂时无法使用，请稍后重试"),
        };
      });
    } catch (_) {
      if (mounted) {
        setState(() => _cameraMessage = uiCopy(context, "手机相机暂时无法使用，请稍后重试"));
      }
    } finally {
      if (generation == _cameraGeneration) _cameraInitializing = false;
    }
  }

  CameraDescription? _otherCamera(CameraController camera) =>
      _cameraLenses[camera.description.lensDirection ==
              CameraLensDirection.front
          ? CameraLensDirection.back
          : CameraLensDirection.front];

  Future<void> _switchCamera() async {
    final camera = _camera;
    if (camera == null ||
        _takingPhoto ||
        _cameraInitializing ||
        _cameraSuspending ||
        _cameraLensSwitch != null) {
      return;
    }
    final next = _otherCamera(camera);
    if (next == null) return;
    final generation = _cameraGeneration;
    final owner = _currentFeatureContext;
    _cameraShutterGate.disarm(
      currentSequence: widget.controller.cameraShutterSequence,
    );
    final lensSwitch = () async {
      try {
        await camera.setDescription(next);
        return !camera.value.hasError;
      } catch (_) {
        return false;
      }
    }();
    setState(() => _cameraLensSwitch = lensSwitch);
    final switched = await lensSwitch;
    if (identical(_cameraLensSwitch, lensSwitch)) _cameraLensSwitch = null;
    if (!mounted ||
        generation != _cameraGeneration ||
        owner != _currentFeatureContext ||
        !identical(_camera, camera)) {
      return;
    }
    if (!switched) {
      await _suspendCamera(message: uiCopy(context, "摄像头切换失败，请重试"));
      return;
    }
    setState(() => _preferredCameraDirection = next.lensDirection);
    if (_cameraRemoteStarted) {
      _cameraShutterGate.arm(
        now: DateTime.now(),
        currentSequence: widget.controller.cameraShutterSequence,
      );
    }
  }

  void _cancelCameraReadRetry() {
    _cameraReadRetryTimer?.cancel();
    _cameraReadRetryTimer = null;
  }

  Future<void> _startCameraRemote(
    CameraController camera,
    int generation,
    String owner,
    int stopSequence, {
    int retry = 0,
  }) async {
    bool isCurrent() =>
        mounted &&
        generation == _cameraGeneration &&
        identical(camera, _camera) &&
        owner == _currentFeatureContext &&
        stopSequence == _cameraRemoteStopSequence &&
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
    if (!isCurrent() || camera.value.hasError) return;
    // 未收到回执时，关闭页面仍要尝试退出原戒指的遥控模式。
    _cameraRemoteRequested = true;
    final outcome = await widget.controller.startCameraRemote();
    if (!isCurrent()) return;
    if (camera.value.hasError) {
      _handleCameraState();
      return;
    }
    if (outcome == DeviceActionOutcome.retryableCameraReadBusy) {
      // 开启指令尚未发送。保留手机预览，待戒指读完后再试，无需先发退出指令。
      _cameraRemoteRequested = false;
      if (retry < _cameraReadRetryDelays.length) {
        _cameraReadRetryTimer = Timer(_cameraReadRetryDelays[retry], () {
          _cameraReadRetryTimer = null;
          unawaited(
            _startCameraRemote(
              camera,
              generation,
              owner,
              stopSequence,
              retry: retry + 1,
            ),
          );
        });
        setState(() => _cameraMessage = uiCopy(context, "正在等待读取完成，可先使用手机快门"));
        return;
      }
    }
    final started = outcome == DeviceActionOutcome.succeeded;
    setState(() {
      _cameraRemoteStarted = started;
      _cameraMessage = started
          ? uiCopy(context, "按戒指说明双击或晃动，即可拍照。")
          : widget.controller.errorMessage ?? uiCopy(context, "戒指相机遥控暂时无法开启");
    });
    if (started) {
      _cameraShutterGate.arm(
        now: DateTime.now(),
        currentSequence: widget.controller.cameraShutterSequence,
      );
    } else {
      _cameraShutterGate.disarm(
        currentSequence: widget.controller.cameraShutterSequence,
      );
    }
  }

  Future<void> _retryCamera() async {
    if (_cameraPermissionPermanentlyDenied) {
      await openAppSettings();
      return;
    }
    if (_camera != null && !_cameraRemoteStarted) {
      await _suspendCamera(message: uiCopy(context, "正在重新开启相机遥控"));
    }
    if (mounted) setState(() => _cameraMessage = null);
    await _initializeCamera();
  }

  Future<void> _suspendCamera({String message = '返回 App 后将重新打开相机'}) async {
    if (widget.feature != DeviceFeature.camera) return;
    if (_cameraSuspending) return;
    _cancelCameraReadRetry();
    _cameraSuspending = true;
    _cameraResumeAfterSuspend = false;
    final contextKey = _currentFeatureContext;
    final generation = ++_cameraGeneration;
    _cameraInitializing = false;
    final camera = _camera;
    final lensSwitch = _cameraLensSwitch;
    final shouldStopRemote = _cameraRemoteRequested;
    _camera = null;
    _cameraRemoteRequested = false;
    _cameraRemoteStarted = false;
    _cameraShutterGate.disarm(
      currentSequence: widget.controller.cameraShutterSequence,
    );
    camera?.removeListener(_handleCameraState);
    if (mounted) {
      setState(() => _cameraMessage = message);
    }
    var resumeAfterSuspend = false;
    try {
      if (shouldStopRemote) {
        await _stopCameraRemoteIgnoringErrors();
      }
      await lensSwitch;
      await camera?.dispose();
    } finally {
      _cameraSuspending = false;
      resumeAfterSuspend = _cameraResumeAfterSuspend;
      _cameraResumeAfterSuspend = false;
    }
    if (!mounted || generation != _cameraGeneration) return;
    if (resumeAfterSuspend &&
        contextKey == _currentFeatureContext &&
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed &&
        widget.controller.availabilityFor(widget.feature).isReady) {
      unawaited(_resumeCamera());
    }
  }

  Future<void> _resumeCamera() async {
    if (!mounted || widget.feature != DeviceFeature.camera) return;
    if (_cameraSuspending) {
      _cameraResumeAfterSuspend = true;
      return;
    }
    _cameraShutterGate.setLifecycleState(
      AppLifecycleState.resumed,
      currentSequence: widget.controller.cameraShutterSequence,
    );
    if (!widget.controller.availabilityFor(widget.feature).isReady) {
      if (mounted) {
        setState(() => _cameraMessage = uiCopy(context, "戒指已断开，请重新连接后使用"));
      }
      return;
    }
    await _initializeCamera();
  }

  Future<void> _stopCameraRemoteIgnoringErrors() async {
    final controller = widget.controller;
    final owner = _cameraOwner;
    _cameraOwner = null;
    // `dispose` runs while Flutter has the element tree locked. The controller
    // publishes its busy state synchronously, so defer that notification to
    // the next event turn instead of rebuilding listeners during unmount.
    await Future<void>.delayed(Duration.zero);
    if (owner == null || owner != _currentFeatureContext) return;
    try {
      await controller.triggerDeviceAction(
        DeviceFeature.camera,
        enabled: false,
      );
    } catch (_) {
      // The foreground gate still prevents background callbacks from taking a
      // photo when the watch command cannot be stopped immediately.
    }
  }

  void _handleCameraState() {
    final camera = _camera;
    if (!mounted ||
        camera == null ||
        _cameraLensSwitch != null ||
        !camera.value.hasError) {
      return;
    }
    final description = camera.value.errorDescription?.trim() ?? '';
    final message = description.toLowerCase().contains('disabled')
        ? uiCopy(context, "相机已被系统策略停用，请在系统设置中开启相机后重试")
        : uiCopy(context, "手机相机暂时无法使用，请检查相机权限或系统设置");
    if (_cameraMessage == message) return;
    _cancelCameraReadRetry();
    final shouldStopRemote = _cameraRemoteStarted;
    setState(() {
      _cameraMessage = message;
      _cameraRemoteStarted = false;
    });
    _cameraShutterGate.disarm(
      currentSequence: widget.controller.cameraShutterSequence,
    );
    if (shouldStopRemote) {
      unawaited(
        widget.controller.triggerDeviceAction(
          DeviceFeature.camera,
          enabled: false,
        ),
      );
    }
  }

  Future<void> _takePhoto() async {
    final camera = _camera;
    if (camera == null ||
        !camera.value.isInitialized ||
        camera.value.hasError ||
        _cameraLensSwitch != null ||
        _takingPhoto) {
      return;
    }
    final context = _currentFeatureContext;
    bool isCurrent() => mounted && context == _currentFeatureContext;
    setState(() => _takingPhoto = true);
    try {
      final photo = await camera.takePicture();
      if (!isCurrent()) return;
      if (isCurrent()) {
        setState(() {
          _lastPhoto = photo;
          _photoSaved = false;
        });
      }
      await _savePhoto(photo);
      if (isCurrent()) {
        setState(() {
          _lastPhoto = photo;
          _photoSaved = true;
          _galleryPermissionDenied = false;
          _cameraMessage = uiCopy(context, "照片已保存到手机相册");
        });
      }
    } on CameraException {
      if (isCurrent()) {
        setState(() => _cameraMessage = uiCopy(context, "未能拍照，请重试"));
      }
    } on PlatformException catch (error) {
      if (isCurrent()) {
        setState(() {
          _galleryPermissionDenied = error.code == 'PHOTO_PERMISSION_DENIED';
          _cameraMessage = _galleryPermissionDenied
              ? uiCopy(context, "请在系统设置中允许添加照片")
              : uiCopy(context, "照片未保存，请重试");
        });
      }
    } catch (_) {
      if (isCurrent()) {
        setState(() => _cameraMessage = uiCopy(context, "照片未保存，请重试保存这张照片"));
      }
    } finally {
      if (mounted) setState(() => _takingPhoto = false);
    }
  }

  Future<void> _savePhoto(XFile photo) async {
    await const CameraPhotoSaver().save(
      await photo.readAsBytes(),
      'say-ring-camera-${photo.name.replaceAll(RegExp(r"[^0-9A-Za-z._-]"), "_")}.jpg',
    );
  }

  Future<void> _retryPhotoSave() async {
    final photo = _lastPhoto;
    if (photo == null || _takingPhoto) return;
    final context = _currentFeatureContext;
    bool isCurrent() =>
        mounted &&
        context == _currentFeatureContext &&
        identical(photo, _lastPhoto);
    setState(() => _takingPhoto = true);
    try {
      await _savePhoto(photo);
      if (isCurrent()) {
        setState(() {
          _photoSaved = true;
          _galleryPermissionDenied = false;
          _cameraMessage = uiCopy(context, "照片已保存到手机相册");
        });
      }
    } catch (_) {
      if (isCurrent()) {
        setState(
          () => _cameraMessage = uiCopy(context, "照片仍未保存，请检查相册权限或空间后重试"),
        );
      }
    } finally {
      if (mounted) setState(() => _takingPhoto = false);
    }
  }

  Future<void> _toggleFind() async {
    final source = widget.controller.connectedDevice?.sdkSource;
    final isOneShot =
        source == WearableSdkSource.yucheng ||
        (source == WearableSdkSource.coolwear &&
            defaultTargetPlatform != TargetPlatform.iOS);
    if (isOneShot && _finding) return;
    final next = isOneShot || !_finding;
    final success = await widget.controller.triggerDeviceAction(
      widget.feature,
      enabled: next,
    );
    if (!mounted) return;
    if (success) {
      setState(() => _finding = next);
      if (isOneShot) {
        _findResetTimer?.cancel();
        _findResetTimer = Timer(const Duration(seconds: 6), () {
          if (mounted) setState(() => _finding = false);
        });
      }
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          success
              ? ({
                      WearableSdkSource.coolwear,
                      WearableSdkSource.qring,
                    }.contains(source)
                    ? (next
                          ? uiCopy(context, "查找指令已发送")
                          : uiCopy(context, "停止指令已发送"))
                    : (isOneShot
                          ? uiCopy(context, "已发送查找指令，请留意戒指振动")
                          : (next
                                ? uiCopy(context, "戒指正在响铃或振动")
                                : uiCopy(context, "已停止查找"))))
              : widget.controller.errorMessage ?? uiCopy(context, "暂时无法查找戒指"),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.controller.connectedDevice?.sdkSource ==
        WearableSdkSource.urion) {
      return U19DevicePage(
        controller: widget.controller,
        feature: widget.feature,
      );
    }
    if (!_availableInRelease) return const WellnessReleaseUnavailablePage();
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final availability = widget.controller.availabilityFor(widget.feature);
        final busy = widget.controller.deviceFeatureBusy.contains(
          widget.feature,
        );
        return Scaffold(
          appBar: AppBar(title: Text(_pageTitle(context))),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (widget.feature == DeviceFeature.gestureControl &&
                  defaultTargetPlatform == TargetPlatform.android) ...[
                OutlinedButton.icon(
                  key: const ValueKey('gesture-bluetooth-settings'),
                  onPressed: () async {
                    try {
                      await openBluetoothControlSettings();
                    } catch (_) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              uiCopy(context, "请打开手机系统设置→蓝牙，暂时断开戒指"),
                            ),
                          ),
                        );
                      }
                    }
                  },
                  icon: const Icon(Icons.bluetooth_disabled_rounded),
                  label: Text(uiCopy(context, "误触时打开蓝牙设置")),
                ),
                Text(
                  uiCopy(context, "连接中断不一定会停止手机控制。发生误触时，可先在系统蓝牙中断开戒指；无需解绑。"),
                  style: TextStyle(fontSize: 13, color: SaydianColors.muted),
                ),
                const SizedBox(height: 12),
              ],
              if ((widget.feature != DeviceFeature.gestureControl &&
                      widget.feature != DeviceFeature.camera &&
                      !_filteredRingReminders) ||
                  (!availability.isReady && !_gestureRecovering)) ...[
                _DeviceFeatureHeader(
                  feature: widget.feature,
                  device: widget.controller.connectedDevice,
                ),
                const SizedBox(height: 14),
              ],
              if (!availability.isReady && _gestureRecovering)
                FeatureStateCard(
                  message: uiCopy(context, "正在准备手势控制"),
                  detail: uiCopy(context, "正在恢复当前戒指的控制连接，请保持戒指靠近手机。"),
                  icon: Icons.bluetooth_connected_rounded,
                )
              else if (!availability.isReady)
                FeatureStateCard(
                  message: availability.message,
                  detail: _deviceFeatureDescription(widget.feature),
                  icon: _deviceFeatureIcon(widget.feature),
                )
              else if (widget.feature == DeviceFeature.findWatch)
                _FindWatchPanel(
                  finding: _finding,
                  busy: busy,
                  supportsStop:
                      !{
                        WearableSdkSource.yucheng,
                        WearableSdkSource.coolwear,
                      }.contains(
                        widget.controller.connectedDevice?.sdkSource,
                      ) ||
                      (widget.controller.connectedDevice?.sdkSource ==
                              WearableSdkSource.coolwear &&
                          defaultTargetPlatform == TargetPlatform.iOS),
                  commandOnly: {
                    WearableSdkSource.coolwear,
                    WearableSdkSource.qring,
                  }.contains(widget.controller.connectedDevice?.sdkSource),
                  onPressed: _toggleFind,
                )
              else if (widget.feature == DeviceFeature.screenDisplay)
                _ScreenSettingsPanel(
                  settings: _screen,
                  busy: busy,
                  onReload: _loadScreen,
                  onChanged: (value) => setState(() => _screen = value),
                  onSave: _saveScreen,
                )
              else
                _buildReadyContent(busy),
            ],
          ),
        );
      },
    );
  }

  Widget _buildReadyContent(bool busy) => switch (widget.feature) {
    DeviceFeature.watchFaces => _buildWatchFacesPanel(busy),
    DeviceFeature.photoWatchFace => _buildPhotoWatchFacePanel(busy),
    DeviceFeature.camera => _buildCameraPanel(),
    DeviceFeature.gestureControl => _buildGesturePanel(busy),
    DeviceFeature.callReminder => _buildCallReminderPanel(busy),
    DeviceFeature.phoneCalls => _buildPhoneCallsPanel(busy),
    DeviceFeature.contacts => _buildContactsPanel(busy),
    DeviceFeature.notifications => _buildNotificationsPanel(busy),
    DeviceFeature.alarms => _buildAlarmsPanel(busy),
    DeviceFeature.weather => _buildWeatherPanel(busy),
    DeviceFeature.worldClock => _buildWorldClocksPanel(busy),
    DeviceFeature.healthReminders => _buildHealthRemindersPanel(busy),
    DeviceFeature.healthAssessment => _buildHealthAssessmentPanel(busy),
    DeviceFeature.healthMonitoring => _buildHealthMonitoringPanel(),
    _ => FeatureStateCard(
      message: uiCopy(context, "当前戒指暂不支持在 App 中设置"),
      detail: _deviceFeatureDescription(widget.feature),
      icon: _deviceFeatureIcon(widget.feature),
    ),
  };

  Widget _buildGesturePanel(bool busy) {
    final qring =
        widget.controller.connectedDevice?.sdkSource == WearableSdkSource.qring;
    final rawModes = _featureData['availableModes'];
    final available = rawModes is List
        ? rawModes.whereType<int>().toSet()
        : <int>{};
    final ready = !qring || _featureData['readbackVerified'] == true;
    final reconnect = _featureData['requiresReconnect'] == true;
    final autoRecovery =
        reconnect &&
        defaultTargetPlatform == TargetPlatform.android &&
        widget.controller.connectedDevice?.sdkSource ==
            WearableSdkSource.coolwear;
    final waitingForIdle =
        (autoRecovery ||
            (defaultTargetPlatform == TargetPlatform.android &&
                widget.controller.connectedDevice?.sdkSource ==
                    WearableSdkSource.coolwear &&
                widget.controller.isDeviceHistorySyncing)) &&
        !_gestureRecovering &&
        widget.controller.isGestureControlRecoveryBusy;
    final confirmedMode = _featureData['confirmedMode'];
    return RingGesturePanel(
      availableModes: qring
          ? (ready ? available : <int>{})
          : {0, 1, 2, 3, 4, 5},
      confirmedMode: confirmedMode is int ? confirmedMode : null,
      ready: ready,
      busy: busy || _gestureRecovering || waitingForIdle,
      preparingControl: _gestureRecovering,
      waitingForIdle: waitingForIdle,
      syncingData: waitingForIdle && widget.controller.isDeviceHistorySyncing,
      requiresReconnect: reconnect,
      readbackConfirmed: qring && ready,
      tapControl: qring && ready && _featureData['touch'] == false,
      error:
          autoRecovery &&
              !widget.controller.canRecoverGestureControlConnection &&
              !waitingForIdle &&
              !_gestureRecovering
          ? (widget.controller.isRingInitializationPending
                ? uiCopy(context, "设备准备尚未完成，请回设备页查看状态")
                : uiCopy(context, "请在设备页确认当前戒指后重试"))
          : _featureData['errorMessage'] as String? ??
                widget.controller.errorMessage,
      uncertainControl:
          (_gestureWriteUncertain &&
              _gestureWriteContext == _currentFeatureContext) ||
          (_gestureRecoveryMayControl &&
              _gestureRecoveryTarget == _gestureOwnerTarget &&
              confirmedMode == null),
      onStop: qring && defaultTargetPlatform == TargetPlatform.android
          ? () => _saveFeature({
              'mode': 0,
              'stopControl': true,
              if (_gestureStrength != null) 'strength': _gestureStrength,
            }, uiCopy(context, "关闭指令已确认并读回"))
          : null,
      needsStrength:
          qring &&
          ready &&
          _featureData['touch'] == false &&
          _featureData['strength'] == 0,
      selectedStrength: _gestureStrength,
      onStrengthChanged: (value) => setState(() => _gestureStrength = value),
      onRefresh: _loadFeature,
      onReconnect: autoRecovery
          ? (widget.controller.canRecoverGestureControlConnection
                ? _recoverGestureConnection
                : null)
          : widget.controller.reconnectDevice,
      onSelect: (mode) => _saveFeature({
        'mode': mode,
        if (qring) 'expectedMode': _featureData['rawMode'],
        if (qring && _gestureStrength != null) 'strength': _gestureStrength,
      }, qring ? uiCopy(context, "手势模式已保存") : uiCopy(context, "戒指已收到设置")),
    );
  }

  Widget _buildRingReminderSwitch(bool busy, {required bool call}) {
    final key = call ? 'incomingCall' : 'enabled';
    final title = call ? uiCopy(context, "来电提醒") : uiCopy(context, "消息提醒");
    final connectionOnly = _featureData['reminderStyle'] == 'connection';
    final known = _featureData[key] is bool;
    if (!known && !connectionOnly) return _loadingCard(busy, title);
    final authorized = _featureData['systemNotificationAuthorized'] == true;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          child: !known
              ? Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(uiCopy(context, "当前提醒状态未知，请选择是否开启。")),
                      const SizedBox(height: 12),
                      for (final enabled in [true, false])
                        TextButton(
                          onPressed: busy
                              ? null
                              : () => _saveFeature({
                                  'enabled': enabled,
                                }, uiCopy(context, "设备已确认提醒指令")),
                          child: Text(
                            enabled
                                ? uiCopy(context, "开启提醒")
                                : uiCopy(context, "关闭提醒"),
                          ),
                        ),
                    ],
                  ),
                )
              : SwitchListTile(
                  title: Text(title),
                  subtitle: Text(uiCopy(context, "让戒指振动或亮灯")),
                  value: _featureData[key] == true,
                  onChanged: busy
                      ? null
                      : (value) => _saveFeature(
                          {..._featureData, key: value},
                          connectionOnly
                              ? uiCopy(context, "设备已确认提醒指令")
                              : uiCopy(context, "设备提醒设置已确认"),
                        ),
                ),
        ),
        const SizedBox(height: 12),
        if (connectionOnly) ...[
          Text(uiCopy(context, "此设备未提供当前状态读取。仅显示本次连接内已确认的指令。")),
          const SizedBox(height: 8),
        ],
        Text(
          authorized
              ? uiCopy(context, "系统蓝牙通知授权已允许")
              : uiCopy(context, "系统蓝牙通知授权尚未允许"),
        ),
        const SizedBox(height: 8),
        Text(
          uiCopy(context, "请在手机设置 → 蓝牙 → 当前设备中允许共享系统通知。实际提醒还受应用通知权限和勿扰设置影响。"),
          style: TextStyle(color: SaydianColors.muted, fontSize: 14),
        ),
      ],
    );
  }

  Widget _buildCallReminderPanel(bool busy) {
    if (_featureData['reminderStyle'] == 'phoneRelay') {
      return _buildNotificationsPanel(busy);
    }
    if (_featureData.isEmpty) {
      return _loadingCard(busy, uiCopy(context, "来电提醒"));
    }
    return Card(
      child: Column(
        children: [
          _featureSwitch(
            title: uiCopy(context, "来电提醒"),
            subtitle: uiCopy(context, "在戒指提醒手机来电"),
            keyName: 'incomingCall',
            busy: busy,
          ),
          ListTile(
            title: Text(
              _featureData['systemNotificationAuthorized'] == true
                  ? uiCopy(context, "蓝牙通知已授权")
                  : uiCopy(context, "蓝牙通知未授权"),
            ),
            subtitle: Text(uiCopy(context, "在 iPhone 设置 → 蓝牙 → 戒指中允许共享系统通知。")),
            trailing: TextButton(
              onPressed: busy ? null : _loadFeature,
              child: Text(uiCopy(context, "刷新")),
            ),
          ),
        ],
      ),
    );
  }

  List<Map<String, Object?>> get _items {
    final raw = _featureData['items'];
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((item) => item.map((key, value) => MapEntry('$key', value)))
        .toList();
  }

  Widget _loadingCard(bool busy, String label) => FeatureStateCard(
    message: busy
        ? uiCopy(context, "正在读取{p0}", parameters: [label])
        : uiCopy(context, "暂时未读取到{p0}", parameters: [label]),
    detail: uiCopy(context, "请保持戒指靠近手机后重试。"),
    icon: _deviceFeatureIcon(widget.feature),
    actionLabel: busy ? null : uiCopy(context, "重新读取"),
    onAction: busy ? null : _loadFeature,
  );

  Widget _installedFaceTile(Map<String, Object?> face, bool busy) {
    final current = face['isCurrent'] == true;
    final name = Text('${face['name'] ?? uiCopy(context, "戒指显示样式")}');
    final status = Text(current ? '当前使用' : '${face['status'] ?? '戒指显示样式'}');
    final action = current
        ? const Icon(Icons.check_circle_rounded, color: SaydianColors.green)
        : TextButton(
            onPressed: busy ? null : () => _switchWatchFace(face),
            child: Text(context.l10n.useSelectedWatchFace),
          );
    if (MediaQuery.textScalerOf(context).scale(16) > 22) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                if (DeviceWatchFaceMarketService.findUsablePreviewReference(
                      face,
                    ) !=
                    null) ...[
                  _WatchFaceThumbnail(face: face),
                  const SizedBox(width: 12),
                ],
                Expanded(child: name),
              ],
            ),
            status,
            Align(alignment: Alignment.centerRight, child: action),
          ],
        ),
      );
    }
    return ListTile(
      minLeadingWidth: 64,
      leading: _WatchFaceThumbnail(face: face),
      title: name,
      subtitle: status,
      trailing: action,
    );
  }

  Widget _buildWatchFacesPanel(bool busy) {
    final noLocalData = _featureData.isEmpty;
    final faces = _items;
    final progress = (_featureData['progress'] as num?)?.toInt();
    final onlineMarketSupported = _featureData['onlineMarketSupported'] == true;
    return Column(
      children: [
        if (onlineMarketSupported) ...[
          Card(
            color: SaydianColors.brandRedSoft,
            child: ListTile(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 18,
                vertical: 6,
              ),
              leading: const Icon(
                Icons.watch_rounded,
                color: SaydianColors.brandRed,
                size: 34,
              ),
              title: Text(
                context.l10n.watchFaceShop,
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: busy || _openingWatchFaceMarket
                  ? null
                  : _openWatchFaceMarket,
            ),
          ),
          const SizedBox(height: 12),
        ] else ...[
          Card(
            child: ListTile(
              leading: const Icon(Icons.info_outline_rounded),
              title: Text(context.l10n.installedWatchFaces),
              subtitle: Text(context.l10n.switchInstalledWatchFace),
            ),
          ),
          const SizedBox(height: 12),
        ],
        Align(
          alignment: Alignment.centerLeft,
          child: Text(
            uiCopy(context, "戒指中的显示样式"),
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
          ),
        ),
        const SizedBox(height: 8),
        if (busy && progress != null && progress > 0) ...[
          LinearProgressIndicator(value: progress.clamp(0, 100) / 100),
          const SizedBox(height: 10),
          Text(uiCopy(context, "正在读取显示样式 {p0}%", parameters: [progress])),
          const SizedBox(height: 12),
        ],
        if (noLocalData)
          _loadingCard(busy, uiCopy(context, "戒指中的显示样式"))
        else
          Card(
            child: faces.isEmpty
                ? Padding(
                    padding: EdgeInsets.all(24),
                    child: Center(
                      child: Text(uiCopy(context, "戒指中暂未读取到可切换的显示样式")),
                    ),
                  )
                : Column(
                    children: [
                      for (var index = 0; index < faces.length; index++) ...[
                        _installedFaceTile(faces[index], busy),
                        if (index != faces.length - 1)
                          const Divider(indent: 72),
                      ],
                    ],
                  ),
          ),
        if (!noLocalData) ...[
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: busy ? null : _loadFeature,
              icon: const Icon(Icons.refresh_rounded),
              label: Text(context.l10n.refreshWatchFaces),
            ),
          ),
        ],
      ],
    );
  }

  Future<void> _openWatchFaceMarket() async {
    if (_openingWatchFaceMarket) return;
    setState(() => _openingWatchFaceMarket = true);
    try {
      final profileData = await widget.controller.readWatchFaceProfile();
      final profile = DeviceWatchFaceMarketProfile.fromMap(profileData);
      if (!profile.matchesDevice(widget.controller.connectedDevice?.id)) {
        throw DeviceWatchFaceMarketException(
          uiCopy(null, "连接设备已变化，请重新进入显示样式页面"),
        );
      }
      if (!mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => DeviceWatchFaceMarketPage(
            controller: widget.controller,
            profile: profile,
          ),
        ),
      );
    } on DeviceWatchFaceMarketException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              uiErrorCopy(
                context,
                error.message,
                fallback: uiCopy(context, "暂时无法打开样式，请重试"),
              ),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _openingWatchFaceMarket = false);
    }
  }

  Future<void> _switchWatchFace(Map<String, Object?> face) async {
    await _saveFeature({
      'operation': 'switch',
      'id': '${face['id'] ?? ''}',
      'type': '${face['type'] ?? ''}',
      'index': (face['index'] as num?)?.toInt() ?? 0,
    }, uiCopy(context, "显示样式已切换"));
  }

  Widget _buildPhotoWatchFacePanel(bool busy) {
    final progress = (_featureData['progress'] as num?)?.toInt() ?? 0;
    return Column(
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    InkWell(
                      key: const Key('photo-watch-face-picker'),
                      onTap: busy ? null : _pickDialPhoto,
                      borderRadius: BorderRadius.circular(22),
                      child: Container(
                        width: 126,
                        height: 154,
                        clipBehavior: Clip.antiAlias,
                        decoration: BoxDecoration(
                          color: const Color(0xFFF1F3F5),
                          border: Border.all(color: const Color(0xFFD9DDE3)),
                          borderRadius: BorderRadius.circular(22),
                        ),
                        child: _dialPhoto == null
                            ? Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    Icons.add_photo_alternate_outlined,
                                    size: 38,
                                    color: SaydianColors.brandRed,
                                  ),
                                  SizedBox(height: 8),
                                  Text(
                                    uiCopy(context, "点击选择照片"),
                                    style: TextStyle(
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ],
                              )
                            : Image.file(
                                File(_dialPhoto!.path),
                                fit: BoxFit.cover,
                              ),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            context.l10n.photoWatchFace,
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            context.l10n.photoWatchFaceHint,
                            style: TextStyle(
                              color: SaydianColors.muted,
                              height: 1.5,
                            ),
                          ),
                          const SizedBox(height: 14),
                          OutlinedButton.icon(
                            onPressed: busy ? null : _pickDialPhoto,
                            icon: const Icon(Icons.photo_library_outlined),
                            label: Text(
                              _dialPhoto == null
                                  ? uiCopy(context, "选择照片")
                                  : uiCopy(context, "更换照片"),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                if (busy) ...[
                  const SizedBox(height: 14),
                  LinearProgressIndicator(
                    value: progress > 0 ? progress.clamp(0, 100) / 100 : null,
                  ),
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: Text(
                      progress > 0
                          ? uiCopy(
                              context,
                              "正在传送到戒指 {p0}%",
                              parameters: [progress],
                            )
                          : uiCopy(context, "正在准备照片显示"),
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                DropdownButtonFormField<int>(
                  initialValue: _dialTimePosition,
                  decoration: InputDecoration(
                    labelText: context.l10n.timeDisplayPosition,
                    prefixIcon: Icon(Icons.schedule_outlined),
                  ),
                  items: [
                    DropdownMenuItem(
                      value: 0,
                      child: Text(uiCopy(context, "顶部居中")),
                    ),
                    DropdownMenuItem(
                      value: 1,
                      child: Text(uiCopy(context, "画面中央")),
                    ),
                    DropdownMenuItem(
                      value: 2,
                      child: Text(uiCopy(context, "底部居中")),
                    ),
                    DropdownMenuItem(
                      value: 3,
                      child: Text(uiCopy(context, "左上角")),
                    ),
                    DropdownMenuItem(
                      value: 4,
                      child: Text(uiCopy(context, "右上角")),
                    ),
                    DropdownMenuItem(
                      value: 5,
                      child: Text(uiCopy(context, "左下角")),
                    ),
                    DropdownMenuItem(
                      value: 6,
                      child: Text(uiCopy(context, "右下角")),
                    ),
                  ],
                  onChanged: busy
                      ? null
                      : (value) =>
                            setState(() => _dialTimePosition = value ?? 0),
                ),
                const SizedBox(height: 14),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: busy || _dialPhoto == null
                        ? null
                        : _uploadDialPhoto,
                    icon: const Icon(Icons.watch_rounded),
                    label: Text(context.l10n.transferSetWatchFace),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        Text(
          context.l10n.watchTransferKeepNear,
          textAlign: TextAlign.center,
          style: TextStyle(color: SaydianColors.muted, fontSize: 14),
        ),
      ],
    );
  }

  Future<void> _pickDialPhoto() async {
    try {
      final photo = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 92,
      );
      if (photo != null && mounted) setState(() => _dialPhoto = photo);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(uiCopy(context, "允许照片权限后使用"))));
    }
  }

  Future<void> _uploadDialPhoto() async {
    final photo = _dialPhoto;
    if (photo == null) return;
    await _saveFeature(
      {
        'operation': 'upload_photo',
        'imagePath': photo.path,
        'timePosition': _dialTimePosition,
      },
      uiCopy(context, "照片显示已设置"),
      reload: false,
    );
  }

  Widget _buildCameraPanel() {
    final camera = _camera;
    final reconnectContext = _currentFeatureContext;
    final requiresReconnect =
        widget.controller.deviceFeatureData[DeviceFeature
            .camera]?['requiresReconnect'] ==
        true;
    final ready =
        camera != null &&
        _cameraLensSwitch == null &&
        camera.value.isInitialized &&
        !camera.value.hasError;
    final other = camera == null ? null : _otherCamera(camera);
    return RingCameraPanel(
      preview: ready
          ? Center(
              child: AspectRatio(
                aspectRatio: 1 / camera.value.aspectRatio,
                child: CameraPreview(camera),
              ),
            )
          : Center(
              child: _cameraInitializing || _cameraLensSwitch != null
                  ? const CircularProgressIndicator(color: Colors.white)
                  : const Icon(
                      Icons.camera_alt_outlined,
                      color: Colors.white54,
                      size: 52,
                    ),
            ),
      message: _cameraMessage ?? uiCopy(context, "正在打开相机"),
      remoteReady: ready && _cameraRemoteStarted,
      takingPhoto: _takingPhoto,
      saved: _photoSaved,
      cameraSettingsRequired: _cameraPermissionPermanentlyDenied,
      onCapture: ready && !_takingPhoto ? _takePhoto : null,
      onSwitchCamera:
          ready && !_cameraInitializing && !_takingPhoto && other != null
          ? _switchCamera
          : null,
      switchCameraLabel: switch (other?.lensDirection) {
        CameraLensDirection.front => uiCopy(context, "切换前置摄像头"),
        CameraLensDirection.back => uiCopy(context, "切换后置摄像头"),
        _ => null,
      },
      onRetrySave: _lastPhoto != null && !_photoSaved ? _retryPhotoSave : null,
      onPhotoSettings: _galleryPermissionDenied ? openAppSettings : null,
      onReconnect: requiresReconnect && !widget.controller.isDeviceReconnecting
          ? () {
              if (mounted && reconnectContext == _currentFeatureContext) {
                unawaited(widget.controller.reconnectDevice());
              }
            }
          : null,
      onRetryCamera:
          _cameraMessage != null &&
              (!ready || !_cameraRemoteStarted) &&
              !_cameraInitializing &&
              _cameraLensSwitch == null &&
              _cameraReadRetryTimer == null &&
              !widget.controller.deviceFeatureBusy.contains(
                DeviceFeature.camera,
              ) &&
              !_cameraPermissionRequesting
          ? _retryCamera
          : null,
      thumbnail: _lastPhoto == null
          ? null
          : Image.file(File(_lastPhoto!.path), fit: BoxFit.cover),
    );
  }

  Widget _buildPhoneCallsPanel(bool busy) {
    if (_featureData.isEmpty) {
      return _loadingCard(busy, uiCopy(context, "通话设置"));
    }
    final status = switch (_featureData['connectionStatus']) {
      'connected' => uiCopy(context, "通话连接已建立"),
      'broadcasting' => uiCopy(context, "等待手机配对"),
      _ => uiCopy(context, "通话连接未建立"),
    };
    return Card(
      child: Column(
        children: [
          ListTile(
            leading: const Icon(Icons.bluetooth_audio_rounded),
            title: Text(status),
            subtitle: Text(
              _featureData['paired'] == true
                  ? uiCopy(context, "手机已保存配对信息")
                  : uiCopy(context, "请在手机蓝牙设置中完成配对"),
            ),
            trailing: IconButton(
              onPressed: busy ? null : _loadFeature,
              tooltip: uiCopy(context, "刷新"),
              icon: const Icon(Icons.refresh_rounded),
            ),
          ),
          const Divider(indent: 56),
          ListTile(
            leading: Icon(
              _featureData['audioEnabled'] == true
                  ? Icons.volume_up_rounded
                  : Icons.volume_off_outlined,
            ),
            title: Text(context.l10n.callMediaAudio),
            subtitle: Text(
              _featureData['audioEnabled'] == true
                  ? uiCopy(context, "戒指媒体声音已连接")
                  : uiCopy(context, "媒体声音尚未连接"),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 16),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed:
                    busy || _featureData['connectionStatus'] == 'connected'
                    ? null
                    : () => _saveFeature(const {
                        'enabled': true,
                      }, uiCopy(context, "已发送通话连接请求，请按系统提示完成配对")),
                icon: const Icon(Icons.bluetooth_connected_rounded),
                label: Text(
                  _featureData['connectionStatus'] == 'connected'
                      ? uiCopy(context, "通话连接已建立")
                      : uiCopy(context, "建立通话连接"),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _featureSwitch({
    required String title,
    required String subtitle,
    required String keyName,
    required bool busy,
    bool supported = true,
  }) => SwitchListTile(
    title: Text(title),
    subtitle: Text(supported ? subtitle : uiCopy(context, "当前戒指不支持此项")),
    value: _featureData[keyName] == true,
    onChanged: busy || !supported
        ? null
        : (value) => _saveFeature({
            ..._featureData,
            keyName: value,
          }, uiCopy(context, "{p0}已保存", parameters: [title])),
  );

  Widget _buildNotificationsPanel(bool busy) {
    if (const {
      'device',
      'connection',
    }.contains(_featureData['reminderStyle'])) {
      return _buildRingReminderSwitch(busy, call: false);
    }
    if (_featureData.isEmpty) {
      return _loadingCard(busy, uiCopy(context, "消息通知设置"));
    }
    final supported =
        (_featureData['supportedKeys'] as List?)
            ?.map((value) => '$value')
            .toSet() ??
        const <String>{};
    final entries = <(String, String, String)>[
      ('incomingCall', uiCopy(context, "来电提醒"), uiCopy(context, "有电话时在戒指提醒")),
      ('sms', uiCopy(context, "短信"), uiCopy(context, "收到短信时由戒指提醒")),
      ('wechat', uiCopy(context, "微信"), uiCopy(context, "收到微信消息时由戒指提醒")),
      ('qq', 'QQ', uiCopy(context, "收到 QQ 消息时由戒指提醒")),
      ('whatsapp', 'WhatsApp', uiCopy(context, "收到 WhatsApp 消息时由戒指提醒")),
      ('dingtalk', uiCopy(context, "钉钉"), uiCopy(context, "收到钉钉消息时由戒指提醒")),
      ('wecom', uiCopy(context, "企业微信"), uiCopy(context, "收到企业微信消息时由戒指提醒")),
      ('tiktok', uiCopy(context, "抖音"), uiCopy(context, "收到抖音消息时由戒指提醒")),
      ('telegram', 'Telegram', uiCopy(context, "收到 Telegram 消息时由戒指提醒")),
      ('otherApps', uiCopy(context, "其他应用"), uiCopy(context, "接收其他已允许应用的消息提醒")),
    ];
    final visibleEntries = entries
        .where((entry) => supported.contains(entry.$1))
        .toList(growable: false);
    final access = _featureData['notificationAccess'] == true;
    return Column(
      children: [
        Card(
          child: ListTile(
            leading: Icon(
              access ? Icons.verified_user_rounded : Icons.security_rounded,
              color: access ? SaydianColors.green : SaydianColors.orange,
            ),
            title: Text(
              access
                  ? uiCopy(context, "通知使用权已允许")
                  : uiCopy(context, "还需允许通知使用权"),
            ),
            subtitle: Text(
              access
                  ? uiCopy(context, "已开启的来电和应用消息可转发到戒指；实际振动仍需来电测试确认")
                  : uiCopy(
                      context,
                      "这不是“允许发送通知”。请在系统“通知使用权/通知读取权限”中允许 Say Ring，否则开启提醒开关也无法转发来电和消息。",
                    ),
            ),
            trailing: TextButton(
              onPressed: busy
                  ? null
                  : access
                  ? _loadFeature
                  : _openNotificationSettings,
              child: Text(
                access ? uiCopy(context, "重新检查") : uiCopy(context, "去设置"),
              ),
            ),
          ),
        ),
        if (visibleEntries.isNotEmpty) ...[
          const SizedBox(height: 10),
          Card(
            child: Column(
              children: [
                for (var index = 0; index < visibleEntries.length; index++) ...[
                  _featureSwitch(
                    keyName: visibleEntries[index].$1,
                    title: visibleEntries[index].$2,
                    subtitle: visibleEntries[index].$3,
                    busy: busy,
                  ),
                  if (index != visibleEntries.length - 1)
                    const Divider(indent: 56),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }

  Future<void> _openNotificationSettings() async {
    final opened = await widget.controller.triggerDeviceAction(
      DeviceFeature.notifications,
    );
    if (!mounted || opened) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          uiErrorCopy(
            context,
            widget.controller.errorMessage,
            fallback: uiCopy(context, "无法打开系统设置"),
          ),
        ),
      ),
    );
  }

  Widget _buildWeatherPanel(bool busy) {
    if (_featureData.isEmpty) {
      return _loadingCard(busy, uiCopy(context, "天气设置"));
    }
    final city = '${_featureData['city'] ?? ''}'.trim();
    final updatedAt = (_featureData['updatedAt'] as num?)?.toInt() ?? 0;
    return Column(
      children: [
        Card(
          child: Column(
            children: [
              _featureSwitch(
                keyName: 'enabled',
                title: uiCopy(context, "在戒指显示天气"),
                subtitle: uiCopy(context, "开启后可在戒指查看天气信息"),
                busy: busy || _weatherRefreshing,
              ),
              const Divider(indent: 56),
              SwitchListTile(
                title: Text(context.l10n.useCelsius),
                subtitle: Text(
                  _featureData['useCelsius'] == true
                      ? uiCopy(context, "温度显示为 ℃")
                      : uiCopy(context, "温度显示为 ℉"),
                ),
                value: _featureData['useCelsius'] == true,
                onChanged: busy || _weatherRefreshing
                    ? null
                    : (value) => _saveFeature({
                        ..._featureData,
                        'useCelsius': value,
                      }, uiCopy(context, "温度单位已保存")),
              ),
              if (city.isNotEmpty) ...[
                const Divider(indent: 56),
                ListTile(
                  leading: const Icon(Icons.location_on_outlined),
                  title: Text(city),
                  subtitle: Text(
                    updatedAt > 0
                        ? uiCopy(
                            context,
                            "上次更新 {p0}",
                            parameters: [_weatherTimeLabel(updatedAt)],
                          )
                        : uiCopy(context, "已同步到戒指"),
                  ),
                ),
              ],
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                child: Column(
                  children: [
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: busy || _weatherRefreshing
                            ? null
                            : _syncWeather,
                        icon: _weatherRefreshing
                            ? const SizedBox.square(
                                dimension: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(Icons.cloud_sync_outlined),
                        label: Text(
                          _weatherRefreshing
                              ? uiCopy(context, "正在更新天气")
                              : uiCopy(context, "更新当前位置天气"),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: busy || _weatherRefreshing
                            ? null
                            : _chooseWeatherCity,
                        icon: const Icon(Icons.location_city_outlined),
                        label: Text(context.l10n.selectCity),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        if (_weatherMessage != null) ...[
          const SizedBox(height: 10),
          Text(
            _weatherMessage!,
            textAlign: TextAlign.center,
            style: const TextStyle(color: SaydianColors.muted, fontSize: 14),
          ),
        ],
      ],
    );
  }

  Future<void> _chooseWeatherCity() async {
    final city = await showDialog<String>(
      context: context,
      builder: (_) => const _CityInputDialog(),
    );
    if (city == null || !mounted) return;
    await _syncWeather(city: city);
  }

  Future<void> _syncWeather({String? city}) async {
    setState(() {
      _weatherRefreshing = true;
      _weatherMessage = null;
    });
    try {
      final forecast = city == null
          ? await _weatherService.loadCurrentLocation()
          : await _weatherService.loadCity(city);
      final values = forecast.toFeatureValues(
        useCelsius: _featureData['useCelsius'] != false,
      );
      final saved = await _saveFeature(
        values,
        uiCopy(null, "天气已同步到戒指"),
        reload: false,
      );
      if (saved && mounted) {
        setState(() {
          _featureData = {..._featureData, ...values};
          _weatherMessage = uiCopy(
            context,
            "{p0}天气已更新",
            parameters: [forecast.city],
          );
        });
      }
    } on DeviceWeatherException catch (error) {
      if (!mounted) return;
      final message = uiErrorCopy(
        context,
        error.message,
        fallback: uiCopy(context, "暂时无法更新天气"),
      );
      setState(() => _weatherMessage = message);
      if (error.openSettings) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(message),
            action: SnackBarAction(
              label: uiCopy(context, "去设置"),
              onPressed: () {
                if (error.locationSettings) {
                  unawaited(Geolocator.openLocationSettings());
                } else {
                  unawaited(Geolocator.openAppSettings());
                }
              },
            ),
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        setState(() => _weatherMessage = uiCopy(context, "天气更新失败，请稍后重试"));
      }
    } finally {
      if (mounted) setState(() => _weatherRefreshing = false);
    }
  }

  String _weatherTimeLabel(int milliseconds) {
    final value = DateTime.fromMillisecondsSinceEpoch(milliseconds);
    return uiCopy(
      context,
      "{p0}月{p1}日 {p2}:{p3}",
      parameters: [
        value.month,
        value.day,
        value.hour.toString().padLeft(2, '0'),
        value.minute.toString().padLeft(2, '0'),
      ],
    );
  }

  Widget _buildAlarmsPanel(bool busy) {
    if (_featureData.isEmpty) return _loadingCard(busy, uiCopy(context, "闹钟"));
    final alarms = _items;
    return Column(
      children: [
        Card(
          child: alarms.isEmpty
              ? Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(child: Text(uiCopy(context, "戒指中还没有闹钟"))),
                )
              : Column(
                  children: [
                    for (var index = 0; index < alarms.length; index++) ...[
                      _alarmTile(alarms[index], busy),
                      if (index != alarms.length - 1) const Divider(indent: 56),
                    ],
                  ],
                ),
        ),
        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            onPressed: busy ? null : () => _showAlarmEditor(),
            icon: const Icon(Icons.add_alarm_rounded),
            label: Text(context.l10n.addAlarm),
          ),
        ),
      ],
    );
  }

  Widget _alarmTile(Map<String, Object?> alarm, bool busy) {
    final hour = (alarm['hour'] as num?)?.toInt() ?? 0;
    final minute = (alarm['minute'] as num?)?.toInt() ?? 0;
    final enabled = alarm['enabled'] == true;
    final label = alarm['label']?.toString().trim() ?? '';
    final repeatLabel = _repeatDaysLabel(alarm['repeatDays']);
    return ListTile(
      onTap: busy ? null : () => _showAlarmEditor(alarm),
      leading: const Icon(Icons.alarm_rounded),
      title: Text(
        '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}',
        style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
      ),
      subtitle: Text(label.isEmpty ? repeatLabel : '$label · $repeatLabel'),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Switch(
            value: enabled,
            onChanged: busy
                ? null
                : (value) => _saveFeature(
                    {...alarm, 'operation': 'update', 'enabled': value},
                    value ? uiCopy(context, "闹钟已开启") : uiCopy(context, "闹钟已关闭"),
                  ),
          ),
          IconButton(
            onPressed: busy ? null : () => _deleteAlarm(alarm),
            tooltip: uiCopy(context, "删除"),
            icon: const Icon(Icons.delete_outline_rounded),
          ),
        ],
      ),
    );
  }

  Future<void> _showAlarmEditor([Map<String, Object?>? alarm]) async {
    final supportsNames = _featureData['supportsNames'] != false;
    var time = TimeOfDay(
      hour: (alarm?['hour'] as num?)?.toInt() ?? 8,
      minute: (alarm?['minute'] as num?)?.toInt() ?? 0,
    );
    final repeatDays =
        (alarm?['repeatDays'] as List?)
            ?.whereType<num>()
            .map((day) => day.toInt())
            .toSet() ??
        <int>{1, 2, 3, 4, 5, 6, 7};
    var enabled = alarm?['enabled'] != false;
    var label = alarm?['label']?.toString().trim() ?? uiCopy(context, "闹钟");
    final values = await showDialog<Map<String, Object?>>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(
            alarm == null ? uiCopy(context, "添加闹钟") : uiCopy(context, "编辑闹钟"),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.schedule_rounded),
                  title: Text(context.l10n.alarmTime),
                  subtitle: Text(time.format(context)),
                  onTap: () async {
                    final selected = await showTimePicker(
                      context: dialogContext,
                      initialTime: time,
                    );
                    if (selected != null) setDialogState(() => time = selected);
                  },
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(context.l10n.enableAlarm),
                  value: enabled,
                  onChanged: (value) => setDialogState(() => enabled = value),
                ),
                if (supportsNames)
                  TextFormField(
                    initialValue: label,
                    maxLength: 20,
                    decoration: InputDecoration(
                      labelText: context.l10n.reminderName,
                      hintText: uiCopy(context, "例如：吃药、起床"),
                    ),
                    onChanged: (value) => label = value.trim(),
                  ),
                const SizedBox(height: 8),
                Text(context.l10n.repeat),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  children: [
                    for (var day = 1; day <= 7; day++)
                      FilterChip(
                        label: Text(
                          [
                            uiCopy(context, "一"),
                            uiCopy(context, "二"),
                            uiCopy(context, "三"),
                            uiCopy(context, "四"),
                            uiCopy(context, "五"),
                            uiCopy(context, "六"),
                            uiCopy(context, "日"),
                          ][day - 1],
                        ),
                        selected: repeatDays.contains(day),
                        onSelected: (selected) => setDialogState(() {
                          if (selected) {
                            repeatDays.add(day);
                          } else {
                            repeatDays.remove(day);
                          }
                        }),
                      ),
                  ],
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: Text(context.l10n.cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, <String, Object?>{
                if (alarm?['id'] != null) 'id': alarm!['id'],
                'operation': alarm == null ? 'add' : 'update',
                'hour': time.hour,
                'minute': time.minute,
                'enabled': enabled,
                'label': supportsNames
                    ? (label.isEmpty ? uiCopy(context, "闹钟") : label)
                    : '',
                'repeatDays': repeatDays.toList()..sort(),
              }),
              child: Text(context.l10n.save),
            ),
          ],
        ),
      ),
    );
    if (values != null) await _saveFeature(values, uiCopy(null, "闹钟已保存"));
  }

  Future<void> _deleteAlarm(Map<String, Object?> alarm) async {
    final confirmed = await _confirm(
      uiCopy(context, "删除闹钟"),
      uiCopy(context, "确定删除这个闹钟吗？"),
    );
    if (!confirmed) return;
    await _saveFeature({
      ...alarm,
      'operation': 'delete',
    }, uiCopy(null, "闹钟已删除"));
  }

  String _repeatDaysLabel(Object? raw) {
    final days =
        (raw as List?)?.whereType<num>().map((day) => day.toInt()).toSet() ??
        {};
    if (days.isEmpty) return uiCopy(context, "仅一次");
    if (days.length == 7) return uiCopy(context, "每天");
    if (days.length == 5 && days.containsAll([1, 2, 3, 4, 5])) {
      return uiCopy(context, "工作日");
    }
    final labels = [
      uiCopy(context, "周一"),
      uiCopy(context, "周二"),
      uiCopy(context, "周三"),
      uiCopy(context, "周四"),
      uiCopy(context, "周五"),
      uiCopy(context, "周六"),
      uiCopy(context, "周日"),
    ];
    final sorted = days.toList()..sort();
    return sorted.map((day) => labels[day - 1]).join('、');
  }

  Widget _buildContactsPanel(bool busy) {
    if (_featureData.isEmpty) return _loadingCard(busy, uiCopy(context, "联系人"));
    final contacts = _items;
    Map<String, Object?>? emergency;
    for (final contact in contacts) {
      if (contact['isEmergency'] == true) {
        emergency = contact;
        break;
      }
    }
    return Column(
      children: [
        Card(
          color: SaydianColors.brandRedSoft,
          child: ListTile(
            leading: const CircleAvatar(
              backgroundColor: SaydianColors.brandRed,
              foregroundColor: Colors.white,
              child: Icon(Icons.sos_rounded),
            ),
            title: Text(
              context.l10n.emergencyContact,
              style: TextStyle(fontWeight: FontWeight.w900),
            ),
            subtitle: Text(
              emergency == null
                  ? '尚未设置，戒指触发 SOS 时将无法快速联系家人'
                  : '${emergency['name'] ?? ''}  ${emergency['phone'] ?? ''}',
            ),
            trailing: TextButton(
              onPressed: busy || contacts.isEmpty
                  ? null
                  : () => _selectEmergencyContact(contacts),
              child: Text(
                emergency == null
                    ? uiCopy(context, "立即设置")
                    : uiCopy(context, "更换"),
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: contacts.isEmpty
              ? Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(child: Text(uiCopy(context, "戒指中还没有常用联系人"))),
                )
              : Column(
                  children: [
                    for (var index = 0; index < contacts.length; index++) ...[
                      ListTile(
                        leading: CircleAvatar(
                          child: Text(_contactInitial(contacts[index])),
                        ),
                        title: Row(
                          children: [
                            Expanded(
                              child: Text(
                                '${contacts[index]['name'] ?? ''}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            if (contacts[index]['isEmergency'] == true)
                              Container(
                                margin: const EdgeInsets.only(left: 8),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: SaydianColors.brandRedSoft,
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: const Text(
                                  'SOS',
                                  style: TextStyle(
                                    color: SaydianColors.brandRed,
                                    fontSize: 14,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        subtitle: Text('${contacts[index]['phone'] ?? ''}'),
                        trailing: IconButton(
                          onPressed: busy
                              ? null
                              : () => _deleteContact(contacts[index]),
                          tooltip: uiCopy(context, "删除"),
                          icon: const Icon(Icons.delete_outline_rounded),
                        ),
                      ),
                      if (index != contacts.length - 1)
                        const Divider(indent: 56),
                    ],
                  ],
                ),
        ),
        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            onPressed: busy || contacts.length >= 10
                ? null
                : _showContactEditor,
            icon: const Icon(Icons.person_add_alt_1_rounded),
            label: Text(
              contacts.length >= 10
                  ? uiCopy(context, "联系人已满")
                  : uiCopy(context, "添加联系人"),
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _showContactEditor() async {
    final values = await showDialog<Map<String, Object?>>(
      context: context,
      builder: (_) => const _ContactEditorDialog(),
    );
    if (values != null) await _saveFeature(values, uiCopy(null, "联系人已添加"));
  }

  Future<void> _deleteContact(Map<String, Object?> contact) async {
    final confirmed = await _confirm(
      uiCopy(context, "删除联系人"),
      uiCopy(context, "确定从戒指删除这个联系人吗？"),
    );
    if (!confirmed) return;
    await _saveFeature({
      ...contact,
      'operation': 'delete',
    }, uiCopy(null, "联系人已删除"));
  }

  Future<void> _toggleEmergencyContact(Map<String, Object?> contact) async {
    final enabled = contact['isEmergency'] != true;
    await _saveFeature({
      ...contact,
      'operation': 'emergency',
      'isEmergency': enabled,
    }, enabled ? uiCopy(context, "已设为紧急联系人") : uiCopy(context, "已取消紧急联系人"));
  }

  Future<void> _selectEmergencyContact(
    List<Map<String, Object?>> contacts,
  ) async {
    final supported = contacts
        .where((contact) => contact['supportsEmergency'] == true)
        .toList(growable: false);
    if (supported.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(uiCopy(context, "当前戒指不支持设置 SOS 联系人"))),
      );
      return;
    }
    Map<String, Object?>? picked = supported.firstWhere(
      (contact) => contact['isEmergency'] == true,
      orElse: () => supported.first,
    );
    final selected = await showModalBottomSheet<Map<String, Object?>>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setSheetState) => SafeArea(
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              20,
              4,
              20,
              20 + MediaQuery.viewInsetsOf(context).bottom,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  context.l10n.selectEmergencyContact,
                  style: TextStyle(fontSize: 21, fontWeight: FontWeight.w900),
                ),
                const SizedBox(height: 6),
                Text(
                  context.l10n.sosContactHint,
                  style: TextStyle(color: SaydianColors.muted, height: 1.5),
                ),
                const SizedBox(height: 16),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 360),
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: supported.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (context, index) {
                      final contact = supported[index];
                      final chosen = identical(picked, contact);
                      return Material(
                        color: chosen
                            ? SaydianColors.brandRedSoft
                            : const Color(0xFFF7F7F8),
                        shape: RoundedRectangleBorder(
                          side: BorderSide(
                            color: chosen
                                ? SaydianColors.brandRed
                                : const Color(0xFFE4E4E7),
                          ),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: ListTile(
                          onTap: () => setSheetState(() => picked = contact),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 4,
                          ),
                          leading: CircleAvatar(
                            child: Text(_contactInitial(contact)),
                          ),
                          title: Text(
                            '${contact['name'] ?? ''}',
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                          subtitle: Text('${contact['phone'] ?? ''}'),
                          trailing: Icon(
                            chosen
                                ? Icons.radio_button_checked_rounded
                                : Icons.radio_button_unchecked_rounded,
                            color: chosen
                                ? SaydianColors.brandRed
                                : SaydianColors.muted,
                          ),
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: picked == null
                      ? null
                      : () => Navigator.pop(sheetContext, picked),
                  icon: const Icon(Icons.sos_rounded),
                  label: Text(context.l10n.confirmEmergencyContact),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (selected != null && selected['isEmergency'] != true) {
      await _toggleEmergencyContact(selected);
    }
  }

  String _contactInitial(Map<String, Object?> contact) {
    final name = '${contact['name'] ?? uiCopy(context, "联")}'.trim();
    return name.isEmpty ? uiCopy(context, "联") : name.substring(0, 1);
  }

  Widget _buildWorldClocksPanel(bool busy) {
    if (_featureData.isEmpty) {
      return _loadingCard(busy, uiCopy(context, "世界时钟"));
    }
    final clocks = _items;
    return Column(
      children: [
        Card(
          child: clocks.isEmpty
              ? Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(child: Text(uiCopy(context, "戒指中还没有世界时钟"))),
                )
              : Column(
                  children: [
                    for (var index = 0; index < clocks.length; index++) ...[
                      ListTile(
                        leading: const Icon(Icons.public_rounded),
                        title: Text('${clocks[index]['city'] ?? ''}'),
                        subtitle: Text(
                          _utcLabel(
                            (clocks[index]['utcOffsetMinutes'] as num?)
                                    ?.toInt() ??
                                0,
                          ),
                        ),
                        trailing: IconButton(
                          onPressed: busy
                              ? null
                              : () => _deleteWorldClock(clocks[index]),
                          tooltip: uiCopy(context, "删除"),
                          icon: const Icon(Icons.delete_outline_rounded),
                        ),
                      ),
                      if (index != clocks.length - 1) const Divider(indent: 56),
                    ],
                  ],
                ),
        ),
        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            onPressed: busy || clocks.length >= 10
                ? null
                : _showWorldClockEditor,
            icon: const Icon(Icons.add_rounded),
            label: Text(
              clocks.length >= 10
                  ? uiCopy(context, "世界时钟已满")
                  : uiCopy(context, "添加城市"),
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _showWorldClockEditor() async {
    final cities = <(String, int)>[
      (uiCopy(context, "北京"), 480),
      (uiCopy(context, "东京"), 540),
      (uiCopy(context, "新加坡"), 480),
      (uiCopy(context, "迪拜"), 240),
      (uiCopy(context, "伦敦"), 0),
      (uiCopy(context, "巴黎"), 60),
      (uiCopy(context, "纽约"), -300),
      (uiCopy(context, "洛杉矶"), -480),
      (uiCopy(context, "悉尼"), 600),
    ];
    var selected = cities.first;
    final values = await showDialog<Map<String, Object?>>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(context.l10n.addWorldClock),
          content: DropdownButtonFormField<(String, int)>(
            initialValue: selected,
            decoration: InputDecoration(labelText: context.l10n.city),
            items: [
              for (final city in cities)
                DropdownMenuItem(
                  value: city,
                  child: Text('${city.$1}  ${_utcLabel(city.$2)}'),
                ),
            ],
            onChanged: (value) {
              if (value != null) setDialogState(() => selected = value);
            },
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: Text(context.l10n.cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, <String, Object?>{
                'operation': 'add',
                'city': selected.$1,
                'utcOffsetMinutes': selected.$2,
                'enabled': true,
              }),
              child: Text(context.l10n.add),
            ),
          ],
        ),
      ),
    );
    if (values != null) await _saveFeature(values, uiCopy(null, "世界时钟已添加"));
  }

  Future<void> _deleteWorldClock(Map<String, Object?> clock) async {
    final confirmed = await _confirm(
      uiCopy(context, "删除世界时钟"),
      uiCopy(context, "确定从戒指删除这个城市吗？"),
    );
    if (!confirmed) return;
    await _saveFeature({
      ...clock,
      'operation': 'delete',
    }, uiCopy(null, "世界时钟已删除"));
  }

  String _utcLabel(int minutes) {
    final sign = minutes >= 0 ? '+' : '-';
    final absolute = minutes.abs();
    return 'UTC$sign${(absolute ~/ 60).toString().padLeft(2, '0')}:${(absolute % 60).toString().padLeft(2, '0')}';
  }

  Widget _buildHealthRemindersPanel(bool busy) {
    if (_featureData.isEmpty) {
      return _loadingCard(busy, uiCopy(context, "健康提醒"));
    }
    final reminders = _items
        .where(canDisplayRingReminder)
        .where(
          (item) => switch (widget.reminderView) {
            RingReminderView.all => true,
            RingReminderView.sedentary => item['id'] == 'sedentary',
            RingReminderView.other => item['id'] != 'sedentary',
          },
        )
        .toList(growable: false);
    return Card(
      child: reminders.isEmpty
          ? Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: Text(uiCopy(context, "当前戒指没有可设置的健康提醒"))),
            )
          : Column(
              children: [
                for (var index = 0; index < reminders.length; index++) ...[
                  ListTile(
                    key: ValueKey(
                      'ring-reminder-item-${reminders[index]['id']}',
                    ),
                    onTap: busy
                        ? null
                        : () => _showReminderEditor(reminders[index]),
                    leading: const Icon(Icons.event_available_outlined),
                    title: Text(
                      '${reminders[index]['label'] ?? uiCopy(context, "健康提醒")}',
                    ),
                    subtitle: Text(
                      uiCopy(
                        context,
                        "{p0}–{p1}{p2}",
                        parameters: [
                          _minutesLabel(
                            (reminders[index]['startMinutes'] as num?)
                                    ?.toInt() ??
                                0,
                          ),
                          _minutesLabel(
                            (reminders[index]['endMinutes'] as num?)?.toInt() ??
                                0,
                          ),
                          reminders[index]['canEditInterval'] == false
                              ? ''
                              : '，每 ${(reminders[index]['intervalMinutes'] as num?)?.toInt() ?? 60} 分钟',
                        ],
                      ),
                    ),
                    trailing: Switch(
                      key: ValueKey(
                        'ring-reminder-toggle-${reminders[index]['id']}',
                      ),
                      value: reminders[index]['enabled'] == true,
                      onChanged: busy
                          ? null
                          : (value) => _saveFeature(
                              {...reminders[index], 'enabled': value},
                              value
                                  ? uiCopy(context, "提醒已开启")
                                  : uiCopy(context, "提醒已关闭"),
                            ),
                    ),
                  ),
                  if (index != reminders.length - 1) const Divider(indent: 56),
                ],
              ],
            ),
    );
  }

  Future<void> _showReminderEditor(Map<String, Object?> reminder) async {
    final originalContext = _currentFeatureContext;
    var startMinutes = (reminder['startMinutes'] as num?)?.toInt() ?? 480;
    var endMinutes = (reminder['endMinutes'] as num?)?.toInt() ?? 1320;
    final reportedInterval =
        (reminder['intervalMinutes'] as num?)?.toInt() ?? 60;
    var interval = reportedInterval >= 15 && reportedInterval <= 240
        ? reportedInterval
        : 60;
    final reportedOptions = (reminder['intervalChoices'] as List?)
        ?.whereType<num>()
        .map((value) => value.toInt())
        .toList();
    final intervalOptions = <int>{
      if (reportedOptions != null)
        ...reportedOptions
      else ...[
        15,
        30,
        45,
        60,
        90,
        120,
        180,
        240,
      ],
      interval,
    }.toList(growable: false)..sort();
    final values = await showDialog<Map<String, Object?>>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          key: const Key('ring-reminder-editor'),
          title: Text('${reminder['label'] ?? uiCopy(context, "健康提醒")}'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(context.l10n.startTime),
                  trailing: Text(_minutesLabel(startMinutes)),
                  onTap: () async {
                    final time = await showTimePicker(
                      context: dialogContext,
                      initialTime: TimeOfDay(
                        hour: startMinutes ~/ 60,
                        minute: startMinutes % 60,
                      ),
                    );
                    if (time != null) {
                      setDialogState(
                        () => startMinutes = time.hour * 60 + time.minute,
                      );
                    }
                  },
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(context.l10n.endTime),
                  trailing: Text(_minutesLabel(endMinutes)),
                  onTap: () async {
                    final time = await showTimePicker(
                      context: dialogContext,
                      initialTime: TimeOfDay(
                        hour: endMinutes ~/ 60,
                        minute: endMinutes % 60,
                      ),
                    );
                    if (time != null) {
                      setDialogState(
                        () => endMinutes = time.hour * 60 + time.minute,
                      );
                    }
                  },
                ),
                if (reminder['canEditInterval'] != false)
                  DropdownButtonFormField<int>(
                    key: const Key('ring-reminder-interval'),
                    isExpanded: true,
                    initialValue: interval,
                    decoration: InputDecoration(
                      labelText: context.l10n.reminderInterval,
                    ),
                    items: intervalOptions
                        .map(
                          (minutes) => DropdownMenuItem(
                            value: minutes,
                            child: Text(
                              uiCopy(context, "{p0} 分钟", parameters: [minutes]),
                            ),
                          ),
                        )
                        .toList(),
                    onChanged: (value) =>
                        setDialogState(() => interval = value ?? interval),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: Text(context.l10n.cancel),
            ),
            FilledButton(
              key: const Key('ring-reminder-save'),
              onPressed: () => Navigator.pop(dialogContext, <String, Object?>{
                ...reminder,
                'startMinutes': startMinutes,
                'endMinutes': endMinutes,
                'intervalMinutes': interval,
              }),
              child: Text(context.l10n.save),
            ),
          ],
        ),
      ),
    );
    if (values == null || !mounted) return;
    if (originalContext != _currentFeatureContext) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(uiCopy(context, "连接已改变，请重新打开设置"))));
      return;
    }
    await _saveFeature(values, uiCopy(context, "健康提醒已保存"));
  }

  Widget _buildHealthAssessmentPanel(bool busy) {
    if (_featureData.isEmpty) {
      return _loadingCard(busy, uiCopy(context, "辅助评估设置"));
    }
    final items = _items;
    if (items.isEmpty) {
      return FeatureStateCard(
        message: context.l10n.noHealthAssessments,
        detail: context.l10n.modelFeaturesVary,
        icon: Icons.assignment_turned_in_outlined,
      );
    }
    return Column(
      children: [
        Card(
          child: Column(
            children: [
              for (var index = 0; index < items.length; index++) ...[
                SwitchListTile(
                  secondary: const Icon(Icons.health_and_safety_outlined),
                  title: Text(
                    '${items[index]['label'] ?? uiCopy(context, "健康辅助功能")}',
                  ),
                  subtitle: Text(context.l10n.assessmentEnabledHint),
                  value: items[index]['enabled'] == true,
                  onChanged: busy
                      ? null
                      : (value) => _saveFeature(
                          {...items[index], 'enabled': value},
                          value
                              ? uiCopy(context, "已开启")
                              : uiCopy(context, "已关闭"),
                        ),
                ),
                if (index != items.length - 1) const Divider(indent: 56),
              ],
            ],
          ),
        ),
        const SizedBox(height: 10),
        Text(
          context.l10n.assessmentSafety,
          textAlign: TextAlign.center,
          style: TextStyle(color: SaydianColors.muted, fontSize: 14),
        ),
      ],
    );
  }

  Widget _buildHealthMonitoringPanel() {
    final settings = widget.controller.autoMeasureSettings;
    final warningSupported = widget.controller.heartRateWarningSupported;
    if (settings.isEmpty && !warningSupported) {
      return FeatureStateCard(
        message: widget.controller.deviceSettingsStatus,
        icon: Icons.monitor_heart_outlined,
        actionLabel: uiCopy(context, "重新读取"),
        onAction: widget.controller.refreshDeviceSettings,
      );
    }
    final labels = <String, String>{
      'heartRate': uiCopy(context, "心率自动检测"),
      'bloodOxygen': uiCopy(context, "血氧自动检测"),
      'hrv': uiCopy(context, "心率变异性（HRV）自动检测"),
      'stress': uiCopy(context, "压力自动检测"),
      'bloodPressure': uiCopy(context, "血压自动检测"),
      'bloodGlucose': uiCopy(context, "血糖自动检测"),
      'bodyTemperature': uiCopy(context, "皮肤温度自动检测"),
    };
    final entries = settings.entries.toList(growable: false);
    return Column(
      children: [
        Card(
          child: Column(
            children: [
              for (var index = 0; index < entries.length; index++) ...[
                SwitchListTile(
                  secondary: const Icon(Icons.sensors_rounded),
                  title: Text(labels[entries[index].key] ?? entries[index].key),
                  subtitle: Text(context.l10n.autoMonitorIntervalHint),
                  value: entries[index].value,
                  onChanged: (enabled) => widget.controller
                      .setAutoMeasureSetting(entries[index].key, enabled),
                ),
                if (index != entries.length - 1)
                  const Divider(height: 1, indent: 56),
              ],
            ],
          ),
        ),
        if (warningSupported) ...[
          const SizedBox(height: 12),
          Card(
            child: ListTile(
              leading: const Icon(
                Icons.warning_amber_rounded,
                color: SaydianColors.orange,
              ),
              title: Text(context.l10n.watchHeartRateAlert),
              subtitle: Text(context.l10n.sustainedLimitWatchAlert),
              trailing: DropdownButton<int>(
                value: widget.controller.heartRateWarning,
                items: [
                  for (var value = 70; value <= 185; value += 5)
                    DropdownMenuItem(value: value, child: Text('$value bpm')),
                ],
                onChanged: (value) {
                  if (value != null) {
                    widget.controller.setHeartRateWarning(value);
                  }
                },
              ),
            ),
          ),
        ],
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: widget.controller.refreshDeviceSettings,
          icon: const Icon(Icons.refresh_rounded),
          label: Text(widget.controller.deviceSettingsStatus),
        ),
      ],
    );
  }

  String _minutesLabel(int value) =>
      '${(value ~/ 60).toString().padLeft(2, '0')}:${(value % 60).toString().padLeft(2, '0')}';

  Future<bool> _confirm(String title, String message) async =>
      await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(title),
          content: Text(message),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: Text(context.l10n.cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: Text(context.l10n.confirm),
            ),
          ],
        ),
      ) ??
      false;
}
