import 'dart:convert';
import 'dart:typed_data';

import '../domain/global_commerce.dart';
import 'global_environment.dart';

/// The only data allowed across the boundary into the payment WebView.
/// No app cookies, account identifiers, auth headers or JavaScript bridge.
class ShopWebCheckout {
  const ShopWebCheckout._(
    this.gateway,
    this.body,
    this._returnUrl,
    this._order,
  );

  final Uri gateway;
  final Uint8List body;
  final Uri _returnUrl;
  final Uri _order;

  static const _endpoint = 'https://openapi.alipay.com/gateway.do';
  static const _fields = {
    'app_id',
    'method',
    'format',
    'charset',
    'sign_type',
    'timestamp',
    'version',
    'notify_url',
    'return_url',
    'biz_content',
    'sign',
  };

  /// Matches the signed FORM emitted for physical goods by BillingService.
  /// The caller has already matched the member, order, amount and channel.
  static ShopWebCheckout? fromPayment(Map<String, Object?> payment) {
    final form = commerceMap(payment['invoke']);
    if (form['type'] != 'FORM' ||
        form['method'] != 'POST' ||
        form['url'] != _endpoint) {
      return null;
    }
    final fields = commerceMap(form['fields']);
    if (fields.length != _fields.length ||
        !_fields.every((key) => commerceText(fields[key]).isNotEmpty)) {
      return null;
    }
    final params = fields.cast<String, String>();
    final orderId = commerceText(payment['businessId']);
    final order = GlobalEnvironment.shopWebOrder(orderId);
    final cents = commerceCents(payment['amountCents']);
    final page = payment['channel'] == 'alipay_page';
    if (order == null ||
        cents == null ||
        cents <= 0 ||
        (!page && payment['channel'] != 'alipay_wap') ||
        params['method'] !=
            (page ? 'alipay.trade.page.pay' : 'alipay.trade.wap.pay') ||
        params['charset'] != 'utf-8' ||
        params['sign_type'] != 'RSA2' ||
        params['version'] != '1.0' ||
        params['format'] != 'JSON' ||
        commerceText(payment['paymentNo']).isEmpty) {
      return null;
    }

    final callback = params['return_url']!;
    final validReturn =
        [GlobalEnvironment.apiPrefix, GlobalEnvironment.canonicalApiPrefix].any(
          (prefix) =>
              callback ==
              '${GlobalEnvironment.origin}$prefix/billing/payments/alipay/return/$orderId',
        );
    final notify = Uri.tryParse(params['notify_url']!);
    if (!validReturn ||
        notify == null ||
        notify.scheme != 'https' ||
        notify.userInfo.isNotEmpty ||
        notify.host != Uri.parse(GlobalEnvironment.origin).host ||
        notify.port != 443 ||
        notify.hasQuery ||
        notify.hasFragment) {
      return null;
    }

    final raw = params['biz_content']!;
    try {
      final biz = commerceMap(jsonDecode(raw));
      final amount =
          '${cents ~/ 100}.${(cents % 100).toString().padLeft(2, '0')}';
      if (biz['out_trade_no'] != payment['paymentNo'] ||
          biz['passback_params'] != orderId ||
          biz['total_amount'] != amount ||
          biz['product_code'] !=
              (page ? 'FAST_INSTANT_TRADE_PAY' : 'QUICK_WAP_WAY')) {
        return null;
      }
    } on FormatException {
      return null;
    }

    // Match the web shop: public Alipay parameters in the query and the
    // original signed JSON as the sole UTF-8 form field. Never reserialize it.
    final query = Map<String, String>.of(params)..remove('biz_content');
    final encoded = Uri(queryParameters: {'biz_content': raw}).query;
    return ShopWebCheckout._(
      Uri.parse(_endpoint).replace(queryParameters: query),
      Uint8List.fromList(utf8.encode(encoded)),
      Uri.parse(callback),
      order,
    );
  }

  bool isReturn(Uri uri) =>
      uri.scheme == 'https' &&
      uri.userInfo.isEmpty &&
      uri.host == _returnUrl.host &&
      uri.port == 443 &&
      (uri.path == _returnUrl.path || uri == _order);

  static bool isCashier(Uri uri) =>
      uri.scheme == 'https' &&
      uri.port == 443 &&
      uri.userInfo.isEmpty &&
      (uri.host == 'alipay.com' || uri.host.endsWith('.alipay.com'));

  static bool isWallet(Uri uri) =>
      (uri.scheme == 'alipays' || uri.scheme == 'alipay') &&
      uri.userInfo.isEmpty &&
      !uri.hasPort &&
      uri.host == 'platformapi' &&
      uri.path.toLowerCase() == '/startapp' &&
      uri.query.isNotEmpty;
}
