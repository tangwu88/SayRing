import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saydian_app/l10n/generated/app_localizations.dart';
import 'package:saydian_app/domain/models.dart';
import 'package:saydian_app/domain/global_account.dart';
import 'package:saydian_app/services/app_controller.dart';
import 'package:saydian_app/ui/global_shop_pages.dart';
import 'package:saydian_app/ui/shop_pages.dart';

class _Controller extends Fake implements AppController {
  bool reviewsAvailable = true;
  bool marketDown = false;
  Completer<Map<String, Object?>>? delayedHome;
  Map<String, Object?>? product;
  @override
  bool get publicShopReviewsAvailable => reviewsAvailable;
  @override
  Session? session;

  @override
  Future<GlobalAuthCapabilities> globalAuthCapabilities() async =>
      const GlobalAuthCapabilities(
        email: false,
        sms: false,
        smsCountries: {},
        supportedLocales: ['en'],
        wechatApp: GlobalWechatAppCapability(
          enabled: true,
          appId: 'wx12345678fixture',
        ),
      );
  @override
  void addListener(VoidCallback listener) {}
  @override
  void removeListener(VoidCallback listener) {}
  @override
  bool get mallVisible => commerceEnabled;
  @override
  bool get commerceEnabled => true;
  final productRequests = <String>[];
  final filters = <String>[];
  final cartUpdates = <Map<String, Object?>>[];
  final favoriteUpdates = <bool>[];
  Future<Map<String, Object?>> Function(String?, int)? products;

  @override
  bool get isGlobalEdition => true;
  @override
  bool get isAuthenticated => true;
  @override
  Future<Map<String, Object?>> loadGlobalCommerceCapabilities() async {
    if (marketDown) throw StateError('market offline');
    return {
      'checkout': {
        'enabled': true,
        'countryCodes': ['CN'],
        'currency': 'CNY',
        'currencyExponent': 2,
      },
      'payments': <Object?>[],
      'maintenance': {'readOnly': false},
    };
  }

  @override
  Future<Map<String, Object?>> loadShopHome() async {
    if (delayedHome != null) return delayedHome!.future;
    return {
      'banners': [],
      'categories': [
        {'id': 'category-id', 'name': 'Watches'},
      ],
      'featured': [
        {'id': 'uuid-featured', 'name': 'Featured watch'},
      ],
    };
  }

  @override
  Future<Map<String, Object?>> loadGlobalShopProducts({
    String? keyword,
    String? categoryId,
    int page = 1,
  }) {
    filters.add('$keyword/$categoryId/$page');
    return products?.call(keyword, page) ??
        Future.value({
          'items': [
            {'id': 'uuid-watch', 'name': 'Catalog watch', 'priceCents': 1200},
          ],
          'total': 1,
        });
  }

  @override
  Future<Map<String, Object?>> loadGlobalShopProduct(String id) async {
    productRequests.add(id);
    return product ??
        {
          'id': id,
          'displayName': 'Watch details',
          'tags': ['Health', 'W9'],
          'skus': [
            {
              'id': 'uuid-sku',
              'specification': 'Black',
              'salePriceCents': 1200,
              'marketPriceCents': 1599,
              'stock': 5,
            },
          ],
          'detailHtml':
              '<p>Real product description</p><script>do not display</script>',
          'reviews': [
            {
              'id': 'review-id',
              'rating': 5,
              'content': 'Comfortable all day.',
              'user': {'nickname': 'Alex'},
            },
          ],
        };
  }

  @override
  Future<List<Map<String, Object?>>> loadGlobalShopFavorites() async => [];

  @override
  Future<void> setGlobalShopFavorite(String productId, bool enabled) async {
    favoriteUpdates.add(enabled);
  }

  @override
  Future<Map<String, Object?>> updateGlobalShopCartItem({
    required String skuId,
    required int quantity,
    bool selected = true,
    String mode = 'set',
  }) async {
    cartUpdates.add({
      'skuId': skuId,
      'quantity': quantity,
      'selected': selected,
      'mode': mode,
    });
    return {'items': <Object?>[]};
  }
}

Future<void> _pump(WidgetTester tester, Widget page, {double scale = 1}) async {
  await tester.pumpWidget(
    MaterialApp(
      locale: const Locale('en'),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      builder: (_, child) => MediaQuery(
        data: MediaQueryData(
          size: const Size(390, 844),
          textScaler: TextScaler.linear(scale),
        ),
        child: child!,
      ),
      home: page,
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  for (final change in ['same', 'sold out', 'price', 'image', 'disabled']) {
    testWidgets(
      'SKU preview is retained only for a matching live offer ($change)',
      (tester) async {
        const image =
            'https://app.saydian.cn/api/saydian-app/v2/files/12345678-1234-1234-1234-123456789abc';
        const brown = {
          'id': 'brown',
          'specification': 'Brown',
          'stock': 4,
          'salePriceCents': 1200,
          'image': image,
        };
        final controller = _Controller();
        controller.products = (_, _) async => {
          'items': [
            {
              'id': 'watch',
              'name': 'Catalog watch',
              'priceCents': 1200,
              'defaultSku': brown,
            },
          ],
          'total': 1,
        };
        controller.product = {
          'id': 'watch',
          'name': 'Watch details',
          'skus': [
            {
              'id': 'black',
              'specification': 'Black',
              'stock': 5,
              'salePriceCents': 1200,
            },
            {
              ...brown,
              if (change == 'sold out') 'stock': 0,
              if (change == 'price') 'salePriceCents': 1400,
              if (change == 'image') 'image': '$image-different',
              if (change == 'disabled') 'enabled': false,
            },
          ],
        };
        await _pump(tester, ShopHomePage(controller: controller));
        await tester.tap(find.text('Catalog watch'));
        await tester.pumpAndSettle();
        final selected = tester
            .widgetList<ChoiceChip>(find.byType(ChoiceChip))
            .where((c) => c.selected)
            .single;
        expect(
          (selected.label as Text).data,
          change == 'same' ? 'Brown' : 'Black',
        );
        expect(controller.productRequests, ['watch']);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('Play hides public reviews while retaining product purchase', (
    tester,
  ) async {
    final controller = _Controller()..reviewsAvailable = false;
    await _pump(
      tester,
      GlobalShopProductPage(controller: controller, productId: 'uuid-watch'),
    );
    expect(find.text('Watch details'), findsOneWidget);
    expect(find.text('Buy now'), findsOneWidget);
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -600));
    await tester.pumpAndSettle();
    expect(find.text('Customer reviews'), findsNothing);
    expect(find.text('Comfortable all day.'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'iOS shares the product title and its public preview link',
    (tester) async {
      const channel = MethodChannel('dev.fluttercommunity.plus/share');
      final calls = <MethodCall>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
        call,
      ) async {
        calls.add(call);
        return 'dev.fluttercommunity.plus/share/dismissed';
      });
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          channel,
          null,
        ),
      );
      await _pump(
        tester,
        GlobalShopProductPage(
          controller: _Controller(),
          productId: 'uuid-watch',
        ),
      );
      await tester.tap(find.byTooltip('Share product'));
      await tester.pumpAndSettle();
      expect(calls.single.method, 'share');
      expect(calls.single.arguments['subject'], 'Watch details');
      expect(
        calls.single.arguments['text'],
        'Watch details\nhttps://app.saydian.cn/global/say-ring/product/uuid-watch',
      );
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );
  testWidgets(
    'the existing product share sends one WeChat product card',
    (tester) async {
      final calls = <MethodCall>[];
      final result = Completer<bool>();
      const channel = MethodChannel('cc.saidian/app_auth');
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
        call,
      ) async {
        calls.add(call);
        return result.future;
      });
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          channel,
          null,
        ),
      );
      final controller = _Controller();
      await _pump(
        tester,
        GlobalShopProductPage(controller: controller, productId: 'uuid-watch'),
      );
      final share = find.byTooltip('Share product');
      expect(share, findsOneWidget);
      final press = tester
          .widget<IconButton>(
            find.widgetWithIcon(IconButton, Icons.share_outlined),
          )
          .onPressed!;
      press();
      press();
      await tester.pump();
      expect(calls, hasLength(1));
      expect(calls.single.method, 'shareWechatWebpage');
      expect(
        calls.single.arguments['url'],
        'https://app.saydian.cn/global/say-ring/product/uuid-watch',
      );
      expect(calls.single.arguments['title'], 'Watch details');
      result.complete(true);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );
  testWidgets(
    'actual global shop entry renders V2 products and opens UUID details',
    (tester) async {
      final controller = _Controller();
      await _pump(tester, ShopHomePage(controller: controller));
      expect(find.byKey(const Key('global-shop-page')), findsOneWidget);
      expect(find.text('Catalog watch'), findsOneWidget);
      expect(find.text('Price to be confirmed'), findsNothing);
      expect(find.textContaining('12.00'), findsOneWidget);
      expect(find.textContaining('¥'), findsNothing);
      expect(find.text('Buy now'), findsNothing);
      await tester.tap(find.text('Catalog watch'));
      await tester.pumpAndSettle();
      expect(controller.productRequests, ['uuid-watch']);
      expect(find.text('Watch details'), findsOneWidget);
      expect(find.text('Black'), findsOneWidget);
      expect(find.text('5 in stock'), findsOneWidget);
      expect(find.textContaining('15.99'), findsOneWidget);
      expect(find.byTooltip('Share product'), findsOneWidget);
      expect(find.text('Real product description'), findsOneWidget);
      expect(find.text('do not display'), findsNothing);
      expect(find.text('Buy now'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Customer reviews'),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Comfortable all day.'), findsOneWidget);
      await tester.tap(find.byKey(const Key('global-product-add-cart')));
      await tester.pumpAndSettle();
      expect(controller.cartUpdates, [
        {
          'skuId': 'uuid-sku',
          'quantity': 1,
          'selected': true,
          'mode': 'increment',
        },
      ]);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('Catalog watch'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'a search before home arrives keeps categories and price context',
    (tester) async {
      final home = Completer<Map<String, Object?>>();
      final controller = _Controller()..delayedHome = home;
      controller.products = (q, _) async => {
        'items': q == 'missing'
            ? []
            : [
                {
                  'id': 'r7',
                  'name': 'R7',
                  'priceCents': 980,
                  'stock': 10,
                  'defaultSku': {
                    'specification': 'Sizing kit',
                    'salePriceCents': 980,
                  },
                },
                {
                  'id': 'c',
                  'name': 'R7c',
                  'priceCents': 99900,
                  'stock': 0,
                  'defaultSku': {
                    'specification': 'Different price',
                    'salePriceCents': 88800,
                  },
                },
              ],
        'total': q == 'missing' ? 0 : 2,
      };
      await _pump(tester, ShopHomePage(controller: controller));
      final field = find.byKey(const Key('shop-search'));
      await tester.enterText(field, 'R7');
      await tester.pump(const Duration(milliseconds: 310));
      home.complete({
        'categories': [
          {'id': 'category-id', 'name': 'Rings'},
        ],
      });
      await tester.pumpAndSettle();
      expect(find.text('Sizing kit'), findsOneWidget);
      expect(find.textContaining('9.80'), findsOneWidget);
      expect(find.text('Different price'), findsNothing);
      expect(find.text('Out of stock'), findsOneWidget);
      await tester.tap(find.text('Rings'));
      await tester.pumpAndSettle();
      await tester.enterText(field, 'missing');
      await tester.pump(const Duration(milliseconds: 310));
      await tester.pumpAndSettle();
      expect(find.text('No matching products'), findsOneWidget);
      await tester.tap(find.text('Clear filters'));
      await tester.pumpAndSettle();
      expect(controller.filters.last, '/null/1');
      expect(find.text('Sizing kit'), findsOneWidget);
    },
  );

  testWidgets(
    'market failure leaves the product readable and retryable but cannot buy',
    (tester) async {
      final controller = _Controller()..marketDown = true;
      await _pump(
        tester,
        GlobalShopProductPage(controller: controller, productId: 'uuid-watch'),
      );
      expect(find.text('Watch details'), findsOneWidget);
      FilledButton buy() => tester.widget<FilledButton>(
        find.byKey(const Key('global-product-buy-now')),
      );
      expect(buy().onPressed, isNull);
      expect(
        tester
            .widget<OutlinedButton>(
              find.byKey(const Key('global-product-add-cart')),
            )
            .onPressed,
        isNull,
      );
      controller.marketDown = false;
      await tester.ensureVisible(find.text('Try again'));
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(buy().onPressed, isNotNull);
    },
  );

  testWidgets(
    'changing a variable-price SKU clears the quantity and updates the summary',
    (tester) async {
      final controller = _Controller()
        ..product = {
          'id': 'r7',
          'name': 'R7',
          'skus': [
            {
              'id': 'kit',
              'specification': 'Sizing kit',
              'salePriceCents': 980,
              'stock': 4,
            },
            {
              'id': 'black',
              'specification': 'Black ring',
              'salePriceCents': 89800,
              'stock': 1,
            },
            {
              'id': 'empty',
              'specification': 'Sold',
              'salePriceCents': 78800,
              'stock': 0,
            },
          ],
        };
      await _pump(
        tester,
        GlobalShopProductPage(controller: controller, productId: 'r7'),
      );
      String selection() => tester
          .widget<Text>(find.byKey(const Key('shop-selected-offer')))
          .data!;
      expect(selection(), contains('Sizing kit × 1'));
      await tester.tap(find.byIcon(Icons.add));
      await tester.pumpAndSettle();
      expect(selection(), contains('19.60'));
      expect(
        tester
            .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Sold'))
            .onSelected,
        isNull,
      );
      await tester.tap(find.text('Black ring'));
      await tester.pumpAndSettle();
      expect(selection(), contains('Black ring × 1'));
      expect(selection(), contains('898.00'));
      await tester.tap(find.byKey(const Key('global-product-add-cart')));
      await tester.pumpAndSettle();
      expect(controller.cartUpdates.single['skuId'], 'black');
      expect(controller.cartUpdates.single['quantity'], 1);
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
      expect(find.byType(SnackBar), findsNothing);
    },
  );

  testWidgets('search rejects stale results and category uses server ID', (
    tester,
  ) async {
    final controller = _Controller();
    final old = Completer<Map<String, Object?>>();
    controller.products = (keyword, _) async {
      if (keyword == 'old') return old.future;
      return {
        'items': [
          {
            'id': 'uuid-new',
            'name': keyword?.isEmpty == false ? keyword : 'Initial',
          },
        ],
        'total': 1,
      };
    };
    await _pump(tester, ShopHomePage(controller: controller));
    await tester.enterText(find.byKey(const Key('shop-search')), 'old');
    await tester.pump(const Duration(milliseconds: 310));
    await tester.enterText(find.byKey(const Key('shop-search')), 'new');
    await tester.pump(const Duration(milliseconds: 310));
    await tester.pumpAndSettle();
    old.complete({
      'items': [
        {'id': 'uuid-old', 'name': 'STALE'},
      ],
      'total': 1,
    });
    await tester.pumpAndSettle();
    expect(find.text('STALE'), findsNothing);
    await tester.tap(find.text('Watches'));
    await tester.pumpAndSettle();
    expect(controller.filters.last, 'new/category-id/1');
    expect(tester.takeException(), isNull);
  });

  testWidgets('failure is retryable and successful empty catalog is separate', (
    tester,
  ) async {
    final controller = _Controller();
    controller.products = (_, _) =>
        Future.error(StateError('internal server details'));
    await _pump(tester, ShopHomePage(controller: controller));
    expect(find.textContaining('internal server'), findsNothing);
    expect(find.text('Try again'), findsOneWidget);
    controller.products = (_, _) async => {'items': [], 'total': 0};
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.text('No data yet'), findsOneWidget);
  });

  testWidgets('catalog pagination uses next server page', (tester) async {
    final controller = _Controller();
    controller.products = (_, page) async => {
      'items': [
        {'id': 'uuid-$page', 'name': 'Page $page'},
      ],
      'total': 2,
    };
    await _pump(tester, ShopHomePage(controller: controller));
    await tester.tap(find.byKey(const Key('global-shop-more')));
    await tester.pumpAndSettle();
    expect(find.text('Page 1'), findsOneWidget);
    expect(find.text('Page 2'), findsOneWidget);
    expect(find.byKey(const Key('global-shop-more')), findsNothing);
  });

  testWidgets(
    'money requires actual currency and exponent; JPY and KWD retain minor units',
    (tester) async {
      final results = <String>[];
      await _pump(
        tester,
        Builder(
          builder: (context) {
            results.addAll([
              globalCatalogPrice(context, {'priceCents': 10}),
              globalCatalogPrice(context, {
                'priceCents': 0,
                'currency': 'USD',
                'currencyExponent': 2,
              }),
              globalCatalogPrice(context, {
                'priceCents': 1234,
                'currency': 'JPY',
                'currencyExponent': 0,
              }),
              globalCatalogPrice(context, {
                'priceCents': 1005,
                'currency': 'KWD',
                'currencyExponent': 3,
              }),
            ]);
            return const SizedBox();
          },
        ),
      );
      expect(results[0], 'Price to be confirmed');
      expect(results[1], contains('0.00'));
      expect(results[2], contains('1,234'));
      expect(results[3], contains('1.005'));
    },
  );

  for (final size in [const Size(375, 812), const Size(390, 844)]) {
    for (final scale in [1.0, 1.5, 2.0]) {
      testWidgets('global catalog and detail fit $size at scale $scale', (
        tester,
      ) async {
        await tester.binding.setSurfaceSize(size);
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final controller = _Controller();
        await _pump(tester, ShopHomePage(controller: controller), scale: scale);
        final catalogException = tester.takeException();
        if (catalogException is FlutterError) {
          fail('Catalog: ${catalogException.toStringDeep()}');
        }
        await tester.tap(find.text('Catalog watch'));
        await tester.pumpAndSettle();
        final exception = tester.takeException();
        if (exception is FlutterError) {
          for (final element
              in find
                  .byWidgetPredicate((widget) => widget is Flex)
                  .evaluate()) {
            final render = element.renderObject;
            if (render?.toString().contains('OVERFLOWING') == true) {
              fail('${exception.toStringDeep()}\n${element.toStringDeep()}');
            }
          }
          fail(exception.toStringDeep());
        }
        expect(exception, isNull);
      });
    }
  }
}
