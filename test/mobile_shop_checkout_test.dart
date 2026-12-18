import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:saydian_app/domain/models.dart';
import 'package:saydian_app/domain/shop_delivery_address.dart';
import 'package:saydian_app/domain/module_visibility.dart';
import 'package:saydian_app/l10n/generated/app_localizations.dart';
import 'package:saydian_app/services/api_client.dart';
import 'package:saydian_app/services/app_controller.dart';
import 'package:saydian_app/services/app_payment_bridge.dart';
import 'package:saydian_app/services/global_environment.dart';
import 'package:saydian_app/services/local_health_store.dart';
import 'package:saydian_app/services/secure_vault.dart';
import 'package:saydian_app/services/shop_web_checkout.dart';
import 'package:saydian_app/services/wearable_bridge.dart';
import 'package:saydian_app/ui/global_shop_account_pages.dart';
import 'package:saydian_app/ui/global_shop_pages.dart';
import 'package:webview_flutter_platform_interface/webview_flutter_platform_interface.dart';

const _product = '11111111-1111-4111-8111-111111111111';
const _sku = '22222222-2222-4222-8222-222222222222';
const _order = '33333333-3333-4333-8333-333333333333';
const _address = '44444444-4444-4444-8444-444444444444';
const _callback =
    'https://app.saydian.cn/global/api/saydian-app/v2/billing/payments/alipay/return/$_order';
const _signature = '+Sample/Signature==';
String _biz(bool page) => jsonEncode({
  'out_trade_no': 'TEST-PAY-1',
  'subject': '赛电 W8 Ultra-R + & 黑色/米色',
  'total_amount': '2996.00',
  'passback_params': _order,
  'product_code': page ? 'FAST_INSTANT_TRADE_PAY' : 'QUICK_WAP_WAY',
});

Map<String, Object?> _payment({bool page = false}) => {
  'paymentNo': 'TEST-PAY-1',
  'businessType': 'commerce_order',
  'businessId': _order,
  'channel': page ? 'alipay_page' : 'alipay_wap',
  'status': 'pending',
  'amountCents': 299600,
  'currency': 'CNY',
  'invoke': {
    'type': 'FORM',
    'method': 'POST',
    'url': 'https://openapi.alipay.com/gateway.do',
    'fields': {
      'app_id': '2026000000000000',
      'method': page ? 'alipay.trade.page.pay' : 'alipay.trade.wap.pay',
      'format': 'JSON',
      'charset': 'utf-8',
      'sign_type': 'RSA2',
      'timestamp': '2026-12-13 08:00:00',
      'version': '1.0',
      'notify_url':
          'https://app.saydian.cn/global/api/saydian-app/v2/billing/payments/alipay/notify',
      'return_url': _callback,
      'biz_content': _biz(page),
      'sign': _signature,
    },
  },
};
const _items = [
  {'skuId': _sku, 'quantity': 2},
];
const _selection = {
  'id': _sku,
  'enabled': true,
  'stock': 27,
  'salePriceCents': 149800,
  'specification': '米色；圆形',
};
final _fingerprint = 'q1:${'a' * 64}';

Session _member(String id) => Session(
  accessToken: 'synthetic',
  refreshToken: '',
  expiresAt: DateTime.utc(2035),
  memberId: id,
  accountKey: 'global:$id',
  displayName: 'Test',
);

class _Wearable extends Fake implements WearableBridge {}

// Exercise the real Flutter route and capture the platform boundary. No request
// in this suite can reach a live wallet, member or Alipay gateway.
class _WebPlatform extends WebViewPlatform {
  final posts = <LoadRequestParams>[];
  bool finishLoad = true;
  late _Delegate delegate;

  @override
  PlatformNavigationDelegate createPlatformNavigationDelegate(
    PlatformNavigationDelegateCreationParams params,
  ) => delegate = _Delegate(params);

  @override
  PlatformWebViewController createPlatformWebViewController(
    PlatformWebViewControllerCreationParams params,
  ) => _WebController(params, this);

  @override
  PlatformWebViewWidget createPlatformWebViewWidget(
    PlatformWebViewWidgetCreationParams params,
  ) => _WebWidget(params);
}

class _WebWidget extends PlatformWebViewWidget {
  _WebWidget(super.params) : super.implementation();
  @override
  Widget build(BuildContext context) =>
      const SizedBox(key: Key('cashier-surface'));
}

class _Delegate extends PlatformNavigationDelegate {
  _Delegate(super.params) : super.implementation();
  late NavigationRequestCallback navigate;
  late PageEventCallback started;
  late PageEventCallback finished;
  late WebResourceErrorCallback error;
  @override
  Future<void> setOnNavigationRequest(
    NavigationRequestCallback callback,
  ) async => navigate = callback;
  @override
  Future<void> setOnPageStarted(PageEventCallback callback) async =>
      started = callback;
  @override
  Future<void> setOnPageFinished(PageEventCallback callback) async =>
      finished = callback;
  @override
  Future<void> setOnWebResourceError(WebResourceErrorCallback callback) async =>
      error = callback;
}

class _WebController extends PlatformWebViewController {
  _WebController(super.params, this.web) : super.implementation();
  final _WebPlatform web;
  late _Delegate delegate;
  @override
  Future<void> setPlatformNavigationDelegate(
    PlatformNavigationDelegate handler,
  ) async {
    delegate = handler as _Delegate;
  }

  @override
  Future<void> setJavaScriptMode(JavaScriptMode mode) async {}
  @override
  Future<void> loadRequest(LoadRequestParams params) async {
    web.posts.add(params);
    delegate.started(params.uri.toString());
    if (web.finishLoad) delegate.finished(params.uri.toString());
  }
}

class _Host extends Fake implements AppPaymentBridge, ShopPaymentHost {
  bool installed = false, missingPlugin = false;
  final signedOrders = <String>[];

  @override
  Future<bool> canStartShopPayment(String channel) async {
    if (missingPlugin) throw StateError('Unavailable');
    return installed && channel == 'alipay_app';
  }

  @override
  Future<AppPaymentResult> startAlipay(String signedOrder) async {
    signedOrders.add(signedOrder);
    return const AppPaymentResult(code: '9000', message: 'synthetic', raw: {});
  }
}

class _Shop {
  final web = _WebPlatform();
  final host = _Host();
  final vault = MemorySessionVault()..session = _member('a');
  final requests = <http.Request>[];
  final lease = ModuleVisibilityLease()
    ..replace({SayRingModule.mall}, const Duration(seconds: 300));
  bool readOnly = false,
      native = true,
      wap = true,
      paid = false,
      redirect = false;
  String region = 'CN', realm = 'global';
  List<Object?> intents = [];
  int orderCents = 299600;
  final addresses = <Map<String, Object?>>[
    {
      'id': _address,
      'isDefault': true,
      'countryCode': 'CN',
      'name': 'Test',
      'mobile': '+8613800000000',
      'province': '上海市',
      'city': '上海市',
      'district': '浦东新区',
      'detail': '模拟路1号',
    },
  ];
  Completer<void>? coupons;
  Completer<void>? holdOrder;
  void Function()? created;
  bool quoteMismatch = false;
  bool loseResponse = false;
  void Function()? beforeOrder;
  void Function(Map<String, Object?>)? beforePayment;
  late final controller = AppController(
    vault,
    GlobalSaydianApiClient(
      vault,
      client: MockClient(_handle),
      moduleVisibilityPlatform: defaultTargetPlatform == TargetPlatform.iOS
          ? 'ios'
          : 'android',
    ),
    MemoryHealthStore(),
    _Wearable(),
    paymentBridge: host,
    commerceEnabled: true,
    wellnessOnly: defaultTargetPlatform == TargetPlatform.iOS,
    moduleVisibility: lease,
  )..session = vault.session;
  _Shop() {
    WebViewPlatform.instance = web;
    addTearDown(controller.dispose);
  }

  List<http.Request> calls(String path) =>
      requests.where((r) => r.url.path.endsWith(path)).toList();
  Map<String, Object?> _caps(bool web) => {
    if (web) 'realm': realm,
    'checkout': {
      'enabled': true,
      'countryCodes': [region],
      'currency': 'CNY',
      'currencyExponent': 2,
    },
    'maintenance': {'readOnly': readOnly},
    'payments': [
      if (web)
        {
          'channel': 'alipay_page',
          'enabled': true,
          'environments': ['browser'],
        },
      {
        'channel': web ? 'alipay_wap' : 'alipay_app',
        'enabled': web ? wap : native,
        'environments': web ? ['browser'] : ['android', 'ios'],
      },
      {
        'channel': 'wechat_app',
        'enabled': true,
        'environments': ['android'],
      },
    ],
  };

  Future<http.Response> _handle(http.Request request) async {
    requests.add(request);
    final path = request.url.path;
    http.Response reply(Object? data, {bool raw = false}) => http.Response(
      jsonEncode(raw ? data : {'code': 200, 'data': data}),
      200,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );
    if (path == GlobalEnvironment.shopWebCapabilitiesPath) {
      if (redirect) {
        return http.Response(
          '',
          302,
          headers: {'location': 'https://example.invalid/'},
        );
      }
      return reply(_caps(true), raw: true);
    }
    if (path.endsWith('/commerce/capabilities')) return reply(_caps(false));
    if (path.endsWith('/products/$_product')) {
      return reply({
        'id': _product,
        'name': 'W8 Ultra-R',
        'status': 'PUBLISHED',
        'skus': [
          {
            'id': '55555555-5555-4555-8555-555555555555',
            'enabled': true,
            'stock': 25,
            'salePriceCents': 149800,
            'specification': '黑色；圆形',
          },
          _selection,
        ],
      });
    }
    if (path.endsWith('/favorites') || path.endsWith('/coupons')) {
      if (path.endsWith('/coupons')) await coupons?.future;
      return reply([]);
    }
    if (path.endsWith('/cart') || path.endsWith('/cart/items')) {
      return reply({
        'items': [
          {
            ..._items.single,
            'id': 'row',
            'selected': true,
            'available': true,
            'sku': {
              ..._selection,
              'product': {'id': _product, 'name': 'W8 Ultra-R'},
            },
          },
        ],
      });
    }
    if (path.endsWith('/addresses') && request.method == 'GET') {
      return reply(addresses);
    }
    if (path.endsWith('/addresses') || path.endsWith('/addresses/$_address')) {
      final address = {
        ...jsonDecode(utf8.decode(request.bodyBytes)) as Map<String, dynamic>,
        'id': request.method == 'PATCH' || addresses.isEmpty
            ? _address
            : _product,
      };
      addresses.removeWhere((row) => row['id'] == address['id']);
      addresses.add(address);
      return reply(address);
    }
    if (path.endsWith('/orders/preview')) {
      final id = jsonDecode(request.body)['addressId'];
      return reply({
        'address': {
          ...addresses.firstWhere((a) => a['id'] == id),
          if (quoteMismatch) 'id': _sku,
        },
        'quote': {
          'currency': 'CNY',
          'currencyExponent': 2,
          'subtotalCents': 299600,
          'payableCents': 299600,
          'fingerprint': _fingerprint,
        },
      });
    }
    if (path.endsWith('/orders') && request.method == 'GET') {
      return reply([
        for (final current in [true, false])
          {
            'id': current ? _order : _product,
            'orderNo': current ? 'CURRENT' : 'LEGACY',
            'source': current ? 'commerce' : 'legacy',
            if (current) 'executionOwner': 'NEW_SYSTEM',
            'status': 'PENDING_PAYMENT',
            'readOnly': !current,
            'currency': 'CNY',
            'currencyExponent': 2,
            'payableCents': 299600,
            'items': [
              {
                'nameSnapshot': 'W8 Ultra-R',
                'specificationSnapshot': '米色；圆形',
                'quantity': 2,
              },
            ],
          },
      ]);
    }
    if (path.endsWith('/orders')) {
      created?.call();
      if (loseResponse) throw http.ClientException('timeout');
      return reply({'id': _order});
    }
    if (path.endsWith('/orders/$_order')) {
      await holdOrder?.future;
      beforeOrder?.call();
      return reply({
        'id': _order,
        'orderNo': 'SYNTHETIC',
        'status': paid ? 'PAID' : 'PENDING_PAYMENT',
        'currency': 'CNY',
        'countryCode': 'CN',
        'currencyExponent': 2,
        'readOnly': false,
        'payableCents': orderCents,
        'allowedActions': paid ? [] : ['PAY', 'CANCEL'],
        'paymentIntents': intents,
      });
    }
    if (path.endsWith('/billing/payments')) {
      final body = jsonDecode(request.body);
      if (body['platform'] == 'h5') {
        final payment = _payment(page: body['channel'] == 'alipay_page');
        beforePayment?.call(payment);
        return reply(payment);
      }
      return reply({
        'id': 'payment',
        'businessType': 'commerce_order',
        'businessId': _order,
        'channel': 'alipay_app',
        'status': 'pending',
        'platform': 'ios',
        'amountCents': 299600,
        'currency': 'CNY',
        'invoke': {'orderString': 'provider-signed-order'},
      });
    }
    return http.Response('{}', 404);
  }
}

Finder _key(String name) => find.byKey(Key(name));

Future<void> _open(WidgetTester tester, _Shop shop, {bool cart = false}) async {
  tester.view.physicalSize = Size(cart ? 375 : 430, cart ? 812 : 932);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      locale: const Locale('zh', 'CN'),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(cart ? 2 : 1)),
        child: child!,
      ),
      home: GlobalShopProductPage(
        controller: shop.controller,
        productId: _product,
      ),
    ),
  );
  await tester.pumpAndSettle();
  expect(find.text('当前收货市场暂未开放下单。'), findsNothing);
  expect(
    tester.widget<OutlinedButton>(_key('global-product-add-cart')).onPressed,
    isNotNull,
  );
  expect(
    tester.widget<FilledButton>(_key('global-product-buy-now')).onPressed,
    isNotNull,
  );
  await tester.ensureVisible(find.text('米色；圆形'));
  await tester.pumpAndSettle();
  expect(find.text('米色；圆形').hitTestable(), findsOneWidget);
  await tester.tap(find.text('米色；圆形'));
  await tester.pumpAndSettle();
  await tester.ensureVisible(find.byIcon(Icons.add));
  await tester.pumpAndSettle();
  expect(find.byIcon(Icons.add).hitTestable(), findsOneWidget);
  await tester.tap(find.byIcon(Icons.add));
  await tester.pumpAndSettle();
  if (cart) {
    await tester.tap(_key('global-product-add-cart'));
    await tester.pumpAndSettle();
    expect(
      jsonDecode(shop.calls('/cart/items').single.body),
      containsPair('quantity', 2),
    );
    expect(
      jsonDecode(shop.calls('/cart/items').single.body),
      containsPair('skuId', _sku),
    );
    await tester.tap(find.byIcon(Icons.shopping_cart_outlined));
    await tester.pumpAndSettle();
    await tester.tap(_key('global-cart-checkout'));
  } else {
    await tester.tap(_key('global-product-buy-now'));
  }
  await tester.pumpAndSettle();
  if (shop.addresses.isEmpty) {
    expect(_key('global-shop-address-edit-page'), findsOneWidget);
    expect(shop.calls('/orders/preview'), isEmpty);
    return;
  }
  expect(_key('global-shop-checkout-page'), findsOneWidget);
  expect(
    jsonDecode(shop.calls('/orders/preview').single.body)['items'],
    _items,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await ChinaDeliveryRegions.load();
  });
  tearDown(() => debugDefaultTargetPlatformOverride = null);
  for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
    test('$platform release still requires the server mall lease', () {
      debugDefaultTargetPlatformOverride = platform;
      final c = AppController.production(allowAutomaticWearableRestore: false);
      addTearDown(c.dispose);
      expect(c.commerceEnabled, isFalse);
      c.moduleVisibility!.replace({
        SayRingModule.mall,
      }, const Duration(seconds: 300));
      expect(
        c.commerceEnabled,
        const bool.fromEnvironment(
          'SAY_RING_COMMERCE_ENABLED',
          defaultValue: true,
        ),
      );
      c.moduleVisibility!.close();
      expect(c.commerceEnabled, isFalse);
    });
  }
  for (final changed in [false, true]) {
    testWidgets(
      'resume rechecks the original order without placing or charging it (already paid: $changed)',
      (tester) async {
        final shop = _Shop()..native = false;
        tester.view.physicalSize = const Size(375, 812);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          MaterialApp(
            locale: const Locale('zh', 'CN'),
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(changed ? 2 : 1)),
              child: child!,
            ),
            home: GlobalShopOrdersPage(
              controller: shop.controller,
              openProduct: (_, _) {},
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(_key('global-order-resume-$_product'), findsNothing);
        final resume = _key('global-order-resume-$_order');
        await tester.ensureVisible(resume);
        shop.paid = changed;
        await tester.tap(resume);
        await tester.pumpAndSettle();
        expect(shop.calls('/orders/$_order').single.method, 'GET');
        expect(
          _key('global-payment-web'),
          changed ? findsNothing : findsOneWidget,
        );
        expect(find.text('已付款'), changed ? findsOneWidget : findsNothing);
        expect(shop.calls('/orders').where((r) => r.method == 'POST'), isEmpty);
        expect(shop.calls('/billing/payments'), isEmpty);
        expect(shop.web.posts, isEmpty);
        await tester.tap(find.byType(BackButton));
        await tester.pumpAndSettle();
        expect(find.textContaining('CURRENT'), findsOneWidget);
        shop.controller.session = _member('b');
        // ignore: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member
        shop.controller.notifyListeners();
        await tester.pumpAndSettle();
        expect(find.textContaining('CURRENT'), findsNothing);
        expect(resume, findsNothing);
        expect(tester.takeException(), isNull);
      },
      variant: const TargetPlatformVariant({
        TargetPlatform.iOS,
        TargetPlatform.android,
      }),
    );
  }

  const mobile = TargetPlatformVariant({
    TargetPlatform.iOS,
    TargetPlatform.android,
  });

  void useClipboard(WidgetTester tester, String text, VoidCallback onRead) {
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method != 'Clipboard.getData') return null;
      onRead();
      return {'text': text};
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
  }

  testWidgets(
    'address save stays reachable above keyboard, bad paste leaves edits intact',
    (tester) async {
      final shop = _Shop()..addresses.clear();
      useClipboard(tester, 'incomplete address', () {});
      await _open(tester, shop, cart: true);
      await tester.enterText(_key('shop-recipient'), '未填写完');
      await tester.tap(_key('shop-paste-address'));
      await tester.pumpAndSettle();
      expect(find.text('未填写完'), findsOneWidget);
      await tester.pump(const Duration(seconds: 6));
      await tester.pumpAndSettle();
      await tester.ensureVisible(_key('shop-street'));
      await tester.enterText(_key('shop-street'), '模拟街道');
      tester.view.viewInsets = const FakeViewPadding(bottom: 315);
      await tester.pumpAndSettle();
      final save = _key('global-address-save');
      expect(tester.getBottomRight(save).dy, lessThan(812 - 315));
      expect(save.hitTestable(), findsOneWidget);
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(shop.calls('/addresses'), hasLength(1));
      expect(shop.calls('/orders'), isEmpty);
      expect(tester.takeException(), isNull);
    },
    variant: mobile,
  );

  testWidgets(
    'a municipality needs no second city tap and the district remains editable',
    (tester) async {
      final shop = _Shop()..addresses.clear();
      await _open(tester, shop);
      await tester.tap(_key('shop-pick-region'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('北京市'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('朝阳区'));
      await tester.pumpAndSettle();
      expect(find.text('北京市 朝阳区'), findsOneWidget);
      await tester.tap(_key('shop-region-manual'));
      await tester.pumpAndSettle();
      expect(find.text('北京市'), findsNWidgets(2));
      expect(find.text('朝阳区'), findsOneWidget);
      expect(shop.calls('/addresses'), hasLength(1));
    },
  );

  testWidgets(
    'available native options stay explicit and never trigger an automatic charge',
    (tester) async {
      final shop = _Shop();
      shop.host.installed = true;
      await _open(tester, shop);
      expect(find.text('提交订单'), findsOneWidget);
      await tester.tap(_key('global-place-order'));
      await tester.pumpAndSettle();
      expect(_key('global-payment-alipay'), findsOneWidget);
      expect(_key('global-payment-web'), findsOneWidget);
      expect(shop.calls('/billing/payments'), isEmpty);
      expect(shop.host.signedOrders, isEmpty);
      expect(shop.web.posts, isEmpty);
    },
    variant: mobile,
  );

  testWidgets(
    'picking a saved address uses one GET and prices the selected address immediately',
    (tester) async {
      final shop = _Shop();
      shop.addresses.insert(0, {
        ...shop.addresses.first,
        'id': _product,
        'name': '第二位',
        'isDefault': false,
      });
      await _open(tester, shop);
      expect(find.textContaining('Test'), findsOneWidget);
      await tester.tap(_key('shop-address-picker'));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('第二位'));
      await tester.pumpAndSettle();
      expect(shop.calls('/addresses'), hasLength(1));
      expect(
        shop
            .calls('/orders/preview')
            .map((r) => jsonDecode(r.body)['addressId']),
        [_address, _product],
      );
      await tester.tap(_key('global-place-order'));
      await tester.pumpAndSettle();
      expect(
        jsonDecode(shop.calls('/orders').single.body)['addressId'],
        _product,
      );
      expect(shop.calls('/billing/payments'), hasLength(1));
    },
  );

  for (final cart in [false, true]) {
    testWidgets(
      'first address, explicit paste, edit, use saved id and pay once (cart=$cart)',
      (tester) async {
        final shop = _Shop()..addresses.clear();
        var reads = 0;
        useClipboard(
          tester,
          '测试用户 138 0000 0000 广东省深圳市南山区示例街1号',
          () => reads++,
        );
        await _open(tester, shop, cart: cart);
        expect(reads, 0);
        expect(_key('global-shop-addresses-page'), findsNothing);
        expect(find.text('保存并使用'), findsOneWidget);
        await tester.tap(_key('shop-paste-address'));
        await tester.pumpAndSettle();
        expect(reads, 1);
        expect(find.text('广东省 深圳市 南山区'), findsOneWidget);
        expect(find.text('测试用户'), findsOneWidget);
        expect(shop.calls('/addresses'), hasLength(1));
        await tester.ensureVisible(_key('shop-street'));
        await tester.enterText(_key('shop-street'), '示例街2号');
        await tester.tap(_key('global-address-save'));
        await tester.tap(_key('global-address-save'));
        await tester.pumpAndSettle();
        expect(shop.calls('/addresses').map((e) => e.method), ['GET', 'POST']);
        expect(shop.addresses.single, containsPair('detail', '示例街2号'));
        expect(shop.addresses.single['mobile'], '+8613800000000');
        expect(find.textContaining('示例街2号'), findsOneWidget);
        expect(_key('shop-confirm-amount'), findsOneWidget);
        expect(shop.calls('/orders'), isEmpty);
        expect(shop.calls('/billing/payments'), isEmpty);
        expect(
          jsonDecode(shop.calls('/orders/preview').single.body)['addressId'],
          _address,
        );
        await tester.tap(_key('global-place-order'));
        await tester.pumpAndSettle();
        expect(_key('global-shop-cashier'), findsOneWidget);
        expect(
          jsonDecode(shop.calls('/orders').single.body)['addressId'],
          _address,
        );
        expect(shop.calls('/billing/payments'), hasLength(1));
      },
      variant: mobile,
    );
  }

  testWidgets(
    'region search and phone validation work without clipboard or screen hops',
    (tester) async {
      final shop = _Shop()..addresses.clear();
      await _open(tester, shop);
      await tester.enterText(_key('shop-recipient'), '测试收货');
      await tester.enterText(_key('shop-phone'), '+86 138-0000-0000-123');
      await tester.tap(_key('shop-pick-region'));
      await tester.pumpAndSettle();
      await tester.enterText(_key('shop-region-search'), '深圳南山');
      await tester.pumpAndSettle();
      await tester.tap(find.text('广东省 深圳市 南山区'));
      await tester.pumpAndSettle();
      await tester.enterText(_key('shop-street'), '模拟路1号');
      await tester.tap(_key('global-address-save'));
      await tester.pumpAndSettle();
      expect(shop.calls('/addresses'), hasLength(1));
      await tester.enterText(_key('shop-phone'), '+86 138-0000-0000');
      await tester.tap(_key('global-address-save'));
      await tester.pumpAndSettle();
      expect(shop.addresses.single['city'], '深圳市');
      expect(shop.addresses.single['mobile'], '+8613800000000');
      expect(shop.calls('/orders'), isEmpty);
    },
  );

  testWidgets(
    'new address is used even with a default, editing from the picker returns to quote',
    (tester) async {
      final shop = _Shop();
      useClipboard(tester, '收件人：朋友 139-0000-0000 北京市朝阳区示例路1号', () {});
      await _open(tester, shop);
      await tester.tap(_key('shop-address-picker'));
      await tester.pumpAndSettle();
      expect(shop.calls('/addresses'), hasLength(1));
      await tester.tap(find.byIcon(Icons.add));
      await tester.pumpAndSettle();
      await tester.tap(_key('shop-paste-address'));
      await tester.pumpAndSettle();
      await tester.tap(_key('global-address-save'));
      await tester.pumpAndSettle();
      expect(find.textContaining('朋友'), findsOneWidget);
      expect(shop.calls('/addresses'), hasLength(2));
      expect(shop.addresses.first['isDefault'], true);
      expect(shop.addresses.last['isDefault'], false);
      await tester.tap(_key('shop-address-picker'));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.edit_outlined).last);
      await tester.pumpAndSettle();
      await tester.enterText(_key('shop-street'), '模拟路2号');
      await tester.tap(_key('global-address-save'));
      await tester.pumpAndSettle();
      expect(find.textContaining('模拟路2号'), findsOneWidget);
      expect(shop.calls('/addresses/$_address').single.method, 'PATCH');
      expect(
        shop
            .calls('/orders/preview')
            .map((r) => jsonDecode(r.body)['addressId']),
        [_address, _product, _address],
      );
      expect(shop.calls('/orders'), isEmpty);
    },
  );

  testWidgets(
    'coupons can still be loading when the default address has a usable quote',
    (tester) async {
      final shop = _Shop()..coupons = Completer<void>();
      await _open(tester, shop);
      expect(_key('shop-confirm-amount'), findsOneWidget);
      expect(
        tester.widget<FilledButton>(_key('global-place-order')).onPressed,
        isNotNull,
      );
      shop.coupons!.complete();
      await tester.pumpAndSettle();
      expect(shop.calls('/orders/preview'), hasLength(1));
    },
  );

  testWidgets('account change invalidates a pasted address before saving', (
    tester,
  ) async {
    final shop = _Shop()..addresses.clear();
    useClipboard(tester, '朋友 13900000000 北京市朝阳区示例路1号', () {});
    await _open(tester, shop);
    await tester.tap(_key('shop-paste-address'));
    await tester.pumpAndSettle();
    expect(find.text('朋友'), findsOneWidget);
    shop.controller.session = _member('other');
    // ignore: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member
    shop.controller.notifyListeners();
    await tester.pumpAndSettle();
    expect(find.text('朋友'), findsNothing);
    expect(_key('global-address-save'), findsNothing);
    expect(shop.calls('/addresses'), hasLength(1));
  });

  testWidgets('different address id in the quote never enables ordering', (
    tester,
  ) async {
    final shop = _Shop()..quoteMismatch = true;
    await _open(tester, shop);
    expect(_key('shop-confirm-amount'), findsNothing);
    expect(
      tester.widget<FilledButton>(_key('global-place-order')).onPressed,
      isNull,
    );
    expect(shop.calls('/orders'), isEmpty);
  });

  for (final stop in [
    'amount',
    'native',
    'paid',
    'prior intent',
    'uncertain',
    'back',
    'wap closed',
  ]) {
    testWidgets('do not invoke a new web cashier on $stop', (tester) async {
      final shop = _Shop();
      await _open(tester, shop);
      switch (stop) {
        case 'amount':
          shop.orderCents++;
        case 'native':
          shop.created = () {
            shop.host.installed = true;
          };
        case 'paid':
          shop.paid = true;
        case 'prior intent':
          shop.intents = [
            {'status': 'PENDING', 'channel': 'alipay_wap'},
          ];
        case 'uncertain':
          shop.loseResponse = true;
        case 'back':
          shop.holdOrder = Completer<void>();
        case 'wap closed':
          shop.created = () {
            shop.wap = false;
          };
      }
      await tester.tap(_key('global-place-order'));
      if (stop == 'back') {
        for (var i = 0; i < 6; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        expect(_key('global-shop-payment-page'), findsOneWidget);
        await tester.tap(find.byType(BackButton));
        await tester.pump(const Duration(milliseconds: 450));
        shop.holdOrder!.complete();
      }
      await tester.pumpAndSettle();
      if (stop == 'uncertain') {
        shop.loseResponse = false;
        await tester.tap(_key('global-place-order'));
        await tester.pumpAndSettle();
        expect(shop.calls('/orders'), hasLength(2));
        final posts = shop.calls('/orders');
        expect(
          posts.first.headers['Idempotency-Key'],
          posts.last.headers['Idempotency-Key'],
        );
        expect(_key('global-payment-web'), findsOneWidget);
      } else {
        expect(shop.calls('/orders'), hasLength(1));
      }
      if (stop == 'amount') expect(_key('global-payment-web'), findsOneWidget);
      if (stop == 'paid') expect(find.text('已付款'), findsOneWidget);
      expect(shop.web.posts, isEmpty);
      expect(shop.calls('/billing/payments'), isEmpty);
      expect(shop.host.signedOrders, isEmpty);
    });
  }

  for (final cart in [false, true]) {
    testWidgets(
      'CN W8 ${cart ? 'cart' : 'buy now'} continues the exact V2 order on H5',
      (tester) async {
        final shop = _Shop()..native = !cart;
        shop.host.installed = cart;
        await _open(tester, shop, cart: cart);
        expect(find.text('提交并支付'), findsOneWidget);
        expect(find.textContaining('支付宝'), findsWidgets);
        expect(shop.web.posts, isEmpty);
        expect(shop.calls('/billing/payments'), isEmpty);
        final reads = shop
            .calls(GlobalEnvironment.shopWebCapabilitiesPath)
            .length;
        await tester.tap(_key('global-place-order'));
        await tester.tap(_key('global-place-order'));
        await tester.pumpAndSettle();
        final post = shop.calls('/orders').single;
        expect(post.headers['Idempotency-Key'], startsWith('app-'));
        expect(jsonDecode(post.body), {
          'addressId': _address,
          'items': _items,
          'expectedQuote': _fingerprint,
          'pointCents': 0,
        });
        expect(
          shop.calls(GlobalEnvironment.shopWebCapabilitiesPath),
          hasLength(reads + 2),
        );
        expect(shop.calls('/orders/$_order'), hasLength(1));
        expect(_key('global-payment-alipay'), findsNothing);
        expect(_key('global-shop-cashier'), findsOneWidget);
        expect(_key('cashier-surface'), findsOneWidget);
        final request = shop.calls('/billing/payments').single;
        expect(request.url.path, '/global/api/saydian-app/v2/billing/payments');
        expect(request.headers['Authorization'], 'Bearer synthetic');
        expect(jsonDecode(request.body), {
          'businessId': _order,
          'businessType': 'commerce_order',
          'channel': 'alipay_wap',
          'platform': 'h5',
          'idempotencyKey': 'commerce-payment:$_order:alipay_wap',
        });
        final checkout = shop.web.posts.single;
        expect(checkout.uri.host, 'openapi.alipay.com');
        expect(checkout.uri.queryParameters['sign'], _signature);
        expect(
          checkout.uri.queryParameters.containsKey('biz_content'),
          isFalse,
        );
        expect(checkout.uri.toString(), isNot(contains('synthetic')));
        expect(checkout.method, LoadRequestMethod.post);
        expect(checkout.headers.keys, ['Content-Type']);
        expect(Uri.splitQueryString(utf8.decode(checkout.body!)), {
          'biz_content': _biz(false),
        });
        expect(find.text('已付款'), findsNothing);
        final probes = shop.calls(GlobalEnvironment.shopWebCapabilitiesPath);
        expect(probes, isNotEmpty);
        for (final req in probes) {
          expect(req.url.origin, GlobalEnvironment.origin);
          expect(req.method, 'GET');
          expect(req.url.hasQuery, isFalse);
          expect(req.followRedirects, isFalse);
          expect(req.headers.containsKey('authorization'), isFalse);
          expect(req.headers.containsKey('cookie'), isFalse);
        }
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pump(const Duration(milliseconds: 500));
        expect(_key('global-shop-cashier'), findsOneWidget);
        shop.paid = true;
        expect(
          await shop.web.delegate.navigate(
            const NavigationRequest(
              url: '$_callback?trade_status=TRADE_SUCCESS',
              isMainFrame: true,
            ),
          ),
          NavigationDecision.prevent,
        );
        await tester.pumpAndSettle();
        expect(find.text('已付款'), findsOneWidget);
        expect(_key('global-payment-web'), findsNothing);
        expect(shop.calls('/orders'), hasLength(1));
        expect(shop.calls('/billing/payments'), hasLength(1));
        expect(shop.vault.globalCommerceDrafts, isEmpty);
      },
      variant: const TargetPlatformVariant({
        TargetPlatform.iOS,
        TargetPlatform.android,
      }),
    );
  }
  testWidgets(
    'web checkout closing between preview and confirmation does not create an order',
    (tester) async {
      final shop = _Shop();
      await _open(tester, shop);
      shop.wap = false;
      await tester.tap(_key('global-place-order'));
      await tester.pumpAndSettle();
      expect(shop.calls('/orders'), isEmpty);
      expect(
        tester.widget<FilledButton>(_key('global-place-order')).onPressed,
        isNull,
      );
      shop.wap = true;
      await tester.scrollUntilVisible(
        _key('global-retry-payment-options'),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(_key('global-retry-payment-options'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<FilledButton>(_key('global-place-order')).onPressed,
        isNotNull,
      );
      expect(shop.calls('/orders'), isEmpty);
    },
    variant: const TargetPlatformVariant({
      TargetPlatform.iOS,
      TargetPlatform.android,
    }),
  );

  test(
    'only iOS Alipay creates an App intent, SDK success is not settlement',
    () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      final shop = _Shop();
      shop.host.installed = true;
      await shop.controller.startGlobalShopPayment(
        orderId: _order,
        provider: AppPaymentProvider.alipay,
        idempotencyKey: 'test-payment',
      );
      final request = shop.calls('/billing/payments').single;
      expect(jsonDecode(request.body), {
        'businessId': _order,
        'businessType': 'commerce_order',
        'platform': 'ios',
        'channel': 'alipay_app',
        'idempotencyKey': 'test-payment',
      });
      expect(shop.host.signedOrders, ['provider-signed-order']);
      expect(shop.web.posts, isEmpty);
      expect(shop.calls(GlobalEnvironment.shopWebCapabilitiesPath), isEmpty);
      expect(
        (await shop.controller.loadGlobalShopOrder(_order))['status'],
        'PENDING_PAYMENT',
      );
    },
  );
  test(
    'missing native integration falls back before reserving a channel',
    () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      final shop = _Shop();
      shop.host.missingPlugin = true;
      final opened = <ShopWebCheckout>[];
      await shop.controller.openGlobalShopWebPayment(
        _order,
        open: (c) async => opened.add(c),
      );
      expect(
        opened.single.gateway.queryParameters['method'],
        'alipay.trade.wap.pay',
      );
      expect(shop.calls('/billing/payments'), hasLength(1));
    },
  );
  for (final failure in [
    'maintenance',
    'region',
    'realm',
    'redirect',
    'no WAP',
    'new owner',
    'closed mall',
    'paid',
    'app pending',
    'mixed channels',
  ]) {
    test('H5 handoff blocked for $failure', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      final shop = _Shop();
      switch (failure) {
        case 'maintenance':
          shop.readOnly = true;
        case 'region':
          shop.region = 'US';
        case 'realm':
          shop.realm = 'domestic';
        case 'redirect':
          shop.redirect = true;
        case 'no WAP':
          shop.wap = false;
        case 'new owner':
          shop.beforeOrder = () => shop.controller.session = _member('b');
        case 'closed mall':
          shop.beforeOrder = shop.lease.close;
        case 'paid':
          shop.paid = true;
        case 'app pending':
          shop.intents = [
            {'status': 'PENDING', 'channel': 'alipay_app'},
          ];
        case 'mixed channels':
          shop.intents = [
            {'status': 'PENDING', 'channel': 'alipay_wap'},
            {'status': 'PENDING', 'channel': 'alipay_page'},
          ];
      }
      await expectLater(
        shop.controller.openGlobalShopWebPayment(
          _order,
          open: (_) async => fail('unexpected dispatch'),
        ),
        throwsA(isA<ApiException>()),
      );
      expect(shop.web.posts, isEmpty);
      expect(shop.calls('/billing/payments'), isEmpty);
    });
  }
  test(
    'Android reuses an existing H5 payment and never reserves native payment over it',
    () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      final shop = _Shop()
        ..intents = [
          {'channel': 'alipay_wap', 'status': 'CREATED'},
        ];
      shop.host.installed = true;
      await expectLater(
        shop.controller.startGlobalShopPayment(
          orderId: _order,
          provider: AppPaymentProvider.alipay,
          idempotencyKey: 'test-payment',
        ),
        throwsA(isA<ApiException>()),
      );
      final opened = <ShopWebCheckout>[];
      await shop.controller.openGlobalShopWebPayment(
        _order,
        open: (c) async => opened.add(c),
      );
      expect(opened.single.isReturn(Uri.parse(_callback)), isTrue);
      expect(shop.host.signedOrders, isEmpty);
      expect(shop.calls('/billing/payments'), hasLength(1));
    },
  );
  testWidgets(
    'closing and reopening checks the original order and never trusts a return URL',
    (tester) async {
      final shop = _Shop();
      await _open(tester, shop);
      await tester.tap(_key('global-place-order'));
      await tester.pumpAndSettle();
      Future<void> open() async {
        await tester.tap(_key('global-payment-web'));
        await tester.pumpAndSettle();
        expect(_key('cashier-surface'), findsOneWidget);
      }

      expect(_key('cashier-surface'), findsOneWidget);
      final previous = shop.calls('/orders/$_order').length;
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(shop.calls('/orders/$_order'), hasLength(previous + 1));
      await open();
      expect(
        await shop.web.delegate.navigate(
          const NavigationRequest(
            url: '$_callback?trade_status=TRADE_SUCCESS',
            isMainFrame: true,
          ),
        ),
        NavigationDecision.prevent,
      );
      await tester.pumpAndSettle();
      for (var i = 0; i < 3; i++) {
        await tester.pump(const Duration(seconds: 2));
      }
      await tester.pumpAndSettle();
      expect(find.text('已付款'), findsNothing);
      expect(shop.calls('/orders'), hasLength(1));
      final attempts = shop.calls('/billing/payments');
      expect(attempts, hasLength(2));
      expect(attempts.first.body, attempts.last.body);
      expect(_key('global-payment-web'), findsOneWidget);
    },
  );

  group('cashier recovery', () {
    const wallet = 'alipays://platformapi/startApp?appId=100';
    const launcher = MethodChannel('plugins.flutter.io/url_launcher');
    final launches = <String>[];
    var installed = false;
    setUp(() {
      launches.clear();
      installed = false;
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(launcher, (call) async {
        expect(call.method, 'launch');
        launches.add((call.arguments as Map)['url'] as String);
        return installed;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(launcher, null));
    });
    const cashier = 'https://mclient.alipay.com/cashier';
    const offline = WebResourceError(
      errorCode: -1009,
      description: 'offline',
      isForMainFrame: true,
    );
    const interrupted = WebResourceError(
      errorCode: 102,
      description: 'Frame load interrupted',
      isForMainFrame: true,
      url: wallet,
    );
    Future<_Shop> checkout(
      WidgetTester tester, {
      bool finishLoad = true,
    }) async {
      final shop = _Shop();
      shop.web.finishLoad = finishLoad;
      await _open(tester, shop);
      await tester.tap(_key('global-place-order'));
      if (finishLoad) {
        await tester.pumpAndSettle();
      } else {
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        await tester.pump(const Duration(seconds: 1));
        await tester.pump();
      }
      expect(_key('cashier-surface'), findsOneWidget);
      return shop;
    }

    testWidgets('blocked probes do not replace a working cashier', (
      tester,
    ) async {
      final shop = await checkout(tester);
      final web = shop.web.delegate;
      for (final url in [
        'about:blank',
        'alipay://alipayclient/?mock=1',
        'https://mclient.alipay.com.fake.invalid/',
        'intent://other/',
        'javascript:alert(1)',
      ]) {
        expect(
          await web.navigate(NavigationRequest(url: url, isMainFrame: true)),
          NavigationDecision.prevent,
        );
        await tester.pump();
        expect(_key('cashier-surface'), findsOneWidget, reason: url);
      }
      web.started('');
      web.finished('about:blank');
      await tester.pump();
      expect(_key('cashier-surface'), findsOneWidget);
      expect(
        await web.navigate(
          const NavigationRequest(url: cashier, isMainFrame: true),
        ),
        NavigationDecision.navigate,
      );
      expect(shop.web.posts, hasLength(1));
      expect(launches, isEmpty);
    }, variant: mobile);

    testWidgets('wallet cancellation and WebKit 102 leave H5 usable', (
      tester,
    ) async {
      final shop = await checkout(tester);
      final web = shop.web.delegate;
      expect(
        await web.navigate(
          const NavigationRequest(url: wallet, isMainFrame: true),
        ),
        NavigationDecision.prevent,
      );
      await tester.pump();
      expect(launches, [wallet]);
      web.error(interrupted);
      // Android WebView can finish the URL we explicitly prevented.
      web.finished(wallet);
      await tester.pump(const Duration(seconds: 31));
      expect(_key('cashier-surface'), findsOneWidget);
      expect(
        await web.navigate(
          const NavigationRequest(url: _callback, isMainFrame: true),
        ),
        NavigationDecision.prevent,
      );
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 2));
      await tester.pump(const Duration(seconds: 2));
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(_key('global-payment-web'), findsOneWidget);
      expect(find.text('已付款'), findsNothing);
      expect(shop.calls('/billing/payments'), hasLength(1));
    }, variant: mobile);

    testWidgets(
      'a redirected wallet can fall back to a late cashier document',
      (tester) async {
        final shop = await checkout(tester, finishLoad: false);
        final web = shop.web.delegate;
        await web.navigate(
          const NavigationRequest(url: wallet, isMainFrame: true),
        );
        await tester.pump();
        web.error(interrupted);
        await tester.pump(const Duration(milliseconds: 300));
        expect(
          await web.navigate(
            const NavigationRequest(url: cashier, isMainFrame: true),
          ),
          NavigationDecision.navigate,
        );
        web.started(cashier);
        web.finished(cashier);
        await tester.pumpAndSettle();
        await tester.pump(const Duration(seconds: 31));
        expect(_key('cashier-surface'), findsOneWidget);
        expect(shop.web.posts, hasLength(1));
      },
    );

    testWidgets('no wallet and no H5 document gives a bounded way back', (
      tester,
    ) async {
      final shop = await checkout(tester, finishLoad: false);
      final web = shop.web.delegate;
      web.finished('');
      await web.navigate(
        const NavigationRequest(url: wallet, isMainFrame: true),
      );
      await tester.pump();
      web.error(interrupted);
      web.finished(wallet);
      await tester.pump(const Duration(seconds: 10));
      expect(_key('global-cashier-retry'), findsOneWidget);
      expect(find.text('未能打开支付宝，请确认已安装。订单已保留。'), findsOneWidget);
      expect(shop.web.posts, hasLength(1));
      expect(shop.calls('/orders'), hasLength(1));
    });

    testWidgets(
      'only one foreground handoff and a fresh order check on return',
      (tester) async {
        installed = true;
        final shop = await checkout(tester, finishLoad: false);
        final web = shop.web.delegate;
        for (final main in [false, true, true]) {
          expect(
            await web.navigate(
              NavigationRequest(url: wallet, isMainFrame: main),
            ),
            NavigationDecision.prevent,
          );
          await tester.pump();
          expect(launches, main ? [wallet] : isEmpty);
        }
        web.finished(wallet);
        final checks = shop.calls('/orders/$_order').length;
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        web.error(interrupted);
        await tester.pump(const Duration(seconds: 40));
        shop.paid = true;
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pumpAndSettle();
        expect(shop.calls('/orders/$_order').length, greaterThan(checks));
        expect(shop.calls('/orders'), hasLength(1));
        expect(shop.calls('/billing/payments'), hasLength(1));
        expect(find.text('已付款'), findsOneWidget);
      },
      variant: mobile,
    );

    testWidgets('a successful launcher without an app switch cannot hang', (
      tester,
    ) async {
      installed = true;
      final shop = await checkout(tester, finishLoad: false);
      await shop.web.delegate.navigate(
        const NavigationRequest(url: wallet, isMainFrame: true),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 10));
      expect(_key('global-cashier-retry'), findsOneWidget);
      expect(launches, [wallet]);
      expect(shop.web.posts, hasLength(1));
    });

    testWidgets('an unexpected document cannot remain visible', (tester) async {
      final shop = await checkout(tester);
      final web = shop.web.delegate;
      const url = 'https://mclient.alipay.com.fake.invalid/';
      expect(
        await web.navigate(
          const NavigationRequest(url: url, isMainFrame: true),
        ),
        NavigationDecision.prevent,
      );
      web.started(url);
      await tester.pumpAndSettle();
      expect(_key('cashier-surface'), findsNothing);
      expect(_key('global-cashier-retry'), findsOneWidget);
      expect(launches, isEmpty);
    });

    testWidgets('ignores subframe errors but honors a real gateway failure', (
      tester,
    ) async {
      final shop = await checkout(tester);
      final web = shop.web.delegate;
      await web.navigate(
        const NavigationRequest(url: 'about:blank', isMainFrame: true),
      );
      web.error(
        const WebResourceError(
          errorCode: -1009,
          description: 'offline',
          isForMainFrame: false,
        ),
      );
      await tester.pump();
      expect(_key('cashier-surface'), findsOneWidget);
      web.error(offline);
      await tester.pumpAndSettle();
      expect(_key('global-cashier-retry'), findsOneWidget);
      expect(shop.calls('/orders'), hasLength(1));
    });

    for (final changed in ['none', 'paid', 'amount', 'channel', 'disabled']) {
      testWidgets(
        'retry checks the same order before a new attempt ($changed)',
        (tester) async {
          final shop = await checkout(tester);
          final old = shop.web.delegate;
          old.error(offline);
          await tester.pumpAndSettle();
          final retry = _key('global-cashier-retry');
          expect(retry, findsOneWidget);
          final checks = shop.calls('/orders/$_order').length;
          shop.paid = changed == 'paid';
          if (changed == 'amount') shop.orderCents++;
          if (changed == 'disabled') shop.wap = false;
          shop.intents = [
            {
              'status': 'PENDING',
              'channel': changed == 'channel' ? 'alipay_page' : 'alipay_wap',
            },
          ];
          await tester.tap(retry);
          await tester.pumpAndSettle();
          expect(shop.calls('/orders/$_order').length, greaterThan(checks));
          expect(shop.calls('/orders'), hasLength(1));
          final attempts = shop.calls('/billing/payments');
          expect(attempts, hasLength(changed == 'none' ? 2 : 1));
          expect(attempts.first.body, attempts.last.body);
          expect(shop.web.posts, hasLength(attempts.length));
          expect(
            _key('cashier-surface'),
            changed == 'none' ? findsOneWidget : findsNothing,
          );
          if (changed == 'paid') expect(find.text('已付款'), findsOneWidget);
          expect(
            await old.navigate(
              const NavigationRequest(url: _callback, isMainFrame: true),
            ),
            NavigationDecision.prevent,
          );
        },
      );
    }
  });

  testWidgets('a failed web load can return to the pending order', (
    tester,
  ) async {
    final shop = _Shop();
    await _open(tester, shop);
    await tester.tap(_key('global-place-order'));
    await tester.pumpAndSettle();
    expect(_key('cashier-surface'), findsOneWidget);
    shop.web.delegate.error(
      const WebResourceError(
        errorCode: -1009,
        description: 'offline',
        isForMainFrame: true,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('收银台未打开，订单已保留'), findsOneWidget);
    final amount = tester.widget<Text>(_key('cashier-order-amount')).data!;
    expect(amount, contains('¥'));
    expect(amount, isNot(contains(_order)));
    await tester.tap(find.text('返回订单'));
    await tester.pumpAndSettle();
    expect(_key('global-payment-web'), findsOneWidget);
    expect(shop.calls('/orders'), hasLength(1));
  });

  testWidgets('an account switch closes the cashier and blocks later callbacks', (
    tester,
  ) async {
    final shop = _Shop();
    await _open(tester, shop);
    await tester.tap(_key('global-place-order'));
    await tester.pumpAndSettle();
    expect(_key('cashier-surface'), findsOneWidget);
    final previous = shop.requests.length;
    shop.controller.session = _member('b');
    // Exercise the notification sent by the real sign-out path.
    // ignore: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member
    shop.controller.notifyListeners();
    await tester.pumpAndSettle();
    expect(_key('cashier-surface'), findsNothing);
    expect(
      await shop.web.delegate.navigate(
        const NavigationRequest(url: _callback, isMainFrame: true),
      ),
      NavigationDecision.prevent,
    );
    expect(shop.requests, hasLength(previous));
  });

  test('old account and mismatched intent never reach the cashier', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    for (final failure in [
      'account',
      'module',
      'amount',
      'order',
      'currency',
      'channel',
    ]) {
      final shop = _Shop();
      shop.beforePayment = (payment) {
        switch (failure) {
          case 'account':
            shop.controller.session = _member('b');
          case 'module':
            shop.lease.close();
          case 'amount':
            payment['amountCents'] = 1;
          case 'order':
            payment['businessId'] = _sku;
          case 'currency':
            payment['currency'] = 'USD';
          case 'channel':
            payment['channel'] = 'alipay_page';
        }
      };
      await expectLater(
        shop.controller.openGlobalShopWebPayment(
          _order,
          open: (_) async => fail('unexpected dispatch'),
        ),
        throwsA(isA<ApiException>()),
        reason: failure,
      );
    }
  });

  test(
    'existing desktop checkout preserves its original payment channel',
    () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      final shop = _Shop()
        ..intents = [
          {'channel': 'ALIPAY_PAGE', 'status': 'PENDING'},
        ];
      final opened = <ShopWebCheckout>[];
      await shop.controller.openGlobalShopWebPayment(
        _order,
        open: (c) async => opened.add(c),
      );
      expect(
        opened.single.gateway.queryParameters['method'],
        'alipay.trade.page.pay',
      );
      expect(
        jsonDecode(
          shop.calls('/billing/payments').single.body,
        )['idempotencyKey'],
        'commerce-payment:$_order:alipay_page',
      );
    },
  );

  test('malformed and unrelated provider forms are never submitted', () {
    for (final (key, value) in [
      ('url', 'https://openapi.alipay.com.example.org/gateway.do'),
      ('url', 'https://openapi.alipay.com/gateway.do?extra=1'),
      ('method', 'GET'),
      ('type', 'APP'),
      ('sign', ''),
      ('access_token', 'forbidden'),
      ('return_url', '$_callback/other'),
      ('notify_url', 'https://evil.invalid/'),
      ('notify_url', 'https:/invalid'),
      ('biz_content', 'broken'),
      ('biz_content', _biz(false).replaceFirst(_order, _sku)),
      ('biz_content', _biz(false).replaceFirst('2996.00', '0.01')),
      ('biz_content', _biz(false).replaceFirst('TEST-PAY-1', 'TEST-PAY-2')),
      ('biz_content', _biz(true)),
    ]) {
      final payment = _payment();
      final form = payment['invoke'] as Map;
      final target = form.containsKey(key) ? form : form['fields'] as Map;
      target[key] = value;
      expect(ShopWebCheckout.fromPayment(payment), isNull, reason: key);
    }
  });

  test(
    'only gateway pages, wallet handoff and this exact order can navigate',
    () {
      final checkout = ShopWebCheckout.fromPayment(_payment())!;
      expect(
        checkout.isReturn(GlobalEnvironment.shopWebOrder(_order)!),
        isTrue,
      );
      expect(
        checkout.isReturn(Uri.parse('$_callback?result=anything')),
        isTrue,
      );
      expect(
        ShopWebCheckout.isCashier(
          Uri.parse('https://mclient.alipay.com/cashier'),
        ),
        isTrue,
      );
      expect(
        ShopWebCheckout.isWallet(
          Uri.parse('alipays://platformapi/startApp?appId=100'),
        ),
        isTrue,
      );
      for (final value in [
        'http://mclient.alipay.com/',
        'https://mclient.alipay.com:8080/',
        'https://mclient.alipay.com.fake.invalid/',
        'https://user@mclient.alipay.com/',
        'alipay://platformapi/other?appId=100',
        'alipays://other/startapp?appId=100',
        'intent://platformapi/startapp',
        _callback.replaceAll(_order, _address),
        'https://app.saydian.cn/global/saidian-mall/#/login',
        'javascript:alert(1)',
      ]) {
        final uri = Uri.parse(value);
        expect(
          ShopWebCheckout.isCashier(uri) ||
              ShopWebCheckout.isWallet(uri) ||
              checkout.isReturn(uri),
          isFalse,
          reason: value,
        );
      }
    },
  );
  test('only an order UUID can be passed to the first party H5 route', () {
    for (final id in [
      '',
      '$_order&user=other',
      '$_order#/',
      '../$_order',
      'https://example.invalid/',
    ]) {
      expect(GlobalEnvironment.shopWebOrder(id), isNull);
    }
  });
}
