import 'dart:convert';

import 'package:crypto/crypto.dart';

/// First-party App V2 endpoints. Paths never fall back to legacy API routes.
abstract final class GlobalEnvironment {
  static const origin = 'https://app.saydian.cn';
  static const apiPrefix = '/global/api/saydian-app/v2';
  static const canonicalApiPrefix = '/api/saydian-app/v2';
  static const sharedCodeRequestPath =
      '/global/api/saidian-mall/v1/auth/code/request';
  static const sharedCodeLoginPath =
      '/global/api/saidian-mall/v1/auth/code/login';
  static const shopWebCapabilitiesPath =
      '/global/api/saidian-mall/v1/storefront/capabilities';

  /// Recognize the storefront's return destination without loading its login.
  static Uri? shopWebOrder(String id) {
    if (!RegExp(
      r'^[a-fA-F0-9]{8}(?:-[a-fA-F0-9]{4}){3}-[a-fA-F0-9]{12}$',
    ).hasMatch(id)) {
      return null;
    }
    return Uri.parse(
      '$origin/global/saidian-mall/',
    ).replace(fragment: '/pages/order-detail/index?id=$id');
  }

  static const productId = 'say-ring';
  static const downloadPagePath = '/say-ring';
  static Uri get downloadPageUri => Uri.parse('$origin$downloadPagePath');
  static String get storageNamespace => sha256
      .convert(utf8.encode('${configuredOrigin.origin}$apiPrefix:$productId'))
      .toString();

  /// Canonical controller paths are mounted only on the isolated gateway.
  static String deployedPath(String path) =>
      path == canonicalApiPrefix || path.startsWith('$canonicalApiPrefix/')
      ? '$apiPrefix${path.substring(canonicalApiPrefix.length)}'
      : path;
  static const locales = [
    'en',
    'zh-Hans',
    'zh-Hant',
    'de',
    'fr',
    'es',
    'ja',
    'ko',
  ];
  static const packageId = 'cn.saydian.ring';

  static Uri apiOrigin(Uri? override) => override == null
      ? configuredOrigin
      : validateOrigin(
          override.toString(),
          allowLocalDebug: const bool.fromEnvironment(
            'SAYDIAN_ALLOW_LOCAL_DEBUG_API',
          ),
          isProduct: const bool.fromEnvironment('dart.vm.product'),
        );

  static Uri get configuredOrigin {
    const raw = String.fromEnvironment(
      'SAYDIAN_API_BASE_URL',
      defaultValue: origin,
    );
    return validateOrigin(
      raw,
      allowLocalDebug: const bool.fromEnvironment(
        'SAYDIAN_ALLOW_LOCAL_DEBUG_API',
      ),
      isProduct: const bool.fromEnvironment('dart.vm.product'),
    );
  }

  static Uri validateOrigin(
    String raw, {
    required bool allowLocalDebug,
    required bool isProduct,
  }) {
    final uri = Uri.parse(raw);
    final localDebug =
        !isProduct &&
        allowLocalDebug &&
        uri.scheme == 'http' &&
        {'10.0.2.2', '127.0.0.1', 'localhost'}.contains(uri.host) &&
        uri.hasPort;
    final production =
        uri.scheme == 'https' &&
        uri.host == 'app.saydian.cn' &&
        uri.port == 443;
    if ((!production && !localDebug) ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment ||
        (uri.path != '' && uri.path != '/')) {
      throw ArgumentError(
        'SAYDIAN_API_BASE_URL must use the approved production origin',
      );
    }
    return uri;
  }

  static Uri resolve(Uri origin, String path, [Map<String, String>? query]) {
    final decodedPath = Uri.decodeComponent(path.split(RegExp(r'[?#]')).first);
    if (decodedPath
            .split('/')
            .any((segment) => segment == '..' || segment == '.') ||
        decodedPath.contains('\\')) {
      throw ArgumentError('Path traversal is not accepted');
    }
    final relative = Uri.parse(path);
    if (relative.hasScheme ||
        relative.hasAuthority ||
        relative.pathSegments.contains('..')) {
      throw ArgumentError('Only relative first-party paths are accepted');
    }
    final normalizedPath = '/${relative.path.replaceFirst(RegExp(r'^/+'), '')}';
    if (normalizedPath != apiPrefix &&
        !normalizedPath.startsWith('$apiPrefix/')) {
      throw ArgumentError('App V2 API path required');
    }
    final normalized = relative.replace(path: normalizedPath);
    final result = origin.resolveUri(normalized);
    final resolved = query == null
        ? result
        : result.replace(queryParameters: query);
    if (!safeResourcePath(resolved)) {
      throw ArgumentError('Path traversal is not accepted');
    }
    if (resolved.path != apiPrefix &&
        !resolved.path.startsWith('$apiPrefix/')) {
      throw ArgumentError('App V2 API path required');
    }
    return resolved;
  }

  /// The H5 and App use the same verified member for code login. These two
  /// exact global-realm routes are the only non-V2 authentication exceptions.
  static Uri resolveSharedCodeAuth(Uri origin, String path) {
    if (path != sharedCodeRequestPath && path != sharedCodeLoginPath) {
      throw ArgumentError('Shared code-auth path required');
    }
    final result = origin.resolve(path);
    if (result.origin != origin.origin || !safeResourcePath(result)) {
      throw ArgumentError('Invalid shared code-auth origin');
    }
    return result;
  }

  static bool allowsSharedCodeAuth(
    Uri uri,
    Uri expectedOrigin, {
    String method = 'POST',
  }) =>
      method == 'POST' &&
      uri.origin == expectedOrigin.origin &&
      uri.userInfo.isEmpty &&
      !uri.hasQuery &&
      safeResourcePath(uri) &&
      (uri.path == sharedCodeRequestPath || uri.path == sharedCodeLoginPath);

  static String media(String input) {
    final uri = Uri.tryParse(input.trim());
    if (uri == null || input.trim().isEmpty) return '';
    if (uri.hasScheme || uri.hasAuthority) {
      return allowsFirstPartyResource(uri) ? uri.toString() : '';
    }
    try {
      if (uri.path.startsWith('/global/media/') ||
          uri.path.startsWith('/global/assets/')) {
        // Check the original path before URI resolution can normalize traversal.
        final rawPath = input.trim().split(RegExp(r'[?#]')).first;
        if (!_safePath(rawPath) || !safeResourcePath(uri)) return '';
        final resolved = configuredOrigin.resolveUri(uri);
        return allowsFirstPartyResource(resolved) ? resolved.toString() : '';
      }
      return resolve(configuredOrigin, deployedPath(input.trim())).toString();
    } on ArgumentError {
      return '';
    }
  }

  /// Only the storefront's unmodified UUID files have public renditions.
  /// Keep signed links, static assets and all other resource paths intact.
  static String? shopImageVariant(String source, int width) {
    if (!const {160, 480, 960, 1440}.contains(width)) return null;
    final uri = Uri.tryParse(source);
    if (uri == null || uri.hasQuery || !allowsFirstPartyResource(uri)) {
      return null;
    }
    final path = uri.path.startsWith('$apiPrefix/')
        ? '$canonicalApiPrefix${uri.path.substring(apiPrefix.length)}'
        : uri.path;
    if (!_unifiedFilePath.hasMatch(path)) return null;
    return uri
        .replace(
          path: '${deployedPath(path)}/image',
          queryParameters: {'width': '$width'},
        )
        .toString();
  }

  static bool safeResourcePath(Uri uri) {
    if (uri.userInfo.isNotEmpty || uri.hasFragment) return false;
    return _safePath(uri.path);
  }

  static bool _safePath(String path) {
    for (var round = 0; round < 4; round++) {
      if (path.contains('\\') ||
          path.split('/').any((part) => part == '.' || part == '..')) {
        return false;
      }
      if (!path.contains('%')) return true;
      try {
        final next = Uri.decodeComponent(path);
        if (next == path) return true;
        path = next;
      } on FormatException {
        return false;
      }
    }
    return false;
  }

  static bool allowsFirstPartyResource(Uri uri) =>
      (uri.scheme == 'https' || uri.scheme == 'http') &&
      uri.origin == configuredOrigin.origin &&
      safeResourcePath(uri) &&
      (uri.path.startsWith('$apiPrefix/') ||
          uri.path.startsWith('/global/media/') ||
          uri.path.startsWith('/global/assets/') ||
          _isUnifiedFileResource(uri));

  // The unified server returns canonical file URLs. Accept only an exact UUID
  // file resource, not other canonical APIs; authenticated routing stays global.
  static bool _isUnifiedFileResource(Uri uri) =>
      !uri.hasQuery && _unifiedFilePath.hasMatch(uri.path);

  static final _unifiedFilePath = RegExp(
    r'^/api/saydian-app/v2/files/[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-'
    r'[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
  );
}
