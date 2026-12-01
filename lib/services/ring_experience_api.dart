part of 'api_client.dart';

typedef _MemberScreenSession = ({
  String parentAccess,
  String token,
  DateTime expiresAt,
});

abstract interface class RingExperienceApi {
  Future<Map<String, Object?>> readRingCapabilities();

  Future<Map<String, Object?>> requestRing(
    Session expected,
    String method,
    String path, {
    Map<String, String>? query,
    Map<String, Object?>? data,
  });

  Future<Uint8List> readRingBytes(Session expected, String path, int maxBytes);
}

mixin RingExperienceTransport on SaydianApiClient implements RingExperienceApi {
  static const _root = '/api/saydian-app/v2/ring/';
  static const _screenRoot = '/api/saydian-app/v2/member-health-screen';
  _MemberScreenSession? _memberScreenSession;
  final _openingMemberScreen = <String, Future<_MemberScreenSession>>{};

  @override
  Future<Map<String, Object?>> readRingCapabilities() async {
    final request = http.Request('GET', _uri('${_root}capabilities'))
      ..followRedirects = false;
    final response = await _performRequest(
      () async => http.Response.fromStream(await _client.send(request)),
    );
    return _data(_decode(response));
  }

  String _ringPath(String value) {
    if (!RegExp(r'^[a-zA-Z0-9-]+(?:/[a-zA-Z0-9-]+)*$').hasMatch(value)) {
      throw const ApiException('无效的操作');
    }
    return _root + value;
  }

  @override
  Future<Map<String, Object?>> requestRing(
    Session expected,
    String method,
    String path, {
    Map<String, String>? query,
    Map<String, Object?>? data,
  }) async {
    final owner = _stableSessionAccountKey(expected);
    final response = await _withAuthorizationRetry((session) async {
      if (_stableSessionAccountKey(session) != owner) {
        throw const ApiException('账号已变化，请重新打开');
      }
      final result = await _ringJson(
        method,
        _uri(_ringPath(path), query),
        _authorizationHeaders(session),
        data,
      );
      await _checkCareRequestOwner(owner);
      return result;
    });
    await _checkCareRequestOwner(owner);
    if (response.statusCode == 404 &&
        path.startsWith('cardiovascular/') &&
        path != 'cardiovascular/shares' &&
        _uri(_ringPath(path)).origin == GlobalEnvironment.origin &&
        _unregisteredCardiovascularRoute(response, method, path)) {
      return _sharedCardiovascular(owner, method, path, query, data);
    }
    return _data(_decode(response));
  }

  bool _unregisteredCardiovascularRoute(
    http.Response response,
    String method,
    String path,
  ) {
    // Only an unregistered route can use the deployed member dashboard.
    try {
      final missing = 'Cannot $method ${_ringPath(path)}';
      final payload = jsonDecode(response.body);
      return payload is Map &&
          payload['errorKey'] == null &&
          payload['message'] is String &&
          (payload['message'] == missing ||
              (payload['message'] as String).startsWith('$missing?'));
    } on FormatException {
      return false;
    }
  }

  Future<http.Response> _ringJson(
    String method,
    Uri uri,
    Map<String, String> headers,
    Map<String, Object?>? data, {
    Duration timeout = SaydianApiClient._requestTimeout,
  }) {
    final request = http.Request(method, uri)
      ..followRedirects = false
      ..headers.addAll(headers);
    if (data != null) {
      request.headers['Content-Type'] = 'application/json';
      request.body = jsonEncode(data);
    }
    return _performRequest(
      () async => http.Response.fromStream(await _client.send(request)),
      timeout: timeout,
    );
  }

  Future<_MemberScreenSession> _openMemberScreen(String owner) async {
    final current = await _requiredSession();
    if (_stableSessionAccountKey(current) != owner) {
      throw const ApiException('账号已变化，请重新打开');
    }
    final cached = _memberScreenSession;
    if (cached != null &&
        cached.parentAccess == current.accessToken &&
        cached.expiresAt.isAfter(
          DateTime.now().add(const Duration(seconds: 30)),
        )) {
      return cached;
    }
    _memberScreenSession = null;
    final pending = _openingMemberScreen[current.accessToken];
    if (pending != null) return pending;
    final opening = _exchangeMemberScreen(owner);
    _openingMemberScreen[current.accessToken] = opening;
    try {
      return await opening;
    } finally {
      _openingMemberScreen.remove(current.accessToken);
    }
  }

  Future<_MemberScreenSession> _exchangeMemberScreen(String owner) async {
    var parentAccess = '';
    final response = await _withAuthorizationRetry((session) {
      if (_stableSessionAccountKey(session) != owner) {
        throw const ApiException('账号已变化，请重新打开');
      }
      parentAccess = session.accessToken;
      return _ringJson(
        'POST',
        _uri('$_screenRoot/login/session'),
        _authorizationHeaders(session),
        null,
      );
    });
    final result = _data(_decode(response));
    final expiry = DateTime.tryParse('${result['expiresAt'] ?? ''}');
    final token = result['token'];
    if (token is! String ||
        !RegExp(r'^[a-f0-9]{64}$').hasMatch(token) ||
        expiry == null ||
        !expiry.isAfter(DateTime.now())) {
      throw const ApiException('健康大屏登录已失效，请重试');
    }
    await _checkMemberScreenParent(owner, parentAccess);
    return _memberScreenSession = (
      parentAccess: parentAccess,
      token: token,
      expiresAt: expiry,
    );
  }

  Future<void> _checkMemberScreenParent(
    String owner,
    String parentAccess,
  ) async {
    final current = await _vault.readSession();
    if (current == null ||
        _stableSessionAccountKey(current) != owner ||
        current.accessToken != parentAccess) {
      throw const ApiException('登录已变化，请重新打开报告');
    }
  }

  Future<Map<String, Object?>> _memberScreenRequest(
    String owner,
    String method,
    String path,
    Map<String, String>? query,
    Map<String, Object?>? data, {
    bool renew = true,
  }) async {
    final session = await _openMemberScreen(owner);
    await _checkMemberScreenParent(owner, session.parentAccess);
    final reply = await _ringJson(
      method,
      _uri('$_screenRoot/me$path', query),
      {'Authorization': 'Bearer ${session.token}'},
      data,
      timeout: Duration(seconds: method == 'GET' ? 50 : 65),
    );
    await _checkMemberScreenParent(owner, session.parentAccess);
    if (_isUnauthorizedResponse(reply)) {
      if (_memberScreenSession == session) _memberScreenSession = null;
      if (method == 'GET' && renew) {
        return _memberScreenRequest(
          owner,
          method,
          path,
          query,
          data,
          renew: false,
        );
      }
    }
    return _data(_decode(reply));
  }

  Future<Map<String, Object?>> _sharedCardiovascular(
    String owner,
    String method,
    String path,
    Map<String, String>? query,
    Map<String, Object?>? data,
  ) async {
    if (path == 'cardiovascular/consent') {
      final consentPath = method == 'GET'
          ? '/api/saydian-app/v2/health/profile'
          : '/api/saydian-app/v2/health/profile/analysis-consent';
      final reply = await _withAuthorizationRetry((session) {
        if (_stableSessionAccountKey(session) != owner) {
          throw const ApiException('账号已变化，请重新打开');
        }
        return _ringJson(
          method,
          _uri(consentPath),
          _authorizationHeaders(session),
          data,
        );
      });
      await _checkCareRequestOwner(owner);
      final result = _data(_decode(reply));
      if (method != 'GET') return result;
      final consent = result['analysisConsent'];
      return consent is Map<String, Object?> ? consent : const {};
    }
    final screenPath = switch (path) {
      'cardiovascular/profile' => '/profile',
      'cardiovascular/risk-profile' => '/cardiovascular/profile',
      'cardiovascular/references' => '/references',
      _ => '/$path',
    };
    if (screenPath == '/references') {
      if (data?['restingConfirmed'] != true) {
        throw const ApiException('请确认这是静息上臂血压计读数');
      }
      data = {
        ...data!,
        'metric': 'BLOOD_PRESSURE',
        'method': 'BLOOD_PRESSURE_MONITOR',
        'context': 'RESTING',
        'unit': 'mmHg',
      }..remove('restingConfirmed');
    }
    final view = await _memberScreenRequest(
      owner,
      method,
      screenPath,
      query,
      data,
    );
    if (path != 'cardiovascular/risk-age' || view.containsKey('trends')) {
      return view;
    }
    try {
      final trends = await _memberScreenRequest(owner, 'GET', '', {
        'days': query?['days'] ?? '7',
      }, null);
      return {
        ...view,
        'trends': {'period': trends['period'], 'series': trends['series']},
      };
    } on ApiException {
      await _checkCareRequestOwner(owner);
      // The core risk result remains usable if the supplemental graph failed.
      return view;
    }
  }

  @override
  Future<Uint8List> readRingBytes(
    Session expected,
    String path,
    int maxBytes,
  ) async {
    final owner = _stableSessionAccountKey(expected);
    final response = await _withAuthorizationRetry((session) async {
      if (_stableSessionAccountKey(session) != owner) {
        throw const ApiException('账号已变化，请重新打开');
      }
      final request = http.Request('GET', _uri(_ringPath(path)))
        ..followRedirects = false
        ..headers.addAll(_authorizationHeaders(session));
      final streamed = await _client
          .send(request)
          .timeout(const Duration(seconds: 20));
      final builder = BytesBuilder(copy: false);
      if (streamed.statusCode == 200 &&
          (streamed.contentLength ?? maxBytes) <= maxBytes) {
        await for (final chunk in streamed.stream.timeout(
          const Duration(seconds: 15),
        )) {
          if (builder.length + chunk.length > maxBytes) {
            throw const ApiException('文件超出允许大小');
          }
          builder.add(chunk);
        }
      } else {
        await streamed.stream.listen(null).cancel();
      }
      await _checkCareRequestOwner(owner);
      return http.Response.bytes(builder.takeBytes(), streamed.statusCode);
    });
    await _checkCareRequestOwner(owner);
    if (response.statusCode != 200 || response.bodyBytes.isEmpty) {
      throw const ApiException('暂时无法读取文件');
    }
    return response.bodyBytes;
  }
}
