part of 'api_client.dart';

abstract interface class CardiovascularModelApi {
  Future<CardiovascularModelReply> analyzeCardiovascularTrends(
    Session expected,
    CardiovascularModelInput input,
    String locale,
  );
}

abstract interface class GlobalAccountApi {
  Future<GlobalAuthCapabilities> getAuthCapabilities();
  Future<Map<String, Object?>> getGlobalLegalDocument(String path);
  Future<VerificationChallenge> requestVerification({
    required GlobalAccountIdentity identity,
    required String purpose,
    required String locale,
  });
  Future<Session> registerWithoutVerification({
    required GlobalAccountIdentity identity,
    required String password,
    required String locale,
    required String consentVersion,
    bool ageConfirmed = false,
    String? nickname,
  });
  Future<Session> completeVerification({
    required String challengeId,
    required String code,
    required String password,
    required bool resetPassword,
    required String locale,
    bool ageConfirmed = false,
    String? nickname,
    String? consentVersion,
    Map<String, String> analysisConsentVersions = const {},
  });
}

/// Native, server-signed commerce payments retain UUID order identifiers.
abstract interface class GlobalShopPaymentApi {
  Future<Map<String, Object?>> getShopWebCapabilities();

  Future<Map<String, Object?>> createGlobalShopPayment({
    required String orderId,
    required String channel,
    required String platform,
    required String idempotencyKey,
  });
}

abstract interface class GlobalCodeAuthApi {
  Future<Session> loginWithPassword({
    required GlobalAccountIdentity identity,
    required String password,
    required String consentVersion,
    required String locale,
  });
  Future<VerificationChallenge> requestLoginCode({
    required GlobalAccountIdentity identity,
    required String locale,
  });
  Future<Session> loginWithCode({
    required GlobalAccountIdentity identity,
    required String challengeId,
    required String code,
    required String consentVersion,
    required String locale,
    bool ageConfirmed = false,
  });
}

class GlobalWechatLoginResult {
  const GlobalWechatLoginResult._({this.session, this.binding});

  final Session? session;
  final GlobalWechatPhoneBinding? binding;

  factory GlobalWechatLoginResult.authenticated(Session session) =>
      GlobalWechatLoginResult._(session: session);

  factory GlobalWechatLoginResult.requiresPhone(
    GlobalWechatPhoneBinding binding,
  ) => GlobalWechatLoginResult._(binding: binding);
}

abstract interface class GlobalWechatAuthApi {
  Future<GlobalWechatLoginResult> loginGlobalWithWechat({
    required String code,
    required String state,
    required String platform,
    required String consentVersion,
    required String locale,
    bool ageConfirmed = false,
  });
  Future<VerificationChallenge> requestGlobalWechatPhoneCode({
    required GlobalWechatPhoneBinding binding,
    required GlobalAccountIdentity identity,
    required String consentVersion,
    required String locale,
  });
  Future<Session> bindGlobalWechatPhone({
    required GlobalWechatPhoneBinding binding,
    required VerificationChallenge challenge,
    required String code,
    required String consentVersion,
    required String locale,
    bool ageConfirmed = false,
  });
}

abstract interface class GlobalCareRangeApi {
  Future<List<Map<String, Object?>>> globalCareRecordsRange(
    String id,
    String metric,
    DateTime start,
    DateTime end,
  );
}

abstract interface class GlobalCareApi {
  Future<List<GlobalCareRelationship>> globalCareRelationships();
  Future<void> globalInviteCare(String identifier);
  Future<void> globalRespondCare(String id, bool accepted);
  Future<void> globalShareCare(String id, Set<String> metrics);
  Future<void> globalRevokeCare(String id);
  Future<List<Map<String, Object?>>> globalCareRecords(
    String id,
    String metric,
    DateTime day,
  );
}

/// Additive server contract; legacy contact-only adapters remain compatible.
abstract interface class GlobalCareMemberInviteApi {
  Future<void> globalInviteCareByMemberNo(String memberNo);
}

abstract interface class GlobalContentApi {
  Future<List<Map<String, Object?>>> getGlobalArticleCategories();
  Future<List<Map<String, Object?>>> getGlobalArticles({
    String? categoryId,
    int page = 1,
  });
  Future<Map<String, Object?>> getGlobalArticle(String id);
}

abstract interface class GlobalSupportApi {
  Future<Map<String, Object?>> getGlobalSupportConfig();
  Future<Map<String, Object?>> getGlobalSportMapConfig();
  Future<Uint8List> loadGlobalSportRouteMap(List<SportRoutePoint> points);
}

abstract interface class SayRingAppDisplayApi {
  Future<bool> getSayRingHideAi();
}

abstract interface class SayRingReadOnlyHealthApi {
  Future<ReadOnlyHealthFeatureSnapshot> getReadOnlyHealthFeatures();
}

abstract interface class SayRingU19HealthApi {
  Future<U19HealthSnapshot> getU19HealthFeatures();
}

abstract interface class SayRingModuleVisibilityApi {
  Future<ModuleVisibilitySnapshot> getModuleVisibility();
}

/// International commerce contract. Product, cart, address and order IDs stay
/// opaque strings; amounts retain the server-provided currency metadata.
abstract interface class GlobalCommerceApi {
  Future<Map<String, Object?>> getGlobalCommerceCapabilities();
  Future<Map<String, Object?>> getGlobalShopProducts({
    String? keyword,
    String? categoryId,
    int page = 1,
  });
  Future<Map<String, Object?>> getGlobalShopProduct(String id);
  Future<Map<String, Object?>> getGlobalShopCart();
  Future<Map<String, Object?>> putGlobalShopCartItem({
    required String skuId,
    required int quantity,
    bool selected = true,
    String mode = 'set',
  });
  Future<Map<String, Object?>> deleteGlobalShopCartItem(String id);
  Future<List<Map<String, Object?>>> getGlobalShopAddresses();
  Future<Map<String, Object?>> getGlobalShopAddress(String id);
  Future<Map<String, Object?>> saveGlobalShopAddress(
    Map<String, Object?> address, {
    String? id,
  });
  Future<void> deleteGlobalShopAddress(String id);
  Future<Map<String, Object?>> previewGlobalShopOrder({
    required String addressId,
    required List<Map<String, Object?>> items,
    String? couponClaimId,
    int pointCents = 0,
    String buyerRemark = '',
  });
  Future<Map<String, Object?>> createGlobalShopOrder({
    required String addressId,
    required List<Map<String, Object?>> items,
    required String expectedQuote,
    required String idempotencyKey,
    String? couponClaimId,
    int pointCents = 0,
    String buyerRemark = '',
  });
  Future<List<Map<String, Object?>>> getGlobalShopOrders({
    String? status,
    String? group,
  });
  Future<Map<String, Object?>> getGlobalShopOrder(String id);
  Future<void> cancelGlobalShopOrder(String id);
  Future<void> confirmGlobalShopOrderReceipt(String id);
  Future<List<Map<String, Object?>>> getGlobalShopOrderLogistics(String id);
  Future<Map<String, Object?>> previewGlobalShopAfterSale({
    required String orderId,
    required Map<String, Object?> input,
  });
  Future<Map<String, Object?>> createGlobalShopAfterSale({
    required String orderId,
    required Map<String, Object?> input,
  });
  Future<Map<String, Object?>> getGlobalShopEvidenceCapabilities();
  Future<Map<String, Object?>> uploadGlobalShopEvidence(
    String filePath, {
    void Function(double progress)? onProgress,
  });
  Future<Uint8List> loadGlobalShopEvidence(String id);
  Future<Map<String, Object?>> submitGlobalShopReturnLogistics({
    required String orderId,
    required String saleId,
    required Map<String, Object?> input,
  });
  Future<List<Map<String, Object?>>> getGlobalShopFavorites();
  Future<void> setGlobalShopFavorite(String productId, bool enabled);
  Future<List<Map<String, Object?>>> getGlobalShopCoupons();
  Future<Map<String, Object?>> getGlobalShopAvailableCoupons({int page = 1});
  Future<Map<String, Object?>> claimGlobalShopCoupon(String id);
  Future<Map<String, Object?>> claimGlobalShopCouponCode(String code);
  Future<Map<String, Object?>> getGlobalShopPoints({int page = 1});
  Future<Map<String, Object?>> createGlobalShopReview({
    required String orderItemId,
    required int rating,
    required String content,
  });
}

/// International transport. Only the deployed App V2 route family is accepted;
/// no legacy endpoint or credential fallback exists.
class GlobalSaydianApiClient extends SaydianApiClient
    with GlobalHealthApi, OnlineSupportTransport, RingExperienceTransport
    implements
        CycleRemote,
        SyncDiagnosticsApi,
        SyncDiagnosticsVersionsApi,
        FirstConnectionDiagnosticsApi,
        GlobalAccountApi,
        GlobalCodeAuthApi,
        GlobalWechatAuthApi,
        GlobalCareApi,
        GlobalCareMemberInviteApi,
        GlobalCareRangeApi,
        GlobalContentApi,
        CardiovascularModelApi,
        GlobalSupportApi,
        SaydianAvatarProfileApi,
        SaydianDeviceBindingApi,
        SayRingFirstBindingApi,
        SayRingBindingHistoryApi,
        SayRingBindingDecisionApi,
        SayRingAppDisplayApi,
        SayRingReadOnlyHealthApi,
        SayRingU19HealthApi,
        SayRingModuleVisibilityApi,
        GlobalCommerceApi,
        GlobalShopPaymentApi,
        CloudHealthRecordReader {
  Future<http.Response> _syncDiagnosticRequest(
    Session expected, {
    Map<String, Object?>? report,
    bool beginFirstConnection = false,
  }) async {
    // Diagnostics must never rotate credentials or sign the user out while a
    // foreground measurement/upload is using the normal authorization flow.
    final requestSession = await _vault.readSession();
    if (requestSession == null ||
        _stableSessionAccountKey(requestSession) !=
            _stableSessionAccountKey(expected)) {
      throw const ApiException(
        'Account changed.',
        code: 'STALE_DEVICE_SESSION',
      );
    }
    return _performRequest(
      () => report == null
          ? _client
                .get(
                  _uri('/api/saydian-app/v2/support/sync-diagnostics/config', {
                    'product': 'say-ring',
                  }),
                  headers: _authorizationHeaders(requestSession),
                )
                .timeout(const Duration(seconds: 5))
          : _client
                .post(
                  _uri(
                    beginFirstConnection
                        ? '/api/saydian-app/v2/support/sync-diagnostics/first-connection'
                        : '/api/saydian-app/v2/support/sync-diagnostics',
                  ),
                  headers: {
                    ..._authorizationHeaders(requestSession),
                    'Content-Type': 'application/json',
                  },
                  body: jsonEncode(report),
                )
                .timeout(const Duration(seconds: 8)),
    );
  }

  @override
  Future<Map<String, Object?>> beginFirstConnectionDiagnostics(
    Session expectedSession,
    String connectionId, {
    String? firstBindingOperationId,
  }) async {
    final uuid = RegExp(
      r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
    );
    if (!uuid.hasMatch(connectionId) ||
        (firstBindingOperationId != null &&
            !uuid.hasMatch(firstBindingOperationId))) {
      throw const ApiException('首次连接摘要标识无效');
    }
    final data = _data(
      _decode(
        await _syncDiagnosticRequest(
          expectedSession,
          beginFirstConnection: true,
          report: {
            'product': 'say-ring',
            'connectionId': connectionId,
            'firstBindingOperationId': ?firstBindingOperationId,
          },
        ),
      ),
    );
    if (data['connectionId'] != connectionId || data['accepted'] is! bool) {
      throw const ApiException('首次连接摘要资格暂未确认');
    }
    return data;
  }

  @override
  Future<bool> supportsSyncDiagnostics(Session expectedSession) async =>
      await syncDiagnosticSchema(expectedSession) >= 1;

  @override
  Future<int> syncDiagnosticSchema(Session expectedSession) async {
    try {
      final data = _data(
        _decode(await _syncDiagnosticRequest(expectedSession)),
      );
      if (data['schemaVersion'] != 1 ||
          data['product'] != 'say-ring' ||
          data['supported'] != true) {
        return 0;
      }
      final versions = data['acceptedSchemaVersions'];
      return versions is List && versions.contains(3)
          ? 3
          : versions is List && versions.contains(2)
          ? 2
          : 1;
    } on ApiException catch (error) {
      if (error.statusCode == 404 || error.statusCode == 405) return 0;
      rethrow;
    }
  }

  @override
  Future<Map<String, Object?>> submitSyncDiagnostics(
    Session expectedSession,
    Map<String, Object?> report,
  ) async {
    if (!isBoundedDiagnosticReport(report)) throw const ApiException('诊断摘要无效');
    final data = _data(
      _decode(await _syncDiagnosticRequest(expectedSession, report: report)),
    );
    if (data['reportId'] != report['reportId'] || data['accepted'] is! bool) {
      throw const ApiException('诊断提交结果暂未确认');
    }
    return data;
  }

  @override
  Future<Map<String, Object?>> cycleRequest(
    String owner,
    String method,
    String path, {
    Map<String, Object?> body = const {},
  }) async {
    final endpoint =
        '/api/saydian-app/v2/health/cycle/$path${path.contains('?') ? '&' : '?'}owner=$owner';
    final response = method == 'GET'
        ? await _authorizedGet(endpoint)
        : await _authorizedPostJson(endpoint, {...body, 'ownerHash': owner});
    return _data(_decode(response));
  }

  GlobalSaydianApiClient(
    super.vault, {
    http.Client? client,
    Uri? baseUri,
    String Function()? locale,
    this.healthReleasePolicy = const WellnessReleasePolicy(),
    this.healthUploadPolicyOverride,
    this.healthReadPolicyOverride,
    this.moduleVisibilityScopeIos = false,
    this.moduleVisibilityPlatform,
  }) : _locale = locale ?? (() => 'en'),
       super(
         baseUri: GlobalEnvironment.apiOrigin(baseUri),
         client: _GlobalHttpClient(
           client ?? http.Client(),
           GlobalEnvironment.apiOrigin(baseUri),
         ),
       );

  @override
  final String Function() _locale;
  final bool moduleVisibilityScopeIos;
  final String? moduleVisibilityPlatform;
  String? get _modulePlatform =>
      moduleVisibilityPlatform ?? (moduleVisibilityScopeIos ? 'ios' : null);
  @override
  final WellnessReleasePolicy healthReleasePolicy;
  final WellnessReleasePolicy? healthUploadPolicyOverride;
  @override
  WellnessReleasePolicy get healthUploadPolicy =>
      healthUploadPolicyOverride ??
      // Retain an explicitly restricted legacy ceiling. Production supplies
      // the approved cloud policy separately from display/manual permissions.
      (healthReleasePolicy.enabled
          ? healthReleasePolicy
          : const HealthCloudUploadPolicy(preserveActivityPayload: true));
  final WellnessReleasePolicy? healthReadPolicyOverride;
  @override
  WellnessReleasePolicy get healthReadPolicy =>
      healthReadPolicyOverride ?? healthReleasePolicy;

  @override
  Future<void> reportDeviceConnection({
    required Session expectedSession,
    required String deviceId,
    required String vendor,
    required String model,
    required String displayName,
    String? firmware,
    String? macAddress,
    List<String> capabilities = const [],
  }) async {
    await _reportRingConnection(
      expectedSession: expectedSession,
      deviceId: deviceId,
      vendor: vendor,
      model: model,
      displayName: displayName,
      firmware: firmware,
      macAddress: macAddress,
      capabilities: capabilities,
    );
  }

  @override
  Future<bool> reportFirstRingBinding({
    required Session expectedSession,
    required String deviceId,
    required String vendor,
    required String model,
    required String displayName,
    String? firmware,
    String? macAddress,
    List<String> capabilities = const [],
  }) async {
    final data = await _reportRingConnection(
      expectedSession: expectedSession,
      deviceId: deviceId,
      vendor: vendor,
      model: model,
      displayName: displayName,
      firmware: firmware,
      macAddress: macAddress,
      capabilities: capabilities,
      initializeFirstBinding: true,
    );
    final decision = _data(data)['firstBindingInitialization'];
    if (decision is! Map ||
        decision['product'] != 'say-ring' ||
        decision['deviceId'] != deviceId.trim() ||
        decision['shouldClear'] is! bool) {
      throw const ApiException('首次绑定记录暂时无法确认，未清空戒指数据');
    }
    return decision['shouldClear'] == true;
  }

  @override
  Future<bool> hasPriorBindingBeforeDevice({
    required Session expectedSession,
    required String deviceId,
  }) async {
    final id = deviceId.trim();
    if (id.isEmpty) throw const ApiException('No ring selected.');
    final owner = _stableSessionAccountKey(expectedSession);
    final body = _data(
      _decode(
        await _withAuthorizationRetry((requestSession) {
          if (_stableSessionAccountKey(requestSession) != owner) {
            throw const ApiException(
              'Account changed.',
              code: 'STALE_DEVICE_SESSION',
            );
          }
          return _performRequest(
            () => _client.get(
              _uri('/api/saydian-app/v2/devices/binding-history-status', {
                'product': 'say-ring',
                'deviceId': id,
              }),
              headers: _authorizationHeaders(requestSession),
            ),
          );
        }),
      ),
    );
    if (body['product'] != 'say-ring' ||
        body['deviceId'] != id ||
        body['priorBindingConfirmed'] is! bool) {
      throw const ApiException('Binding history is unconfirmed.');
    }
    return body['priorBindingConfirmed'] == true;
  }

  @override
  Future<RingBindingDecisionStatus> readRingBindingDecision({
    required Session expectedSession,
    required String deviceId,
    required String operationId,
  }) async {
    final id = deviceId.trim();
    if (id.isEmpty || !isValidRingInitializationOperationId(operationId)) {
      throw const ApiException('Invalid ring decision request.');
    }
    final owner = _stableSessionAccountKey(expectedSession);
    final body = _data(
      _decode(
        await _withAuthorizationRetry((requestSession) {
          if (_stableSessionAccountKey(requestSession) != owner) {
            throw const ApiException(
              'Account changed.',
              code: 'STALE_DEVICE_SESSION',
            );
          }
          return _performRequest(
            () => _client.get(
              _uri(
                '/api/saydian-app/v2/devices/binding-initialization-status',
                {
                  'product': 'say-ring',
                  'deviceId': id,
                  'operationId': operationId,
                },
              ),
              headers: _authorizationHeaders(requestSession),
            ),
          );
        }),
      ),
    );
    if (body['product'] != 'say-ring' ||
        body['deviceId'] != id ||
        body['operationId'] != operationId) {
      throw const ApiException('Binding decision is unconfirmed.');
    }
    return switch (body['decision']) {
      'preserve' => RingBindingDecisionStatus.preserve,
      'clear-issued' => RingBindingDecisionStatus.clearIssued,
      'not-found' => RingBindingDecisionStatus.notFound,
      _ => throw const ApiException('Binding decision is unconfirmed.'),
    };
  }

  @override
  Future<bool> reportFirstRingBindingDecision({
    required Session expectedSession,
    required String deviceId,
    required String operationId,
    required String vendor,
    required String model,
    required String displayName,
    String? firmware,
    String? macAddress,
    List<String> capabilities = const [],
  }) async {
    if (!isValidRingInitializationOperationId(operationId)) {
      throw const ApiException('Invalid ring decision request.');
    }
    final body = _data(
      await _reportRingConnection(
        expectedSession: expectedSession,
        deviceId: deviceId,
        vendor: vendor,
        model: model,
        displayName: displayName,
        firmware: firmware,
        macAddress: macAddress,
        capabilities: capabilities,
        initializeFirstBinding: true,
        initializationOperationId: operationId,
      ),
    );
    final decision = body['firstBindingInitialization'];
    if (decision is! Map ||
        decision['product'] != 'say-ring' ||
        decision['deviceId'] != deviceId.trim() ||
        decision['operationId'] != operationId ||
        decision['shouldClear'] is! bool) {
      throw const ApiException('Binding decision is unconfirmed.');
    }
    return decision['shouldClear'] == true;
  }

  Future<Map<String, Object?>> _reportRingConnection({
    required Session expectedSession,
    required String deviceId,
    required String vendor,
    required String model,
    required String displayName,
    String? firmware,
    String? macAddress,
    List<String> capabilities = const [],
    bool initializeFirstBinding = false,
    String? initializationOperationId,
  }) async {
    final normalizedId = deviceId.trim();
    final normalizedVendor = vendor.trim();
    final normalizedModel = model.trim();
    final normalizedName = displayName.trim();
    if ([
      normalizedId,
      normalizedVendor,
      normalizedModel,
      normalizedName,
    ].any((value) => value.isEmpty)) {
      throw const ApiException('Device information is incomplete.');
    }
    final normalizedCapabilities = capabilities
        .map((value) => value.trim())
        .where((value) => value.isNotEmpty)
        .toSet()
        .toList(growable: false);
    if (normalizedCapabilities.length > 200) {
      throw const ApiException('Too many device capabilities.');
    }
    final normalizedFirmware = firmware?.trim();
    final normalizedMac = macAddress?.trim().toUpperCase();
    if (normalizedMac?.isNotEmpty == true &&
        !RegExp(r'^(?:[0-9A-F]{2}:){5}[0-9A-F]{2}$').hasMatch(normalizedMac!)) {
      throw const ApiException('Invalid hardware MAC address.');
    }
    final owner = _stableSessionAccountKey(expectedSession);
    return _decode(
      await _withAuthorizationRetry((requestSession) {
        if (_stableSessionAccountKey(requestSession) != owner) {
          throw const ApiException(
            'Account changed.',
            code: 'STALE_DEVICE_SESSION',
          );
        }
        return _performRequest(
          () => _client.post(
            _uri(
              initializationOperationId == null
                  ? '/api/saydian-app/v2/devices'
                  : '/api/saydian-app/v2/devices/first-binding-decision',
            ),
            headers: {
              ..._authorizationHeaders(requestSession),
              'Content-Type': 'application/json',
            },
            body: jsonEncode({
              'deviceId': normalizedId,
              'vendor': normalizedVendor,
              'model': normalizedModel,
              'displayName': normalizedName,
              if (normalizedFirmware?.isNotEmpty ?? false)
                'firmware': normalizedFirmware,
              if (normalizedMac?.isNotEmpty ?? false)
                'macAddress': normalizedMac,
              'capabilities': normalizedCapabilities,
              if (initializeFirstBinding) ...{
                'product': 'say-ring',
                'initializeFirstBinding': true,
                'initializationOperationId': ?initializationOperationId,
              },
            }),
          ),
        );
      }),
    );
  }

  @override
  Future<bool> getSayRingHideAi() async {
    final data = await _globalPublic('support/app-display?product=say-ring');
    if (data['product'] != 'say-ring' || data['hideAi'] is! bool) {
      throw const ApiException('页面配置暂时无法读取');
    }
    if (data['sleepAiEnabled'] != null && data['sleepAiEnabled'] is! bool) {
      throw const ApiException('睡眠分析配置暂时无法读取');
    }
    _sleepAiEnabled = data['sleepAiEnabled'] == true;
    return data['hideAi'] as bool;
  }

  @override
  Future<ReadOnlyHealthFeatureSnapshot> getReadOnlyHealthFeatures() async {
    final data = await _ringIosDisplay();
    try {
      return ReadOnlyHealthFeatureSnapshot.fromMap(data);
    } on FormatException {
      throw const ApiException('健康数据配置暂时无法读取');
    }
  }

  @override
  Future<U19HealthSnapshot> getU19HealthFeatures() async =>
      U19HealthSnapshot.fromMap(await _ringIosDisplay());

  Future<Map<String, Object?>>? _ringIosDisplayPending;
  Future<Map<String, Object?>> _ringIosDisplay() {
    return _ringIosDisplayPending ??= _globalPublic(
      'support/app-display?product=say-ring&platform=ios',
    ).whenComplete(() => _ringIosDisplayPending = null);
  }

  @override
  Future<ModuleVisibilitySnapshot> getModuleVisibility() async {
    final platform = _modulePlatform ?? 'ios';
    final data = platform == 'ios'
        ? await _ringIosDisplay()
        : await _globalPublic(
            'support/app-display?product=say-ring&platform=$platform',
          );
    return ModuleVisibilitySnapshot.fromMap(data, expectedPlatform: platform);
  }

  String _moduleReadPath(String route) {
    final platform = _modulePlatform;
    if (platform == null) return route;
    final uri = Uri.parse(route);
    return uri
        .replace(
          queryParameters: {
            ...uri.queryParameters,
            'product': 'say-ring',
            'platform': platform,
          },
        )
        .toString();
  }

  bool _sleepAiEnabled = false;
  @override
  bool get sleepAiEnabled => _sleepAiEnabled;

  @override
  Future<Map<String, Object?>> getGlobalSupportConfig() =>
      _globalPublic('support/config');

  @override
  Future<Map<String, Object?>> getGlobalSportMapConfig() =>
      _globalPublic('support/sport-map-config');

  @override
  Future<Uint8List> loadGlobalSportRouteMap(
    List<SportRoutePoint> points,
  ) async {
    if (points.isEmpty) throw const ApiException('正在获取运动位置');
    // The existing renderer requires a pair. Repeating a single centre only
    // requests its base map; never add this rendering pair to the saved route
    // or use it to calculate distance, pace or a second location observation.
    final renderPoints = points.length == 1
        ? [points.single, points.single]
        : points;
    final sampled = renderPoints.length <= 80
        ? renderPoints
        : List<SportRoutePoint>.generate(
            80,
            (index) =>
                renderPoints[(index * (renderPoints.length - 1) / 79).round()],
          );
    final response = await _authorizedPostJsonWithTimeout(
      '/api/saydian-app/v2/support/sport-route-map',
      {
        'points': [
          for (final point in sampled)
            {'latitude': point.latitude, 'longitude': point.longitude},
        ],
      },
      const Duration(seconds: 28),
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      _decode(response);
    }
    final type = (response.headers['content-type'] ?? '')
        .split(';')
        .first
        .trim()
        .toLowerCase();
    if (!const {'image/png', 'image/jpeg'}.contains(type) ||
        response.bodyBytes.isEmpty ||
        response.bodyBytes.length > 2 * 1024 * 1024) {
      throw const ApiException('运动地图图片无效');
    }
    return Uint8List.fromList(response.bodyBytes);
  }

  @override
  List<Map<String, Object?>> _list(Map<String, Object?> payload) {
    final data = payload['data'];
    final values = data is List
        ? data
        : data is Map
        ? (data['items'] ?? data['list'])
        : null;
    if (values is! List) {
      throw const ApiException('Unable to read this list. Please try again.');
    }
    return values
        .whereType<Map>()
        .map((row) => row.map((key, value) => MapEntry('$key', value)))
        .toList();
  }

  Future<Map<String, Object?>> _publicContent(
    String path, [
    Map<String, String>? query,
  ]) async => _decode(
    await _performRequest(
      () => _client.get(
        _uri('/api/saydian-app/v2/content/$path', {
          'locale': _locale(),
          ...?query,
          if (_modulePlatform != null) ...{
            'product': 'say-ring',
            'platform': _modulePlatform!,
          },
        }),
        headers: {'Accept-Language': _locale()},
      ),
    ),
  );

  @override
  Future<List<Map<String, Object?>>> getGlobalArticleCategories() async =>
      _list(await _publicContent('categories'));

  @override
  Future<List<Map<String, Object?>>> getGlobalArticles({
    String? categoryId,
    int page = 1,
  }) async =>
      _list(
            await _publicContent('articles', {
              'categoryId': ?categoryId,
              'page': '$page',
              'pageSize': '30',
            }),
          )
          .map(
            (row) => <String, Object?>{
              ...row,
              'cover': _absoluteMediaUrl('${row['coverUrl'] ?? ''}'),
            },
          )
          .toList();

  @override
  Future<Map<String, Object?>> getGlobalArticle(String id) async {
    if (id.trim().isEmpty) throw const ApiException('Choose an article first.');
    final data = _data(
      await _publicContent('articles/${Uri.encodeComponent(id)}'),
    );
    return {
      ...data,
      'cover': _absoluteMediaUrl('${data['coverUrl'] ?? ''}'),
      'content': data['contentHtml'],
    };
  }

  @override
  Future<List<Map<String, Object?>>> getArticles() => getGlobalArticles();

  @override
  Future<List<Map<String, Object?>>> getAiMessages({
    required int app,
    int page = 1,
  }) async {
    final conversationId = 'saydian-global-$app';
    final conversations = _list(
      _decode(
        await _authorizedGet('/api/saydian-app/v2/ai/messages', {
          'sessionId': conversationId,
        }),
      ),
    );
    final rows = <Map<String, Object?>>[];
    for (final conversation in conversations) {
      final messages = conversation['messages'];
      if (messages is! List) continue;
      for (final message in messages.whereType<Map>()) {
        rows.add({
          ...message.cast<String, Object?>(),
          'message': message['content'],
          'my': message['role'] == 'user' ? 1 : 0,
          'session_id': conversationId,
        });
      }
    }
    // Legacy controller expects newest first, then reverses for display.
    return rows.reversed.toList();
  }

  @override
  Future<Map<String, Object?>> sendAiMessage({
    required int app,
    required String message,
    String? sessionId,
  }) async {
    final conversationId = sessionId?.isNotEmpty == true
        ? sessionId!
        : 'saydian-global-$app';
    final data = _data(
      _decode(
        await _authorizedPostJsonWithTimeout(
          '/api/saydian-app/v2/ai/messages',
          {
            'content': message.trim(),
            'sessionId': conversationId,
            'locale': _locale(),
          },
          SaydianApiClient._aiReplyTimeout,
        ),
      ),
    );
    return {
      ...data,
      'message': data['content'],
      'my': 0,
      'session_id': conversationId,
    };
  }

  // Reuse the deployed configured model, in a dedicated session separate from chat.
  // The only permitted question is built from the bounded trend evidence above.
  @override
  Future<CardiovascularModelReply> analyzeCardiovascularTrends(
    Session expected,
    CardiovascularModelInput input,
    String locale,
  ) async {
    final owner = _stableSessionAccountKey(expected);
    final response = await _withAuthorizationRetry((session) async {
      if (_stableSessionAccountKey(session) != owner) {
        throw const ApiException('账号已变化，请重新打开');
      }
      final request =
          http.Request('POST', _uri('/api/saydian-app/v2/ai/messages'))
            ..followRedirects = false
            ..headers.addAll({
              ..._authorizationHeaders(session),
              'Content-Type': 'application/json',
            })
            ..body = jsonEncode({
              'content': input.prompt(locale),
              'sessionId': 'say-ring-cardio-trends-v1',
              'locale': locale,
            });
      return _performRequest(
        () async => http.Response.fromStream(await _client.send(request)),
        timeout: SaydianApiClient._aiReplyTimeout,
      );
    });
    await _checkCareRequestOwner(owner);
    final reply = _data(_decode(response));
    if (reply['role'] != 'assistant' ||
        reply['id'] is! String ||
        (reply['id'] as String).trim().isEmpty ||
        reply['content'] is! String) {
      throw const ApiException(
        '趋势解读暂未返回',
        code: 'AI_PROVIDER_INVALID_RESPONSE',
      );
    }
    try {
      return CardiovascularModelReply.parse(
        reply['content'] as String,
        input,
        locale,
      );
    } on FormatException {
      throw const ApiException(
        '趋势解读暂未返回',
        code: 'AI_PROVIDER_INVALID_RESPONSE',
      );
    }
  }

  @override
  Future<String> submitFeedback({
    required String category,
    required String content,
    String contact = '',
  }) async {
    final data = _data(
      _decode(
        await _authorizedPostJson('/api/saydian-app/v2/support/feedback', {
          'category': category,
          'content': content,
          'contact': contact,
        }),
      ),
    );
    final id = data['id'];
    if (id is! String || id.isEmpty) {
      throw const ApiException('Unable to send feedback. Please try again.');
    }
    return id;
  }

  String _carePath(String id, [String suffix = '']) {
    if (id.trim().isEmpty) {
      throw const ApiException('No care member was selected.');
    }
    return '/api/saydian-app/v2/care/relationships/${Uri.encodeComponent(id)}$suffix';
  }

  Future<List<Map<String, Object?>>> _globalRelationships() async => _list(
    _decode(await _authorizedGet('/api/saydian-app/v2/care/relationships')),
  );

  @override
  Future<List<GlobalCareRelationship>> globalCareRelationships() async =>
      (await _globalRelationships())
          .map(GlobalCareRelationship.fromJson)
          .toList(growable: false);

  @override
  Future<List<Map<String, Object?>>> getCareMembers() async =>
      (await _globalRelationships())
          .where(
            (row) => row['status'] == 'active' && row['direction'] == 'sent',
          )
          .map(
            (row) => <String, Object?>{
              ...row,
              'member_id': row['recipientMemberId'],
              'nickname': row['recipient'] is Map
                  ? (row['recipient'] as Map)['nickname']
                  : null,
            },
          )
          .toList();

  @override
  Future<List<Map<String, Object?>>> getCareInvitations() async =>
      (await _globalRelationships())
          .where((row) => row['direction'] == 'received')
          .map(
            (row) => <String, Object?>{
              ...row,
              'examine_status': switch (row['status']) {
                'pending' => 0,
                'active' => 1,
                _ => 2,
              },
            },
          )
          .toList();

  @override
  Future<void> globalInviteCare(String identifier) async {
    final identity = GlobalAccountIdentity.parse(identifier);
    final owner = _stableSessionAccountKey(await _requiredSession());
    _decode(
      await _authorizedCareRequest(
        owner,
        '/api/saydian-app/v2/care/invitations',
        const {},
        body: {'identifier': identity.identifier},
      ),
    );
  }

  @override
  Future<void> globalInviteCareByMemberNo(String memberNo) async {
    final target = CareInvitationTarget.memberId(memberNo);
    final owner = _stableSessionAccountKey(await _requiredSession());
    final response = await _authorizedCareRequest(
      owner,
      '/api/saydian-app/v2/care/invitations',
      const {},
      body: target.toJson(),
    );
    final payload = _decode(response);
    // Neutral acceptance is not proof that an account exists or was notified.
    if (response.statusCode != 202 ||
        _data(payload)['invitationSubmitted'] != true) {
      throw const FeatureNotConfiguredException('会员 ID 添加暂不可用');
    }
  }

  @override
  Future<void> globalRespondCare(String id, bool accepted) async {
    _decode(
      await _authorizedPostJson(_carePath(id, '/respond'), {
        'accepted': accepted,
      }),
    );
  }

  @override
  Future<void> globalShareCare(String id, Set<String> metrics) async {
    _decode(
      await _authorizedPostJson(_carePath(id, '/permissions'), {
        'metrics': metrics.toList(),
      }),
    );
  }

  @override
  Future<void> globalRevokeCare(String id) async {
    _decode(await _authorizedDelete(_carePath(id)));
  }

  @override
  Future<List<Map<String, Object?>>> globalCareRecords(
    String id,
    String metric,
    DateTime day,
  ) async {
    final range = globalLocalDayRange(day);
    return globalCareRecordsRange(id, metric, range.from, range.to);
  }

  @override
  Future<List<Map<String, Object?>>> globalCareRecordsRange(
    String id,
    String metric,
    DateTime start,
    DateTime end,
  ) async {
    if (!end.isAfter(start) ||
        end.difference(start) > const Duration(days: 32)) {
      throw const ApiException('Invalid date range', code: 'INVALID_RANGE');
    }
    return _list(
      _decode(
        await _authorizedGet(_carePath(id, '/health'), {
          'metric': metric,
          'from': start.toUtc().toIso8601String(),
          'to': end
              .toUtc()
              .subtract(const Duration(milliseconds: 1))
              .toIso8601String(),
        }),
      ),
    );
  }

  @override
  Uri _uri(String path, [Map<String, String>? query]) {
    try {
      return GlobalEnvironment.resolve(
        _baseUri,
        GlobalEnvironment.deployedPath(path),
        query,
      );
    } on ArgumentError {
      throw const FeatureNotConfiguredException(
        'This feature is not yet available in this region.',
      );
    }
  }

  @override
  Map<String, String> _authorizationHeaders(Session session) => {
    'Authorization': 'Bearer ${session.accessToken}',
    'Accept-Language': _locale(),
  };

  @override
  String _absoluteMediaUrl(String value) => GlobalEnvironment.media(value);

  @override
  Map<String, Object?> _normalizeArticle(Map<String, Object?> article) => {
    ...article,
    if (article['cover'] is String)
      'cover': _absoluteMediaUrl(article['cover'] as String),
  };

  @override
  Map<String, Object?> _decode(http.Response response) {
    try {
      return super._decode(response);
    } on ApiException catch (error) {
      String? key;
      int? upstreamStatus;
      String? providerCode;
      try {
        final json = jsonDecode(response.body);
        if (json is Map && json['errorKey'] is String) {
          key = json['errorKey'] as String;
          final data = json['data'];
          if (data is Map) {
            final status = data['upstreamStatus'];
            if (status is int && status >= 100 && status <= 599) {
              upstreamStatus = status;
            }
            final value = data['providerCode'];
            if (value is String && RegExp(r'^\d{3,6}$').hasMatch(value)) {
              providerCode = value;
            }
          }
        }
      } on FormatException {
        /* Never expose raw upstream responses. */
      }
      if (key != null &&
          RegExp(
            r'^AI_PROVIDER_(AUTH|LIMIT|REJECTED|UNAVAILABLE|TIMEOUT|NETWORK|INVALID_RESPONSE)$',
          ).hasMatch(key)) {
        throw AiProviderApiException(
          'AI service unavailable.',
          statusCode: error.statusCode,
          code: key,
          upstreamStatus: upstreamStatus,
          providerCode: providerCode,
        );
      }
      final locale = _locale().toLowerCase().replaceAll('_', '-');
      final path = response.request?.url.path;
      // A failed password attempt is not an expired signed-in session.
      final signInRequired =
          error.statusCode == 401 &&
          path != null &&
          (!path.contains('/auth/') || path.endsWith('/auth/refresh'));
      final chinese = locale.startsWith('zh');
      final traditional = locale.startsWith('zh-hant') || locale == 'zh-tw';
      final message = signInRequired
          ? chinese
                ? traditional
                      ? '登入已失效，請重新登入後再試'
                      : '登录已失效，请重新登录后重试'
                : 'Your session has expired. Please sign in again.'
          : chinese
          ? traditional
                ? '操作暫時無法完成，請稍後再試'
                : '操作暂时无法完成，请稍后重试'
          : 'This action could not be completed. Please try again.';
      throw ApiException(
        message,
        statusCode: error.statusCode,
        code: key ?? error.code,
      );
    }
  }

  @override
  Future<Map<String, Object?>> getMemberProfile() async {
    final data = _data(
      _decode(await _authorizedGet('/api/saydian-app/v2/members/me')),
    );
    return {
      ...data,
      'head_portrait': _absoluteMediaUrl('${data['avatarUrl'] ?? ''}'),
      'gender': switch (data['gender']) {
        'male' => 1,
        'female' => 2,
        _ => 0,
      },
      'height': data['heightCm'],
      'weight': data['weightKg'],
      'mobile': data['phoneMasked'],
      'email': data['emailMasked'],
    };
  }

  @override
  Future<void> saveMemberProfile({
    required String nickname,
    required int gender,
    required String birthday,
    required double height,
    required double weight,
    String? headPortrait,
  }) async {
    _decode(
      await _authorizedPutJson('/api/saydian-app/v2/members/me', {
        'nickname': nickname.trim(),
        'gender': switch (gender) {
          1 => 'male',
          2 => 'female',
          _ => 'unspecified',
        },
        if (birthday.isNotEmpty) 'birthday': birthday,
        'heightCm': height,
        'weightKg': weight,
        if (headPortrait != null && headPortrait.isNotEmpty)
          'avatarUrl': headPortrait,
        'locale': _locale(),
      }),
    );
  }

  @override
  Future<void> saveAvatarUrl(String avatarUrl) async {
    if (!GlobalEnvironment.allowsFirstPartyResource(Uri.parse(avatarUrl))) {
      throw const ApiException('Invalid avatar URL');
    }
    _decode(
      await _authorizedPutJson('/api/saydian-app/v2/members/me', {
        'avatarUrl': avatarUrl,
      }),
    );
  }

  @override
  Future<Map<String, Object?>> getActivityGoals() async {
    final data = _data(
      _decode(await _authorizedGet('/api/saydian-app/v2/members/me/goals')),
    );
    return {
      'steps': data['steps'],
      'reliang': data['caloriesKcal'],
      'juli': data['distanceMeters'] is num
          ? (data['distanceMeters'] as num) / 1000
          : null,
    };
  }

  @override
  Future<void> saveActivityGoals({
    required int steps,
    required double distance,
    required int calories,
  }) async {
    _decode(
      await _authorizedPutJson('/api/saydian-app/v2/members/me/goals', {
        'steps': steps,
        'distanceMeters': (distance * 1000).round(),
        'caloriesKcal': calories,
      }),
    );
  }

  @override
  Future<String> uploadImage(String filePath) async {
    final response = await _withAuthorizationRetry((session) async {
      final request = http.MultipartRequest(
        'POST',
        _uri('/api/saydian-app/v2/files/say-ring-avatar'),
      )..headers.addAll(_authorizationHeaders(session));
      final extension = filePath.toLowerCase().split('.').last;
      final mime = switch (extension) {
        'jpg' || 'jpeg' => 'jpeg',
        'png' => 'png',
        'webp' => 'webp',
        _ => null,
      };
      if (mime == null) {
        throw const ApiException('Choose a JPG, PNG or WebP image.');
      }
      request.files.add(
        await http.MultipartFile.fromPath(
          'file',
          filePath,
          contentType: http_parser.MediaType('image', mime),
        ),
      );
      return _sendMultipart(request);
    });
    final data = _data(_decode(response));
    final url = _absoluteMediaUrl('${data['url'] ?? ''}');
    if (url.isEmpty) {
      throw const ApiException('Unable to upload the photo. Please try again.');
    }
    return url;
  }

  @override
  Future<bool> registerPushDevice({
    required String installationId,
    required String registrationId,
    required String platform,
    String? appVersion,
    int? buildNumber,
  }) async {
    final data = _data(
      _decode(
        await _authorizedPostJson(
          '/api/saydian-app/v2/notifications/push-installations',
          {
            'installationId': _validatedInstallationId(installationId),
            'registrationId': registrationId,
            'platform': platform,
            'product': GlobalEnvironment.productId,
            'appVersion': appVersion,
            'buildNumber': buildNumber,
            'locale': _locale(),
          },
        ),
      ),
    );
    return data['registered'] == true;
  }

  @override
  Future<bool> unregisterPushDevice({required String installationId}) async {
    final id = _validatedInstallationId(installationId);
    final data = _data(
      _decode(
        await _authorizedDelete(
          '/api/saydian-app/v2/notifications/push-installations/${Uri.encodeComponent(id)}',
        ),
      ),
    );
    return data['unregistered'] == true;
  }

  @override
  Future<int?> getNotificationUnreadCount() async {
    final data = _data(
      _decode(
        await _authorizedGet('/api/saydian-app/v2/notifications/unread-count'),
      ),
    );
    return _notificationCountValue(data['unreadCount'] ?? data['count']);
  }

  @override
  Future<List<Map<String, Object?>>> getNotifications({int page = 1}) async {
    if (page < 1) {
      throw const ApiException(
        'Unable to load messages. Please try again.',
        code: 'INVALID_PAGE',
      );
    }
    final rows = _list(
      _decode(
        await _authorizedGet('/api/saydian-app/v2/notifications', {
          'page': '$page',
          'pageSize': '30',
        }),
      ),
    );
    return rows.map(_globalNotification).toList(growable: false);
  }

  Map<String, Object?> _globalNotification(Map<String, Object?> row) {
    final remoteId = '${row['id'] ?? ''}'.trim();
    final eventId = '${row['eventId'] ?? remoteId}'.trim();
    final type = '${row['type'] ?? 'system'}'.trim().toLowerCase();
    final createdAt = '${row['createdAt'] ?? ''}'.trim();
    if (remoteId.isEmpty || eventId.isEmpty || createdAt.isEmpty) {
      throw const ApiException(
        'Unable to read this message. Please try again.',
        code: 'INVALID_NOTIFICATION_RESPONSE',
      );
    }
    final deepLink = '${row['deepLink'] ?? ''}'.trim();
    final route = RegExp(
      r'^/(?:care/invitations|health/(?:alerts|warnings))/([A-Za-z0-9._:-]+)$',
    ).firstMatch(deepLink);
    final systemEntity = type != 'system'
        ? null
        : ringShareForNotice(eventId, link: deepLink) ??
              (eventId.startsWith('support-reply:')
                  ? supportConversationFromLink(deepLink)
                  : null) ??
              (isRingCareNotice(eventId)
                  ? ringCareRelationshipFromLink(deepLink)
                  : null);
    return <String, Object?>{
      ...row,
      // The imported detail API accepts only numeric legacy IDs. Keep the V2
      // response as the detail source instead of inventing a UUID-to-int API.
      'id': -((remoteId.hashCode & 0x3fffffff) + 1),
      '_localNotification': true,
      '_eventType': switch (type) {
        'care_invitation' => 'careInvitation',
        'health_warning' => 'healthWarning',
        _ => 'system',
      },
      'event_id': eventId,
      'remote_event_id': eventId,
      'entity_id': ?(route?.group(1) ?? systemEntity),
      'content': row['body'],
      'created_at': createdAt,
      'is_read': row['readAt'] != null,
      'kind': type,
    };
  }

  @override
  Future<bool> markNotificationEventRead({required String eventId}) async {
    final normalized = _validatedNotificationEventId(eventId);
    final data = _data(
      _decode(
        await _authorizedPostJson(
          '/api/saydian-app/v2/notifications/${Uri.encodeComponent(normalized)}/read',
          const <String, Object?>{},
        ),
      ),
    );
    return data['read'] == true;
  }

  @override
  Future<Session> loginWithWechat({required String code}) => Future.error(
    const FeatureNotConfiguredException(
      'Sign in with your email address or phone number.',
    ),
  );

  @override
  Future<GlobalWechatLoginResult> loginGlobalWithWechat({
    required String code,
    required String state,
    required String platform,
    required String consentVersion,
    required String locale,
    bool ageConfirmed = false,
  }) async {
    if (!ageConfirmed) {
      throw const ApiException(
        'Confirm that you are at least 14 years old.',
        code: 'minimum_age_confirmation_required',
      );
    }
    final data = await _globalPublic('auth/wechat-login', {
      'product': GlobalEnvironment.productId,
      'code': code,
      'state': state,
      'platform': platform,
      'consentAccepted': true,
      'consentVersion': consentVersion,
      'locale': locale,
      'ageConfirmed': true,
    });
    if (data['requiresPhoneBinding'] == true) {
      return GlobalWechatLoginResult.requiresPhone(
        GlobalWechatPhoneBinding.fromJson(data),
      );
    }
    return GlobalWechatLoginResult.authenticated(_globalSession(data));
  }

  @override
  Future<VerificationChallenge> requestGlobalWechatPhoneCode({
    required GlobalWechatPhoneBinding binding,
    required GlobalAccountIdentity identity,
    required String consentVersion,
    required String locale,
  }) async {
    if (identity.channel != AccountChannel.sms) {
      throw const ApiException(
        'Enter a valid phone number.',
        code: 'INVALID_IDENTIFIER',
      );
    }
    return VerificationChallenge.fromJson(
      await _globalPublic('auth/wechat-phone-code', {
        'product': GlobalEnvironment.productId,
        'bindTicket': binding.ticket,
        'identifier': identity.identifier,
        'consentVersion': consentVersion,
        'locale': locale,
      }),
    );
  }

  @override
  Future<Session> bindGlobalWechatPhone({
    required GlobalWechatPhoneBinding binding,
    required VerificationChallenge challenge,
    required String code,
    required String consentVersion,
    required String locale,
    bool ageConfirmed = false,
  }) async {
    if (!ageConfirmed) {
      throw const ApiException(
        'Confirm that you are at least 14 years old.',
        code: 'minimum_age_confirmation_required',
      );
    }
    return _globalSession(
      await _globalPublic('auth/wechat-bind-phone', {
        'bindTicket': binding.ticket,
        'challengeId': challenge.id,
        'code': code,
        'consentVersion': consentVersion,
        'locale': locale,
        'product': GlobalEnvironment.productId,
        'ageConfirmed': true,
        'wechatProfileProof': binding.profileProof,
      }),
    );
  }

  @override
  Future<Map<String, Object?>> createShopOrder({
    required List<Map<String, int>> items,
    required int addressId,
    String buyerMessage = '',
    num point = 0,
  }) => Future.error(
    const FeatureNotConfiguredException(
      'Shopping is not yet available in this region.',
    ),
  );

  @override
  Future<Map<String, Object?>> createShopPayment({
    required String provider,
    required int orderId,
    required num money,
  }) => Future.error(
    const FeatureNotConfiguredException(
      'Payments are not yet available in this region.',
    ),
  );

  @override
  Future<Map<String, Object?>> getShopHome() =>
      _globalPublic(_moduleReadPath('commerce/home'));

  @override
  Future<Map<String, Object?>> getGlobalCommerceCapabilities() async {
    final response = await _performRequest(
      () => _client.get(
        _uri('/api/saydian-app/v2/commerce/capabilities', {
          'locale': _locale(),
        }),
        headers: {'Accept-Language': _locale()},
      ),
    );
    return _data(_decode(response));
  }

  @override
  Future<Map<String, Object?>> getShopWebCapabilities() async {
    // Only the capability probe is public. The authenticated V2 endpoint
    // below binds a physical order to the current member for both flows.
    final response = await _performRequest(
      () => _client
          .get(_baseUri.resolve(GlobalEnvironment.shopWebCapabilitiesPath))
          .timeout(const Duration(seconds: 5)),
    );
    if (response.statusCode != 200) return const {};
    final body = commerceMap(jsonDecode(utf8.decode(response.bodyBytes)));
    if (body['realm'] != 'global' ||
        commerceMap(body['maintenance'])['readOnly'] != false) {
      return const {};
    }
    return body;
  }

  @override
  Future<Map<String, Object?>> createGlobalShopPayment({
    required String orderId,
    required String channel,
    required String platform,
    required String idempotencyKey,
  }) async {
    final web =
        platform == 'h5' &&
        const {'alipay_wap', 'alipay_page'}.contains(channel);
    if ((!web && !supportsShopChannel(platform, channel)) ||
        idempotencyKey.trim().length < 8 ||
        idempotencyKey.length > 160) {
      throw const ApiException('请重新选择支付方式');
    }
    final response =
        await _authorizedPostJson('/api/saydian-app/v2/billing/payments', {
          'businessType': 'commerce_order',
          'businessId': _requiredGlobalId(orderId, '请选择需要付款的订单'),
          'channel': channel,
          'platform': platform,
          'idempotencyKey': idempotencyKey,
        });
    return _data(_decode(response));
  }

  @override
  Future<Map<String, Object?>> getGlobalShopProducts({
    String? keyword,
    String? categoryId,
    int page = 1,
  }) async {
    if (page < 1) throw const ApiException('Choose a valid page.');
    final query = <String, String>{
      'page': '$page',
      'pageSize': '30',
      'locale': _locale(),
      if (_modulePlatform != null) ...{
        'product': 'say-ring',
        'platform': _modulePlatform!,
      },
      if (keyword?.trim().isNotEmpty == true) 'keyword': keyword!.trim(),
      if (categoryId?.trim().isNotEmpty == true)
        'categoryId': categoryId!.trim(),
    };
    final response = _decode(
      await _performRequest(
        () => _client.get(
          _uri('/api/saydian-app/v2/commerce/products', query),
          headers: {'Accept-Language': _locale()},
        ),
      ),
    );
    final data = _data(response);
    // Reject malformed lists, rather than reporting a broken service as empty.
    _list(response);
    return data;
  }

  @override
  Future<Map<String, Object?>> getGlobalShopProduct(String id) {
    if (id.trim().isEmpty) {
      return Future.error(const ApiException('Choose a product first.'));
    }
    return _globalPublic(
      _moduleReadPath('commerce/products/${Uri.encodeComponent(id)}'),
    );
  }

  String _globalCommercePath(String route) =>
      '/api/saydian-app/v2/commerce/$route';

  Map<String, Object?> _globalOrderInput({
    required String addressId,
    required List<Map<String, Object?>> items,
    String? couponClaimId,
    int pointCents = 0,
    String buyerRemark = '',
    String? expectedQuote,
  }) => {
    'addressId': addressId,
    'items': items,
    'pointCents': pointCents,
    if (couponClaimId?.trim().isNotEmpty == true)
      'couponClaimId': couponClaimId!.trim(),
    if (buyerRemark.trim().isNotEmpty) 'buyerRemark': buyerRemark.trim(),
    'expectedQuote': ?expectedQuote,
  };

  Future<Map<String, Object?>> _globalCommerceMap(
    String method,
    String route, {
    Map<String, String>? query,
    Map<String, Object?> body = const {},
    Map<String, String> headers = const {},
  }) async {
    final path = _globalCommercePath(route);
    final response = switch (method) {
      'GET' => await _authorizedGet(path, query),
      'POST' => await _authorizedPostJson(path, body, headers: headers),
      'PUT' => await _authorizedPutJson(path, body),
      'PATCH' => await _authorizedPatchJson(path, body),
      'DELETE' => await _authorizedDelete(path),
      _ => throw const ApiException('This action is not available.'),
    };
    return _data(_decode(response));
  }

  Future<List<Map<String, Object?>>> _globalCommerceList(
    String route, {
    Map<String, String>? query,
  }) async =>
      _list(_decode(await _authorizedGet(_globalCommercePath(route), query)));

  String _requiredGlobalId(String value, String message) {
    final normalized = value.trim();
    if (normalized.isEmpty || normalized.length > 180) {
      throw ApiException(message);
    }
    return normalized;
  }

  @override
  Future<Map<String, Object?>> getGlobalShopCart() =>
      _globalCommerceMap('GET', 'cart');

  @override
  Future<Map<String, Object?>> putGlobalShopCartItem({
    required String skuId,
    required int quantity,
    bool selected = true,
    String mode = 'set',
  }) {
    final id = _requiredGlobalId(skuId, 'Choose an option first.');
    if (quantity < 1 ||
        quantity > 999 ||
        !{'set', 'increment'}.contains(mode)) {
      return Future.error(const ApiException('Choose a valid quantity.'));
    }
    return _globalCommerceMap(
      'POST',
      'cart/items',
      body: {
        'skuId': id,
        'quantity': quantity,
        'selected': selected,
        'mode': mode,
      },
    );
  }

  @override
  Future<Map<String, Object?>> deleteGlobalShopCartItem(
    String id,
  ) => _globalCommerceMap(
    'DELETE',
    'cart/items/${Uri.encodeComponent(_requiredGlobalId(id, 'Choose a cart item first.'))}',
  );

  @override
  Future<List<Map<String, Object?>>> getGlobalShopAddresses() =>
      _globalCommerceList('addresses');

  @override
  Future<Map<String, Object?>> getGlobalShopAddress(
    String id,
  ) => _globalCommerceMap(
    'GET',
    'addresses/${Uri.encodeComponent(_requiredGlobalId(id, 'Choose an address first.'))}',
  );

  @override
  Future<Map<String, Object?>> saveGlobalShopAddress(
    Map<String, Object?> address, {
    String? id,
  }) => id?.trim().isNotEmpty == true
      ? _globalCommerceMap(
          'PATCH',
          'addresses/${Uri.encodeComponent(_requiredGlobalId(id!, 'Choose an address first.'))}',
          body: address,
        )
      : _globalCommerceMap('POST', 'addresses', body: address);

  @override
  Future<void> deleteGlobalShopAddress(String id) async {
    await _globalCommerceMap(
      'DELETE',
      'addresses/${Uri.encodeComponent(_requiredGlobalId(id, 'Choose an address first.'))}',
    );
  }

  @override
  Future<Map<String, Object?>> previewGlobalShopOrder({
    required String addressId,
    required List<Map<String, Object?>> items,
    String? couponClaimId,
    int pointCents = 0,
    String buyerRemark = '',
  }) => _globalCommerceMap(
    'POST',
    'orders/preview',
    body: _globalOrderInput(
      addressId: _requiredGlobalId(addressId, 'Choose a delivery address.'),
      items: items,
      couponClaimId: couponClaimId,
      pointCents: pointCents,
      buyerRemark: buyerRemark,
    ),
  );

  @override
  Future<Map<String, Object?>> createGlobalShopOrder({
    required String addressId,
    required List<Map<String, Object?>> items,
    required String expectedQuote,
    required String idempotencyKey,
    String? couponClaimId,
    int pointCents = 0,
    String buyerRemark = '',
  }) {
    final quote = expectedQuote.trim();
    final key = idempotencyKey.trim();
    if (!RegExp(r'^q1:[a-f0-9]{64}$').hasMatch(quote)) {
      return Future.error(
        const ApiException('Refresh the order total before placing the order.'),
      );
    }
    if (!RegExp(r'^[A-Za-z0-9_-]{8,128}$').hasMatch(key)) {
      return Future.error(
        const ApiException('Please try placing the order again.'),
      );
    }
    return _globalCommerceMap(
      'POST',
      'orders',
      headers: {'Idempotency-Key': key},
      body: _globalOrderInput(
        addressId: _requiredGlobalId(addressId, 'Choose a delivery address.'),
        items: items,
        couponClaimId: couponClaimId,
        pointCents: pointCents,
        buyerRemark: buyerRemark,
        expectedQuote: quote,
      ),
    );
  }

  @override
  Future<List<Map<String, Object?>>> getGlobalShopOrders({
    String? status,
    String? group,
  }) => _globalCommerceList(
    'orders',
    query: {
      if (status?.trim().isNotEmpty == true) 'status': status!.trim(),
      if (group?.trim().isNotEmpty == true) 'group': group!.trim(),
    },
  );

  @override
  Future<Map<String, Object?>> getGlobalShopOrder(
    String id,
  ) => _globalCommerceMap(
    'GET',
    'orders/${Uri.encodeComponent(_requiredGlobalId(id, 'Choose an order first.'))}',
  );

  @override
  Future<void> cancelGlobalShopOrder(String id) async {
    await _globalCommerceMap(
      'POST',
      'orders/${Uri.encodeComponent(_requiredGlobalId(id, 'Choose an order first.'))}/cancel',
    );
  }

  @override
  Future<void> confirmGlobalShopOrderReceipt(String id) async {
    await _globalCommerceMap(
      'POST',
      'orders/${Uri.encodeComponent(_requiredGlobalId(id, 'Choose an order first.'))}/receipt',
    );
  }

  @override
  Future<List<Map<String, Object?>>> getGlobalShopOrderLogistics(
    String id,
  ) => _globalCommerceList(
    'orders/${Uri.encodeComponent(_requiredGlobalId(id, 'Choose an order first.'))}/logistics',
  );

  @override
  Future<Map<String, Object?>> previewGlobalShopAfterSale({
    required String orderId,
    required Map<String, Object?> input,
  }) => _globalCommerceMap(
    'POST',
    'orders/${Uri.encodeComponent(_requiredGlobalId(orderId, 'Choose an order first.'))}/after-sales/preview',
    body: input,
  );

  @override
  Future<Map<String, Object?>> createGlobalShopAfterSale({
    required String orderId,
    required Map<String, Object?> input,
  }) => _globalCommerceMap(
    'POST',
    'orders/${Uri.encodeComponent(_requiredGlobalId(orderId, 'Choose an order first.'))}/after-sales',
    body: input,
  );

  static const _globalEvidenceContentTypes = <String>{
    'image/jpeg',
    'image/png',
    'image/webp',
  };

  String _requiredGlobalEvidenceId(String value) {
    final normalized = value.trim().toLowerCase();
    if (!RegExp(
      r'^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
    ).hasMatch(normalized)) {
      throw const ApiException('This photo is not available.');
    }
    return normalized;
  }

  @override
  Future<Map<String, Object?>> getGlobalShopEvidenceCapabilities() =>
      _globalCommerceMap('GET', 'after-sale-images/capabilities');

  @override
  Future<Map<String, Object?>> uploadGlobalShopEvidence(
    String filePath, {
    void Function(double progress)? onProgress,
  }) async {
    final normalized = filePath.trim();
    final extension = normalized.toLowerCase().split('.').last;
    final subtype = switch (extension) {
      'jpg' || 'jpeg' => 'jpeg',
      'png' => 'png',
      'webp' => 'webp',
      _ => null,
    };
    if (normalized.isEmpty || subtype == null) {
      throw const ApiException('Choose a JPG, PNG or WebP image.');
    }
    final response = await _withAuthorizationRetry((session) async {
      final multipart = http.MultipartRequest(
        'POST',
        _uri(_globalCommercePath('after-sale-images')),
      )..headers.addAll(_authorizationHeaders(session));
      multipart.files.add(
        await http.MultipartFile.fromPath(
          'file',
          normalized,
          contentType: http_parser.MediaType('image', subtype),
        ),
      );
      final length = multipart.contentLength;
      final body = multipart.finalize();
      final streamed = http.StreamedRequest('POST', multipart.url)
        ..headers.addAll(multipart.headers)
        ..contentLength = length;
      final responseFuture = _performRequest(() => _client.send(streamed));
      var sent = 0;
      try {
        await for (final chunk in body) {
          streamed.sink.add(chunk);
          sent += chunk.length;
          onProgress?.call(length <= 0 ? 0 : sent / length);
        }
      } finally {
        await streamed.sink.close();
      }
      return _performRequest(
        () async => http.Response.fromStream(await responseFuture),
      );
    });
    final data = _data(_decode(response));
    final id = _requiredGlobalEvidenceId('${data['id'] ?? ''}');
    final byteSize = data['byteSize'];
    final contentType = '${data['contentType'] ?? ''}'.toLowerCase();
    final digest = '${data['sha256'] ?? ''}'.toLowerCase();
    if (byteSize is! int ||
        byteSize <= 0 ||
        byteSize > 10 * 1024 * 1024 ||
        !_globalEvidenceContentTypes.contains(contentType) ||
        !RegExp(r'^[0-9a-f]{64}$').hasMatch(digest)) {
      throw const ApiException('The photo upload could not be confirmed.');
    }
    onProgress?.call(1);
    return {
      'id': id,
      'byteSize': byteSize,
      'contentType': contentType,
      'sha256': digest,
    };
  }

  @override
  Future<Uint8List> loadGlobalShopEvidence(String id) async {
    final response = await _authorizedGet(
      _globalCommercePath(
        'after-sale-images/${Uri.encodeComponent(_requiredGlobalEvidenceId(id))}',
      ),
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      _decode(response);
    }
    final contentType = (response.headers['content-type'] ?? '')
        .split(';')
        .first
        .trim()
        .toLowerCase();
    if (!_globalEvidenceContentTypes.contains(contentType) ||
        response.bodyBytes.isEmpty ||
        response.bodyBytes.length > 10 * 1024 * 1024) {
      throw const ApiException('This photo could not be loaded.');
    }
    return Uint8List.fromList(response.bodyBytes);
  }

  @override
  Future<Map<String, Object?>> submitGlobalShopReturnLogistics({
    required String orderId,
    required String saleId,
    required Map<String, Object?> input,
  }) => _globalCommerceMap(
    'POST',
    'orders/${Uri.encodeComponent(_requiredGlobalId(orderId, 'Choose an order first.'))}/after-sales/${Uri.encodeComponent(_requiredGlobalId(saleId, 'Choose an after-sales request first.'))}/return-logistics',
    body: input,
  );

  @override
  Future<List<Map<String, Object?>>> getGlobalShopFavorites() =>
      _globalCommerceList('favorites');

  @override
  Future<void> setGlobalShopFavorite(String productId, bool enabled) async {
    await _globalCommerceMap(
      'PUT',
      'products/${Uri.encodeComponent(_requiredGlobalId(productId, 'Choose a product first.'))}/favorite',
      body: {'enabled': enabled},
    );
  }

  @override
  Future<List<Map<String, Object?>>> getGlobalShopCoupons() =>
      _globalCommerceList('coupons');

  @override
  Future<Map<String, Object?>> getGlobalShopAvailableCoupons({int page = 1}) {
    if (page < 1) {
      return Future.error(const ApiException('Choose a valid page.'));
    }
    return _globalCommerceMap(
      'GET',
      'coupons/available',
      query: {'page': '$page'},
    );
  }

  @override
  Future<Map<String, Object?>> claimGlobalShopCoupon(
    String id,
  ) => _globalCommerceMap(
    'POST',
    'coupons/${Uri.encodeComponent(_requiredGlobalId(id, 'Choose a coupon first.'))}/claim',
  );

  @override
  Future<Map<String, Object?>> claimGlobalShopCouponCode(String code) {
    final normalized = code.trim().toUpperCase();
    if (!RegExp(r'^[A-Z0-9_-]{4,32}$').hasMatch(normalized)) {
      return Future.error(
        const ApiException('Enter a valid coupon code with 4–32 characters.'),
      );
    }
    return _globalCommerceMap(
      'POST',
      'coupons/code/claim',
      body: {'code': normalized},
    );
  }

  @override
  Future<Map<String, Object?>> getGlobalShopPoints({int page = 1}) {
    if (page < 1) {
      return Future.error(const ApiException('Choose a valid page.'));
    }
    return _globalCommerceMap('GET', 'points', query: {'page': '$page'});
  }

  @override
  Future<Map<String, Object?>> createGlobalShopReview({
    required String orderItemId,
    required int rating,
    required String content,
  }) {
    final text = content.trim();
    if (rating < 1 || rating > 5 || text.isEmpty || text.length > 1000) {
      return Future.error(const ApiException('Check your rating and review.'));
    }
    return _globalCommerceMap(
      'POST',
      'reviews',
      body: {
        'orderItemId': _requiredGlobalId(
          orderItemId,
          'Choose an order item first.',
        ),
        'rating': rating,
        'content': text,
        'images': const <String>[],
      },
    );
  }

  // These inherited UI contracts contain integer IDs, domestic address fields
  // or CNY checkout semantics. Do not translate UUIDs into synthetic integers,
  // guess a country/currency, or silently call their former V1 routes.
  Future<T> _unavailableGlobalCommerce<T>() => Future.error(
    const FeatureNotConfiguredException(
      'Shopping is not yet available in this region.',
    ),
  );

  @override
  Future<Map<String, Object?>> getShopProduct(int id) =>
      _unavailableGlobalCommerce();
  @override
  Future<List<Map<String, Object?>>> getOrders({int? status}) =>
      _unavailableGlobalCommerce();
  @override
  Future<Map<String, Object?>> getOrderDetail(int id) =>
      _unavailableGlobalCommerce();
  @override
  Future<List<Map<String, Object?>>> getAddresses() =>
      _unavailableGlobalCommerce();
  @override
  Future<Map<String, Object?>> getAddress(int id) =>
      _unavailableGlobalCommerce();
  @override
  Future<List<Map<String, Object?>>> getOrderExpress(int orderId) =>
      _unavailableGlobalCommerce();
  @override
  Future<List<Map<String, Object?>>> getShopCartItems() =>
      _unavailableGlobalCommerce();
  @override
  Future<List<Map<String, Object?>>> addShopCartItem({
    required int skuId,
    required int quantity,
  }) => _unavailableGlobalCommerce();
  @override
  Future<List<Map<String, Object?>>> updateShopCartItemQuantity({
    required int skuId,
    required int quantity,
  }) => _unavailableGlobalCommerce();
  @override
  Future<List<Map<String, Object?>>> deleteShopCartItems(
    Iterable<int> skuIds,
  ) => _unavailableGlobalCommerce();
  @override
  Future<Map<String, Object?>> previewShopOrder({
    required List<Map<String, int>> items,
  }) => _unavailableGlobalCommerce();
  @override
  Future<void> confirmOrderReceipt(int orderId) => _unavailableGlobalCommerce();
  @override
  Future<void> applyOrderRefund({
    required int orderProductId,
    required int refundType,
    required num amount,
    required String reason,
  }) => _unavailableGlobalCommerce();
  @override
  Future<Map<String, Object?>> saveAddress({
    int? id,
    required String realname,
    required String mobile,
    required String addressDetails,
    required bool isDefault,
    required String region,
    required int provinceId,
    required int cityId,
    required int areaId,
  }) => _unavailableGlobalCommerce();

  Future<Map<String, Object?>> _globalPublic(
    String path, [
    Map<String, Object?>? body,
  ]) async {
    final uri = _uri('/api/saydian-app/v2/$path');
    final headers = {
      'Accept-Language': _locale(),
      'Content-Type': 'application/json',
    };
    final response = await _performRequest(
      () => body == null
          ? _client.get(uri, headers: headers)
          : _client.post(uri, headers: headers, body: jsonEncode(body)),
    );
    return _data(_decode(response));
  }

  Future<Map<String, Object?>> _sharedCodeAuth(
    String path,
    Map<String, Object?> body,
  ) async {
    final response = await _performRequest(
      () => _client.post(
        GlobalEnvironment.resolveSharedCodeAuth(_baseUri, path),
        headers: {
          'Accept-Language': _locale(),
          'Content-Type': 'application/json',
        },
        body: jsonEncode(body),
      ),
    );
    return _decode(response);
  }

  @override
  Future<VerificationChallenge> requestLoginCode({
    required GlobalAccountIdentity identity,
    required String locale,
  }) async => VerificationChallenge.fromJson(
    await _sharedCodeAuth(GlobalEnvironment.sharedCodeRequestPath, {
      'product': GlobalEnvironment.productId,
      ...identity.toJson(),
      'locale': locale,
    }),
  );

  @override
  Future<Session> loginWithCode({
    required GlobalAccountIdentity identity,
    required String challengeId,
    required String code,
    required String consentVersion,
    required String locale,
    bool ageConfirmed = false,
  }) async {
    if (!ageConfirmed) {
      throw const ApiException(
        'Confirm that you are at least 14 years old.',
        code: 'minimum_age_confirmation_required',
      );
    }
    final data = await _sharedCodeAuth(GlobalEnvironment.sharedCodeLoginPath, {
      'product': GlobalEnvironment.productId,
      'authFlow': 'verified-password-v1',
      'ageConfirmed': ageConfirmed,
      ...identity.toJson(),
      'challengeId': challengeId,
      'code': code,
      'consentVersion': consentVersion,
      'locale': locale,
    });
    final user = data['user'];
    final id = user is Map ? user['id'] : null;
    final access = data['token'];
    final refresh = data['refreshToken'];
    final expiry = DateTime.tryParse('${data['expiresAt'] ?? ''}');
    if (user is! Map ||
        user['phoneTestMode'] == true ||
        id is! String ||
        id.trim().isEmpty ||
        access is! String ||
        access.isEmpty ||
        refresh is! String ||
        refresh.isEmpty ||
        expiry == null) {
      throw const ApiException(
        'Unable to sign in. Please try again.',
        code: 'AUTH_IDENTITY_MISSING',
      );
    }
    final session = Session(
      accessToken: access,
      refreshToken: refresh,
      expiresAt: expiry.toUtc(),
      memberId: id,
      displayName: '${user['nickname'] ?? 'Say Ring user'}',
      accountKey: 'global:member:$id',
    );
    await _vault.writeSession(session);
    return session;
  }

  @override
  Future<GlobalAuthCapabilities> getAuthCapabilities() async {
    final data = await _globalPublic(
      'auth/capabilities?locale=${Uri.encodeQueryComponent(_locale())}&product=${GlobalEnvironment.productId}',
    );
    if (data['product'] != GlobalEnvironment.productId) {
      throw const ApiException('Say Ring documents are unavailable.');
    }
    final caps = GlobalAuthCapabilities.fromJson(data);
    for (final entry in caps.legal.entries) {
      final expected = entry.key == 'userAgreement'
          ? 'say_ring_user_agreement'
          : 'say_ring_privacy_policy';
      final uri = Uri.tryParse(entry.value);
      if (uri?.pathSegments.lastOrNull != expected ||
          uri?.queryParameters['version'] != caps.consentVersion) {
        throw const ApiException('Say Ring document mismatch.');
      }
    }
    return caps;
  }

  @override
  Future<Map<String, Object?>> getGlobalLegalDocument(String path) async {
    final parsed = Uri.parse(path);
    final prefix = parsed.path.startsWith('${GlobalEnvironment.apiPrefix}/')
        ? GlobalEnvironment.apiPrefix
        : GlobalEnvironment.canonicalApiPrefix;
    if (parsed.hasScheme ||
        parsed.hasAuthority ||
        !GlobalEnvironment.safeResourcePath(parsed) ||
        !RegExp('^$prefix/content/legal/[a-z_]+\$').hasMatch(parsed.path) ||
        !{
          'say_ring_user_agreement',
          'say_ring_privacy_policy',
          'health_ai_analysis',
          'say_ring_sleep_analysis',
          'say_ring_cycle_ai_analysis',
        }.contains(parsed.pathSegments.lastOrNull) ||
        parsed.queryParametersAll['version']?.length != 1 ||
        parsed.queryParameters['version']?.trim().isNotEmpty != true ||
        parsed.queryParametersAll['locale']?.length != 1 ||
        !GlobalEnvironment.locales.contains(parsed.queryParameters['locale']) ||
        parsed.queryParameters.keys.any(
          (key) => key != 'version' && key != 'locale',
        )) {
      throw const ApiException('This document is not available.');
    }
    return _globalPublic(path.substring(prefix.length + 1));
  }

  @override
  Future<VerificationChallenge> requestVerification({
    required GlobalAccountIdentity identity,
    required String purpose,
    required String locale,
  }) async {
    if (!{'register', 'reset_password'}.contains(purpose)) {
      throw const ApiException(
        'This action is not available.',
        code: 'INVALID_PURPOSE',
      );
    }
    return VerificationChallenge.fromJson(
      await _globalPublic('auth/verification-code', {
        'product': GlobalEnvironment.productId,
        ...identity.toJson(),
        'purpose': purpose,
        'locale': locale,
      }),
    );
  }

  @override
  Future<Session> registerWithoutVerification({
    required GlobalAccountIdentity identity,
    required String password,
    required String locale,
    required String consentVersion,
    bool ageConfirmed = false,
    String? nickname,
  }) => _globalAuthenticate('auth/register', {
    'product': GlobalEnvironment.productId,
    ...identity.toJson(),
    'password': password,
    'locale': locale,
    'consentVersion': consentVersion,
    'ageConfirmed': ageConfirmed,
    if (nickname?.trim().isNotEmpty == true) 'nickname': nickname!.trim(),
  });

  @override
  Future<Session> login(String username, String password) async {
    final identity = GlobalAccountIdentity.parse(username);
    return _globalAuthenticate('auth/login', {
      if (identity.channel == AccountChannel.email)
        'username': identity.identifier
      else
        'mobile': identity.identifier,
      'password': password,
    });
  }

  @override
  Future<Session> loginWithPassword({
    required GlobalAccountIdentity identity,
    required String password,
    required String consentVersion,
    required String locale,
  }) {
    if (password.isEmpty || consentVersion.trim().isEmpty) {
      throw const ApiException('Invalid password login request');
    }
    return _globalAuthenticate('auth/login', {
      ...identity.toJson(),
      'password': password,
      'product': GlobalEnvironment.productId,
      'locale': locale,
      'consentVersion': consentVersion,
      'consentAccepted': true,
    });
  }

  @override
  Future<Session> register(String mobile, String password) => Future.error(
    const ApiException(
      'Verify your email or phone number first.',
      code: 'VERIFICATION_REQUIRED',
    ),
  );

  // Legacy deep links must never bypass the purpose-bound global challenge.
  @override
  Future<void> sendSmsCode({required String mobile, required String usage}) =>
      Future.error(
        const ApiException(
          'Use the international sign-in page to verify your contact.',
          code: 'VERIFICATION_REQUIRED',
        ),
      );

  @override
  Future<Session> registerWithSms({
    required String mobile,
    required String code,
    required String password,
    required String nickname,
  }) => register(mobile, password);

  @override
  Future<Session> resetPassword({
    required String mobile,
    required String code,
    required String password,
  }) => register(mobile, password);

  @override
  Future<Session> completeVerification({
    required String challengeId,
    required String code,
    required String password,
    required bool resetPassword,
    required String locale,
    bool ageConfirmed = false,
    String? nickname,
    String? consentVersion,
    Map<String, String> analysisConsentVersions = const {},
  }) => _globalAuthenticate(
    resetPassword ? 'auth/reset-password' : 'auth/register-with-code',
    {
      'challengeId': challengeId,
      'code': code,
      'password': password,
      'product': GlobalEnvironment.productId,
      'locale': locale,
      if (!resetPassword) ...{
        'consentVersion': consentVersion ?? '',
        'ageConfirmed': ageConfirmed,
        if (analysisConsentVersions.isNotEmpty)
          'analysisConsentVersions': analysisConsentVersions,
        if (nickname?.trim().isNotEmpty == true) 'nickname': nickname!.trim(),
      },
    },
  );

  Future<Session> _globalAuthenticate(
    String path,
    Map<String, Object?> body, {
    Session? expectedSession,
  }) async {
    final data = await _globalPublic(path, body);
    final session = _globalSession(data);
    final id = session.memberId;
    if (expectedSession == null) {
      await _vault.writeSession(session);
    } else {
      if (expectedSession.memberId != id ||
          !await _vault.writeSessionIfUnchanged(expectedSession, session)) {
        throw const ApiException(
          'Your account has changed. Please try again.',
          code: 'STALE_SESSION_REFRESH',
        );
      }
    }
    return session;
  }

  Session _globalSession(Map<String, Object?> data) {
    final member = data['member'];
    final id = member is Map ? member['id'] : null;
    final access = data['accessToken'];
    final refresh = data['refreshToken'];
    final expiry = DateTime.tryParse('${data['expiresAt'] ?? ''}');
    if (id is! String ||
        id.trim().isEmpty ||
        access is! String ||
        access.isEmpty ||
        refresh is! String ||
        refresh.isEmpty ||
        expiry == null) {
      throw const ApiException(
        'Unable to sign in. Please try again.',
        code: 'AUTH_IDENTITY_MISSING',
      );
    }
    final session = Session(
      accessToken: access,
      refreshToken: refresh,
      expiresAt: expiry.toUtc(),
      memberId: id,
      displayName: '${(member as Map)['nickname'] ?? 'Say Ring user'}',
      accountKey: 'global:member:$id',
    );
    return session;
  }

  @override
  Future<Session> refreshSession(Session session) {
    final key = 'global:${session.memberId}';
    final pending = _refreshingSessions[key];
    if (pending != null) return pending;
    final request = _globalAuthenticate('auth/refresh', {
      'refreshToken': session.refreshToken,
    }, expectedSession: session);
    _refreshingSessions[key] = request;
    return request.whenComplete(() {
      if (identical(_refreshingSessions[key], request)) {
        _refreshingSessions.remove(key);
      }
    });
  }

  @override
  Future<void> logout() async {
    final expected = await _vault.readSession();
    if (expected == null) return;
    try {
      _decode(
        await _performRequest(
          () => _client.post(
            _uri('/api/saydian-app/v2/auth/logout'),
            headers: _authorizationHeaders(expected),
          ),
        ),
      );
    } finally {
      await _vault.clearSessionIfUnchanged(expected);
    }
  }

  @override
  Future<void> deleteAccount() async {
    final expected = await _requiredSession();
    _decode(
      await _performRequest(
        () => _client.post(
          _uri('/api/saydian-app/v2/auth/delete-account'),
          headers: {
            ..._authorizationHeaders(expected),
            'Content-Type': 'application/json',
          },
          body: jsonEncode(const {'confirm': true}),
        ),
      ),
    );
    await _vault.clearSessionIfUnchanged(expected);
  }
}

/// Never follow first-party redirects into another account environment.
class _GlobalHttpClient extends http.BaseClient {
  _GlobalHttpClient(this.inner, this.origin);
  final http.Client inner;
  final Uri origin;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final publicShopProbe =
        request.method == 'GET' &&
        request.url.toString() ==
            '${GlobalEnvironment.origin}${GlobalEnvironment.shopWebCapabilitiesPath}' &&
        !request.headers.containsKey('Authorization') &&
        !request.headers.containsKey('Cookie');
    if (request.url.origin != origin.origin ||
        request.url.userInfo.isNotEmpty ||
        (request.url.path != GlobalEnvironment.apiPrefix &&
            !request.url.path.startsWith('${GlobalEnvironment.apiPrefix}/') &&
            !publicShopProbe &&
            !GlobalEnvironment.allowsSharedCodeAuth(
              request.url,
              origin,
              method: request.method,
            ))) {
      NetworkAudit.record(
        request.url,
        request.method,
        'api',
        outcome: 'blocked_origin',
      );
      throw const ApiException(
        'This service is not available.',
        code: 'GLOBAL_ENDPOINT_REJECTED',
      );
    }
    request.followRedirects = false;
    NetworkAudit.record(request.url, request.method, 'api', outcome: 'sending');
    final response = await inner.send(request);
    NetworkAudit.record(
      request.url,
      request.method,
      'api',
      status: response.statusCode,
      requestId: response.headers['x-request-id'],
    );
    if (response.statusCode >= 300 && response.statusCode < 400) {
      await response.stream.drain<void>();
      throw const ApiException(
        'This service is not available.',
        code: 'GLOBAL_REDIRECT_REJECTED',
      );
    }
    return response;
  }

  @override
  void close() => inner.close();
}
