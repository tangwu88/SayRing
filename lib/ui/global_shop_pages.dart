import 'dart:async';

import 'package:flutter/material.dart';
import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html;

import '../domain/global_commerce.dart';
import '../l10n/global_locale_controller.dart';
import '../services/app_controller.dart';
import '../services/global_environment.dart';
import 'app_theme.dart';
import 'global_shop_account_pages.dart';
import 'global_shop_cart_pages.dart';
import 'global_shop_widgets.dart';
import 'widgets/safe_network_image.dart';
import '../domain/module_visibility.dart';
import 'module_content_gate.dart';
import 'ring_share_page.dart';

/// International storefront. Trading controls stay capability-gated by the
/// server while browsing remains available during market or payment downtime.
class GlobalShopHomePage extends StatefulWidget {
  const GlobalShopHomePage({required this.controller, super.key});
  final AppController controller;

  @override
  State<GlobalShopHomePage> createState() => _GlobalShopHomePageState();
}

class _GlobalShopHomePageState extends State<GlobalShopHomePage> {
  List<Map<String, Object?>> _categories = const [];
  List<Map<String, Object?>> _banners = const [];
  List<Map<String, Object?>> _products = const [];
  String? _category;
  String _keyword = '';
  int _page = 1;
  int _generation = 0;
  bool _loading = true;
  bool _failed = false;
  bool _hasMore = false;
  GlobalCommerceCapabilities _capabilities =
      GlobalCommerceCapabilities.unavailable;
  Timer? _searchTimer;

  final _searchField = TextEditingController();
  final _scroll = ScrollController();
  int _metadataGeneration = 0;
  bool _loadingMetadata = true;
  bool _metadataFailed = false;
  bool _moreFailed = false;

  @override
  void initState() {
    super.initState();
    unawaited(_refresh());
  }

  @override
  void dispose() {
    _searchTimer?.cancel();
    _searchField.dispose();
    _scroll.dispose();
    super.dispose();
  }

  // Queries and category changes invalidate products, never the initial
  // category/currency request. Start all three public reads together.
  Future<void> _refresh() async {
    await Future.wait([_loadMetadata(), _load()]);
  }

  Future<void> _loadMetadata() async {
    final generation = ++_metadataGeneration;
    setState(() {
      _loadingMetadata = true;
      _metadataFailed = false;
    });
    final result = await Future.wait([
      widget.controller.loadShopHome().catchError(
        (Object _) => <String, Object?>{},
      ),
      _market(widget.controller),
    ]);
    if (!mounted || generation != _metadataGeneration) return;
    final home = result.first;
    final market = result.last;
    setState(() {
      _categories = _rows(home['categories']);
      _banners = _rows(home['banners']);
      _capabilities = market.isEmpty
          ? GlobalCommerceCapabilities.unavailable
          : GlobalCommerceCapabilities.fromJson(market);
      _metadataFailed = home.isEmpty || market.isEmpty;
      _loadingMetadata = false;
    });
  }

  Future<void> _load({bool more = false}) async {
    _searchTimer?.cancel();
    final generation = ++_generation;
    final requestedPage = more ? _page + 1 : 1;
    setState(() {
      _loading = true;
      _failed = false;
      _moreFailed = false;
      if (!more) {
        _products = const [];
        _hasMore = false;
      }
    });
    try {
      final result = await widget.controller.loadGlobalShopProducts(
        keyword: _keyword,
        categoryId: _category,
        page: requestedPage,
      );
      if (!mounted || generation != _generation) return;
      final rows = _rows(result['items']);
      final total = result['total'];
      setState(() {
        _products = more ? [..._products, ...rows] : rows;
        _page = requestedPage;
        _hasMore = total is int && _products.length < total && rows.isNotEmpty;
      });
    } catch (_) {
      if (mounted && generation == _generation) {
        setState(() {
          _failed = true;
          _moreFailed = more;
        });
      }
    } finally {
      if (mounted && generation == _generation) {
        setState(() => _loading = false);
      }
    }
  }

  void _top() {
    if (_scroll.hasClients && _scroll.offset > 0) _scroll.jumpTo(0);
  }

  void _search(String keyword) {
    _generation++;
    _searchTimer?.cancel();
    _top();
    setState(() {
      _keyword = keyword;
      _loading = true;
      _products = const [];
    });
    _searchTimer = Timer(const Duration(milliseconds: 300), () => _load());
  }

  void _clear({bool resetCategory = false}) {
    FocusScope.of(context).unfocus();
    _searchField.clear();
    _keyword = '';
    if (resetCategory) _category = null;
    _top();
    unawaited(_load());
  }

  @override
  Widget build(BuildContext context) => ModuleContentGate(
    controller: widget.controller,
    module: SayRingModule.mall,
    onOpened: () => unawaited(_refresh()),
    onClosed: () {
      _generation++;
      _metadataGeneration++;
      _searchTimer?.cancel();
      _products = const [];
      _categories = const [];
      _banners = const [];
      _capabilities = GlobalCommerceCapabilities.unavailable;
    },
    builder: _buildPage,
  );

  Widget _buildPage(BuildContext context) => Scaffold(
    key: const Key('global-shop-page'),
    appBar: AppBar(
      title: Text(context.l10n.shop),
      actions: [
        if (widget.controller.commerceEnabled) ...[
          if (widget.controller.isAuthenticated)
            IconButton(
              key: const Key('global-shop-orders-action'),
              tooltip: context.l10n.myOrders,
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => GlobalShopOrdersPage(
                    controller: widget.controller,
                    openProduct: _openProductId,
                  ),
                ),
              ),
              icon: const Icon(Icons.receipt_long_outlined),
            ),
          IconButton(
            key: const Key('global-shop-cart-action'),
            tooltip: context.l10n.cart,
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) =>
                    GlobalShopCartPage(controller: widget.controller),
              ),
            ),
            icon: const Icon(Icons.shopping_cart_outlined),
          ),
          IconButton(
            key: const Key('global-shop-account-action'),
            tooltip: context.l10n.shopAccount,
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => GlobalShopAccountPage(
                  controller: widget.controller,
                  openProduct: _openProductId,
                ),
              ),
            ),
            icon: const Icon(Icons.person_outline),
          ),
        ],
      ],
    ),
    body: SafeArea(
      top: false,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: TextField(
              key: const Key('shop-search'),
              controller: _searchField,
              onChanged: _search,
              onSubmitted: (_) => _load(),
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(
                  vertical: 12,
                  horizontal: 14,
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: const BorderSide(color: SaydianColors.line),
                ),
                hintText: context.l10n.searchProducts,
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _keyword.isEmpty
                    ? null
                    : IconButton(
                        tooltip: context.l10n.clear,
                        onPressed: () => _clear(),
                        icon: const Icon(Icons.close),
                      ),
              ),
            ),
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: _refresh,
              child: LayoutBuilder(
                builder: (context, size) {
                  final columns =
                      MediaQuery.textScalerOf(context).scale(16) > 20 ||
                          size.maxWidth < 350
                      ? 1
                      : size.maxWidth >= 670
                      ? 3
                      : 2;
                  final rows = (_products.length + columns - 1) ~/ columns;
                  return ListView.builder(
                    key: const Key('global-shop-products'),
                    controller: _scroll,
                    physics: const AlwaysScrollableScrollPhysics(),
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                    itemCount: rows + 2,
                    itemBuilder: (context, index) {
                      if (index == 0) return _catalogHeader();
                      if (index == rows + 1) return _catalogFooter();
                      final start = (index - 1) * columns;
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: IntrinsicHeight(
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              for (var col = 0; col < columns; col++) ...[
                                if (col != 0) const SizedBox(width: 12),
                                Expanded(
                                  child: start + col >= _products.length
                                      ? const SizedBox.shrink()
                                      : _tile(
                                          _products[start + col],
                                          columns == 1,
                                        ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      );
                    },
                  );
                },
              ),
            ),
          ),
        ],
      ),
    ),
  );

  Widget _tile(Map<String, Object?> product, bool compact) => _CatalogCard(
    product: _capabilities.withCurrency(product),
    compact: compact,
    open: (offer) => _openProduct(product, offer),
  );

  Widget _catalogHeader() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (_categories.isNotEmpty)
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              _categoryChip(null, context.l10n.all),
              for (final category in _categories)
                if (commerceId(category['id']).isNotEmpty &&
                    commerceText(category['name']).isNotEmpty)
                  _categoryChip(
                    commerceId(category['id']),
                    commerceText(category['name']),
                  ),
            ],
          ),
        ),
      if (!_loadingMetadata &&
          !_failed &&
          (_metadataFailed ||
              !widget.controller.commerceEnabled ||
              !_capabilities.acceptsOrders))
        Padding(
          padding: const EdgeInsets.only(top: 6, bottom: 6),
          child: Row(
            children: [
              Expanded(
                child: GlobalShopNotice(
                  text:
                      _capabilities.acceptsOrders &&
                          _metadataFailed &&
                          widget.controller.commerceEnabled
                      ? context.l10n.serviceUnavailable
                      : globalShopOrderingNotice(
                          context,
                          widget.controller,
                          _capabilities,
                        ),
                ),
              ),
              if (_metadataFailed)
                IconButton(
                  tooltip: context.l10n.retry,
                  onPressed: _loadMetadata,
                  icon: const Icon(Icons.refresh),
                ),
            ],
          ),
        ),
      if (_keyword.trim().isEmpty && _category == null)
        for (final banner in _banners)
          if (commerceText(banner['imageUrl']).isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: SizedBox(
                height: 112,
                child: GlobalShopImage(
                  commerceText(banner['imageUrl']),
                  pixels: 960,
                ),
              ),
            ),
      const SizedBox(height: 8),
    ],
  );

  Widget _catalogFooter() {
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.all(24),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (_failed) {
      return _CatalogRetry(
        onRetry: () => _moreFailed ? _load(more: true) : _refresh(),
      );
    }
    if (_products.isEmpty) {
      final filtered = _category != null || _keyword.trim().isNotEmpty;
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 48),
        child: Column(
          children: [
            Icon(
              filtered ? Icons.search_off_rounded : Icons.shopping_bag_outlined,
              size: 42,
              color: SaydianColors.muted,
            ),
            const SizedBox(height: 12),
            Text(
              filtered ? context.l10n.shopNoMatches : context.l10n.noData,
              textAlign: TextAlign.center,
            ),
            if (filtered)
              TextButton(
                onPressed: () => _clear(resetCategory: true),
                child: Text(context.l10n.shopResetFilters),
              ),
          ],
        ),
      );
    }
    if (!_hasMore) return const SizedBox.shrink();
    return OutlinedButton(
      key: const Key('global-shop-more'),
      onPressed: () => _load(more: true),
      child: Text(context.l10n.globalShopLoadMore),
    );
  }

  Widget _categoryChip(String? id, String label) => Padding(
    padding: const EdgeInsets.only(right: 8),
    child: ShopFilter(
      label: label,
      selected: _category == id,
      onTap: () {
        if (_category == id) return;
        FocusScope.of(context).unfocus();
        _category = id;
        _top();
        unawaited(_load());
      },
    ),
  );

  void _openProduct(Map<String, Object?> product, ShopCardPreview? offer) {
    final id = product['id'];
    if (id is! String || id.trim().isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(context.l10n.serviceUnavailable)));
      return;
    }
    _openProductId(context, id, preview: offer);
  }

  void _openProductId(
    BuildContext context,
    String id, {
    ShopCardPreview? preview,
  }) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => GlobalShopProductPage(
          controller: widget.controller,
          productId: id,
          preview: preview,
        ),
      ),
    );
  }
}

// A metadata outage must never enable checkout or hide readable products.
Future<Map<String, Object?>> _market(AppController controller) async {
  try {
    final result = await controller.loadGlobalCommerceCapabilities();
    if (result['checkout'] is Map) return result;
  } catch (_) {
    // Leave the purchase controls unavailable until an explicit retry.
  }
  return const {};
}

typedef ShopCardPreview = ({String image, String skuId, int cents});

class _CatalogCard extends StatelessWidget {
  const _CatalogCard({
    required this.product,
    required this.open,
    required this.compact,
  });
  final Map<String, Object?> product;
  final ValueChanged<ShopCardPreview?> open;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final sku = commerceMap(product['defaultSku']);
    final inventory = commerceCents(product['stock']);
    final soldOut = inventory != null && inventory <= 0;
    final amount = commerceCents(product['priceCents']);
    final spec =
        amount != null && commerceCents(sku['salePriceCents']) == amount
        ? commerceText(sku['specification'])
        : '';
    final cover = commerceText(product['coverImage']);
    final skuImage = commerceText(sku['image']);
    final hasSkuImage = spec.isNotEmpty && skuImage.isNotEmpty;
    final skuId = commerceId(sku['id']);
    final preview = hasSkuImage && skuId.isNotEmpty && amount != null
        ? (image: skuImage, skuId: skuId, cents: amount)
        : null;
    final image = GlobalShopImage(
      hasSkuImage ? skuImage : cover,
      fallback: cover,
      pixels: compact ? 160 : 480,
    );
    final info = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          commerceText(product['name']),
          maxLines: compact ? null : 2,
          overflow: compact ? null : TextOverflow.ellipsis,
          style: theme.titleSmall?.copyWith(height: 1.32),
        ),
        if (spec.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(
            spec,
            style: theme.bodySmall?.copyWith(
              fontSize: 13,
              color: SaydianColors.muted,
            ),
            maxLines: compact ? null : 2,
            overflow: compact ? null : TextOverflow.ellipsis,
          ),
        ],
        const SizedBox(height: 8),
        if (!compact) const Spacer(),
        Text(
          soldOut
              ? context.l10n.shopSoldOut
              : globalCatalogPrice(context, product),
          style: theme.titleMedium?.copyWith(
            color: soldOut ? SaydianColors.muted : SaydianColors.techBlue,
            fontWeight: FontWeight.w800,
          ),
        ),
      ],
    );
    return Card(
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: SaydianColors.line),
      ),
      child: InkWell(
        onTap: () => open(preview),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: compact
              ? Row(
                  children: [
                    SizedBox.square(dimension: 78, child: image),
                    const SizedBox(width: 12),
                    Expanded(child: info),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: AspectRatio(aspectRatio: 1.12, child: image),
                    ),
                    const SizedBox(height: 12),
                    Expanded(child: info),
                  ],
                ),
        ),
      ),
    );
  }
}

class GlobalShopProductPage extends StatefulWidget {
  const GlobalShopProductPage({
    required this.controller,
    required this.productId,
    this.preview,
    super.key,
  });
  final AppController controller;
  final String productId;
  final ShopCardPreview? preview;

  @override
  State<GlobalShopProductPage> createState() => _GlobalShopProductPageState();
}

class _GlobalShopProductPageState extends State<GlobalShopProductPage> {
  int _loadGeneration = 0;
  Map<String, Object?>? _product;
  GlobalCommerceCapabilities _capabilities =
      GlobalCommerceCapabilities.unavailable;
  String? _selectedSkuId;
  late final PageController _photos = PageController(
    keepPage: false,
    onAttach: (position) {
      if (_photoIndex == 0) return;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _photos.hasClients && _photos.position == position) {
          _photos.jumpToPage(_photoIndex);
        }
      });
    },
  );
  int _photoIndex = 0;
  bool _allSkus = false;
  bool _loadingFavorite = false;
  List<String> _images = const [];

  @override
  void dispose() {
    _photos.dispose();
    super.dispose();
  }

  int _quantity = 1;
  bool _loading = true;
  bool _busy = false;
  bool _favorite = false;
  bool _sharing = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final generation = ++_loadGeneration;
    setState(() => _loading = true);
    try {
      final values = await Future.wait([
        widget.controller.loadGlobalShopProduct(widget.productId),
        _market(widget.controller),
      ]);
      if (!mounted || generation != _loadGeneration) return;
      final value = values.first;
      final capabilities = values.last.isEmpty
          ? GlobalCommerceCapabilities.unavailable
          : GlobalCommerceCapabilities.fromJson(values.last);
      final skus = _rows(value['skus']);
      // Only keep the color shown on the tapped tile if the fresh, in-stock
      // offer still matches. Price, stock and checkout always use fresh data.
      final preview = widget.preview;
      final available = skus.where(_inStock);
      final selected =
          available
              .where(
                (sku) =>
                    preview != null &&
                    commerceId(sku['id']) == preview.skuId &&
                    commerceText(sku['image']) == preview.image &&
                    commerceCents(sku['salePriceCents']) == preview.cents,
              )
              .firstOrNull ??
          available.firstOrNull ??
          skus.firstOrNull;
      final loadFavorite =
          widget.controller.commerceEnabled &&
          widget.controller.isAuthenticated;
      setState(() {
        _product = value.isEmpty ? null : value;
        _capabilities = capabilities;
        _selectedSkuId = commerceId(selected?['id']);
        _images = _productImages(
          value,
          firstImage: commerceText(selected?['image']),
        );
        _photoIndex = 0;
        _quantity = 1;
        _allSkus = false;
        _favorite = value['favorite'] == true;
        _loadingFavorite = loadFavorite;
      });
      if (loadFavorite) unawaited(_loadFavorite(generation));
    } catch (_) {
      if (mounted && generation == _loadGeneration) {
        setState(() => _product = null);
      }
    } finally {
      if (mounted && generation == _loadGeneration) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _loadFavorite(int generation) async {
    final owner = widget.controller.session?.accountKey;
    try {
      final list = await widget.controller.loadGlobalShopFavorites();
      if (!mounted ||
          generation != _loadGeneration ||
          owner != widget.controller.session?.accountKey) {
        return;
      }
      setState(
        () => _favorite = list.any(
          (item) => commerceId(item['id']) == widget.productId,
        ),
      );
    } catch (_) {
      // A slow or unavailable favorites service does not block product details.
    } finally {
      if (mounted && generation == _loadGeneration) {
        setState(() => _loadingFavorite = false);
      }
    }
  }

  bool _inStock(Map<String, Object?> item) =>
      item['enabled'] != false &&
      commerceId(item['id']).isNotEmpty &&
      (commerceCents(item['stock']) ?? 0) > 0;

  List<Map<String, Object?>> get _skus => _rows(_product?['skus']);
  Map<String, Object?>? get _selectedSku {
    for (final sku in _skus) {
      if (commerceId(sku['id']) == _selectedSkuId) return sku;
    }
    return null;
  }

  bool get _available =>
      _selectedSku != null &&
      _selectedSku!['enabled'] != false &&
      commerceId(_selectedSku!['id']).isNotEmpty &&
      (_product?['status'] == null || _product?['status'] == 'PUBLISHED') &&
      (commerceCents(_selectedSku!['stock']) ?? 0) >= _quantity;

  bool get _canAdd =>
      widget.controller.commerceEnabled &&
      _capabilities != GlobalCommerceCapabilities.unavailable &&
      !_capabilities.readOnly &&
      !_busy &&
      _available &&
      (commerceCents(_selectedSku?['salePriceCents']) ?? -1) >= 0;
  bool get _canBuy => _canAdd && _capabilities.checkoutEnabled;

  Future<void> _shareProduct() async {
    final product = _product;
    if (product == null || _busy || _sharing) return;
    final owner = widget.controller.session?.accountKey;
    final generation = _loadGeneration;
    bool current() =>
        mounted &&
        widget.controller.mallVisible &&
        owner == widget.controller.session?.accountKey &&
        generation == _loadGeneration &&
        identical(product, _product) &&
        ModalRoute.isCurrentOf(context) != false;
    if (!current()) return;
    final name = commerceText(product['displayName']).isNotEmpty
        ? commerceText(product['displayName'])
        : commerceText(product['name']);
    final title = name.isEmpty
        ? ringText(context, '商品详情', 'Product details')
        : name;
    final target = Uri.parse(GlobalEnvironment.origin).replace(
      pathSegments: ['global', 'say-ring', 'product', widget.productId],
    );
    setState(() => _sharing = true);
    try {
      await ringShareLink(
        context,
        widget.controller,
        target,
        title: title,
        description: ringText(context, '打开查看商品详情', 'Open product details'),
        canPresent: current,
      );
    } catch (error) {
      if (mounted && current()) {
        showRingShareError(
          context,
          error,
          target,
          title: title,
          canPresent: current,
        );
      }
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  Future<void> _setFavorite() async {
    if (!widget.controller.commerceEnabled ||
        _busy ||
        !widget.controller.isAuthenticated) {
      return;
    }
    setState(() => _busy = true);
    try {
      await widget.controller.setGlobalShopFavorite(
        widget.productId,
        !_favorite,
      );
      if (mounted) setState(() => _favorite = !_favorite);
    } catch (_) {
      if (mounted) _message(context.l10n.serviceUnavailable);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _addToCart() async {
    final sku = _selectedSku;
    if (!_canAdd || sku == null) {
      return;
    }
    if (!widget.controller.isAuthenticated) {
      _message(context.l10n.signInToShopHint);
      return;
    }
    setState(() => _busy = true);
    try {
      await widget.controller.updateGlobalShopCartItem(
        skuId: commerceId(sku['id']),
        quantity: _quantity,
        mode: 'increment',
      );
      if (mounted && ModalRoute.isCurrentOf(context) != false) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              persist: false,
              duration: const Duration(seconds: 3),
              content: Text(context.l10n.addedToCart),
              action: SnackBarAction(
                label: context.l10n.cart,
                onPressed: () {
                  if (mounted &&
                      widget.controller.commerceEnabled &&
                      ModalRoute.isCurrentOf(context) != false) {
                    unawaited(_cart());
                  }
                },
              ),
            ),
          );
      }
    } catch (_) {
      if (mounted) _message(context.l10n.serviceUnavailable);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _buyNow() async {
    final sku = _selectedSku;
    final product = _product;
    if (!_canBuy || sku == null || product == null) {
      return;
    }
    if (!widget.controller.isAuthenticated) {
      _message(context.l10n.signInToShopHint);
      return;
    }
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    await openGlobalShopCheckout(
      context,
      controller: widget.controller,
      capabilities: _capabilities,
      items: [
        {
          'skuId': commerceId(sku['id']),
          'quantity': _quantity,
          'sku': sku,
          'product': product,
        },
      ],
    );
  }

  void _message(String value) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(value)));
  }

  @override
  Widget build(BuildContext context) {
    return ModuleContentGate(
      controller: widget.controller,
      module: SayRingModule.mall,
      onOpened: () => unawaited(_load()),
      onClosed: () {
        _loadGeneration++;
        _product = null;
        _favorite = false;
      },
      builder: _buildPage,
    );
  }

  void _chooseSku(Map<String, Object?> sku) {
    if (_busy) return;
    final image = commerceText(sku['image']);
    setState(() {
      if (_selectedSkuId != commerceId(sku['id'])) _quantity = 1;
      _selectedSkuId = commerceId(sku['id']);
      final index = _images.indexOf(image);
      _photoIndex = index < 0 ? 0 : index;
      if (_photos.hasClients) _photos.jumpToPage(_photoIndex);
    });
  }

  Future<void> _cart() async {
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => GlobalShopCartPage(controller: widget.controller),
      ),
    );
  }

  double get _photoHeight =>
      (MediaQuery.sizeOf(context).width * .66).clamp(190.0, 312.0);

  Widget _loadingProduct() {
    final source = GlobalEnvironment.media(widget.preview?.image ?? '');
    final cached = GlobalShopImage.cachedPreview(source, 960);
    if (cached == null) return const Center(child: CircularProgressIndicator());
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      children: [
        SizedBox(
          key: const Key('shop-product-preview'),
          height: _photoHeight,
          child: SafeNetworkImage(
            cached,
            fit: BoxFit.contain,
            errorBuilder: (_, _, _) => const SizedBox.shrink(),
          ),
        ),
        const LinearProgressIndicator(),
      ],
    );
  }

  Widget _gallery() {
    return ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: ColoredBox(
        color: Colors.white,
        child: SizedBox(
          height: _photoHeight,
          child: Stack(
            fit: StackFit.expand,
            children: [
              PageView.builder(
                controller: _photos,
                key: const Key('shop-product-photos'),
                itemCount: _images.length,
                onPageChanged: (page) => setState(() => _photoIndex = page),
                itemBuilder: (context, i) {
                  final url = _images[i];
                  return Semantics(
                    label:
                        '${context.l10n.articleViewImage} ${i + 1}/${_images.length}',
                    button: true,
                    child: InkWell(
                      onTap: () => _enlarge(url),
                      child: GlobalShopImage(url, pixels: 960),
                    ),
                  );
                },
              ),
              if (_images.length > 1)
                Positioned(
                  right: 12,
                  bottom: 12,
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: SaydianColors.midnight.withValues(alpha: .8),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        child: Text(
                          '${_photoIndex + 1} / ${_images.length}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  void _enlarge(String url) {
    showDialog<void>(
      context: context,
      builder: (context) => Dialog.fullscreen(
        child: ModuleContentGate(
          controller: widget.controller,
          module: SayRingModule.mall,
          builder: (context) => SafeArea(
            child: Stack(
              fit: StackFit.expand,
              children: [
                InteractiveViewer(
                  maxScale: 4,
                  child: GlobalShopImage(url, pixels: null),
                ),
                const Positioned(right: 8, top: 8, child: CloseButton()),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _purchaseInfo(Map<String, Object?> product) {
    final sku = _selectedSku;
    final stock = commerceCents(sku?['stock']) ?? 0;
    final tagged = _strings(product['tags']);
    final offer = _capabilities.withCurrency({
      ...product,
      ...?sku,
      if (sku != null) 'priceCents': sku['salePriceCents'],
    });
    final was = commerceCents(offer['marketPriceCents']);
    final now = commerceCents(offer['priceCents']);
    final theme = Theme.of(context).textTheme;
    final skus = _skus;
    final selectedIndex = skus.indexWhere(
      (item) => commerceId(item['id']) == _selectedSkuId,
    );
    final collapsed = skus.length > 6 && !_allSkus;
    final show = collapsed
        ? [
            ...skus.take(selectedIndex >= 6 ? 5 : 6),
            if (selectedIndex >= 6) skus[selectedIndex],
          ]
        : skus;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              commerceText(product['displayName']).isNotEmpty
                  ? commerceText(product['displayName'])
                  : commerceText(product['name']),
              style: theme.titleMedium,
            ),
            if (commerceText(product['subtitle']).isNotEmpty)
              Text(
                commerceText(product['subtitle']),
                style: theme.bodySmall?.copyWith(color: SaydianColors.muted),
              ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 12,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  globalCatalogPrice(context, offer),
                  key: const Key('shop-variant-price'),
                  style: theme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: SaydianColors.techBlue,
                  ),
                ),
                if (was != null && now != null && was > now)
                  Text(
                    globalShopMoney(
                      context,
                      offer,
                      amountKey: 'marketPriceCents',
                    ),
                    style: theme.bodySmall?.copyWith(
                      color: SaydianColors.muted,
                      decoration: TextDecoration.lineThrough,
                    ),
                  ),
                if (sku != null)
                  Text(
                    _available
                        ? context.l10n.stockCount(stock)
                        : context.l10n.outOfStock,
                    style: theme.bodySmall?.copyWith(
                      color: _available
                          ? SaydianColors.muted
                          : SaydianColors.warning,
                    ),
                  ),
              ],
            ),
            if (tagged.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(tagged.join(' · '), style: theme.bodySmall),
              ),
            if (skus.isNotEmpty) ...[
              const Divider(height: 24),
              Text(context.l10n.variant, style: theme.titleSmall),
              const SizedBox(height: 4),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  for (final item in show) _skuOption(item, skus.length <= 4),
                ],
              ),
              if (collapsed)
                TextButton.icon(
                  onPressed: () => setState(() => _allSkus = true),
                  icon: const Icon(Icons.expand_more),
                  label: Text(context.l10n.globalShopLoadMore),
                ),
              const SizedBox(height: 10),
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 6,
                children: [
                  Text(context.l10n.quantity, style: theme.titleSmall),
                  ShopQuantity(
                    quantity: _quantity,
                    decrease: _busy || _quantity <= 1
                        ? null
                        : () => setState(() => _quantity--),
                    increase:
                        _busy ||
                            !_available ||
                            _quantity >= stock ||
                            _quantity >= 999
                        ? null
                        : () => setState(() => _quantity++),
                  ),
                ],
              ),
            ] else
              Text(uiCopy(context, "该商品暂无可购买规格")),
            if (!widget.controller.commerceEnabled ||
                !_capabilities.acceptsOrders) ...[
              const SizedBox(height: 12),
              GlobalShopNotice(
                text: globalShopOrderingNotice(
                  context,
                  widget.controller,
                  _capabilities,
                ),
              ),
              if (_capabilities == GlobalCommerceCapabilities.unavailable)
                TextButton.icon(
                  onPressed: _load,
                  icon: const Icon(Icons.refresh),
                  label: Text(context.l10n.retry),
                ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _skuOption(Map<String, Object?> item, bool showImage) {
    final selected = commerceId(item['id']) == _selectedSkuId;
    final inStock = _inStock(item);
    final image = commerceText(item['image']);
    final label = commerceText(item['specification']);
    return ChoiceChip(
      selected: selected,
      avatar: showImage && image.isNotEmpty
          ? ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: SizedBox.square(
                dimension: 24,
                child: GlobalShopImage(image),
              ),
            )
          : null,
      label: Text(
        label.isEmpty ? context.l10n.defaultVariant : label,
        style: TextStyle(
          decoration: inStock ? null : TextDecoration.lineThrough,
          fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
        ),
      ),
      selectedColor: SaydianColors.techBlueSoft,
      side: BorderSide(
        color: selected ? SaydianColors.techBlue : SaydianColors.line,
      ),
      backgroundColor: Colors.white,
      checkmarkColor: SaydianColors.techBlue,
      onSelected: !inStock || _busy ? null : (_) => _chooseSku(item),
    );
  }

  Widget _actions() {
    final add = OutlinedButton(
      key: const Key('global-product-add-cart'),
      onPressed: _canAdd ? _addToCart : null,
      child: Text(context.l10n.addToCart, textAlign: TextAlign.center),
    );
    final buy = FilledButton(
      key: const Key('global-product-buy-now'),
      onPressed: _canBuy ? _buyNow : null,
      child: Text(context.l10n.buyNow, textAlign: TextAlign.center),
    );
    final stacked = MediaQuery.textScalerOf(context).scale(16) >= 24;
    final sku = _selectedSku;
    final spec = commerceText(sku?['specification']);
    final price = commerceCents(sku?['salePriceCents']);
    final showSelection =
        _available &&
        spec.isNotEmpty &&
        price != null &&
        (_skus.length > 6 ||
            _skus.any(
              (other) => commerceCents(other['salePriceCents']) != price,
            ));
    return ShopActionBar(
      action: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (showSelection)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                '$spec × $_quantity   ${globalShopMoney(context, _capabilities.withCurrency({...?_product, ...?sku, 'priceCents': price * _quantity}))}',
                key: const Key('shop-selected-offer'),
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.labelLarge,
              ),
            ),
          stacked
              ? Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [add, const SizedBox(height: 8), buy],
                )
              : Row(
                  children: [
                    Expanded(child: add),
                    const SizedBox(width: 12),
                    Expanded(child: buy),
                  ],
                ),
        ],
      ),
    );
  }

  Widget _buildPage(BuildContext context) {
    final product = _product;
    return Scaffold(
      key: const Key('global-shop-product-page'),
      appBar: AppBar(
        title: Text(context.l10n.productDetails),
        actions: [
          if (product != null)
            IconButton(
              tooltip: context.l10n.shareProduct,
              onPressed: _busy || _sharing ? null : _shareProduct,
              icon: const Icon(Icons.share_outlined),
            ),
          if (product != null &&
              widget.controller.commerceEnabled &&
              widget.controller.isAuthenticated)
            IconButton(
              key: const Key('global-product-favorite'),
              tooltip: context.l10n.favorites,
              onPressed: _busy || _loadingFavorite ? null : _setFavorite,
              icon: Icon(_favorite ? Icons.favorite : Icons.favorite_border),
            ),
          if (widget.controller.commerceEnabled)
            IconButton(
              tooltip: context.l10n.cart,
              onPressed: _cart,
              icon: const Icon(Icons.shopping_cart_outlined),
            ),
        ],
      ),
      body: _loading
          ? _loadingProduct()
          : product == null
          ? GlobalShopRetry(onRetry: _load)
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              children: [
                if (_images.isNotEmpty) ...[
                  _gallery(),
                  const SizedBox(height: 12),
                ],
                _purchaseInfo(product),
                if (commerceText(product['detailHtml']).isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 20, bottom: 6),
                    child: Text(
                      context.l10n.productDetails,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                ..._detailWidgets('${product['detailHtml'] ?? ''}'),
                if (widget.controller.publicShopReviewsAvailable &&
                    _rows(product['reviews']).isNotEmpty) ...[
                  const SizedBox(height: 20),
                  Text(
                    context.l10n.customerReviews,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  for (final review in _rows(product['reviews']))
                    Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              commerceText(
                                    commerceMap(review['user'])['nickname'],
                                  ).isNotEmpty
                                  ? commerceText(
                                      commerceMap(review['user'])['nickname'],
                                    )
                                  : 'Saydian',
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(_ratingStars(review['rating'])),
                            if (commerceText(review['content']).isNotEmpty) ...[
                              const SizedBox(height: 6),
                              Text(commerceText(review['content'])),
                            ],
                          ],
                        ),
                      ),
                    ),
                ],
              ],
            ),
      bottomNavigationBar: _loading || product == null ? null : _actions(),
    );
  }
}

/// Missing currency metadata is not CNY, and missing amounts are never zero.
String globalCatalogPrice(BuildContext context, Map<String, Object?> row) {
  return globalShopMoney(context, row);
}

List<Map<String, Object?>> _rows(Object? value) => value is List
    ? value
          .whereType<Map>()
          .map((row) => row.map((key, value) => MapEntry('$key', value)))
          .toList()
    : const [];

List<String> _strings(Object? value) => value is List
    ? value
          .map(commerceText)
          .where((item) => item.isNotEmpty)
          .toList(growable: false)
    : const [];

List<String> _productImages(
  Map<String, Object?>? product, {
  required String firstImage,
}) {
  if (product == null) return const [];
  final result = <String>{};
  void add(Object? value) {
    final text = commerceText(value);
    if (text.isNotEmpty) result.add(text);
  }

  add(firstImage);
  add(product['coverImage']);
  for (final image in _strings(product['gallery'])) {
    add(image);
  }
  for (final sku in _rows(product['skus'])) {
    add(sku['image']);
  }
  return result.toList(growable: false);
}

String _ratingStars(Object? value) {
  final rating = commerceCents(value) ?? 0;
  final normalized = rating < 0 ? 0 : (rating > 5 ? 5 : rating);
  return '${List.filled(normalized, '★').join()}${List.filled(5 - normalized, '☆').join()}';
}

List<Widget> _detailWidgets(String source) {
  final document = html.parse(source);
  for (final element in document.querySelectorAll(
    'script,style,iframe,object,embed',
  )) {
    element.remove();
  }
  final widgets = <Widget>[];
  final text = StringBuffer();
  void flushText() {
    final value = text.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
    text.clear();
    if (value.isEmpty) return;
    widgets.add(
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Text(value),
      ),
    );
  }

  void visit(dom.Node node) {
    if (node is dom.Text) {
      text.write('${node.data} ');
      return;
    }
    if (node is! dom.Element) return;
    if (node.localName == 'img') {
      flushText();
      final source = node.attributes['src']?.trim() ?? '';
      if (source.isNotEmpty) {
        widgets.add(
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: GlobalShopImage(source, pixels: 960, reserveSpace: true),
          ),
        );
      }
      return;
    }
    if (node.localName == 'br') {
      text.write('\n');
      return;
    }
    final block = const {
      'p',
      'div',
      'section',
      'article',
      'h1',
      'h2',
      'h3',
      'h4',
      'h5',
      'h6',
      'li',
    }.contains(node.localName);
    if (block) flushText();
    if (node.localName == 'li') text.write('• ');
    for (final child in node.nodes) {
      visit(child);
    }
    if (block) flushText();
  }

  for (final node in document.body?.nodes ?? const <dom.Node>[]) {
    visit(node);
  }
  flushText();
  return widgets;
}

class _CatalogRetry extends StatelessWidget {
  const _CatalogRetry({required this.onRetry});
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(24),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(context.l10n.serviceUnavailable, textAlign: TextAlign.center),
        const SizedBox(height: 12),
        FilledButton(onPressed: onRetry, child: Text(context.l10n.retry)),
      ],
    ),
  );
}
