import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saydian_app/l10n/generated/app_localizations.dart';
import 'package:saydian_app/services/app_controller.dart';
import 'package:saydian_app/services/global_environment.dart';
import 'package:saydian_app/ui/global_shop_widgets.dart';
import 'package:saydian_app/ui/shop_pages.dart';
import 'package:saydian_app/ui/global_shop_pages.dart';
import 'package:saydian_app/ui/widgets/safe_network_image.dart';

const _blockedMedia = [
  'http://sd.cc/watch.jpg',
  'https://app.saidian.cc/watch.jpg',
  '/files/relative-watch.jpg',
  'https://app.saydian.cn/global/files/watch.jpg',
  'https://cdn.example.invalid/watch.jpg',
];
const _allowedMedia = {
  '/api/saydian-app/v2/files/relative-watch.jpg':
      'https://app.saydian.cn/global/api/saydian-app/v2/files/relative-watch.jpg',
  'https://app.saydian.cn/global/api/saydian-app/v2/files/watch.jpg':
      'https://app.saydian.cn/global/api/saydian-app/v2/files/watch.jpg',
};

class _ShopMediaController extends Fake implements AppController {
  @override
  bool get publicShopReviewsAvailable => true;
  @override
  void addListener(VoidCallback listener) {}
  @override
  void removeListener(VoidCallback listener) {}
  @override
  bool get mallVisible => commerceEnabled;
  @override
  bool get commerceEnabled => true;
  @override
  bool get isGlobalEdition => true;
  @override
  bool get isAuthenticated => false;

  @override
  Future<Map<String, Object?>> loadGlobalCommerceCapabilities() async => {
    'checkout': {
      'enabled': false,
      'countryCodes': ['CN'],
      'currency': 'CNY',
      'currencyExponent': 2,
    },
    'payments': <Object?>[],
    'maintenance': {'readOnly': false},
  };

  @override
  Future<Map<String, Object?>> loadShopHome() async => {
    'categories': [
      {'id': 'test-category', 'name': 'Test category'},
    ],
    'featured': [],
  };

  @override
  Future<Map<String, Object?>> loadGlobalShopProducts({
    String? keyword,
    String? categoryId,
    int page = 1,
  }) async => {
    'items': [
      for (final (index, url) in [
        ..._blockedMedia,
        ..._allowedMedia.keys,
      ].indexed)
        {
          'id': 'product-${index + 1}',
          'name': 'Test product ${index + 1}',
          'coverImage': url,
          'priceCents': 100,
        },
    ],
  };

  @override
  Future<Map<String, Object?>> loadGlobalShopProduct(String id) async => {
    'id': id,
    'name': 'Test product',
    'price': 1,
    'detailHtml': [
      '<p>Test description</p>',
      for (final url in [..._blockedMedia, ..._allowedMedia.keys])
        '<img src="$url">',
    ].join(),
  };
}

Future<void> _pumpShop(WidgetTester tester, Widget page) async {
  // Keep every fixture image mounted, including the lazy product list and
  // detail HTML below the cover. Flutter's test binding blocks actual HTTP.
  await tester.binding.setSurfaceSize(const Size(800, 2400));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    MaterialApp(
      locale: const Locale('en'),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      home: page,
    ),
  );
  await tester.pumpAndSettle();
}

List<String> _networkImageUrls(WidgetTester tester) => tester
    .widgetList<Image>(find.byWidgetPredicate((widget) => widget is Image))
    .map((image) => image.image)
    .whereType<SafeNetworkImageProvider>()
    .map((provider) => provider.url)
    .toList();

void _expectOnlyAllowedMedia(List<String> urls) {
  expect(
    urls.where((url) => url.isNotEmpty),
    unorderedEquals(_allowedMedia.values),
  );
  for (final url in urls.where((url) => url.isNotEmpty)) {
    final uri = Uri.parse(url);
    expect(uri.scheme, 'https');
    expect({'sd.cc', 'app.saidian.cc'}, isNot(contains(uri.host)));
    if (uri.host == 'app.saydian.cn') {
      expect(uri.path, startsWith('/global/api/saydian-app/v2/'));
    }
  }
}

void main() {
  const path = '/api/saydian-app/v2/files/12345678-1234-1234-1234-123456789abc';
  const file = 'https://app.saydian.cn$path';
  const base = 'https://app.saydian.cn/global$path';
  test('only exact public UUID product files use the image gateway', () {
    for (final size in [160, 480, 960]) {
      for (final url in [file, path, base]) {
        expect(
          GlobalEnvironment.shopImageVariant(
            GlobalEnvironment.media(url),
            size,
          ),
          '$base/image?width=$size',
        );
      }
    }
    for (final url in [
      ..._blockedMedia,
      ..._allowedMedia.values,
      '$file?token=x',
      '$base?token=x',
      '$file#x',
      '$base/image?width=480',
      'https://other.invalid$path',
      'https://user@app.saydian.cn$path',
    ]) {
      expect(GlobalEnvironment.shopImageVariant(url, 480), isNull);
    }
    expect(GlobalEnvironment.shopImageVariant(file, 481), isNull);
    expect(GlobalEnvironment.media('$file/image?width=480'), isEmpty);
  });

  testWidgets(
    'small image failure falls back to the valid original, zoom requests the original',
    (tester) async {
      final cache = PaintingBinding.instance.imageCache;
      const thumb = SafeNetworkImageProvider('$base/image?width=480');
      const full = SafeNetworkImageProvider(file);
      final pending = Completer<ImageInfo>();
      cache.putIfAbsent(
        thumb,
        () => OneFrameImageStreamCompleter(pending.future),
      );
      cache.putIfAbsent(
        full,
        () => OneFrameImageStreamCompleter(Completer<ImageInfo>().future),
      );
      addTearDown(cache.clear);
      await _pumpShop(tester, const GlobalShopImage(file, pixels: 480));
      expect(_networkImageUrls(tester), [thumb.url]);
      pending.completeError(StateError('unavailable'));
      await tester.pumpAndSettle();
      // Flutter keeps the failed Image mounted around its error builder.
      expect(
        _networkImageUrls(tester).where((url) => url == file),
        hasLength(1),
      );
      await _pumpShop(tester, const GlobalShopImage(file, pixels: null));
      expect(_networkImageUrls(tester), contains(file));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'long description starts only near-viewport image loads while offline',
    (tester) async {
      final cache = PaintingBinding.instance.imageCache;
      addTearDown(cache.clear);
      for (var i = 0; i < 30; i++) {
        final url =
            '${base.substring(0, base.length - 2)}${i.toString().padLeft(2, '0')}/image?width=960';
        cache.putIfAbsent(
          SafeNetworkImageProvider(url),
          () => OneFrameImageStreamCompleter(Completer<ImageInfo>().future),
        );
      }
      await tester.pumpWidget(
        MaterialApp(
          home: GlobalShopProductPage(
            controller: _LongDescription(file),
            productId: 'test-product',
          ),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
        ),
      );
      await tester.pumpAndSettle();
      final first = _networkImageUrls(tester);
      expect(first.length, inInclusiveRange(1, 3));
      expect(first.every((url) => url.endsWith('/image?width=960')), isTrue);
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -1100));
      await tester.pumpAndSettle();
      expect(
        _networkImageUrls(tester).toSet().difference(first.toSet()),
        isNotEmpty,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'global product list blocks domestic pictures and keeps global media',
    (tester) async {
      await _pumpShop(tester, ShopHomePage(controller: _ShopMediaController()));

      expect(find.text('Test product 7'), findsOneWidget);
      expect(find.byIcon(Icons.image_not_supported_outlined), findsWidgets);
      _expectOnlyAllowedMedia(_networkImageUrls(tester));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('global product HTML cannot create domestic NetworkImage URLs', (
    tester,
  ) async {
    await _pumpShop(
      tester,
      GlobalShopProductPage(
        controller: _ShopMediaController(),
        productId: 'product-1',
      ),
    );

    expect(find.text('Test description'), findsOneWidget);
    final urls = _networkImageUrls(tester);
    // Both list and detail use only validated first-party image providers.
    expect(urls, hasLength(_allowedMedia.length));
    _expectOnlyAllowedMedia(urls);
    expect(tester.takeException(), isNull);
  });
}

class _LongDescription extends _ShopMediaController {
  _LongDescription(this.file);
  final String file;
  @override
  Future<Map<String, Object?>> loadGlobalShopProduct(String id) async => {
    'id': id,
    'name': 'Long description',
    'priceCents': 100,
    'detailHtml': List.generate(
      30,
      (i) =>
          '<img src="${file.substring(0, file.length - 2)}${i.toString().padLeft(2, '0')}">',
    ).join(),
  };
}
