import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:saydian_app/domain/models.dart';
import 'package:saydian_app/domain/module_visibility.dart';
import 'package:saydian_app/l10n/generated/app_localizations.dart';
import 'package:saydian_app/services/api_client.dart';
import 'package:saydian_app/services/app_controller.dart';
import 'package:saydian_app/services/app_payment_bridge.dart';
import 'package:saydian_app/services/global_environment.dart';
import 'package:saydian_app/services/local_health_store.dart';
import 'package:saydian_app/services/secure_vault.dart';
import 'package:saydian_app/services/wearable_bridge.dart';
import 'package:saydian_app/ui/global_shop_pages.dart';

const _product = '11111111-1111-4111-8111-111111111111';
const _sku = '22222222-2222-4222-8222-222222222222';
const _order = '33333333-3333-4333-8333-333333333333';
const _address = '44444444-4444-4444-8444-444444444444';
const _webUrl =
    'https://app.saydian.cn/global/saidian-mall/#/pages/order-detail/index?id=$_order';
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

class _Host extends Fake implements AppPaymentBridge, ShopPaymentHost {
  bool installed = false, missingPlugin = false;
  final web = <Uri>[];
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

  @override
  Future<bool> openShopWebOrder(String id) async {
    web.add(GlobalEnvironment.shopWebOrder(id)!);
    return true;
  }
}

class _Shop {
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
  void Function()? beforeOrder;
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
    if (path.endsWith('/addresses')) {
      return reply([
        {
          'id': _address,
          'isDefault': true,
          'countryCode': 'CN',
          'contactName': 'Test',
          'address': 'Test',
        },
      ]);
    }
    if (path.endsWith('/orders/preview')) {
      return reply({
        'quote': {
          'currency': 'CNY',
          'currencyExponent': 2,
          'subtotalCents': 299600,
          'payableCents': 299600,
          'fingerprint': _fingerprint,
        },
      });
    }
    if (path.endsWith('/orders')) return reply({'id': _order});
    if (path.endsWith('/orders/$_order')) {
      beforeOrder?.call();
      return reply({
        'id': _order,
        'orderNo': 'SYNTHETIC',
        'status': paid ? 'PAID' : 'PENDING_PAYMENT',
        'currency': 'CNY',
        'countryCode': 'CN',
        'currencyExponent': 2,
        'readOnly': false,
        'payableCents': 299600,
        'allowedActions': paid ? [] : ['PAY', 'CANCEL'],
        'paymentIntents': intents,
      });
    }
    if (path.endsWith('/billing/payments')) {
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
  await tester.tap(find.text('米色；圆形'));
  await tester.pumpAndSettle();
  await tester.ensureVisible(find.byIcon(Icons.add));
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
  expect(_key('global-shop-checkout-page'), findsOneWidget);
  expect(
    jsonDecode(shop.calls('/orders/preview').single.body)['items'],
    _items,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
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
  for (final cart in [false, true]) {
    testWidgets(
      'CN W8 ${cart ? 'cart' : 'buy now'} continues the exact V2 order on H5',
      (tester) async {
        final shop = _Shop()..native = !cart;
        shop.host.installed = cart;
        await _open(tester, shop, cart: cart);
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
        expect(_key('global-payment-web'), findsOneWidget);
        expect(_key('global-payment-alipay'), findsNothing);
        expect(shop.host.web, isEmpty);
        await tester.tap(_key('global-payment-web'));
        await tester.pumpAndSettle();
        expect(shop.host.web.single.toString(), _webUrl);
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
        shop.paid = true;
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pump(const Duration(milliseconds: 500));
        await tester.pumpAndSettle();
        expect(find.text('已付款'), findsOneWidget);
        expect(_key('global-payment-web'), findsNothing);
        expect(shop.calls('/orders'), hasLength(1));
        expect(shop.calls('/billing/payments'), isEmpty);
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
      expect(shop.host.web, isEmpty);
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
      await shop.controller.openGlobalShopWebPayment(_order);
      expect(shop.host.web.single.toString(), _webUrl);
      expect(shop.calls('/billing/payments'), isEmpty);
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
      }
      await expectLater(
        shop.controller.openGlobalShopWebPayment(_order),
        throwsA(isA<ApiException>()),
      );
      expect(shop.host.web, isEmpty);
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
      await shop.controller.openGlobalShopWebPayment(_order);
      expect(shop.host.web.single.toString(), _webUrl);
      expect(shop.host.signedOrders, isEmpty);
      expect(shop.calls('/billing/payments'), isEmpty);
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
