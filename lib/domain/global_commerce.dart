class GlobalCommerceCapabilities {
  const GlobalCommerceCapabilities({
    required this.checkoutEnabled,
    required this.readOnly,
    required this.countryCodes,
    required this.currency,
    required this.currencyExponent,
    required this.paymentChannels,
  });

  factory GlobalCommerceCapabilities.fromJson(Map<String, Object?> json) {
    final checkout = commerceMap(json['checkout']);
    final maintenance = commerceMap(json['maintenance']);
    final countries =
        (checkout['countryCodes'] is List
                ? checkout['countryCodes'] as List
                : const [])
            .whereType<String>()
            .where((value) => RegExp(r'^[A-Z]{2}$').hasMatch(value))
            .toSet()
            .toList(growable: false);
    final currency = checkout['currency'];
    final exponent = checkout['currencyExponent'];
    return GlobalCommerceCapabilities(
      checkoutEnabled: checkout['enabled'] == true,
      readOnly: maintenance['readOnly'] == true,
      countryCodes: countries,
      currency: currency is String && RegExp(r'^[A-Z]{3}$').hasMatch(currency)
          ? currency
          : null,
      currencyExponent: exponent is int && exponent >= 0 && exponent <= 4
          ? exponent
          : null,
      paymentChannels: commerceRows(json['payments']),
    );
  }

  static const unavailable = GlobalCommerceCapabilities(
    checkoutEnabled: false,
    readOnly: false,
    countryCodes: [],
    currency: null,
    currencyExponent: null,
    paymentChannels: [],
  );

  final bool checkoutEnabled;
  final bool readOnly;
  final List<String> countryCodes;
  final String? currency;
  final int? currencyExponent;
  final List<Map<String, Object?>> paymentChannels;

  bool get acceptsOrders => checkoutEnabled && !readOnly;

  bool get acceptsChinaOrders =>
      acceptsOrders &&
      countryCodes.contains('CN') &&
      currency == 'CNY' &&
      currencyExponent == 2;

  bool offers(String channel, String environment) => paymentChannels.any((row) {
    final environments = row['environments'];
    return row['channel'] == channel &&
        row['enabled'] == true &&
        environments is List &&
        environments.contains(environment);
  });

  Map<String, Object?> withCurrency(Map<String, Object?> value) => {
    ...value,
    if (!value.containsKey('currency') && currency != null)
      'currency': currency,
    if (!value.containsKey('currencyExponent') && currencyExponent != null)
      'currencyExponent': currencyExponent,
  };
}

/// Physical goods only. A channel advertised for another client is not an
/// instruction to start a different SDK, or to switch an in-flight payment.
bool supportsShopChannel(String platform, String channel) => switch (platform) {
  'ios' => channel == 'alipay_app',
  'android' => channel == 'alipay_app' || channel == 'wechat_app',
  _ => false,
};

bool payableShopOrder(Map<String, Object?> order, String id) =>
    order['id'] == id &&
    order['status'] == 'PENDING_PAYMENT' &&
    order['readOnly'] != true &&
    (commerceCents(order['payableCents']) ?? 0) > 0 &&
    order['allowedActions'] is List &&
    (order['allowedActions'] as List).contains('PAY');

class GlobalShopPaymentOptions {
  const GlobalShopPaymentOptions(
    this.capabilities, {
    this.platform = '',
    this.nativeChannels = const {},
    this.browser = GlobalCommerceCapabilities.unavailable,
  });

  final GlobalCommerceCapabilities capabilities;
  final String platform;
  final Set<String> nativeChannels;
  final GlobalCommerceCapabilities browser;

  bool get onlyWap => nativeChannels.isEmpty && webChannel() == 'alipay_wap';

  bool get canCheckout =>
      allowsNative('alipay_app') || allowsNative('wechat_app') || allowsWeb();

  bool allowsNative(String channel, [Map<String, Object?>? order]) =>
      capabilities.acceptsOrders &&
      supportsShopChannel(platform, channel) &&
      nativeChannels.contains(channel) &&
      capabilities.offers(channel, platform) &&
      (order == null ||
          (order['currency'] == capabilities.currency &&
              (order['countryCode'] == null ||
                  capabilities.countryCodes.contains(order['countryCode'])) &&
              _matchesActiveChannel(order, {channel})));

  bool allowsWeb([Map<String, Object?>? order]) => webChannel(order) != null;

  String? webChannel([Map<String, Object?>? order]) {
    if ((platform != 'ios' && platform != 'android') ||
        !capabilities.acceptsChinaOrders ||
        !browser.acceptsChinaOrders ||
        !browser.offers('alipay_wap', 'browser')) {
      return null;
    }
    if (order == null) return 'alipay_wap';
    if (order['currency'] != 'CNY' ||
        (order['countryCode'] != null && order['countryCode'] != 'CN')) {
      return null;
    }
    // New mobile payments use WAP. Only resume PAGE if the original order
    // already has that single active channel in the web shop.
    if (_matchesActiveChannel(order, {'alipay_wap'})) return 'alipay_wap';
    if (browser.offers('alipay_page', 'browser') &&
        _matchesActiveChannel(order, {'alipay_page'})) {
      return 'alipay_page';
    }
    return null;
  }

  bool _matchesActiveChannel(Map<String, Object?> order, Set<String> allowed) {
    final intents = order['paymentIntents'];
    if (intents == null) return true;
    if (intents is! List) return false;
    for (final intent in intents) {
      if (intent is! Map) return false;
      final status = commerceText(intent['status']).toUpperCase();
      if (status == 'CLOSED') continue;
      if (!{'CREATED', 'PENDING'}.contains(status) ||
          !allowed.contains(commerceText(intent['channel']).toLowerCase())) {
        return false;
      }
    }
    return true;
  }
}

Map<String, Object?> commerceMap(Object? value) => value is Map
    ? value.map((key, item) => MapEntry('$key', item))
    : const <String, Object?>{};

List<Map<String, Object?>> commerceRows(Object? value) => value is List
    ? value
          .whereType<Map>()
          .map((row) => row.map((key, item) => MapEntry('$key', item)))
          .toList(growable: false)
    : const <Map<String, Object?>>[];

String commerceText(Object? value) => value is String ? value.trim() : '';

String commerceId(Object? value) {
  final id = commerceText(value);
  return id.length <= 180 ? id : '';
}

int? commerceCents(Object? value) {
  if (value is int) return value;
  if (value is num && value.isFinite && value == value.roundToDouble()) {
    return value.toInt();
  }
  return null;
}
