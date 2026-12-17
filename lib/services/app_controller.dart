import 'dart:async';
import '../domain/wearable_sync_result.dart';
import '../domain/device_history_sync.dart';
import 'dart:convert';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:crypto/crypto.dart';
import 'package:device_info_plus/device_info_plus.dart' as platform_info;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:uuid/uuid.dart';

import '../domain/device_state_machine.dart';
import '../domain/feature_models.dart';
import '../domain/health_report_models.dart';
import '../domain/health_record_validation.dart';
import '../domain/health_record_dedup.dart';
import '../domain/health_source_policy.dart';
import '../domain/models.dart';
import '../domain/health_reminder.dart';
import '../domain/reading_reminder.dart';
import '../domain/ring_experience.dart';
import '../domain/heart_rate_reminder_engine.dart';
import 'health_reminder_notifications.dart';
import 'cycle_tracking_service.dart';
import 'health_reminder_report.dart';
import '../domain/wellness_release_policy.dart';
import '../domain/health_cloud_upload_policy.dart';
import '../domain/read_only_health_features.dart';
import '../domain/u19_health_features.dart';
import '../domain/urion_pulse_record.dart';
import 'u19_health_service.dart';
import '../domain/module_visibility.dart';
import '../domain/sleep_timeline.dart';
import '../domain/sleep_report_view.dart';
import '../domain/global_account.dart';
import '../domain/global_commerce.dart';
import 'global_environment.dart';
import '../domain/global_care.dart';
import '../l10n/global_locale_controller.dart';
import 'api_client.dart';
import 'ai_chat_failure.dart';
import 'cardiovascular_model.dart';
import '../domain/cardiovascular_health.dart';
import '../domain/home_health_cards.dart';
import 'app_payment_bridge.dart';
import 'shop_web_checkout.dart';
import 'app_notification_service.dart';
import 'local_health_store.dart';
import 'notification_inbox.dart';
import 'notification_models.dart';
import 'notification_route_service.dart';
import 'secure_vault.dart';
import 'safe_secure_storage.dart';
import 'ring_firmware.dart';
import 'global_storage_scope.dart';
import 'sleep_health_projection.dart';
import 'sleep_report_input.dart';
import 'storekit_purchase_bridge.dart';
import 'sync_service.dart';
import 'sync_diagnostics_service.dart';
import '../domain/sync_diagnostics.dart';
import 'wearable_bridge.dart';
import 'wearable_routing.dart';
import 'wearable_bootstrap.dart';
import 'wechat_auth_bridge.dart';
import 'user_message.dart';
import 'read_only_health_service.dart';
import 'module_visibility_service.dart';
import 'app_distribution.dart';

part 'app_controller_health_reminders.dart';
part 'app_controller_ring_experience.dart';

enum DeviceActionOutcome { succeeded, retryableCameraReadBusy, failed }

enum PushDeviceRegistrationState {
  idle,
  waitingForRegistrationId,
  registering,
  registered,
  retryScheduled,
  unavailable,
  unregistering,
  unregistered,
  unregisterRetryPending,
  failed,
}

enum DeviceScanIssue { permissionsRequired, locationServiceDisabled }

enum SportHistoryReadStatus {
  idle,
  reading,
  complete,
  partial,
  incomplete,
  failed,
}

const _defaultPushRegistrationRetryDelays = <Duration>[
  Duration(seconds: 2),
  Duration(seconds: 5),
  Duration(seconds: 15),
  Duration(seconds: 30),
  Duration(minutes: 1),
];

class AppController extends ChangeNotifier {
  AppController(
    this._vault,
    this._api,
    this._healthStore,
    this._wearable, {
    AppPaymentBridge? paymentBridge,
    StoreKitPurchaseBridge? storeKitPurchaseBridge,
    WechatAuthBridge? wechatAuthBridge,
    AppNotificationService? notificationService,
    HealthReminderNotifications? healthReminderNotifications,
    HeartRateReminderEngine? heartRateReminders,
    this.cycleNotifications,
    List<Duration>? pushRegistrationRetryDelays,
    this._allowAutomaticWearableRestore = true,
    this.generalAiEnabled = true,
    this.distributionChannel = AppDistribution.channel,
    bool wellnessOnly = false,
    WellnessReleasePolicy? healthReadPolicy,
    this.moduleVisibility,
    bool commerceEnabled = const bool.fromEnvironment(
      'SAY_RING_COMMERCE_ENABLED',
      defaultValue: false,
    ),
  }) : _commerceCeiling = commerceEnabled,
       _baseHealthReleasePolicy =
           healthReadPolicy ?? WellnessReleasePolicy(enabled: wellnessOnly),
       _paymentBridge = paymentBridge ?? const MethodChannelAppPaymentBridge(),
       _storeKitPurchaseBridge =
           storeKitPurchaseBridge ??
           const MethodChannelStoreKitPurchaseBridge(),
       _wechatAuthBridge = wechatAuthBridge ?? MethodChannelWechatAuthBridge(),
       _notificationService =
           notificationService ?? const DisabledAppNotificationService(),
       _healthReminderNotifications =
           healthReminderNotifications ??
           const DisabledHealthReminderNotifications(),
       _heartRateReminders = heartRateReminders ?? HeartRateReminderEngine(),
       _pushRegistrationRetryDelays = List.unmodifiable(
         pushRegistrationRetryDelays ?? _defaultPushRegistrationRetryDelays,
       ),
       _syncService = HealthSyncService(
         _healthStore,
         _api,
         // Cloud eligibility is shared across platforms and independent of
         // display/manual leases. Filter before taking the first pending page:
         // unsupported local metrics must not starve later valid readings.
         policy: HealthCloudUploadPolicy(
           preserveActivityPayload: !wellnessOnly,
         ),
       ) {
    _notificationInboxRepository = StoredNotificationInboxRepository(
      _healthStore,
      ownerId: _notificationOwnerId,
    );
    _notificationInboxService = NotificationInboxService(
      _notificationInboxRepository,
    );
    syncDiagnostics = SyncDiagnosticsService(
      vault: _vault,
      api: _api,
      session: () => session,
      allowed: () =>
          !_disposed &&
          !_accountTransitioning &&
          _privacyConsentGranted &&
          session != null &&
          !isLocalMode &&
          !isPreviewMode,
      snapshot: syncDiagnosticSnapshot,
      locale: () => GlobalLocaleController.instance.locale.toLanguageTag(),
      onChanged: () {
        if (!_disposed) notifyListeners();
      },
    );
  }

  late final SyncDiagnosticsService syncDiagnostics;
  OnlineSupportApi? get onlineSupportApi =>
      _api is OnlineSupportApi ? _api as OnlineSupportApi : null;
  OnlineSupportVault? get onlineSupportVault =>
      _vault is OnlineSupportVault ? _vault as OnlineSupportVault : null;
  int get supportOwnerGeneration => _sessionGeneration;
  String get supportOwner => _healthOwnerFor(session);
  Future<Map<String, Object?>?> supportGuestDiagnostic(String locale) =>
      session == null && isLocalMode && !isPreviewMode
      ? syncDiagnostics.guestConnection(locale)
      : Future.value(null);
  DeviceInfo? _diagnosticDevice;
  bool syncDiagnosticRecoveryBusy = false;

  Map<String, Object?> syncDiagnosticSnapshot() {
    final intended = _diagnosticDevice ?? connectedDevice ?? rememberedDevice;
    final device = connectedDevice?.id == intended?.id
        ? connectedDevice ?? intended
        : intended;
    final source = device?.sdkSource ?? WearableSdkSource.unknown;
    final model =
        device?.model ??
        (device == null
            ? null
            : WearableDeviceClassifier.coolwearModelForName(device.name));
    final initialization = switch (_ringInitializationStage) {
      RingInitializationStage.decisionRequired => 'decision_required',
      RingInitializationStage.decisionUnknown => 'decision_unknown',
      RingInitializationStage.resetAttempted => 'reset_attempted',
      RingInitializationStage.historyClearAcknowledged =>
        'history_clear_acknowledged',
      null => _firstRingBindingPending ? 'native_pending' : 'ready',
    };
    return diagnosticDeviceSnapshot(
      platform: defaultTargetPlatform == TargetPlatform.iOS ? 'ios' : 'android',
      sdk: source.name,
      model: model,
      firmware: device?.firmwareVersion,
      connectionState: deviceState.name,
      initializationState: initialization,
      capabilityState: deviceCapabilityState.name,
      metrics: (capabilities?.metrics ?? {}).map((m) => m.wireName),
    );
  }

  void prepareSyncDiagnostics() {
    final device = connectedDevice ?? rememberedDevice ?? _diagnosticDevice;
    _diagnosticDevice = device;
    syncDiagnostics.begin(_healthOwnerFor(session), device?.id);
  }

  void _diagnose(
    SyncDiagnosticStage stage,
    SyncDiagnosticState state, {
    SyncDiagnosticCode code = SyncDiagnosticCode.none,
    int? received,
    int? saved,
    int? uploaded,
    int? rejected,
  }) {
    if (!syncDiagnostics.hasContext) prepareSyncDiagnostics();
    syncDiagnostics.record(
      stage,
      state,
      code: code,
      received: received,
      saved: saved,
      uploaded: uploaded,
      rejected: rejected,
      initializationContinuation: _isFirstInitializationDiagnosticContinuation,
    );
  }

  Future<String> recoverSyncFromDiagnostics() async {
    if (syncDiagnosticRecoveryBusy) return '恢复检查正在进行，请稍候';
    prepareSyncDiagnostics();
    if (_wearableConnectInFlight != null ||
        _wearableReconnectInFlight != null ||
        _measurementStopInFlight != null ||
        _deviceDetailsRefreshing ||
        isDeviceHistorySyncing ||
        _activeMeasurementMetric != null ||
        activeSport != null ||
        _startingSport != null ||
        isDeviceSyncPreparing ||
        isDeviceSettingsLoading ||
        isDeviceSettingsWriting ||
        deviceFeatureBusy.isNotEmpty) {
      _diagnose(
        SyncDiagnosticStage.recover,
        SyncDiagnosticState.blocked,
        code: SyncDiagnosticCode.busy,
      );
      return '请先等待同步完成，或结束当前测量和运动';
    }
    final device = connectedDevice ?? rememberedDevice;
    if (device == null) return '请先在设备页选择并连接设备';
    final generation = _sessionGeneration, owner = _healthOwnerFor(session);
    bool current() =>
        !_disposed &&
        !_accountTransitioning &&
        generation == _sessionGeneration &&
        owner == _healthOwnerFor(session) &&
        (connectedDevice ?? rememberedDevice)?.id == device.id;
    syncDiagnosticRecoveryBusy = true;
    notifyListeners();
    _diagnose(SyncDiagnosticStage.recover, SyncDiagnosticState.pending);
    try {
      if (connectedDevice == null) {
        // Read the durable guard before reconnect: a never-dispatched first
        // decision is not permission for this recovery action to clear history.
        await _prepareRingInitializationGuard(device, allowNewDecision: false);
        if (!current()) return '账号或设备已变化，请重新检查';
        final guardedSdk = const {
          WearableSdkSource.coolwear,
          WearableSdkSource.qring,
        }.contains(device.sdkSource);
        if (guardedSdk &&
            ((!_ringInitializationGuardReadable && session != null) ||
                _ringInitializationStage ==
                    RingInitializationStage.decisionRequired ||
                _ringInitializationStage ==
                    RingInitializationStage.decisionUnknown)) {
          _diagnose(
            SyncDiagnosticStage.recover,
            SyncDiagnosticState.blocked,
            code: SyncDiagnosticCode.initializationPending,
          );
          return '设备准备尚待确认，请上传诊断供客服核查';
        }
        await reconnectDevice();
        if (!current() || connectedDevice == null) {
          _diagnose(
            SyncDiagnosticStage.recover,
            SyncDiagnosticState.failed,
            code: SyncDiagnosticCode.notConnected,
          );
          return '暂未连接，请保持设备靠近后重试';
        }
      }
      if (_firstRingBindingPending) {
        await _recoverDeviceSyncPreparation(allowDecisionRetry: false);
      }
      if (!current()) return '账号或设备已变化，请重新检查';
      if (_firstRingBindingPending) {
        _diagnose(
          SyncDiagnosticStage.recover,
          SyncDiagnosticState.blocked,
          code: SyncDiagnosticCode.initializationPending,
        );
        return '设备准备尚待确认，请上传诊断供客服核查';
      }
      if (isDeviceHistorySyncing) return '已启动同步，请等待完成后查看健康记录';
      final success = await syncDeviceData();
      if (!current()) return '账号或设备已变化，请重新检查';
      await synchronizeCloud();
      if (!current()) return '账号或设备已变化，请重新检查';
      _diagnose(
        SyncDiagnosticStage.recover,
        success ? SyncDiagnosticState.ok : SyncDiagnosticState.partial,
        code: success
            ? SyncDiagnosticCode.none
            : SyncDiagnosticCode.readPartial,
      );
      return success ? '恢复检查已完成，请查看健康记录' : '检查未能全部完成，已有记录保留，可上传诊断';
    } catch (_) {
      if (current()) {
        _diagnose(
          SyncDiagnosticStage.recover,
          SyncDiagnosticState.failed,
          code: SyncDiagnosticCode.unknown,
        );
      }
      return '恢复暂未完成，已有记录保留';
    } finally {
      syncDiagnosticRecoveryBusy = false;
      if (!_disposed) notifyListeners();
    }
  }

  factory AppController.production({
    bool allowAutomaticWearableRestore = true,
  }) {
    final vault = SecureSessionVault.global();
    final wellnessOnly = !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;
    final modulePlatform = kIsWeb
        ? null
        : defaultTargetPlatform == TargetPlatform.iOS
        ? 'ios'
        : defaultTargetPlatform == TargetPlatform.android
        ? 'android'
        : null;
    final readPolicy = WellnessReleasePolicy(
      enabled: wellnessOnly,
      readOnlyFeatures: wellnessOnly ? ReadOnlyHealthFeatures() : null,
      manualFeatures: wellnessOnly ? ManualHealthFeatures() : null,
      u19Features: wellnessOnly ? U19HealthFeatures() : null,
    );
    return AppController(
      vault,
      GlobalSaydianApiClient(
        vault,
        locale: () => GlobalLocaleController.instance.locale.toLanguageTag(),
        healthReleasePolicy: WellnessReleasePolicy(enabled: wellnessOnly),
        healthUploadPolicyOverride: HealthCloudUploadPolicy(
          preserveActivityPayload: !wellnessOnly,
        ),
        healthReadPolicyOverride: readPolicy,
        moduleVisibilityPlatform: modulePlatform,
      ),
      EncryptedHealthStore(vault, globalEdition: true),
      createProductionWearableBridge(healthReleasePolicy: readPolicy),
      wellnessOnly: wellnessOnly,
      healthReadPolicy: readPolicy,
      moduleVisibility: modulePlatform == null ? null : ModuleVisibilityLease(),
      // Mobile builds include physical-goods checkout. The build can
      // explicitly opt out; display configuration alone cannot enable it.
      commerceEnabled: modulePlatform != null
          ? const bool.fromEnvironment(
              'SAY_RING_COMMERCE_ENABLED',
              defaultValue: true,
            )
          : const bool.fromEnvironment('SAY_RING_COMMERCE_ENABLED'),
      // The iOS scope remains closed even when a remote flag or old cache is
      // enabled. Other platforms retain the main branch's existing behavior.
      generalAiEnabled:
          !wellnessOnly &&
          const bool.fromEnvironment(
            'SAY_RING_GENERAL_AI_ENABLED',
            defaultValue: true,
          ),
      // Keep the iPhone native push provider disabled until it is configured.
      notificationService: defaultTargetPlatform == TargetPlatform.iOS
          ? const DisabledAppNotificationService()
          : JPushAppNotificationService(),
      healthReminderNotifications:
          const MethodChannelHealthReminderNotifications(),
      allowAutomaticWearableRestore: allowAutomaticWearableRestore,
    );
  }

  final SessionVault _vault;
  final bool _allowAutomaticWearableRestore;
  final SaydianApi _api;
  final WellnessReleasePolicy _baseHealthReleasePolicy;
  WellnessReleasePolicy get healthReleasePolicy => _baseHealthReleasePolicy
      .forDevice(connectedDevice?.id, name: connectedDevice?.name);
  U19HealthFeatureService? _u19HealthFeatureService;
  ReadOnlyHealthFeatureService? _readOnlyHealthFeatureService;
  int _healthReadUiGeneration = 0;
  bool _readOnlyHealthSyncQueued = false;
  int? _u19PolicyRefreshSyncGeneration;
  bool get isWellnessOnly => healthReleasePolicy.enabled;
  final String distributionChannel;

  /// Play 首版不发起数字内容的站外支付；已有报告和有效次数继续使用。
  bool get healthReportPurchasesAvailable => !AppDistribution.usesGooglePlay(
    defaultTargetPlatform,
    distributionChannel: distributionChannel,
  );

  /// Play 首版暂不开放公开评价；举报、屏蔽和审核闭环完善后再开放。
  /// 只影响本渠道的入口与提交，不删除已有评价，不影响实物订单和售后。
  bool get publicShopReviewsAvailable => !AppDistribution.usesGooglePlay(
    defaultTargetPlatform,
    distributionChannel: distributionChannel,
  );
  bool get healthAlertsAvailable => !isWellnessOnly;
  String? get u19HealthReadNotice {
    final policy = healthReleasePolicy;
    final features = policy.u19Features;
    if (!policy.enabled || !policy.isU19 || features == null) return null;
    if (!features.active) return '暂未取得手表健康数据读取权限，请联网后再次同步';
    if (features.readMetrics.isEmpty) return '当前未开放手表健康数据读取';
    return null;
  }

  final ModuleVisibilityLease? moduleVisibility;
  ModuleVisibilityService? _moduleVisibilityService;
  bool get healthLibraryVisible => moduleVisibility == null
      ? !isWellnessOnly
      : moduleVisibility!.allows(SayRingModule.healthLibrary);
  bool get mallVisible => moduleVisibility == null
      ? commerceEnabled
      : moduleVisibility!.allows(SayRingModule.mall);

  bool get ringExperience =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.iOS ||
          defaultTargetPlatform == TargetPlatform.android) &&
      _api is RingExperienceApi &&
      isGlobalEdition &&
      !isPreviewMode;

  Future<void> refreshModuleVisibility() async {
    final lease = moduleVisibility;
    final api = _api;
    if (_disposed || lease == null || api is! SayRingModuleVisibilityApi) {
      return;
    }
    _moduleVisibilityService ??= ModuleVisibilityService(
      lease: lease,
      api: api as SayRingModuleVisibilityApi,
    )..addListener(_handleModuleVisibilityChanged);
    await _moduleVisibilityService!.refresh();
  }

  Future<void> refreshRingCapabilities() async {
    final api = _api;
    if (_disposed ||
        !ringExperience ||
        _ringCapabilitiesPending ||
        api is! RingExperienceApi) {
      return;
    }
    _ringCapabilitiesPending = true;
    try {
      final result = await (api as RingExperienceApi).readRingCapabilities();
      final next = (
        sharing: result['sharing'] == true,
        care: result['care'] == true,
        firmware: result['firmware'] == true,
      );
      if (!_disposed && next != _ringCapabilities) {
        _ringCapabilities = next;
        notifyListeners();
      }
    } catch (_) {
      // Old servers and temporary network failures do not interrupt startup.
    } finally {
      _ringCapabilitiesPending = false;
    }
  }

  void _handleModuleVisibilityChanged() {
    if (_disposed) return;
    if (!healthLibraryVisible) aiArticles = const [];
    notifyListeners();
  }

  Future<T> _moduleRead<T>(
    SayRingModule module,
    Future<T> Function() read,
  ) async {
    final lease = moduleVisibility;
    if (lease == null) return read();
    if (_disposed || !lease.allows(module)) {
      throw const FeatureNotConfiguredException('此功能暂未开放');
    }
    final generation = lease.generationFor(module);
    final result = await read();
    if (_disposed ||
        !lease.allows(module) ||
        lease.generationFor(module) != generation) {
      throw const FeatureNotConfiguredException('此功能暂未开放');
    }
    return result;
  }

  bool isMetricAvailableInRelease(HealthMetric metric) =>
      healthReleasePolicy.allowsMetric(metric);

  Future<void> refreshReadOnlyHealthFeatures() async {
    if (_disposed || !isWellnessOnly) return;
    final features = healthReleasePolicy.readOnlyFeatures;
    final api = _api;
    final bridge = _wearable;
    if (features != null &&
        api is SayRingReadOnlyHealthApi &&
        bridge is WearableReadOnlyHealthPolicyBridge) {
      _readOnlyHealthFeatureService ??= ReadOnlyHealthFeatureService(
        policy: healthReleasePolicy,
        api: api as SayRingReadOnlyHealthApi,
        bridge: bridge as WearableReadOnlyHealthPolicyBridge,
      )..addListener(_handleReadOnlyHealthChanged);
    }
    // Both services can share the same in-flight configuration response.
    // U19 does not wait for other adapters' native acknowledgements.
    await Future.wait([
      if (_readOnlyHealthFeatureService case final ring?) ring.refresh(),
      _refreshU19HealthFeatures(),
    ]);
  }

  Future<void> _refreshU19HealthFeatures() async {
    final features = _baseHealthReleasePolicy.u19Features;
    final api = _api;
    final bridge = _wearable;
    if (_disposed ||
        features == null ||
        api is! SayRingU19HealthApi ||
        bridge is! WearableU19HealthPolicyBridge) {
      return;
    }
    _u19HealthFeatureService ??= U19HealthFeatureService(
      features: features,
      api: api as SayRingU19HealthApi,
      bridge: bridge as WearableU19HealthPolicyBridge,
    )..addListener(_handleReadOnlyHealthChanged);
    await _u19HealthFeatureService!.refresh();
  }

  void _handleReadOnlyHealthChanged() {
    if (_disposed) return;
    final revision = ++_healthReadUiGeneration;
    final sessionGeneration = _sessionGeneration;
    final includedInManualSync =
        _u19PolicyRefreshSyncGeneration == _deviceSyncGeneration &&
        healthReleasePolicy.isU19;
    final active = _activeMeasurementMetric;
    if (active != null &&
        !healthReleasePolicy.allowsManualMeasurement(active)) {
      measurementErrorMessage = '测量已停止';
      unawaited(stopMeasurement(active));
    }
    // Direct routes and cards observe the current policy immediately, even
    // while a queued device command or local-store read is still completing.
    notifyListeners();
    unawaited(() async {
      bool current() =>
          !_disposed &&
          revision == _healthReadUiGeneration &&
          _isCurrentSessionGeneration(sessionGeneration);
      try {
        await _refreshHealthRecordCache(expectedGeneration: sessionGeneration);
        if (!current()) return;
        notifyListeners();
        // This manual sync will verify the current device and read its history.
        if (includedInManualSync) return;
        final deviceId = connectedDevice?.id;
        if (deviceId == null) return;
        await refreshDeviceCapabilities(announceFailure: false);
        if (!current() ||
            connectedDevice?.id != deviceId ||
            (connectedDevice?.sdkSource == WearableSdkSource.urion
                ? healthReleasePolicy.u19Features?.readMetrics.isEmpty != false
                : healthReleasePolicy.readOnlyFeatures?.metrics.isEmpty !=
                      false)) {
          return;
        }
        if (_activeMeasurementMetric != null) return;
        if (isDeviceSyncing) {
          _readOnlyHealthSyncQueued = true;
          return;
        }
        await _syncDeviceData(deviceId, initial: true);
      } catch (_) {
        // Keep existing records and normal device-page retry/error handling.
      }
    }());
  }

  Iterable<HealthRecord> _releaseRecords(Iterable<HealthRecord> records) =>
      records.map(healthReleasePolicy.projectRecord).whereType<HealthRecord>();

  // Ordinary sedentary/drinking settings only. Other providers and clinical
  // health assessment remain subject to the unchanged release ceiling.
  bool _allowsDeviceFeature(DeviceFeature feature) =>
      (feature == DeviceFeature.u19Pulse
          ? connectedDevice?.sdkSource == WearableSdkSource.urion
          : healthReleasePolicy.allowsFeature(feature)) ||
      (feature == DeviceFeature.healthReminders &&
          connectedDevice?.id.startsWith('coolwear:') == true);

  bool _currentRingAllowsMetric(HealthMetric metric) {
    final device = connectedDevice;
    if (metric != HealthMetric.hrv ||
        device == null ||
        device.sdkSource != WearableSdkSource.coolwear) {
      return true;
    }
    final model = WearableDeviceClassifier.coolwearModelForName(
      device.model ?? device.name,
    );
    // Negative product restriction only. R8 still needs its real QRing
    // capability/manual flags; a model name never grants a sensor function.
    return model != 'R7Ultra' && model != 'R7Pro';
  }

  DeviceCapabilities _releaseCapabilities(DeviceCapabilities value) {
    if (!isWellnessOnly && _currentRingAllowsMetric(HealthMetric.hrv)) {
      return value;
    }
    return DeviceCapabilities.fromMap({
      ...value.toJson(),
      'metrics': value.metrics
          .where(
            (metric) =>
                isMetricAvailableInRelease(metric) &&
                _currentRingAllowsMetric(metric),
          )
          .map((m) => m.wireName)
          .toList(),
      'manualMetrics':
          (value.manualMetrics ??
                  (isWellnessOnly ? const <HealthMetric>{} : value.metrics))
              .where(
                (metric) =>
                    healthReleasePolicy.allowsManualMeasurement(metric) &&
                    _currentRingAllowsMetric(metric),
              )
              .map((metric) => metric.wireName)
              .toList(),
      if (value.historyMetrics != null)
        'historyMetrics': value.historyMetrics!
            .where(
              (metric) =>
                  isMetricAvailableInRelease(metric) &&
                  _currentRingAllowsMetric(metric),
            )
            .map((m) => m.wireName)
            .toList(),
      'features': value.features
          .where(_allowsDeviceFeature)
          .map((f) => f.wireName)
          .toList(),
      'integratedFeatures': value.integratedFeatures
          .where(_allowsDeviceFeature)
          .map((f) => f.wireName)
          .toList(),
    });
  }

  void _requireFullHealthRelease() {
    if (isWellnessOnly) {
      throw const FeatureNotConfiguredException('此功能暂未开放');
    }
  }

  /// A release switch, independent of account state and device capabilities.
  final bool _commerceCeiling;
  bool get commerceEnabled =>
      _commerceCeiling &&
      (moduleVisibility?.allows(SayRingModule.mall) ?? true);

  Object? get shopSession =>
      _disposed || _accountTransitioning || !commerceEnabled || session == null
      ? null
      : (
          session!.accountKey,
          _sessionGeneration,
          moduleVisibility?.generationFor(SayRingModule.mall),
        );

  /// A build-time ceiling for general AI, independent of optional sleep AI.
  /// Production defaults closed; reopening requires a reviewed app release.
  final bool generalAiEnabled;

  bool _hideAi = true;
  bool _sleepAiEnabled = false;
  bool get sleepAiEnabled => isAuthenticated && !isLocalMode && _sleepAiEnabled;
  int _aiDisplayGeneration = 0;
  bool _appDisplayCacheLoaded = false;
  Future<void>? _appDisplayRefresh;

  /// Before the first valid configuration, keep product-controlled content hidden.
  bool get hideAiContent =>
      isWellnessOnly ||
      !generalAiEnabled ||
      (_api is SayRingAppDisplayApi && _hideAi);

  Future<void> refreshAppDisplayConfig() {
    final pending = _appDisplayRefresh;
    if (pending != null) return pending;
    final operation = _refreshAppDisplayConfig();
    _appDisplayRefresh = operation;
    return operation.whenComplete(() => _appDisplayRefresh = null);
  }

  Future<void> _refreshAppDisplayConfig() async {
    final api = _api;
    if (api is! SayRingAppDisplayApi || _disposed) return;
    final vault = _vault;
    if (!_appDisplayCacheLoaded) {
      _appDisplayCacheLoaded = true;
      if (vault is SayRingAppDisplayVault) {
        try {
          final cached = await (vault as SayRingAppDisplayVault)
              .readSayRingHideAi();
          if (_disposed) return;
          if (cached != null) _applyHideAi(cached);
        } catch (_) {
          // A missing cache keeps the first launch closed until a valid response.
        }
      }
    }
    try {
      final value = await (api as SayRingAppDisplayApi).getSayRingHideAi();
      if (_disposed) return;
      _applyHideAi(value);
      final sleepEnabled =
          api is SayRingSleepReportApi &&
          (api as SayRingSleepReportApi).sleepAiEnabled;
      if (_sleepAiEnabled != sleepEnabled) {
        _sleepAiEnabled = sleepEnabled;
        notifyListeners();
      }
      if (vault is SayRingAppDisplayVault) {
        await (vault as SayRingAppDisplayVault).writeSayRingHideAi(value);
      }
    } catch (_) {
      // Configuration outages preserve the last accepted value, including false.
    }
  }

  void _applyHideAi(bool value) {
    final changed = _hideAi != value;
    _hideAi = value;
    if (changed) _aiDisplayGeneration++;
    if (value) {
      aiMessages = const [];
      _aiSessionIds.clear();
    }
    if (changed && !_disposed) notifyListeners();
  }

  void _requireAiVisible() {
    if (hideAiContent) {
      throw const FeatureNotConfiguredException('此功能暂未开放');
    }
  }

  Future<Map<String, Object?>> loadGlobalSupportConfig() async {
    final api = _api;
    if (isGlobalEdition && api is GlobalSupportApi) {
      return (api as GlobalSupportApi).getGlobalSupportConfig();
    }
    return const {};
  }

  Future<Uint8List?> loadSportRouteMap(List<SportRoutePoint> points) async {
    final api = _api;
    if (!isGlobalEdition || api is! GlobalSupportApi || points.isEmpty) {
      return null;
    }
    final supportApi = api as GlobalSupportApi;
    final config = await supportApi.getGlobalSportMapConfig();
    if (config['configured'] != true || config['provider'] != 'amap') {
      return null;
    }
    return supportApi.loadGlobalSportRouteMap(points);
  }

  bool get isGlobalEdition => _api is GlobalAccountApi;

  /// Stable API classification only; raw response bodies never reach the UI.
  ApiException? lastApiError;

  Future<List<Map<String, Object?>>> loadGlobalArticleCategories() =>
      _moduleRead(
        SayRingModule.healthLibrary,
        () => (_api as GlobalContentApi).getGlobalArticleCategories(),
      );
  Future<List<Map<String, Object?>>> loadGlobalArticles({
    String? categoryId,
    int page = 1,
  }) => _moduleRead(
    SayRingModule.healthLibrary,
    () => (_api as GlobalContentApi).getGlobalArticles(
      categoryId: categoryId,
      page: page,
    ),
  );
  Future<Map<String, Object?>> loadGlobalArticle(String id) => _moduleRead(
    SayRingModule.healthLibrary,
    () => (_api as GlobalContentApi).getGlobalArticle(id),
  );

  Future<Map<String, Object?>> loadGlobalShopProducts({
    String? keyword,
    String? categoryId,
    int page = 1,
  }) => _moduleRead(
    SayRingModule.mall,
    () => _globalCommerceApi.getGlobalShopProducts(
      keyword: keyword,
      categoryId: categoryId,
      page: page,
    ),
  );

  Future<Map<String, Object?>> loadGlobalShopProduct(String id) => _moduleRead(
    SayRingModule.mall,
    () => _globalCommerceApi.getGlobalShopProduct(id),
  );

  GlobalCommerceApi get _globalCommerceApi {
    final api = _api;
    if (api is GlobalCommerceApi) return api as GlobalCommerceApi;
    throw const FeatureNotConfiguredException(
      'Shopping is not available right now.',
    );
  }

  Future<T> _globalCommerceAccountRequest<T>(
    Future<T> Function(GlobalCommerceApi api) request,
  ) => _moduleRead(SayRingModule.mall, () async {
    if (!commerceEnabled || _disposed || _accountTransitioning) {
      throw const FeatureNotConfiguredException('商城暂未开放');
    }
    final generation = _sessionGeneration;
    final owner = session;
    if (owner == null) {
      throw const ApiException('Sign in to continue.', statusCode: 401);
    }
    final result = await request(_globalCommerceApi);
    if (!_isCurrentAccountRequest(generation, owner)) {
      throw const ApiException(
        'Your account changed. Please open the shop again.',
        code: 'STALE_COMMERCE_SESSION',
      );
    }
    return result;
  });

  Future<Map<String, Object?>> loadGlobalCommerceCapabilities() async =>
      _globalCommerceApi.getGlobalCommerceCapabilities();

  String get _shopPlatform => kIsWeb
      ? ''
      : switch (defaultTargetPlatform) {
          TargetPlatform.iOS => 'ios',
          TargetPlatform.android => 'android',
          _ => '',
        };

  bool get canStartGlobalShopPayment =>
      commerceEnabled &&
      _shopPlatform.isNotEmpty &&
      _api is GlobalShopPaymentApi;

  Future<GlobalShopPaymentOptions> loadGlobalShopPaymentOptions({
    bool includeWeb = false,
  }) => _globalCommerceAccountRequest((api) async {
    final caps = GlobalCommerceCapabilities.fromJson(
      await api.getGlobalCommerceCapabilities(),
    );
    final host = _paymentBridge;
    final platform = _shopPlatform;
    if (!canStartGlobalShopPayment ||
        !caps.acceptsOrders ||
        (platform == 'ios' && !caps.acceptsChinaOrders)) {
      return GlobalShopPaymentOptions(caps);
    }
    // Resolve the device and the server before reserving a payment channel.
    // An active App payment cannot safely be converted to a WAP payment.
    if (host is! ShopPaymentHost) return GlobalShopPaymentOptions(caps);
    final nativeChannels = <String>{};
    for (final channel in ['alipay_app', 'wechat_app']) {
      if (!supportsShopChannel(platform, channel) ||
          !caps.offers(channel, platform)) {
        continue;
      }
      try {
        if (await (host as ShopPaymentHost).canStartShopPayment(channel)) {
          nativeChannels.add(channel);
        }
      } catch (_) {
        // Older or incomplete native integration. Check the storefront below.
      }
    }
    var browser = GlobalCommerceCapabilities.unavailable;
    if (caps.acceptsChinaOrders && (nativeChannels.isEmpty || includeWeb)) {
      try {
        browser = GlobalCommerceCapabilities.fromJson(
          await (_api as GlobalShopPaymentApi).getShopWebCapabilities(),
        );
      } catch (_) {
        // An offline storefront must never make an order payable.
      }
    }
    return GlobalShopPaymentOptions(
      caps,
      platform: platform,
      nativeChannels: nativeChannels,
      browser: browser,
    );
  });

  bool _globalShopPaymentLaunching = false;

  Future<AppPaymentResult?> startGlobalShopPayment({
    required String orderId,
    required AppPaymentProvider provider,
    required String idempotencyKey,
  }) => _launchShopPayment(
    orderId: orderId,
    provider: provider,
    idempotencyKey: idempotencyKey,
  );

  Future<void> openGlobalShopWebPayment(
    String orderId, {
    required Future<void> Function(ShopWebCheckout) open,
    bool Function(GlobalShopPaymentOptions, Map<String, Object?>)? review,
  }) async {
    await _launchShopPayment(
      orderId: orderId,
      openWeb: open,
      reviewWeb: review,
    );
  }

  Future<AppPaymentResult?> _launchShopPayment({
    required String orderId,
    AppPaymentProvider? provider,
    String? idempotencyKey,
    Future<void> Function(ShopWebCheckout)? openWeb,
    bool Function(GlobalShopPaymentOptions, Map<String, Object?>)? reviewWeb,
  }) async {
    final owner = session;
    final generation = _sessionGeneration;
    final moduleGeneration = moduleVisibility?.generationFor(
      SayRingModule.mall,
    );
    bool current() =>
        owner != null && _isCurrentAccountRequest(generation, owner);
    void requireCurrent() {
      if (!current()) throw const ApiException('账号已变更，请重新打开订单');
      if (!mallVisible ||
          !commerceEnabled ||
          moduleGeneration !=
              moduleVisibility?.generationFor(SayRingModule.mall)) {
        throw const ApiException('商城暂未开放');
      }
    }

    if (owner == null) throw const ApiException('请先登录后付款');
    if (!canStartGlobalShopPayment || _globalShopPaymentLaunching) {
      throw const ApiException('暂时无法发起支付，请稍后重试');
    }
    _globalShopPaymentLaunching = true;
    try {
      // The order and available channels are independent, fresh reads. Let
      // the checkout UI compare this same snapshot to the confirmed amount
      // before creating an intent, without a second round of network calls.
      final fresh = await Future.wait<Object>([
        loadGlobalShopPaymentOptions(includeWeb: provider == null),
        loadGlobalShopOrder(orderId),
      ]);
      final options = fresh.first as GlobalShopPaymentOptions;
      final order = fresh.last as Map<String, Object?>;
      requireCurrent();
      if (order['id'] != orderId) {
        throw const ApiException('订单状态已更新，请刷新后查看');
      }
      if (reviewWeb != null && !reviewWeb(options, order)) return null;
      if (!options.canCheckout) {
        throw const ApiException('当前支付方式暂不可用，请稍后再试');
      }
      if (!payableShopOrder(order, orderId) ||
          order['currency'] != options.capabilities.currency) {
        throw const ApiException('订单状态已更新，请刷新后查看');
      }
      final channel = switch (provider) {
        AppPaymentProvider.wechat => 'wechat_app',
        AppPaymentProvider.alipay => 'alipay_app',
        null => options.webChannel(order),
      };
      if (channel == null ||
          (provider != null && !options.allowsNative(channel, order)) ||
          (provider == null &&
              (openWeb == null ||
                  GlobalEnvironment.shopWebOrder(orderId) == null))) {
        throw const ApiException('当前支付方式暂不可用，请稍后再试');
      }
      final platform = provider == null ? 'h5' : options.platform;
      // The web shop and the app must reuse the same payment on retry.
      final key = provider == null
          ? 'commerce-payment:$orderId:$channel'
          : idempotencyKey!;
      final payment = await (_api as GlobalShopPaymentApi)
          .createGlobalShopPayment(
            orderId: orderId,
            channel: channel,
            platform: platform,
            idempotencyKey: key,
          );
      requireCurrent();
      if (payment['businessType'] != 'commerce_order' ||
          payment['businessId'] != orderId ||
          payment['channel'] != channel ||
          (payment.containsKey('platform') &&
              payment['platform'] != platform) ||
          payment['status'] != 'pending' ||
          payment['currency'] != order['currency'] ||
          commerceCents(payment['amountCents']) == null ||
          commerceCents(payment['amountCents']) !=
              commerceCents(order['payableCents'])) {
        throw const ApiException('付款信息已更新，请刷新订单后重试');
      }
      // Only dispatch a signed invoke payload for this owner/order/amount.
      if (provider == null) {
        final checkout = ShopWebCheckout.fromPayment(payment);
        if (checkout == null) {
          throw const ApiException('付款信息已更新，请刷新订单后重试');
        }
        await openWeb!(checkout);
        requireCurrent();
        return null;
      }
      if (provider == AppPaymentProvider.wechat) {
        final signed = AppPaymentPayloadParser.wechat(payment['invoke']);
        if (signed.isEmpty) throw const ApiException('暂时无法发起微信支付，请稍后重试');
        await _paymentBridge
            .takeWechatResult(); // Retire a previous SDK callback.
        requireCurrent();
        await _paymentBridge.startWechat(signed);
        requireCurrent();
        return null;
      }
      final signed = AppPaymentPayloadParser.alipay(payment['invoke']);
      if (signed.isEmpty) throw const ApiException('暂时无法发起支付宝支付，请稍后重试');
      final result = await _paymentBridge.startAlipay(signed);
      requireCurrent();
      return result; // SDK success never changes an order or grants goods.
    } on ApiException catch (error) {
      throw ApiException(_shopPaymentErrorMessage(error));
    } on PlatformException {
      throw const ApiException('支付未能打开，请确认已安装对应应用后重试');
    } finally {
      _globalShopPaymentLaunching = false;
    }
  }

  Future<Map<String, Object?>> loadGlobalShopCart() =>
      _globalCommerceAccountRequest((api) => api.getGlobalShopCart());

  Future<Map<String, Object?>> updateGlobalShopCartItem({
    required String skuId,
    required int quantity,
    bool selected = true,
    String mode = 'set',
  }) => _globalCommerceAccountRequest(
    (api) => api.putGlobalShopCartItem(
      skuId: skuId,
      quantity: quantity,
      selected: selected,
      mode: mode,
    ),
  );

  Future<Map<String, Object?>> removeGlobalShopCartItem(String id) =>
      _globalCommerceAccountRequest((api) => api.deleteGlobalShopCartItem(id));

  Future<List<Map<String, Object?>>> loadGlobalShopAddresses() =>
      _globalCommerceAccountRequest((api) => api.getGlobalShopAddresses());

  Future<Map<String, Object?>> loadGlobalShopAddress(String id) =>
      _globalCommerceAccountRequest((api) => api.getGlobalShopAddress(id));

  Future<Map<String, Object?>> saveGlobalShopAddress(
    Map<String, Object?> address, {
    String? id,
  }) => _globalCommerceAccountRequest(
    (api) => api.saveGlobalShopAddress(address, id: id),
  );

  Future<void> deleteGlobalShopAddress(String id) =>
      _globalCommerceAccountRequest((api) => api.deleteGlobalShopAddress(id));

  Future<Map<String, Object?>> previewGlobalShopOrder({
    required String addressId,
    required List<Map<String, Object?>> items,
    String? couponClaimId,
    int pointCents = 0,
    String buyerRemark = '',
  }) => _globalCommerceAccountRequest(
    (api) => api.previewGlobalShopOrder(
      addressId: addressId,
      items: items,
      couponClaimId: couponClaimId,
      pointCents: pointCents,
      buyerRemark: buyerRemark,
    ),
  );

  Future<Map<String, Object?>> placeGlobalShopOrder({
    required String addressId,
    required List<Map<String, Object?>> items,
    required String expectedQuote,
    required String idempotencyKey,
    String? couponClaimId,
    int pointCents = 0,
    String buyerRemark = '',
  }) => _globalCommerceAccountRequest(
    (api) => api.createGlobalShopOrder(
      addressId: addressId,
      items: items,
      expectedQuote: expectedQuote,
      idempotencyKey: idempotencyKey,
      couponClaimId: couponClaimId,
      pointCents: pointCents,
      buyerRemark: buyerRemark,
    ),
  );

  Future<List<Map<String, Object?>>> loadGlobalShopOrders({
    String? status,
    String? group,
  }) => _globalCommerceAccountRequest(
    (api) => api.getGlobalShopOrders(status: status, group: group),
  );

  Future<Map<String, Object?>> loadGlobalShopOrder(String id) =>
      _globalCommerceAccountRequest((api) => api.getGlobalShopOrder(id));

  Future<void> cancelGlobalShopOrder(String id) =>
      _globalCommerceAccountRequest((api) => api.cancelGlobalShopOrder(id));

  Future<void> confirmGlobalShopOrderReceipt(String id) =>
      _globalCommerceAccountRequest(
        (api) => api.confirmGlobalShopOrderReceipt(id),
      );

  Future<List<Map<String, Object?>>> loadGlobalShopOrderLogistics(String id) =>
      _globalCommerceAccountRequest(
        (api) => api.getGlobalShopOrderLogistics(id),
      );

  Future<Map<String, Object?>> previewGlobalShopAfterSale({
    required String orderId,
    required Map<String, Object?> input,
  }) => _globalCommerceAccountRequest(
    (api) => api.previewGlobalShopAfterSale(orderId: orderId, input: input),
  );

  Future<Map<String, Object?>> createGlobalShopAfterSale({
    required String orderId,
    required Map<String, Object?> input,
  }) => _globalCommerceAccountRequest(
    (api) => api.createGlobalShopAfterSale(orderId: orderId, input: input),
  );

  Future<Map<String, Object?>> loadGlobalShopEvidenceCapabilities() =>
      _globalCommerceAccountRequest(
        (api) => api.getGlobalShopEvidenceCapabilities(),
      );

  Future<Map<String, Object?>> uploadGlobalShopEvidence(
    String filePath, {
    void Function(double progress)? onProgress,
  }) => _globalCommerceAccountRequest(
    (api) => api.uploadGlobalShopEvidence(filePath, onProgress: onProgress),
  );

  Future<Uint8List> loadGlobalShopEvidence(String id) =>
      _globalCommerceAccountRequest((api) => api.loadGlobalShopEvidence(id));

  String _globalCommerceDraftOwner(Session value) =>
      value.accountKey.trim().isNotEmpty
      ? value.accountKey.trim()
      : value.memberId.trim();

  Future<Map<String, Object?>?> readGlobalShopDraft(String key) async {
    final generation = _sessionGeneration;
    final owner = session;
    if (owner == null) return null;
    final value = await _vault.readGlobalCommerceDraft(
      _globalCommerceDraftOwner(owner),
      key,
    );
    if (!_isCurrentAccountRequest(generation, owner)) {
      throw const ApiException(
        'Your account changed. Please open the shop again.',
        code: 'STALE_COMMERCE_SESSION',
      );
    }
    return value;
  }

  Future<void> writeGlobalShopDraft(
    String key,
    Map<String, Object?> value,
  ) async {
    final generation = _sessionGeneration;
    final owner = session;
    if (owner == null) {
      throw const ApiException('Sign in to continue.', statusCode: 401);
    }
    await _vault.writeGlobalCommerceDraft(
      _globalCommerceDraftOwner(owner),
      key,
      value,
    );
    if (!_isCurrentAccountRequest(generation, owner)) {
      throw const ApiException(
        'Your account changed. Please open the shop again.',
        code: 'STALE_COMMERCE_SESSION',
      );
    }
  }

  Future<void> clearGlobalShopDraft(String key) async {
    final generation = _sessionGeneration;
    final owner = session;
    if (owner == null) return;
    await _vault.clearGlobalCommerceDraft(
      _globalCommerceDraftOwner(owner),
      key,
    );
    if (!_isCurrentAccountRequest(generation, owner)) {
      throw const ApiException(
        'Your account changed. Please open the shop again.',
        code: 'STALE_COMMERCE_SESSION',
      );
    }
  }

  Future<Map<String, Object?>> submitGlobalShopReturnLogistics({
    required String orderId,
    required String saleId,
    required Map<String, Object?> input,
  }) => _globalCommerceAccountRequest(
    (api) => api.submitGlobalShopReturnLogistics(
      orderId: orderId,
      saleId: saleId,
      input: input,
    ),
  );

  Future<List<Map<String, Object?>>> loadGlobalShopFavorites() =>
      _globalCommerceAccountRequest((api) => api.getGlobalShopFavorites());

  Future<void> setGlobalShopFavorite(String productId, bool enabled) =>
      _globalCommerceAccountRequest(
        (api) => api.setGlobalShopFavorite(productId, enabled),
      );

  Future<List<Map<String, Object?>>> loadGlobalShopCoupons() =>
      _globalCommerceAccountRequest((api) => api.getGlobalShopCoupons());

  Future<Map<String, Object?>> loadGlobalShopAvailableCoupons({int page = 1}) =>
      _globalCommerceAccountRequest(
        (api) => api.getGlobalShopAvailableCoupons(page: page),
      );

  Future<Map<String, Object?>> claimGlobalShopCoupon(String id) =>
      _globalCommerceAccountRequest((api) => api.claimGlobalShopCoupon(id));

  Future<Map<String, Object?>> claimGlobalShopCouponCode(String code) =>
      _globalCommerceAccountRequest(
        (api) => api.claimGlobalShopCouponCode(code),
      );

  Future<Map<String, Object?>> loadGlobalShopPoints({int page = 1}) =>
      _globalCommerceAccountRequest(
        (api) => api.getGlobalShopPoints(page: page),
      );

  Future<Map<String, Object?>> submitGlobalShopReview({
    required String orderItemId,
    required int rating,
    required String content,
  }) {
    if (!publicShopReviewsAvailable) {
      throw const FeatureNotConfiguredException('此版本暂不开放公开评价');
    }
    return _globalCommerceAccountRequest(
      (api) => api.createGlobalShopReview(
        orderItemId: orderItemId,
        rating: rating,
        content: content,
      ),
    );
  }

  Future<List<GlobalCareRelationship>> globalCareRelationships() async {
    final generation = _sessionGeneration;
    final rows = await (_api as GlobalCareApi).globalCareRelationships();
    if (!_isCurrentSessionGeneration(generation)) return const [];
    if (!isWellnessOnly) return rows;
    return rows
        .map(
          (row) => GlobalCareRelationship(
            id: row.id,
            status: row.status,
            received: row.received,
            name: row.name,
            expiresAt: row.expiresAt,
            metrics: row.metrics
                .where(healthReleasePolicy.allowsWireMetric)
                .toSet(),
          ),
        )
        .toList();
  }

  Future<void> globalInviteCare(String identifier) =>
      (_api as GlobalCareApi).globalInviteCare(identifier);

  Future<void> globalInviteCareTarget(CareInvitationTarget target) async {
    if (target.method == CareInvitationMethod.contact) {
      return globalInviteCare(target.value);
    }
    final api = _api;
    if (api is! GlobalCareMemberInviteApi) {
      throw const FeatureNotConfiguredException('会员 ID 添加暂不可用');
    }
    await (api as GlobalCareMemberInviteApi).globalInviteCareByMemberNo(
      target.value,
    );
  }

  Future<void> globalRespondCare(String id, bool accepted) =>
      (_api as GlobalCareApi).globalRespondCare(id, accepted);
  Future<void> globalShareCare(String id, Set<String> metrics) async {
    if (isWellnessOnly &&
        metrics.any(
          (metric) => !healthReleasePolicy.allowsWireMetric(metric),
        )) {
      throw const FeatureNotConfiguredException('此版本仅支持活动与睡眠分享');
    }
    final api = _api as GlobalCareApi;
    if (!isWellnessOnly) return api.globalShareCare(id, metrics);
    final generation = _sessionGeneration;
    final existing = (await api.globalCareRelationships())
        .where((row) => row.id == id)
        .firstOrNull;
    if (!_isCurrentSessionGeneration(generation)) return;
    // This release may edit its own metrics, but must not revoke grants used
    // by another client. Explicit relation revocation remains a separate action.
    await api.globalShareCare(id, {
      ...metrics,
      ...?existing?.metrics.where(
        (metric) => !healthReleasePolicy.allowsWireMetric(metric),
      ),
    });
  }

  Future<void> globalRevokeCare(String id) =>
      (_api as GlobalCareApi).globalRevokeCare(id);
  Future<List<Map<String, Object?>>> globalCareRecords(
    String id,
    String metric,
    DateTime day,
  ) async {
    if (isWellnessOnly && !healthReleasePolicy.allowsWireMetric(metric)) {
      return const [];
    }
    final generation = _sessionGeneration;
    final rows = await (_api as GlobalCareApi).globalCareRecords(
      id,
      metric,
      day,
    );
    if (!_isCurrentSessionGeneration(generation)) return const [];
    return rows;
  }

  Future<List<Map<String, Object?>>> globalCareRecordsRange(
    String id,
    String metric,
    DateTime start,
    DateTime end,
  ) async {
    if (isWellnessOnly && !healthReleasePolicy.allowsWireMetric(metric)) {
      return const [];
    }
    final api = _api;
    if (api is GlobalCareRangeApi) {
      final generation = _sessionGeneration;
      final rows = await (api as GlobalCareRangeApi).globalCareRecordsRange(
        id,
        metric,
        start,
        end,
      );
      return _isCurrentSessionGeneration(generation) ? rows : const [];
    }
    // Compatibility for older adapters; each day retains the existing server
    // authorization check. Production uses the bounded range endpoint above.
    final owner = session?.accountKey;
    final rows = <Map<String, Object?>>[];
    for (
      var day = start;
      day.isBefore(end);
      day = DateTime(day.year, day.month, day.day + 1)
    ) {
      if (owner == null || session?.accountKey != owner) {
        throw const ApiException('Permission changed', statusCode: 403);
      }
      rows.addAll(await globalCareRecords(id, metric, day));
    }
    return rows;
  }

  Future<GlobalAuthCapabilities> globalAuthCapabilities() =>
      (_api as GlobalAccountApi).getAuthCapabilities();

  Future<bool> loginGlobalWithPassword({
    required GlobalAccountIdentity identity,
    required String password,
    required String consentVersion,
    required String locale,
    required bool privacyConsentGranted,
  }) async {
    if (isBusy ||
        password.isEmpty ||
        consentVersion.trim().isEmpty ||
        !privacyConsentGranted) {
      return false;
    }
    return _guard(() async {
      _accountTransitioning = true;
      try {
        await _drainCloudSync();
        session = await (_api as GlobalCodeAuthApi).loginWithPassword(
          identity: identity,
          password: password,
          consentVersion: consentVersion,
          locale: locale,
        );
        await _prepareAuthenticatedNotificationSession(
          privacyConsentGranted: true,
        );
        isPreviewMode = false;
        await refreshCare();
        await refreshCareInvitations();
        await _refreshRemoteNotificationUnreadCount();
        await refreshMemberProfile();
        await refreshActivityGoals();
        unawaited(refreshHealthWarningCloudState());
        _careInvitationPollBackoffIndex = 0;
        _scheduleCareInvitationPoll(const Duration(seconds: 30));
      } finally {
        await _finishAccountTransition();
      }
    });
  }

  Future<VerificationChallenge> requestGlobalLoginCode({
    required GlobalAccountIdentity identity,
    required String locale,
  }) => (_api as GlobalCodeAuthApi).requestLoginCode(
    identity: identity,
    locale: locale,
  );

  Future<bool> loginGlobalWithCode({
    required GlobalAccountIdentity identity,
    required VerificationChallenge challenge,
    required String code,
    required String locale,
    required String consentVersion,
    required bool privacyConsentGranted,
    bool ageConfirmed = false,
  }) async {
    if (isBusy ||
        !privacyConsentGranted ||
        consentVersion.trim().isEmpty ||
        !RegExp(r'^\d{6}$').hasMatch(code.trim())) {
      return false;
    }
    return _guard(() async {
      _accountTransitioning = true;
      try {
        await _drainCloudSync();
        session = await (_api as GlobalCodeAuthApi).loginWithCode(
          identity: identity,
          challengeId: challenge.id,
          code: code.trim(),
          ageConfirmed: ageConfirmed,
          consentVersion: consentVersion,
          locale: locale,
        );
        await _prepareAuthenticatedNotificationSession(
          privacyConsentGranted: true,
        );
        isPreviewMode = false;
        await refreshCare();
        await refreshCareInvitations();
        await _refreshRemoteNotificationUnreadCount();
        await refreshMemberProfile();
        await refreshActivityGoals();
        unawaited(refreshHealthWarningCloudState());
        _careInvitationPollBackoffIndex = 0;
        _scheduleCareInvitationPoll(const Duration(seconds: 30));
      } finally {
        await _finishAccountTransition();
      }
    });
  }

  Future<Map<String, Object?>> globalLegalDocument(String path) =>
      (_api as GlobalAccountApi).getGlobalLegalDocument(path);

  Future<VerificationChallenge> requestGlobalVerification({
    required GlobalAccountIdentity identity,
    required String purpose,
    required String locale,
  }) => (_api as GlobalAccountApi).requestVerification(
    identity: identity,
    purpose: purpose,
    locale: locale,
  );

  Future<bool> registerGlobalWithoutVerification({
    required GlobalAccountIdentity identity,
    required String password,
    required String locale,
    required bool privacyConsentGranted,
    bool ageConfirmed = false,
    String? consentVersion,
  }) async {
    if (isBusy ||
        !ageConfirmed ||
        !privacyConsentGranted ||
        consentVersion == null ||
        consentVersion.isEmpty) {
      return false;
    }
    return _guard(() async {
      _accountTransitioning = true;
      try {
        await _drainCloudSync();
        session = await (_api as GlobalAccountApi).registerWithoutVerification(
          identity: identity,
          password: password,
          locale: locale,
          consentVersion: consentVersion,
          ageConfirmed: ageConfirmed,
        );
        await _prepareAuthenticatedNotificationSession(
          privacyConsentGranted: privacyConsentGranted,
        );
        isPreviewMode = false;
        await refreshMemberProfile();
        await refreshActivityGoals();
        await refreshCare();
        await refreshCareInvitations();
        await _refreshRemoteNotificationUnreadCount();
        _careInvitationPollBackoffIndex = 0;
        _scheduleCareInvitationPoll(const Duration(seconds: 30));
      } finally {
        await _finishAccountTransition();
      }
    });
  }

  Future<bool> completeGlobalVerification({
    required VerificationChallenge challenge,
    required String code,
    required String password,
    required bool resetPassword,
    required String locale,
    required bool privacyConsentGranted,
    bool ageConfirmed = false,
    String? consentVersion,
    GlobalAccountIdentity? registrationIdentity,
    Map<String, String> analysisConsentVersions = const {},
  }) async {
    if (isBusy || _disposed) return false;
    if ((!resetPassword && !ageConfirmed) ||
        !privacyConsentGranted ||
        consentVersion == null ||
        consentVersion.trim().isEmpty) {
      return false;
    }
    return _guard(() async {
      _accountTransitioning = true;
      try {
        await _drainCloudSync();
        try {
          session = await (_api as GlobalAccountApi).completeVerification(
            challengeId: challenge.id,
            code: code.trim(),
            password: password,
            resetPassword: resetPassword,
            locale: locale,
            consentVersion: consentVersion,
            ageConfirmed: ageConfirmed,
            analysisConsentVersions: analysisConsentVersions,
          );
        } on ApiException catch (error) {
          // A lost response can follow a committed account/code transaction.
          // Never replay registration or a consumed code to recover it.
          final uncertain =
              !resetPassword &&
              (error.code == 'NETWORK_TIMEOUT' ||
                  error.code == 'NETWORK_UNAVAILABLE' ||
                  error.code == 'AUTH_IDENTITY_MISSING' ||
                  // An invalid success body can follow a committed request.
                  ((error.statusCode ?? 0) >= 200 &&
                      (error.statusCode ?? 0) < 300) ||
                  (error.statusCode ?? 0) >= 500);
          if (!uncertain) rethrow;
          final api = _api;
          if (registrationIdentity != null && api is GlobalCodeAuthApi) {
            try {
              session = await (api as GlobalCodeAuthApi).loginWithPassword(
                identity: registrationIdentity,
                password: password,
                consentVersion: consentVersion,
                locale: locale,
              );
            } catch (_) {
              throw const ApiException(
                '注册结果暂未确认，请使用密码登录，无需重复注册',
                code: 'REGISTRATION_CONFIRMATION_REQUIRED',
              );
            }
          } else {
            throw const ApiException(
              '注册结果暂未确认，请使用密码登录，无需重复注册',
              code: 'REGISTRATION_CONFIRMATION_REQUIRED',
            );
          }
        }
        try {
          await _prepareAuthenticatedNotificationSession(
            privacyConsentGranted: privacyConsentGranted,
          );
        } catch (_) {
          if (resetPassword) rethrow;
          throw const ApiException(
            '账号已创建，请使用密码登录',
            code: 'ACCOUNT_CREATED_SIGN_IN_REQUIRED',
          );
        }
        isPreviewMode = false;
        final generation = _sessionGeneration;
        for (final refresh in <Future<void> Function()>[
          refreshMemberProfile,
          () => refreshActivityGoals(reportGlobalError: resetPassword),
          () => refreshCare(reportGlobalError: resetPassword),
          refreshCareInvitations,
          _refreshRemoteNotificationUnreadCount,
        ]) {
          if (!_isCurrentSessionGeneration(generation)) break;
          try {
            await refresh();
          } catch (_) {
            if (resetPassword) rethrow;
            // Account creation and local owner preparation already succeeded.
            // Optional page data must not turn success into a code failure.
          }
        }
        _careInvitationPollBackoffIndex = 0;
        _scheduleCareInvitationPoll(const Duration(seconds: 30));
      } finally {
        await _finishAccountTransition();
      }
    });
  }

  Future<void> loadCycleHealth() async {
    final generation = _sessionGeneration;
    if (session == null) return;
    final rows = <HealthRecord>[];
    for (final metric in [
      HealthMetric.sleep,
      HealthMetric.bodyTemperature,
      HealthMetric.heartRate,
      HealthMetric.hrv,
    ]) {
      if (!shouldShowHealthMetric(metric)) continue;
      rows.addAll(
        await _healthStore.range(
          metric: metric,
          start: DateTime.now().subtract(const Duration(days: 180)),
          end: DateTime.now(),
        ),
      );
      if (!_isCurrentSessionGeneration(generation)) return;
    }
    cycles.updateHealth(rows);
  }

  final CycleNotifications? cycleNotifications;
  late final CycleTrackingService cycles = CycleTrackingService(
    _healthStore is CycleStore ? _healthStore as CycleStore : null,
    remote: _api is CycleRemote ? _api as CycleRemote : null,
    notifications: cycleNotifications,
  );
  final HealthStore _healthStore;
  final WearableBridge _wearable;
  final AppPaymentBridge _paymentBridge;
  final StoreKitPurchaseBridge _storeKitPurchaseBridge;
  final WechatAuthBridge _wechatAuthBridge;
  int _wechatLoginGeneration = 0;
  bool isWechatLoginInProgress = false;
  GlobalWechatPhoneBinding? pendingGlobalWechatBinding;
  bool get canCancelWechatLogin =>
      isWechatLoginInProgress && !_accountTransitioning;
  final AppNotificationService _notificationService;
  final List<Duration> _pushRegistrationRetryDelays;
  final HealthSyncService _syncService;
  late NotificationInboxRepository _notificationInboxRepository;
  late NotificationInboxService _notificationInboxService;
  static const NotificationRouteService _notificationRouteService =
      NotificationRouteService();
  final DeviceStateMachine deviceMachine = DeviceStateMachine();

  StreamSubscription<WearableEvent>? _wearableEvents;
  StreamSubscription<DeviceConnectionState>? _deviceStates;
  StreamSubscription<List<ConnectivityResult>>? _connectivity;
  StreamSubscription<Map<String, Object?>>? _pushReceivedEvents;
  StreamSubscription<Map<String, Object?>>? _pushOpenedEvents;
  StreamSubscription<bool>? _pushPermissionEvents;
  StreamSubscription<void>? _pushRegistrationReadyEvents;
  Timer? _careInvitationPollTimer;
  int _careInvitationPollBackoffIndex = 0;
  bool _appIsForeground = true;
  Timer? _deviceDetailsPollTimer;
  Object? _deviceDetailsRequest;
  bool get _deviceDetailsRefreshing => _deviceDetailsRequest != null;
  Object? _watchHistoryFollowUp;
  bool _deviceDetailsRefreshQueued = false;
  Timer? _measurementTimeout;
  // 同账号同指标也可能连续重测，不能仅靠 session/metric 区分迟到的启动或停止回包。
  int _measurementOperationGeneration = 0;
  Completer<void>? _measurementStartCancellation;
  Future<void>? _measurementStopInFlight;
  HealthMetric? _activeMeasurementMetric;
  bool measurementAwaitingResult = false;
  bool _accountTransitioning = false;
  Future<void>? _logoutPending;
  Future<void>? _activeCloudSync;
  bool _disposed = false;
  int _deviceSyncGeneration = 0;
  int _wearableRestoreGeneration = 0;
  Future<void>? _wearableRestoreInFlight;
  Future<void>? _wearableConnectInFlight;
  bool _firstRingBindingPending = false;
  bool _firstRingBindingDecisionPending = false;
  bool _ringInitializationGuardReadable = false;
  Object? _bindingHistoryRecoveryToken;
  Object? _devicePreparationRecoveryToken;
  Future<void>? _ringInitializationCompletion;
  int _ringInitializationReceiptRevision = 0;
  Completer<void>? _ringInitializationReceiptWaiter;
  bool _nativeRingInitializationPending = false;
  RingInitializationStage? _ringInitializationStage;
  String? _ringInitializationOperationId;
  String? _ringInitializationOwner;
  String? _ringInitializationDeviceId;
  int? _firstRingInitializationReconnectGeneration;
  bool _firstRingInitializationReconnectScheduled = false;
  (int, String, String)? _firstInitializationDiagnosticScope;
  bool get _isFirstInitializationDiagnosticContinuation {
    final scope = _firstInitializationDiagnosticScope;
    return scope != null &&
        scope.$1 == _sessionGeneration &&
        scope.$2 == _healthOwnerFor(session) &&
        scope.$3 ==
            (_diagnosticDevice ?? connectedDevice ?? rememberedDevice)?.id;
  }

  bool get isRingInitializationPending => _firstRingBindingPending;
  bool get isDeviceSyncPreparing =>
      _bindingHistoryRecoveryToken != null ||
      _devicePreparationRecoveryToken != null;
  bool get canRetryDeviceSyncPreparation =>
      !_disposed &&
      _privacyConsentGranted &&
      _firstRingBindingPending &&
      connectedDevice != null &&
      !_accountTransitioning &&
      !isDeviceSyncPreparing &&
      !isDeviceHistorySyncing &&
      _activeMeasurementMetric == null &&
      _measurementStopInFlight == null &&
      activeSport == null &&
      _startingSport == null &&
      !isDeviceSettingsLoading &&
      !isDeviceSettingsWriting &&
      deviceFeatureBusy.isEmpty &&
      !isDeviceReconnecting &&
      session != null &&
      !isLocalMode &&
      !isPreviewMode;
  bool get isRingInitializationConnecting =>
      _firstRingBindingPending &&
      (_wearableConnectInFlight != null ||
          _firstRingInitializationReconnectScheduled ||
          isDeviceReconnecting);
  bool _rememberedDeviceReadFailed = false;
  // Internal diagnostic only. Consumer UI uses ordinary connection/sync feedback.
  String? _firstRingBindingStatus;
  String? get firstRingBindingStatus => _firstRingBindingStatus == null
      ? null
      : appStatusCopy(_firstRingBindingStatus!);
  set firstRingBindingStatus(String? value) => _firstRingBindingStatus = value;
  Future<void>? _wearableReconnectInFlight;
  int _wearableReconnectGeneration = 0;
  bool _wearableAccountRecoveryAllowed = true;
  bool _wearableNeedsDisconnect = false;
  bool _wearableRecoverySuspended = false;
  DeviceInfo? rememberedDevice;
  // 提示语跟随当前连接；断开时继续使用已保存目标。它不参与识别、绑定或数据路由。
  bool get usesDevicePrompts =>
      (connectedDevice ?? rememberedDevice)?.isWatch == true;

  String _deviceStatusCopy(String value) =>
      appStatusCopy(value, genericDevice: usesDevicePrompts);

  bool _rememberedDeviceAllowsAutomaticRecovery = true;
  bool get _canRecoverRememberedDevice =>
      rememberedDevice != null && _rememberedDeviceAllowsAutomaticRecovery;
  String? get _rememberedDeviceConfirmationMessage =>
      rememberedDevice != null && !_rememberedDeviceAllowsAutomaticRecovery
      ? '保存的戒指需要确认，请点重新连接'
      : null;
  bool isWearableRecovering = false;
  Timer? _wearableRecoveryRetryTimer;
  int _wearableRecoveryRetryAttempt = 0;
  Timer? _ringProximityTimer;
  bool get _iosQRingRecovery =>
      !kIsWeb &&
      defaultTargetPlatform == TargetPlatform.iOS &&
      rememberedDevice?.sdkSource == WearableSdkSource.qring;
  String? _wearableRecoveryMessage;
  String? get wearableRecoveryMessage => _wearableRecoveryMessage == null
      ? null
      : _deviceStatusCopy(_wearableRecoveryMessage!);
  set wearableRecoveryMessage(String? value) {
    _ringProximityTimer?.cancel();
    _ringProximityTimer = null;
    _wearableRecoveryMessage = value;
  }

  // Do not infer distance from a link transition. An iOS ring may already be
  // in range while its SDK registration and capability handshake finish.
  void _showProximityWait() {
    const prompt = '等待戒指靠近，靠近后会自动连接';
    if (!_iosQRingRecovery) {
      wearableRecoveryMessage = prompt;
      return;
    }
    if (_ringProximityTimer != null || _wearableRecoveryMessage == prompt) {
      return;
    }
    wearableRecoveryMessage = null;
    final target = rememberedDevice?.id;
    final owner = _sessionGeneration;
    final recovery = _wearableRestoreGeneration;
    _ringProximityTimer = Timer(const Duration(seconds: 3), () {
      _ringProximityTimer = null;
      if (_disposed ||
          owner != _sessionGeneration ||
          recovery != _wearableRestoreGeneration ||
          _wearableRecoverySuspended ||
          !isWearableRecovering ||
          !_canRecoverRememberedDevice ||
          rememberedDevice?.id != target ||
          connectedDevice != null) {
        return;
      }
      wearableRecoveryMessage = prompt;
      notifyListeners();
    });
  }

  String _activeHealthOwner = 'anonymous';
  ({DeviceInfo device, int generation})? _accountWearableResume;
  DeviceInfo? _latestDeviceDetails;
  String? _deviceSyncErrorMessage;
  // 页面按本次同步结果显示重试，不依赖某句中文包含哪些字。
  bool get deviceHistoryNeedsRetry => _deviceSyncErrorMessage != null;

  Future<void>? _deviceSettingsRefresh;
  int _deviceSettingsGeneration = 0;
  Future<void> _notificationIngestTail = Future<void>.value();
  bool _notificationStorageReady = false;
  Future<void>? _careInvitationRefresh;
  Future<void>? _pushRegistration;
  int? _pushRegistrationGeneration;
  Timer? _pushRegistrationRetryTimer;
  int _pushRegistrationRetryAttempt = 0;
  int _sessionGeneration = 0;
  int? _careShareSaveGeneration;
  int? _connectedDeviceSessionGeneration;
  int? _activeMeasurementSessionGeneration;
  String _notificationOwnerId = 'anonymous';
  bool _privacyConsentGranted = false;

  bool isBooting = true;
  bool isBusy = false;
  bool isDeviceSyncing = false;
  Future<void> _ringLocalWrites = Future<void>.value();
  var _ringCapabilities = (sharing: false, care: false, firmware: false);
  bool _ringCapabilitiesPending = false;
  bool _ringFirmwareBusy = false;

  void _setRingFirmwareBusy(bool value) {
    _ringFirmwareBusy = value;
    if (!_disposed) notifyListeners();
  }

  // The connection read has two stages: health history, then sport history.
  // Keep the consumer busy state until both SDK reads and local imports settle.
  (int, String, Object)? _initialDeviceHistorySync;
  ({int session, int sync, String device, Set<String> metrics})?
  _coolWearCapabilityHistoryRetry;
  bool _coolWearCapabilityHistoryRetryUsed = false;
  bool get _usesCoolWearAndroid =>
      !kIsWeb &&
      defaultTargetPlatform == TargetPlatform.android &&
      connectedDevice?.sdkSource == WearableSdkSource.coolwear;
  bool get isDeviceHistorySyncing =>
      isDeviceSyncing ||
      (_usesCoolWearAndroid &&
          ((_initialDeviceHistorySync?.$1 == _sessionGeneration &&
                  _initialDeviceHistorySync?.$2 == connectedDevice?.id) ||
              (_sportHistoryRefresh?.$1 == _sessionGeneration &&
                  _sportHistoryRefresh?.$2 == connectedDevice?.id)));
  bool get isDeviceReconnecting => _wearableReconnectInFlight != null;
  double deviceSyncProgress = 0;
  bool isPreviewMode = false;
  bool _localMode = false;
  Session? session;
  int selectedTab = 0;
  String? _errorMessage;
  bool? _errorUsesDeviceTerms;
  String? get errorMessage => _errorMessage == null
      ? null
      : appStatusCopy(
          _errorMessage!,
          genericDevice: _errorUsesDeviceTerms ?? usesDevicePrompts,
        );
  set errorMessage(String? value) {
    _errorUsesDeviceTerms = null;
    _errorMessage = value;
  }

  void _setDiscoveryError(String message) {
    errorMessage = message;
    _errorUsesDeviceTerms = true;
  }

  String? _measurementErrorMessage;
  String? get measurementErrorMessage => _measurementErrorMessage == null
      ? null
      : _deviceStatusCopy(_measurementErrorMessage!);
  set measurementErrorMessage(String? value) =>
      _measurementErrorMessage = value;
  HealthRecord? _measurementResult;
  DateTime? _measurementStartedAt;
  (int, String)? _measurementResultOwner;
  HealthRecord? get measurementResult =>
      _measurementResultOwner == (_sessionGeneration, connectedDevice?.id)
      ? _measurementResult
      : null;
  int measurementProgress = 0;
  bool measurementWearConfirmed = true;
  List<num> measurementSamples = const [];
  int measurementSampleFrequency = 250;
  String _storageStatus = '正在准备数据';
  String get storageStatus => appStatusCopy(_storageStatus);
  set storageStatus(String value) => _storageStatus = value;
  String _sdkStatus = '等待连接';
  String get sdkStatus => _deviceStatusCopy(_sdkStatus);
  set sdkStatus(String value) => _sdkStatus = value;
  ({String owner, String id, DateTime at})? _lastCompletedRead;

  // This records device-to-phone completion only. It is not a server receipt.
  DateTime? get lastDeviceReadAt {
    final device = connectedDevice ?? rememberedDevice;
    if (device == null) return null;
    final read = _lastCompletedRead;
    final time =
        read != null &&
            read.owner == ringExperienceOwner &&
            read.id == device.id
        ? read.at
        : device.lastSyncAt;
    return time != null && !time.isAfter(DateTime.now())
        ? time.toLocal()
        : null;
  }

  int get unreadRingReplies {
    if (!isAuthenticated || !ringSharingEnabled) return 0;
    final state = <String, bool>{};
    for (final item in notifications) {
      final id = (item['event_id'] ?? item['eventId'])?.toString() ?? '';
      if (isRingShareNotice(id)) state[id] = item['is_read'] == false;
    }
    for (final event in notificationInboxEvents) {
      if (isRingShareNotice(event.eventId)) {
        state[event.eventId] = !event.isRead;
      }
    }
    return state.values.where((unread) => unread).length;
  }

  String _syncStatus = '尚未同步';
  String get syncStatus => _deviceStatusCopy(_syncStatus);
  set syncStatus(String value) => _syncStatus = value;
  int deviceSyncReceivedRecords = 0;
  String _cloudSyncStatus = '尚未上传';
  String get cloudSyncStatus => appStatusCopy(_cloudSyncStatus);
  set cloudSyncStatus(String value) => _cloudSyncStatus = value;
  DeviceInfo? connectedDevice;
  DeviceCapabilities? capabilities;
  DeviceCapabilityState deviceCapabilityState =
      DeviceCapabilityState.disconnected;
  SportMode? activeSport;
  (int, String)? _sportRecoveryScope;
  bool sportConnectionInterrupted = false;
  SportMode? _startingSport;
  int _sportStartGeneration = 0;
  bool _sportStartDispatched = false;
  bool get isSportStarting => _startingSport != null;
  Completer<void>? _deviceSyncIdle;
  (int, String?, Future<void>)? _sportHistoryRefresh;
  bool sportPaused = false;
  Map<String, num> liveSportData = const {};
  DateTime? _liveSportHeartRateAt;

  /// 仅展示当前运动收到的新鲜心率；不拿最近一次历史测量冒充实时值。
  int? get liveSportHeartRate {
    if (activeSport == null ||
        sportPaused ||
        !isMetricAvailableInRelease(HealthMetric.heartRate) ||
        _liveSportHeartRateAt == null ||
        DateTime.now().difference(_liveSportHeartRateAt!) >
            const Duration(seconds: 30)) {
      return null;
    }
    final value = liveSportData['heartRate'];
    return value != null && value.isFinite && value >= 20 && value <= 250
        ? value.toInt()
        : null;
  }

  List<DeviceInfo> scannedDevices = const [];
  DeviceScanIssue? deviceScanIssue;
  int _deviceScanGeneration = 0;
  bool get supportsBondedDeviceSelection =>
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS) &&
      _wearable is WearableBondedDeviceSelectionBridge;
  List<HealthRecord> healthRecords = const [];
  int _healthCacheReadRevision = 0;
  final Map<String, Map<String, String>> _sleepStatusesByDevice = {};
  final Set<Future<void>> _pendingSleepWrites = {};
  bool _sleepReadFailedDuringSync = false;
  Map<String, String> get sleepReadStatuses {
    final deviceId = connectedDevice?.id ?? rememberedDevice?.id;
    if (deviceId != null) {
      return Map.unmodifiable(_sleepStatusesByDevice[deviceId] ?? const {});
    }
    return Map.unmodifiable({
      for (final statuses in _sleepStatusesByDevice.values) ...statuses,
    });
  }

  List<SportRecord> sportRecords = const [];
  SportHistoryReadStatus _sportHistoryReadStatus = SportHistoryReadStatus.idle;
  (int, String?)? _sportHistoryReadScope;
  SportHistoryReadStatus get sportHistoryReadStatus =>
      _sportHistoryReadScope == (_sessionGeneration, connectedDevice?.id)
      ? _sportHistoryReadStatus
      : SportHistoryReadStatus.idle;
  List<Map<String, Object?>> careMembers = const [];
  List<Map<String, Object?>> careInvitations = const [];
  String _careStatus = '等待加载';
  String get careStatus => appStatusCopy(_careStatus);
  set careStatus(String value) => _careStatus = value;
  String? careErrorMessage;
  String _careInvitationStatus = '等待加载';
  String get careInvitationStatus => appStatusCopy(_careInvitationStatus);
  set careInvitationStatus(String value) => _careInvitationStatus = value;
  List<Map<String, Object?>> aiArticles = const [];
  List<Map<String, Object?>> aiMessages = const [];
  String? articleCategoryLoadError;
  String? articleListLoadError;
  String? articleDetailLoadError;
  List<Map<String, Object?>> notifications = const [];
  List<NotificationEvent> notificationInboxEvents = const [];
  int notificationUnreadCount = 0;
  int? remoteNotificationUnreadCount;
  NotificationRouteIntent? pendingNotificationRoute;
  bool notificationPermissionEnabled = false;
  PushDeviceRegistrationState pushDeviceRegistrationState =
      PushDeviceRegistrationState.idle;
  String? pushDeviceRegistrationIssueCode;
  Duration? pushDeviceRegistrationRetryDelay;
  int get pushDeviceRegistrationRetryAttempt => _pushRegistrationRetryAttempt;
  List<Map<String, Object?>> orders = const [];
  List<Map<String, Object?>> addresses = const [];
  String? addressLoadError;
  int _addressReadRevision = 0;
  List<Map<String, Object?>> shopCart = const [];
  Map<String, Object?> memberProfile = const {};
  String? memberProfileReadError;
  final Map<int, String> _aiSessionIds = {};
  String _aiStatus = '等待加载';
  String get aiStatus => appStatusCopy(_aiStatus);
  set aiStatus(String value) => _aiStatus = value;
  String _notificationStatus = '等待加载';
  String get notificationStatus => appStatusCopy(_notificationStatus);
  set notificationStatus(String value) => _notificationStatus = value;
  String _orderStatus = '等待加载';
  String get orderStatus => appStatusCopy(_orderStatus);
  set orderStatus(String value) => _orderStatus = value;
  int stepGoal = 10000;
  double distanceGoal = 6;
  int calorieGoal = 800;
  String distanceUnit = '公里';
  String temperatureUnit = '摄氏度（℃）';
  Map<String, bool> autoMeasureSettings = const {};
  Map<String, AutoMeasureIntervalSetting> autoMeasureIntervals = const {};
  bool isDeviceSettingsLoading = false;
  bool isDeviceSettingsWriting = false;
  Map<DeviceFeature, Map<String, Object?>> deviceFeatureData = const {};
  Set<DeviceFeature> deviceFeatureBusy = const {};
  int cameraShutterSequence = 0;
  int cameraRemoteStopSequence = 0;
  int heartRateWarning = 120;
  bool heartRateWarningSupported = false;
  String _deviceSettingsStatus = '连接戒指后可读取';
  String get deviceSettingsStatus => _deviceStatusCopy(_deviceSettingsStatus);
  set deviceSettingsStatus(String value) => _deviceSettingsStatus = value;
  HealthWarningSettings healthWarningSettings = const HealthWarningSettings();
  List<HealthWarningAlert> healthWarningAlerts = const [];
  HealthWarningAlert? activeHealthWarningAlert;
  final HeartRateReminderEngine _heartRateReminders;
  final HealthReminderNotifications _healthReminderNotifications;
  Future<void> _healthReminderWrites = Future.value();
  ReadingReminderSettings readingReminderSettings =
      const ReadingReminderSettings();
  bool readingReminderSettingsSaving = false;
  int _readingReminderSettingsRevision = 0;
  bool ringReminderVibrationBusy = false;
  final List<Map<String, Object?>> _connectionDiagnostics = [];
  List<Map<String, Object?>> get connectionDiagnostics =>
      List.unmodifiable(_connectionDiagnostics);
  bool get healthReminderRingVibrationAvailable =>
      _healthReminderRingVibrationAvailable;
  Future<RingReminderHapticResult> testHealthReminderRingVibration({
    required String expectedOwner,
  }) => _pulseReminderRing(expectedOwner: expectedOwner);
  final ReadingReminderEngine _readingReminderEngine = ReadingReminderEngine();
  Future<bool> saveReadingReminderSettings(
    ReadingReminderSettings value, {
    required String expectedOwner,
  }) => _saveReadingReminderSettings(value, expectedOwner);
  ReminderNotificationPermission healthReminderNotificationPermission =
      ReminderNotificationPermission.unavailable;
  bool get canSaveHealthReminder => _canSaveHealthReminder;
  void _notifyHealthReminderListeners() {
    if (!_disposed) notifyListeners();
  }

  bool get automaticHealthRemindersAvailable =>
      _automaticHealthRemindersAvailable;
  List<HealthWarningAlert> get healthReminderEvents => _healthReminderEvents;
  bool canOpenHealthReminderEvent(String? id) =>
      _canOpenHealthReminderEvent(id);
  Future<void> refreshHealthReminderPermissions({bool request = false}) =>
      _refreshHealthReminderPermissions(request: request);
  Future<HealthWarningAlert?> recordHealthReminderSymptoms(
    Set<HealthReminderSymptom> symptoms,
  ) => _recordHealthReminderSymptoms(symptoms);
  Future<bool> updateHealthReminderAction(
    String id, {
    required String expectedOwner,
    bool acknowledged = false,
    bool dialRequested = false,
    bool notificationRequested = false,
    bool ringVibrationRequested = false,
    bool ringVibrationAcknowledged = false,
  }) => _updateHealthReminderAction(
    id,
    expectedOwner: expectedOwner,
    acknowledged: acknowledged,
    dialRequested: dialRequested,
    notificationRequested: notificationRequested,
    ringVibrationRequested: ringVibrationRequested,
    ringVibrationAcknowledged: ringVibrationAcknowledged,
  );
  String? healthReminderCsv(String id, {required String expectedOwner}) =>
      _healthReminderCsv(id, expectedOwner: expectedOwner);
  Future<bool> deleteHealthReminder(
    String id, {
    required String expectedOwner,
  }) => _deleteHealthReminder(id, expectedOwner: expectedOwner);
  NotificationEvent? activeCareInvitationAlert;

  bool get isAuthenticated => session != null;

  /// iOS offers one optional local-use path from the primary login screen.
  /// It never suppresses normal account restoration or login capabilities.
  bool get supportsLocalOnlyUse =>
      isGlobalEdition && defaultTargetPlatform == TargetPlatform.iOS;
  bool get isLocalMode => _localMode && session == null;
  DeviceConnectionState get deviceState => deviceMachine.state;
  HealthMetric? get activeMeasurementMetric => _activeMeasurementMetric;
  // 对话框只能结束自己启动的测量；指标相同不代表操作归属相同。
  int get measurementOperationToken => _measurementOperationGeneration;

  Map<HealthMetric, HealthRecord> get latestByMetric {
    final result = <HealthMetric, HealthRecord>{};
    final policy = healthReleasePolicy;
    final sleepDeviceId = (connectedDevice ?? rememberedDevice)?.id;
    for (final record in healthRecords) {
      if (!policy.allowsMetric(record.metric)) continue;
      // Match loadLatestSleepDay even while the shared recent cache still
      // contains a different device's last night after a switch.
      if (record.metric == HealthMetric.sleep &&
          sleepDeviceId != null &&
          record.deviceId != sleepDeviceId) {
        continue;
      }
      if (policy.hasWatchMeasurementScope &&
          WellnessReleasePolicy.watchMeasurementMetrics.contains(
            record.metric,
          ) &&
          !policy.isCurrentWatchMeasurementRecord(record)) {
        continue;
      }
      // Use the same transport check as the activity and sleep summaries.
      // Other metrics retain their own legacy record and visibility rules.
      if (const {
            HealthMetric.steps,
            HealthMetric.distance,
            HealthMetric.calories,
            HealthMetric.sleep,
          }.contains(record.metric) &&
          !hasSaneWearableTransportValues(record)) {
        continue;
      }
      result.putIfAbsent(record.metric, () => record);
    }
    return result;
  }

  Set<DeviceFeature> get visibleDeviceFeatures {
    final current = capabilities;
    if (!_hasResolvedDeviceCapabilities || current == null) {
      return const <DeviceFeature>{};
    }
    const screenOnlyFeatures = <DeviceFeature>{
      DeviceFeature.watchFaces,
      DeviceFeature.photoWatchFace,
      DeviceFeature.screenDisplay,
    };
    return current.features
        .intersection(current.integratedFeatures)
        .difference(screenOnlyFeatures)
        .where(_allowsDeviceFeature)
        .toSet();
  }

  bool get _hasResolvedDeviceCapabilities =>
      deviceCapabilityState == DeviceCapabilityState.ready ||
      (deviceCapabilityState == DeviceCapabilityState.disconnected &&
          connectedDevice != null &&
          capabilities != null);

  bool shouldShowHealthMetric(HealthMetric metric) =>
      isMetricAvailableInRelease(metric) &&
      _currentRingAllowsMetric(metric) &&
      connectedDevice != null &&
      _hasResolvedDeviceCapabilities &&
      capabilities?.supports(metric) == true;

  // 握手给出了历史读取能力，但这几款戒指不一定每次都重发活动和睡眠能力位。
  // 只允许浏览保存的数据；不能用历史数据解锁测量、同步指令或其他型号的卡片。
  bool get _canBrowseIntermittentRingHistory {
    final device = connectedDevice;
    return device != null &&
        deviceCapabilityState == DeviceCapabilityState.ready &&
        capabilities?.supportsHistorySync == true &&
        WearableDeviceClassifier.transportForScopedId(device.id) ==
            WearableTransport.coolwear &&
        const {'R7Pro', 'HR05', 'R7Ultra'}.contains(device.model);
  }

  // 睡眠历史的查看权限独立于首页卡片和设备采集能力。
  bool get canOpenSleepOverview =>
      isMetricAvailableInRelease(HealthMetric.sleep);

  bool get showHomeSleepOverview {
    final device = connectedDevice ?? rememberedDevice;
    if (device == null) return canOpenSleepOverview;
    // Some watches advertise only a generic name and report the model later.
    // Use the model to identify the watch, never to grant a sleep capability.
    final isWatch =
        device.isWatch ||
        WearableSdkSource.watchFamilyForName(device.model ?? '') ==
            device.sdkSource;
    if (!isWatch) return canOpenSleepOverview;
    return deviceCapabilityState == DeviceCapabilityState.ready &&
        shouldShowHealthMetric(HealthMetric.sleep);
  }

  bool get canBrowseSavedActivity =>
      isMetricAvailableInRelease(HealthMetric.steps) &&
      _canBrowseIntermittentRingHistory;

  HomeHealthCardLayout? _homeLayout;
  HomeHealthCardLayout get homeHealthCardLayout {
    final layout = _homeLayout;
    if (layout != null && layout.wellness == isWellnessOnly) return layout;
    return _homeLayout = HomeHealthCardLayout(wellness: isWellnessOnly);
  }

  set homeHealthCardLayout(HomeHealthCardLayout value) => _homeLayout = value;

  bool homeHealthCardsLoading = false;
  bool _homeHealthCardsSaving = false;
  int _homeHealthCardsRevision = 0;
  String get homeHealthCardOwner => _healthOwnerFor(session);
  String get ringExperienceOwner => '$homeHealthCardOwner:$_sessionGeneration';

  List<HealthMetric> get homeHealthCardMetrics => homeHealthCardLayout.visible
      .where(shouldShowHealthMetric)
      .toList(growable: false);

  Future<void> loadHomeHealthCards() async {
    final vault = _vault;
    final owner = homeHealthCardOwner;
    final generation = _sessionGeneration;
    final revision = ++_homeHealthCardsRevision;
    homeHealthCardsLoading = true;
    var layout = HomeHealthCardLayout();
    try {
      if (vault is HomeHealthCardsVault) {
        layout = await (vault as HomeHealthCardsVault).readHomeHealthCards(
          owner,
        );
      }
    } catch (_) {
      // A display preference read must not prevent login or access to records.
    }
    if (_disposed ||
        generation != _sessionGeneration ||
        owner != homeHealthCardOwner ||
        revision != _homeHealthCardsRevision) {
      return;
    }
    homeHealthCardLayout = layout;
    homeHealthCardsLoading = false;
    notifyListeners();
  }

  Future<bool> saveHomeHealthCards(
    HomeHealthCardLayout layout, {
    required String expectedOwner,
  }) async {
    final vault = _vault;
    if (homeHealthCardsLoading ||
        _homeHealthCardsSaving ||
        expectedOwner != homeHealthCardOwner ||
        vault is! HomeHealthCardsVault) {
      return false;
    }
    final generation = _sessionGeneration;
    _homeHealthCardsSaving = true;
    ++_homeHealthCardsRevision;
    try {
      await (vault as HomeHealthCardsVault).writeHomeHealthCards(
        expectedOwner,
        layout,
      );
      if (_disposed ||
          generation != _sessionGeneration ||
          expectedOwner != homeHealthCardOwner) {
        return false;
      }
      ++_homeHealthCardsRevision;
      homeHealthCardsLoading = false;
      homeHealthCardLayout = layout;
      notifyListeners();
      return true;
    } catch (_) {
      return false;
    } finally {
      _homeHealthCardsSaving = false;
    }
  }

  bool canMeasureHealthMetric(HealthMetric metric) =>
      healthReleasePolicy.allowsManualMeasurement(metric) &&
      _currentRingAllowsMetric(metric) &&
      connectedDevice != null &&
      _hasResolvedDeviceCapabilities &&
      _supportsManualHealthMetric(metric);

  bool _supportsManualHealthMetric(HealthMetric metric) =>
      healthReleasePolicy.hasWatchMeasurementScope &&
          WellnessReleasePolicy.watchMeasurementMetrics.contains(metric)
      ? capabilities?.manualMetrics?.contains(metric) == true
      : capabilities?.supportsManualMeasurement(metric) == true;

  List<Map<String, Object?>> get pendingCareInvitations =>
      careInvitations.where(_isPendingCareInvitation).toList(growable: false);

  bool get notificationServiceConfigured => _notificationService.isConfigured;

  String _notificationOwnerFor(Session? value) {
    final memberId = value?.memberId.trim() ?? '';
    final accountIdentity = memberId.isNotEmpty
        ? 'member:$memberId'
        : value == null
        ? ''
        : 'account:${value.accountKey.trim()}';
    if (accountIdentity.isEmpty) return 'anonymous';
    if (accountIdentity == 'account:') {
      throw StateError('Authenticated session has no stable account key');
    }
    return sha256
        .convert(utf8.encode('saydian-notification-owner:$accountIdentity'))
        .toString();
  }

  String _healthOwnerFor(Session? value) {
    final memberId = value?.memberId.trim() ?? '';
    final accountIdentity = memberId.isNotEmpty
        ? 'member:$memberId'
        : value == null
        ? ''
        : 'account:${value.accountKey.trim()}';
    if (accountIdentity.isEmpty) return 'anonymous';
    if (accountIdentity == 'account:') {
      throw StateError('Authenticated session has no stable account key');
    }
    return sha256
        .convert(utf8.encode('saydian-health-owner:$accountIdentity'))
        .toString();
  }

  void _switchNotificationOwner(Session? value) {
    _notificationOwnerId = _notificationOwnerFor(value);
    _notificationInboxRepository = StoredNotificationInboxRepository(
      _healthStore,
      ownerId: _notificationOwnerId,
    );
    _notificationInboxService = NotificationInboxService(
      _notificationInboxRepository,
    );
    notificationInboxEvents = const [];
    notificationUnreadCount = 0;
  }

  int _advanceSessionGeneration(Session? value) {
    final nextOwner = _healthOwnerFor(value);
    syncDiagnostics.clear(
      discardPendingFor: nextOwner != _activeHealthOwner
          ? _activeHealthOwner
          : null,
    );
    _diagnosticDevice = null;
    _sessionGeneration++;
    // 恢复列表可能含上个账号的绑定标识。切换会话就撤下旧列表，迟到的查询也不能再发布。
    scannedDevices = const [];
    deviceScanIssue = null;
    _activeHealthOwner = nextOwner;
    cycles.setOwner(value == null ? null : _activeHealthOwner);
    _heartRateReminders.reset();
    _readingReminderEngine.reset();
    readingReminderSettings = const ReadingReminderSettings();
    readingReminderSettingsSaving = false;
    _readingReminderSettingsRevision++;
    ringReminderVibrationBusy = false;
    unawaited(
      _healthReminderNotifications
          .setOwner(value == null ? null : _activeHealthOwner)
          .catchError((Object _) {}),
    );
    _careInvitationRefresh = null;
    _pushRegistration = null;
    _pushRegistrationRetryTimer?.cancel();
    _pushRegistrationRetryTimer = null;
    _pushRegistrationRetryAttempt = 0;
    pushDeviceRegistrationRetryDelay = null;
    if (value != null ||
        (pushDeviceRegistrationState !=
                PushDeviceRegistrationState.unregistered &&
            pushDeviceRegistrationState !=
                PushDeviceRegistrationState.unregisterRetryPending)) {
      pushDeviceRegistrationState = PushDeviceRegistrationState.idle;
      pushDeviceRegistrationIssueCode = null;
    }
    _invalidateDeviceSync();
    _cancelMeasurementWait();
    _measurementTimeout = null;
    _activeMeasurementMetric = null;
    _activeMeasurementSessionGeneration = null;
    measurementProgress = 0;
    measurementSamples = const [];
    _clearAccountScopedMemory();
    _switchNotificationOwner(value);
    homeHealthCardLayout = HomeHealthCardLayout();
    unawaited(loadHomeHealthCards());
    return _sessionGeneration;
  }

  void _clearAccountScopedMemory() {
    _connectionDiagnostics.clear();
    healthRecords = const [];
    _sleepStatusesByDevice.clear();
    _pendingSleepWrites.clear();
    _sleepReadFailedDuringSync = false;
    sportRecords = const [];
    healthWarningAlerts = const [];
    activeHealthWarningAlert = null;
    activeCareInvitationAlert = null;
    activeSport = null;
    _sportRecoveryScope = null;
    sportConnectionInterrupted = false;
    _startingSport = null;
    sportPaused = false;
    liveSportData = const {};
    careMembers = const [];
    careInvitations = const [];
    memberProfile = const {};
    memberProfileReadError = null;
    aiMessages = const [];
    _aiSessionIds.clear();
    orders = const [];
    addresses = const [];
    addressLoadError = null;
    _addressReadRevision++;
    notifications = const [];
    remoteNotificationUnreadCount = null;
    cloudSyncStatus = session == null ? '未登录，数据仅保存在本机' : '尚未上传';
  }

  Future<bool> _switchHealthOwnerAndLoad(
    Session? value, {
    required int expectedGeneration,
    bool loadCache = true,
  }) async {
    try {
      await _healthStore.switchOwner(_healthOwnerFor(value));
      if (!_isCurrentSessionGeneration(expectedGeneration)) return false;
      unawaited(cycles.load().catchError((Object _) {}));
      if (!_isCurrentSessionGeneration(expectedGeneration)) return false;
      await _loadReadingReminderSettings(expectedGeneration);
      if (!_isCurrentSessionGeneration(expectedGeneration)) return false;
      if (!loadCache) return true;
      await _refreshHealthRecordCache(expectedGeneration: expectedGeneration);
      if (!_isCurrentSessionGeneration(expectedGeneration)) return false;
      final alerts = await _healthStore.healthWarningAlerts();
      if (!_isCurrentSessionGeneration(expectedGeneration)) return false;
      final sports = await _healthStore.localSportRecords();
      if (!_isCurrentSessionGeneration(expectedGeneration)) return false;
      healthWarningAlerts = healthAlertsAvailable
          ? alerts
          : alerts
                .where(
                  (event) =>
                      event.reminder?.kind == HealthReminderKind.symptoms ||
                      isPersonalReadingReminder(event.reminder),
                )
                .toList();
      sportRecords = sports.map(healthReleasePolicy.projectSport).toList();
      await _consumeHealthReminderOpen();
      return true;
    } catch (_) {
      if (_isCurrentSessionGeneration(expectedGeneration)) {
        _clearAccountScopedMemory();
        storageStatus = '本机数据暂时无法读取';
      }
      return false;
    }
  }

  bool _isCurrentSessionGeneration(int value) =>
      !_disposed && value == _sessionGeneration;

  Future<void> _ensureStableSessionOwnerKey() async {
    final current = session;
    if (current == null ||
        current.memberId.trim().isNotEmpty ||
        current.accountKey.trim().isNotEmpty) {
      return;
    }
    final stabilized = current.copyWith(
      accountKey: 'local-${const Uuid().v4()}',
    );
    final replaced = await _vault.writeSessionIfUnchanged(current, stabilized);
    if (replaced) {
      session = stabilized;
      return;
    }
    final latest = await _vault.readSession();
    if (latest == null ||
        (latest.memberId.trim().isEmpty && latest.accountKey.trim().isEmpty)) {
      throw StateError('Unable to establish a stable session owner');
    }
    session = latest;
  }

  static bool _isPendingCareInvitation(Map<String, Object?> invitation) {
    final raw = invitation['examine_status'] ?? invitation['examineStatus'];
    if (raw is num) return raw.toInt() == 0;
    final value = '${raw ?? ''}'.trim().toLowerCase();
    return value == '0' || value == 'pending' || value == 'waiting';
  }

  static String? _careInvitationId(Map<String, Object?> invitation) {
    final value = '${invitation['id'] ?? invitation['invitation_id'] ?? ''}'
        .trim();
    return RegExp(r'^[A-Za-z0-9._:-]{1,160}$').hasMatch(value) ? value : null;
  }

  List<SportMode> get availableSportModes {
    final reported = capabilities?.sportModes;
    if (connectedDevice == null ||
        !_hasResolvedDeviceCapabilities ||
        reported == null) {
      return const [];
    }
    return SportMode.values.where(reported.contains).toList(growable: false);
  }

  Future<void> initialize() async {
    unawaited(refreshAppDisplayConfig());
    unawaited(refreshModuleVisibility());
    unawaited(refreshRingCapabilities());
    _deviceStates = deviceMachine.changes.listen((_) => notifyListeners());
    _connectivity = Connectivity().onConnectivityChanged.listen((results) {
      if (results.any((result) => result != ConnectivityResult.none) &&
          session != null) {
        unawaited(synchronizeCloud());
        prepareSyncDiagnostics();
        syncDiagnostics.flushPending();
      }
    });
    var healthStoreRecoveryPending = false;
    try {
      await _healthStore.initialize();
      _notificationStorageReady = true;
      final recoveryStatus = _healthStore;
      final recoveryNotice = recoveryStatus is HealthStoreRecoveryStatus
          ? (recoveryStatus as HealthStoreRecoveryStatus).recoveryNotice
          : null;
      healthStoreRecoveryPending = recoveryStatus is HealthStoreRecoveryStatus
          ? (recoveryStatus as HealthStoreRecoveryStatus).recoveryPending
          : false;
      storageStatus = recoveryNotice ?? '数据已安全保存在本机';
    } catch (_) {
      storageStatus = '本机数据暂时无法读取';
    }
    _pushReceivedEvents = _notificationService.receivedEvents.listen(
      (payload) =>
          unawaited(_handleNotificationPayload(payload).catchError((_) {})),
    );
    _pushOpenedEvents = _notificationService.openedEvents.listen(
      (payload) => unawaited(
        _handleNotificationPayload(payload, opened: true).catchError((_) {}),
      ),
    );
    _pushPermissionEvents = _notificationService.permissionChanges.listen((
      enabled,
    ) {
      if (_disposed || session == null || !_privacyConsentGranted) return;
      notificationPermissionEnabled = enabled;
      if (enabled) {
        unawaited(_registerPushDevice(resetBackoff: true));
      }
      notifyListeners();
    });
    _pushRegistrationReadyEvents = _notificationService.registrationReadyEvents
        .listen((_) {
          if (_disposed || session == null || !_privacyConsentGranted) return;
          unawaited(_registerPushDevice(resetBackoff: true));
        });
    try {
      await _notificationService.initialize();
    } catch (_) {
      // Push is optional; login and local health data remain available.
    }
    try {
      healthWarningSettings = await _vault.readHealthWarningSettings();
    } catch (_) {
      healthWarningSettings = const HealthWarningSettings();
    }
    try {
      shopCart = await _vault.readShopCart();
    } catch (_) {
      shopCart = const [];
    }
    var sessionReadSucceeded = false;
    try {
      final persistedSession = await _vault.readSession();
      session = persistedSession;
      if (session != null) await _ensureStableSessionOwnerKey();
      sessionReadSucceeded = true;
    } catch (_) {
      errorMessage = '安全存储初始化失败';
    }
    try {
      _privacyConsentGranted = await _vault.readPrivacyConsentGranted();
    } catch (_) {
      _privacyConsentGranted = false;
    }
    // Local use is an explicit secondary action, never the default startup
    // route, even when a previous local-use consent was saved.
    _localMode = false;
    if (_notificationStorageReady &&
        sessionReadSucceeded &&
        !healthStoreRecoveryPending) {
      try {
        final migrationHandled = await _vault
            .readLegacyHealthMigrationHandled();
        if (!migrationHandled) {
          final persistedSession = session;
          if (persistedSession != null && !isGlobalEdition) {
            // v5 and earlier had no account column. Only the account already
            // persisted when this migration is first observed may adopt those
            // records; a later login never inherits another user's history.
            await _healthStore.adoptLegacyData(
              healthOwnerId: _healthOwnerFor(persistedSession),
              notificationOwnerId: _notificationOwnerFor(persistedSession),
            );
          }
          await _vault.writeLegacyHealthMigrationHandled();
        }
      } catch (_) {
        storageStatus = '本机旧版本数据暂时无法读取';
      }
    }
    final sessionGeneration = _advanceSessionGeneration(session);
    if (_notificationStorageReady) {
      await _switchHealthOwnerAndLoad(
        session,
        expectedGeneration: sessionGeneration,
      );
    }
    // Subscribe after the health owner is known, before starting restoration.
    // The push permission check and inbox must not delay the BLE handshake.
    try {
      _wearableEvents = _wearable.events.listen(
        _handleWearableEvent,
        onError: (_) {
          sdkStatus = '设备连接服务暂时不可用';
          notifyListeners();
        },
      );
    } catch (_) {
      sdkStatus = '设备连接服务暂时不可用';
    }
    if (_allowAutomaticWearableRestore &&
        (!supportsLocalOnlyUse || session != null || isLocalMode)) {
      await _updateWearableRecoveryContext();
      unawaited(restoreWearableConnection());
    }
    await _refreshPushPermission();
    if (_notificationStorageReady) await _refreshNotificationInboxState();
    unawaited(refreshReadOnlyHealthFeatures());
    isBooting = false;
    notifyListeners();
    unawaited(refreshAiArticles());
    if (session != null) {
      if (_api is CloudHealthRecordReader) {
        unawaited(synchronizeCloud());
      }
      unawaited(refreshHealthWarningCloudState());
      unawaited(refreshCare());
      unawaited(refreshCareInvitations());
      unawaited(_registerPushDevice(resetBackoff: true));
      unawaited(_refreshRemoteNotificationUnreadCount());
      unawaited(refreshMemberProfile());
      unawaited(refreshActivityGoals());
      _scheduleCareInvitationPoll(const Duration(seconds: 30));
    }
  }

  Future<bool> login(
    String username,
    String password, {
    bool privacyConsentGranted = false,
  }) async {
    if (isBusy) return false;
    if (username.trim().isEmpty || password.isEmpty) {
      errorMessage = '请输入账号和密码';
      notifyListeners();
      return false;
    }
    return _guard(() async {
      _accountTransitioning = true;
      try {
        await _drainCloudSync();
        session = await _api.login(username.trim(), password);
        await _prepareAuthenticatedNotificationSession(
          privacyConsentGranted: privacyConsentGranted,
        );
        isPreviewMode = false;
        await refreshCare();
        await refreshCareInvitations();
        await _refreshRemoteNotificationUnreadCount();
        await refreshMemberProfile();
        await refreshActivityGoals();
        unawaited(refreshHealthWarningCloudState());
        _careInvitationPollBackoffIndex = 0;
        _scheduleCareInvitationPoll(const Duration(seconds: 30));
      } finally {
        await _finishAccountTransition();
      }
    });
  }

  Future<bool> loginWithWechat({
    required bool privacyConsentGranted,
    String? appId,
    String? consentVersion,
    String? locale,
    bool ageConfirmed = false,
  }) async {
    if (isBusy || _disposed) return false;
    if (!privacyConsentGranted) {
      errorMessage = '请先同意用户协议与隐私政策';
      notifyListeners();
      return false;
    }
    final api = _api;
    if (api is! SaydianWechatAuthApi) {
      errorMessage = '微信登录暂不可用，请使用手机号登录';
      notifyListeners();
      return false;
    }
    final generation = ++_wechatLoginGeneration;
    bool isCurrent() => !_disposed && generation == _wechatLoginGeneration;
    isBusy = true;
    isWechatLoginInProgress = true;
    pendingGlobalWechatBinding = null;
    errorMessage = null;
    notifyListeners();
    try {
      await _vault.writePrivacyConsentGranted(true);
      if (!isCurrent()) return false;
      _privacyConsentGranted = true;
      final authorization = await _wechatAuthBridge.authorize(appId: appId);
      if (authorization == null || !isCurrent()) return false;
      Session authenticated;
      if (isGlobalEdition) {
        if (api is! GlobalWechatAuthApi ||
            consentVersion?.trim().isEmpty != false ||
            locale?.trim().isEmpty != false) {
          throw const ApiException(
            '微信登录暂不可用，请使用手机号登录',
            code: 'WECHAT_AUTH_CONFIG_MISSING',
          );
        }
        final result = await (api as GlobalWechatAuthApi).loginGlobalWithWechat(
          code: authorization.code,
          state: authorization.state,
          platform: switch (defaultTargetPlatform) {
            TargetPlatform.android => 'android',
            TargetPlatform.iOS => 'ios',
            _ => 'unsupported',
          },
          consentVersion: consentVersion!.trim(),
          locale: locale!.trim(),
          ageConfirmed: ageConfirmed,
        );
        if (!isCurrent()) return false;
        final binding = result.binding;
        if (binding != null) {
          pendingGlobalWechatBinding = binding;
          return false;
        }
        authenticated = result.session!;
      } else {
        authenticated = await (api as SaydianWechatAuthApi).loginWithWechat(
          code: authorization.code,
        );
      }
      if (!isCurrent()) return false;
      _accountTransitioning = true;
      await _drainCloudSync();
      if (!isCurrent()) return false;
      await _vault.writeSession(authenticated);
      if (!isCurrent()) return false;
      session = authenticated;
      await _prepareAuthenticatedNotificationSession(
        privacyConsentGranted: true,
        canContinue: isCurrent,
      );
      if (!isCurrent()) return false;
      isPreviewMode = false;
      await refreshCare();
      if (!isCurrent()) return false;
      await refreshCareInvitations();
      if (!isCurrent()) return false;
      await _refreshRemoteNotificationUnreadCount();
      if (!isCurrent()) return false;
      await refreshMemberProfile();
      if (!isCurrent()) return false;
      await refreshActivityGoals();
      if (!isCurrent()) return false;
      unawaited(refreshHealthWarningCloudState());
      _careInvitationPollBackoffIndex = 0;
      _scheduleCareInvitationPoll(const Duration(seconds: 30));
      return true;
    } on PlatformException catch (error) {
      if (isCurrent()) {
        errorMessage = switch (error.code) {
          'WECHAT_NOT_INSTALLED' => '请先安装微信',
          'WECHAT_UNSUPPORTED' => '请更新微信后重试',
          'WECHAT_AUTH_DENIED' => '未同意微信授权',
          'WECHAT_AUTH_TIMEOUT' => '微信授权已超时，请重试',
          'WECHAT_AUTH_SEND_FAILED' => '无法调起微信，请稍后重试',
          'WECHAT_AUTH_CONFIG_MISSING' => '微信登录暂不可用，请使用手机号登录',
          _ => '微信登录失败，请重试',
        };
      }
      return false;
    } on ApiException catch (error) {
      if (isCurrent()) {
        errorMessage = error.statusCode == 404 || error.statusCode == 405
            ? '微信登录暂不可用，请使用手机号登录'
            : _apiErrorMessage(error, fallback: '微信登录失败，请重试');
      }
      return false;
    } catch (_) {
      if (isCurrent()) errorMessage = '微信登录暂不可用，请使用手机号登录';
      return false;
    } finally {
      if (isCurrent()) {
        await _finishAccountTransition();
        isBusy = false;
        isWechatLoginInProgress = false;
        notifyListeners();
      }
    }
  }

  Future<VerificationChallenge> requestGlobalWechatPhoneCode({
    required GlobalWechatPhoneBinding binding,
    required GlobalAccountIdentity identity,
    required String consentVersion,
    required String locale,
  }) => (_api as GlobalWechatAuthApi).requestGlobalWechatPhoneCode(
    binding: binding,
    identity: identity,
    consentVersion: consentVersion,
    locale: locale,
  );

  Future<bool> bindGlobalWechatPhone({
    required GlobalWechatPhoneBinding binding,
    required VerificationChallenge challenge,
    required String code,
    required String consentVersion,
    required String locale,
    bool ageConfirmed = false,
  }) async {
    if (isBusy || !RegExp(r'^\d{6}$').hasMatch(code.trim())) return false;
    return _guard(() async {
      _accountTransitioning = true;
      try {
        await _drainCloudSync();
        final authenticated = await (_api as GlobalWechatAuthApi)
            .bindGlobalWechatPhone(
              binding: binding,
              challenge: challenge,
              ageConfirmed: ageConfirmed,
              code: code.trim(),
              consentVersion: consentVersion,
              locale: locale,
            );
        await _vault.writeSession(authenticated);
        session = authenticated;
        pendingGlobalWechatBinding = null;
        await _prepareAuthenticatedNotificationSession(
          privacyConsentGranted: true,
        );
        isPreviewMode = false;
        await refreshCare();
        await refreshCareInvitations();
        await _refreshRemoteNotificationUnreadCount();
        await refreshMemberProfile();
        await refreshActivityGoals();
        unawaited(refreshHealthWarningCloudState());
        _careInvitationPollBackoffIndex = 0;
        _scheduleCareInvitationPoll(const Duration(seconds: 30));
      } finally {
        await _finishAccountTransition();
      }
    });
  }

  void cancelWechatLogin({bool force = false}) {
    if (!isWechatLoginInProgress || (!force && !canCancelWechatLogin)) return;
    ++_wechatLoginGeneration;
    isWechatLoginInProgress = false;
    isBusy = false;
    _accountTransitioning = false;
    unawaited(_wechatAuthBridge.cancel());
    if (!_disposed) notifyListeners();
  }

  Future<bool> sendSmsCode({
    required String mobile,
    required String usage,
  }) async {
    final normalized = mobile.trim();
    if (!RegExp(r'^1\d{10}$').hasMatch(normalized)) {
      errorMessage = '请输入正确的中国大陆手机号';
      notifyListeners();
      return false;
    }
    final api = _api;
    if (api is! SaydianSmsAuthApi) {
      errorMessage = '短信服务暂时无法使用，请稍后再试';
      notifyListeners();
      return false;
    }
    return _guard(
      () => (api as SaydianSmsAuthApi).sendSmsCode(
        mobile: normalized,
        usage: usage,
      ),
    );
  }

  Future<bool> register(
    String mobile,
    String password, {
    String? code,
    String? nickname,
    bool privacyConsentGranted = false,
  }) async {
    if (!RegExp(r'^1\d{10}$').hasMatch(mobile.trim())) {
      errorMessage = '请输入正确的中国大陆手机号';
      notifyListeners();
      return false;
    }
    if (password.length < 6) {
      errorMessage = '密码至少需要 6 位';
      notifyListeners();
      return false;
    }
    final smsApi = _api is SaydianSmsAuthApi ? _api as SaydianSmsAuthApi : null;
    if (smsApi != null && !RegExp(r'^\d{4,6}$').hasMatch(code?.trim() ?? '')) {
      errorMessage = '请输入收到的短信验证码';
      notifyListeners();
      return false;
    }
    return _guard(() async {
      _accountTransitioning = true;
      try {
        await _drainCloudSync();
        await _vault.writePrivacyConsentGranted(privacyConsentGranted);
        _privacyConsentGranted = privacyConsentGranted;
        session = smsApi == null
            ? await _api.register(mobile.trim(), password)
            : await smsApi.registerWithSms(
                mobile: mobile.trim(),
                code: code!.trim(),
                password: password,
                nickname: nickname?.trim().isNotEmpty == true
                    ? nickname!.trim()
                    : 'Say Ring 用户${mobile.trim().substring(7)}',
              );
        await _prepareAuthenticatedNotificationSession(
          privacyConsentGranted: privacyConsentGranted,
        );
        isPreviewMode = false;
        await refreshCare();
        await refreshCareInvitations();
        await _refreshRemoteNotificationUnreadCount();
        await refreshMemberProfile();
        await refreshActivityGoals();
        _careInvitationPollBackoffIndex = 0;
        _scheduleCareInvitationPoll(const Duration(seconds: 30));
      } finally {
        await _finishAccountTransition();
      }
    });
  }

  Future<bool> resetPassword({
    required String mobile,
    required String code,
    required String password,
  }) async {
    final normalized = mobile.trim();
    if (!RegExp(r'^1\d{10}$').hasMatch(normalized)) {
      errorMessage = '请输入正确的中国大陆手机号';
      notifyListeners();
      return false;
    }
    if (!RegExp(r'^\d{4,6}$').hasMatch(code.trim())) {
      errorMessage = '请输入收到的短信验证码';
      notifyListeners();
      return false;
    }
    if (password.length < 6) {
      errorMessage = '密码至少需要 6 位';
      notifyListeners();
      return false;
    }
    final api = _api;
    if (api is! SaydianSmsAuthApi) {
      errorMessage = '找回密码服务暂时无法使用，请稍后再试';
      notifyListeners();
      return false;
    }
    return _guard(() async {
      _accountTransitioning = true;
      try {
        await _drainCloudSync();
        session = await (api as SaydianSmsAuthApi).resetPassword(
          mobile: normalized,
          code: code.trim(),
          password: password,
        );
        await _prepareAuthenticatedNotificationSession(
          privacyConsentGranted: _privacyConsentGranted,
        );
        isPreviewMode = false;
        await _refreshRemoteNotificationUnreadCount();
        _careInvitationPollBackoffIndex = 0;
        _scheduleCareInvitationPoll(const Duration(seconds: 30));
      } finally {
        await _finishAccountTransition();
      }
    });
  }

  Future<void> _prepareAuthenticatedNotificationSession({
    required bool privacyConsentGranted,
    bool Function()? canContinue,
  }) async {
    _localMode = false;
    await _ensureStableSessionOwnerKey();
    if (canContinue?.call() == false) return;
    _privacyConsentGranted = privacyConsentGranted;
    await _vault.writePrivacyConsentGranted(privacyConsentGranted);
    if (canContinue?.call() == false) return;
    final previousDevice = connectedDevice;
    final sameOwner =
        session != null && _activeHealthOwner == _healthOwnerFor(session);
    final disconnected = await _pauseWearableForAccountTransition();
    if (canContinue?.call() == false) return;
    final generation = _advanceSessionGeneration(session);
    final storageReady = await _switchHealthOwnerAndLoad(
      session,
      expectedGeneration: generation,
    );
    if (!_isCurrentSessionGeneration(generation)) return;
    if (storageReady && sameOwner && previousDevice != null && disconnected) {
      _accountWearableResume = (device: previousDevice, generation: generation);
    }
    if (!privacyConsentGranted || session == null) {
      notificationPermissionEnabled = false;
      await _notificationService.deactivate();
    } else {
      try {
        await _notificationService.activateAfterPrivacyConsent();
        notificationPermissionEnabled = await _notificationService
            .isPermissionEnabled();
      } catch (_) {
        notificationPermissionEnabled = false;
      }
      unawaited(_registerPushDevice(resetBackoff: true));
    }
    if (_notificationStorageReady) await _refreshNotificationInboxState();
  }

  Future<bool> _pauseWearableForAccountTransition() async {
    _wearableReconnectGeneration++;
    _accountWearableResume = null;
    _wearableAccountRecoveryAllowed = false;
    _wearableRecoverySuspended = true;
    rememberedDevice = null;
    isWearableRecovering = false;
    wearableRecoveryMessage = null;
    final bindingBridge = _wearable;
    if (bindingBridge is WearableBindingManagementBridge) {
      await (bindingBridge as WearableBindingManagementBridge)
          .setRecoveryContext(
            ownerKey: null,
            profile: WearableUserProfile.fromMember(
              memberProfile,
              targetSteps: stepGoal,
            ),
          );
    }
    final hasNativeSession =
        connectedDevice != null ||
        _wearableConnectInFlight != null ||
        _wearableRestoreInFlight != null ||
        deviceState != DeviceConnectionState.disconnected ||
        _wearableNeedsDisconnect;
    _connectedDeviceSessionGeneration = null;
    _invalidateDeviceSync();
    final metric = _activeMeasurementMetric;
    _cancelMeasurementWait();
    _measurementTimeout = null;
    _activeMeasurementMetric = null;
    _activeMeasurementSessionGeneration = null;
    measurementSamples = const [];
    measurementProgress = 0;
    if (!hasNativeSession) return true;
    _wearableNeedsDisconnect = true;
    if (metric != null) {
      try {
        await _wearable
            .stopMeasurement(metric)
            .timeout(const Duration(seconds: 5));
      } catch (_) {
        // Disconnect below remains required even when stopping a measurement fails.
      }
    }
    try {
      await disconnectDevice(clearLocalStateOnFailure: true);
      // A connect/authentication callback may finish after native disconnect.
      // Drain it before opening another account or reconnecting the same owner.
      await _wearableConnectInFlight;
      return true;
    } catch (_) {
      sdkStatus = '请在设备页重新连接戒指';
      return false;
    }
  }

  Future<void> _finishAccountTransition() async {
    final resume = _accountWearableResume;
    _accountWearableResume = null;
    _accountTransitioning = false;
    if (resume != null &&
        session != null &&
        _isCurrentSessionGeneration(resume.generation)) {
      // Same-owner reauthentication is an explicit fresh native connection,
      // not reassignment of the old connection generation.
      await connectDevice(resume.device);
    }
    if (session != null && _api is CloudHealthRecordReader) {
      unawaited(synchronizeCloud());
    }
  }

  void enterPreview() {
    if (session != null || isLocalMode) return;
    isPreviewMode = true;
    errorMessage = null;
    notifyListeners();
  }

  /// Enables the actual local ring companion flow after the UI has recorded
  /// acceptance of the published terms and privacy notice. It never creates
  /// an account, requests the account service, sends health records to the
  /// API, or enables cloud-only features.
  Future<void> enterLocalMode() async {
    if (_disposed || !supportsLocalOnlyUse || session != null || isBusy) {
      return;
    }
    isBusy = true;
    errorMessage = null;
    notifyListeners();
    try {
      _localMode = true;
      isPreviewMode = false;
      _privacyConsentGranted = true;
      await _vault.writePrivacyConsentGranted(true);
      if (_allowAutomaticWearableRestore) {
        await _updateWearableRecoveryContext();
        unawaited(restoreWearableConnection());
      }
    } catch (_) {
      _localMode = false;
      _privacyConsentGranted = false;
      errorMessage = '本机使用暂时无法准备，请稍后重试';
    } finally {
      isBusy = false;
      if (!_disposed) notifyListeners();
    }
  }

  /// Leaves the anonymous, in-memory review preview without touching account
  /// storage, health records, Bluetooth or the backend.
  void exitPreview() {
    if (!isPreviewMode || session != null) return;
    isPreviewMode = false;
    selectedTab = 0;
    notifyListeners();
  }

  Future<void> logout() => _logoutPending ??= _performLogout().whenComplete(
    () => _logoutPending = null,
  );

  Future<void> _performLogout() async {
    cancelWechatLogin(force: true);
    isBusy = true;
    _accountTransitioning = true;
    notifyListeners();
    Session? expectedSession = session;
    try {
      expectedSession ??= await _vault.readSession();
      await _pauseWearableForAccountTransition();
      await _drainCloudSync();
      if (session != null) {
        await _unregisterPushDevice();
        await _api.logout();
      } else if (expectedSession != null) {
        await _vault.clearSessionIfUnchanged(expectedSession);
      }
    } on ApiException catch (error) {
      errorMessage = _apiErrorMessage(error, fallback: '退出失败，请稍后重试');
    } finally {
      try {
        if (expectedSession == null) {
          if (await _vault.readSession() == null) {
            await _vault.writePrivacyConsentGranted(false);
          }
        } else if (await _vault.clearSessionIfUnchanged(expectedSession) ||
            await _vault.readSession() == null) {
          await _vault.writePrivacyConsentGranted(false);
        }
      } catch (_) {
        // The in-memory session is still cleared immediately below.
      }
      session = null;
      _privacyConsentGranted = false;
      _localMode = false;
      final generation = _advanceSessionGeneration(null);
      await _switchHealthOwnerAndLoad(
        null,
        expectedGeneration: generation,
        loadCache: false,
      );
      isPreviewMode = false;
      memberProfile = const {};
      careMembers = const [];
      careInvitations = const [];
      aiMessages = const [];
      _aiSessionIds.clear();
      notifications = const [];
      remoteNotificationUnreadCount = null;
      pendingNotificationRoute = null;
      _careInvitationPollTimer?.cancel();
      notificationInboxEvents = const [];
      notificationUnreadCount = 0;
      await _notificationService.setBadge(0);
      await _notificationService.deactivate();
      orders = const [];
      addresses = const [];
      addressLoadError = null;
      _addressReadRevision++;
      selectedTab = 0;
      _accountTransitioning = false;
      isBusy = false;
      if (_notificationStorageReady) await _refreshNotificationInboxState();
      notifyListeners();
    }
  }

  Future<bool> deleteAccount() => _guard(() async {
    _accountTransitioning = true;
    try {
      await _drainCloudSync();
      if (session == null) {
        throw const ApiException('快速体验账号无需注销');
      }
      final notificationInboxToClear = _notificationInboxService;
      await _unregisterPushDevice();
      await _api.deleteAccount();
      await _pauseWearableForAccountTransition();
      await _vault.writePrivacyConsentGranted(false);
      session = null;
      _privacyConsentGranted = false;
      _localMode = false;
      final generation = _advanceSessionGeneration(null);
      await _switchHealthOwnerAndLoad(
        null,
        expectedGeneration: generation,
        loadCache: false,
      );
      isPreviewMode = false;
      _careInvitationPollTimer?.cancel();
      pendingNotificationRoute = null;
      careMembers = const [];
      careInvitations = const [];
      remoteNotificationUnreadCount = null;
      if (_notificationStorageReady) await notificationInboxToClear.clear();
      notificationInboxEvents = const [];
      notificationUnreadCount = 0;
      await _notificationService.setBadge(0);
      await _notificationService.deactivate();
    } finally {
      _accountTransitioning = false;
    }
  });

  void selectTab(int index) {
    if (selectedTab != index) {
      selectedTab = index;
      notifyListeners();
    }
    if (index == 1 && connectedDevice != null) {
      unawaited(refreshConnectedDeviceDetails());
    }
    _scheduleDeviceDetailsPoll();
  }

  void _scheduleDeviceDetailsPoll() {
    _deviceDetailsPollTimer?.cancel();
    _deviceDetailsPollTimer = null;
    if (_disposed || !_appIsForeground || selectedTab != 1) return;
    _deviceDetailsPollTimer = Timer.periodic(const Duration(seconds: 15), (_) {
      if (_disposed || !_appIsForeground || selectedTab != 1) return;
      // Also rebuild the battery label when its confirmation becomes stale.
      notifyListeners();
      unawaited(refreshConnectedDeviceDetails(quiet: true));
    });
  }

  void _flushDeviceDetailsRefresh() {
    // Finish the deferred history read before an optional battery/detail poll.
    if (_flushCoolWearCapabilityHistoryRetry()) return;
    if (!_deviceDetailsRefreshQueued || _disposed || !_appIsForeground) return;
    _deviceDetailsRefreshQueued = false;
    unawaited(refreshConnectedDeviceDetails(quiet: true));
  }

  bool _isCurrentDeviceSearch(int scan, int session) =>
      !_accountTransitioning &&
      _isCurrentSessionGeneration(session) &&
      scan == _deviceScanGeneration;

  // 搜索只服务于尚未连接的设备。旧添加页、权限弹窗或缓存查询返回时，
  // 戒指可能已经完成握手；不能再用扫描状态覆盖连接、能力和恢复目标。
  // 保留 rememberedDevice 不阻止搜索，断线后的手动选环仍可正常使用。
  bool get canSearchForDevice =>
      !_disposed &&
      !_accountTransitioning &&
      connectedDevice == null &&
      _wearableConnectInFlight == null &&
      const {
        DeviceConnectionState.disconnected,
        DeviceConnectionState.scanning,
        DeviceConnectionState.error,
      }.contains(deviceState);

  Future<void> scanDevices({bool preserveCandidates = false}) async {
    if (!canSearchForDevice || deviceState == DeviceConnectionState.scanning) {
      return;
    }
    final scan = ++_deviceScanGeneration, session = _sessionGeneration;
    bool current() =>
        _isCurrentDeviceSearch(scan, session) && canSearchForDevice;
    _wearableReconnectGeneration++;
    _wearableRecoverySuspended = true;
    isWearableRecovering = false;
    errorMessage = null;
    deviceScanIssue = null;
    if (!preserveCandidates) scannedDevices = const [];
    try {
      final granted = await _ensureBluetoothPermissions();
      if (!current()) return;
      if (!granted) {
        deviceScanIssue = DeviceScanIssue.permissionsRequired;
        _setDiscoveryError('允许相关权限后使用');
        notifyListeners();
        return;
      }
      await _cancelPendingWearableRestore();
      if (!current()) return;
      if (deviceState == DeviceConnectionState.error) {
        deviceMachine.transition(DeviceConnectionState.disconnected);
      }
      deviceMachine.transition(DeviceConnectionState.scanning);
      notifyListeners();
      final completedDevices = await _wearable.scanDevices();
      if (!current()) return;
      for (final device in completedDevices) {
        _upsertScannedDevice(device);
      }
      sdkStatus = '设备连接服务可用';
      if (deviceState == DeviceConnectionState.scanning) {
        deviceMachine.transition(DeviceConnectionState.disconnected);
      }
    } on WearableSdkNotConfigured catch (_) {
      if (!current()) return;
      sdkStatus = '设备连接服务暂时不可用';
      _setDiscoveryError('此功能暂时无法使用，请稍后再试');
      deviceMachine.transition(DeviceConnectionState.error);
    } on PlatformException catch (error) {
      if (!current()) return;
      deviceScanIssue = switch (error.code) {
        'LOCATION_SERVICE_DISABLED' => DeviceScanIssue.locationServiceDisabled,
        'BLE_PERMISSION_DENIED' ||
        'BLE_PERMISSION_REQUIRED' ||
        'BLUETOOTH_PERMISSION_REQUIRED' => DeviceScanIssue.permissionsRequired,
        _ => null,
      };
      _setDiscoveryError(_wearableErrorMessage(error, fallback: '暂时无法查找戒指'));
      deviceMachine.transition(DeviceConnectionState.error);
    } catch (_) {
      if (!current()) return;
      _setDiscoveryError('暂时无法查找戒指，请稍后重试');
      deviceMachine.transition(DeviceConnectionState.error);
    }
    notifyListeners();
  }

  Future<int> listBondedDevicesForSelection({
    bool preserveCandidates = false,
  }) async {
    if (!canSearchForDevice || !supportsBondedDeviceSelection) {
      return 0;
    }
    // 先扫描再补充系统缓存时，不能清掉本轮刚发现的附近戒指。
    // 独立发起恢复查询仍沿用原行为；轮次和账号校验继续隔离迟到结果。
    if (!preserveCandidates) scannedDevices = const [];
    // 搜索和恢复共用轮次。权限弹窗、系统缓存或 SDK 的结果，都可能在用户离开后才回来。
    final scan = ++_deviceScanGeneration, session = _sessionGeneration;
    bool current() =>
        _isCurrentDeviceSearch(scan, session) && canSearchForDevice;
    errorMessage = null;
    deviceScanIssue = null;
    try {
      final granted = await _ensureBluetoothPermissions();
      if (!current()) return 0;
      if (!granted) {
        deviceScanIssue = DeviceScanIssue.permissionsRequired;
        _setDiscoveryError('允许相关权限后使用');
        notifyListeners();
        return 0;
      }
      await _stopActiveDeviceScan(scan, session);
      if (!current()) return 0;
      await _cancelPendingWearableRestore();
      if (!current()) return 0;
      final bridge = _wearable as WearableBondedDeviceSelectionBridge;
      final bonded = await bridge.listBondedDevicesForSelection();
      if (!current()) return 0;
      for (final device in bonded) {
        _upsertScannedDevice(device);
      }
      sdkStatus = '设备连接服务可用';
      if (bonded.isEmpty && scannedDevices.isEmpty) {
        _setDiscoveryError('没有找到可恢复的戒指');
      }
      notifyListeners();
      return bonded.length;
    } on WearableSdkNotConfigured catch (_) {
      if (!current()) return 0;
      sdkStatus = '设备连接服务暂时不可用';
      _setDiscoveryError('此手机暂不支持读取可恢复的戒指');
    } on PlatformException catch (error) {
      if (!current()) return 0;
      deviceScanIssue = switch (error.code) {
        'BLE_PERMISSION_DENIED' ||
        'BLE_PERMISSION_REQUIRED' ||
        'BLUETOOTH_PERMISSION_REQUIRED' => DeviceScanIssue.permissionsRequired,
        _ => null,
      };
      _setDiscoveryError(
        _wearableErrorMessage(error, fallback: '暂时无法读取可恢复的戒指'),
      );
    } catch (_) {
      if (!current()) return 0;
      _setDiscoveryError('暂时无法读取可恢复的戒指，请稍后重试');
    }
    notifyListeners();
    return 0;
  }

  Future<void> stopDeviceScan({bool resumeRecovery = true}) async {
    final scan = ++_deviceScanGeneration, session = _sessionGeneration;
    await _stopActiveDeviceScan(scan, session);
    if (resumeRecovery && _isCurrentDeviceSearch(scan, session)) {
      _wearableRecoverySuspended = false;
      unawaited(restoreWearableConnection());
    }
  }

  Future<void> _stopActiveDeviceScan(int scan, int session) async {
    if (deviceState != DeviceConnectionState.scanning) return;
    try {
      await _wearable.stopScan();
    } catch (_) {
      // 有的 SDK 会自己结束扫描；重复停止失败不妨碍用户离开。
    }
    if (_isCurrentDeviceSearch(scan, session) &&
        deviceState == DeviceConnectionState.scanning) {
      deviceMachine.transition(DeviceConnectionState.disconnected);
      notifyListeners();
    }
  }

  Future<bool> _ensureBluetoothPermissions() async {
    if (defaultTargetPlatform != TargetPlatform.android) return true;
    final android = await platform_info.DeviceInfoPlugin().androidInfo;
    final permissions = android.version.sdkInt >= 31
        ? [Permission.bluetoothScan, Permission.bluetoothConnect]
        : [Permission.locationWhenInUse];
    final statuses = await permissions.request();
    if (!statuses.values.every((status) => status.isGranted)) return false;
    // Android 11 and older also gate BLE scan results on the system location
    // switch. Check before either vendor scanner starts; permissions alone do
    // not prove that scanning is available. Android 12+ uses nearby devices.
    if (android.version.sdkInt <= 30 &&
        await Permission.locationWhenInUse.serviceStatus !=
            ServiceStatus.enabled) {
      throw PlatformException(
        code: 'LOCATION_SERVICE_DISABLED',
        message: '请开启手机定位后再查找戒指',
      );
    }
    return true;
  }

  Future<void> connectDevice(DeviceInfo device) =>
      _connectDeviceForAttempt(device);

  Future<void> _connectDeviceForAttempt(
    DeviceInfo device, {
    bool initializationContinuation = false,
  }) async {
    if (_ringFirmwareBusy &&
        (connectedDevice != null || rememberedDevice?.id != device.id)) {
      return;
    }
    if (_disposed ||
        _accountTransitioning ||
        _wearableConnectInFlight != null) {
      return;
    }
    final workout = _sportRecoveryScope;
    if (activeSport != null &&
        workout != null &&
        workout.$1 == _sessionGeneration &&
        workout.$2 != device.id.toLowerCase()) {
      errorMessage = '请先结束当前运动，再连接其他戒指';
      _errorUsesDeviceTerms = device.isWatch;
      notifyListeners();
      return;
    }
    // 用户已选中设备，不再接受添加页上一轮扫描的完成或报错。
    ++_deviceScanGeneration;
    final connecting = _connectDevice(
      device,
      initializationContinuation: initializationContinuation,
    );
    _wearableConnectInFlight = connecting;
    try {
      await connecting;
    } finally {
      if (identical(_wearableConnectInFlight, connecting)) {
        _wearableConnectInFlight = null;
        _flushDeviceDetailsRefresh();
        prepareSyncDiagnostics();
        syncDiagnostics.flushPending();
      }
    }
  }

  Future<void> _connectDevice(
    DeviceInfo device, {
    bool initializationContinuation = false,
  }) async {
    final sessionGeneration = _sessionGeneration;
    final connectionOwner = _healthOwnerFor(session);
    int? connectionSyncGeneration;
    var failureCode = SyncDiagnosticCode.connectFailed;
    var connectionFailed = false;
    bool isCurrent() =>
        !_accountTransitioning &&
        _healthOwnerFor(session) == connectionOwner &&
        (connectionSyncGeneration == null ||
            connectionSyncGeneration == _deviceSyncGeneration) &&
        _isCurrentSessionGeneration(sessionGeneration);
    errorMessage = null;
    _invalidateDeviceSync();
    _diagnosticDevice = device;
    syncDiagnostics.begin(
      connectionOwner,
      device.id,
      connectionAttempt: true,
      connectionKind: rememberedDevice == null ? 'first' : 'explicit',
      initializationContinuation: initializationContinuation,
    );
    _diagnose(SyncDiagnosticStage.connect, SyncDiagnosticState.pending);
    _latestDeviceDetails = null;
    try {
      if (_wearableNeedsDisconnect) await disconnectDevice();
      await _cancelPendingWearableRestore();
      if (!isCurrent()) return;
      await _updateWearableRecoveryContext(explicitConnection: true);
      if (!isCurrent()) return;
      connectionSyncGeneration = _deviceSyncGeneration;
      final checksFirstBinding =
          session != null &&
          !isLocalMode &&
          !isPreviewMode &&
          _api is SayRingFirstBindingApi &&
          {
            WearableSdkSource.coolwear,
            WearableSdkSource.qring,
          }.contains(device.sdkSource);
      // 普通绑定上报也会占用终生首次资格。读取本机绑定失败时，先让用户重试，
      // 不能先握手写入新的本地绑定、上报服务器，或把戒指里的旧记录导入当前账号。
      if (checksFirstBinding && _rememberedDeviceReadFailed) {
        throw PlatformException(
          code: 'BINDING_READ_UNAVAILABLE',
          message: '暂时无法读取已保存的戒指，请重新连接',
        );
      }
      await _prepareRingInitializationGuard(
        device,
        allowNewDecision: checksFirstBinding && rememberedDevice == null,
      );
      if (!isCurrent()) return;
      _wearableRecoverySuspended = false;
      if (deviceState == DeviceConnectionState.error) {
        deviceMachine.transition(DeviceConnectionState.disconnected);
      }
      if (deviceState == DeviceConnectionState.scanning) {
        deviceMachine.transition(DeviceConnectionState.connecting);
        try {
          await _wearable.stopScan().timeout(const Duration(seconds: 3));
        } on TimeoutException {
          // Some vendor SDK versions stop their native scanner but never
          // complete the Dart method call. Connecting is safe after the short
          // grace period and must not remain stuck on the add-device page.
        }
      } else {
        deviceMachine.transition(DeviceConnectionState.connecting);
      }
      await _wearable.connect(
        device.id,
        profile: WearableUserProfile.fromMember(
          memberProfile,
          targetSteps: stepGoal,
        ),
      );
      if (!isCurrent()) return;
      final eligible = await _readRememberedRecoveryEligibility();
      if (!isCurrent()) return;
      _wearableAccountRecoveryAllowed = true;
      rememberedDevice = device;
      _rememberedDeviceAllowsAutomaticRecovery = eligible;
      isWearableRecovering = false;
      wearableRecoveryMessage = null;
      _connectedDeviceSessionGeneration = sessionGeneration;
      connectedDevice = _mergeDeviceDetails(device);
      capabilities = null;
      deviceCapabilityState = DeviceCapabilityState.loading;
      deviceMachine.transition(DeviceConnectionState.authenticating);
      await refreshDeviceCapabilities(announceFailure: false);
      if (!isCurrent() || connectedDevice?.id != device.id) return;
      await _releaseAcknowledgedHistoryClear(device);
      if (!isCurrent() || connectedDevice?.id != device.id) return;
      deviceMachine.transition(DeviceConnectionState.syncing);
      syncStatus = '正在同步设备数据';
      deviceMachine.transition(DeviceConnectionState.ready);
      // Authentication is the connection boundary. Historical data is a
      // background follow-up and must not keep the add-device page spinning.
      _diagnose(SyncDiagnosticStage.connect, SyncDiagnosticState.ok);
      if (_ringInitializationStage ==
          RingInitializationStage.decisionRequired) {
        // Persist uncertainty before the request: a lost response cannot be
        // safely retried because the server grants clearing only once.
        await _persistRingInitializationStage(
          RingInitializationStage.decisionUnknown,
        );
        if (!isCurrent() || connectedDevice?.id != device.id) return;
        firstRingBindingStatus = '正在确认首次绑定记录';
        notifyListeners();
        final shouldClear = await _reportConnectedDevice(
          connectedDevice!,
          sessionGeneration,
          initializeFirstBinding: true,
        );
        if (!isCurrent() || connectedDevice?.id != device.id) return;
        if (shouldClear == true) {
          final operationId = _ringInitializationOperationId;
          if (operationId != null) {
            syncDiagnostics.authorizeFirstBinding(device.id, operationId);
          }
          await _initializeFirstRingBinding(device, isCurrent);
          return;
        }
        if (shouldClear == null) {
          _diagnose(
            SyncDiagnosticStage.initialization,
            SyncDiagnosticState.blocked,
            code: SyncDiagnosticCode.decisionUnknown,
          );
          firstRingBindingStatus = '首次绑定记录暂未确认，未清空戒指数据';
          syncStatus = '请重新连接后再同步';
          notifyListeners();
          unawaited(_recoverExistingMemberBindingDecision());
          return;
        }
        await _clearRingInitializationGuard();
        if (!isCurrent() || connectedDevice?.id != device.id) return;
        _firstRingBindingDecisionPending = false;
        // Lifetime binding history prevents another reset; it does not
        // complete an earlier native initialization for this owner/target.
        _firstRingBindingPending = _nativeRingInitializationPending;
        if (!_nativeRingInitializationPending) {
          firstRingBindingStatus = '已有绑定记录，保留戒指数据';
        }
      } else if (_ringInitializationStage == null &&
          !_firstRingBindingDecisionPending) {
        unawaited(_reportConnectedDevice(connectedDevice!, sessionGeneration));
      }
      if (_firstRingBindingPending) {
        _diagnose(
          SyncDiagnosticStage.initialization,
          SyncDiagnosticState.blocked,
          code: SyncDiagnosticCode.initializationPending,
        );
        syncStatus = '设备已连接';
        notifyListeners();
        unawaited(_recoverExistingMemberBindingDecision());
        return;
      }
      unawaited(_syncInitialDeviceData(device.id));
    } on WearableSdkNotConfigured catch (_) {
      if (!isCurrent()) return;
      connectionFailed = true;
      deviceCapabilityState = DeviceCapabilityState.disconnected;
      sdkStatus = '设备连接服务暂时不可用';
      errorMessage = '此功能暂时无法使用，请稍后再试';
      deviceMachine.transition(DeviceConnectionState.error);
    } on PlatformException catch (error) {
      if (!isCurrent()) return;
      failureCode = connectionDiagnosticCode(error.code);
      if (error.code == 'CONNECT_CANCELLED') {
        errorMessage = null;
        if (deviceState != DeviceConnectionState.disconnected) {
          deviceMachine.transition(DeviceConnectionState.disconnected);
        }
      } else {
        connectionFailed = true;
        deviceCapabilityState = DeviceCapabilityState.disconnected;
        errorMessage = _wearableErrorMessage(error, fallback: '设备连接失败');
        deviceMachine.transition(DeviceConnectionState.error);
      }
    } catch (_) {
      if (!isCurrent()) return;
      connectionFailed = true;
      deviceCapabilityState = DeviceCapabilityState.disconnected;
      errorMessage = '连接失败，请将戒指靠近手机后重试';
      deviceMachine.transition(DeviceConnectionState.error);
    }
    if (connectionFailed) {
      _diagnose(
        SyncDiagnosticStage.connect,
        SyncDiagnosticState.failed,
        code: failureCode,
      );
      _errorUsesDeviceTerms = device.isWatch;
    }
    notifyListeners();
  }

  Future<bool> refreshDeviceCapabilities({bool announceFailure = true}) async {
    if (connectedDevice == null) {
      capabilities = null;
      deviceCapabilityState = DeviceCapabilityState.disconnected;
      notifyListeners();
      return false;
    }
    final deviceId = connectedDevice!.id;
    final generation = _sessionGeneration;
    bool isCurrent() =>
        !_accountTransitioning &&
        _isCurrentSessionGeneration(generation) &&
        connectedDevice?.id == deviceId;
    capabilities = null;
    deviceCapabilityState = DeviceCapabilityState.loading;
    notifyListeners();
    try {
      final reported = await _wearable.getCapabilities();
      if (!isCurrent()) return false;
      capabilities = _releaseCapabilities(reported);
      deviceCapabilityState = DeviceCapabilityState.ready;
      _diagnose(SyncDiagnosticStage.capabilities, SyncDiagnosticState.ok);
      notifyListeners();
      return true;
    } on PlatformException catch (error) {
      if (!isCurrent()) return false;
      capabilities = null;
      deviceCapabilityState = DeviceCapabilityState.unavailable;
      _diagnose(
        SyncDiagnosticStage.capabilities,
        SyncDiagnosticState.failed,
        code: SyncDiagnosticCode.capabilitiesMissing,
      );
      if (announceFailure) {
        errorMessage = _wearableErrorMessage(error, fallback: '暂时无法读取此戒指的功能');
      }
    } catch (_) {
      if (!isCurrent()) return false;
      capabilities = null;
      deviceCapabilityState = DeviceCapabilityState.unavailable;
      if (announceFailure) errorMessage = '暂时无法读取此戒指的功能';
    }
    notifyListeners();
    return false;
  }

  Future<void> _prepareRingInitializationGuard(
    DeviceInfo device, {
    required bool allowNewDecision,
  }) async {
    if (session == null ||
        isLocalMode ||
        isPreviewMode ||
        !const {
          WearableSdkSource.qring,
          WearableSdkSource.coolwear,
        }.contains(device.sdkSource)) {
      return;
    }
    final owner = _healthOwnerFor(session);
    final generation = _sessionGeneration;
    final syncGeneration = _deviceSyncGeneration;
    if (_ringInitializationOwner != owner ||
        _ringInitializationDeviceId != device.id) {
      _bindingHistoryRecoveryToken = null;
    }
    _ringInitializationOwner = owner;
    _ringInitializationDeviceId = device.id;
    _ringInitializationGuardReadable = false;
    _ringInitializationOperationId = null;
    // Block unsolicited history while the durable owner/target guard loads.
    _firstRingBindingPending = true;
    _firstRingBindingDecisionPending = true;
    bool isCurrent() =>
        !_disposed &&
        !_accountTransitioning &&
        generation == _sessionGeneration &&
        syncGeneration == _deviceSyncGeneration &&
        owner == _healthOwnerFor(session);
    try {
      final vault = _vault;
      if (vault is! RingInitializationVault) {
        throw StateError('Ring initialization storage unavailable');
      }
      var stage = await (vault as RingInitializationVault)
          .readRingInitializationStage(owner, device.id);
      if (!isCurrent()) return;
      if (stage == null && allowNewDecision) {
        stage = RingInitializationStage.decisionRequired;
        await (vault as RingInitializationVault).writeRingInitializationStage(
          owner,
          device.id,
          stage,
        );
        if (!isCurrent()) return;
      }
      String? operationId;
      if (_api is SayRingBindingDecisionApi) {
        if (vault is! RingInitializationOperationVault) {
          throw StateError('Ring decision request storage unavailable');
        }
        final operationVault = vault as RingInitializationOperationVault;
        operationId = await operationVault.readRingInitializationOperationId(
          owner,
          device.id,
        );
        if (!isCurrent()) return;
        if (operationId == null &&
            stage == RingInitializationStage.decisionRequired) {
          operationId = const Uuid().v4();
          await operationVault.writeRingInitializationRequest(
            owner,
            device.id,
            operationId,
          );
          if (!isCurrent()) return;
        }
        // 旧版 decisionUnknown 没有编号时绝不补造，防止把第二次绑定当原决定。
        if (operationId != null &&
            !isValidRingInitializationOperationId(operationId)) {
          throw const FormatException('Invalid ring operation ID');
        }
      }
      _ringInitializationStage = stage;
      _ringInitializationOperationId = operationId;
      _ringInitializationGuardReadable = true;
      _firstRingBindingDecisionPending =
          stage == RingInitializationStage.decisionRequired ||
          stage == RingInitializationStage.decisionUnknown;
      _nativeRingInitializationPending =
          stage == RingInitializationStage.resetAttempted ||
          stage == RingInitializationStage.historyClearAcknowledged;
      _firstRingBindingPending =
          _firstRingBindingDecisionPending || _nativeRingInitializationPending;
    } catch (_) {
      if (!isCurrent()) return;
      // A failed/malformed read is not evidence that no guard exists.
      _ringInitializationStage = RingInitializationStage.decisionUnknown;
      firstRingBindingStatus = '设备初始化尚未确认';
    }
  }

  Future<void> _persistRingInitializationStage(
    RingInitializationStage stage,
  ) async {
    final owner = _ringInitializationOwner;
    final deviceId = _ringInitializationDeviceId;
    final generation = _deviceSyncGeneration;
    final vault = _vault;
    if (owner == null ||
        deviceId == null ||
        vault is! RingInitializationVault) {
      throw StateError('Ring initialization identity unavailable');
    }
    await (vault as RingInitializationVault).writeRingInitializationStage(
      owner,
      deviceId,
      stage,
    );
    if (generation == _deviceSyncGeneration &&
        owner == _ringInitializationOwner &&
        deviceId == _ringInitializationDeviceId) {
      _ringInitializationStage = stage;
    }
  }

  Future<void> _clearRingInitializationGuard() async {
    final owner = _ringInitializationOwner;
    final deviceId = _ringInitializationDeviceId;
    final generation = _deviceSyncGeneration;
    final vault = _vault;
    if (owner == null ||
        deviceId == null ||
        vault is! RingInitializationVault) {
      throw StateError('Ring initialization identity unavailable');
    }
    await (vault as RingInitializationVault).clearRingInitializationStage(
      owner,
      deviceId,
    );
    if (generation == _deviceSyncGeneration &&
        owner == _ringInitializationOwner &&
        deviceId == _ringInitializationDeviceId) {
      _ringInitializationStage = null;
      _ringInitializationOperationId = null;
    }
  }

  Future<void> _recoverExistingMemberBindingDecision({
    bool startInitialSync = true,
    bool reportFailure = false,
    bool allowDecisionRetry = true,
  }) async {
    final api = _api;
    final ownerSession = session;
    final deviceId = connectedDevice?.id;
    if (_bindingHistoryRecoveryToken != null ||
        (api is! SayRingBindingHistoryApi &&
            api is! SayRingBindingDecisionApi) ||
        ownerSession == null ||
        deviceId == null ||
        isLocalMode ||
        isPreviewMode ||
        !_ringInitializationGuardReadable ||
        _ringInitializationStage != RingInitializationStage.decisionUnknown ||
        _nativeRingInitializationPending) {
      return;
    }
    final generation = _sessionGeneration;
    final syncGeneration = _deviceSyncGeneration;
    final owner = _healthOwnerFor(ownerSession);
    bool isCurrent() =>
        !_disposed &&
        !_accountTransitioning &&
        generation == _sessionGeneration &&
        syncGeneration == _deviceSyncGeneration &&
        owner == _healthOwnerFor(session) &&
        deviceId == connectedDevice?.id &&
        owner == _ringInitializationOwner &&
        deviceId == _ringInitializationDeviceId &&
        deviceState == DeviceConnectionState.ready;
    if (!isCurrent()) return;
    final token = Object();
    _bindingHistoryRecoveryToken = token;
    notifyListeners();
    try {
      // 新请求用持久编号找原决定：尚未提交才可按同编号重试；已发出清空
      // 授权不重放。旧无编号状态只接受可证明的历史，不猜测原来是否清空。
      var confirmed = false;
      final operationId = _ringInitializationOperationId;
      if (operationId != null && api is SayRingBindingDecisionApi) {
        final decisionApi = api as SayRingBindingDecisionApi;
        final status = await decisionApi
            .readRingBindingDecision(
              expectedSession: ownerSession,
              deviceId: deviceId,
              operationId: operationId,
            )
            .timeout(const Duration(seconds: 8));
        if (!isCurrent() ||
            operationId != _ringInitializationOperationId ||
            _ringInitializationStage !=
                RingInitializationStage.decisionUnknown ||
            _nativeRingInitializationPending) {
          return;
        }
        if (status == RingBindingDecisionStatus.clearIssued) return;
        confirmed = status == RingBindingDecisionStatus.preserve;
        if (status == RingBindingDecisionStatus.notFound) {
          if (!allowDecisionRetry) return;
          final device = connectedDevice!;
          final shouldClear = await _reportConnectedDevice(
            device,
            generation,
            initializeFirstBinding: true,
          ).timeout(const Duration(seconds: 8));
          if (!isCurrent() || operationId != _ringInitializationOperationId) {
            return;
          }
          if (shouldClear == true) {
            await _initializeFirstRingBinding(device, isCurrent);
            return;
          }
          confirmed = shouldClear == false;
        }
      } else if (api is SayRingBindingHistoryApi) {
        confirmed = await (api as SayRingBindingHistoryApi)
            .hasPriorBindingBeforeDevice(
              expectedSession: ownerSession,
              deviceId: deviceId,
            )
            .timeout(const Duration(seconds: 8));
      }
      if (!confirmed ||
          !isCurrent() ||
          !_ringInitializationGuardReadable ||
          _ringInitializationStage != RingInitializationStage.decisionUnknown ||
          _nativeRingInitializationPending) {
        return;
      }
      await _clearRingInitializationGuard();
      if (!isCurrent()) return;
      _firstRingBindingDecisionPending = false;
      _firstRingBindingPending = _nativeRingInitializationPending;
      firstRingBindingStatus = '已有绑定记录，保留戒指数据';
      notifyListeners();
      // 旧请求可能从未写入目标行；只补普通连接元数据，不再申请首次清空。
      unawaited(_reportConnectedDevice(connectedDevice!, generation));
      if (startInitialSync && !_firstRingBindingPending && !isDeviceSyncing) {
        unawaited(_syncInitialDeviceData(deviceId));
      }
    } catch (error) {
      // 离线、旧服务端、不匹配或超时只保留待确认，不断开正常蓝牙。
      if (reportFailure && isCurrent()) {
        errorMessage =
            error is ApiException &&
                (error.statusCode == 401 || error.code?.toString() == '401')
            ? '登录已过期，请重新登录后同步'
            : '暂时无法准备同步，请稍后再试';
      }
    } finally {
      if (identical(_bindingHistoryRecoveryToken, token)) {
        _bindingHistoryRecoveryToken = null;
        if (!_disposed) notifyListeners();
      }
    }
  }

  Future<void> _initializeFirstRingBinding(
    DeviceInfo device,
    bool Function() isCurrent,
  ) async {
    // Persist before dispatch. Even an exception can mean the physical
    // command was sent; only its matching native receipt may release it.
    await _persistRingInitializationStage(
      RingInitializationStage.resetAttempted,
    );
    if (!isCurrent() || connectedDevice?.id != device.id) return;
    _firstRingBindingDecisionPending = false;
    _nativeRingInitializationPending = true;
    _diagnose(
      SyncDiagnosticStage.initialization,
      SyncDiagnosticState.pending,
      code: SyncDiagnosticCode.clearRequested,
    );
    firstRingBindingStatus = '首次绑定，正在清空戒指历史数据';
    notifyListeners();
    try {
      final bridge = _wearable;
      if (bridge is! WearableRingDataClearBridge) {
        throw PlatformException(
          code: 'RING_HISTORY_CLEAR_UNSUPPORTED',
          message: '此戒指暂不支持仅清除历史数据，未执行恢复出厂',
        );
      }
      final cleared = await (bridge as WearableRingDataClearBridge)
          .clearRingHistory(
            deviceId: device.id,
            ownerKey: _healthOwnerFor(session),
            allowFactoryReset: true,
          );
      if (!isCurrent() || connectedDevice?.id != device.id) return;
      if (cleared == RingDataClearResult.acknowledged &&
          device.sdkSource == WearableSdkSource.coolwear) {
        _diagnose(
          SyncDiagnosticStage.initialization,
          SyncDiagnosticState.ok,
          code: SyncDiagnosticCode.clearAcknowledged,
        );
        await _persistRingInitializationStage(
          RingInitializationStage.historyClearAcknowledged,
        );
        if (!isCurrent() || connectedDevice?.id != device.id) return;
        // 已收到真实 ACK 且持久化成功，安排一次保绑定的新握手。
        // 不能在当前连接里 await：恢复器需要先等本次连接槽释放。
        // 未确认指令不走此分支，也不会再次发送清空命令。
        unawaited(_resumeConfirmedRingInitialization());
      }
      firstRingBindingStatus = cleared == RingDataClearResult.acknowledged
          ? '戒指已确认清空指令，请重新连接后同步新数据'
          : cleared == RingDataClearResult.factoryResetRequested
          ? '正在准备戒指设置，完成后将自动同步新数据'
          : '清空指令已发送，设备结果待确认；请重新连接后核验';
      if (cleared == RingDataClearResult.requested) {
        _diagnose(
          SyncDiagnosticStage.initialization,
          SyncDiagnosticState.blocked,
          code: SyncDiagnosticCode.initializationPending,
        );
      }
    } catch (error) {
      if (!isCurrent() || connectedDevice?.id != device.id) return;
      _diagnose(
        SyncDiagnosticStage.initialization,
        SyncDiagnosticState.blocked,
        code: SyncDiagnosticCode.initializationPending,
      );
      firstRingBindingStatus = error is PlatformException
          ? _wearableErrorMessage(error, fallback: '首次清空未确认，请勿将旧数据视为本人记录')
          : '首次清空未确认，请勿将旧数据视为本人记录';
    }
    // No automatic sync in this initialization connection. An ACK is
    // not a fresh, empty-history readback; never import cached samples.
    syncStatus = '请重新连接后再同步';
    notifyListeners();
    return;
  }

  Future<void> _completePersistedRingInitialization(String deviceId) {
    final pending = _ringInitializationCompletion;
    if (pending != null) return pending;
    late final Future<void> task;
    task = _persistCompletedRingInitialization(deviceId).whenComplete(() {
      if (identical(_ringInitializationCompletion, task)) {
        _ringInitializationCompletion = null;
      }
    });
    _ringInitializationCompletion = task;
    return task;
  }

  Future<void> _persistCompletedRingInitialization(String deviceId) async {
    final owner = _ringInitializationOwner;
    final generation = _deviceSyncGeneration;
    try {
      await _clearRingInitializationGuard();
      if (_disposed ||
          _accountTransitioning ||
          generation != _deviceSyncGeneration ||
          owner != _healthOwnerFor(session) ||
          connectedDevice?.id != deviceId) {
        return;
      }
      _nativeRingInitializationPending = false;
      _firstRingBindingPending = _firstRingBindingDecisionPending;
      firstRingBindingStatus = '戒指基础设置已核验，可以同步新数据';
      if (!_firstRingBindingPending &&
          deviceState == DeviceConnectionState.ready) {
        unawaited(_syncInitialDeviceData(deviceId));
      }
      notifyListeners();
    } catch (_) {
      // Keep the guard until both the native result and persistence succeed.
    }
  }

  Future<void> _releaseAcknowledgedHistoryClear(DeviceInfo device) async {
    // CoolWear's iOS command clears only history and returns a real ACK. It
    // has no factory initialization receipt. Require a new successful SDK
    // handshake before importing, rather than retaining the old SDK buffers.
    if (_ringInitializationStage !=
            RingInitializationStage.historyClearAcknowledged ||
        device.sdkSource != WearableSdkSource.coolwear) {
      return;
    }
    final generation = _deviceSyncGeneration;
    final owner = _healthOwnerFor(session);
    await _clearRingInitializationGuard();
    if (generation != _deviceSyncGeneration ||
        owner != _healthOwnerFor(session) ||
        connectedDevice?.id != device.id) {
      return;
    }
    _nativeRingInitializationPending = false;
    _firstRingBindingPending = _firstRingBindingDecisionPending;
  }

  Future<bool?> _reportConnectedDevice(
    DeviceInfo device,
    int generation, {
    bool initializeFirstBinding = false,
  }) async {
    final owner = session;
    final api = _api;
    if (api is! SaydianDeviceBindingApi ||
        owner == null ||
        isLocalMode ||
        isPreviewMode ||
        _accountTransitioning ||
        !_isCurrentSessionGeneration(generation) ||
        _connectedDeviceSessionGeneration != generation ||
        connectedDevice?.id != device.id ||
        deviceState != DeviceConnectionState.ready ||
        device.sdkSource == WearableSdkSource.unknown) {
      return null;
    }
    final snapshot = capabilities;
    final reportedCapabilities = <String>{
      if (snapshot != null) ...[
        ...snapshot.metrics.map((value) => 'metric:${value.wireName}'),
        ...(snapshot.manualMetrics ?? <HealthMetric>{}).map(
          (value) => 'manual:${value.wireName}',
        ),
        ...(snapshot.sportModes ?? <SportMode>{}).map(
          (value) => 'sport:${value.wireName}',
        ),
        ...snapshot.features.map((value) => 'feature:${value.wireName}'),
        ...snapshot.integratedFeatures.map(
          (value) => 'integrated:${value.wireName}',
        ),
        if (snapshot.supportsSportPause) 'support:sport_pause',
        if (snapshot.supportsBackgroundSync) 'support:background_sync',
        if (snapshot.supportsWatchFaces) 'support:watch_faces',
        if (snapshot.supportsOta) 'support:ota',
      ],
    }.toList()..sort();
    // Unknown model remains the real advertising name, not a guessed R21/HR.
    final model = device.model?.trim();
    try {
      if (initializeFirstBinding && api is SayRingFirstBindingApi) {
        if (api is SayRingBindingDecisionApi) {
          final operationId = _ringInitializationOperationId;
          if (operationId == null ||
              !_ringInitializationGuardReadable ||
              _ringInitializationOwner != _healthOwnerFor(owner) ||
              _ringInitializationDeviceId != device.id) {
            throw StateError('Ring decision request was not persisted');
          }
          return await (api as SayRingBindingDecisionApi)
              .reportFirstRingBindingDecision(
                expectedSession: owner,
                deviceId: device.id,
                operationId: operationId,
                vendor: device.sdkSource.fullLabel,
                model: model?.isNotEmpty == true ? model! : device.name,
                displayName: device.name,
                firmware: device.firmwareVersion,
                macAddress: device.verifiedHardwareMacAddress,
                capabilities: reportedCapabilities,
              );
        }
        return await (api as SayRingFirstBindingApi).reportFirstRingBinding(
          expectedSession: owner,
          deviceId: device.id,
          vendor: device.sdkSource.fullLabel,
          model: model?.isNotEmpty == true ? model! : device.name,
          displayName: device.name,
          firmware: device.firmwareVersion,
          macAddress: device.verifiedHardwareMacAddress,
          capabilities: reportedCapabilities,
        );
      }
      await (api as SaydianDeviceBindingApi).reportDeviceConnection(
        expectedSession: owner,
        deviceId: device.id,
        vendor: device.sdkSource.fullLabel,
        model: model?.isNotEmpty == true ? model! : device.name,
        displayName: device.name,
        firmware: device.firmwareVersion,
        macAddress: device.verifiedHardwareMacAddress,
        capabilities: reportedCapabilities,
      );
    } catch (_) {
      // Match Health App: reporting failure must not break a working BLE link.
      // No synthetic success or raw private metadata is logged.
    }
    return null;
  }

  Future<void> _syncInitialDeviceData(String deviceId) async {
    if (connectedDevice?.id != deviceId ||
        _disposed ||
        (activeSport != null && _usesCoolWearAndroid)) {
      return;
    }
    final diagnosticGeneration = syncDiagnostics.connectionGeneration;
    if (!_usesCoolWearAndroid) {
      final isCurrent = await _syncDeviceData(deviceId, initial: true);
      if (!isCurrent) {
        if (!isDeviceSyncing) _completeInitialDiagnostics(diagnosticGeneration);
        return;
      }
      unawaited(refreshSportRecords());
      _uploadInitialHealthAndReport(diagnosticGeneration);
      return;
    }
    if (_initialDeviceHistorySync?.$1 == _sessionGeneration &&
        _initialDeviceHistorySync?.$2 == deviceId) {
      return;
    }
    final scope = (_sessionGeneration, deviceId, Object());
    _initialDeviceHistorySync = scope;
    notifyListeners();
    try {
      // Android's native sport reader joins the active health read window.
      // Start it while that read is pending, rather than issuing a second
      // mixed-data request and a second full transport deadline afterwards.
      final healthRead = _syncDeviceData(deviceId, initial: true);
      final sportRead = isDeviceSyncing ? refreshSportRecords() : null;
      final isCurrent = await healthRead;
      await sportRead;
      if (!isCurrent) {
        if (!isDeviceSyncing) _completeInitialDiagnostics(diagnosticGeneration);
        return;
      }
      if (_initialDeviceHistorySync != scope ||
          !_isCurrentSessionGeneration(scope.$1) ||
          connectedDevice?.id != deviceId) {
        return;
      }
      _uploadInitialHealthAndReport(diagnosticGeneration);
    } finally {
      if (_initialDeviceHistorySync == scope) {
        _initialDeviceHistorySync = null;
        if (!_disposed) notifyListeners();
        _flushDeviceDetailsRefresh();
      }
    }
  }

  void _uploadInitialHealthAndReport(int generation) {
    unawaited(
      synchronizeCloud().then<void>(
        (_) => syncDiagnostics.completeInitialSync(generation),
        onError: (Object _, StackTrace _) {
          if (syncDiagnostics.connectionGeneration != generation) return;
          _diagnose(
            SyncDiagnosticStage.upload,
            SyncDiagnosticState.failed,
            code: SyncDiagnosticCode.unknown,
          );
          syncDiagnostics.completeInitialSync(generation);
        },
      ),
    );
  }

  void _completeInitialDiagnostics(int generation) {
    final pending = _activeCloudSync;
    if (pending == null) {
      syncDiagnostics.completeInitialSync(generation);
    } else {
      unawaited(
        pending.then<void>(
          (_) => syncDiagnostics.completeInitialSync(generation),
        ),
      );
    }
  }

  bool _flushCoolWearCapabilityHistoryRetry() {
    final retry = _coolWearCapabilityHistoryRetry;
    if (retry == null) return false;
    if (!_usesCoolWearAndroid ||
        !_isDeviceSyncCurrent(retry.sync, retry.device, retry.session)) {
      _coolWearCapabilityHistoryRetry = null;
      return false;
    }
    bool canRead() =>
        !_coolWearCapabilityHistoryRetryUsed &&
        _appIsForeground &&
        !_firstRingBindingPending &&
        !isDeviceSyncPreparing &&
        !isDeviceHistorySyncing &&
        deviceState == DeviceConnectionState.ready &&
        _hasResolvedDeviceCapabilities &&
        !_deviceDetailsRefreshing &&
        _wearableConnectInFlight == null &&
        _wearableReconnectInFlight == null &&
        _activeMeasurementMetric == null &&
        _measurementStopInFlight == null &&
        activeSport == null &&
        _startingSport == null &&
        !isDeviceSettingsLoading &&
        !isDeviceSettingsWriting &&
        deviceFeatureBusy.isEmpty &&
        capabilities?.supportsHistorySync != false &&
        (capabilities?.historyMetrics ?? capabilities?.metrics ?? {}).any(
          (metric) => !retry.metrics.contains(metric.wireName),
        );

    if (!canRead()) return false;
    scheduleMicrotask(() {
      if (_coolWearCapabilityHistoryRetry != retry ||
          !_isDeviceSyncCurrent(retry.sync, retry.device, retry.session) ||
          !canRead()) {
        return;
      }
      // At most one recovery per connection, only after a native report of
      // missing capabilities and a genuinely expanded history catalogue.
      // Another timeout remains a failure; no timer/reset/reconnect loop.
      _coolWearCapabilityHistoryRetry = null;
      _coolWearCapabilityHistoryRetryUsed = true;
      unawaited(_syncInitialDeviceData(retry.device));
    });
    return true;
  }

  // A W9 ECG or U19 measurement can finish after the SDK has already read
  // that part of history. Merge the burst, then issue at most one extra read
  // for this connection. A notice during the extra read must not loop.
  Future<void> _followUpWatchHistory(String deviceId) async {
    final idle = _deviceSyncIdle;
    if (idle == null || _watchHistoryFollowUp != null) return;
    final token = Object();
    _watchHistoryFollowUp = token;
    final generation = _deviceSyncGeneration;
    final owner = _sessionGeneration;
    bool current() =>
        identical(token, _watchHistoryFollowUp) &&
        _isDeviceSyncCurrent(generation, deviceId, owner);
    try {
      await idle.future;
      // The initial read schedules sport history on completion. Let the
      // existing reader release the device before requesting another window.
      await Future<void>.delayed(Duration.zero);
      if (!current()) return;
      await _sportHistoryRefresh?.$3;
      if (!current() ||
          !_appIsForeground ||
          _firstRingBindingPending ||
          _deviceSyncErrorMessage != null ||
          deviceState != DeviceConnectionState.ready) {
        return;
      }
      if (await _syncDeviceData(deviceId, initial: true)) {
        unawaited(synchronizeCloud());
      }
    } finally {
      if (identical(token, _watchHistoryFollowUp)) _watchHistoryFollowUp = null;
    }
  }

  Future<bool> syncDeviceData() async {
    final device = connectedDevice;
    if (device == null) {
      errorMessage = '请先连接戒指';
      notifyListeners();
      return false;
    }
    if (isDeviceHistorySyncing || isDeviceSyncPreparing) return false;
    if (_firstRingBindingPending) {
      // 先查原决定与初始化回执；仅明确未提交时按原编号恢复初次申请。
      // 已发出的清空/重置绝不重放。
      final generation = _sessionGeneration;
      errorMessage = null;
      await _recoverDeviceSyncPreparation();
      if (_disposed ||
          generation != _sessionGeneration ||
          connectedDevice?.id != device.id) {
        return false;
      }
      if (_firstRingBindingPending) {
        syncStatus = errorMessage ?? '设备准备尚未完成，请点击恢复同步重试';
        errorMessage = syncStatus;
        notifyListeners();
        return false;
      }
      if (isDeviceHistorySyncing) return false;
    }
    final succeeded = await _syncDeviceData(device.id, initial: false);
    if (succeeded) {
      unawaited(synchronizeCloud());
    }
    return succeeded;
  }

  Future<void> _recoverDeviceSyncPreparation({
    bool allowDecisionRetry = true,
  }) async {
    if (!canRetryDeviceSyncPreparation) return;
    final device = connectedDevice!;
    final owner = _healthOwnerFor(session);
    final generation = _sessionGeneration;
    final syncGeneration = _deviceSyncGeneration;
    final nativeWasPending = _nativeRingInitializationPending;
    final receiptRevision = _ringInitializationReceiptRevision;
    final token = Object();
    final receiptWaiter = Completer<void>();
    bool current() =>
        !_disposed &&
        !_accountTransitioning &&
        generation == _sessionGeneration &&
        syncGeneration == _deviceSyncGeneration &&
        owner == _healthOwnerFor(session) &&
        connectedDevice?.id == device.id;
    _devicePreparationRecoveryToken = token;
    notifyListeners();
    try {
      // Reload only this owner's durable guard. A failed read is never an
      // empty guard. Already-issued/ambiguous physical resets are not replayed.
      await _prepareRingInitializationGuard(device, allowNewDecision: false);
      if (!current() || !_ringInitializationGuardReadable) return;
      _ringInitializationReceiptWaiter = receiptWaiter;
      final readCapabilities = await refreshDeviceCapabilities(
        announceFailure: false,
      );
      // Android posts the receipt on EventChannel after replying on
      // MethodChannel. A successful capability reply alone is not that proof.
      if (current() &&
          readCapabilities &&
          nativeWasPending &&
          receiptRevision == _ringInitializationReceiptRevision) {
        await receiptWaiter.future.timeout(
          const Duration(seconds: 2),
          onTimeout: () {},
        );
      }
      await _ringInitializationCompletion;
      if (!current()) return;
      if (!readCapabilities ||
          (nativeWasPending &&
              receiptRevision == _ringInitializationReceiptRevision)) {
        // A failed snapshot or a missing replay of a known native receipt
        // cannot turn the freshly loaded local guard into a cleared guard.
        _nativeRingInitializationPending |= nativeWasPending;
        _firstRingBindingPending = true;
        errorMessage = '设备状态暂未确认，请保持戒指靠近后恢复同步';
        notifyListeners();
        return;
      }
      await _recoverExistingMemberBindingDecision(
        startInitialSync: false,
        reportFailure: true,
        allowDecisionRetry: allowDecisionRetry,
      );
      if (!current()) return;
      if (_nativeRingInitializationPending &&
          !_firstRingBindingDecisionPending &&
          device.sdkSource == WearableSdkSource.qring &&
          rememberedDevice?.id == device.id &&
          _privacyConsentGranted &&
          _wearableAccountRecoveryAllowed) {
        // A fresh exact-target handshake can verify QRing setup. Android's
        // NO_ACK recovery also persists an ownership import boundary natively.
        // The native durable receipt still decides; no reset is replayed.
        await reconnectDevice();
      }
    } catch (_) {
      if (current()) errorMessage = '暂时无法恢复同步，请保持戒指靠近后重试';
    } finally {
      if (identical(_ringInitializationReceiptWaiter, receiptWaiter)) {
        _ringInitializationReceiptWaiter = null;
      }
      if (identical(_devicePreparationRecoveryToken, token)) {
        _devicePreparationRecoveryToken = null;
        if (!_disposed) notifyListeners();
      }
    }
  }

  Future<bool> _syncDeviceData(String deviceId, {required bool initial}) async {
    if (_ringFirmwareBusy) return false;
    // 认证中的 SDK 也可能通知历史已就绪。此时启动同步会推进同一代次，
    // 让正在等待能力回包的连接失效；连接就绪后仍按该型号原有策略同步。
    if (deviceState == DeviceConnectionState.connecting ||
        deviceState == DeviceConnectionState.authenticating) {
      return false;
    }
    if (_firstRingBindingPending) {
      _diagnose(
        SyncDiagnosticStage.read,
        SyncDiagnosticState.blocked,
        code: SyncDiagnosticCode.initializationPending,
      );
      syncStatus = '设备正在准备，请稍后再试';
      errorMessage = syncStatus;
      notifyListeners();
      return false;
    }
    if (_accountTransitioning ||
        connectedDevice?.id != deviceId ||
        isDeviceSyncing ||
        _activeMeasurementMetric != null ||
        _startingSport != null ||
        activeSport != null) {
      return false;
    }
    if (capabilities?.supportsHistorySync == false) {
      _diagnose(
        SyncDiagnosticStage.read,
        SyncDiagnosticState.blocked,
        code: SyncDiagnosticCode.unsupportedMetric,
      );
      _clearDeviceSyncError();
      syncStatus = '';
      notifyListeners();
      // No SDK command, fake success, local overwrite or cloud upload.
      return false;
    }
    final sessionGeneration = _sessionGeneration;
    _connectedDeviceSessionGeneration ??= sessionGeneration;
    if (_connectedDeviceSessionGeneration != sessionGeneration) return false;
    final targetId = deviceId.toLowerCase();
    final transport = WearableDeviceClassifier.transportForScopedId(targetId);
    bool matchesTarget(String reportedId) {
      final id = reportedId.trim().toLowerCase();
      return id.isNotEmpty &&
          (id == targetId ||
              (transport != null &&
                  RoutedDevice.scopedID(transport, id) == targetId));
    }

    bool belongsToTarget(HealthRecord record) =>
        matchesTarget(record.deviceId) &&
        (record.sleepTimeline == null ||
            matchesTarget(record.sleepTimeline!.deviceId));

    void recordReadFailure(String message, {String? status}) {
      _deviceSyncErrorMessage = message;
      // Incomplete history stays eligible for another read. Only an
      // actionable failure from an explicit refresh gets on-screen feedback.
      syncStatus = initial ? '' : status ?? '';
      if (syncStatus.isNotEmpty) errorMessage = message;
    }

    final generation = ++_deviceSyncGeneration;
    // Any actual new read (including a user's retry) supersedes old evidence.
    _coolWearCapabilityHistoryRetry = null;
    final idle = Completer<void>();
    _deviceSyncIdle = idle;
    isDeviceSyncing = true;
    prepareSyncDiagnostics();
    _diagnose(SyncDiagnosticStage.read, SyncDiagnosticState.pending);
    _sleepReadFailedDuringSync = false;
    var succeeded = false;
    deviceSyncProgress = 0;
    syncStatus = '正在读取戒指数据';
    deviceSyncReceivedRecords = 0;
    _clearDeviceSyncError();
    notifyListeners();
    try {
      final watchFeatures =
          transport == WearableTransport.urion && isWellnessOnly
          ? healthReleasePolicy.u19Features
          : null;
      if (!initial && watchFeatures != null && !watchFeatures.active) {
        _u19PolicyRefreshSyncGeneration = generation;
        try {
          // Even without internet the watch's activity and sleep can be read.
          await _refreshU19HealthFeatures().timeout(
            const Duration(seconds: 5),
            onTimeout: () {},
          );
          if (!_isDeviceSyncCurrent(generation, deviceId, sessionGeneration)) {
            return false;
          }
          if (watchFeatures.readMetrics.isNotEmpty) {
            await refreshDeviceCapabilities(announceFailure: false);
            if (!_isDeviceSyncCurrent(
              generation,
              deviceId,
              sessionGeneration,
            )) {
              return false;
            }
          }
        } finally {
          if (_u19PolicyRefreshSyncGeneration == generation) {
            _u19PolicyRefreshSyncGeneration = null;
          }
        }
      }
      final windowBridge = _wearable;
      final checkpointStore = _healthStore;
      final canUseWindow =
          windowBridge is WearableRecentHistoryBridge &&
          (windowBridge as WearableRecentHistoryBridge)
              .supportsRecentHistorySync &&
          checkpointStore is DeviceHistorySyncStore;
      final historyMetrics =
          (capabilities?.historyMetrics ??
                  capabilities?.metrics ??
                  <HealthMetric>{})
              .map((metric) => metric.wireName)
              .toList()
            ..sort();
      final readStartedAt = DateTime.now();
      final firmware = connectedDevice?.firmwareVersion;
      final qring = connectedDevice?.sdkSource == WearableSdkSource.qring;
      String historySignature(List<String> metrics) => jsonEncode([
        readStartedAt.timeZoneOffset.inMinutes,
        firmware,
        metrics,
        if (qring) 'qring-trends-v2',
      ]);
      final signature = historySignature(historyMetrics);
      DeviceHistorySyncCheckpoint? checkpoint;
      if (canUseWindow) {
        try {
          checkpoint = DeviceHistorySyncCheckpoint.parse(
            jsonDecode(
              await (checkpointStore as DeviceHistorySyncStore)
                      .readDeviceHistorySync(deviceId) ??
                  'null',
            ),
          );
        } catch (_) {
          /* Corrupt/missing checkpoint must read full history. */
        }
        if (!_isDeviceSyncCurrent(generation, deviceId, sessionGeneration)) {
          return false;
        }
        if (initial &&
            checkpoint?.recentlyCompleted(DateTime.now(), signature) == true) {
          syncStatus = '';
          return true;
        }
        // Invalidate before issuing SDK reads. Process death or any partial/local
        // persistence failure must never leave a successful-history checkpoint.
        await (checkpointStore as DeviceHistorySyncStore)
            .writeDeviceHistorySync(deviceId, 'null');
        if (!_isDeviceSyncCurrent(generation, deviceId, sessionGeneration)) {
          return false;
        }
      }
      final recentOnly =
          canUseWindow &&
          checkpoint?.permitsRecent(DateTime.now(), signature) == true;
      final watchReadNotice = u19HealthReadNotice;
      final receivedRecords = recentOnly
          ? await (windowBridge as WearableRecentHistoryBridge)
                .syncRecentHealthData(days: 2)
          : syncDiagnostics.canCollectReadEvidence &&
                _wearable is WearableFirstReadEvidenceBridge
          ? await (_wearable as WearableFirstReadEvidenceBridge)
                .syncHealthDataWithFirstEvidence()
          : await _wearable.syncHealthData();
      if (!_isDeviceSyncCurrent(generation, deviceId, sessionGeneration)) {
        return false;
      }
      if (receivedRecords is WearableSyncResult &&
          receivedRecords.readEvidence != null) {
        syncDiagnostics.recordReadEvidence(receivedRecords.readEvidence!);
      }
      if (_usesCoolWearAndroid &&
          !_coolWearCapabilityHistoryRetryUsed &&
          receivedRecords is WearableSyncResult &&
          receivedRecords.statuses['_capabilities'] == 'not_received') {
        _coolWearCapabilityHistoryRetry = (
          session: sessionGeneration,
          sync: generation,
          device: deviceId,
          metrics: historyMetrics.toSet(),
        );
      }
      // 同一 SDK 可服务多枚戒指。必须逐条核对目标，再写睡眠明细和会员记录；
      _diagnose(
        SyncDiagnosticStage.read,
        receivedRecords is WearableSyncResult && !receivedRecords.complete
            ? SyncDiagnosticState.partial
            : receivedRecords.isEmpty
            ? SyncDiagnosticState.empty
            : SyncDiagnosticState.ok,
        code:
            receivedRecords is WearableSyncResult &&
                receivedRecords.statuses['_capabilities'] == 'not_received'
            ? SyncDiagnosticCode.capabilitiesMissing
            : receivedRecords is WearableSyncResult && !receivedRecords.complete
            ? SyncDiagnosticCode.readPartial
            : receivedRecords.isEmpty
            ? SyncDiagnosticCode.noData
            : SyncDiagnosticCode.none,
        received: receivedRecords.length,
      );
      // 混入其他目标时保留已核实的数据，但本次不能推进历史同步检查点。
      final matchingRecords = <HealthRecord>[];
      final futureHistory = <HealthRecord>[];
      final historyReceivedAt = DateTime.now();
      var rejectedDevice = false;
      for (final record in _releaseRecords(receivedRecords)) {
        if (!belongsToTarget(record)) {
          rejectedDevice = true;
          continue;
        }
        // 日期错误的原包仍落库隔离，但不进入睡眠明细、展示或已更新条数。
        if (isFutureWearableHistory(record, receivedAt: historyReceivedAt)) {
          futureHistory.add(record);
          continue;
        }
        matchingRecords.add(record);
        final timeline = record.sleepTimeline;
        if (timeline != null && timeline.deviceId == deviceId) {
          await _persistSleepDay(
            timeline,
            expectedGeneration: sessionGeneration,
          );
          if (!_isDeviceSyncCurrent(generation, deviceId, sessionGeneration)) {
            return false;
          }
        }
      }
      final records = deduplicateHealthRecords(
        matchingRecords
            .map(sanitizeWearableTransportRecord)
            .where(hasSaneWearableTransportValues),
      );
      _diagnose(
        SyncDiagnosticStage.persist,
        SyncDiagnosticState.pending,
        received: records.length,
      );
      await _healthStore.upsert([...futureHistory, ...records]);
      await Future.wait(List<Future<void>>.of(_pendingSleepWrites));
      if (!_isDeviceSyncCurrent(generation, deviceId, sessionGeneration)) {
        return false;
      }
      await _refreshHealthRecordCache(expectedGeneration: sessionGeneration);
      if (!_isDeviceSyncCurrent(generation, deviceId, sessionGeneration)) {
        return false;
      }
      _diagnose(
        SyncDiagnosticStage.persist,
        SyncDiagnosticState.ok,
        saved: records.length,
      );
      if (receivedRecords is WearableSyncResult) {
        await _ackStoredWearableRecords(
          [...futureHistory, ...records],
          receivedRecords.receipts,
          expectedGeneration: sessionGeneration,
          expectedDeviceId: deviceId,
        );
        if (!_isDeviceSyncCurrent(generation, deviceId, sessionGeneration)) {
          return false;
        }
      }
      // U19 的某项结果仍待补读，不妨碍其余已核验记录按原规则上报。
      // 只在本账号、本设备的记录持久化完成后排队；云端回执与设备
      // “是否全部读完”保持独立，不能借上传成功覆盖本次部分同步状态。
      final watchSync =
          connectedDevice?.sdkSource == WearableSdkSource.urion &&
              receivedRecords is WearableSyncResult
          ? receivedRecords
          : null;
      final bloodPressureStatus =
          watchSync?.statuses[HealthMetric.bloodPressure.wireName];
      final bloodPressureIssue = switch (bloodPressureStatus) {
        'not_read' || 'read_failed' => '本次未能读取血压，请重新连接手表后再试',
        'time_unverified' => '血压记录的时间无法确认，请核对手表日期和时间',
        'partial' => '血压记录尚未读完，可稍后再次同步',
        _ => null,
      };
      if (receivedRecords is WearableSyncResult &&
          !receivedRecords.confirmedRanges &&
          records.isNotEmpty) {
        unawaited(synchronizeCloud());
      }
      // History imports never create current physiological notifications.
      if (_sleepReadFailedDuringSync) {
        recordReadFailure(
          '部分睡眠数据读取失败，已有记录已保留，请稍后重试',
          status: '已保留读到的记录，部分睡眠数据读取失败',
        );
      } else if (rejectedDevice) {
        recordReadFailure('部分记录与当前戒指不匹配，请重新同步', status: '未能确认数据来源');
      } else if (bloodPressureIssue != null) {
        recordReadFailure(bloodPressureIssue, status: bloodPressureIssue);
      } else if (receivedRecords is WearableSyncResult &&
          receivedRecords.confirmedRanges &&
          receivedRecords.protocolChecks.isNotEmpty) {
        // The negotiated ranges completed; an optional protocol discovery is
        // not a failed transfer. It remains unknown in the result and cannot
        // create a full-history checkpoint or fabricate an empty HRV reading.
        syncStatus = records.isEmpty ? '本次记录已检查' : '已更新 ${records.length} 条';
        _clearDeviceSyncError();
        succeeded = true;
      } else if (receivedRecords is WearableSyncResult &&
          !receivedRecords.complete) {
        recordReadFailure('部分历史记录待补读');
      } else {
        final readNotice = !initial
            ? bloodPressureStatus == 'no_data'
                  ? '本次未从手表读到血压记录'
                  : u19HealthReadNotice ?? watchReadNotice
            : null;
        syncStatus =
            readNotice ??
            (records.isEmpty
                ? ''
                : recentOnly
                ? '近期数据已更新'
                : '已同步 ${records.length} 条');
        if (canUseWindow &&
            receivedRecords is WearableSyncResult &&
            receivedRecords.historyDays == (recentOnly ? 2 : 7)) {
          // QRing may confirm HRV and stress after the time handshake. Only a
          // complete seven-day response can extend the full-history checkpoint.
          final completedMetrics = historyMetrics.toSet();
          if (qring && !recentOnly) {
            for (final metric in const [
              HealthMetric.hrv,
              HealthMetric.stress,
            ]) {
              if (receivedRecords.statuses.containsKey(metric.wireName) &&
                  capabilities?.supports(metric) == true) {
                completedMetrics.add(metric.wireName);
              }
            }
          }
          final now = DateTime.now();
          await (checkpointStore as DeviceHistorySyncStore)
              .writeDeviceHistorySync(
                deviceId,
                jsonEncode(
                  DeviceHistorySyncCheckpoint(
                    signature: historySignature(
                      completedMetrics.toList()..sort(),
                    ),
                    fullAt: recentOnly ? checkpoint!.fullAt : readStartedAt,
                    latestAt: now,
                  ).toJson(),
                ),
              );
          if (!_isDeviceSyncCurrent(generation, deviceId, sessionGeneration)) {
            return false;
          }
        }
        if (_isDeviceSyncCurrent(generation, deviceId, sessionGeneration)) {
          _lastCompletedRead = (
            owner: ringExperienceOwner,
            id: deviceId,
            at: DateTime.now(),
          );
        }
        succeeded = true;
      }
    } on PlatformException catch (error) {
      if (!_isDeviceSyncCurrent(generation, deviceId, sessionGeneration)) {
        return false;
      }
      _diagnose(
        SyncDiagnosticStage.read,
        SyncDiagnosticState.failed,
        code: error.code.contains('TIMEOUT')
            ? SyncDiagnosticCode.readTimeout
            : SyncDiagnosticCode.unknown,
      );
      if (error.code == 'COOLWEAR_SYNC_TIMEOUT' && error.details is List) {
        final partial = <HealthRecord>[];
        final futureHistory = <HealthRecord>[];
        final historyReceivedAt = DateTime.now();
        var rejectedDevice = false;
        for (final value in error.details as List) {
          if (value is! Map) continue;
          try {
            if (isWellnessOnly &&
                !healthReleasePolicy.allowsWireMetric(
                  '${value['type'] ?? ''}',
                )) {
              continue;
            }
            final record = HealthRecord.fromJson(
              value.map((key, item) => MapEntry('$key', item)),
            );
            if (belongsToTarget(record)) {
              if (isFutureWearableHistory(
                record,
                receivedAt: historyReceivedAt,
              )) {
                futureHistory.add(record);
              } else {
                partial.add(record);
              }
            } else {
              rejectedDevice = true;
            }
          } catch (_) {
            // One malformed vendor packet must not erase other valid packets.
          }
        }
        final records = deduplicateHealthRecords(
          _releaseRecords(partial)
              .map(sanitizeWearableTransportRecord)
              .where(hasSaneWearableTransportValues),
        );
        if (futureHistory.isNotEmpty) {
          await _healthStore.upsert(futureHistory);
          if (!_isDeviceSyncCurrent(generation, deviceId, sessionGeneration)) {
            return false;
          }
        }
        if (records.isNotEmpty) {
          await _healthStore.upsert(records);
          if (!_isDeviceSyncCurrent(generation, deviceId, sessionGeneration)) {
            return false;
          }
          await _refreshHealthRecordCache(
            expectedGeneration: sessionGeneration,
          );
          if (!_isDeviceSyncCurrent(generation, deviceId, sessionGeneration)) {
            return false;
          }
          recordReadFailure('部分历史记录待补读');
          unawaited(synchronizeCloud());
          return false;
        }
        if (rejectedDevice) {
          recordReadFailure('收到其他设备数据，已忽略', status: '未能确认数据来源');
          return false;
        }
      }
      if (error.code == 'HISTORY_UNVERIFIED') {
        syncStatus = '';
        _clearDeviceSyncError();
        return false;
      }
      if (error.code == 'COOLWEAR_SYNC_TIMEOUT') {
        recordReadFailure('未收到戒指的完整数据，请稍后重试', status: '戒指数据读取超时');
        return false;
      }
      recordReadFailure(
        '设备已连接，但${_wearableErrorMessage(error, fallback: '数据读取失败，请稍后重试')}',
        status: '数据读取失败',
      );
    } catch (error, stack) {
      if (!_isDeviceSyncCurrent(generation, deviceId, sessionGeneration)) {
        return false;
      }
      _diagnose(
        syncDiagnostics.events.lastOrNull?.stage == SyncDiagnosticStage.persist
            ? SyncDiagnosticStage.persist
            : SyncDiagnosticStage.read,
        SyncDiagnosticState.failed,
        code:
            syncDiagnostics.events.lastOrNull?.stage ==
                SyncDiagnosticStage.persist
            ? SyncDiagnosticCode.saveFailed
            : SyncDiagnosticCode.unknown,
      );
      // Profile 真机仅记录失败类别与代码位置，不输出账号、读数或原始包。
      if (!kReleaseMode) {
        debugPrint(
          '[DeviceSync] ${error.runtimeType}\n${stack.toString().split('\n').take(4).join('\n')}',
        );
      }
      recordReadFailure('设备已连接，但数据读取失败，请稍后重试', status: '数据读取失败');
    } finally {
      if (!idle.isCompleted) idle.complete();
      if (!succeeded &&
          _isDeviceSyncCurrent(generation, deviceId, sessionGeneration)) {
        final read = syncDiagnostics.events
            .where((e) => e.stage == SyncDiagnosticStage.read)
            .lastOrNull;
        if (read?.state == SyncDiagnosticState.ok ||
            read?.state == SyncDiagnosticState.empty) {
          _diagnose(
            SyncDiagnosticStage.read,
            SyncDiagnosticState.partial,
            code: SyncDiagnosticCode.readPartial,
            received: read?.received,
          );
        }
      }
      if (identical(_deviceSyncIdle, idle)) _deviceSyncIdle = null;
      if (_deviceSyncGeneration == generation) {
        isDeviceSyncing = false;
        deviceSyncProgress = 0;
        if (!_disposed) notifyListeners();
        _flushDeviceDetailsRefresh();
        if (_readOnlyHealthSyncQueued) {
          _readOnlyHealthSyncQueued = false;
          if (!_disposed &&
              connectedDevice?.id == deviceId &&
              _isCurrentSessionGeneration(sessionGeneration) &&
              healthReleasePolicy.allowedMetrics?.any(
                    (m) =>
                        !WellnessReleasePolicy.activitySleepMetrics.contains(m),
                  ) ==
                  true) {
            scheduleMicrotask(() {
              if (!_disposed &&
                  connectedDevice?.id == deviceId &&
                  _isCurrentSessionGeneration(sessionGeneration) &&
                  healthReleasePolicy.allowedMetrics?.any(
                        (m) => !WellnessReleasePolicy.activitySleepMetrics
                            .contains(m),
                      ) ==
                      true) {
                unawaited(_syncDeviceData(deviceId, initial: true));
              }
            });
          }
        }
      }
    }
    return succeeded &&
        _isDeviceSyncCurrent(generation, deviceId, sessionGeneration);
  }

  bool _isDeviceSyncCurrent(
    int generation,
    String deviceId,
    int sessionGeneration,
  ) =>
      !_disposed &&
      !_accountTransitioning &&
      _deviceSyncGeneration == generation &&
      _isCurrentSessionGeneration(sessionGeneration) &&
      _connectedDeviceSessionGeneration == sessionGeneration &&
      connectedDevice?.id == deviceId;

  void _invalidateDeviceSync() {
    _deviceDetailsRequest = null;
    _deviceDetailsRefreshQueued = false;
    _watchHistoryFollowUp = null;
    _coolWearCapabilityHistoryRetry = null;
    _coolWearCapabilityHistoryRetryUsed = false;
    final receiptWaiter = _ringInitializationReceiptWaiter;
    _ringInitializationReceiptWaiter = null;
    if (receiptWaiter != null && !receiptWaiter.isCompleted) {
      receiptWaiter.complete();
    }
    _initialDeviceHistorySync = null;
    _devicePreparationRecoveryToken = null;
    _ringInitializationCompletion = null;
    _ringInitializationReceiptRevision++;
    _sportStartGeneration++;
    _startingSport = null;
    _sportStartDispatched = false;
    _sportHistoryRefresh = null;
    _sportHistoryReadScope = null;
    _sportHistoryReadStatus = SportHistoryReadStatus.idle;
    final idle = _deviceSyncIdle;
    _deviceSyncIdle = null;
    if (idle != null && !idle.isCompleted) idle.complete();
    // Reject events from the retiring native session during asynchronous
    // teardown, including while the next durable guard is being loaded.
    _connectedDeviceSessionGeneration = null;
    _firstRingBindingPending = false;
    _firstRingBindingDecisionPending = false;
    _nativeRingInitializationPending = false;
    _ringInitializationStage = null;
    _ringInitializationOperationId = null;
    _ringInitializationOwner = null;
    _ringInitializationDeviceId = null;
    _ringInitializationGuardReadable = false;
    _bindingHistoryRecoveryToken = null;
    firstRingBindingStatus = null;
    _readOnlyHealthSyncQueued = false;
    _deviceSyncGeneration++;
    _deviceSettingsGeneration++;
    _deviceSettingsRefresh = null;
    autoMeasureSettings = const {};
    autoMeasureIntervals = const {};
    heartRateWarningSupported = false;
    isDeviceSettingsLoading = false;
    isDeviceSettingsWriting = false;
    isDeviceSyncing = false;
    deviceSyncProgress = 0;
    deviceSyncReceivedRecords = 0;
    _clearDeviceSyncError();
  }

  void _clearDeviceSyncError() {
    if (_errorMessage == _deviceSyncErrorMessage) {
      errorMessage = null;
    }
    _deviceSyncErrorMessage = null;
  }

  Future<void> disconnectDevice({bool clearLocalStateOnFailure = false}) async {
    _wearableRecoverySuspended = true;
    isWearableRecovering = false;
    wearableRecoveryMessage = null;
    await _cancelPendingWearableRestore();
    _invalidateDeviceSync();
    _wearableNeedsDisconnect = true;
    try {
      await _wearable.disconnect();
      _wearableNeedsDisconnect = false;
      _clearConnectedDeviceState();
    } on PlatformException catch (error) {
      errorMessage = _wearableErrorMessage(error, fallback: '解除绑定失败，请重试');
      sdkStatus = errorMessage!;
      if (clearLocalStateOnFailure) {
        _clearConnectedDeviceState();
      } else {
        notifyListeners();
      }
      rethrow;
    } catch (_) {
      errorMessage = '解除绑定失败，请重试';
      sdkStatus = errorMessage!;
      if (clearLocalStateOnFailure) {
        _clearConnectedDeviceState();
      } else {
        notifyListeners();
      }
      rethrow;
    }
  }

  void _clearConnectedDeviceState() {
    activeSport = null;
    _sportRecoveryScope = null;
    sportConnectionInterrupted = false;
    sportPaused = false;
    liveSportData = const {};
    connectedDevice = null;
    _connectedDeviceSessionGeneration = null;
    _latestDeviceDetails = null;
    capabilities = null;
    deviceCapabilityState = DeviceCapabilityState.disconnected;
    deviceFeatureData = const {};
    deviceFeatureBusy = const {};
    if (deviceState != DeviceConnectionState.disconnected) {
      deviceMachine.transition(DeviceConnectionState.disconnected);
    }
    notifyListeners();
  }

  Future<void> _updateWearableRecoveryContext({
    bool explicitConnection = false,
  }) async {
    final bridge = _wearable;
    if (bridge is! WearableBindingManagementBridge) return;
    final binding = bridge as WearableBindingManagementBridge;
    if (!_privacyConsentGranted && !explicitConnection) {
      // This clears only a restoration request; the Android native nil-target
      // path deliberately does not initialize the SDK or request permissions.
      try {
        await binding.setRecoveryContext(
          ownerKey: null,
          profile: WearableUserProfile.fromMember(
            memberProfile,
            targetSteps: stepGoal,
          ),
        );
      } catch (_) {}
      rememberedDevice = null;
      _rememberedDeviceAllowsAutomaticRecovery = false;
      return;
    }
    final generation = _sessionGeneration;
    try {
      await binding.setRecoveryContext(
        ownerKey: _healthOwnerFor(session),
        profile: WearableUserProfile.fromMember(
          memberProfile,
          targetSteps: stepGoal,
        ),
      );
      final saved = await binding.readRememberedDevice();
      final eligible = await _readRememberedRecoveryEligibility();
      if (_isCurrentSessionGeneration(generation) && !_accountTransitioning) {
        _rememberedDeviceReadFailed = false;
        rememberedDevice = saved;
        _rememberedDeviceAllowsAutomaticRecovery = eligible;
        if (_rememberedDeviceConfirmationMessage != null) {
          isWearableRecovering = false;
          wearableRecoveryMessage = _rememberedDeviceConfirmationMessage;
        }
      }
    } catch (_) {
      if (_isCurrentSessionGeneration(generation)) {
        _rememberedDeviceReadFailed = true;
        rememberedDevice = null;
        _rememberedDeviceAllowsAutomaticRecovery = false;
        wearableRecoveryMessage = '保存的戒指暂时无法读取，请重新添加戒指';
      }
    }
  }

  Future<bool> _readRememberedRecoveryEligibility() async {
    final bridge = _wearable;
    if (bridge is! WearableRememberedRecoveryEligibilityBridge) return true;
    try {
      return await (bridge as WearableRememberedRecoveryEligibilityBridge)
          .canAutomaticallyRecoverRememberedDevice();
    } catch (_) {
      return false;
    }
  }

  bool get isGestureControlRecoveryBusy =>
      isDeviceHistorySyncing ||
      isDeviceSyncPreparing ||
      _activeMeasurementMetric != null ||
      _measurementStopInFlight != null ||
      activeSport != null ||
      _startingSport != null ||
      _sportHistoryRefresh != null ||
      _deviceSettingsRefresh != null ||
      isDeviceSettingsWriting ||
      deviceFeatureBusy.isNotEmpty ||
      _wearableConnectInFlight != null ||
      _wearableReconnectInFlight != null;

  bool get canRecoverGestureControlConnection =>
      !_disposed &&
      defaultTargetPlatform == TargetPlatform.android &&
      !_accountTransitioning &&
      _privacyConsentGranted &&
      _wearableAccountRecoveryAllowed &&
      connectedDevice != null &&
      connectedDevice?.id == rememberedDevice?.id &&
      connectedDevice?.sdkSource == WearableSdkSource.coolwear &&
      availabilityFor(DeviceFeature.gestureControl).isReady &&
      deviceFeatureData[DeviceFeature.gestureControl]?['requiresReconnect'] ==
          true &&
      !_firstRingBindingPending &&
      !isGestureControlRecoveryBusy;

  /// Reconnect only the saved exact target; only unbinding forgets it.
  Future<void> reconnectDevice() async {
    final active = _wearableReconnectInFlight;
    if (active != null) {
      await active;
      return;
    }
    if (_disposed ||
        _accountTransitioning ||
        _wearableConnectInFlight != null) {
      return;
    }
    final reconnecting = _runDeviceReconnect();
    _wearableReconnectInFlight = reconnecting;
    if (!_disposed) notifyListeners();
    try {
      await reconnecting;
    } finally {
      if (identical(_wearableReconnectInFlight, reconnecting)) {
        _wearableReconnectInFlight = null;
        _scheduleWearableRecoveryRetry();
        if (!_disposed) notifyListeners();
        _flushDeviceDetailsRefresh();
      }
    }
  }

  Future<void> _resumeConfirmedRingInitialization() async {
    final deviceId = connectedDevice?.id;
    final owner = _healthOwnerFor(session);
    final sessionGeneration = _sessionGeneration;
    final syncGeneration = _deviceSyncGeneration;
    if (deviceId == null ||
        _firstRingInitializationReconnectScheduled ||
        _firstRingInitializationReconnectGeneration == syncGeneration) {
      return;
    }
    _firstRingInitializationReconnectGeneration = syncGeneration;
    _firstRingInitializationReconnectScheduled = true;
    final diagnosticScope = (sessionGeneration, owner, deviceId);
    _firstInitializationDiagnosticScope = diagnosticScope;
    try {
      // The reset ACK can arrive before connectDevice has returned. Wait for
      // that operation to release its slot; never send the reset again.
      await Future<void>.delayed(Duration.zero);
      await _wearableConnectInFlight;
      if (_disposed ||
          _accountTransitioning ||
          !_privacyConsentGranted ||
          !_wearableAccountRecoveryAllowed ||
          _wearableRecoverySuspended ||
          !_isCurrentSessionGeneration(sessionGeneration) ||
          _healthOwnerFor(session) != owner ||
          _deviceSyncGeneration != syncGeneration ||
          connectedDevice?.id != deviceId ||
          rememberedDevice?.id != deviceId ||
          !_firstRingBindingPending) {
        return;
      }
      await reconnectDevice();
    } finally {
      if (_firstInitializationDiagnosticScope == diagnosticScope) {
        _firstInitializationDiagnosticScope = null;
      }
      _firstRingInitializationReconnectScheduled = false;
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> _runDeviceReconnect() async {
    final generation = ++_wearableReconnectGeneration;
    final sessionGeneration = _sessionGeneration;
    bool isCurrent() =>
        !_disposed &&
        !_accountTransitioning &&
        generation == _wearableReconnectGeneration &&
        _isCurrentSessionGeneration(sessionGeneration);
    final previous = connectedDevice ?? rememberedDevice;
    final bridge = _wearable;
    var disconnected = false;
    try {
      await disconnectDevice(clearLocalStateOnFailure: true);
      disconnected = true;
      if (!isCurrent()) return;
      await _updateWearableRecoveryContext(explicitConnection: true);
      if (!isCurrent()) return;
      _wearableRecoverySuspended = false;
      isWearableRecovering = _canRecoverRememberedDevice;
      if (_iosQRingRecovery && isWearableRecovering) {
        _showProximityWait();
      } else {
        wearableRecoveryMessage = _rememberedDeviceConfirmationMessage != null
            ? '正在确认并重新连接保存的戒指'
            : '正在重新连接，戒指靠近后会自动连接';
      }
      notifyListeners();
      if (previous != null &&
          previous.sdkSource == WearableSdkSource.qring &&
          _privacyConsentGranted &&
          _wearableAccountRecoveryAllowed &&
          _canRecoverRememberedDevice &&
          bridge is WearableDirectRememberedRecoveryBridge) {
        var started = false;
        final restoreGeneration = _wearableRestoreGeneration;
        final restoring = () async {
          final result =
              await (bridge as WearableDirectRememberedRecoveryBridge)
                  .restoreRememberedDeviceDirectly(
                    expectedDeviceId: previous.id,
                    profile: WearableUserProfile.fromMember(
                      memberProfile,
                      targetSteps: stepGoal,
                    ),
                  );
          if (!isCurrent() || restoreGeneration != _wearableRestoreGeneration) {
            return;
          }
          started = result.started;
          if (result.device != null && connectedDevice == null) {
            await _restoreReconnectedDevice(result.device!.toJson());
          }
        }();
        _wearableRestoreInFlight = restoring;
        try {
          await restoring;
        } finally {
          if (identical(_wearableRestoreInFlight, restoring)) {
            _wearableRestoreInFlight = null;
          }
        }
        if (!isCurrent() || started) return;
      }
      if (bridge is WearableBindingManagementBridge) {
        final prepared = await (bridge as WearableBindingManagementBridge)
            .prepareRememberedDevice();
        if (!isCurrent()) return;
        if (prepared != null) {
          await _connectDeviceForAttempt(
            prepared,
            initializationContinuation:
                _isFirstInitializationDiagnosticContinuation,
          );
          if (connectedDevice != null) return;
        }
      } else if (previous != null) {
        await _connectDeviceForAttempt(
          previous,
          initializationContinuation:
              _isFirstInitializationDiagnosticContinuation,
        );
        if (connectedDevice != null) return;
      }
      if (deviceState == DeviceConnectionState.error) {
        deviceMachine.transition(DeviceConnectionState.disconnected);
      }
      await restoreWearableConnection();
    } catch (_) {
      if (!isCurrent()) return;
      if (!disconnected) {
        _wearableNeedsDisconnect = true;
        wearableRecoveryMessage = '正在结束上次连接，请稍后重新连接';
      } else if (connectedDevice == null) {
        _showProximityWait();
      }
    } finally {
      if (isCurrent()) {
        _wearableRecoverySuspended = false;
        isWearableRecovering =
            _canRecoverRememberedDevice && connectedDevice == null;
        if (_rememberedDeviceConfirmationMessage != null &&
            connectedDevice == null) {
          wearableRecoveryMessage = _rememberedDeviceConfirmationMessage;
        }
        if (rememberedDevice == null && connectedDevice == null) {
          wearableRecoveryMessage = '请先添加戒指';
        }
        notifyListeners();
      }
    }
  }

  Future<void> unbindDevice() async {
    _wearableReconnectGeneration++;
    await disconnectDevice();
    final bridge = _wearable;
    if (bridge is WearableBindingManagementBridge) {
      await (bridge as WearableBindingManagementBridge)
          .forgetRememberedDevice();
    }
    rememberedDevice = null;
    _rememberedDeviceAllowsAutomaticRecovery = false;
    isWearableRecovering = false;
    wearableRecoveryMessage = null;
    if (!_disposed) notifyListeners();
  }

  Future<bool> refreshConnectedDeviceDetails({bool quiet = false}) async {
    if (_ringFirmwareBusy) return false;
    final current = connectedDevice;
    final bridge = _wearable;
    if (current == null) return false;
    if (bridge is! WearableDeviceDetailsBridge) return true;
    if (_deviceDetailsRefreshing) return true;
    if (_activeCloudSync != null ||
        _firstRingBindingPending ||
        isDeviceHistorySyncing ||
        _activeMeasurementMetric != null ||
        _accountTransitioning) {
      _deviceDetailsRefreshQueued = true;
      return true;
    }
    final sessionGeneration = _sessionGeneration;
    final deviceSession = _connectedDeviceSessionGeneration;
    // A reconnect may preserve both account and device ID. Only the poll
    // that still owns the current connection may update or retire it.
    final request = Object();
    _deviceDetailsRequest = request;
    // The same device can complete native recovery while an earlier poll
    // is pending. Its retired null must not restart an already healthy link.
    final router = bridge is RoutedWearableBridge ? bridge : null;
    final connection = router?.connectionGeneration;
    bool isCurrent() =>
        !_disposed &&
        identical(request, _deviceDetailsRequest) &&
        connection == router?.connectionGeneration &&
        sessionGeneration == _sessionGeneration &&
        deviceSession == _connectedDeviceSessionGeneration &&
        connectedDevice?.id == current.id;
    _deviceDetailsRefreshQueued = false;
    try {
      final details = await (bridge as WearableDeviceDetailsBridge)
          .getConnectedDeviceDetails();
      if (!isCurrent()) return false;
      if (details == null) {
        _invalidateDeviceSync();
        rememberedDevice = connectedDevice ?? rememberedDevice;
        connectedDevice = null;
        _connectedDeviceSessionGeneration = null;
        _latestDeviceDetails = null;
        capabilities = null;
        deviceCapabilityState = DeviceCapabilityState.disconnected;
        deviceFeatureData = const {};
        deviceFeatureBusy = const {};
        if (deviceState != DeviceConnectionState.disconnected) {
          try {
            deviceMachine.transition(DeviceConnectionState.disconnected);
          } on StateError {
            // A concurrent native disconnect may already have moved the state.
          }
        }
        errorMessage = null;
        if (!_wearableRecoverySuspended) unawaited(restoreWearableConnection());
        notifyListeners();
        return false;
      }
      if (connectedDevice?.id != current.id || details.id != current.id) {
        return connectedDevice != null;
      }
      _latestDeviceDetails = details;
      connectedDevice = _mergeDeviceDetails(current);
      notifyListeners();
      return true;
    } on PlatformException catch (error) {
      if (!isCurrent()) return false;
      if (!quiet) {
        errorMessage = _wearableErrorMessage(error, fallback: '设备信息刷新失败，重试');
      }
      notifyListeners();
      return false;
    } catch (_) {
      if (!isCurrent()) return false;
      if (!quiet) errorMessage = '设备信息刷新失败，重试';
      notifyListeners();
      return false;
    } finally {
      if (identical(request, _deviceDetailsRequest)) {
        _deviceDetailsRequest = null;
        _flushCoolWearCapabilityHistoryRetry();
      }
    }
  }

  void _cancelMeasurementWait() {
    measurementAwaitingResult = false;
    _measurementTimeout?.cancel();
    _measurementTimeout = null;
    final cancellation = _measurementStartCancellation;
    _measurementStartCancellation = null;
    if (cancellation != null && !cancellation.isCompleted) {
      cancellation.complete();
    }
  }

  Future<bool> startMeasurement(HealthMetric metric) async {
    if (_ringFirmwareBusy) return false;
    if (_disposed) return false;
    bool reject(String message) {
      errorMessage = message;
      // 第二个入口被拒绝时，不把正在进行的另一轮测量误标为失败。
      if (_activeMeasurementMetric == null) {
        _measurementResult = null;
        _measurementResultOwner = null;
        measurementErrorMessage = message;
      }
      notifyListeners();
      return false;
    }

    if (_firstRingBindingPending) {
      return reject('设备准备尚未完成，请在设备页点击恢复同步后再测量');
    }
    if (!healthReleasePolicy.allowsManualMeasurement(metric)) {
      return reject('此版本暂不支持手动测量');
    }
    if (_measurementStopInFlight != null) {
      return reject('正在结束上一次测量，请稍后重试');
    }
    if (_activeMeasurementMetric != null ||
        deviceState == DeviceConnectionState.measuring) {
      return reject('另一项戒指测量尚未结束，请稍后重试');
    }
    _measurementResult = null;
    _measurementResultOwner = null;
    _cancelMeasurementWait();
    _activeMeasurementMetric = null;
    measurementErrorMessage = null;
    measurementProgress = 0;
    measurementWearConfirmed = true;
    measurementSamples = const [];
    measurementSampleFrequency = 250;
    errorMessage = null;
    if (connectedDevice == null) {
      return reject('请先连接戒指');
    }
    if (!_currentRingAllowsMetric(metric) ||
        !_supportsManualHealthMetric(metric)) {
      return reject('当前设备不支持${metric.label}测量');
    }
    if (isDeviceHistorySyncing) {
      return reject('戒指数据正在同步，请稍后再测量');
    }
    final sessionGeneration = _sessionGeneration;
    final deviceId = connectedDevice!.id;
    final operation = ++_measurementOperationGeneration;
    bool ownsOperation() =>
        _isCurrentSessionGeneration(sessionGeneration) &&
        _measurementOperationGeneration == operation &&
        connectedDevice?.id == deviceId;
    bool isCurrent() =>
        ownsOperation() &&
        _activeMeasurementSessionGeneration == sessionGeneration &&
        _activeMeasurementMetric == metric;
    void fail(String message) {
      _cancelMeasurementWait();
      _measurementTimeout = null;
      _activeMeasurementMetric = null;
      _activeMeasurementSessionGeneration = null;
      measurementErrorMessage = message;
      errorMessage = message;
      if (deviceState == DeviceConnectionState.measuring) {
        deviceMachine.transition(DeviceConnectionState.ready);
      }
      notifyListeners();
    }

    try {
      _activeMeasurementMetric = metric;
      _measurementStartedAt = DateTime.now();
      _activeMeasurementSessionGeneration = sessionGeneration;
      deviceMachine.transition(DeviceConnectionState.measuring);
      final cancellation = Completer<void>();
      _measurementStartCancellation = cancellation;
      // 从发送命令开始计时；原生未确认启动也必须有结束上限，进度不能重置总窗。
      final timeout = measurementTimeLimitFor(metric);
      _measurementTimeout = Timer(timeout, () {
        if (isCurrent()) unawaited(_handleMeasurementTimeout(metric));
      });
      // 取消时立即释放启动等待和它的超时计时器；旧原生 Future 仍有错误处理，
      // 但它的迟到完成不能继续进入新一轮测量。
      await Future.any<void>([
        _wearable.startMeasurement(metric),
        cancellation.future,
      ]).timeout(timeout);
      if (identical(_measurementStartCancellation, cancellation)) {
        _measurementStartCancellation = null;
      }
      if (!isCurrent()) {
        // 极快的真实终态可能先于启动 ACK；不要把已完成结果改成启动失败。
        return ownsOperation() && measurementResult?.metric == metric;
      }
      notifyListeners();
      return true;
    } on WearableSdkNotConfigured catch (_) {
      if (!isCurrent()) return false;
      fail('此功能暂时无法使用，请稍后再试');
    } on TimeoutException catch (_) {
      if (!isCurrent()) return false;
      await _handleMeasurementTimeout(metric);
    } on PlatformException catch (error) {
      if (!isCurrent()) return false;
      fail(_wearableErrorMessage(error, fallback: '${metric.label}测量失败'));
    } catch (_) {
      if (!isCurrent()) return false;
      fail('${metric.label}测量失败，请稍后重试');
    }
    return false;
  }

  Future<void> stopMeasurement(HealthMetric metric) async {
    if (_measurementStopInFlight != null) {
      try {
        await _measurementStopInFlight;
      } catch (_) {
        // 首个停止调用负责报告错误，重复关闭只等待同一个有界清理。
      }
      return;
    }
    if (_activeMeasurementMetric != null &&
        _activeMeasurementMetric != metric) {
      return;
    }
    final sessionGeneration = _sessionGeneration;
    final deviceId = connectedDevice?.id;
    final operation = ++_measurementOperationGeneration;
    bool isCurrent() =>
        _isCurrentSessionGeneration(sessionGeneration) &&
        _measurementOperationGeneration == operation &&
        connectedDevice?.id == deviceId;
    final canSendStop =
        capabilities?.supportsStopMeasurement(metric) != false &&
        connectedDevice != null &&
        deviceState != DeviceConnectionState.disconnected;
    _cancelMeasurementWait();
    _measurementTimeout = null;
    _activeMeasurementMetric = null;
    _activeMeasurementSessionGeneration = null;
    measurementProgress = 0;
    measurementWearConfirmed = true;
    measurementSamples = const [];
    measurementSampleFrequency = 250;
    // 本地取消立即结束等待；旧停止 ACK/失败不得再把随后新测量切回 ready。
    if (deviceState == DeviceConnectionState.measuring) {
      deviceMachine.transition(DeviceConnectionState.ready);
    }
    final stopping = canSendStop ? _stopNativeMeasurement(metric) : null;
    notifyListeners();
    try {
      await stopping;
    } catch (_) {
      if (isCurrent()) errorMessage = '停止测量失败';
    } finally {
      if (isCurrent()) _flushDeviceDetailsRefresh();
    }
    if (isCurrent()) notifyListeners();
  }

  Future<void> _stopNativeMeasurement(HealthMetric metric) async {
    final existing = _measurementStopInFlight;
    if (existing != null) return existing;
    // 界面取消可立即关闭，下一次测量仍须等待原生停止确认/既有五秒截止，
    // 不能让新启动与旧停止命令交叉发送。
    final released = Completer<void>();
    final operation = released.future;
    _measurementStopInFlight = operation;
    try {
      await _wearable
          .stopMeasurement(metric)
          .timeout(const Duration(seconds: 5));
    } finally {
      if (identical(_measurementStopInFlight, operation)) {
        _measurementStopInFlight = null;
      }
      released.complete();
    }
  }

  /// Reads complete SDK-date sleep history, not the home feed's 200-row cache.
  /// [end] includes its calendar day; callers with exclusive ranges subtract
  /// one calendar day before calling this method.
  Future<List<HealthRecord>> loadSleepDays({
    required DateTime start,
    required DateTime end,
  }) => _readSleepDays(start: start, end: end, allDevices: false);

  Future<List<HealthRecord>> _readSleepDays({
    required DateTime start,
    required DateTime end,
    required bool allDevices,
  }) async {
    final generation = _sessionGeneration;
    final preferred = connectedDevice?.id ?? rememberedDevice?.id;
    bool current() =>
        _isCurrentSessionGeneration(generation) &&
        preferred == (connectedDevice?.id ?? rememberedDevice?.id);
    String date(DateTime value) =>
        '${value.year.toString().padLeft(4, '0')}-'
        '${value.month.toString().padLeft(2, '0')}-'
        '${value.day.toString().padLeft(2, '0')}';
    final first = date(start);
    final last = date(end);
    if (first.compareTo(last) > 0) return const [];
    // Saved offsets can differ from the phone's current offset. Read a padded
    // UTC range, then select the stored SDK date without moving cross-night data.
    final from = DateTime.utc(
      start.year,
      start.month,
      start.day,
    ).subtract(const Duration(days: 1));
    final until = DateTime.utc(
      end.year,
      end.month,
      end.day,
    ).add(const Duration(days: 2));
    final summaries = await _healthStore.range(
      metric: HealthMetric.sleep,
      start: from,
      end: until,
    );
    if (!current()) return const [];
    final store = _healthStore;
    final timelines = store is SleepDetailStore
        ? await (store as SleepDetailStore).loadDays(
            deviceId: allDevices ? null : preferred,
            startSdkDate: first,
            endSdkDate: last,
          )
        : const <SleepTimeline>[];
    if (!current()) return const [];
    for (final timeline in timelines) {
      _sleepStatusesByDevice
          .putIfAbsent(timeline.deviceId, () => {})
          .putIfAbsent(
            timeline.sdkDate,
            () => timeline.hasRawData ? 'complete' : 'noData',
          );
    }
    return _releaseRecords(
      projectSleepRecords(
        summaries: summaries.where(hasSaneWearableTransportValues).where((
          record,
        ) {
          final day = sleepRecordSdkDate(record);
          return (allDevices ||
                  preferred == null ||
                  record.deviceId == preferred) &&
              day.compareTo(first) >= 0 &&
              day.compareTo(last) <= 0;
        }),
        timelines: timelines,
      ),
    ).toList();
  }

  Future<HealthRecord?> loadLatestSleepDay() async {
    final generation = _sessionGeneration;
    final preferred = connectedDevice?.id ?? rememberedDevice?.id;
    bool current() =>
        _isCurrentSessionGeneration(generation) &&
        preferred == (connectedDevice?.id ?? rememberedDevice?.id);
    final summaries = await _healthStore.latestForEachMetric();
    if (!current()) return null;
    final store = _healthStore;
    final timeline = store is SleepDetailStore
        ? await (store as SleepDetailStore).loadLatestDay(deviceId: preferred)
        : null;
    if (!current()) return null;

    Future<HealthRecord?> newest(Iterable<HealthRecord> candidates) async {
      final rows =
          candidates
              .where(
                (record) =>
                    record.metric == HealthMetric.sleep &&
                    hasSaneWearableTransportValues(record) &&
                    (preferred == null || record.deviceId == preferred),
              )
              .toList()
            ..sort(
              (a, b) => sleepRecordSdkDate(b).compareTo(sleepRecordSdkDate(a)),
            );
      for (final row in rows) {
        final date = sleepRecordSdkDate(row);
        if (timeline != null && date.compareTo(timeline.sdkDate) < 0) {
          return projectSleepRecords(
            summaries: const [],
            timelines: [timeline],
          ).firstOrNull;
        }
        // The latest nonempty pointer cannot invalidate a newer legacy summary.
        // Fetch that confirmed day too, including explicit empty SDK responses.
        final confirmed = store is SleepDetailStore
            ? await (store as SleepDetailStore).loadDays(
                deviceId: row.deviceId,
                startSdkDate: date,
                endSdkDate: date,
              )
            : const <SleepTimeline>[];
        if (!current()) return null;
        final records = projectSleepRecords(
          summaries: [row],
          timelines: confirmed,
        );
        if (records.isNotEmpty) {
          return projectSleepRecords(
            summaries: records,
            timelines: [?timeline],
          ).firstOrNull;
        }
      }
      return null;
    }

    final selected = await newest(summaries);
    if (!current()) return null;
    if (selected != null) return healthReleasePolicy.projectRecord(selected);
    // Upgrade fallback: latest rows may belong to another device, contain an
    // invalid legacy unit, or be suppressed by a confirmed empty SDK day.
    final history = await _healthStore.range(
      metric: HealthMetric.sleep,
      start: DateTime.utc(1970),
      end: DateTime.utc(DateTime.now().year + 1),
    );
    if (!current()) return null;
    final legacy = await newest(history);
    if (!current()) return null;
    final result =
        legacy ??
        projectSleepRecords(
          summaries: const [],
          timelines: [?timeline],
        ).firstOrNull;
    return result == null ? null : healthReleasePolicy.projectRecord(result);
  }

  Future<void> _persistSleepDay(
    SleepTimeline timeline, {
    required int expectedGeneration,
  }) async {
    timeline = healthReleasePolicy.projectTimeline(timeline);
    if (!_isCurrentSessionGeneration(expectedGeneration)) return;
    final store = _healthStore;
    if (store is! SleepDetailStore) return;
    try {
      await (store as SleepDetailStore).saveConfirmedDay(timeline);
      if (!_isCurrentSessionGeneration(expectedGeneration)) return;
      _sleepStatusesByDevice.putIfAbsent(
        timeline.deviceId,
        () => {},
      )[timeline.sdkDate] = timeline.hasRawData
          ? 'complete'
          : 'noData';
    } catch (_) {
      if (_isCurrentSessionGeneration(expectedGeneration)) {
        if (isDeviceSyncing) _sleepReadFailedDuringSync = true;
        _sleepStatusesByDevice.putIfAbsent(
          timeline.deviceId,
          () => {},
        )[timeline.sdkDate] = 'failed';
      }
    }
  }

  /// Read exact-source samples for the report without selecting another ring,
  /// calling BLE, changing records, or exposing an expired metric grant.
  Future<List<HealthRecord>> loadSleepReportReadings(
    List<HealthRecord> sleep,
  ) async {
    final generation = _sessionGeneration;
    final target = (connectedDevice ?? rememberedDevice)?.id;
    final windows = sleep
        .expand(sleepObservationWindows)
        .where(
          (w) =>
              w.kind != SleepSessionKind.nap && !w.end.isAfter(DateTime.now()),
        )
        .toList();
    if (windows.isEmpty || _accountTransitioning) return const [];
    windows.sort((a, b) => a.start.compareTo(b.start));
    final start = windows.first.start;
    final end = windows
        .map((w) => w.end)
        .reduce((a, b) => a.isAfter(b) ? a : b);
    if (end.difference(start) > const Duration(days: 35)) return const [];
    final ids = sleep
        .map((r) => r.deviceId)
        .where((id) => id.isNotEmpty)
        .toSet();
    final records = <HealthRecord>[];
    for (final metric in [
      HealthMetric.heartRate,
      HealthMetric.hrv,
      HealthMetric.bloodOxygen,
    ]) {
      final rows = await _healthStore.range(
        metric: metric,
        start: start,
        end: end,
      );
      if (!_isCurrentSessionGeneration(generation) ||
          _accountTransitioning ||
          target != (connectedDevice ?? rememberedDevice)?.id) {
        return const [];
      }
      records.addAll(
        _releaseRecords(rows.where((r) => ids.contains(r.deviceId))),
      );
    }
    return records;
  }

  Future<List<HealthRecord>> loadHealthRecords({
    required HealthMetric metric,
    required DateTime start,
    required DateTime end,
  }) async {
    final policy = healthReleasePolicy;
    if (!policy.allowsMetric(metric)) return const [];
    final watchId =
        policy.hasWatchMeasurementScope &&
            WellnessReleasePolicy.watchMeasurementMetrics.contains(metric)
        ? policy.deviceId
        : null;
    final generation = _sessionGeneration;
    final records = await _healthStore.range(
      metric: metric,
      start: start,
      end: end,
    );
    if (!_isCurrentSessionGeneration(generation) ||
        (watchId != null && connectedDevice?.id != watchId)) {
      return const [];
    }
    return deduplicateHealthRecords(
      ringPreferredHealthRecords(
        _releaseRecords(records.where(hasSaneWearableTransportValues)),
        preferredDeviceId: connectedDevice?.id,
      ),
    );
  }

  void setUnits({String? distance, String? temperature}) {
    if (distance != null) distanceUnit = distance;
    if (temperature != null) temperatureUnit = temperature;
    notifyListeners();
  }

  Future<void> _handleMeasurementTimeout(HealthMetric metric) async {
    final generation = _activeMeasurementSessionGeneration;
    if (_activeMeasurementMetric != metric ||
        generation == null ||
        !_isCurrentSessionGeneration(generation)) {
      return;
    }
    final operation = _measurementOperationGeneration;
    final deviceId = connectedDevice?.id;
    _cancelMeasurementWait();
    _activeMeasurementMetric = null;
    _activeMeasurementSessionGeneration = null;
    _measurementTimeout = null;
    measurementErrorMessage =
        connectedDevice?.sdkSource == WearableSdkSource.urion
        ? '未收到新的测量结果，请先确认手表已结束测量'
        : healthReleasePolicy.hasWatchMeasurementScope &&
              WellnessReleasePolicy.watchMeasurementMetrics.contains(metric)
        ? '长时间未收到有效结果，请戴好手表后重试'
        : '长时间未检测到有效结果，请确认戒指已贴合手指后重新测量';
    errorMessage = measurementErrorMessage;
    if (deviceState == DeviceConnectionState.measuring) {
      deviceMachine.transition(DeviceConnectionState.ready);
    }
    final stopping =
        connectedDevice?.sdkSource == WearableSdkSource.urion &&
            capabilities?.supportsStopMeasurement(metric) == false
        ? null
        : _stopNativeMeasurement(metric);
    notifyListeners();
    try {
      await stopping;
    } catch (_) {
      // The timeout result is already actionable; a stop acknowledgement is
      // best-effort and must not replace the wear guidance.
    }
    if (_isCurrentSessionGeneration(generation) &&
        _measurementOperationGeneration == operation &&
        connectedDevice?.id == deviceId) {
      _flushDeviceDetailsRefresh();
    }
  }

  // 界面和控制器共用同一个总等待上限；此时长不是设备测量进度或完成承诺。
  Duration measurementTimeLimitFor(HealthMetric metric) => switch (metric) {
    HealthMetric.hrv => const Duration(seconds: 180),
    // Native owns the 150-second W9S result timeout. This longer Flutter
    // watchdog prevents a race while the 500 Hz stream is settling at 100%.
    HealthMetric.ecg => const Duration(seconds: 160),
    HealthMetric.bloodPressure => const Duration(seconds: 150),
    HealthMetric.bodyComposition ||
    HealthMetric.bloodComposition => const Duration(seconds: 90),
    _ => const Duration(seconds: 75),
  };

  Future<bool> saveHealthWarningSettings(HealthWarningSettings settings) async {
    if (!healthAlertsAvailable) return false;
    if (settings.heartRateUpper < 20 || settings.heartRateUpper > 300) {
      errorMessage = '心率报警值需设置在 20–300 bpm';
      notifyListeners();
      return false;
    }
    if (settings.systolicUpper < 60 || settings.systolicUpper > 300) {
      errorMessage = '收缩压报警值需设置在 60–300 mmHg';
      notifyListeners();
      return false;
    }
    if (settings.diastolicUpper < 20 || settings.diastolicUpper > 200) {
      errorMessage = '舒张压报警值需设置在 20–200 mmHg';
      notifyListeners();
      return false;
    }
    if (settings.temperatureUpper < 20 || settings.temperatureUpper > 45) {
      errorMessage = '皮肤温度提醒值需设置在 20–45℃';
      notifyListeners();
      return false;
    }
    try {
      final api = _api;
      if (api is SaydianHealthCloudApi && session != null) {
        try {
          await (api as SaydianHealthCloudApi).saveHealthWarningSettings(
            settings,
          );
        } on FeatureNotConfiguredException {
          // The old service has no cloud rules. Preserve local reminders until
          // the new compatibility service is switched on.
        } on ApiException catch (error) {
          if (error.statusCode != 404 && error.statusCode != 405) rethrow;
        }
      }
      await _vault.writeHealthWarningSettings(settings);
      healthWarningSettings = settings;
      errorMessage = null;
      notifyListeners();
      return true;
    } catch (_) {
      errorMessage = '健康提醒设置保存失败，请稍后重试';
      notifyListeners();
      return false;
    }
  }

  Future<void> refreshHealthWarningCloudState() async {
    if (!healthAlertsAvailable) return;
    final api = _api;
    if (api is! SaydianHealthCloudApi || session == null) return;
    final expectedGeneration = _sessionGeneration;
    try {
      final cloudApi = api as SaydianHealthCloudApi;
      final results = await Future.wait<Object?>([
        cloudApi.getHealthWarningSettings(),
        cloudApi.getHealthWarningAlerts(),
      ]);
      if (_disposed ||
          session == null ||
          expectedGeneration != _sessionGeneration) {
        return;
      }
      final settings = results[0];
      if (settings is HealthWarningSettings) {
        // The deployed endpoint stores switches plus the heart-rate threshold.
        // Blood-pressure and temperature thresholds remain local App settings.
        final mergedSettings = HealthWarningSettings(
          heartRateEnabled: settings.heartRateEnabled,
          heartRateUpper: settings.heartRateUpper,
          bloodPressureEnabled: settings.bloodPressureEnabled,
          systolicUpper: healthWarningSettings.systolicUpper,
          diastolicUpper: healthWarningSettings.diastolicUpper,
          temperatureEnabled: settings.temperatureEnabled,
          temperatureUpper: healthWarningSettings.temperatureUpper,
        );
        healthWarningSettings = mergedSettings;
        await _vault.writeHealthWarningSettings(mergedSettings);
      }
      final remoteAlerts = results[1] as List<HealthWarningAlert>;
      final merged = <String, HealthWarningAlert>{
        for (final alert in healthWarningAlerts) alert.id: alert,
        for (final alert in remoteAlerts)
          if (!healthWarningAlerts.any(
            (local) => local.id == alert.id && local.reminder != null,
          ))
            alert.id: alert,
      };
      healthWarningAlerts = merged.values.toList()
        ..sort((left, right) => right.triggeredAt.compareTo(left.triggeredAt));
      notifyListeners();
    } on ApiException catch (error) {
      if (error.statusCode == 404 || error.statusCode == 405) return;
      // Background refresh failure must not hide already available local
      // warnings or block the rest of app startup.
    }
  }

  Future<bool> submitFeedback({
    required String category,
    required String content,
    String contact = '',
  }) async {
    if (session == null) {
      errorMessage = '请先登录后提交反馈';
      notifyListeners();
      return false;
    }
    final api = _api;
    if (api is! SaydianFeedbackApi) {
      errorMessage = '此功能暂时无法使用，请稍后再试';
      notifyListeners();
      return false;
    }
    isBusy = true;
    errorMessage = null;
    notifyListeners();
    try {
      await (api as SaydianFeedbackApi).submitFeedback(
        category: category,
        content: content,
        contact: contact,
      );
      return true;
    } on ApiException catch (error) {
      errorMessage = _apiErrorMessage(error, fallback: '反馈提交失败，请稍后重试');
      return false;
    } finally {
      isBusy = false;
      notifyListeners();
    }
  }

  void dismissHealthWarningAlert() {
    final alert = activeHealthWarningAlert;
    if (alert == null) return;
    activeHealthWarningAlert = null;
    unawaited(markHealthWarningRead(alert));
    notifyListeners();
  }

  String healthWarningEventId(HealthWarningAlert alert) =>
      'health-warning-${_stableIdentifierHash(alert.id)}';

  Future<void> markHealthWarningRead(HealthWarningAlert alert) =>
      markNotificationEventRead(healthWarningEventId(alert));

  Future<bool> startSport(SportMode mode) async {
    if (_ringFirmwareBusy) return false;
    if (_startingSport != null) return false;
    if (_firstRingBindingPending) {
      errorMessage = '请重新连接戒指后重试';
      notifyListeners();
      return false;
    }
    if (connectedDevice == null) {
      errorMessage = '请先连接戒指后再开始运动';
      notifyListeners();
      return false;
    }
    final reportedModes = capabilities?.sportModes;
    if (_hasResolvedDeviceCapabilities &&
        reportedModes != null &&
        !reportedModes.contains(mode)) {
      errorMessage = '当前戒指不支持从 APP 开启${mode.label}';
      notifyListeners();
      return false;
    }
    errorMessage = null;
    // The native bridge can deliver a live sample before the start method
    // completes. Keep that sample instead of clearing it after the await.
    liveSportData = const {};
    final owner = _sessionGeneration;
    final target = connectedDevice!.id;
    final operation = ++_sportStartGeneration;
    bool current() =>
        operation == _sportStartGeneration &&
        _isCurrentSessionGeneration(owner) &&
        connectedDevice?.id == target;
    _startingSport = mode;
    _sportStartDispatched = false;
    notifyListeners();
    try {
      // Drain existing read-only transfers before sending a physical command.
      // Do not bypass the native SDK barrier or fail a start because a hidden
      // background sport-history query still owns the transport.
      await _deviceSyncIdle?.future;
      if (!current()) return false;
      final history = _sportHistoryRefresh;
      if (history != null && history.$1 == owner && history.$2 == target) {
        await history.$3;
      }
      if (!current()) return false;
      _sportStartDispatched = true;
      await _wearable.startSport(mode);
      if (!current()) return false;
      activeSport = mode;
      final model = WearableDeviceClassifier.coolwearModelForName(
        connectedDevice!.model ?? connectedDevice!.name,
      );
      _sportRecoveryScope =
          _usesCoolWearAndroid && const {'R7Ultra', 'R7Pro'}.contains(model)
          ? (owner, target.toLowerCase())
          : null;
      sportConnectionInterrupted = false;
      _startingSport = null;
      sportPaused = false;
      if (deviceState == DeviceConnectionState.ready) {
        deviceMachine.transition(DeviceConnectionState.measuring);
      }
      notifyListeners();
      return true;
    } on PlatformException catch (error) {
      if (!current()) return false;
      errorMessage = _wearableErrorMessage(error, fallback: '无法开始运动');
    } on WearableSdkNotConfigured catch (_) {
      if (!current()) return false;
      errorMessage = '此功能暂时无法使用，请稍后再试';
    } catch (_) {
      if (!current()) return false;
      errorMessage = '无法开始运动，请稍后重试';
    } finally {
      if (operation == _sportStartGeneration) {
        _startingSport = null;
        _sportStartDispatched = false;
        if (activeSport == null) liveSportData = const {};
        if (!_disposed) notifyListeners();
      }
    }
    return false;
  }

  void cancelPendingSportStart(SportMode mode) {
    if (_startingSport != mode || _sportStartDispatched) return;
    _sportStartGeneration++;
    _startingSport = null;
    if (!_disposed) notifyListeners();
  }

  Future<void> stopSport() async {
    if (activeSport == null) return;
    final owner = _sessionGeneration;
    final mode = activeSport;
    try {
      await _wearable.stopSport();
      if (!_isCurrentSessionGeneration(owner) || activeSport != mode) return;
      activeSport = null;
      _sportRecoveryScope = null;
      sportConnectionInterrupted = false;
      _startingSport = null;
      sportPaused = false;
      if (deviceState == DeviceConnectionState.measuring) {
        deviceMachine.transition(DeviceConnectionState.ready);
      }
    } on PlatformException catch (error) {
      errorMessage = _wearableErrorMessage(error, fallback: '结束运动失败');
    } catch (_) {
      errorMessage = '结束运动失败，请稍后重试';
    }
    notifyListeners();
    _flushDeviceDetailsRefresh();
  }

  Future<bool> setSportPaused(bool paused) async {
    if (activeSport == null || capabilities?.supportsSportPause != true) {
      errorMessage = '当前戒指不支持暂停运动';
      notifyListeners();
      return false;
    }
    final bridge = _wearable;
    if (bridge is! WearableSportPauseBridge) {
      errorMessage = '当前戒指不支持暂停运动';
      notifyListeners();
      return false;
    }
    try {
      if (paused) {
        await (bridge as WearableSportPauseBridge).pauseSport();
      } else {
        await (bridge as WearableSportPauseBridge).resumeSport();
      }
      sportPaused = paused;
      errorMessage = null;
      notifyListeners();
      return true;
    } on PlatformException catch (error) {
      errorMessage = _wearableErrorMessage(error, fallback: '运动状态切换失败');
    } catch (_) {
      errorMessage = '运动状态切换失败，请稍后重试';
    }
    notifyListeners();
    return false;
  }

  Future<void> refreshSportRecords({bool includeDevice = true}) {
    if (!includeDevice || _startingSport != null || activeSport != null) {
      return _refreshSportRecords(includeDevice: false);
    }
    final pending = _sportHistoryRefresh;
    if (pending != null &&
        pending.$1 == _sessionGeneration &&
        pending.$2 == connectedDevice?.id) {
      return pending.$3;
    }
    final task = _refreshSportRecords(includeDevice: true);
    final slot = (_sessionGeneration, connectedDevice?.id, task);
    _sportHistoryRefresh = slot;
    return task.whenComplete(() {
      if (_sportHistoryRefresh == slot) {
        _sportHistoryRefresh = null;
        if (!_disposed) notifyListeners();
        _flushDeviceDetailsRefresh();
      }
    });
  }

  Future<void> _refreshSportRecords({required bool includeDevice}) async {
    final generation = _sessionGeneration;
    final device = connectedDevice;
    final deviceId = device?.id;
    bool stillCurrent() =>
        _isCurrentSessionGeneration(generation) &&
        connectedDevice?.id == deviceId;
    await Future<void>.delayed(Duration.zero);
    if (!stillCurrent()) return;
    late final List<SportRecord> localRecords;
    try {
      localRecords = (await _healthStore.localSportRecords())
          .map(healthReleasePolicy.projectSport)
          .toList();
    } catch (_) {
      if (stillCurrent()) {
        _sportHistoryReadScope = (generation, deviceId);
        _sportHistoryReadStatus = SportHistoryReadStatus.failed;
        notifyListeners();
      }
      return;
    }
    if (!stillCurrent()) return;
    sportRecords = localRecords;
    if (device == null ||
        !includeDevice ||
        _firstRingBindingPending ||
        (device.sdkSource == WearableSdkSource.coolwear &&
            defaultTargetPlatform == TargetPlatform.iOS)) {
      if (includeDevice) {
        _sportHistoryReadScope = (generation, deviceId);
        _sportHistoryReadStatus = SportHistoryReadStatus.idle;
      }
      notifyListeners();
      return;
    }
    _sportHistoryReadScope = (generation, deviceId);
    _sportHistoryReadStatus = SportHistoryReadStatus.reading;
    notifyListeners();
    try {
      // Android CoolWear can join the health transfer. Other readers wait
      // for the active history read to release the device command queue.
      if (!_usesCoolWearAndroid) await _deviceSyncIdle?.future;
      if (!stillCurrent()) return;
      if (_startingSport != null || activeSport != null) {
        _sportHistoryReadStatus = SportHistoryReadStatus.idle;
        notifyListeners();
        return;
      }
      List<SportRecord> records;
      bool partial = false;
      try {
        records = await _wearable.readSportRecords();
      } on PlatformException catch (error) {
        if (error.code == 'SPORT_UNSUPPORTED') {
          if (stillCurrent()) {
            _sportHistoryReadStatus = SportHistoryReadStatus.idle;
            notifyListeners();
          }
          return;
        }
        if (error.code != 'COOLWEAR_SYNC_TIMEOUT') rethrow;
        partial = true;
        records = [];
        final values = error.details;
        if (values is List) {
          for (final value in values.whereType<Map>()) {
            try {
              final record = SportRecord.fromMap(
                value.cast<Object?, Object?>(),
              );
              if (record.id.isNotEmpty && record.startedAt != null) {
                records.add(record);
              }
            } catch (_) {
              // 单条无效回包不影响同批的其他真实运动。
            }
          }
        }
      }
      final coolWearAndroid =
          !kIsWeb &&
          defaultTargetPlatform == TargetPlatform.android &&
          device.sdkSource == WearableSdkSource.coolwear;
      final localIds = localRecords.map((r) => r.id).toSet();
      bool received = false;
      for (final value in records) {
        if (!stillCurrent()) return;
        final record = healthReleasePolicy.projectSport(value);
        if (coolWearAndroid) {
          final accepted = await _healthStore.importCoolWearAndroidSport(
            device.nativeId,
            record,
          );
          received = received || accepted;
        } else {
          if (!localIds.contains(record.id)) {
            await _healthStore.saveSportRecord(record);
          }
          received = true;
        }
      }
      if (!stillCurrent()) return;
      final stored = await _healthStore.localSportRecords();
      if (!stillCurrent()) return;
      sportRecords = stored.map(healthReleasePolicy.projectSport).toList()
        ..sort(
          (a, b) => (b.startedAt ?? DateTime(1970)).compareTo(
            a.startedAt ?? DateTime(1970),
          ),
        );
      _sportHistoryReadStatus = partial
          ? (received
                ? SportHistoryReadStatus.partial
                : SportHistoryReadStatus.incomplete)
          : SportHistoryReadStatus.complete;
    } catch (_) {
      if (!stillCurrent()) return;
      _sportHistoryReadStatus = SportHistoryReadStatus.failed;
    }
    notifyListeners();
  }

  Future<void> saveLocalSportRecord(SportRecord record) async {
    record = healthReleasePolicy.projectSport(record);
    final generation = _sessionGeneration;
    await _healthStore.saveSportRecord(record);
    if (!_isCurrentSessionGeneration(generation)) return;
    final localRecords = await _healthStore.localSportRecords();
    if (!_isCurrentSessionGeneration(generation)) return;
    final byId = <String, SportRecord>{
      for (final existing in sportRecords) existing.id: existing,
      for (final local in localRecords)
        local.id: healthReleasePolicy.projectSport(local),
    };
    sportRecords = byId.values.toList()
      ..sort(
        (a, b) => (b.startedAt ?? DateTime(1970)).compareTo(
          a.startedAt ?? DateTime(1970),
        ),
      );
    notifyListeners();
  }

  Future<void> refreshDeviceSettings() {
    if (isDeviceSettingsWriting) return Future<void>.value();
    final activeRefresh = _deviceSettingsRefresh;
    if (activeRefresh != null) return activeRefresh;

    late final Future<void> refresh;
    refresh = _refreshDeviceSettings().whenComplete(() {
      if (!identical(_deviceSettingsRefresh, refresh)) return;
      _deviceSettingsRefresh = null;
      if (_disposed) return;
      isDeviceSettingsLoading = false;
      notifyListeners();
      _flushDeviceDetailsRefresh();
    });
    _deviceSettingsRefresh = refresh;
    return refresh;
  }

  Future<void> _refreshDeviceSettings() async {
    final settingsGeneration = _deviceSettingsGeneration;
    await Future<void>.delayed(Duration.zero);
    if (_disposed || settingsGeneration != _deviceSettingsGeneration) return;
    if (connectedDevice == null) {
      autoMeasureSettings = const {};
      autoMeasureIntervals = const {};
      heartRateWarningSupported = false;
      deviceSettingsStatus = '请先连接戒指';
      notifyListeners();
      return;
    }
    final expectedDeviceId = connectedDevice!.id;
    bool isCurrent() =>
        !_disposed &&
        !_accountTransitioning &&
        settingsGeneration == _deviceSettingsGeneration &&
        connectedDevice?.id == expectedDeviceId;
    isDeviceSettingsLoading = true;
    deviceSettingsStatus = '正在读取戒指设置';
    notifyListeners();
    try {
      Map<String, bool> settings;
      try {
        settings = await _readAfterCoolWearQueue(
          _wearable.readAutoMeasureSettings,
          isCurrent,
        );
      } on PlatformException catch (error) {
        if (!_isTransientDeviceSettingsError(error)) rethrow;
        if (!isCurrent()) return;
        deviceSettingsStatus = '戒指正在准备设置，正在重新读取';
        notifyListeners();
        await Future<void>.delayed(const Duration(milliseconds: 650));
        if (!isCurrent()) return;
        settings = await _readAfterCoolWearQueue(
          _wearable.readAutoMeasureSettings,
          isCurrent,
        );
      }
      if (!isCurrent()) return;
      autoMeasureSettings = settings;
      var partialRead = false;
      final bridge = _wearable;
      if (bridge is WearableAutoMeasureIntervalBridge) {
        try {
          final intervals = await (bridge as WearableAutoMeasureIntervalBridge)
              .readAutoMeasureIntervals();
          if (!isCurrent()) return;
          autoMeasureIntervals = intervals;
        } on PlatformException {
          partialRead = true;
        } catch (_) {
          partialRead = true;
        }
      } else {
        autoMeasureIntervals = const {};
      }
      try {
        final warning = isWellnessOnly
            ? null
            : await _wearable.readHeartRateWarning();
        if (!isCurrent()) return;
        heartRateWarningSupported = warning != null;
        if (warning != null && warning > 0) {
          final bounded = warning.clamp(70, 185).toInt();
          heartRateWarning = (bounded ~/ 5) * 5;
        }
      } on PlatformException {
        partialRead = true;
      } catch (_) {
        partialRead = true;
      }
      if (!isCurrent()) return;
      if (settings.isEmpty && !heartRateWarningSupported) {
        deviceSettingsStatus = partialRead
            ? '读取戒指设置失败，请点击重试'
            : '当前戒指未提供可设置的健康检测项目';
      } else {
        deviceSettingsStatus = partialRead ? '主要设置已读取，部分项目可稍后刷新' : '设置已同步';
      }
    } on PlatformException catch (error) {
      if (!isCurrent()) return;
      deviceSettingsStatus = autoMeasureSettings.isEmpty
          ? _wearableErrorMessage(error, fallback: '读取戒指设置失败，请点击重试')
          : '刷新失败，已显示上次读取的设置';
    } catch (_) {
      if (!isCurrent()) return;
      deviceSettingsStatus = autoMeasureSettings.isEmpty
          ? '戒指设置读取失败，请稍后重试'
          : '刷新失败，已显示上次读取的设置';
    }
    if (!_disposed) notifyListeners();
  }

  bool _isTransientDeviceSettingsError(PlatformException error) => const {
    'AUTO_MEASURE_READ_FAILED',
    'AUTO_MEASURE_READ_TIMEOUT',
    'WEARABLE_ERROR',
  }.contains(error.code);

  Future<void> _writeMonitoringSetting(Future<void> Function() write) async {
    final deviceId = connectedDevice?.id;
    if (deviceId == null) {
      errorMessage = '请先连接戒指';
      notifyListeners();
      return;
    }
    if (isDeviceSettingsLoading ||
        isDeviceSettingsWriting ||
        _accountTransitioning) {
      return;
    }
    final generation = _sessionGeneration;
    final settingsGeneration = _deviceSettingsGeneration;
    bool current() =>
        !_disposed &&
        !_accountTransitioning &&
        generation == _sessionGeneration &&
        settingsGeneration == _deviceSettingsGeneration &&
        connectedDevice?.id == deviceId;
    isDeviceSettingsWriting = true;
    errorMessage = null;
    deviceSettingsStatus = '正在写入并确认戒指设置';
    notifyListeners();
    try {
      await write();
      if (current()) deviceSettingsStatus = '设置已由戒指读回确认';
    } catch (error) {
      if (!current()) return;
      deviceSettingsStatus = '设置未确认，请从戒指刷新后重试';
      errorMessage = error is PlatformException
          ? _wearableErrorMessage(error, fallback: '写入戒指设置失败')
          : '设置未确认，请从戒指刷新后重试';
    } finally {
      if (settingsGeneration == _deviceSettingsGeneration) {
        isDeviceSettingsWriting = false;
        if (!_disposed) notifyListeners();
        _flushDeviceDetailsRefresh();
      }
    }
  }

  Future<void> setAutoMeasureSetting(String type, bool enabled) async {
    final deviceId = connectedDevice?.id;
    final generation = _deviceSettingsGeneration;
    await _writeMonitoringSetting(() async {
      if (!autoMeasureSettings.containsKey(type)) {
        throw PlatformException(code: 'UNSUPPORTED', message: '请先读取戒指支持的监测项目');
      }
      await _wearable.setAutoMeasureSetting(type, enabled);
      if (generation != _deviceSettingsGeneration ||
          connectedDevice?.id != deviceId) {
        return;
      }
      final actual = await _wearable.readAutoMeasureSettings();
      if (generation != _deviceSettingsGeneration ||
          connectedDevice?.id != deviceId) {
        return;
      }
      autoMeasureSettings = actual;
      if (actual[type] != enabled) {
        throw PlatformException(
          code: 'READBACK_MISMATCH',
          message: '戒指返回的开关与设置不一致，请刷新后重试',
        );
      }
    });
  }

  Future<void> setAutoMeasureInterval(String type, int minutes) async {
    final deviceId = connectedDevice?.id;
    final generation = _deviceSettingsGeneration;
    await _writeMonitoringSetting(() async {
      final bridge = _wearable;
      final setting = autoMeasureIntervals[type];
      if (bridge is! WearableAutoMeasureIntervalBridge ||
          setting == null ||
          !setting.canModify ||
          !setting.choices.contains(minutes) ||
          autoMeasureSettings[type] != true) {
        throw PlatformException(
          code: 'UNSUPPORTED',
          message: '当前戒指不支持此监测间隔，请刷新设置',
        );
      }
      await (bridge as WearableAutoMeasureIntervalBridge)
          .setAutoMeasureInterval(type, minutes);
      if (generation != _deviceSettingsGeneration ||
          connectedDevice?.id != deviceId) {
        return;
      }
      final actual = await (bridge as WearableAutoMeasureIntervalBridge)
          .readAutoMeasureIntervals();
      if (generation != _deviceSettingsGeneration ||
          connectedDevice?.id != deviceId) {
        return;
      }
      autoMeasureIntervals = actual;
      if (actual[type]?.minutes != minutes) {
        throw PlatformException(
          code: 'READBACK_MISMATCH',
          message: '戒指返回的监测间隔与设置不一致，请刷新后重试',
        );
      }
    });
  }

  Future<void> _cancelPendingWearableRestore() async {
    _cancelWearableRecoveryRetry();
    _wearableRestoreGeneration++;
    final pending = _wearableRestoreInFlight;
    if (pending == null) return;
    try {
      await _wearable.stopScan().timeout(const Duration(seconds: 3));
    } catch (_) {
      // The restore may already be connecting. Waiting below still prevents
      // an old target from racing a user-selected device.
    }
    try {
      await pending;
    } catch (_) {
      // Restore failures are already translated into controller status.
    }
  }

  Future<void> restoreWearableConnection() async {
    if (!_allowAutomaticWearableRestore ||
        _disposed ||
        (supportsLocalOnlyUse && !isAuthenticated && !isLocalMode) ||
        _accountTransitioning ||
        _wearableRecoverySuspended ||
        !_privacyConsentGranted ||
        !_wearableAccountRecoveryAllowed ||
        connectedDevice != null ||
        deviceState != DeviceConnectionState.disconnected) {
      return;
    }
    final active = _wearableRestoreInFlight;
    if (active != null) {
      await active;
      return;
    }
    _wearableRecoveryRetryTimer?.cancel();
    _wearableRecoveryRetryTimer = null;
    final generation = _wearableRestoreGeneration;
    final continuing = isWearableRecovering && _iosQRingRecovery;
    isWearableRecovering = _canRecoverRememberedDevice;
    if (!isWearableRecovering) {
      wearableRecoveryMessage = _rememberedDeviceConfirmationMessage;
    } else if (!continuing) {
      _showProximityWait();
    }
    if (_rememberedDeviceConfirmationMessage != null) {
      notifyListeners();
      return;
    }
    late final Future<void> restore;
    restore = _runWearableConnectionRestore(generation);
    _wearableRestoreInFlight = restore;
    try {
      await restore;
    } finally {
      if (identical(_wearableRestoreInFlight, restore)) {
        _wearableRestoreInFlight = null;
        _scheduleWearableRecoveryRetry();
      }
    }
  }

  void _cancelWearableRecoveryRetry() {
    _wearableRecoveryRetryTimer?.cancel();
    _wearableRecoveryRetryTimer = null;
    _wearableRecoveryRetryAttempt = 0;
  }

  bool get _canRetryCoolWearRecovery =>
      defaultTargetPlatform == TargetPlatform.android &&
      _allowAutomaticWearableRestore &&
      !_disposed &&
      _appIsForeground &&
      !_accountTransitioning &&
      !_wearableRecoverySuspended &&
      _privacyConsentGranted &&
      _wearableAccountRecoveryAllowed &&
      _canRecoverRememberedDevice &&
      rememberedDevice?.sdkSource == WearableSdkSource.coolwear &&
      connectedDevice == null &&
      deviceState == DeviceConnectionState.disconnected &&
      _wearableConnectInFlight == null &&
      _wearableReconnectInFlight == null &&
      (!supportsLocalOnlyUse || isAuthenticated || isLocalMode);

  void _scheduleWearableRecoveryRetry() {
    if (!_canRetryCoolWearRecovery) {
      _cancelWearableRecoveryRetry();
      return;
    }
    if (_wearableRecoveryRetryTimer?.isActive ?? false) return;
    // A completed scan with no target is not continuous native recovery.
    // Retry only the current owner's exact saved target, with bounded spacing;
    // never substitute a nearby ring by name or replay a settings write.
    const delays = [8, 15, 30];
    final seconds = delays[_wearableRecoveryRetryAttempt.clamp(0, 2)];
    _wearableRecoveryRetryAttempt++;
    final generation = _wearableRestoreGeneration;
    final sessionGeneration = _sessionGeneration;
    final target = rememberedDevice!.id;
    _wearableRecoveryRetryTimer = Timer(Duration(seconds: seconds), () {
      _wearableRecoveryRetryTimer = null;
      if (!_canRetryCoolWearRecovery ||
          generation != _wearableRestoreGeneration ||
          sessionGeneration != _sessionGeneration ||
          rememberedDevice?.id != target) {
        return;
      }
      unawaited(restoreWearableConnection());
    });
  }

  Future<void> _runWearableConnectionRestore(int generation) async {
    final bridge = _wearable;
    if (bridge is! WearableConnectionRecoveryBridge) return;
    final target = rememberedDevice;
    final ownerGeneration = _sessionGeneration;
    bool current() =>
        !_disposed &&
        !_accountTransitioning &&
        ownerGeneration == _sessionGeneration &&
        generation == _wearableRestoreGeneration &&
        rememberedDevice?.id == target?.id &&
        connectedDevice == null;
    if (target != null) {
      _diagnosticDevice = target;
      syncDiagnostics.begin(
        _healthOwnerFor(session),
        target.id,
        connectionKind: 'automatic_recovery',
      );
      _diagnose(SyncDiagnosticStage.connect, SyncDiagnosticState.pending);
    }
    void diagnoseFailure([String? nativeCode]) {
      if (target != null && current()) {
        _diagnose(
          SyncDiagnosticStage.connect,
          SyncDiagnosticState.failed,
          code: connectionDiagnosticCode(nativeCode),
        );
      }
    }

    try {
      final device = await (bridge as WearableConnectionRecoveryBridge)
          .restoreConnection(
            profile: WearableUserProfile.fromMember(
              memberProfile,
              targetSteps: stepGoal,
            ),
          );
      if (_disposed || generation != _wearableRestoreGeneration) {
        if (device != null && connectedDevice == null) {
          try {
            await _wearable.disconnect();
          } catch (_) {
            // The stale native session is best-effort cleanup. The pending
            // manual action will still perform its own guarded disconnect.
          }
        }
        return;
      }
      if (device == null) {
        diagnoseFailure();
        return;
      }
      if (connectedDevice != null) return;
      await _restoreReconnectedDevice(device.toJson());
    } on PlatformException catch (error) {
      if (generation != _wearableRestoreGeneration) return;
      if (error.code == 'NO_SAVED_DEVICE') return;
      diagnoseFailure(error.code);
      sdkStatus = _wearableErrorMessage(error, fallback: '戒指自动重连失败');
      notifyListeners();
    } catch (_) {
      if (generation != _wearableRestoreGeneration) return;
      diagnoseFailure();
      sdkStatus = '戒指自动重连失败，可在设备页重新连接';
      notifyListeners();
    }
  }

  Future<void> setHeartRateWarning(int value) async {
    _requireFullHealthRelease();
    if (connectedDevice == null) {
      errorMessage = '请先连接戒指';
      notifyListeners();
      return;
    }
    try {
      await _wearable.setHeartRateWarning(value);
      heartRateWarning = value;
      deviceSettingsStatus = '心率提醒已写入戒指';
    } on PlatformException catch (error) {
      errorMessage = _wearableErrorMessage(error, fallback: '心率提醒设置失败');
    }
    notifyListeners();
  }

  FeatureAvailability availabilityFor(DeviceFeature feature) {
    if (!_allowsDeviceFeature(feature)) {
      return const FeatureAvailability(
        FeatureAvailabilityStatus.serviceUnavailable,
      );
    }
    if (connectedDevice == null) {
      return const FeatureAvailability(FeatureAvailabilityStatus.needsDevice);
    }
    final currentCapabilities = capabilities;
    if (!_hasResolvedDeviceCapabilities || currentCapabilities == null) {
      return const FeatureAvailability(
        FeatureAvailabilityStatus.serviceUnavailable,
      );
    }
    if (!currentCapabilities.supportsFeature(feature)) {
      return const FeatureAvailability(
        FeatureAvailabilityStatus.unsupportedDevice,
      );
    }
    if (!currentCapabilities.integratedFeatures.contains(feature)) {
      return const FeatureAvailability(
        FeatureAvailabilityStatus.serviceUnavailable,
      );
    }
    return const FeatureAvailability(FeatureAvailabilityStatus.ready);
  }

  // Initial capability probes share the vendor command queue. Only retry a
  // rejected READ; never repeat a settings write or carry it to a new owner.
  Future<T> _readAfterCoolWearQueue<T>(
    Future<T> Function() read,
    bool Function() isCurrent,
  ) async {
    final waitForQueue =
        defaultTargetPlatform == TargetPlatform.iOS &&
        connectedDevice?.sdkSource == WearableSdkSource.coolwear;
    for (var attempt = 0; ; attempt++) {
      if (!isCurrent()) {
        throw PlatformException(code: 'DEVICE_CHANGED');
      }
      try {
        return await read();
      } on PlatformException catch (error) {
        if (!waitForQueue ||
            !const {'CONNECT_BUSY', 'DEVICE_BUSY'}.contains(error.code) ||
            attempt >= 40) {
          rethrow;
        }
        await Future<void>.delayed(const Duration(milliseconds: 500));
      }
    }
  }

  Future<Map<String, Object?>> readDeviceFeature(DeviceFeature feature) async {
    final availability = availabilityFor(feature);
    if (!availability.isReady) {
      errorMessage = availability.message;
      notifyListeners();
      return const {};
    }
    final generation = _sessionGeneration;
    final settingsGeneration = _deviceSettingsGeneration;
    final deviceId = connectedDevice?.id;
    bool isCurrent() =>
        !_disposed &&
        generation == _sessionGeneration &&
        settingsGeneration == _deviceSettingsGeneration &&
        connectedDevice?.id == deviceId;
    _setDeviceFeatureBusy(feature, true);
    try {
      var value = await _readAfterCoolWearQueue(
        () => _wearable.readDeviceFeature(feature),
        () => isCurrent() && availabilityFor(feature).isReady,
      );
      if (!isCurrent()) return const {};
      if (feature == DeviceFeature.u19Pulse && deviceId != null) {
        value = await _mergeU19PulseHistory(
          value,
          deviceId,
          generation,
          settingsGeneration,
        );
        if (!isCurrent()) return const {};
      }
      errorMessage = null;
      deviceFeatureData = {...deviceFeatureData, feature: value};
      return value;
    } on PlatformException catch (error) {
      if (!isCurrent()) return const {};
      errorMessage = _wearableErrorMessage(
        error,
        fallback: '${feature.label}暂时无法读取',
      );
      if (feature == DeviceFeature.gestureControl &&
          connectedDevice?.sdkSource == WearableSdkSource.qring &&
          const {
            'QRING_CONTROL_UNCONFIRMED',
            'QRING_CONTROL_RECONNECT',
          }.contains(error.code)) {
        // AppShell consumes the shared snackbar error. Keep this connection's
        // unsafe-retry state separately, without retaining a confirmed mode.
        final failure = <String, Object?>{
          'requiresReconnect': true,
          'readbackVerified': false,
          'errorMessage': errorMessage,
        };
        deviceFeatureData = {...deviceFeatureData, feature: failure};
        return failure;
      }
      return const {};
    } catch (_) {
      if (!isCurrent()) return const {};
      errorMessage = '${feature.label}暂时无法读取，请稍后重试';
      return const {};
    } finally {
      if (isCurrent()) _setDeviceFeatureBusy(feature, false);
    }
  }

  Future<Map<String, Object?>> _mergeU19PulseHistory(
    Map<String, Object?> value,
    String id,
    int sessionGeneration,
    int settingsGeneration,
  ) async {
    final owner = _healthOwnerFor(session);
    bool current() =>
        !_disposed &&
        sessionGeneration == _sessionGeneration &&
        settingsGeneration == _deviceSettingsGeneration &&
        connectedDevice?.id == id &&
        owner == _healthOwnerFor(session);
    if (!current() || !id.startsWith('urion:')) return const {};
    final store = _healthStore;
    if (store is! UrionPulseHistoryStore) return value;
    final incoming = <UrionPulseRecord>[
      for (final raw in [
        if (value['pulseHistory'] is List) ...value['pulseHistory'] as List,
        value['pulse'],
      ])
        ?UrionPulseRecord.tryParse(raw, deviceId: id),
    ];
    await (store as UrionPulseHistoryStore).saveUrionPulseHistory(
      incoming,
      ownerId: owner,
    );
    if (!current()) return const {};
    final saved = await (store as UrionPulseHistoryStore).readUrionPulseHistory(
      ownerId: owner,
      deviceId: id,
    );
    if (!current()) return const {};
    return {
      ...value,
      'pulseHistory': saved.map((r) => r.toMap()).toList(),
      if (saved.isNotEmpty) 'pulse': saved.first.toMap(),
    };
  }

  Future<void> _cacheU19FeatureEvent(
    DeviceFeature feature,
    Map<String, Object?> value,
  ) async {
    final id = connectedDevice?.id;
    final sessionGeneration = _sessionGeneration;
    final settingsGeneration = _deviceSettingsGeneration;
    if (id == null || !id.startsWith('urion:')) return;
    final merged = feature == DeviceFeature.u19Pulse
        ? await _mergeU19PulseHistory(
            value,
            id,
            sessionGeneration,
            settingsGeneration,
          )
        : value;
    if (_disposed ||
        sessionGeneration != _sessionGeneration ||
        settingsGeneration != _deviceSettingsGeneration ||
        connectedDevice?.id != id) {
      return;
    }
    deviceFeatureData = {...deviceFeatureData, feature: merged};
    notifyListeners();
  }

  Future<bool> confirmU19MeasurementIdle() async {
    if (connectedDevice?.sdkSource != WearableSdkSource.urion) return false;
    final id = connectedDevice!.id;
    final generation = _sessionGeneration;
    await _wearable.writeDeviceFeature(DeviceFeature.basicSettings, const {
      'operation': 'confirmMeasurementIdle',
    });
    return generation == _sessionGeneration && connectedDevice?.id == id;
  }

  Future<Map<String, Object?>> readWatchFaceProfile() async {
    if (connectedDevice == null) return const {};
    final bridge = _wearable;
    if (bridge is! WearableWatchFaceProfileBridge) return const {};
    try {
      return await (bridge as WearableWatchFaceProfileBridge)
          .getWatchFaceProfile();
    } catch (_) {
      // Never guess a device-family profile: a wrong binary compatibility
      // tuple can make a valid watch-face file fail or damage the transfer.
      return const {};
    }
  }

  bool get usesNativeWatchFaceMarket =>
      defaultTargetPlatform == TargetPlatform.iOS &&
      _wearable is WearableNativeWatchFaceBridge;

  Future<List<NativeWatchFaceCatalogItem>> readNativeWatchFaceCatalog() async {
    if (connectedDevice == null || !usesNativeWatchFaceMarket) {
      throw UnsupportedError('当前平台不支持原生显示样式目录');
    }
    return (_wearable as WearableNativeWatchFaceBridge)
        .getNativeWatchFaceCatalog();
  }

  Future<NativeWatchFaceDownload> downloadNativeWatchFace(
    String catalogId,
  ) async {
    if (connectedDevice == null || !usesNativeWatchFaceMarket) {
      throw UnsupportedError('当前平台不支持原生显示样式下载');
    }
    return (_wearable as WearableNativeWatchFaceBridge).downloadNativeWatchFace(
      catalogId,
    );
  }

  Future<bool> writeDeviceFeature(
    DeviceFeature feature,
    Map<String, Object?> values,
  ) async {
    if (_ringFirmwareBusy) return false;
    if (feature == DeviceFeature.gestureControl &&
        _usesCoolWearAndroid &&
        isDeviceHistorySyncing) {
      errorMessage = '正在同步戒指数据，完成后即可设置手势';
      notifyListeners();
      return false;
    }
    final availability = availabilityFor(feature);
    if (!availability.isReady) {
      errorMessage = availability.message;
      notifyListeners();
      return false;
    }
    final generation = _sessionGeneration;
    final settingsGeneration = _deviceSettingsGeneration;
    final deviceId = connectedDevice?.id;
    bool isCurrent() =>
        !_disposed &&
        generation == _sessionGeneration &&
        settingsGeneration == _deviceSettingsGeneration &&
        connectedDevice?.id == deviceId;
    _setDeviceFeatureBusy(feature, true);
    try {
      await _wearable.writeDeviceFeature(feature, values);
      if (!isCurrent()) return false;
      deviceFeatureData = {
        ...deviceFeatureData,
        feature: {...?deviceFeatureData[feature], ...values},
      };
      errorMessage = null;
      return true;
    } on PlatformException catch (error) {
      if (!isCurrent()) return false;
      errorMessage = _wearableErrorMessage(
        error,
        fallback: '${feature.label}保存失败',
      );
      if (feature == DeviceFeature.gestureControl &&
          connectedDevice?.sdkSource == WearableSdkSource.qring &&
          const {
            'QRING_CONTROL_UNCONFIRMED',
            'QRING_CONTROL_RECONNECT',
          }.contains(error.code)) {
        deviceFeatureData = {
          ...deviceFeatureData,
          feature: {
            'requiresReconnect': true,
            'readbackVerified': false,
            'errorMessage': errorMessage,
          },
        };
      }
      return false;
    } catch (_) {
      if (!isCurrent()) return false;
      errorMessage = '${feature.label}保存失败，请稍后重试';
      return false;
    } finally {
      if (isCurrent()) _setDeviceFeatureBusy(feature, false);
    }
  }

  Future<bool> triggerDeviceAction(
    DeviceFeature feature, {
    bool enabled = true,
  }) async =>
      await _triggerDeviceAction(feature, enabled: enabled) ==
      DeviceActionOutcome.succeeded;

  Future<DeviceActionOutcome> startCameraRemote() =>
      _triggerDeviceAction(DeviceFeature.camera, enabled: true);

  Future<DeviceActionOutcome> _triggerDeviceAction(
    DeviceFeature feature, {
    required bool enabled,
  }) async {
    final availability = availabilityFor(feature);
    if (!availability.isReady) {
      errorMessage = availability.message;
      notifyListeners();
      return DeviceActionOutcome.failed;
    }
    final generation = _sessionGeneration;
    final settingsGeneration = _deviceSettingsGeneration;
    final deviceId = connectedDevice?.id;
    bool isCurrent() =>
        !_disposed &&
        generation == _sessionGeneration &&
        settingsGeneration == _deviceSettingsGeneration &&
        connectedDevice?.id == deviceId;
    _setDeviceFeatureBusy(feature, true);
    try {
      await _wearable.triggerDeviceAction(feature, enabled: enabled);
      if (!isCurrent()) return DeviceActionOutcome.failed;
      if (feature == DeviceFeature.camera && enabled) {
        deviceFeatureData = {
          ...deviceFeatureData,
          feature: {...?deviceFeatureData[feature], 'requiresReconnect': false},
        };
      }
      errorMessage = null;
      return DeviceActionOutcome.succeeded;
    } on PlatformException catch (error) {
      if (!isCurrent()) return DeviceActionOutcome.failed;
      errorMessage = _wearableErrorMessage(
        error,
        fallback: '${feature.label}暂时无法使用',
      );
      // 仅 iOS 原生确认读操作占用且尚未发送开启指令时，才允许页面重试。
      final details = error.details;
      if (feature == DeviceFeature.camera &&
          enabled &&
          defaultTargetPlatform == TargetPlatform.iOS &&
          connectedDevice?.sdkSource == WearableSdkSource.qring &&
          error.code == 'DEVICE_BUSY' &&
          details is Map &&
          details['retryableCameraReadBusy'] == true) {
        return DeviceActionOutcome.retryableCameraReadBusy;
      }
      if (feature == DeviceFeature.camera &&
          connectedDevice?.sdkSource == WearableSdkSource.qring &&
          const {
            'QRING_CONTROL_UNCONFIRMED',
            'QRING_CONTROL_RECONNECT',
          }.contains(error.code)) {
        deviceFeatureData = {
          ...deviceFeatureData,
          feature: {...?deviceFeatureData[feature], 'requiresReconnect': true},
        };
      }
      return DeviceActionOutcome.failed;
    } catch (_) {
      if (!isCurrent()) return DeviceActionOutcome.failed;
      errorMessage = '${feature.label}暂时无法使用，请稍后重试';
      return DeviceActionOutcome.failed;
    } finally {
      if (isCurrent()) _setDeviceFeatureBusy(feature, false);
    }
  }

  void _setDeviceFeatureBusy(DeviceFeature feature, bool busy) {
    final next = {...deviceFeatureBusy};
    if (busy) {
      next.add(feature);
    } else {
      next.remove(feature);
    }
    deviceFeatureBusy = next;
    notifyListeners();
    if (!busy) _flushDeviceDetailsRefresh();
  }

  Future<void> synchronizeCloud() async {
    if (_disposed || _accountTransitioning) return;
    // 自动补传与测量完成可能同时请求同步；后来的调用必须等待同一轮
    // 真正结束，不能提前返回成功，也不能再启动一份上传任务。
    final active = _activeCloudSync;
    if (active != null) {
      await active;
      return;
    }
    if (session == null) {
      cloudSyncStatus = '未登录，数据仅保存在本机';
      if (!_disposed) notifyListeners();
      return;
    }
    final generation = _sessionGeneration;
    final completion = Completer<void>();
    final activeFuture = completion.future;
    _activeCloudSync = activeFuture;
    try {
      final result = await _syncService.synchronizeNow(
        isCurrent: () =>
            !_accountTransitioning && _isCurrentSessionGeneration(generation),
        onDiagnostic: (state, code, uploaded, rejected) {
          if (_isCurrentSessionGeneration(generation)) {
            _diagnose(
              SyncDiagnosticStage.upload,
              state,
              code: code,
              uploaded: uploaded,
              rejected: rejected,
            );
          }
        },
      );
      if (_accountTransitioning || !_isCurrentSessionGeneration(generation)) {
        return;
      }
      var downloaded = 0;
      final api = _api;
      if (api is CloudHealthRecordReader) {
        final reader = api as CloudHealthRecordReader;
        try {
          try {
            downloaded = await _pullCloudHealthRecords(reader, generation);
          } on ApiException catch (error) {
            // 启动时配置刷新可能撤销正在读取的旧许可。只按当前许可重新
            // 读一次，不重传、不放宽授权；换号、退出或普通接口错误不重试。
            if (error.code != 'HEALTH_POLICY_CHANGED' ||
                _accountTransitioning ||
                !_isCurrentSessionGeneration(generation)) {
              rethrow;
            }
            // 戒指与U19许可依次加载。先等待整轮刷新及原生确认完成，
            // 避免第二次读取又撞上后半轮配置变化；这不会写手表设置。
            await refreshReadOnlyHealthFeatures();
            if (_accountTransitioning ||
                !_isCurrentSessionGeneration(generation)) {
              return;
            }
            downloaded = await _pullCloudHealthRecords(reader, generation);
          }
        } on ApiException catch (error) {
          if (!_isCurrentSessionGeneration(generation)) return;
          cloudSyncStatus = result.uploaded > 0
              ? '本机数据已上传，云端记录暂时无法读取'
              : _apiErrorMessage(error, fallback: '云端记录暂时无法读取');
          return;
        }
      }
      cloudSyncStatus =
          result.message ?? '已上传 ${result.uploaded} 条，读取 $downloaded 条云端记录';
    } on ApiException catch (error) {
      if (!_isCurrentSessionGeneration(generation)) return;
      _diagnose(
        SyncDiagnosticStage.upload,
        SyncDiagnosticState.failed,
        code: error.statusCode == 401
            ? SyncDiagnosticCode.authExpired
            : SyncDiagnosticCode.networkError,
      );
      cloudSyncStatus = _apiErrorMessage(error, fallback: '数据上传失败，请稍后重试');
    } finally {
      if (!completion.isCompleted) completion.complete();
      if (identical(_activeCloudSync, activeFuture)) {
        _activeCloudSync = null;
      }
      if (_isCurrentSessionGeneration(generation)) notifyListeners();
    }
  }

  Future<int> _pullCloudHealthRecords(
    CloudHealthRecordReader reader,
    int generation,
  ) async {
    String? before;
    final cursors = <String>{};
    var received = 0;
    for (var pageNumber = 0; pageNumber < 100; pageNumber++) {
      if (_accountTransitioning || !_isCurrentSessionGeneration(generation)) {
        return received;
      }
      final page = await reader.getCloudHealthRecords(before: before);
      if (_accountTransitioning || !_isCurrentSessionGeneration(generation)) {
        return received;
      }
      final records = _releaseRecords(page.records).toList();
      try {
        await _confirmUrionTrendReadback(records, generation);
      } catch (_) {
        // A local trend proof is optional. Ordinary health sync can still finish.
      }
      if (!_isCurrentSessionGeneration(generation) || _accountTransitioning) {
        return received;
      }
      await _healthStore.upsertSynced(records);
      if (!_isCurrentSessionGeneration(generation)) return received;
      received += records.length;
      final next = page.nextCursor;
      if (next == null) {
        await _refreshHealthRecordCache(expectedGeneration: generation);
        return received;
      }
      if (next.isEmpty || !cursors.add(next)) {
        throw const ApiException(
          'Cloud health history could not be completed.',
          code: 'INVALID_HEALTH_CURSOR',
        );
      }
      before = next;
    }
    throw const ApiException(
      'Cloud health history is larger than this device can load at once.',
      code: 'HEALTH_HISTORY_LIMIT',
    );
  }

  Future<void> _drainCloudSync() async {
    final active = _activeCloudSync;
    if (active == null) return;
    try {
      await active;
    } catch (_) {
      // Account switching must proceed after a failed upload as well.
    }
  }

  Future<void> refreshCare({bool reportGlobalError = true}) async {
    final generation = _sessionGeneration;
    if (session == null) {
      careMembers = const [];
      careStatus = '请先登录';
      careErrorMessage = null;
      notifyListeners();
      return;
    }
    careStatus = '加载中';
    careErrorMessage = null;
    notifyListeners();
    try {
      final sourceMembers = await _api.getCareMembers();
      if (!_isCurrentSessionGeneration(generation)) return;
      careMembers = _careMembersWithoutCurrentAccount(sourceMembers);
      careStatus = '已加载';
      if (kDebugMode) {
        debugPrint(
          'Care members refreshed: source=${sourceMembers.length}, '
          'visible=${careMembers.length}, signedInMemberId='
          '${session?.memberId.trim().isNotEmpty == true ? 'set' : 'empty'}',
        );
      }
    } on ApiException catch (error) {
      if (!_isCurrentSessionGeneration(generation)) return;
      careErrorMessage = _apiErrorMessage(error, fallback: '关爱数据暂时无法读取');
      if (reportGlobalError) errorMessage = careErrorMessage;
      careStatus = error is FeatureNotConfiguredException ? '服务暂不可用' : '加载失败';
      if (kDebugMode) {
        debugPrint(
          'Care members refresh failed: status=${error.statusCode ?? 'none'}, '
          'code=${error.code ?? 'none'}',
        );
      }
    }
    if (_isCurrentSessionGeneration(generation)) notifyListeners();
  }

  Future<void> refreshCareInvitations() {
    final active = _careInvitationRefresh;
    if (active != null) return active;
    final operation = _refreshCareInvitationsNow();
    _careInvitationRefresh = operation;
    return operation.whenComplete(() {
      if (identical(_careInvitationRefresh, operation)) {
        _careInvitationRefresh = null;
      }
    });
  }

  Future<void> _refreshCareInvitationsNow() async {
    final generation = _sessionGeneration;
    if (session == null) {
      careInvitations = const [];
      careInvitationStatus = '请先登录';
      notifyListeners();
      return;
    }
    final previousPendingIds = pendingCareInvitations
        .map(_careInvitationId)
        .where((id) => id != null)
        .cast<String>()
        .toSet();
    final careApi = _api is SaydianCareApi ? _api as SaydianCareApi : null;
    if (careApi == null) {
      careInvitationStatus = '服务暂不可用';
      notifyListeners();
      return;
    }
    try {
      final fetched = await careApi.getCareInvitations();
      if (!_isCurrentSessionGeneration(generation)) return;
      careInvitations = fetched;
      careInvitationStatus = pendingCareInvitations.isEmpty ? '暂无待处理' : '已加载';
      await _reconcileCareInvitationEvents(
        pendingCareInvitations
            .map(_careInvitationId)
            .whereType<String>()
            .toSet(),
        previouslyPendingIds: previousPendingIds,
        processedIds: careInvitations
            .where((invitation) {
              final status =
                  '${invitation['examine_status'] ?? invitation['examineStatus'] ?? ''}'
                      .trim();
              return status == '1' || status == '2';
            })
            .map(_careInvitationId)
            .whereType<String>()
            .toSet(),
        expectedGeneration: generation,
      );
      await _ingestNewCareInvitations(
        previousPendingIds,
        expectedGeneration: generation,
      );
      _careInvitationPollBackoffIndex = 0;
    } on ApiException catch (error) {
      if (!_isCurrentSessionGeneration(generation)) return;
      careInvitationStatus = _apiErrorMessage(error, fallback: '关爱邀请暂时无法读取');
      _careInvitationPollBackoffIndex = (_careInvitationPollBackoffIndex + 1)
          .clamp(0, 3);
    }
    if (_isCurrentSessionGeneration(generation)) notifyListeners();
  }

  Future<bool> respondCareInvitation({
    required int id,
    required bool accepted,
  }) => _guard(() async {
    final careApi = _api is SaydianCareApi ? _api as SaydianCareApi : null;
    if (careApi == null) {
      throw const FeatureNotConfiguredException('远程关爱暂时无法使用，请稍后再试');
    }
    await careApi.respondCareInvitation(id: id, accepted: accepted);
    await markNotificationEventRead('care-invitation-$id');
    await refreshCareInvitations();
    await refreshCare();
  });

  int get careShareSessionGeneration => _sessionGeneration;

  bool isCareShareSessionCurrent(int generation) =>
      _isCurrentSessionGeneration(generation) &&
      !_accountTransitioning &&
      session != null;

  Future<Set<String>> loadCareShareSettings({
    required int memberId,
    int type = 0,
  }) async {
    final generation = _sessionGeneration;
    if (!isCareShareSessionCurrent(generation)) {
      throw const ApiException('账号已变化，请重新查看', code: 'STALE_CARE_SESSION');
    }
    final careApi = _api is SaydianCareApi ? _api as SaydianCareApi : null;
    if (careApi == null) {
      throw const FeatureNotConfiguredException('共享设置暂时无法使用，请稍后再试');
    }
    try {
      final values = await careApi.getCareShareSettings(
        type: type,
        memberId: memberId,
      );
      if (!isCareShareSessionCurrent(generation)) {
        throw const ApiException('账号已变化，请重新查看', code: 'STALE_CARE_SESSION');
      }
      return values;
    } catch (_) {
      if (!isCareShareSessionCurrent(generation)) {
        throw const ApiException('账号已变化，请重新查看', code: 'STALE_CARE_SESSION');
      }
      rethrow;
    }
  }

  Future<bool> saveCareShareSettings({
    required int memberId,
    required Set<String> settings,
    int type = 0,
  }) async {
    final generation = _sessionGeneration;
    if (!isCareShareSessionCurrent(generation) ||
        _careShareSaveGeneration == generation) {
      return false;
    }
    final submitted = Set<String>.unmodifiable(settings);
    _careShareSaveGeneration = generation;
    isBusy = true;
    errorMessage = null;
    notifyListeners();
    try {
      final careApi = _api is SaydianCareApi ? _api as SaydianCareApi : null;
      if (careApi == null) {
        throw const FeatureNotConfiguredException('共享设置暂时无法使用，请稍后再试');
      }
      await careApi.saveCareShareSettings(
        type: type,
        memberId: memberId,
        settings: submitted,
      );
      return isCareShareSessionCurrent(generation);
    } catch (error) {
      if (isCareShareSessionCurrent(generation)) {
        errorMessage = error is ApiException
            ? _apiErrorMessage(error, fallback: '保存未确认，请重新读取后重试')
            : '保存未确认，请重新读取后重试';
      }
      return false;
    } finally {
      if (isCareShareSessionCurrent(generation) &&
          _careShareSaveGeneration == generation) {
        _careShareSaveGeneration = null;
        isBusy = false;
        notifyListeners();
      }
    }
  }

  Future<bool> addCare(String mobile) => _guard(() async {
    final normalized = mobile.trim();
    final ownMobile = '${memberProfile['mobile'] ?? ''}'.trim();
    if (ownMobile.isNotEmpty && normalized == ownMobile) {
      throw const ApiException('不能添加当前登录账号作为关爱成员');
    }
    await _api.addCare(normalized);
    careMembers = _careMembersWithoutCurrentAccount(
      await _api.getCareMembers(),
    );
  });

  List<Map<String, Object?>> _careMembersWithoutCurrentAccount(
    Iterable<Map<String, Object?>> members,
  ) {
    final ownMemberId = session?.memberId.trim() ?? '';
    return members
        .where((item) {
          final nested = item['member'];
          final memberId = nested is Map ? '${nested['id'] ?? ''}'.trim() : '';
          return ownMemberId.isEmpty || memberId != ownMemberId;
        })
        .toList(growable: false);
  }

  Future<void> refreshMemberProfile() async {
    final generation = _sessionGeneration;
    if (session == null) {
      memberProfile = const {};
      memberProfileReadError = null;
      notifyListeners();
      return;
    }
    try {
      final profile = await _api.getMemberProfile();
      if (!_isCurrentSessionGeneration(generation)) return;
      memberProfile = profile;
      memberProfileReadError = null;
    } on ApiException catch (error) {
      if (!_isCurrentSessionGeneration(generation)) return;
      memberProfileReadError = _apiErrorMessage(error, fallback: '个人资料暂时无法读取');
    }
    if (_isCurrentSessionGeneration(generation)) notifyListeners();
  }

  Future<bool> saveMemberProfile({
    required String nickname,
    required int gender,
    required String birthday,
    required double height,
    required double weight,
    String? avatarFilePath,
  }) => _guard(() async {
    if (session == null) throw const ApiException('请先登录后编辑个人资料');
    final generation = _sessionGeneration;
    var headPortrait = memberProfile['head_portrait']?.toString();
    final normalizedAvatarPath = avatarFilePath?.trim() ?? '';
    if (normalizedAvatarPath.isNotEmpty) {
      if (_api is! SaydianFileApi) {
        throw const FeatureNotConfiguredException('头像上传暂时无法使用，请稍后再试');
      }
      headPortrait = await (_api as SaydianFileApi).uploadImage(
        normalizedAvatarPath,
      );
      if (!_isCurrentSessionGeneration(generation)) {
        throw const ApiException('账号已变更，请重新进入个人资料');
      }
    }
    await _api.saveMemberProfile(
      nickname: nickname,
      gender: gender,
      birthday: birthday,
      height: height,
      weight: weight,
      headPortrait: headPortrait,
    );
    if (!_isCurrentSessionGeneration(generation)) {
      throw const ApiException('账号已变更，请重新进入个人资料');
    }
    if (normalizedAvatarPath.isNotEmpty && isGlobalEdition) {
      final profile = await _api.getMemberProfile();
      if (!_isCurrentSessionGeneration(generation)) {
        throw const ApiException('账号已变更，请重新进入个人资料');
      }
      if ('${profile['head_portrait'] ?? ''}'.trim() != headPortrait) {
        throw const ApiException('头像保存后读取不一致，请稍后重试');
      }
      memberProfile = profile;
      return;
    }
    await refreshMemberProfile();
  });

  Future<bool> saveMemberAvatar(String filePath) => _guard(() async {
    if (session == null) throw const ApiException('请先登录后编辑个人资料');
    if (_api is! SaydianFileApi || _api is! SaydianAvatarProfileApi) {
      throw const FeatureNotConfiguredException('头像上传暂时无法使用，请稍后再试');
    }
    final generation = _sessionGeneration;
    final url = await (_api as SaydianFileApi).uploadImage(filePath);
    if (!_isCurrentSessionGeneration(generation)) {
      throw const ApiException('账号已变更，请重新进入个人资料');
    }
    await (_api as SaydianAvatarProfileApi).saveAvatarUrl(url);
    if (!_isCurrentSessionGeneration(generation)) {
      throw const ApiException('账号已变更，请重新进入个人资料');
    }
    final profile = await _api.getMemberProfile();
    if (!_isCurrentSessionGeneration(generation)) {
      throw const ApiException('账号已变更，请重新进入个人资料');
    }
    if ('${profile['head_portrait'] ?? ''}'.trim() != url) {
      throw const ApiException('头像保存后读取不一致，请稍后重试');
    }
    memberProfile = profile;
  });

  Future<String?> uploadProfileImage(String filePath) async {
    if (session == null) {
      errorMessage = '请先登录后上传头像';
      notifyListeners();
      return null;
    }
    final uploadApi = _api is SaydianProfileUploadApi
        ? _api as SaydianProfileUploadApi
        : null;
    if (uploadApi == null) {
      errorMessage = '头像暂时无法上传，请稍后重试';
      notifyListeners();
      return null;
    }
    try {
      errorMessage = null;
      final url = await uploadApi.uploadProfileImage(filePath);
      return url;
    } on ApiException catch (error) {
      errorMessage = _apiErrorMessage(error, fallback: '头像上传失败，请稍后重试');
      notifyListeners();
      return null;
    }
  }

  Future<void> refreshActivityGoals({bool reportGlobalError = true}) async {
    final generation = _sessionGeneration;
    if (session == null) return;
    try {
      final goals = await _api.getActivityGoals();
      if (!_isCurrentSessionGeneration(generation)) return;
      stepGoal = num.tryParse('${goals['steps'] ?? ''}')?.toInt() ?? stepGoal;
      distanceGoal =
          num.tryParse('${goals['juli'] ?? ''}')?.toDouble() ?? distanceGoal;
      calorieGoal =
          num.tryParse('${goals['reliang'] ?? ''}')?.toInt() ?? calorieGoal;
    } on ApiException catch (error) {
      if (!_isCurrentSessionGeneration(generation)) return;
      if (reportGlobalError) {
        errorMessage = _apiErrorMessage(error, fallback: '目标暂时无法读取');
      }
    }
    if (_isCurrentSessionGeneration(generation)) notifyListeners();
  }

  Future<bool> saveActivityGoals({
    required int steps,
    required double distance,
    required int calories,
  }) => _guard(() async {
    if (session == null) throw const ApiException('请先登录后保存目标');
    await _api.saveActivityGoals(
      steps: steps,
      distance: distance,
      calories: calories,
    );
    stepGoal = steps;
    distanceGoal = distance;
    calorieGoal = calories;
  });

  Future<void> refreshAiArticles() async {
    if (moduleVisibility != null && !healthLibraryVisible) {
      aiArticles = const [];
      return;
    }
    aiStatus = '正在加载';
    notifyListeners();
    try {
      aiArticles = await _moduleRead(
        SayRingModule.healthLibrary,
        () => _api.getArticles(),
      );
      aiStatus = aiArticles.isEmpty ? '暂无百科内容' : '已加载';
    } on ApiException catch (error) {
      aiStatus = _apiErrorMessage(error, fallback: '百科暂时无法加载');
    }
    notifyListeners();
  }

  Future<List<Map<String, Object?>>> loadArticleCategories({
    int parentId = 3,
  }) async {
    articleCategoryLoadError = null;
    final api = _api;
    final articleApi = api is SaydianArticleApi
        ? api as SaydianArticleApi
        : null;
    if (articleApi == null) {
      articleCategoryLoadError = '健康百科分类暂时无法加载';
      errorMessage = articleCategoryLoadError;
      notifyListeners();
      return const [];
    }
    try {
      return await articleApi.getArticleCategories(parentId: parentId);
    } on ApiException catch (error) {
      articleCategoryLoadError = _apiErrorMessage(
        error,
        fallback: '健康百科分类暂时无法加载',
      );
      errorMessage = articleCategoryLoadError;
      notifyListeners();
      return const [];
    }
  }

  Future<List<Map<String, Object?>>> loadArticlesByCategory({
    int? categoryId,
    int page = 1,
  }) async {
    articleListLoadError = null;
    final api = _api;
    final articleApi = api is SaydianArticleApi
        ? api as SaydianArticleApi
        : null;
    if (articleApi == null) {
      articleListLoadError = '健康百科文章暂时无法加载';
      errorMessage = articleListLoadError;
      notifyListeners();
      return const [];
    }
    try {
      return await articleApi.getArticlesByCategory(
        categoryId: categoryId,
        page: page,
      );
    } on ApiException catch (error) {
      articleListLoadError = _apiErrorMessage(error, fallback: '健康百科文章暂时无法加载');
      errorMessage = articleListLoadError;
      notifyListeners();
      return const [];
    }
  }

  Future<Map<String, Object?>> loadArticle(int id) async {
    articleDetailLoadError = null;
    try {
      return await _api.getArticle(id);
    } on ApiException catch (error) {
      articleDetailLoadError = _apiErrorMessage(error, fallback: '文章暂时无法加载');
      errorMessage = articleDetailLoadError;
      notifyListeners();
      return const {};
    }
  }

  Future<Map<String, Object?>> loadSingleArticle(int id) async {
    articleDetailLoadError = null;
    try {
      return await _api.getSingleArticle(id);
    } on ApiException catch (error) {
      articleDetailLoadError = _apiErrorMessage(error, fallback: '内容暂时无法加载');
      errorMessage = articleDetailLoadError;
      notifyListeners();
      return const {};
    }
  }

  Future<bool> shouldExplainNotificationPermission() async {
    if (!notificationServiceConfigured ||
        session == null ||
        !_privacyConsentGranted) {
      return false;
    }
    return _notificationService.shouldExplainPermission();
  }

  Future<void> markNotificationPermissionExplanationShown() =>
      _notificationService.markPermissionExplanationShown();

  Future<void> requestNotificationPermission() async {
    if (session == null) return;
    if (!_privacyConsentGranted) {
      errorMessage = '请先阅读并同意用户协议与隐私政策';
      if (!_disposed) notifyListeners();
      return;
    }
    await _notificationService.activateAfterPrivacyConsent();
    await _notificationService.requestPermission();
    notificationPermissionEnabled = await _notificationService
        .isPermissionEnabled();
    if (notificationPermissionEnabled) {
      unawaited(_registerPushDevice(resetBackoff: true));
    }
    if (!_disposed) notifyListeners();
  }

  Future<void> openNotificationSettings() =>
      _notificationService.openSettings();

  void setAppForeground(bool foreground) {
    _appIsForeground = foreground;
    _readOnlyHealthFeatureService?.setForeground(foreground);
    _u19HealthFeatureService?.setForeground(foreground);
    _moduleVisibilityService?.setForeground(foreground);
    _scheduleDeviceDetailsPoll();
    if (!foreground) {
      _cancelWearableRecoveryRetry();
      _careInvitationPollTimer?.cancel();
      dismissCareInvitationAlert();
      return;
    }
    _scheduleCareInvitationPoll(const Duration(seconds: 30));
    _flushDeviceDetailsRefresh();
    prepareSyncDiagnostics();
    syncDiagnostics.flushPending();
  }

  Future<void> _refreshPushPermission() async {
    final generation = _sessionGeneration;
    var enabled = false;
    if (session != null && _privacyConsentGranted) {
      try {
        await _notificationService.activateAfterPrivacyConsent();
        enabled = await _notificationService.isPermissionEnabled();
      } catch (_) {
        // Optional push must not block local data or wearable recovery.
      }
    }
    if (_isCurrentSessionGeneration(generation)) {
      notificationPermissionEnabled = enabled;
    }
  }

  Future<void> _resumeWearable(int generation) async {
    if (!_appIsForeground || !_isCurrentSessionGeneration(generation)) return;
    await restoreWearableConnection();
    if (!_appIsForeground || !_isCurrentSessionGeneration(generation)) return;
    if (!_flushCoolWearCapabilityHistoryRetry()) {
      await refreshConnectedDeviceDetails(quiet: true);
    }
  }

  Future<void> handleAppResumed() async {
    final cycleGeneration = _sessionGeneration;
    final cycleOwner = cycles.owner;
    if (cycleOwner != null &&
        await cycles.notifications.opened(cycleOwner) &&
        _isCurrentSessionGeneration(cycleGeneration) &&
        cycles.settings.enabled) {
      pendingNotificationRoute = const NotificationRouteIntent(
        target: NotificationRouteTarget.cycleTracking,
        eventId: 'cycle-local',
      );
      if (!_disposed) notifyListeners();
    }
    if (cycles.available) unawaited(cycles.sync().catchError((Object _) {}));
    if (_disposed) return;
    unawaited(refreshHealthReminderPermissions());
    unawaited(_consumeHealthReminderOpen());
    unawaited(refreshAppDisplayConfig());
    unawaited(refreshModuleVisibility());
    unawaited(refreshRingCapabilities());
    _readOnlyHealthFeatureService?.setForeground(true);
    _u19HealthFeatureService?.setForeground(true);
    unawaited(refreshReadOnlyHealthFeatures());
    _appIsForeground = true;
    if (!_accountTransitioning &&
        _wearableAccountRecoveryAllowed &&
        (!supportsLocalOnlyUse || session != null || isLocalMode)) {
      _wearableRecoverySuspended = false;
      await _updateWearableRecoveryContext();
    }
    final operations = <Future<void>>[_resumeWearable(cycleGeneration)];
    await _refreshPushPermission();
    if (session != null) {
      operations.addAll([
        refreshCareInvitations(),
        _refreshRemoteNotificationUnreadCount(),
      ]);
      unawaited(_registerPushDevice(resetBackoff: true));
    }
    await Future.wait(operations);
    _scheduleDeviceDetailsPoll();
    _scheduleCareInvitationPoll(const Duration(seconds: 30));
    if (!_disposed) notifyListeners();
  }

  NotificationRouteIntent? consumePendingNotificationRoute() {
    if (session == null) return null;
    final value = pendingNotificationRoute;
    if (value == null) return null;
    pendingNotificationRoute = null;
    notifyListeners();
    if (!healthAlertsAvailable &&
        value.target == NotificationRouteTarget.healthWarningHistory &&
        !canOpenHealthReminderEvent(value.entityId)) {
      return null;
    }
    return value;
  }

  void dismissCareInvitationAlert() {
    if (activeCareInvitationAlert == null) return;
    activeCareInvitationAlert = null;
    if (!_disposed) notifyListeners();
  }

  Future<void> openCareInvitationAlert() async {
    final event = activeCareInvitationAlert;
    if (session == null || event == null) return;
    final generation = _sessionGeneration;
    await markNotificationEventRead(event.eventId);
    if (!_isCurrentSessionGeneration(generation)) return;
    pendingNotificationRoute = const NotificationRouteService().resolve(event);
    notifyListeners();
  }

  Future<void> markNotificationEventRead(String eventId) async {
    if (!_notificationStorageReady) return;
    final generation = _sessionGeneration;
    final inbox = _notificationInboxService;
    final localDeviceEvent =
        notificationInboxEvents.any(
          (event) =>
              event.eventId == eventId &&
              event.source == NotificationEventSource.device,
        ) ||
        healthReminderEvents.any(
          (event) =>
              isPersonalReadingReminder(event.reminder) &&
              healthWarningEventId(event) == eventId,
        );
    final remoteEventId = notificationInboxEvents
        .where((event) => event.eventId == eventId)
        .map((event) => event.remoteEventId)
        .whereType<String>()
        .firstOrNull;
    await inbox.markRead(eventId);
    if (!_isCurrentSessionGeneration(generation)) return;
    await _refreshNotificationInboxState();
    if (!localDeviceEvent) {
      unawaited(
        _markRemoteNotificationEventReadBestEffort(
          remoteEventId ?? eventId,
          expectedGeneration: generation,
        ),
      );
    }
  }

  Future<void> markAllHealthWarningsRead() async {
    if (!_notificationStorageReady) return;
    final generation = _sessionGeneration;
    final unread = notificationInboxEvents
        .where(
          (event) =>
              event.type == NotificationEventType.healthWarning &&
              _visibleNotificationEvent(event) &&
              !event.isRead,
        )
        .toList(growable: false);
    for (final event in unread) {
      await _notificationInboxService.markRead(event.eventId);
      if (event.source != NotificationEventSource.device) {
        unawaited(
          _markRemoteNotificationEventReadBestEffort(
            event.remoteEventId ?? event.eventId,
            expectedGeneration: generation,
          ),
        );
      }
    }
    await _refreshNotificationInboxState();
  }

  Future<void> _registerPushDevice({bool resetBackoff = false}) {
    final generation = _sessionGeneration;
    if (resetBackoff) _resetPushRegistrationBackoff();
    final active = _pushRegistration;
    if (active != null && _pushRegistrationGeneration == generation) {
      return active;
    }
    final operation = _registerPushDeviceNow(generation);
    _pushRegistration = operation;
    _pushRegistrationGeneration = generation;
    return operation.whenComplete(() {
      if (identical(_pushRegistration, operation)) {
        _pushRegistration = null;
        _pushRegistrationGeneration = null;
      }
    });
  }

  Future<void> _registerPushDeviceNow(int generation) async {
    final notificationApi = _api is SaydianNotificationApi
        ? _api as SaydianNotificationApi
        : null;
    if (session == null ||
        !_privacyConsentGranted ||
        !_notificationService.isActivated) {
      return;
    }
    if (notificationApi == null || !_notificationService.isConfigured) {
      _setPushDeviceRegistrationState(
        PushDeviceRegistrationState.unavailable,
        generation: generation,
        issueCode: notificationApi == null
            ? 'api_not_supported'
            : 'client_not_configured',
        log: true,
      );
      return;
    }
    final platform = switch (defaultTargetPlatform) {
      TargetPlatform.iOS => 'ios',
      TargetPlatform.android => 'android',
      _ => null,
    };
    if (platform == null) {
      _setPushDeviceRegistrationState(
        PushDeviceRegistrationState.unavailable,
        generation: generation,
        issueCode: 'platform_not_supported',
        log: true,
      );
      return;
    }
    try {
      final priorInstallationUnbound = await _retryPendingPushUnregister(
        notificationApi,
        generation,
      );
      if (!_isCurrentSessionGeneration(generation)) return;
      if (!priorInstallationUnbound) {
        // Do not register the same installation/RID to a new account while an
        // older account association may still exist. The server contract does
        // not guarantee that POST atomically replaces every prior owner.
        _schedulePushRegistrationRetry(
          generation,
          issueCode: 'prior_unbind_pending',
        );
        return;
      }
      _setPushDeviceRegistrationState(
        PushDeviceRegistrationState.waitingForRegistrationId,
        generation: generation,
      );
      final registrationId = await _notificationService.registrationId();
      if (!_isCurrentSessionGeneration(generation)) return;
      if (registrationId == null || registrationId.trim().isEmpty) {
        _schedulePushRegistrationRetry(
          generation,
          issueCode: 'registration_id_pending',
        );
        return;
      }
      final package = await PackageInfo.fromPlatform();
      if (!_isCurrentSessionGeneration(generation)) return;
      final installationId = await _notificationService.installationId();
      if (!_isCurrentSessionGeneration(generation)) return;
      _setPushDeviceRegistrationState(
        PushDeviceRegistrationState.registering,
        generation: generation,
      );
      final registered = await notificationApi.registerPushDevice(
        installationId: installationId,
        registrationId: registrationId,
        platform: platform,
        appVersion: package.version,
        buildNumber: int.tryParse(package.buildNumber),
      );
      if (!_isCurrentSessionGeneration(generation)) return;
      if (!registered) {
        _schedulePushRegistrationRetry(
          generation,
          issueCode: 'server_rejected',
        );
        return;
      }
      final pending = await _vault.readPendingPushUnregisterInstallationId();
      if (!_isCurrentSessionGeneration(generation)) return;
      if (pending == installationId) {
        await _vault.clearPendingPushUnregisterInstallationId();
      }
      _resetPushRegistrationBackoff();
      _setPushDeviceRegistrationState(
        PushDeviceRegistrationState.registered,
        generation: generation,
      );
    } on ApiException {
      _schedulePushRegistrationRetry(generation, issueCode: 'api_error');
    } on PlatformException {
      _schedulePushRegistrationRetry(generation, issueCode: 'platform_error');
    } on TimeoutException {
      _schedulePushRegistrationRetry(generation, issueCode: 'timeout');
    } catch (_) {
      _schedulePushRegistrationRetry(generation, issueCode: 'unexpected_error');
    }
  }

  void _resetPushRegistrationBackoff() {
    _pushRegistrationRetryTimer?.cancel();
    _pushRegistrationRetryTimer = null;
    _pushRegistrationRetryAttempt = 0;
    pushDeviceRegistrationRetryDelay = null;
  }

  void _schedulePushRegistrationRetry(
    int generation, {
    required String issueCode,
  }) {
    if (_disposed ||
        !_isCurrentSessionGeneration(generation) ||
        session == null ||
        !_privacyConsentGranted) {
      return;
    }
    if (_pushRegistrationRetryTimer?.isActive ?? false) return;
    if (_pushRegistrationRetryAttempt >= _pushRegistrationRetryDelays.length) {
      _setPushDeviceRegistrationState(
        PushDeviceRegistrationState.failed,
        generation: generation,
        issueCode: issueCode,
        log: true,
      );
      return;
    }
    final configuredDelay =
        _pushRegistrationRetryDelays[_pushRegistrationRetryAttempt];
    final delay = configuredDelay.isNegative ? Duration.zero : configuredDelay;
    _pushRegistrationRetryAttempt++;
    _setPushDeviceRegistrationState(
      PushDeviceRegistrationState.retryScheduled,
      generation: generation,
      issueCode: issueCode,
      retryDelay: delay,
      log: true,
    );
    _pushRegistrationRetryTimer = Timer(delay, () {
      _pushRegistrationRetryTimer = null;
      if (_disposed || !_isCurrentSessionGeneration(generation)) return;
      unawaited(_registerPushDevice());
    });
  }

  void _setPushDeviceRegistrationState(
    PushDeviceRegistrationState state, {
    int? generation,
    String? issueCode,
    Duration? retryDelay,
    bool log = false,
  }) {
    if (generation != null && !_isCurrentSessionGeneration(generation)) return;
    pushDeviceRegistrationState = state;
    pushDeviceRegistrationIssueCode = issueCode;
    pushDeviceRegistrationRetryDelay = retryDelay;
    if (log) {
      debugPrint(
        '[push-device] state=${state.name} '
        'issue=${issueCode ?? 'none'} '
        'attempt=$_pushRegistrationRetryAttempt '
        'retry_ms=${retryDelay?.inMilliseconds ?? 0}',
      );
    }
    if (!_disposed) notifyListeners();
  }

  Future<void> _unregisterPushDevice() async {
    final notificationApi = _api is SaydianNotificationApi
        ? _api as SaydianNotificationApi
        : null;
    if (!_notificationService.isConfigured) {
      _setPushDeviceRegistrationState(PushDeviceRegistrationState.unregistered);
      return;
    }
    if (notificationApi == null) {
      try {
        final installationId = await _notificationService.installationId();
        await _vault.writePendingPushUnregisterInstallationId(installationId);
      } catch (_) {
        // The state below remains observable without exposing identifiers.
      }
      _setPushDeviceRegistrationState(
        PushDeviceRegistrationState.unregisterRetryPending,
        issueCode: 'api_not_supported',
        log: true,
      );
      return;
    }
    try {
      final installationId = await _notificationService.installationId();
      await _vault.writePendingPushUnregisterInstallationId(installationId);
      _setPushDeviceRegistrationState(
        PushDeviceRegistrationState.unregistering,
      );
      final removed = await notificationApi.unregisterPushDevice(
        installationId: installationId,
      );
      if (removed) {
        await _vault.clearPendingPushUnregisterInstallationId();
        _setPushDeviceRegistrationState(
          PushDeviceRegistrationState.unregistered,
        );
      } else {
        _setPushDeviceRegistrationState(
          PushDeviceRegistrationState.unregisterRetryPending,
          issueCode: 'server_rejected',
          log: true,
        );
      }
    } on ApiException {
      _setPushDeviceRegistrationState(
        PushDeviceRegistrationState.unregisterRetryPending,
        issueCode: 'api_error',
        log: true,
      );
    } on PlatformException {
      _setPushDeviceRegistrationState(
        PushDeviceRegistrationState.unregisterRetryPending,
        issueCode: 'platform_error',
        log: true,
      );
    } catch (_) {
      _setPushDeviceRegistrationState(
        PushDeviceRegistrationState.unregisterRetryPending,
        issueCode: 'unexpected_error',
        log: true,
      );
    }
  }

  Future<bool> _retryPendingPushUnregister(
    SaydianNotificationApi notificationApi,
    int generation,
  ) async {
    final installationId = await _vault
        .readPendingPushUnregisterInstallationId();
    if (!_isCurrentSessionGeneration(generation)) return false;
    if (installationId == null) return true;
    try {
      final removed = await notificationApi.unregisterPushDevice(
        installationId: installationId,
      );
      if (!_isCurrentSessionGeneration(generation)) return false;
      if (removed &&
          await _vault.readPendingPushUnregisterInstallationId() ==
              installationId &&
          _isCurrentSessionGeneration(generation)) {
        await _vault.clearPendingPushUnregisterInstallationId();
        return true;
      }
      _setPushDeviceRegistrationState(
        PushDeviceRegistrationState.unregisterRetryPending,
        generation: generation,
        issueCode: 'server_rejected',
        log: true,
      );
    } on ApiException {
      _setPushDeviceRegistrationState(
        PushDeviceRegistrationState.unregisterRetryPending,
        generation: generation,
        issueCode: 'api_error',
        log: true,
      );
    } catch (_) {
      _setPushDeviceRegistrationState(
        PushDeviceRegistrationState.unregisterRetryPending,
        generation: generation,
        issueCode: 'unexpected_error',
        log: true,
      );
    }
    return false;
  }

  Future<void> _markRemoteNotificationEventReadBestEffort(
    String eventId, {
    int? expectedGeneration,
  }) async {
    final generation = expectedGeneration ?? _sessionGeneration;
    final notificationApi = _api is SaydianNotificationApi
        ? _api as SaydianNotificationApi
        : null;
    if (session == null ||
        notificationApi == null ||
        !_isCurrentSessionGeneration(generation)) {
      return;
    }
    try {
      final marked = await notificationApi.markNotificationEventRead(
        eventId: eventId,
      );
      if (marked && _isCurrentSessionGeneration(generation)) {
        if (isRingShareNotice(eventId)) {
          notifications = [
            for (final item in notifications)
              if (item['event_id'] == eventId)
                {...item, 'is_read': true}
              else
                item,
          ];
        }
        await _refreshRemoteNotificationUnreadCount();
      }
    } on ApiException {
      // The optional stable event-id endpoint may not be deployed yet.
    } catch (_) {
      // Local read state and navigation must not be blocked by the server.
    }
  }

  Future<void> _refreshRemoteNotificationUnreadCount({
    bool refreshShareHistory = true,
  }) async {
    final generation = _sessionGeneration;
    final repository = _notificationInboxRepository;
    final notificationApi = _api is SaydianNotificationApi
        ? _api as SaydianNotificationApi
        : null;
    if (session == null || notificationApi == null) {
      remoteNotificationUnreadCount = null;
      await _refreshNotificationInboxState();
      return;
    }
    try {
      final unreadCount = await notificationApi.getNotificationUnreadCount();
      if (!_isCurrentSessionGeneration(generation) ||
          !identical(repository, _notificationInboxRepository)) {
        return;
      }
      final changed = unreadCount != remoteNotificationUnreadCount;
      remoteNotificationUnreadCount = unreadCount;
      if (refreshShareHistory &&
          unreadCount != null &&
          (changed || (unreadCount > 0 && !notificationPermissionEnabled)) &&
          _appIsForeground &&
          ringSharingEnabled) {
        await refreshNotificationHistory();
        if (!_isCurrentSessionGeneration(generation) ||
            !identical(repository, _notificationInboxRepository)) {
          return;
        }
      }
      if (remoteNotificationUnreadCount == 0 && _notificationStorageReady) {
        final readAt = DateTime.now().toUtc();
        for (final event in await repository.list()) {
          if (!_isCurrentSessionGeneration(generation) ||
              !identical(repository, _notificationInboxRepository)) {
            return;
          }
          // The legacy unread endpoint does not include care invitations.
          // Only an explicit read or the invitation's real status may clear
          // those events; an aggregate zero is not an acknowledgement.
          if (event.source != NotificationEventSource.device &&
              event.type != NotificationEventType.careInvitation &&
              (healthAlertsAvailable ||
                  event.type != NotificationEventType.healthWarning) &&
              !event.isRead) {
            await repository.markRead(eventId: event.eventId, readAt: readAt);
          }
        }
      }
    } on ApiException {
      if (!_isCurrentSessionGeneration(generation)) return;
      remoteNotificationUnreadCount = null;
    }
    if (!_isCurrentSessionGeneration(generation)) return;
    await _refreshNotificationInboxState();
  }

  bool _isPersonalReadingNotification(NotificationEvent event) =>
      event.type == NotificationEventType.healthWarning &&
      event.source == NotificationEventSource.device &&
      healthReminderEvents.any(
        (reading) =>
            isPersonalReadingReminder(reading.reminder) &&
            reading.id == event.entityId &&
            healthWarningEventId(reading) == event.eventId,
      );

  bool _visibleNotificationEvent(NotificationEvent event) =>
      healthAlertsAvailable ||
      event.type != NotificationEventType.healthWarning ||
      _isPersonalReadingNotification(event);

  Future<void> _refreshNotificationInboxState() async {
    final generation = _sessionGeneration;
    if (!_notificationStorageReady) {
      notificationInboxEvents = const [];
      notificationUnreadCount = healthAlertsAvailable
          ? remoteNotificationUnreadCount ?? 0
          : 0;
      return;
    }
    final repository = _notificationInboxRepository;
    final events = await repository.list();
    if (!_isCurrentSessionGeneration(generation) ||
        !identical(repository, _notificationInboxRepository)) {
      return;
    }
    notificationInboxEvents = events.where(_visibleNotificationEvent).toList();
    final activeCareEventId = activeCareInvitationAlert?.eventId;
    if (activeCareEventId != null &&
        !events.any(
          (event) => event.eventId == activeCareEventId && !event.isRead,
        )) {
      activeCareInvitationAlert = null;
    }
    final localDeviceHealthUnread = notificationInboxEvents
        .where(
          (event) =>
              event.type == NotificationEventType.healthWarning &&
              event.source == NotificationEventSource.device &&
              !event.isRead,
        )
        .length;
    final localServerMirrorUnread = notificationInboxEvents
        .where(
          (event) =>
              event.source != NotificationEventSource.device && !event.isRead,
        )
        .length;
    final remoteUnread = healthAlertsAvailable
        ? remoteNotificationUnreadCount
        : null;
    // Restricted builds use the known share rows instead of the aggregate
    // count, which also includes cloud health warnings.
    final shareUnread = !healthAlertsAvailable && ringExperience
        ? notifications.where((item) {
            final id = '${item['event_id'] ?? ''}';
            return item['is_read'] == false &&
                isRingShareNotice(id) &&
                !notificationInboxEvents.any((event) => event.eventId == id);
          }).length
        : 0;
    // Aggregate counts have no IDs with which to calculate an exact union.
    // Keep known unread events as a floor, without summing duplicate mirrors.
    final serverUnread =
        remoteUnread == null || remoteUnread < localServerMirrorUnread
        ? localServerMirrorUnread
        : remoteUnread;
    notificationUnreadCount =
        localDeviceHealthUnread + serverUnread + shareUnread;
    unawaited(_notificationService.setBadge(notificationUnreadCount));
    if (!_disposed) notifyListeners();
  }

  Future<NotificationEvent?> _ingestNotificationPayload(
    Map<String, Object?> payload, {
    bool showLocalNotification = false,
    int? expectedGeneration,
  }) {
    final generation = expectedGeneration ?? _sessionGeneration;
    final completer = Completer<NotificationEvent?>();
    _notificationIngestTail = _notificationIngestTail.then((_) async {
      try {
        completer.complete(
          await _ingestNotificationPayloadNow(
            payload,
            showLocalNotification: showLocalNotification,
            expectedGeneration: generation,
          ),
        );
      } catch (error, stackTrace) {
        completer.completeError(error, stackTrace);
      }
    });
    return completer.future;
  }

  Future<NotificationEvent?> _ingestNotificationPayloadNow(
    Map<String, Object?> payload, {
    required bool showLocalNotification,
    required int expectedGeneration,
  }) async {
    final parsed = NotificationEvent.tryParse(payload);
    if (parsed != null && !_visibleNotificationEvent(parsed)) {
      return null;
    }
    if (!_notificationStorageReady ||
        !_isCurrentSessionGeneration(expectedGeneration) ||
        session == null) {
      return null;
    }
    final repository = _notificationInboxRepository;
    final inbox = _notificationInboxService;
    final before = await repository.list();
    if (!_isCurrentSessionGeneration(expectedGeneration) ||
        !identical(repository, _notificationInboxRepository)) {
      return null;
    }
    final event = await inbox.ingest(payload);
    if (!_isCurrentSessionGeneration(expectedGeneration) ||
        !identical(repository, _notificationInboxRepository)) {
      return null;
    }
    if (event == null) return null;
    final isNew = !before.any((item) => item.eventId == event.eventId);
    if (isNew && event.source != NotificationEventSource.device) {
      // A newly delivered server event is newer than the last unread-count
      // snapshot. Fall back to the local mirror until the next successful
      // authoritative refresh, otherwise a cached zero would hide the badge.
      remoteNotificationUnreadCount = null;
    }
    if (isNew &&
        _appIsForeground &&
        !event.isRead &&
        event.type == NotificationEventType.careInvitation) {
      activeCareInvitationAlert = event;
    }
    await _refreshNotificationInboxState();
    if (!_isCurrentSessionGeneration(expectedGeneration)) return null;
    if (isNew && showLocalNotification) {
      final entityId = event.entityId ?? event.eventId;
      switch (event.type) {
        case NotificationEventType.healthWarning:
          await _notificationService.showHealthWarning(
            eventId: event.eventId,
            entityId: entityId,
            createdAt: event.createdAt,
            unreadCount: notificationUnreadCount,
          );
        case NotificationEventType.careInvitation:
          await _notificationService.showCareInvitation(
            eventId: event.eventId,
            entityId: entityId,
            createdAt: event.createdAt,
            unreadCount: notificationUnreadCount,
          );
        case NotificationEventType.system:
          break;
      }
    }
    return event;
  }

  Future<void> _handleNotificationPayload(
    Map<String, Object?> payload, {
    bool opened = false,
  }) async {
    final generation = _sessionGeneration;
    final normalizedPayload = Map<String, Object?>.from(payload);
    if ('${normalizedPayload['event_id'] ?? ''}'.trim().isEmpty) return;
    final parsed = NotificationEvent.tryParse(normalizedPayload);
    if (!healthAlertsAvailable &&
        parsed?.type == NotificationEventType.healthWarning) {
      return;
    }
    if (kDebugMode) {
      debugPrint(
        '[push-route] opened=$opened parsed=${parsed != null} '
        'authenticated=${session != null}',
      );
    }
    if (parsed != null &&
        parsed.type == NotificationEventType.careInvitation &&
        parsed.entityId != null) {
      normalizedPayload['remote_event_id'] = parsed.eventId;
      normalizedPayload['event_id'] = 'care-invitation-${parsed.entityId}';
    }
    if (session == null) {
      if (opened && parsed != null) {
        pendingNotificationRoute = _notificationRouteService.resolve(parsed);
        if (!_disposed) notifyListeners();
      }
      return;
    }
    final deliveryKind = '${normalizedPayload['_delivery_kind'] ?? ''}'
        .trim()
        .toLowerCase();
    final systemAlreadyPresented =
        switch (normalizedPayload['_system_already_presented']) {
          true => true,
          final num value => value.toInt() == 1,
          final String value =>
            value.trim().toLowerCase() == 'true' || value == '1',
          _ => false,
        };
    final event = await _ingestNotificationPayload(
      normalizedPayload,
      showLocalNotification:
          !opened && deliveryKind == 'data' && !systemAlreadyPresented,
      expectedGeneration: generation,
    );
    if (event == null || !_isCurrentSessionGeneration(generation)) return;
    if (opened) {
      await _notificationInboxService.markRead(event.eventId);
      if (!_isCurrentSessionGeneration(generation)) return;
      pendingNotificationRoute = _notificationRouteService.resolve(event);
      await _refreshNotificationInboxState();
      unawaited(
        _markRemoteNotificationEventReadBestEffort(
          parsed?.eventId ?? event.eventId,
          expectedGeneration: generation,
        ),
      );
      if (!_disposed) notifyListeners();
    }
    if (event.type == NotificationEventType.careInvitation) {
      unawaited(refreshCareInvitations());
    }
  }

  Future<void> _ingestNewCareInvitations(
    Set<String> previousIds, {
    required int expectedGeneration,
  }) async {
    if (!_isCurrentSessionGeneration(expectedGeneration)) return;
    for (final invitation in pendingCareInvitations) {
      if (!_isCurrentSessionGeneration(expectedGeneration)) return;
      final id = _careInvitationId(invitation);
      if (id == null || previousIds.contains(id)) continue;
      await _ingestNotificationPayload(
        <String, Object?>{
          'schema_version': NotificationEvent.schemaVersion,
          'event_id': 'care-invitation-$id',
          'event_type': NotificationEventType.careInvitation.wireName,
          'entity_id': id,
          'source': NotificationEventSource.polling.wireName,
          'created_at': DateTime.now().toUtc().toIso8601String(),
        },
        showLocalNotification: true,
        expectedGeneration: expectedGeneration,
      );
    }
  }

  Future<void> _reconcileCareInvitationEvents(
    Set<String> pendingIds, {
    required Set<String> previouslyPendingIds,
    required Set<String> processedIds,
    required int expectedGeneration,
  }) async {
    if (!_notificationStorageReady ||
        !_isCurrentSessionGeneration(expectedGeneration)) {
      return;
    }
    final repository = _notificationInboxRepository;
    final readAt = DateTime.now().toUtc();
    var changed = false;
    for (final event in await repository.list()) {
      if (!_isCurrentSessionGeneration(expectedGeneration) ||
          !identical(repository, _notificationInboxRepository)) {
        return;
      }
      if (event.type != NotificationEventType.careInvitation ||
          event.isRead ||
          event.entityId == null ||
          (!previouslyPendingIds.contains(event.entityId) &&
              !processedIds.contains(event.entityId)) ||
          (event.entityId != null && pendingIds.contains(event.entityId))) {
        continue;
      }
      await repository.markRead(eventId: event.eventId, readAt: readAt);
      changed = true;
    }
    if (changed) await _refreshNotificationInboxState();
  }

  void _scheduleCareInvitationPoll([Duration? delay]) {
    _careInvitationPollTimer?.cancel();
    if (_disposed || !_appIsForeground || session == null) return;
    const delays = <Duration>[
      Duration(seconds: 30),
      Duration(seconds: 60),
      Duration(seconds: 120),
      Duration(seconds: 300),
    ];
    final nextDelay = delay ?? delays[_careInvitationPollBackoffIndex];
    _careInvitationPollTimer = Timer(nextDelay, () async {
      if (_disposed || !_appIsForeground || session == null) return;
      try {
        await refreshCareInvitations();
        await _refreshRemoteNotificationUnreadCount();
      } finally {
        _scheduleCareInvitationPoll();
      }
    });
  }

  Future<void> refreshNotifications() async {
    await refreshNotificationHistory();
    await _refreshRemoteNotificationUnreadCount(refreshShareHistory: false);
    await _refreshNotificationInboxState();
  }

  Future<void> refreshNotificationHistory({bool allPages = false}) async {
    final generation = _sessionGeneration;
    await Future<void>.delayed(Duration.zero);
    if (session == null) {
      notifications = const [];
      notificationStatus = '请先登录';
      notifyListeners();
      return;
    }
    notificationStatus = '正在加载';
    notifyListeners();
    try {
      if (!allPages) {
        final fetched = await _api.getNotifications();
        if (!_isCurrentSessionGeneration(generation)) return;
        notifications = fetched;
      } else {
        final merged = <Map<String, Object?>>[];
        final seen = <String>{};
        for (var page = 1; page <= 100; page++) {
          final values = await _api.getNotifications(page: page);
          if (!_isCurrentSessionGeneration(generation)) return;
          if (values.isEmpty) break;
          var added = 0;
          for (final value in values) {
            final identity = [
              value['id'],
              value['type'],
              value['title'],
              value['created_at'],
              value['content'],
            ].join('|');
            if (seen.add(identity)) {
              merged.add(value);
              added++;
            }
          }
          if (added == 0) break;
        }
        if (!_isCurrentSessionGeneration(generation)) return;
        notifications = merged;
      }
      notificationStatus = notifications.isEmpty ? '暂无消息' : '已加载';
    } on ApiException catch (error) {
      if (!_isCurrentSessionGeneration(generation)) return;
      notificationStatus = _apiErrorMessage(error, fallback: '消息暂时无法加载');
    }
    if (_isCurrentSessionGeneration(generation)) notifyListeners();
  }

  Future<Map<String, Object?>> loadNotification(int id) async {
    Map<String, Object?> value;
    try {
      value = await _api.getNotification(id);
    } on ApiException catch (error) {
      errorMessage = _apiErrorMessage(error, fallback: '消息暂时无法加载');
      notifyListeners();
      return const {};
    }
    final notificationApi = _api is SaydianNotificationApi
        ? _api as SaydianNotificationApi
        : null;
    if (notificationApi != null && id > 0) {
      try {
        await notificationApi.markNotificationRead(id: id);
        await _refreshRemoteNotificationUnreadCount();
      } on ApiException {
        // The detail remains usable if the optional read endpoint is absent.
      }
    }
    return value;
  }

  Future<Map<String, Object?>> loadCareMemberPreview(
    int id, {
    DateTime? day,
    int? memberId,
  }) async {
    final generation = _sessionGeneration;
    if (_accountTransitioning) return const {};
    try {
      final value = await _api.getCareMemberPreview(
        id: id,
        day: formatCareCalendarDay(day),
        memberId: memberId,
      );
      if (!_isCurrentSessionGeneration(generation) || _accountTransitioning) {
        return const {};
      }
      return value;
    } on ApiException catch (error) {
      if (!_isCurrentSessionGeneration(generation) ||
          _accountTransitioning ||
          error.code == 'STALE_CARE_SESSION') {
        return const {};
      }
      final message = _apiErrorMessage(error, fallback: '对方数据暂时无法读取');
      errorMessage = message;
      notifyListeners();
      return <String, Object?>{'loadError': message};
    }
  }

  Future<void> refreshAiMessages({required int app}) async {
    if (hideAiContent) return;
    final displayGeneration = _aiDisplayGeneration;
    final generation = _sessionGeneration;
    final owner = session;
    await Future<void>.delayed(Duration.zero);
    if (!_isCurrentSessionGeneration(generation) ||
        _accountTransitioning ||
        hideAiContent) {
      return;
    }
    if (session == null) {
      aiMessages = const [];
      errorMessage = '请先登录后提问';
      notifyListeners();
      return;
    }
    errorMessage = null;
    try {
      final messages = await _api.getAiMessages(app: app);
      if (!_isCurrentAccountRequest(generation, owner) ||
          hideAiContent ||
          displayGeneration != _aiDisplayGeneration) {
        return;
      }
      if (messages.isNotEmpty) {
        final sessionId = '${messages.first['session_id'] ?? ''}';
        if (sessionId.isNotEmpty) _aiSessionIds[app] = sessionId;
      } else {
        _aiSessionIds.remove(app);
      }
      aiMessages = messages.reversed
          .map(
            (message) => <String, Object?>{
              ...message,
              'my': switch (message['my']) {
                final num value => value.toInt(),
                final String value => int.tryParse(value) ?? 0,
                true => 1,
                _ => 0,
              },
            },
          )
          .toList(growable: false);
    } on ApiException catch (error) {
      if (!_isCurrentAccountRequest(generation, owner) ||
          hideAiContent ||
          displayGeneration != _aiDisplayGeneration) {
        return;
      }
      errorMessage = _apiErrorMessage(error, fallback: '暂时无法开始对话');
    }
    notifyListeners();
  }

  Future<bool> sendAiMessage({
    required int app,
    required String message,
  }) async {
    if (hideAiContent) return false;
    final displayGeneration = _aiDisplayGeneration;
    final normalized = message.trim();
    if (normalized.isEmpty || _accountTransitioning || isBusy) return false;
    final generation = _sessionGeneration;
    final owner = session;
    if (session == null) {
      errorMessage = '请先登录后提问';
      notifyListeners();
      return false;
    }
    aiMessages = [
      ...aiMessages,
      <String, Object?>{'message': normalized, 'my': 1},
    ];
    isBusy = true;
    notifyListeners();
    try {
      final reply = await _api.sendAiMessage(
        app: app,
        message: normalized,
        sessionId: _aiSessionIds[app],
      );
      if (!_isCurrentAccountRequest(generation, owner) ||
          hideAiContent ||
          displayGeneration != _aiDisplayGeneration) {
        return false;
      }
      aiMessages = [...aiMessages, reply];
      final sessionValue = reply['session_id']?.toString();
      if (sessionValue?.isNotEmpty ?? false) _aiSessionIds[app] = sessionValue!;
      return true;
    } on ApiException catch (error) {
      if (!_isCurrentAccountRequest(generation, owner) ||
          hideAiContent ||
          displayGeneration != _aiDisplayGeneration) {
        return false;
      }
      // 错误显示在这条未发送的问题下，不再跨页重复弹窗。
      final reason = aiChatFailureMessage(error);
      aiMessages = [
        ...aiMessages.take(aiMessages.length - 1),
        <String, Object?>{
          ...aiMessages.last,
          'send_failed': true,
          'send_error': reason,
        },
      ];
      return false;
    } finally {
      if (_isCurrentAccountRequest(generation, owner)) {
        isBusy = false;
        notifyListeners();
      }
    }
  }

  bool _isCurrentAccountRequest(int generation, Session? owner) =>
      _isCurrentSessionGeneration(generation) &&
      !_accountTransitioning &&
      owner != null &&
      session != null &&
      _healthOwnerFor(owner) == _healthOwnerFor(session);

  Future<void> loadOrders(int? status) async {
    final generation = _sessionGeneration;
    final owner = session;
    await Future<void>.delayed(Duration.zero);
    if (!_isCurrentSessionGeneration(generation) || _accountTransitioning) {
      return;
    }
    if (session == null) {
      orders = const [];
      orderStatus = '请先登录';
      notifyListeners();
      return;
    }
    orderStatus = '正在加载';
    notifyListeners();
    try {
      final loaded = await _api.getOrders(status: status);
      if (!_isCurrentAccountRequest(generation, owner)) return;
      orders = loaded;
      orderStatus = orders.isEmpty ? '暂无订单' : '已加载';
    } on ApiException catch (error) {
      if (!_isCurrentAccountRequest(generation, owner)) return;
      orderStatus = _apiErrorMessage(error, fallback: '订单暂时无法加载');
    }
    notifyListeners();
  }

  Future<Map<String, Object?>> loadOrderDetail(int id) async {
    try {
      return await _api.getOrderDetail(id);
    } on ApiException catch (error) {
      errorMessage = _apiErrorMessage(error, fallback: '订单详情暂时无法加载');
      notifyListeners();
      return const {};
    }
  }

  Future<void> loadAddresses() async {
    final generation = _sessionGeneration;
    final owner = session;
    final revision = ++_addressReadRevision;
    await Future<void>.delayed(Duration.zero);
    if (!_isCurrentSessionGeneration(generation) ||
        _accountTransitioning ||
        revision != _addressReadRevision) {
      return;
    }
    if (owner == null) {
      addresses = const [];
      addressLoadError = '请先登录后查看收货地址';
    } else {
      // 仅使用本次、当前账号的地址请求结果，别把其它页面的错误显示成地址错误。
      bool active() =>
          revision == _addressReadRevision &&
          _isCurrentAccountRequest(generation, owner);
      try {
        final rows = await _api.getAddresses();
        if (!active()) return;
        addresses = rows;
        addressLoadError = null;
      } on ApiException catch (error) {
        if (!active()) return;
        addressLoadError = _apiErrorMessage(error, fallback: '收货地址暂时无法加载');
      }
    }
    notifyListeners();
  }

  SaydianShopApi get _requiredShopApi {
    final api = _api;
    if (api is SaydianShopApi) return api as SaydianShopApi;
    throw const FeatureNotConfiguredException('商城暂时无法使用，请稍后再试');
  }

  Future<Map<String, Object?>> loadShopHome() => _moduleRead(
    SayRingModule.mall,
    () => _shopMapRequest('商城首页', () => _requiredShopApi.getShopHome()),
  );

  Future<Map<String, Object?>> loadShopProduct(int id) =>
      _shopMapRequest('商品详情', () => _requiredShopApi.getShopProduct(id));

  Future<Map<String, Object?>> previewShopOrder({
    required List<Map<String, int>> items,
  }) => _shopMapRequest(
    '确认订单',
    () => _requiredShopApi.previewShopOrder(items: items),
  );

  Future<Map<String, Object?>> createShopOrder({
    required List<Map<String, int>> items,
    required int addressId,
    required String buyerMessage,
    required num point,
  }) async {
    if (session == null) {
      errorMessage = '请先登录后提交订单';
      notifyListeners();
      return const {};
    }
    isBusy = true;
    errorMessage = null;
    notifyListeners();
    try {
      final order = await _requiredShopApi.createShopOrder(
        items: items,
        addressId: addressId,
        buyerMessage: buyerMessage,
        point: point,
      );
      unawaited(loadOrders(null));
      return order;
    } on ApiException catch (error) {
      errorMessage = _apiErrorMessage(error, fallback: '订单提交失败，请稍后重试');
      return const {};
    } finally {
      isBusy = false;
      notifyListeners();
    }
  }

  Future<AppPaymentResult?> startShopPayment({
    required AppPaymentProvider provider,
    required int orderId,
    required num money,
  }) async {
    if (session == null) {
      errorMessage = '请先登录后支付订单';
      notifyListeners();
      return null;
    }
    isBusy = true;
    errorMessage = null;
    notifyListeners();
    try {
      final response = await _requiredShopApi.createShopPayment(
        provider: provider.name,
        orderId: orderId,
        money: money,
      );
      if (provider == AppPaymentProvider.wechat) {
        final signed = AppPaymentPayloadParser.wechat(response);
        if (signed.isEmpty) throw const ApiException('微信支付信息不完整，请稍后重试');
        await _paymentBridge.startWechat(signed);
        return null;
      }
      final signedOrder = AppPaymentPayloadParser.alipay(response);
      if (signedOrder.isEmpty) {
        throw const ApiException('支付宝支付信息不完整，请稍后重试');
      }
      return await _paymentBridge.startAlipay(signedOrder);
    } on ApiException catch (error) {
      errorMessage = _shopPaymentErrorMessage(error);
      return null;
    } on PlatformException catch (error) {
      errorMessage = userFacingMessage(error.message, fallback: '暂时无法支付，请稍后重试');
      return null;
    } finally {
      isBusy = false;
      notifyListeners();
    }
  }

  String _shopPaymentErrorMessage(ApiException error) {
    final message = error.message.trim();
    final normalized = message.toLowerCase();
    if ((error.statusCode ?? 0) >= 500 ||
        normalized.contains('internal server error')) {
      return '支付服务暂不可用，请稍后重试';
    }
    if (message.contains('授权有误') || message.contains('配置')) {
      return '支付暂不可用，请稍后重试';
    }
    return _apiErrorMessage(error, fallback: '支付暂不可用，请稍后重试');
  }

  Future<AppPaymentResult?> takeWechatPaymentResult() async {
    try {
      return await _paymentBridge.takeWechatResult();
    } on PlatformException {
      return null;
    }
  }

  SaydianHealthReportApi get _requiredHealthReportApi {
    final api = _api;
    if (api is SaydianHealthReportApi) return api as SaydianHealthReportApi;
    throw const FeatureNotConfiguredException('健康档案暂时无法使用，请稍后再试');
  }

  String get _healthReportPlatform =>
      defaultTargetPlatform == TargetPlatform.iOS ? 'ios' : 'android';

  Future<HealthReportDashboard> loadHealthReportDashboard() async {
    _requireAiVisible();
    if (session == null) throw const ApiException('请先登录后查看健康档案');
    final api = _requiredHealthReportApi;
    final profileFuture = api.getHealthProfile();
    final eligibilityFuture = api.getHealthReportEligibility();
    final entitlementFuture = api.getHealthReportEntitlements();
    final offersFuture = healthReportPurchasesAvailable
        ? api.getHealthReportOffers(platform: _healthReportPlatform)
        : Future.value(const <HealthReportOffer>[]);
    final reportsFuture = api.getHealthReports();
    return HealthReportDashboard(
      profile: await profileFuture,
      eligibility: await eligibilityFuture,
      entitlements: await entitlementFuture,
      offers: await offersFuture,
      reports: await reportsFuture,
    );
  }

  Future<void> setHealthAnalysisConsent(bool granted, {String? version}) async {
    if (granted) _requireAiVisible();
    if (session == null) throw const ApiException('请先登录后管理健康分析授权');
    if (isGlobalEdition &&
        granted &&
        (version == null || version.trim().isEmpty)) {
      throw const FeatureNotConfiguredException(
        'Health analysis is not available yet.',
      );
    }
    await _requiredHealthReportApi.setHealthAnalysisConsent(
      granted: granted,
      version: isGlobalEdition
          ? (granted ? version! : '')
          : 'health-ai-analysis-v1',
    );
  }

  Future<HealthReportSummary> createHealthReport() async {
    _requireAiVisible();
    if (session == null) throw const ApiException('请先登录后生成健康报告');
    final api = _requiredHealthReportApi;
    if (!healthReportPurchasesAvailable) {
      final generation = _sessionGeneration;
      final eligibility = await api.getHealthReportEligibility();
      _requireAiVisible();
      if (!_isCurrentSessionGeneration(generation)) {
        throw const ApiException('账号已变更，请重新打开页面');
      }
      if (!eligibility.eligible || eligibility.availableCredits <= 0) {
        throw const ApiException('暂无可用分析次数');
      }
    }
    return api.createHealthReport();
  }

  SayRingSleepReportApi get _sleepReportApi {
    final api = _api;
    if (!sleepAiEnabled || api is! SayRingSleepReportApi) {
      throw const FeatureNotConfiguredException('请登录后使用已开启的睡眠 AI 分析');
    }
    return api as SayRingSleepReportApi;
  }

  Future<T> _sleepReportOperation<T>(
    Future<T> Function(SayRingSleepReportApi api) run,
  ) async {
    final generation = _sessionGeneration;
    final result = await run(_sleepReportApi);
    if (!_isCurrentSessionGeneration(generation) || !sleepAiEnabled) {
      throw const ApiException('账号或睡眠分析设置已变更，请重新打开页面');
    }
    return result;
  }

  Future<Map<String, Object?>> loadSleepReportAvailability() =>
      _sleepReportOperation((api) => api.getSleepReportAvailability());
  Future<HealthReportSummary?> loadSleepReport(HealthRecord record) =>
      _sleepReportOperation(
        (api) => api.getSleepReport(sleepReportInput(record)),
      );
  Future<HealthReportSummary> createSleepReport(HealthRecord record) =>
      _sleepReportOperation(
        (api) => api.createSleepReport(sleepReportInput(record)),
      );
  Future<void> grantSleepAnalysisConsent(String version) =>
      _sleepReportOperation(
        (api) => api.setSleepAnalysisConsent(granted: true, version: version),
      );
  Future<void> withdrawSleepAnalysisConsent() => _sleepReportOperation(
    (api) => api.setSleepAnalysisConsent(granted: false, version: ''),
  );
  Future<HealthReportSummary> retrySleepReport(String reportId) =>
      _sleepReportOperation(
        (api) => _requiredHealthReportApi.retryHealthReport(reportId),
      );
  Future<Map<String, Object?>> loadFullSleepReport(String reportId) =>
      _sleepReportOperation((api) async {
        final payload = await _requiredHealthReportApi.getFullHealthReport(
          reportId,
        );
        if (payload['reportType'] != 'sleep' ||
            payload['aiGenerated'] != true) {
          throw const ApiException('睡眠分析报告尚未完成');
        }
        return payload;
      });

  Future<HealthReportSummary> retryHealthReport(String reportId) async {
    _requireAiVisible();
    if (session == null) throw const ApiException('请先登录后重试健康报告');
    return _requiredHealthReportApi.retryHealthReport(reportId);
  }

  Future<Map<String, Object?>> loadFullHealthReport(String reportId) async {
    _requireAiVisible();
    if (session == null) throw const ApiException('请先登录后查看健康报告');
    return _requiredHealthReportApi.getFullHealthReport(reportId);
  }

  Future<Uint8List> exportHealthReport(String reportId) async {
    _requireAiVisible();
    if (session == null) throw const ApiException('请先登录后导出健康报告');
    return _requiredHealthReportApi.exportHealthReport(reportId);
  }

  Future<HealthPurchaseFlowResult> startHealthPurchase({
    required HealthReportOffer offer,
    required HealthReportSummary report,
    AppPaymentProvider? androidProvider,
  }) async {
    _requireAiVisible();
    if (session == null) throw const ApiException('请先登录后购买健康报告');
    if (!healthReportPurchasesAvailable) {
      throw const FeatureNotConfiguredException('暂不提供报告购买');
    }
    if (!report.needsPayment) {
      throw const ApiException('当前报告不需要购买');
    }
    final platform = _healthReportPlatform;
    final isApple = platform == 'ios';
    if (!isApple && androidProvider == null) {
      throw const ApiException('请选择支付方式');
    }
    final channel = isApple
        ? 'apple_iap'
        : androidProvider == AppPaymentProvider.wechat
        ? 'wechat_app'
        : 'alipay_app';
    final businessType = offer.isMembership
        ? 'health_membership'
        : 'health_report';
    final intent = await _requiredHealthReportApi.createHealthPayment(
      businessType: businessType,
      businessId: offer.isMembership ? '' : report.id,
      offerId: offer.id,
      channel: channel,
      platform: platform,
      idempotencyKey: 'health:${offer.id}:${report.id}:${const Uuid().v4()}',
    );
    _requireAiVisible();
    if (isApple) return _startAppleHealthPurchase(intent);
    return _startAndroidHealthPurchase(intent, androidProvider!);
  }

  Future<HealthPurchaseFlowResult> _startAppleHealthPurchase(
    HealthPaymentIntent intent,
  ) async {
    final productId = '${intent.invoke['productId'] ?? ''}'.trim();
    final accountToken = '${intent.invoke['appAccountToken'] ?? ''}'.trim();
    if (productId.isEmpty || accountToken != intent.id) {
      throw const ApiException('苹果购买信息不完整，请稍后重试');
    }
    final transaction = await _storeKitPurchaseBridge.purchase(
      productId: productId,
      appAccountToken: accountToken,
    );
    switch (transaction.state) {
      case StoreKitPurchaseState.cancelled:
        return HealthPurchaseFlowResult(
          state: HealthPurchaseFlowState.cancelled,
          intent: intent,
          message: '已取消购买',
        );
      case StoreKitPurchaseState.pending:
        return HealthPurchaseFlowResult(
          state: HealthPurchaseFlowState.pendingApproval,
          intent: intent,
          message: '购买正在等待确认，确认后会自动更新',
        );
      case StoreKitPurchaseState.verified:
        if (transaction.appAccountToken != intent.id ||
            transaction.transactionId.isEmpty ||
            transaction.signedTransactionInfo.isEmpty) {
          throw const ApiException('苹果购买结果与当前订单不一致');
        }
        final verified = await _requiredHealthReportApi
            .verifyAppleHealthPayment(
              paymentIntentId: intent.id,
              signedTransactionInfo: transaction.signedTransactionInfo,
            );
        if (verified.status != HealthPaymentStatus.succeeded) {
          return HealthPurchaseFlowResult(
            state: HealthPurchaseFlowState.awaitingConfirmation,
            intent: verified,
            message: '购买结果正在确认，请稍后刷新',
          );
        }
        await _storeKitPurchaseBridge.finish(transaction.transactionId);
        return HealthPurchaseFlowResult(
          state: HealthPurchaseFlowState.succeeded,
          intent: verified,
          message: '购买成功，报告正在生成',
        );
    }
  }

  Future<HealthPurchaseFlowResult> _startAndroidHealthPurchase(
    HealthPaymentIntent intent,
    AppPaymentProvider provider,
  ) async {
    if (provider == AppPaymentProvider.wechat) {
      final signed = AppPaymentPayloadParser.wechat(intent.invoke);
      if (signed.isEmpty) throw const ApiException('微信支付信息不完整，请稍后重试');
      await _paymentBridge.startWechat(signed);
      return HealthPurchaseFlowResult(
        state: HealthPurchaseFlowState.awaitingConfirmation,
        intent: intent,
        message: '已打开微信，完成支付后返回查看结果',
      );
    }
    final signedOrder = AppPaymentPayloadParser.alipay(intent.invoke);
    if (signedOrder.isEmpty) {
      throw const ApiException('支付宝支付信息不完整，请稍后重试');
    }
    final result = await _paymentBridge.startAlipay(signedOrder);
    if (result.isCancelled) {
      return HealthPurchaseFlowResult(
        state: HealthPurchaseFlowState.cancelled,
        intent: intent,
        message: '已取消支付',
      );
    }
    return HealthPurchaseFlowResult(
      state: HealthPurchaseFlowState.awaitingConfirmation,
      intent: intent,
      message: result.isSuccess ? '支付结果正在确认' : '请确认支付结果后刷新',
    );
  }

  Future<HealthPaymentIntent> refreshHealthPayment(String paymentIntentId) {
    if (session == null) throw const ApiException('请先登录后查看支付结果');
    return _requiredHealthReportApi.getHealthPayment(paymentIntentId);
  }

  Future<int> restoreAppleHealthPurchases() async {
    _requireAiVisible();
    if (defaultTargetPlatform != TargetPlatform.iOS) {
      throw const FeatureNotConfiguredException('当前设备无需恢复苹果购买');
    }
    if (session == null) throw const ApiException('请先登录后恢复购买');
    final transactions = await _storeKitPurchaseBridge.restorePurchases();
    var restored = 0;
    for (final transaction in transactions) {
      try {
        final intent = await _requiredHealthReportApi.verifyAppleHealthPayment(
          paymentIntentId: transaction.appAccountToken,
          signedTransactionInfo: transaction.signedTransactionInfo,
        );
        if (intent.status == HealthPaymentStatus.succeeded) {
          await _storeKitPurchaseBridge.finish(transaction.transactionId);
          restored++;
        }
      } on ApiException {
        // A transaction may belong to another app account. Keep it unfinished
        // and do not reveal account details; the matching account can restore it.
      }
    }
    return restored;
  }

  String healthReportErrorMessage(Object error) {
    if (error is ApiException) {
      return _apiErrorMessage(error, fallback: '健康档案暂时无法使用，请稍后重试');
    }
    if (error is PlatformException) {
      return switch (error.code) {
        'STOREKIT_CANCELLED' => '已取消购买',
        'STOREKIT_NOT_AVAILABLE' => '苹果购买暂时无法使用，请稍后再试',
        'STOREKIT_PRODUCT_UNAVAILABLE' => '当前购买方案暂时不可用，请刷新后重试',
        'STOREKIT_UNVERIFIED' => '购买结果验证失败，请使用恢复购买重试',
        _ =>
          error.message?.trim().isNotEmpty == true
              ? error.message!.trim()
              : '支付暂时无法完成，请稍后重试',
      };
    }
    return '健康档案暂时无法使用，请稍后重试';
  }

  Future<bool> confirmOrderReceipt(int orderId) => _guard(() async {
    if (session == null) throw const ApiException('请先登录后确认收货');
    await _requiredShopApi.confirmOrderReceipt(orderId);
    await loadOrders(2);
  });

  Future<bool> applyOrderRefund({
    required int orderProductId,
    required int refundType,
    required num amount,
    required String reason,
  }) => _guard(() async {
    if (session == null) throw const ApiException('请先登录后申请售后');
    if (reason.trim().length < 4) throw const ApiException('请填写至少 4 个字的售后原因');
    await _requiredShopApi.applyOrderRefund(
      orderProductId: orderProductId,
      refundType: refundType,
      amount: amount,
      reason: reason,
    );
    unawaited(loadOrders(null));
  });

  Future<void> addToShopCart({
    required Map<String, Object?> product,
    required Map<String, Object?> sku,
    required int quantity,
  }) async {
    final skuId = _cartInt(sku['id']);
    final productId = _cartInt(product['id']);
    if (skuId == null || productId == null || quantity <= 0) {
      throw const ApiException('商品规格信息不完整');
    }
    final api = _api;
    if (session != null && api is SaydianShopCartApi) {
      shopCart = await (api as SaydianShopCartApi).addShopCartItem(
        skuId: skuId,
        quantity: quantity,
      );
      await _vault.writeShopCart(shopCart);
      notifyListeners();
      return;
    }
    final next = shopCart
        .map((item) => Map<String, Object?>.from(item))
        .toList();
    final index = next.indexWhere((item) => _cartInt(item['sku_id']) == skuId);
    if (index >= 0) {
      final stock = _cartInt(next[index]['stock']) ?? 999;
      final current = _cartInt(next[index]['quantity']) ?? 0;
      next[index]['quantity'] = (current + quantity).clamp(1, stock);
    } else {
      next.add({
        'product_id': productId,
        'sku_id': skuId,
        'product_name': '${product['name'] ?? '商品'}',
        'sku_name': '${sku['name'] ?? '默认规格'}',
        'picture': '${sku['picture'] ?? product['picture'] ?? ''}',
        'price': sku['price'] ?? product['price'] ?? 0,
        'stock': _cartInt(sku['stock']) ?? 0,
        'quantity': quantity,
      });
    }
    shopCart = next;
    await _vault.writeShopCart(shopCart);
    notifyListeners();
  }

  Future<void> updateShopCartQuantity(int skuId, int quantity) async {
    final next = shopCart
        .map((item) => Map<String, Object?>.from(item))
        .toList();
    final index = next.indexWhere((item) => _cartInt(item['sku_id']) == skuId);
    if (index < 0) return;
    final api = _api;
    if (session != null && api is SaydianShopCartApi) {
      try {
        if (quantity <= 0) {
          shopCart = await (api as SaydianShopCartApi).deleteShopCartItems([
            skuId,
          ]);
        } else {
          final stock = _cartInt(next[index]['stock']) ?? quantity;
          final normalized = quantity.clamp(1, stock < 1 ? 1 : stock);
          shopCart = await (api as SaydianShopCartApi)
              .updateShopCartItemQuantity(skuId: skuId, quantity: normalized);
        }
        await _vault.writeShopCart(shopCart);
        notifyListeners();
        return;
      } on ApiException catch (error) {
        errorMessage = _apiErrorMessage(error, fallback: '购物车更新失败，请稍后重试');
        notifyListeners();
        return;
      }
    }
    if (quantity <= 0) {
      next.removeAt(index);
    } else {
      final stock = _cartInt(next[index]['stock']) ?? quantity;
      next[index]['quantity'] = quantity.clamp(1, stock < 1 ? 1 : stock);
    }
    shopCart = next;
    await _vault.writeShopCart(shopCart);
    notifyListeners();
  }

  Future<void> clearShopCart() async {
    final skuIds = shopCart
        .map((item) => _cartInt(item['sku_id']))
        .whereType<int>()
        .toSet();
    await removeShopCartItems(skuIds);
  }

  Future<void> removeShopCartItems(Iterable<int> skuIds) async {
    final selected = skuIds.toSet();
    if (selected.isEmpty) return;
    final api = _api;
    if (session != null && api is SaydianShopCartApi) {
      try {
        shopCart = await (api as SaydianShopCartApi).deleteShopCartItems(
          selected,
        );
        await _vault.writeShopCart(shopCart);
        notifyListeners();
        return;
      } on ApiException catch (error) {
        // An order created from the server cart consumes its rows. Keep the
        // successful order flow usable even if the follow-up delete reports
        // that those rows no longer exist.
        errorMessage = _apiErrorMessage(error, fallback: '购物车同步失败，请稍后刷新');
      }
    }
    shopCart = shopCart
        .where((item) => !selected.contains(_cartInt(item['sku_id'])))
        .map((item) => Map<String, Object?>.from(item))
        .toList(growable: false);
    await _vault.writeShopCart(shopCart);
    notifyListeners();
  }

  Future<void> refreshShopCart() async {
    final api = _api;
    if (session == null || api is! SaydianShopCartApi) return;
    try {
      shopCart = await (api as SaydianShopCartApi).getShopCartItems();
      await _vault.writeShopCart(shopCart);
      notifyListeners();
    } on ApiException {
      // Preserve the cached cart while offline; checkout will surface a
      // concrete server error if the user continues.
    }
  }

  Future<Map<String, Object?>> loadShopAddress(int id) =>
      _shopMapRequest('收货地址', () => _requiredShopApi.getAddress(id));

  Future<bool> saveShopAddress({
    int? id,
    required String realname,
    required String mobile,
    required String addressDetails,
    required bool isDefault,
    required String region,
    required int provinceId,
    required int cityId,
    required int areaId,
  }) async {
    if (session == null) {
      errorMessage = '请先登录后保存收货地址';
      notifyListeners();
      return false;
    }
    isBusy = true;
    errorMessage = null;
    notifyListeners();
    try {
      await _requiredShopApi.saveAddress(
        id: id,
        realname: realname,
        mobile: mobile,
        addressDetails: addressDetails,
        isDefault: isDefault,
        region: region,
        provinceId: provinceId,
        cityId: cityId,
        areaId: areaId,
      );
      await loadAddresses();
      return true;
    } on ApiException catch (error) {
      errorMessage = _apiErrorMessage(error, fallback: '收货地址保存失败');
      return false;
    } finally {
      isBusy = false;
      notifyListeners();
    }
  }

  Future<List<Map<String, Object?>>> loadOrderExpress(int orderId) =>
      _requiredShopApi.getOrderExpress(orderId);

  Future<Map<String, Object?>> _shopMapRequest(
    String label,
    Future<Map<String, Object?>> Function() request,
  ) async {
    await Future<void>.delayed(Duration.zero);
    try {
      return await request();
    } on ApiException catch (error) {
      errorMessage = _apiErrorMessage(error, fallback: '$label暂时无法加载');
      notifyListeners();
      return const {};
    }
  }

  void clearError() {
    errorMessage = null;
    notifyListeners();
  }

  String _apiErrorMessage(ApiException error, {required String fallback}) {
    if (error is FeatureNotConfiguredException) {
      return '此功能暂时无法使用，请稍后再试';
    }
    return userFacingMessage(error.message, fallback: fallback);
  }

  bool _isMeasurementErrorCode(String code) {
    const measurementErrors = {
      'HEART_NOT_WORN',
      'HEART_DEVICE_BUSY',
      'HEART_LOW_BATTERY',
      'BLOOD_PRESSURE_FAILED',
      'BLOOD_PRESSURE_INVALID',
      'BLOOD_PRESSURE_NOT_WORN',
      'BLOOD_PRESSURE_WEAR_CHECK_FAILED',
      'BLOOD_PRESSURE_LOW_BATTERY',
      'BLOOD_PRESSURE_DEVICE_BUSY',
      'BLOOD_PRESSURE_RESULT_MISSING',
      'OXYGEN_UNSUPPORTED',
      'OXYGEN_NOT_WORN',
      'OXYGEN_DEVICE_BUSY',
      'TEMPERATURE_UNSUPPORTED',
      'TEMPERATURE_LOW_BATTERY',
      'TEMPERATURE_SENSOR_ERROR',
      'TEMPERATURE_DEVICE_BUSY',
      'GLUCOSE_MEASUREMENT_FAILED',
      'BODY_COMPOSITION_FAILED',
      'BODY_COMPOSITION_NOT_WORN',
      'BODY_COMPOSITION_BUSY',
      'BODY_COMPOSITION_LOW_BATTERY',
      'BLOOD_COMPONENT_FAILED',
      'BLOOD_COMPONENT_NOT_WORN',
      'BLOOD_COMPONENT_BUSY',
      'BLOOD_COMPONENT_LOW_BATTERY',
      'ECG_MEASUREMENT_FAILED',
      'ECG_NOT_WORN',
      'ECG_RESULT_TIMEOUT',
      'HRV_MEASUREMENT_FAILED',
      'HRV_NOT_WORN',
      'HRV_DEVICE_BUSY',
      'HRV_LOW_BATTERY',
      'MEASUREMENT_DEVICE_BUSY',
      'MEASUREMENT_START_FAILED',
      'MEASUREMENT_COMMAND_FAILED',
      'MEASUREMENT_STOP_FAILED',
      'MEASUREMENT_NOT_WORN',
      'MEASUREMENT_FAILED',
      'MEASUREMENT_TIMEOUT',
      'COOLWEAR_MEASUREMENT_FAILED',
      'COOLWEAR_MEASUREMENT_TIMEOUT',
    };
    return measurementErrors.contains(code);
  }

  bool _matchesActiveMeasurementEvent(
    Map<String, Object?> payload, {
    String? code,
  }) {
    if (_activeMeasurementMetric == null ||
        _activeMeasurementSessionGeneration != _sessionGeneration ||
        connectedDevice == null) {
      return false;
    }
    final metricName = payload['metric']?.toString();
    if (metricName != null &&
        HealthMetric.tryFromWire(metricName) != _activeMeasurementMetric) {
      return false;
    }
    // 老 SDK 错误可能没有 metric；已知专属错误码也不能结束另一种测量。
    if (metricName == null && code != null) {
      const metricPrefixes = {
        'HEART_': HealthMetric.heartRate,
        'OXYGEN_': HealthMetric.bloodOxygen,
        'BLOOD_PRESSURE_': HealthMetric.bloodPressure,
        'TEMPERATURE_': HealthMetric.bodyTemperature,
        'GLUCOSE_': HealthMetric.bloodGlucose,
        'BODY_COMPOSITION_': HealthMetric.bodyComposition,
        'BLOOD_COMPONENT_': HealthMetric.bloodComposition,
        'ECG_': HealthMetric.ecg,
        'HRV_': HealthMetric.hrv,
      };
      for (final entry in metricPrefixes.entries) {
        if (code.startsWith(entry.key) &&
            entry.value != _activeMeasurementMetric) {
          return false;
        }
      }
    }
    final eventDeviceId = payload['deviceId']?.toString();
    // 同一手表的旧完成/失败回调也不能结束新一轮等待。
    if (connectedDevice?.sdkSource == WearableSdkSource.urion &&
        payload.containsKey('measurementStartedAt')) {
      final started = DateTime.tryParse('${payload['measurementStartedAt']}');
      final active = _measurementStartedAt;
      if (started == null ||
          active == null ||
          started.isBefore(active.subtract(const Duration(seconds: 2))) ||
          started.isAfter(DateTime.now().add(const Duration(seconds: 2)))) {
        return false;
      }
    }
    String nativeId(String value) => value
        .replaceFirst(RegExp(r'^(veepoo|yucheng|coolwear|qring):'), '')
        .toLowerCase();
    return eventDeviceId == null ||
        eventDeviceId.isEmpty ||
        nativeId(eventDeviceId) == nativeId(connectedDevice!.id);
  }

  String _wearableErrorMessage(
    PlatformException error, {
    required String fallback,
  }) {
    final nativeMessage = error.message?.trim();
    final mappedMessage = switch (error.code) {
      'BLUETOOTH_DISABLED' => '请先打开手机蓝牙',
      'BLE_PERMISSION_DENIED' => '允许相关权限后使用',
      'LOCATION_SERVICE_DISABLED' => '请开启手机定位后再查找戒指',
      'DEVICE_NOT_FOUND' => '戒指已离开搜索范围，请重新搜索',
      'DEVICE_SDK_UNAVAILABLE' => '此版本不支持该设备，请选择兼容的智能戒指',
      'NOT_CONNECTED' => '连接戒指后使用',
      'UNSUPPORTED_METRIC' ||
      'MEASUREMENT_NOT_AVAILABLE' ||
      'FEATURE_UNSUPPORTED' => '当前戒指不支持此功能',
      'FEATURE_UNAVAILABLE' ||
      'DEVICE_SETTINGS_NOT_CONFIGURED' ||
      'SPORT_NOT_CONFIGURED' => '当前戒指暂不支持由 App 发起此操作',
      'SDK_NOT_CONFIGURED' => '此功能暂时无法使用，请稍后再试',
      'BLOOD_PRESSURE_RESULT_MISSING' => '手表已测完，暂未取回结果，请同步数据重试',
      'CONNECT_FAILED' || 'CONNECTION_DROPPED' => '连接失败，请确认戒指未连接其他手机后重试',
      'YUCHENG_SYNC_TIMEOUT' => '数据同步超时，可稍后重试',
      'NETWORK_ERROR' || 'NETWORK_UNAVAILABLE' => '网络不可用，请检查后重试',
      _ => null,
    };
    if (mappedMessage != null) return mappedMessage;
    if (nativeMessage != null && nativeMessage.isNotEmpty) {
      return userFacingMessage(nativeMessage, fallback: fallback);
    }
    return fallback;
  }

  Future<bool> _guard(Future<void> Function() operation) async {
    isBusy = true;
    errorMessage = null;
    lastApiError = null;
    notifyListeners();
    try {
      await operation();
      return true;
    } on ApiException catch (error) {
      lastApiError = error;
      errorMessage = _apiErrorMessage(error, fallback: '操作失败，请稍后重试');
      return false;
    } catch (_) {
      errorMessage = '操作失败，请稍后重试';
      return false;
    } finally {
      isBusy = false;
      notifyListeners();
    }
  }

  void _handleWearableEvent(WearableEvent event) {
    if (_disposed || _accountTransitioning) return;
    if (_firstRingBindingPending &&
        const {
          'healthRecord',
          'sleepReadStatus',
          'healthDataReady',
          'sportData',
        }.contains(event.type)) {
      return;
    }
    if (!_wearableAccountRecoveryAllowed &&
        event.type != 'scanDevice' &&
        !(_wearableConnectInFlight != null && event.type == 'deviceDetails')) {
      return;
    }
    if (event.type == 'connectionDiagnostic') {
      if (_connectedDeviceSessionGeneration != _sessionGeneration ||
          connectedDevice == null) {
        return;
      }
      final cause = event.payload['cause'];
      final at = event.payload['at'];
      if (cause is! String ||
          !RegExp(r'^[a-z_]{3,60}$').hasMatch(cause) ||
          at is! num ||
          !at.isFinite) {
        return;
      }
      _connectionDiagnostics.add(
        Map.unmodifiable({
          'cause': cause,
          'at': at,
          'appInitiated': event.payload['appInitiated'] == true,
        }),
      );
      if (_connectionDiagnostics.length > 32) {
        _connectionDiagnostics.removeAt(0);
      }
    } else if (event.type == 'ringInitialization') {
      if (connectedDevice?.id != event.payload['deviceId'] ||
          session == null ||
          event.payload['ownerKey'] != _healthOwnerFor(session) ||
          _connectedDeviceSessionGeneration != _sessionGeneration) {
        return;
      }
      _ringInitializationReceiptRevision++;
      final receiptWaiter = _ringInitializationReceiptWaiter;
      if (receiptWaiter != null && !receiptWaiter.isCompleted) {
        receiptWaiter.complete();
      }
      final wasPending = _firstRingBindingPending;
      final complete = event.payload['status'] == 'complete';
      if (complete &&
          _ringInitializationStage == RingInitializationStage.resetAttempted) {
        unawaited(_completePersistedRingInitialization(connectedDevice!.id));
        return;
      }
      _nativeRingInitializationPending = !complete;
      _firstRingBindingPending =
          _firstRingBindingDecisionPending || _nativeRingInitializationPending;
      firstRingBindingStatus = complete
          ? '戒指基础设置已核验，可以同步新数据'
          : '戒指重置或初始化尚未确认，历史同步已暂停';
      if (complete && wasPending && !_firstRingBindingPending) {
        unawaited(_syncInitialDeviceData(connectedDevice!.id));
      } else if (!complete &&
          event.payload['requiresReconnect'] == true &&
          connectedDevice?.sdkSource == WearableSdkSource.qring) {
        unawaited(_resumeConfirmedRingInitialization());
      }
    } else if (event.type == 'scanDevice') {
      if (deviceState != DeviceConnectionState.scanning) return;
      final device = DeviceInfo.fromMap(event.payload);
      _upsertScannedDevice(device);
    } else if (event.type == 'deviceDetails') {
      _latestDeviceDetails = DeviceInfo.fromMap(event.payload);
      final current = connectedDevice;
      if (current != null && current.id == _latestDeviceDetails?.id) {
        connectedDevice = _mergeDeviceDetails(current);
      }
    } else if (event.type == 'reconnected') {
      unawaited(_restoreReconnectedDevice(event.payload));
    } else if (event.type == 'recoveryState') {
      if (!_wearableRecoverySuspended &&
          _canRecoverRememberedDevice &&
          event.payload['deviceId'] == rememberedDevice?.id &&
          connectedDevice == null) {
        isWearableRecovering = event.payload['status'] != 'connected';
        switch (event.payload['status']) {
          case 'connected':
            wearableRecoveryMessage = null;
          case 'pairing':
            wearableRecoveryMessage = '请确认系统蓝牙配对';
          case 'pairingFailed':
            wearableRecoveryMessage = '蓝牙配对未完成，请确认系统提示';
          case 'bluetoothOff':
            wearableRecoveryMessage = '蓝牙已关闭，打开后自动连接';
          case 'connecting':
            wearableRecoveryMessage = _iosQRingRecovery ? null : '正在连接戒指';
          default:
            _showProximityWait();
        }
      }
    } else if (event.type == 'capabilitiesUpdated') {
      if (connectedDevice != null) {
        capabilities = _releaseCapabilities(
          DeviceCapabilities.fromMap(event.payload),
        );
        deviceCapabilityState = DeviceCapabilityState.ready;
        _diagnose(SyncDiagnosticStage.capabilities, SyncDiagnosticState.ok);
        _flushDeviceDetailsRefresh();
      }
    } else if (event.type == 'syncRecords') {
      final count = event.payload['receivedRecords'];
      if (isDeviceSyncing &&
          connectedDevice?.id == event.payload['deviceId'] &&
          count is int &&
          count >= 0) {
        deviceSyncReceivedRecords = count;
        syncStatus = '已接收 $count 条，正在读取戒指数据';
      }
    } else if (event.type == 'syncProgress') {
      final deviceId = '${event.payload['deviceId'] ?? ''}';
      if (isDeviceSyncing && connectedDevice?.id == deviceId) {
        deviceSyncProgress =
            ((event.payload['progress'] as num?)?.toDouble() ?? 0)
                .clamp(0.0, 1.0)
                .toDouble();
        syncStatus = '正在读取戒指数据 ${(deviceSyncProgress * 100).round()}%';
      }
    } else if (event.type == 'sleepReadStatus') {
      final deviceId = '${event.payload['deviceId'] ?? ''}';
      final sdkDate = '${event.payload['sdkDate'] ?? ''}';
      final status = '${event.payload['status'] ?? ''}';
      final generation = _connectedDeviceSessionGeneration;
      if (connectedDevice?.id != deviceId ||
          generation == null ||
          !_isCurrentSessionGeneration(generation) ||
          !SleepTimeline.isSdkDate(sdkDate) ||
          !const {'complete', 'noData', 'failed'}.contains(status)) {
        return;
      }
      _sleepStatusesByDevice.putIfAbsent(deviceId, () => {})[sdkDate] = status;
      if (status == 'failed' && isDeviceSyncing) {
        _sleepReadFailedDuringSync = true;
      }
      final value = event.payload['sleepTimeline'];
      if (status != 'failed' && value is Map) {
        try {
          final timeline = SleepTimeline.fromJson(
            value.map((key, item) => MapEntry('$key', item)),
          );
          if (timeline.deviceId != deviceId || timeline.sdkDate != sdkDate) {
            throw const FormatException('Sleep event identity mismatch');
          }
          final write = _persistSleepDay(
            timeline,
            expectedGeneration: generation,
          );
          _pendingSleepWrites.add(write);
          unawaited(
            write.then((_) {
              _pendingSleepWrites.remove(write);
              if (_isCurrentSessionGeneration(generation)) notifyListeners();
            }),
          );
        } catch (_) {
          _sleepStatusesByDevice[deviceId]![sdkDate] = 'failed';
          if (isDeviceSyncing) _sleepReadFailedDuringSync = true;
        }
      }
    } else if (event.type == 'healthRecord') {
      final eventGeneration =
          _activeMeasurementSessionGeneration ??
          _connectedDeviceSessionGeneration;
      if (connectedDevice == null ||
          eventGeneration == null ||
          !_isCurrentSessionGeneration(eventGeneration)) {
        return;
      }
      try {
        if (isWellnessOnly &&
            !healthReleasePolicy.allowsWireMetric(
              '${event.payload['type'] ?? ''}',
            )) {
          return;
        }
        final record = HealthRecord.fromJson(event.payload);
        if (_firstRingBindingPending &&
            record.origin == MeasurementOrigin.watchHistory) {
          return;
        }
        String nativeId(String id) => id
            .replaceFirst(RegExp(r'^(veepoo|yucheng|coolwear|qring):'), '')
            .toLowerCase();
        if (nativeId(record.deviceId) != nativeId(connectedDevice!.id)) return;
        // 时间/已隔离主键的检查在任何手测提升或即时展示之前完成。
        unawaited(
          _saveWearableRecord(
            record,
            expectedGeneration: eventGeneration,
            nativeReceipt: event.payload['_nativeReceipt'] is String
                ? event.payload['_nativeReceipt'] as String
                : null,
          ),
        );
      } catch (_) {
        errorMessage = '收到无法识别的设备数据';
      }
    } else if (event.type == 'healthDataReady') {
      final device = connectedDevice;
      final target = event.payload['deviceId'];
      if (device == null ||
          _connectedDeviceSessionGeneration != _sessionGeneration ||
          (target != null && target != device.id)) {
        return;
      }
      if (!isDeviceHistorySyncing) {
        unawaited(_syncInitialDeviceData(device.id));
      } else if (target == device.id &&
          (device.sdkSource == WearableSdkSource.urion ||
              (device.sdkSource == WearableSdkSource.veepoo &&
                  event.payload['metric'] == 'ecg'))) {
        unawaited(_followUpWatchHistory(device.id));
      }
    } else if (event.type == 'measurementProgress') {
      if (!_matchesActiveMeasurementEvent(event.payload)) return;
      final metric = HealthMetric.tryFromWire(
        '${event.payload['metric'] ?? _activeMeasurementMetric?.wireName ?? ''}',
      );
      if (metric == null ||
          !healthReleasePolicy.allowsManualMeasurement(metric)) {
        return;
      }
      if (_activeMeasurementMetric == metric) {
        if (connectedDevice?.sdkSource == WearableSdkSource.urion &&
            event.payload['deviceState'] == 'READING_RESULT') {
          measurementAwaitingResult = true;
        }
        measurementProgress =
            (event.payload['progress'] as num?)
                ?.toInt()
                .clamp(0, 100)
                .toInt() ??
            measurementProgress;
        measurementWearConfirmed =
            '${event.payload['deviceState'] ?? ''}' != 'UNPASS_WEAR' &&
            (event.payload['wear'] as num?)?.toInt() != 1;
        final frequency = (event.payload['frequency'] as num?)?.toInt();
        if (frequency != null && frequency >= 50 && frequency <= 1000) {
          measurementSampleFrequency = frequency;
        }
        final samples = event.payload['samples'];
        if (samples is List) {
          final combined = <num>[
            ...measurementSamples,
            ...samples.whereType<num>(),
          ];
          final windowSamples = (measurementSampleFrequency * 6).clamp(
            480,
            3000,
          );
          measurementSamples = combined.length > windowSamples
              ? combined.sublist(combined.length - windowSamples)
              : combined;
        }
      }
    } else if (event.type == 'cameraShutter') {
      final deviceId = event.payload['deviceId'];
      if (deviceId != null && deviceId != connectedDevice?.id) return;
      cameraShutterSequence += 1;
    } else if (event.type == 'cameraRemoteStopped') {
      if (event.payload['deviceId'] != connectedDevice?.id) return;
      cameraRemoteStopSequence += 1;
    } else if (event.type == 'deviceFeatureData') {
      if (event.payload['deviceId'] != connectedDevice?.id) return;
      final feature = DeviceFeature.tryFromWire(
        '${event.payload['feature'] ?? ''}',
      );
      if (feature != null &&
          connectedDevice?.sdkSource == WearableSdkSource.urion) {
        final data = {...event.payload}
          ..remove('feature')
          ..remove('deviceId');
        unawaited(
          _cacheU19FeatureEvent(feature, {
            ...?deviceFeatureData[feature],
            ...data,
          }),
        );
      }
    } else if (event.type == 'deviceFeatureProgress') {
      final feature = DeviceFeature.tryFromWire(
        '${event.payload['feature'] ?? ''}',
      );
      if (feature != null) {
        deviceFeatureData = {
          ...deviceFeatureData,
          feature: {
            ...?deviceFeatureData[feature],
            'progress': (event.payload['progress'] as num?)?.toInt() ?? 0,
          },
        };
      }
    } else if (event.type == 'disconnected') {
      // Some Veepoo devices briefly report a disconnect while replacing the
      // scan connection with the authenticated connection. The pending
      // connect future remains authoritative and will report a real failure.
      if (deviceState == DeviceConnectionState.connecting) return;
      final activeDeviceId = connectedDevice?.id.trim() ?? '';
      final eventDeviceId = '${event.payload['deviceId'] ?? ''}'.trim();
      // A delayed disconnect from a previous watch must not clear a newer
      // active session. Native transports include deviceId whenever the
      // callback can be attributed to a specific device.
      if (activeDeviceId.isNotEmpty &&
          eventDeviceId.isNotEmpty &&
          activeDeviceId.toLowerCase() != eventDeviceId.toLowerCase()) {
        return;
      }
      final previousDevice = connectedDevice ?? rememberedDevice;
      if (!_wearableRecoverySuspended && !_firstRingBindingPending) {
        _diagnose(
          SyncDiagnosticStage.connect,
          SyncDiagnosticState.failed,
          code: SyncDiagnosticCode.connectionLost,
        );
      }
      final preserveWorkout =
          activeSport != null &&
          !kIsWeb &&
          defaultTargetPlatform == TargetPlatform.android &&
          previousDevice?.sdkSource == WearableSdkSource.coolwear &&
          _sportRecoveryScope ==
              (_sessionGeneration, previousDevice?.id.toLowerCase()) &&
          !_accountTransitioning &&
          !_wearableRecoverySuspended &&
          !_firstRingBindingPending &&
          (eventDeviceId.isEmpty ||
              eventDeviceId.toLowerCase() == previousDevice?.id.toLowerCase());
      if (_activeMeasurementMetric != null) {
        _cancelMeasurementWait();
        _measurementTimeout = null;
        _activeMeasurementMetric = null;
        _activeMeasurementSessionGeneration = null;
        measurementProgress = 0;
        measurementSamples = const [];
        measurementErrorMessage = '戒指连接中断，测量已停止；重连后请重试';
      }
      _invalidateDeviceSync();
      rememberedDevice = connectedDevice ?? rememberedDevice;
      connectedDevice = null;
      _connectedDeviceSessionGeneration = null;
      _latestDeviceDetails = null;
      capabilities = null;
      if (preserveWorkout) {
        sportConnectionInterrupted = true;
        // Retain genuine counters; never keep showing/sampling a stale pulse.
        liveSportData = {
          for (final e in liveSportData.entries)
            if (e.key != 'heartRate') e.key: e.value,
        };
      } else {
        activeSport = null;
        _sportRecoveryScope = null;
        sportConnectionInterrupted = false;
        sportPaused = false;
        liveSportData = const {};
      }
      _startingSport = null;
      deviceCapabilityState = DeviceCapabilityState.disconnected;
      if (deviceState != DeviceConnectionState.disconnected) {
        try {
          deviceMachine.transition(DeviceConnectionState.disconnected);
        } on StateError {
          // Native disconnects are authoritative; the next scan resets state.
        }
      }
      if (!_wearableRecoverySuspended && _wearableAccountRecoveryAllowed) {
        isWearableRecovering = _canRecoverRememberedDevice;
        if (isWearableRecovering) {
          _showProximityWait();
        } else {
          wearableRecoveryMessage = _rememberedDeviceConfirmationMessage;
        }
        // The native SDK has a bounded lease for this exact saved target.
        // Its expiry first retires that owner, then sends a controller event.
        final sdkOwnsRecovery =
            previousDevice?.sdkSource == WearableSdkSource.coolwear &&
            defaultTargetPlatform == TargetPlatform.android &&
            event.payload['recoveryOwner'] == 'native_sdk';
        if (!sdkOwnsRecovery) unawaited(restoreWearableConnection());
      }
    } else if (event.type == 'error') {
      final errorCode = '${event.payload['code'] ?? 'WEARABLE_ERROR'}';
      final isMeasurementError = _isMeasurementErrorCode(errorCode);
      if (isMeasurementError &&
          !_matchesActiveMeasurementEvent(event.payload, code: errorCode)) {
        return;
      }
      final resolvedMessage = _wearableErrorMessage(
        PlatformException(
          code: errorCode,
          message: event.payload['message']?.toString(),
        ),
        fallback: '戒指连接出现问题，请稍后重试',
      );
      errorMessage = resolvedMessage;
      if (isMeasurementError && activeSport == null) {
        _cancelMeasurementWait();
        _measurementTimeout = null;
        _activeMeasurementMetric = null;
        _activeMeasurementSessionGeneration = null;
        measurementProgress = 0;
        measurementSamples = const [];
        measurementWearConfirmed = false;
        measurementErrorMessage = resolvedMessage;
        if (deviceState == DeviceConnectionState.measuring) {
          deviceMachine.transition(DeviceConnectionState.ready);
        }
      }
    } else if (event.type == 'sportData') {
      if (_firstRingBindingPending) return;
      if (sportConnectionInterrupted && connectedDevice == null) return;
      final source = event.payload['deviceId'];
      if (source is String &&
          source.isNotEmpty &&
          source.toLowerCase() != connectedDevice?.id.toLowerCase()) {
        return;
      }
      if (activeSport != null || _startingSport != null) {
        if (event.payload.containsKey('heartRate')) {
          _liveSportHeartRateAt = DateTime.now();
        }
        if (_sportRecoveryScope ==
            (_sessionGeneration, connectedDevice?.id.toLowerCase())) {
          sportConnectionInterrupted = false;
        }
        liveSportData = healthReleasePolicy.projectSportValues({
          ...liveSportData,
          for (final entry in event.payload.entries)
            if (entry.value is num) entry.key: entry.value! as num,
        });
      }
    } else if (event.type == 'sportState') {
      final source = event.payload['deviceId'];
      if (source is String &&
          source.isNotEmpty &&
          source.toLowerCase() != connectedDevice?.id.toLowerCase()) {
        return;
      }
      final value = '${event.payload['value'] ?? ''}';
      final mode = SportMode.tryFromWire('${event.payload['mode'] ?? ''}');
      if (value == 'stopped') {
        activeSport = null;
        _sportRecoveryScope = null;
        sportConnectionInterrupted = false;
        _startingSport = null;
        sportPaused = false;
        if (deviceState == DeviceConnectionState.measuring) {
          deviceMachine.transition(DeviceConnectionState.ready);
        }
        unawaited(refreshSportRecords());
      } else if (value == 'running' || value == 'paused') {
        if (_usesCoolWearAndroid &&
            activeSport == null &&
            _startingSport == null) {
          return; // A late ring ACK cannot restart an ended phone workout.
        }
        if (mode != null) activeSport = mode;
        sportPaused = value == 'paused';
        if (activeSport != null && deviceState == DeviceConnectionState.ready) {
          deviceMachine.transition(DeviceConnectionState.measuring);
        }
      }
    }
    notifyListeners();
  }

  void _finishRejectedWearableMeasurement(HealthRecord record) {
    if (_activeMeasurementMetric != record.metric ||
        record.origin != MeasurementOrigin.appMeasurement) {
      return;
    }
    _cancelMeasurementWait();
    _measurementTimeout = null;
    _activeMeasurementMetric = null;
    _activeMeasurementSessionGeneration = null;
    measurementProgress = 0;
    measurementSamples = const [];
    measurementWearConfirmed = false;
    measurementErrorMessage = switch (record.metric) {
      HealthMetric.ecg => '心电信号质量不足，请保持正确佩戴并持续接触电极后重试',
      _ => '${record.metric.label}测量结果无效，请保持正确佩戴后重试',
    };
    errorMessage = measurementErrorMessage;
    if (deviceState == DeviceConnectionState.measuring) {
      deviceMachine.transition(DeviceConnectionState.ready);
    }
    unawaited(
      _stopNativeMeasurement(record.metric).catchError((_) {
        // 无效终态已经给出质量提示；清理失败不能把它改成新的测量结果。
      }),
    );
  }

  Future<void> _restoreReconnectedDevice(Map<String, Object?> payload) async {
    if (_disposed ||
        _accountTransitioning ||
        _wearableRecoverySuspended ||
        _rememberedDeviceConfirmationMessage != null ||
        !_wearableAccountRecoveryAllowed) {
      return;
    }
    final sessionGeneration = _sessionGeneration;
    final syncGeneration = _deviceSyncGeneration;
    final device = DeviceInfo.fromMap(payload);
    if (device.id.trim().isEmpty ||
        deviceState != DeviceConnectionState.disconnected) {
      return;
    }
    final owner = _healthOwnerFor(session);
    bool isCurrentRecovery() =>
        !_disposed &&
        !_accountTransitioning &&
        !_wearableRecoverySuspended &&
        _wearableAccountRecoveryAllowed &&
        _isCurrentSessionGeneration(sessionGeneration) &&
        syncGeneration == _deviceSyncGeneration &&
        owner == _healthOwnerFor(session) &&
        (connectedDevice == null || connectedDevice?.id == device.id);
    _latestDeviceDetails = device;
    if (_wearableRestoreInFlight == null ||
        _diagnosticDevice?.id != device.id) {
      _diagnosticDevice = device;
      syncDiagnostics.begin(
        owner,
        device.id,
        connectionKind: _wearableReconnectInFlight == null
            ? 'automatic_recovery'
            : 'explicit',
      );
      _diagnose(SyncDiagnosticStage.connect, SyncDiagnosticState.pending);
    }
    errorMessage = null;
    try {
      deviceMachine.transition(DeviceConnectionState.connecting);
      await _prepareRingInitializationGuard(device, allowNewDecision: false);
      if (!_isCurrentSessionGeneration(sessionGeneration) ||
          syncGeneration != _deviceSyncGeneration) {
        return;
      }
      _connectedDeviceSessionGeneration = sessionGeneration;
      connectedDevice = _mergeDeviceDetails(device);
      rememberedDevice = connectedDevice;
      _rememberedDeviceAllowsAutomaticRecovery = true;
      isWearableRecovering = false;
      wearableRecoveryMessage = null;
      capabilities = null;
      deviceCapabilityState = DeviceCapabilityState.loading;
      deviceMachine.transition(DeviceConnectionState.authenticating);
      await refreshDeviceCapabilities(announceFailure: false);
      if (!_isCurrentSessionGeneration(sessionGeneration) ||
          syncGeneration != _deviceSyncGeneration ||
          _accountTransitioning ||
          !_wearableAccountRecoveryAllowed ||
          connectedDevice?.id != device.id) {
        return;
      }
      await _releaseAcknowledgedHistoryClear(device);
      if (!_isCurrentSessionGeneration(sessionGeneration) ||
          syncGeneration != _deviceSyncGeneration ||
          connectedDevice?.id != device.id) {
        return;
      }
      deviceMachine.transition(DeviceConnectionState.syncing);
      syncStatus = '设备已自动重连';
      deviceMachine.transition(DeviceConnectionState.ready);
      _diagnose(SyncDiagnosticStage.connect, SyncDiagnosticState.ok);
      if (_firstRingBindingPending) {
        notifyListeners();
        unawaited(_recoverExistingMemberBindingDecision());
        return;
      }
      unawaited(_reportConnectedDevice(connectedDevice!, sessionGeneration));
      notifyListeners();
      unawaited(_syncInitialDeviceData(device.id));
    } on PlatformException catch (error) {
      // 异常也是旧异步任务的回包：换号、换设备或断开后，不能清掉新连接。
      if (!isCurrentRecovery()) return;
      _diagnose(
        SyncDiagnosticStage.connect,
        SyncDiagnosticState.failed,
        code: connectionDiagnosticCode(error.code),
      );
      connectedDevice = null;
      _connectedDeviceSessionGeneration = null;
      capabilities = null;
      deviceCapabilityState = DeviceCapabilityState.disconnected;
      errorMessage = _wearableErrorMessage(error, fallback: '设备重连失败');
      if (deviceState != DeviceConnectionState.error) {
        deviceMachine.transition(DeviceConnectionState.error);
      }
      notifyListeners();
    } catch (_) {
      // 当前恢复真正失败仍需报告；只丢弃已失效代次的迟到异常。
      if (!isCurrentRecovery()) return;
      _diagnose(
        SyncDiagnosticStage.connect,
        SyncDiagnosticState.failed,
        code: SyncDiagnosticCode.connectFailed,
      );
      connectedDevice = null;
      _connectedDeviceSessionGeneration = null;
      capabilities = null;
      deviceCapabilityState = DeviceCapabilityState.disconnected;
      errorMessage = '设备重连失败，请重新连接';
      if (deviceState != DeviceConnectionState.error) {
        deviceMachine.transition(DeviceConnectionState.error);
      }
      notifyListeners();
    }
  }

  void _upsertScannedDevice(DeviceInfo device) {
    if (device.id.trim().isEmpty) return;
    final updated = scannedDevices.toList(growable: true);
    final existingIndex = updated.indexWhere(
      (existing) => existing.id == device.id,
    );
    if (existingIndex >= 0) {
      updated[existingIndex] = device;
    } else {
      updated.add(device);
    }
    scannedDevices = List.unmodifiable(updated);
  }

  DeviceInfo _mergeDeviceDetails(DeviceInfo device) {
    final details = _latestDeviceDetails;
    if (details == null || details.id != device.id) return device;
    final firmware = details.firmwareVersion?.trim();
    return DeviceInfo(
      id: device.id,
      name: details.name.trim().isEmpty ? device.name : details.name,
      model: (details.model?.trim().isNotEmpty ?? false)
          ? details.model
          : device.model,
      serialNumber: details.serialNumber ?? device.serialNumber,
      hardwareAddress: details.hardwareAddress ?? device.hardwareAddress,
      firmwareVersion: (firmware?.isNotEmpty ?? false)
          ? firmware
          : device.firmwareVersion,
      battery: details.battery ?? device.battery,
      batteryPercent: details.batteryPercent ?? device.batteryPercent,
      rssi: device.rssi ?? details.rssi,
      lastSyncAt: device.lastSyncAt ?? details.lastSyncAt,
    );
  }

  Future<void> _saveWearableRecord(
    HealthRecord record, {
    required int expectedGeneration,
    String? nativeReceipt,
  }) async {
    if (!_isCurrentSessionGeneration(expectedGeneration)) return;
    final receiptTarget = connectedDevice?.id;
    if (isFutureWearableHistory(record, receivedAt: DateTime.now())) {
      // 不改 id、原始时间或 payload，也不发出“新测量”通知。
      try {
        await _healthStore.upsertImmediate(record);
        if (receiptTarget != null && nativeReceipt != null) {
          await _ackStoredWearableRecords(
            [record],
            {record.id: nativeReceipt},
            expectedGeneration: expectedGeneration,
            expectedDeviceId: receiptTarget,
          );
        }
      } catch (error) {
        debugPrint(
          'History quarantine persistence failed: ${error.runtimeType}',
        );
      }
      return;
    }
    // 异常历史的时间后来可能已到，但同一条原始历史仍不可成为“新测量”。
    // 只对原始历史包查隔离状态；原生明确标记的 appMeasurement 保持即时反馈，
    // 不让加密数据库的后台队列阻塞真正手测的结果或质量提示。
    final store = _healthStore;
    final deviceId = connectedDevice?.id;
    final measurementStartedAt = _measurementStartedAt;
    final measurementContext = (
      _activeMeasurementMetric,
      _activeMeasurementSessionGeneration,
      measurementStartedAt,
    );
    if (record.origin == MeasurementOrigin.watchHistory &&
        store is HealthRecordQuarantineStore) {
      try {
        if (await (store as HealthRecordQuarantineStore)
            .isHealthRecordQuarantined(record.id)) {
          return;
        }
      } catch (error) {
        debugPrint(
          'Health record quarantine lookup failed: ${error.runtimeType}',
        );
        return;
      }
      if (!_isCurrentSessionGeneration(expectedGeneration) ||
          deviceId == null ||
          connectedDevice?.id != deviceId) {
        return;
      }
    }
    if (record.origin == MeasurementOrigin.appMeasurement &&
        measurementContext !=
            (
              _activeMeasurementMetric,
              _activeMeasurementSessionGeneration,
              _measurementStartedAt,
            )) {
      // 查询期间用户可能停止并重新测量；旧回包不能结束/报错新一轮测量。
      return;
    }
    if (!isWellnessOnly &&
        _activeMeasurementMetric == record.metric &&
        _measurementStartedAt == measurementStartedAt &&
        record.origin == MeasurementOrigin.watchHistory &&
        // CoolWear v2 明确区分被动历史与手测，不使用旧 SDK 兼容提升。
        !(record.sourceVendor == 'coolwear' && record.rawVersion >= 2)) {
      record = record.copyWith(origin: MeasurementOrigin.appMeasurement);
    }
    record = sanitizeWearableTransportRecord(record);
    if (!hasSaneWearableTransportValues(record)) {
      _finishRejectedWearableMeasurement(record);
      if (!_disposed) notifyListeners();
      return;
    }
    // A late/unsolicited manual result cannot become a passive history record.
    if (isWellnessOnly &&
        record.origin == MeasurementOrigin.appMeasurement &&
        (!healthReleasePolicy.allowsManualMeasurement(record.metric) ||
            _activeMeasurementMetric != record.metric ||
            _activeMeasurementSessionGeneration != expectedGeneration ||
            _measurementStartedAt == null ||
            record.measuredAt.isBefore(
              _measurementStartedAt!.subtract(const Duration(seconds: 2)),
            ) ||
            record.measuredAt.isAfter(
              DateTime.now().add(const Duration(minutes: 2)),
            ))) {
      return;
    }
    final projected = healthReleasePolicy.projectRecord(record);
    if (projected == null) return;
    record = projected;
    if (!_isCurrentSessionGeneration(expectedGeneration) ||
        !hasSaneWearableTransportValues(record)) {
      return;
    }
    final timeline = record.sleepTimeline;
    if (timeline != null && timeline.deviceId == record.deviceId) {
      await _persistSleepDay(timeline, expectedGeneration: expectedGeneration);
      if (!_isCurrentSessionGeneration(expectedGeneration)) return;
    }
    final shouldStopMeasurement =
        _activeMeasurementMetric == record.metric &&
        record.origin == MeasurementOrigin.appMeasurement;
    if (shouldStopMeasurement) {
      _measurementResult = record;
      _measurementResultOwner = (expectedGeneration, connectedDevice!.id);
      _cancelMeasurementWait();
      _measurementTimeout = null;
      _activeMeasurementMetric = null;
      _activeMeasurementSessionGeneration = null;
      measurementErrorMessage = null;
    }

    // Surface a valid device result immediately. Encrypted storage can take a
    // noticeable amount of time on a physical phone and must not leave the
    // measurement dialog looking as if the watch is still measuring.
    final byId = <String, HealthRecord>{
      for (final item in healthRecords) item.id: item,
      record.id: record,
    };
    healthRecords = deduplicateHealthRecords(byId.values);
    if (healthRecords.length > 200) {
      healthRecords = healthRecords.take(200).toList(growable: false);
    }
    _observeHealthReminder(
      record,
      expectedGeneration: expectedGeneration,
      live: shouldStopMeasurement,
    );
    if (shouldStopMeasurement &&
        deviceState == DeviceConnectionState.measuring) {
      deviceMachine.transition(DeviceConnectionState.ready);
    }
    if (shouldStopMeasurement) {
      unawaited(
        _stopNativeMeasurement(record.metric).catchError((_) {
          // The final record is authoritative. A delayed stop acknowledgement
          // must not turn a completed measurement into a visible failure.
        }),
      );
    }
    if (!_disposed) notifyListeners();

    try {
      if (!_isCurrentSessionGeneration(expectedGeneration)) return;
      _diagnose(SyncDiagnosticStage.persist, SyncDiagnosticState.pending);
      await _healthStore.upsertImmediate(record);
      if (!_isCurrentSessionGeneration(expectedGeneration)) return;
      _diagnose(SyncDiagnosticStage.persist, SyncDiagnosticState.ok, saved: 1);
      if (receiptTarget != null && nativeReceipt != null) {
        await _ackStoredWearableRecords(
          [record],
          {record.id: nativeReceipt},
          expectedGeneration: expectedGeneration,
          expectedDeviceId: receiptTarget,
        );
      }
      if (!_isCurrentSessionGeneration(expectedGeneration)) return;
      await _refreshHealthRecordCache(expectedGeneration: expectedGeneration);
      if (!_isCurrentSessionGeneration(expectedGeneration)) return;
      notifyListeners();
      unawaited(synchronizeCloud());
    } catch (error) {
      if (_isCurrentSessionGeneration(expectedGeneration)) {
        _diagnose(
          SyncDiagnosticStage.persist,
          SyncDiagnosticState.failed,
          code: SyncDiagnosticCode.saveFailed,
        );
      }
      debugPrint('Health record persistence failed: ${error.runtimeType}');
      errorMessage = '测量结果已显示，但暂时无法保存到本机';
      if (_isCurrentSessionGeneration(expectedGeneration)) notifyListeners();
    }
  }

  Future<void> _ackStoredWearableRecords(
    Iterable<HealthRecord> records,
    Map<String, String> receipts, {
    required int expectedGeneration,
    required String expectedDeviceId,
  }) async {
    if (receipts.isEmpty ||
        !_isCurrentSessionGeneration(expectedGeneration) ||
        connectedDevice?.id != expectedDeviceId ||
        _wearable is! WearableHealthReceiptBridge) {
      return;
    }
    final saved = {
      for (final record in records)
        if (receipts[record.id] case final String token) record.id: token,
    };
    if (saved.isEmpty) return;
    try {
      await (_wearable as WearableHealthReceiptBridge).acknowledgeHealthRecords(
        saved,
      );
    } catch (error) {
      // The database is already durable. Keeping the native buffer is safe;
      // a late transport receipt must not turn a saved result into a failure.
      debugPrint('Wearable local receipt pending: ${error.runtimeType}');
    }
  }

  Future<void> _refreshHealthRecordCache({
    required int expectedGeneration,
  }) async {
    final revision = ++_healthCacheReadRevision;
    bool current() =>
        _isCurrentSessionGeneration(expectedGeneration) &&
        revision == _healthCacheReadRevision;
    final storedRecent = await _healthStore.recent();
    if (!current()) return;
    final storedLatest = await _healthStore.latestForEachMetric();
    if (!current()) return;
    final receivedAt = DateTime.now();
    bool validForDisplay(HealthRecord record) =>
        hasSaneWearableTransportValues(record) &&
        !isFutureWearableHistory(record, receivedAt: receivedAt);
    final invalidIds = [...storedRecent, ...storedLatest]
        .where((record) => isMetricAvailableInRelease(record.metric))
        .where((record) => !validForDisplay(record))
        .map((record) => record.id)
        .toSet();
    if (invalidIds.isNotEmpty) {
      await _healthStore.markInvalid(invalidIds);
      if (!current()) return;
    }
    final recent = storedRecent.where(validForDisplay);
    final latest = storedLatest.where(validForDisplay);
    final byId = <String, HealthRecord>{
      for (final record in recent) record.id: record,
      for (final record in latest) record.id: record,
    };
    healthRecords = deduplicateHealthRecords(
      ringPreferredHealthRecords(
        _releaseRecords(byId.values),
        preferredDeviceId: connectedDevice?.id,
      ),
    );
  }

  @override
  void dispose() {
    syncDiagnostics.dispose();
    _ringProximityTimer?.cancel();
    ++_wechatLoginGeneration;
    if (isWechatLoginInProgress) unawaited(_wechatAuthBridge.cancel());
    _disposed = true;
    _cancelWearableRecoveryRetry();
    _readOnlyHealthFeatureService?.dispose();
    _u19HealthFeatureService?.dispose();
    _moduleVisibilityService?.dispose();
    _wearableRestoreGeneration++;
    final bridge = _wearable;
    if ((_privacyConsentGranted || rememberedDevice != null) &&
        bridge is WearableBindingManagementBridge) {
      unawaited(
        (bridge as WearableBindingManagementBridge)
            .setRecoveryContext(
              ownerKey: null,
              profile: WearableUserProfile.fromMember(
                memberProfile,
                targetSteps: stepGoal,
              ),
            )
            .catchError((Object _) {}),
      );
    }
    _cancelMeasurementWait();
    _careInvitationPollTimer?.cancel();
    _deviceDetailsPollTimer?.cancel();
    _pushRegistrationRetryTimer?.cancel();
    _invalidateDeviceSync();
    unawaited(_wearableEvents?.cancel());
    unawaited(_deviceStates?.cancel());
    unawaited(_connectivity?.cancel());
    unawaited(_pushReceivedEvents?.cancel());
    unawaited(_pushOpenedEvents?.cancel());
    unawaited(_pushPermissionEvents?.cancel());
    unawaited(_pushRegistrationReadyEvents?.cancel());
    unawaited(_notificationService.dispose());
    cycles.dispose();
    deviceMachine.dispose();
    unawaited(_healthStore.close());
    super.dispose();
  }
}

int? _cartInt(Object? value) =>
    value is num ? value.toInt() : int.tryParse('${value ?? ''}');

String _stableIdentifierHash(String source) {
  final normalized = source.trim();
  if (normalized.length <= 120 &&
      RegExp(r'^[A-Za-z0-9._:-]+$').hasMatch(normalized)) {
    return normalized;
  }
  return sha256.convert(utf8.encode(source)).toString();
}

String formatCareCalendarDay(DateTime? day, {DateTime? now}) {
  final selected =
      day ?? (now ?? DateTime.now()).toUtc().add(const Duration(hours: 8));
  String twoDigits(int value) => value.toString().padLeft(2, '0');
  return '${selected.year.toString().padLeft(4, '0')}-'
      '${twoDigits(selected.month)}-${twoDigits(selected.day)}';
}
