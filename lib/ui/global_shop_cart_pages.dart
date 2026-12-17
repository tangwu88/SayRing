import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:uuid/uuid.dart';

import '../domain/global_commerce.dart';
import '../domain/shop_delivery_address.dart';
import 'global_shop_region_picker.dart';
import '../l10n/global_locale_controller.dart';
import '../services/api_client.dart';
import '../services/app_controller.dart';
import 'app_theme.dart';
import 'global_shop_payment_page.dart';
import 'global_shop_widgets.dart';

/// "Buy now" and the cart must both continue the order just created.
Future<bool> openGlobalShopCheckout(
  BuildContext context, {
  required AppController controller,
  required List<Map<String, Object?>> items,
  required GlobalCommerceCapabilities capabilities,
}) async {
  final owner = controller.shopSession;
  if (owner == null ||
      !capabilities.acceptsOrders ||
      ModalRoute.isCurrentOf(context) == false) {
    return false;
  }
  int? confirmedWapCents;
  final id = await Navigator.of(context).push<String>(
    MaterialPageRoute(
      builder: (ctx) => controller.shopSession != owner
          ? _signedOutAddress(ctx)
          : GlobalShopCheckoutPage(
              controller: controller,
              items: items,
              capabilities: capabilities,
              onWapConfirmed: (cents) => confirmedWapCents = cents,
            ),
    ),
  );
  if (id == null ||
      id.isEmpty ||
      !context.mounted ||
      controller.shopSession != owner) {
    return false;
  }
  await Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (ctx) => controller.shopSession != owner
          ? _signedOutAddress(ctx)
          : GlobalShopPaymentPage(
              controller: controller,
              orderId: id,
              confirmedWapCents: confirmedWapCents,
            ),
    ),
  );
  return controller.shopSession == owner;
}

class GlobalShopCartPage extends StatefulWidget {
  const GlobalShopCartPage({required this.controller, super.key});

  final AppController controller;

  @override
  State<GlobalShopCartPage> createState() => _GlobalShopCartPageState();
}

class _GlobalShopCartPageState extends State<GlobalShopCartPage> {
  late final Object? _owner = widget.controller.shopSession;
  bool get _current =>
      mounted && _owner != null && widget.controller.shopSession == _owner;
  Map<String, Object?> _cart = const {};
  GlobalCommerceCapabilities _capabilities =
      GlobalCommerceCapabilities.unavailable;
  bool _loading = true;
  bool _busy = false;
  bool _failed = false;
  int _generation = 0;

  List<Map<String, Object?>> get _items => commerceRows(_cart['items']);
  List<Map<String, Object?>> get _selected => _items
      .where((item) => item['selected'] == true && item['available'] == true)
      .toList(growable: false);
  int get _selectedQuantity => _selected.fold(
    0,
    (total, item) => total + (commerceCents(item['quantity']) ?? 0),
  );

  // Price the selected, available lines only. Do not guess the monetary
  // unit or submit a subset if the server returned a malformed selection.
  int? get _subtotalCents {
    if (_capabilities.currency == null ||
        _capabilities.currencyExponent == null) {
      return null;
    }
    int subtotal = 0;
    for (final item in _selected) {
      final sku = commerceMap(item['sku']);
      final qty = commerceCents(item['quantity']);
      final stock = commerceCents(sku['stock']);
      final price = commerceCents(sku['salePriceCents']);
      final money = _capabilities.withCurrency(sku);
      if (qty == null ||
          qty < 1 ||
          qty > 999 ||
          price == null ||
          price < 0 ||
          (stock != null && stock < qty) ||
          commerceId(item['skuId'] ?? item['sku_id'] ?? sku['id']).isEmpty ||
          money['currency'] != _capabilities.currency ||
          money['currencyExponent'] != _capabilities.currencyExponent) {
        return null;
      }
      subtotal += qty * price;
    }
    return subtotal;
  }

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    if (!_current || _busy) return;
    final generation = ++_generation;
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final values = await Future.wait<Object>([
        widget.controller.loadGlobalShopCart(),
        widget.controller.loadGlobalCommerceCapabilities(),
      ]);
      if (!_current || generation != _generation) return;
      setState(() {
        _cart = values[0] as Map<String, Object?>;
        _capabilities = GlobalCommerceCapabilities.fromJson(
          values[1] as Map<String, Object?>,
        );
      });
    } catch (_) {
      if (mounted && generation == _generation) {
        setState(() => _failed = true);
      }
    } finally {
      if (mounted && generation == _generation) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _update(
    Map<String, Object?> item, {
    required int quantity,
    required bool selected,
  }) async {
    if (!_current || _busy || _capabilities.readOnly) return;
    final sku = commerceMap(item['sku']);
    final skuId = commerceId(item['skuId'] ?? item['sku_id'] ?? sku['id']);
    final stock = commerceCents(sku['stock']);
    if (skuId.isEmpty || quantity < 1 || (stock != null && quantity > stock)) {
      _message(context.l10n.outOfStock);
      return;
    }
    setState(() => _busy = true);
    try {
      final cart = await widget.controller.updateGlobalShopCartItem(
        skuId: skuId,
        quantity: quantity,
        selected: selected,
      );
      if (_current) setState(() => _cart = cart);
    } catch (_) {
      if (mounted) _message(context.l10n.serviceUnavailable);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _remove(Map<String, Object?> item) async {
    if (!_current || _busy || _capabilities.readOnly) return;
    final id = commerceId(item['id']);
    if (id.isEmpty) return;
    setState(() => _busy = true);
    try {
      final cart = await widget.controller.removeGlobalShopCartItem(id);
      if (_current) setState(() => _cart = cart);
    } catch (_) {
      if (mounted) _message(context.l10n.serviceUnavailable);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _checkout() async {
    if (!_current ||
        _busy ||
        _loading ||
        _subtotalCents == null ||
        !_capabilities.acceptsOrders) {
      return;
    }
    final items = _selected
        .map((item) {
          final sku = commerceMap(item['sku']);
          return <String, Object?>{
            'skuId': commerceId(item['skuId'] ?? item['sku_id'] ?? sku['id']),
            'quantity': commerceCents(item['quantity'])!,
            'sku': sku,
            'product': commerceMap(sku['product']),
          };
        })
        .where((item) => commerceId(item['skuId']).isNotEmpty)
        .toList();
    if (items.isEmpty) {
      _message(context.l10n.selectItemsToContinue);
      return;
    }
    final placed = await openGlobalShopCheckout(
      context,
      controller: widget.controller,
      items: items,
      capabilities: _capabilities,
    );
    if (mounted && placed) await _load();
  }

  void _message(String value) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(value)));
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.controller,
    builder: (context, _) => !_current
        ? Scaffold(
            appBar: AppBar(title: Text(context.l10n.cart)),
            body: Center(child: Text(context.l10n.signInToShopHint)),
          )
        : _buildCart(context),
  );

  Widget _buildCart(BuildContext context) => Scaffold(
    key: const Key('global-shop-cart-page'),
    appBar: AppBar(title: Text(context.l10n.cart)),
    body: _loading
        ? const Center(child: CircularProgressIndicator())
        : _failed
        ? GlobalShopRetry(onRetry: _load)
        : _items.isEmpty
        ? _EmptyCart(onBrowse: () => Navigator.of(context).pop())
        : RefreshIndicator(
            onRefresh: _load,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              children: [
                if (!_capabilities.acceptsOrders)
                  GlobalShopNotice(
                    text: globalShopOrderingNotice(
                      context,
                      widget.controller,
                      _capabilities,
                    ),
                  ),
                for (final item in _items)
                  AbsorbPointer(
                    absorbing: _capabilities.readOnly,
                    child: _cartItem(item),
                  ),
              ],
            ),
          ),
    bottomNavigationBar: _items.isEmpty || _loading || _failed
        ? null
        : _checkoutBar(),
  );

  Widget _checkoutBar() {
    final subtotal = _subtotalCents;
    final count = context.l10n.selectedItems(_selectedQuantity);
    return ShopActionBar(
      summary: _selected.isEmpty
          ? Text(count)
          : ShopAmount(
              key: const Key('shop-cart-subtotal'),
              label: count,
              value: globalShopMoney(
                context,
                _capabilities.withCurrency({'priceCents': subtotal}),
              ),
            ),
      action: FilledButton(
        key: const Key('global-cart-checkout'),
        onPressed:
            _busy ||
                _selected.isEmpty ||
                !_capabilities.acceptsOrders ||
                subtotal == null
            ? null
            : _checkout,
        child: Text(context.l10n.checkout, textAlign: TextAlign.center),
      ),
    );
  }

  Widget _cartItem(Map<String, Object?> item) {
    final sku = commerceMap(item['sku']);
    final product = commerceMap(sku['product']);
    final quantity = commerceCents(item['quantity']);
    final stock = commerceCents(sku['stock']);
    final available = item['available'] == true;
    final selected = item['selected'] == true;
    final mutable = !_busy && !_capabilities.readOnly;
    final name = commerceText(product['displayName']).isNotEmpty
        ? commerceText(product['displayName'])
        : commerceText(product['name']);
    final spec = commerceText(sku['specification']);
    final image = commerceText(sku['image']);
    final theme = Theme.of(context).textTheme;
    final unit = commerceCents(sku['salePriceCents']);
    final amount = globalShopMoney(
      context,
      _capabilities.withCurrency(sku),
      amountKey: 'salePriceCents',
    );
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 12, 14, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Checkbox(
                  semanticLabel: '$name $spec',
                  value: selected && available,
                  onChanged: !mutable || !available || quantity == null
                      ? null
                      : (value) => _update(
                          item,
                          quantity: quantity,
                          selected: value == true,
                        ),
                ),
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: SizedBox.square(
                    dimension: 58,
                    child: GlobalShopImage(
                      image.isNotEmpty
                          ? image
                          : commerceText(product['coverImage']),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(name, style: theme.titleSmall),
                      if (spec.isNotEmpty)
                        Text(
                          spec,
                          style: theme.bodySmall?.copyWith(
                            color: SaydianColors.muted,
                          ),
                        ),
                      const SizedBox(height: 6),
                      Text(
                        amount,
                        style: theme.titleSmall?.copyWith(
                          color: SaydianColors.techBlue,
                        ),
                      ),
                      if (!available)
                        Text(
                          context.l10n.outOfStock,
                          style: theme.bodySmall?.copyWith(
                            color: SaydianColors.warning,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 6,
              children: [
                IconButton(
                  tooltip: context.l10n.delete,
                  onPressed: mutable ? () => _remove(item) : null,
                  icon: const Icon(
                    Icons.delete_outline,
                    color: SaydianColors.muted,
                  ),
                ),
                if (quantity != null && quantity > 0)
                  ShopQuantity(
                    quantity: quantity,
                    decrease:
                        !mutable ||
                            quantity <= 1 ||
                            (stock != null && stock < 1)
                        ? null
                        : () => _update(
                            item,
                            quantity: stock != null && quantity > stock
                                ? stock
                                : quantity - 1,
                            selected: selected,
                          ),
                    increase:
                        !mutable ||
                            !available ||
                            quantity >= 999 ||
                            stock == null ||
                            quantity >= stock
                        ? null
                        : () => _update(
                            item,
                            quantity: quantity + 1,
                            selected: selected,
                          ),
                  ),
              ],
            ),
            if (available &&
                quantity != null &&
                quantity > 1 &&
                unit != null &&
                unit >= 0)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  '${context.l10n.shopSubtotal}  ${globalShopMoney(context, _capabilities.withCurrency({...sku, "priceCents": unit * quantity}))}',
                  textAlign: TextAlign.end,
                  style: theme.bodySmall,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _EmptyCart extends StatelessWidget {
  const _EmptyCart({required this.onBrowse});
  final VoidCallback onBrowse;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.shopping_cart_outlined, size: 52),
          const SizedBox(height: 16),
          Text(context.l10n.cartEmpty),
          const SizedBox(height: 16),
          OutlinedButton(
            onPressed: onBrowse,
            child: Text(context.l10n.returnShop),
          ),
        ],
      ),
    ),
  );
}

class GlobalShopCheckoutPage extends StatefulWidget {
  const GlobalShopCheckoutPage({
    required this.controller,
    required this.items,
    required this.capabilities,
    this.onWapConfirmed,
    super.key,
  });

  final AppController controller;
  final List<Map<String, Object?>> items;
  final GlobalCommerceCapabilities capabilities;
  final ValueChanged<int>? onWapConfirmed;

  @override
  State<GlobalShopCheckoutPage> createState() => _GlobalShopCheckoutPageState();
}

class _GlobalShopCheckoutPageState extends State<GlobalShopCheckoutPage> {
  late final Object? _owner = widget.controller.shopSession;
  bool get _current =>
      mounted && _owner != null && widget.controller.shopSession == _owner;
  GlobalShopPaymentOptions _options = const GlobalShopPaymentOptions(
    GlobalCommerceCapabilities.unavailable,
  );
  List<Map<String, Object?>> _addresses = const [];
  List<Map<String, Object?>> _coupons = const [];
  bool _couponsFailed = false;
  bool _loadingCoupons = false;
  Map<String, Object?>? _address;
  Map<String, Object?>? _coupon;
  Map<String, Object?>? _quote;
  late GlobalCommerceCapabilities _capabilities;
  final _remark = TextEditingController();
  final _points = TextEditingController();
  Timer? _quoteTimer;
  bool _loading = true;
  bool _quoting = false;
  bool _quoteFailed = false;
  bool _submitting = false;
  bool _submissionUncertain = false;
  bool _failed = false;
  int _quoteGeneration = 0;
  String? _idempotencyKey;
  Map<String, Object?>? _frozenRequest;

  @override
  void initState() {
    super.initState();
    _capabilities = widget.capabilities;
    if (_current) unawaited(_load());
  }

  @override
  void dispose() {
    _quoteTimer?.cancel();
    _remark.dispose();
    _points.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      // Optional coupons must not hold up address entry or the first quote.
      unawaited(_loadCoupons());
      final values = await Future.wait<Object?>([
        widget.controller.loadGlobalShopAddresses(),
        widget.controller.loadGlobalShopPaymentOptions(),
        _readDraft(),
      ]);
      if (!_current) return;
      _addresses = values[0] as List<Map<String, Object?>>;
      _options = values[1] as GlobalShopPaymentOptions;
      _capabilities = _options.capabilities;
      final preferred = _addresses
          .where((item) => item['isDefault'] == true)
          .firstOrNull;
      // Don't silently deliver to someone else if the preferred market closed.
      _address = preferred == null
          ? _addresses.where(_canDeliver).firstOrNull
          : _canDeliver(preferred)
          ? preferred
          : null;
      if (!_restoreDraft(commerceMap(values[2]))) unawaited(_refreshQuote());
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  bool _canDeliver(Map<String, Object?> item) =>
      commerceId(item['id']).isNotEmpty &&
      _capabilities.countryCodes.contains(item['countryCode']);

  Future<void> _loadCoupons() async {
    if (_loadingCoupons || !_current) return;
    setState(() {
      _loadingCoupons = true;
      _couponsFailed = false;
    });
    try {
      final rows = await widget.controller.loadGlobalShopCoupons();
      if (!_current) return;
      _coupons = rows;
      final id = commerceId(_frozenRequest?['couponClaimId']);
      if (id.isNotEmpty) {
        _coupon = rows.where((row) => commerceId(row['id']) == id).firstOrNull;
      }
    } catch (_) {
      if (_current) _couponsFailed = true;
    } finally {
      if (_current) setState(() => _loadingCoupons = false);
    }
  }

  List<Map<String, Object?>> get _orderItems => widget.items
      .map(
        (item) => <String, Object?>{
          'skuId': commerceId(item['skuId']),
          'quantity': commerceCents(item['quantity']) ?? 1,
        },
      )
      .where((item) => commerceId(item['skuId']).isNotEmpty)
      .toList(growable: false);

  String get _draftKey {
    final canonical =
        _orderItems.map((row) => Map<String, Object?>.from(row)).toList()..sort(
          (left, right) =>
              commerceId(left['skuId']).compareTo(commerceId(right['skuId'])),
        );
    return 'checkout:${sha256.convert(utf8.encode(jsonEncode(canonical)))}';
  }

  Future<Map<String, Object?>?> _readDraft() async {
    try {
      return widget.controller.readGlobalShopDraft(_draftKey);
    } catch (_) {
      return null;
    }
  }

  bool _restoreDraft(Map<String, Object?> saved) {
    final request = commerceMap(saved['request']);
    final savedItems =
        commerceRows(request['items'])
            .map(
              (row) => <String, Object?>{
                'skuId': commerceId(row['skuId']),
                'quantity': commerceCents(row['quantity']) ?? 0,
              },
            )
            .toList()
          ..sort(
            (left, right) =>
                commerceId(left['skuId']).compareTo(commerceId(right['skuId'])),
          );
    final expectedItems =
        _orderItems.map((row) => Map<String, Object?>.from(row)).toList()..sort(
          (left, right) =>
              commerceId(left['skuId']).compareTo(commerceId(right['skuId'])),
        );
    final key = commerceText(request['idempotencyKey']);
    final fingerprint = commerceText(request['expectedQuote']);
    final addressId = commerceId(request['addressId']);
    if (saved['version'] != 1 ||
        !RegExp(r'^[A-Za-z0-9_-]{8,128}$').hasMatch(key) ||
        !RegExp(r'^q1:[a-f0-9]{64}$').hasMatch(fingerprint) ||
        addressId.isEmpty ||
        jsonEncode(savedItems) != jsonEncode(expectedItems)) {
      return false;
    }
    _frozenRequest = request;
    _idempotencyKey = key;
    _submissionUncertain = true;
    _quote = commerceMap(saved['quote']);
    _address = _addresses.cast<Map<String, Object?>?>().firstWhere(
      (row) => commerceId(row?['id']) == addressId,
      orElse: () => <String, Object?>{'id': addressId},
    );
    final couponId = commerceId(request['couponClaimId']);
    _coupon = couponId.isEmpty
        ? null
        : _coupons.cast<Map<String, Object?>?>().firstWhere(
            (row) => commerceId(row?['id']) == couponId,
            orElse: () => null,
          );
    _points.text = ((commerceCents(request['pointCents']) ?? 0) / 100)
        .toStringAsFixed(2);
    _remark.text = commerceText(request['buyerRemark']);
    return true;
  }

  Future<void> _clearDraft() async {
    try {
      await widget.controller.clearGlobalShopDraft(_draftKey);
    } catch (_) {
      // The server idempotency key still prevents a duplicate if secure
      // storage is temporarily unavailable during cleanup.
    }
  }

  // Points are sent in hundredths. Do not silently round invalid input or
  // let a quote for a previous value be used with a new redemption amount.
  int? _pointCents() {
    final value = _points.text.trim().replaceAll(',', '.');
    if (value.isEmpty) return 0;
    if (!RegExp(r'^[0-9]{1,10}(?:\.[0-9]{0,2})?$').hasMatch(value)) return null;
    final parts = value.split('.');
    final fraction = parts.length == 2 ? parts.last.padRight(2, '0') : '00';
    return int.parse(parts.first) * 100 + int.parse(fraction);
  }

  void _pointsChanged(String _) {
    _quoteTimer?.cancel();
    _quoteGeneration++;
    final valid = _pointCents() != null;
    setState(() {
      _quote = null;
      _quoteFailed = false;
      _quoting = valid && _address != null;
    });
    if (_quoting) {
      _quoteTimer = Timer(const Duration(milliseconds: 400), _refreshQuote);
    }
  }

  Future<void> _refreshQuote() async {
    if (!_current || _submissionUncertain) return;
    _quoteTimer?.cancel();
    final generation = ++_quoteGeneration;
    final address = _address;
    final points = _pointCents();
    if (address == null || _orderItems.isEmpty || points == null) {
      setState(() {
        _quote = null;
        _quoting = false;
        _quoteFailed = false;
      });
      return;
    }
    setState(() {
      _quoting = true;
      _quote = null;
      _quoteFailed = false;
    });
    try {
      final result = await widget.controller.previewGlobalShopOrder(
        addressId: commerceId(address['id']),
        items: _orderItems,
        couponClaimId: _coupon == null ? null : commerceId(_coupon!['id']),
        pointCents: points,
        buyerRemark: _remark.text,
      );
      final quotedAddress = commerceMap(result['address']);
      if (quotedAddress.isNotEmpty &&
          (commerceId(quotedAddress['id']) != commerceId(address['id']) ||
              !_canDeliver(quotedAddress))) {
        throw StateError('invalid address');
      }
      final quote = commerceMap(result['quote']);
      if (!RegExp(
            r'^q1:[a-f0-9]{64}$',
          ).hasMatch(commerceText(quote['fingerprint'])) ||
          (commerceCents(quote['payableCents']) ?? 0) <= 0 ||
          _capabilities.currency == null ||
          _capabilities.currencyExponent == null ||
          (quote['currency'] != null &&
              quote['currency'] != _capabilities.currency) ||
          (quote['currencyExponent'] != null &&
              quote['currencyExponent'] != _capabilities.currencyExponent)) {
        throw StateError('invalid quote');
      }
      if (_current && generation == _quoteGeneration) {
        setState(() {
          if (quotedAddress.isNotEmpty) _select(quotedAddress);
          _quote = _capabilities.withCurrency(quote);
        });
      }
    } catch (_) {
      if (_current && generation == _quoteGeneration) {
        setState(() {
          _quote = null;
          _quoteFailed = true;
        });
      }
    } finally {
      if (_current && generation == _quoteGeneration) {
        setState(() => _quoting = false);
      }
    }
  }

  void _select(Map<String, Object?> selected) {
    _address = selected;
    _addresses = [
      selected,
      for (final row in _addresses)
        if (row['id'] != selected['id'])
          if (selected['isDefault'] == true && row['isDefault'] == true)
            {...row, 'isDefault': false}
          else
            row,
    ];
  }

  void _useAddress(Map<String, Object?> selected) {
    if (!_current ||
        _submitting ||
        _submissionUncertain ||
        !_canDeliver(selected)) {
      return;
    }
    setState(() => _select(selected));
    unawaited(_refreshQuote());
  }

  Future<void> _chooseAddress() async {
    if (!_current ||
        _submitting ||
        _submissionUncertain ||
        ModalRoute.isCurrentOf(context) == false) {
      return;
    }
    final selected = await Navigator.of(context).push<Map<String, Object?>>(
      MaterialPageRoute(
        builder: (ctx) => !_current
            ? _signedOutAddress(ctx)
            : GlobalShopAddressesPage(
                controller: widget.controller,
                selectMode: true,
                capabilities: _capabilities,
                initialItems: _addresses,
                selectedId: commerceId(_address?['id']),
              ),
      ),
    );
    if (selected != null && _current && !identical(selected, _address)) {
      _useAddress(selected);
    }
  }

  bool get _directWap =>
      widget.onWapConfirmed != null &&
      _options.onlyWap &&
      _address?['countryCode'] == 'CN' &&
      !_submissionUncertain &&
      _quote != null;

  Future<void> _placeOrder() async {
    if (!_canPlaceOrder || ModalRoute.isCurrentOf(context) == false) return;
    setState(() => _submitting = true);
    var request = _frozenRequest;
    final confirmedCents = request == null && _directWap
        ? commerceCents(_quote?['payableCents'])
        : null;
    if (request == null) {
      final quote = _quote!;
      // A device, a channel or the market may have changed while the
      // customer edited the address. Do not reserve an unpayable new order.
      try {
        final options = await widget.controller.loadGlobalShopPaymentOptions();
        if (!mounted || !_current) return;
        _options = options;
        _capabilities = options.capabilities;
        if (!_canDeliver(_address!)) {
          setState(() {
            _submitting = false;
            _address = null;
            _quote = null;
          });
          _message(context.l10n.marketUnavailable);
          return;
        }
        if (!options.canCheckout) {
          setState(() => _submitting = false);
          return;
        }
      } catch (_) {
        if (mounted && _current) {
          setState(() => _submitting = false);
          _message(context.l10n.serviceUnavailable);
        }
        return;
      }
      final fingerprint = commerceText(quote['fingerprint']);
      if (!identical(_quote, quote) ||
          quote['currency'] != _capabilities.currency ||
          quote['currencyExponent'] != _capabilities.currencyExponent) {
        setState(() => _submitting = false);
        _message(context.l10n.checkoutPriceChanged);
        await _refreshQuote();
        return;
      }
      final key = _idempotencyKey ??= 'app-${const Uuid().v4()}';
      request = <String, Object?>{
        'addressId': commerceId(_address!['id']),
        'items': _orderItems,
        'expectedQuote': fingerprint,
        'idempotencyKey': key,
        if (_coupon != null) 'couponClaimId': commerceId(_coupon!['id']),
        'pointCents': _pointCents()!,
        if (_remark.text.trim().isNotEmpty) 'buyerRemark': _remark.text.trim(),
      };
      try {
        await widget.controller.writeGlobalShopDraft(_draftKey, {
          'version': 1,
          'request': request,
          'quote': quote,
        });
        if (!_current) return;
        _frozenRequest = request;
      } catch (_) {
        _idempotencyKey = null;
        if (mounted) {
          setState(() => _submitting = false);
          _message(context.l10n.serviceUnavailable);
        }
        return;
      }
    }
    try {
      final order = await widget.controller.placeGlobalShopOrder(
        addressId: commerceId(request['addressId']),
        items: commerceRows(request['items']),
        expectedQuote: commerceText(request['expectedQuote']),
        idempotencyKey: commerceText(request['idempotencyKey']),
        couponClaimId: commerceId(request['couponClaimId']).isEmpty
            ? null
            : commerceId(request['couponClaimId']),
        pointCents: commerceCents(request['pointCents']) ?? 0,
        buyerRemark: commerceText(request['buyerRemark']),
      );
      final id = commerceId(order['id']);
      if (id.isEmpty) throw StateError('missing order');
      if (!_current) return;
      await _clearDraft();
      if (mounted && _current) {
        if (confirmedCents != null && _directWap) {
          widget.onWapConfirmed!(confirmedCents);
        }
        Navigator.of(context).pop(id);
      }
    } on ApiException catch (error) {
      if (!_current) return;
      final deterministic =
          error.code == 'quote_changed' ||
          (error.statusCode != null &&
              error.statusCode! >= 400 &&
              error.statusCode! < 500 &&
              error.code != 'order_in_progress');
      if (deterministic) {
        _idempotencyKey = null;
        _frozenRequest = null;
        await _clearDraft();
        if (mounted) {
          setState(() => _submissionUncertain = false);
          _message(
            error.code == 'quote_changed'
                ? context.l10n.checkoutPriceChanged
                : context.l10n.serviceUnavailable,
          );
        }
        if (error.code == 'quote_changed') await _refreshQuote();
      } else if (mounted) {
        setState(() => _submissionUncertain = true);
        _message(context.l10n.orderSubmissionUncertain);
      }
    } catch (_) {
      if (mounted) {
        setState(() => _submissionUncertain = true);
        _message(context.l10n.orderSubmissionUncertain);
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  bool get _canPlaceOrder =>
      _current &&
      !_submitting &&
      !_quoting &&
      _capabilities.acceptsOrders &&
      (_frozenRequest != null ||
          (_address != null &&
              _canDeliver(_address!) &&
              _pointCents() != null &&
              _quote != null &&
              _options.canCheckout));

  void _message(String value) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(value)));
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.controller,
    builder: (context, _) => !_current
        ? Scaffold(
            appBar: AppBar(),
            body: Center(child: Text(uiCopy(context, "请登录后重新打开订单"))),
          )
        : PopScope(canPop: !_submitting, child: _buildCheckout(context)),
  );

  Widget _buildCheckout(BuildContext context) {
    if (!_loading &&
        !_failed &&
        !_submissionUncertain &&
        _address == null &&
        _addresses.isEmpty &&
        _options.canCheckout &&
        _capabilities.countryCodes.isNotEmpty) {
      return GlobalShopAddressEditPage(
        controller: widget.controller,
        capabilities: _capabilities,
        useForCheckout: true,
        onFirstAddress: _useAddress,
      );
    }
    return Scaffold(
      key: const Key('global-shop-checkout-page'),
      appBar: AppBar(title: Text(context.l10n.confirmOrder)),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _failed
          ? GlobalShopRetry(onRetry: _load)
          : ListView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              children: [
                _addressCard(),
                const SizedBox(height: 12),
                _itemsCard(),
                const SizedBox(height: 12),
                _benefitsCard(),
                const SizedBox(height: 12),
                _totalsCard(),
                const SizedBox(height: 12),
                if (_submissionUncertain)
                  GlobalShopNotice(text: context.l10n.orderSubmissionUncertain)
                else if (!_capabilities.acceptsOrders)
                  GlobalShopNotice(
                    text: globalShopOrderingNotice(
                      context,
                      widget.controller,
                      _capabilities,
                    ),
                  )
                else if (!_options.canCheckout) ...[
                  GlobalShopNotice(text: context.l10n.paymentUnavailable),
                  TextButton.icon(
                    key: const Key('global-retry-payment-options'),
                    onPressed: _loading || _submitting
                        ? null
                        : _retryPaymentOptions,
                    icon: const Icon(Icons.refresh),
                    label: Text(context.l10n.retry),
                  ),
                ],
              ],
            ),
      bottomNavigationBar: _loading || _failed ? null : _orderBar(),
    );
  }

  Widget _orderBar() {
    final quote = _quote;
    final chooseAddress =
        _address == null && !_submissionUncertain && !_submitting;
    final label = _submitting || _quoting
        ? context.l10n.loading
        : _submissionUncertain
        ? context.l10n.retry
        : chooseAddress
        ? context.l10n.chooseDeliveryAddress
        : _directWap
        ? context.l10n.shopPlaceAndPay
        : context.l10n.placeOrder;
    return ShopActionBar(
      summary: quote == null
          ? null
          : ShopAmount(
              key: const Key('shop-confirm-amount'),
              label: _directWap
                  ? '${context.l10n.alipayLabel} · ${context.l10n.amountDue}'
                  : context.l10n.amountDue,
              value: globalShopMoney(
                context,
                _capabilities.withCurrency(quote),
                amountKey: 'payableCents',
              ),
            ),
      action: FilledButton(
        key: const Key('global-place-order'),
        onPressed: chooseAddress
            ? _chooseAddress
            : (_canPlaceOrder ? _placeOrder : null),
        child: Semantics(
          liveRegion: _submitting || _quoting,
          child: Text(label, textAlign: TextAlign.center),
        ),
      ),
    );
  }

  Future<void> _retryPaymentOptions() async {
    if (!_current || _loading || _submitting) return;
    setState(() => _loading = true);
    try {
      final options = await widget.controller.loadGlobalShopPaymentOptions();
      if (!_current) return;
      _options = options;
      _capabilities = options.capabilities;
      if (_address != null && !_canDeliver(_address!)) {
        _address = null;
        _quote = null;
      }
      if (_options.canCheckout) await _refreshQuote();
    } catch (_) {
      if (mounted && _current) _message(context.l10n.serviceUnavailable);
    } finally {
      if (_current) setState(() => _loading = false);
    }
  }

  Widget _addressCard() => Card(
    clipBehavior: Clip.antiAlias,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(20),
      side: const BorderSide(color: Color(0xFFABCCC7)),
    ),
    child: InkWell(
      key: const Key('shop-address-picker'),
      borderRadius: BorderRadius.circular(16),
      onTap: _submitting || _submissionUncertain ? null : _chooseAddress,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            const Icon(
              Icons.location_on_outlined,
              color: SaydianColors.techBlue,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _address == null
                  ? Text(context.l10n.chooseDeliveryAddress)
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${commerceText(_address!['name'])}  ${commerceText(_address!['mobile'])}',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 4),
                        Text(_addressText(_address!)),
                      ],
                    ),
            ),
            const Icon(Icons.chevron_right),
          ],
        ),
      ),
    ),
  );

  Widget _itemsCard() => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            context.l10n.productInfo,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          for (final item in widget.items) _checkoutItem(item),
        ],
      ),
    ),
  );

  Widget _checkoutItem(Map<String, Object?> item) {
    final sku = commerceMap(item['sku']);
    final product = commerceMap(item['product']);
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: SizedBox.square(
        dimension: 52,
        child: GlobalShopImage(
          commerceText(sku['image']).isNotEmpty
              ? commerceText(sku['image'])
              : commerceText(product['coverImage']),
        ),
      ),
      title: Text(
        commerceText(product['displayName']).isNotEmpty
            ? commerceText(product['displayName'])
            : commerceText(product['name']),
      ),
      subtitle: Text(
        '${commerceText(sku['specification']).isEmpty ? context.l10n.defaultVariant : commerceText(sku['specification'])} × ${commerceCents(item['quantity']) ?? 1}',
      ),
    );
  }

  Widget _benefitsCard() {
    final available = _coupons.where((row) => row['usedAt'] == null).toList();
    final edit = !_submitting && !_submissionUncertain;
    final invalid = _pointCents() == null;
    final title =
        available.isEmpty &&
            _coupon == null &&
            !_loadingCoupons &&
            !_couponsFailed
        ? '${context.l10n.points} · ${context.l10n.orderNote}'
        : context.l10n.shopOptions;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        key: const PageStorageKey('shop-checkout-extras'),
        maintainState: true,
        initiallyExpanded: invalid || _coupon != null || _submissionUncertain,
        shape: const Border(),
        collapsedShape: const Border(),
        tilePadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
        childrenPadding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
        title: Text(title, style: Theme.of(context).textTheme.titleSmall),
        subtitle: invalid
            ? Text(
                context.l10n.shopInvalidPoints,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              )
            : null,
        children: [
          if (_loadingCoupons)
            const LinearProgressIndicator()
          else if (_couponsFailed)
            TextButton.icon(
              onPressed: edit ? _loadCoupons : null,
              icon: const Icon(Icons.refresh),
              label: Text(
                '${context.l10n.ownedCoupons} · ${context.l10n.retry}',
              ),
            ),
          if (available.isNotEmpty) ...[
            DropdownButtonFormField<String?>(
              isExpanded: true,
              initialValue: _coupon == null ? null : commerceId(_coupon!['id']),
              decoration: InputDecoration(labelText: context.l10n.ownedCoupons),
              items: [
                DropdownMenuItem<String?>(
                  value: null,
                  child: Text(context.l10n.noCoupon),
                ),
                for (final claim in available)
                  DropdownMenuItem<String?>(
                    value: commerceId(claim['id']),
                    child: Text(
                      commerceText(commerceMap(claim['coupon'])['name']),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: !edit
                  ? null
                  : (id) {
                      setState(() {
                        _coupon = id == null
                            ? null
                            : available.firstWhere(
                                (row) => commerceId(row['id']) == id,
                              );
                      });
                      unawaited(_refreshQuote());
                    },
            ),
            const SizedBox(height: 16),
          ],
          TextField(
            key: const Key('shop-point-input'),
            controller: _points,
            enabled: edit,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: context.l10n.pointsToUse,
              hintText: '0.00',
            ),
            onChanged: _pointsChanged,
            onSubmitted: (_) => _refreshQuote(),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _remark,
            enabled: edit,
            maxLength: 500,
            minLines: 1,
            maxLines: 3,
            decoration: InputDecoration(
              labelText: context.l10n.orderNote,
              hintText: context.l10n.noteToSeller,
            ),
          ),
        ],
      ),
    );
  }

  Widget _totalsCard() {
    final quote = _quote;
    if (quote == null && !_quoteFailed && !_quoting) {
      return const SizedBox.shrink();
    }
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: _quoting
            ? const LinearProgressIndicator()
            : quote == null
            ? Column(
                children: [
                  Text(context.l10n.serviceUnavailable),
                  TextButton(
                    onPressed: _submissionUncertain ? null : _refreshQuote,
                    child: Text(context.l10n.refreshOrderTotal),
                  ),
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _moneyLine(
                    context.l10n.itemsSubtotal,
                    quote,
                    'subtotalCents',
                  ),
                  if ((commerceCents(quote['couponDiscountCents']) ?? 0) > 0)
                    _moneyLine(
                      context.l10n.discount,
                      quote,
                      'couponDiscountCents',
                      minus: true,
                    ),
                  if ((commerceCents(quote['pointDiscountCents']) ?? 0) > 0)
                    _moneyLine(
                      context.l10n.points,
                      quote,
                      'pointDiscountCents',
                      minus: true,
                    ),
                  if (quote.containsKey('shippingCents'))
                    _moneyLine(
                      context.l10n.shippingFee,
                      quote,
                      'shippingCents',
                    ),
                ],
              ),
      ),
    );
  }

  Widget _moneyLine(
    String label,
    Map<String, Object?> quote,
    String key, {
    bool minus = false,
  }) {
    final text = globalShopMoney(
      context,
      _capabilities.withCurrency(quote),
      amountKey: key,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        spacing: 8,
        runSpacing: 2,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(label, style: Theme.of(context).textTheme.bodySmall),
          Text(
            '${minus ? "−" : ""}$text',
            style: Theme.of(context).textTheme.titleSmall,
          ),
        ],
      ),
    );
  }
}

class GlobalShopAddressesPage extends StatefulWidget {
  const GlobalShopAddressesPage({
    required this.controller,
    this.selectMode = false,
    this.initialItems,
    this.selectedId,
    this.capabilities,
    super.key,
  });

  final AppController controller;
  final bool selectMode;
  final List<Map<String, Object?>>? initialItems;
  final String? selectedId;
  final GlobalCommerceCapabilities? capabilities;

  @override
  State<GlobalShopAddressesPage> createState() =>
      _GlobalShopAddressesPageState();
}

class _GlobalShopAddressesPageState extends State<GlobalShopAddressesPage> {
  List<Map<String, Object?>> _items = const [];
  late GlobalCommerceCapabilities _capabilities;
  late final Object? _owner = widget.controller.shopSession;
  bool get _current =>
      mounted && _owner != null && _owner == widget.controller.shopSession;
  bool _loading = true;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _capabilities =
        widget.capabilities ?? GlobalCommerceCapabilities.unavailable;
    if (widget.initialItems != null && widget.capabilities != null) {
      _items = widget.initialItems!;
      _loading = false;
    } else {
      unawaited(_load());
    }
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final items = await widget.controller.loadGlobalShopAddresses();
      var capabilities = _capabilities;
      if (widget.capabilities == null) {
        try {
          capabilities = GlobalCommerceCapabilities.fromJson(
            await widget.controller.loadGlobalCommerceCapabilities(),
          );
        } catch (_) {
          // Existing addresses remain readable when market capabilities are
          // temporarily unavailable. Creation and editing stay disabled.
        }
      }
      if (!mounted) return;
      setState(() {
        _items = items;
        _capabilities = capabilities;
      });
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _edit([Map<String, Object?>? item]) async {
    if (!_current || ModalRoute.isCurrentOf(context) == false) return;
    if (_capabilities.countryCodes.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(context.l10n.marketUnavailable)));
      return;
    }
    final saved = await Navigator.of(context).push<Map<String, Object?>>(
      MaterialPageRoute(
        builder: (ctx) => !_current
            ? _signedOutAddress(ctx)
            : GlobalShopAddressEditPage(
                controller: widget.controller,
                address: item,
                useForCheckout: widget.selectMode,
                capabilities: _capabilities,
              ),
      ),
    );
    if (!mounted || !_current || saved == null) return;
    if (widget.selectMode) {
      Navigator.of(context).pop(saved);
    } else {
      await _load();
    }
  }

  Future<void> _delete(Map<String, Object?> item) async {
    final id = commerceId(item['id']);
    if (id.isEmpty) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.l10n.deleteAddressPrompt),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(context.l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(context.l10n.delete),
          ),
        ],
      ),
    );
    if (confirmed != true || !_current) return;
    try {
      await widget.controller.deleteGlobalShopAddress(id);
      await _load();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.l10n.serviceUnavailable)),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.controller,
    builder: (context, _) =>
        _current ? _content(context) : _signedOutAddress(context),
  );

  Widget _content(BuildContext context) => Scaffold(
    key: const Key('global-shop-addresses-page'),
    appBar: AppBar(
      title: Text(context.l10n.deliveryAddresses),
      actions: [
        IconButton(
          tooltip: context.l10n.newAddress,
          onPressed: _loading || _capabilities.countryCodes.isEmpty
              ? null
              : _edit,
          icon: const Icon(Icons.add),
        ),
      ],
    ),
    body: _loading
        ? const Center(child: CircularProgressIndicator())
        : _failed
        ? GlobalShopRetry(onRetry: _load)
        : _items.isEmpty
        ? Center(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: _capabilities.countryCodes.isEmpty
                  ? GlobalShopNotice(text: context.l10n.marketUnavailable)
                  : FilledButton.icon(
                      onPressed: _edit,
                      icon: const Icon(Icons.add_location_alt_outlined),
                      label: Text(context.l10n.newAddress),
                    ),
            ),
          )
        : RefreshIndicator(
            onRefresh: _load,
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (_capabilities.countryCodes.isEmpty) ...[
                  GlobalShopNotice(text: context.l10n.marketUnavailable),
                  const SizedBox(height: 12),
                ],
                for (final item in _items)
                  Card(
                    margin: const EdgeInsets.only(bottom: 12),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(16),
                      onTap: widget.selectMode
                          ? !_capabilities.countryCodes.contains(
                                  item['countryCode'],
                                )
                                ? null
                                : () {
                                    if (_current) {
                                      Navigator.of(context).pop(item);
                                    }
                                  }
                          : _capabilities.countryCodes.isEmpty
                          ? null
                          : () => _edit(item),
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (widget.selectMode &&
                                item['id'] == widget.selectedId)
                              const Icon(
                                Icons.check_circle,
                                color: SaydianColors.techBlue,
                              )
                            else
                              const Icon(Icons.location_on_outlined),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${commerceText(item['name'])}  ${commerceText(item['mobile'])}',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(_addressText(item)),
                                  if (widget.selectMode &&
                                      !_capabilities.countryCodes.contains(
                                        item['countryCode'],
                                      ))
                                    Text(context.l10n.marketUnavailable)
                                  else if (item['isDefault'] == true)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 8),
                                      child: Chip(
                                        visualDensity: VisualDensity.compact,
                                        label: Text(
                                          context.l10n.defaultAddress,
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            if (!widget.selectMode)
                              PopupMenuButton<String>(
                                onSelected: (value) => value == 'edit'
                                    ? _edit(item)
                                    : _delete(item),
                                itemBuilder: (_) => [
                                  if (_capabilities.countryCodes.isNotEmpty)
                                    PopupMenuItem(
                                      value: 'edit',
                                      child: Text(context.l10n.editAddress),
                                    ),
                                  PopupMenuItem(
                                    value: 'delete',
                                    child: Text(context.l10n.delete),
                                  ),
                                ],
                              )
                            else
                              IconButton(
                                tooltip: context.l10n.editAddress,
                                onPressed: () => _edit(item),
                                icon: const Icon(Icons.edit_outlined),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
  );
}

Widget _signedOutAddress(BuildContext context) => Scaffold(
  appBar: AppBar(),
  body: Center(child: Text(uiCopy(context, "请登录后重新打开订单"))),
);

class GlobalShopAddressEditPage extends StatefulWidget {
  const GlobalShopAddressEditPage({
    required this.controller,
    required this.capabilities,
    this.address,
    this.useForCheckout = false,
    this.onFirstAddress,
    super.key,
  });

  final AppController controller;
  final GlobalCommerceCapabilities capabilities;
  final Map<String, Object?>? address;
  final bool useForCheckout;
  final ValueChanged<Map<String, Object?>>? onFirstAddress;

  @override
  State<GlobalShopAddressEditPage> createState() =>
      _GlobalShopAddressEditPageState();
}

class _GlobalShopAddressEditPageState extends State<GlobalShopAddressEditPage> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _phone;
  late final TextEditingController _province;
  late final TextEditingController _city;
  late final TextEditingController _district;
  late final TextEditingController _detail;
  late final TextEditingController _postalCode;
  late String _country;
  late bool _isDefault;
  late final Object? _owner = widget.controller.shopSession;
  bool get _current =>
      mounted && _owner != null && _owner == widget.controller.shopSession;
  bool _manualRegion = false;
  bool _showPostcode = false;
  bool _pasting = false;
  bool get _cn => _country == 'CN';
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final address = widget.address ?? const <String, Object?>{};
    final countries = widget.capabilities.countryCodes;
    _country = commerceText(address['countryCode']);
    if (_country.isEmpty && countries.isNotEmpty) {
      _country = countries.first;
    }
    _name = TextEditingController(text: commerceText(address['name']));
    final savedPhone = commerceText(
      address['mobile'],
    ).replaceAll(RegExp(r'[\s()-]'), '');
    _phone = TextEditingController(
      text: _cn && savedPhone.startsWith('+86')
          ? savedPhone.substring(3)
          : savedPhone,
    );
    _province = TextEditingController(text: commerceText(address['province']));
    _city = TextEditingController(text: commerceText(address['city']));
    _district = TextEditingController(text: commerceText(address['district']));
    _detail = TextEditingController(text: commerceText(address['detail']));
    _postalCode = TextEditingController(
      text: commerceText(address['postalCode']),
    );
    _isDefault = address['isDefault'] == true;
    _showPostcode = _postalCode.text.isNotEmpty;
  }

  @override
  void dispose() {
    for (final controller in [
      _name,
      _phone,
      _province,
      _city,
      _district,
      _detail,
      _postalCode,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  String _normalizedPhone() {
    final raw = _phone.text.replaceAll(RegExp(r'[\s()-]'), '');
    if (!_cn) return raw;
    final local = raw.replaceFirst(RegExp(r'^\+?86(?=1\d{10}$)'), '');
    return RegExp(r'^1[3-9]\d{9}$').hasMatch(local) ? '+86$local' : '';
  }

  DeliveryRegion get _region => (
    province: _province.text.trim(),
    city: _city.text.trim(),
    district: _district.text.trim(),
  );

  void _setRegion(DeliveryRegion region) {
    _province.text = region.province;
    _city.text = region.city;
    _district.text = region.district;
  }

  Future<void> _paste() async {
    if (_busy || _pasting || !_current || !_cn) return;
    setState(() => _pasting = true);
    FocusScope.of(context).unfocus();
    try {
      final text = (await Clipboard.getData(Clipboard.kTextPlain))?.text ?? '';
      if (!mounted || !_current || !_cn) return;
      final regionData = await ChinaDeliveryRegions.load();
      if (!mounted || !_current || !_cn) return;
      final result = regionData.parse(text);
      if (result == null) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(context.l10n.shopPasteHelp)));
        return;
      }
      _name.text = result.name;
      _phone.text = result.phone;
      _setRegion(result.region);
      _detail.text = result.detail;
      _postalCode.clear();
      _manualRegion = false;
      _formKey.currentState?.validate();
    } catch (_) {
      if (mounted && _current) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(context.l10n.shopPasteHelp)));
      }
    } finally {
      if (mounted) setState(() => _pasting = false);
    }
  }

  Future<void> _pickRegion() async {
    if (_busy || !_current || !_cn) return;
    FocusScope.of(context).unfocus();
    try {
      final data = await ChinaDeliveryRegions.load();
      if (!mounted || !_current || ModalRoute.of(context)?.isCurrent != true) {
        return;
      }
      final region = await showModalBottomSheet<DeliveryRegion>(
        context: context,
        useSafeArea: true,
        isScrollControlled: true,
        builder: (context) => FractionallySizedBox(
          heightFactor: .86,
          child: ShopRegionPicker(regions: data),
        ),
      );
      if (region != null && _current) setState(() => _setRegion(region));
    } catch (_) {
      if (_current) setState(() => _manualRegion = true);
    }
  }

  Future<void> _save() async {
    if (!_current ||
        _busy ||
        _pasting ||
        !widget.capabilities.countryCodes.contains(_country) ||
        ModalRoute.isCurrentOf(context) == false) {
      return;
    }
    final invalid = _formKey.currentState!.validateGranularly();
    if (invalid.isNotEmpty) {
      final first = invalid.first;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (first.mounted && _current) {
          Scrollable.ensureVisible(
            first.context,
            alignment: .2,
            duration: const Duration(milliseconds: 200),
          );
        }
      });
      return;
    }
    setState(() => _busy = true);
    try {
      FocusScope.of(context).unfocus();
      final saved = await widget.controller.saveGlobalShopAddress({
        'countryCode': _country,
        'name': _name.text.trim(),
        'mobile': _normalizedPhone(),
        'province': _province.text.trim(),
        'city': _city.text.trim(),
        'district': _district.text.trim(),
        'detail': _detail.text.trim(),
        'postalCode': _postalCode.text.trim(),
        'isDefault': _isDefault,
      }, id: commerceId(widget.address?['id']));
      if (!_current) return;
      if (commerceId(saved['id']).isEmpty ||
          saved['countryCode'] != _country ||
          (widget.address != null && saved['id'] != widget.address!['id'])) {
        throw StateError('invalid saved address');
      }
      if (widget.onFirstAddress != null) {
        widget.onFirstAddress!(saved);
      } else if (mounted) {
        Navigator.of(context).pop(saved);
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.l10n.serviceUnavailable)),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String? _required(String? value) =>
      value?.trim().isEmpty != false ? context.l10n.requiredField : null;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.controller,
    builder: (context, _) => _current
        ? PopScope(canPop: !_busy, child: _content(context))
        : _signedOutAddress(context),
  );

  Widget _content(BuildContext context) {
    final supportedCountries = widget.capabilities.countryCodes;
    final countries = <String>{
      ...supportedCountries,
      if (_country.isNotEmpty) _country,
    }.toList(growable: false);
    final marketSupported = supportedCountries.contains(_country);
    final enabled = !_busy && !_pasting;
    final l = context.l10n;
    final compactRegion = _cn && !_manualRegion;
    final postalVisible = !_cn || _showPostcode;
    Widget field(
      TextEditingController controller,
      String label,
      String hint, {
      bool required = true,
    }) => Padding(
      padding: const EdgeInsets.only(top: 12),
      child: TextFormField(
        controller: controller,
        enabled: enabled,
        autofillHints: [hint],
        textInputAction: TextInputAction.next,
        decoration: InputDecoration(labelText: label),
        validator: required ? _required : null,
      ),
    );
    return Scaffold(
      key: const Key('global-shop-address-edit-page'),
      appBar: AppBar(
        title: Text(widget.address == null ? l.newAddress : l.editAddress),
      ),
      body: Column(
        children: [
          Expanded(
            child: AutofillGroup(
              onDisposeAction: AutofillContextAction.cancel,
              child: Form(
                key: _formKey,
                child: SingleChildScrollView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (countries.isEmpty || !marketSupported)
                        GlobalShopNotice(text: l.marketUnavailable),
                      if (countries.length > 1 ||
                          (!_cn && countries.isNotEmpty))
                        DropdownButtonFormField<String>(
                          isExpanded: true,
                          initialValue: _country,
                          decoration: InputDecoration(
                            labelText: l.countryRegion,
                          ),
                          items: [
                            for (final country in countries)
                              DropdownMenuItem(
                                value: country,
                                child: Text(country),
                              ),
                          ],
                          onChanged: !enabled || supportedCountries.isEmpty
                              ? null
                              : (value) {
                                  if (value == null || value == _country) {
                                    return;
                                  }
                                  setState(() {
                                    _country = value;
                                    _setRegion((
                                      province: '',
                                      city: '',
                                      district: '',
                                    ));
                                    _manualRegion = false;
                                  });
                                },
                        ),
                      if (_cn && marketSupported && widget.address == null)
                        FilledButton.tonalIcon(
                          key: const Key('shop-paste-address'),
                          icon: const Icon(Icons.content_paste_go_outlined),
                          label: Text(l.shopPasteAddress),
                          onPressed: enabled ? _paste : null,
                        ),
                      const SizedBox(height: 16),
                      TextFormField(
                        key: const Key('shop-recipient'),
                        enabled: enabled,
                        controller: _name,
                        validator: _required,
                        textInputAction: TextInputAction.next,
                        textCapitalization: TextCapitalization.words,
                        autofillHints: const [AutofillHints.name],
                        decoration: InputDecoration(
                          labelText: l.recipient,
                          prefixIcon: const Icon(Icons.person_outline),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        key: const Key('shop-phone'),
                        controller: _phone,
                        enabled: enabled,
                        autofillHints: const [AutofillHints.telephoneNumber],
                        keyboardType: TextInputType.phone,
                        textInputAction: TextInputAction.next,
                        decoration: InputDecoration(
                          labelText: l.phoneNumber,
                          prefixIcon: const Icon(Icons.phone_outlined),
                          hintText: _cn
                              ? uiCopy(context, "请输入11位手机号")
                              : l.shopIntlPhone,
                        ),
                        validator: (_) =>
                            RegExp(
                              r'^\+[1-9]\d{6,14}$',
                            ).hasMatch(_normalizedPhone())
                            ? null
                            : _cn
                            ? l.invalidPhone
                            : l.shopIntlPhone,
                      ),
                      if (compactRegion) ...[
                        const SizedBox(height: 12),
                        FormField<DeliveryRegion>(
                          validator: (_) =>
                              _required(_province.text) ??
                              _required(_city.text),
                          autovalidateMode: AutovalidateMode.onUserInteraction,
                          builder: (state) => InkWell(
                            key: const Key('shop-pick-region'),
                            onTap: enabled
                                ? () async {
                                    await _pickRegion();
                                    if (state.mounted && _current) {
                                      state.didChange(_region);
                                    }
                                  }
                                : null,
                            child: InputDecorator(
                              isEmpty:
                                  _province.text.isEmpty && _city.text.isEmpty,
                              decoration: InputDecoration(
                                labelText: l.shopRegion,
                                errorText: state.errorText,
                                prefixIcon: const Icon(
                                  Icons.location_on_outlined,
                                ),
                                suffixIcon: const Icon(Icons.chevron_right),
                              ),
                              child: Text(deliveryRegionText(_region)),
                            ),
                          ),
                        ),
                      ] else ...[
                        field(
                          _province,
                          l.province,
                          AutofillHints.addressState,
                        ),
                        field(_city, l.city, AutofillHints.addressCity),
                        field(
                          _district,
                          l.district,
                          AutofillHints.sublocality,
                          required: false,
                        ),
                      ],
                      const SizedBox(height: 12),
                      TextFormField(
                        key: const Key('shop-street'),
                        enabled: enabled,
                        controller: _detail,
                        validator: _required,
                        minLines: 2,
                        maxLines: 4,
                        textInputAction: postalVisible
                            ? TextInputAction.next
                            : TextInputAction.done,
                        autofillHints: const [AutofillHints.streetAddressLine1],
                        decoration: InputDecoration(
                          labelText: l.streetAddress,
                          hintText: l.shopStreetHint,
                          alignLabelWithHint: true,
                        ),
                      ),
                      if (postalVisible) ...[
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: _postalCode,
                          enabled: enabled,
                          autofillHints: const [AutofillHints.postalCode],
                          textInputAction: TextInputAction.done,
                          decoration: InputDecoration(labelText: l.postalCode),
                        ),
                      ],
                      if (_cn)
                        Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          children: [
                            if (compactRegion)
                              TextButton(
                                key: const Key('shop-region-manual'),
                                onPressed: enabled
                                    ? () => setState(() => _manualRegion = true)
                                    : null,
                                child: Text(l.shopRegionManual),
                              ),
                            if (!postalVisible)
                              TextButton.icon(
                                icon: const Icon(Icons.add, size: 17),
                                onPressed: enabled
                                    ? () => setState(() => _showPostcode = true)
                                    : null,
                                label: Text(l.postalCode),
                              ),
                          ],
                        ),
                      SwitchListTile.adaptive(
                        contentPadding: EdgeInsets.zero,
                        title: Text(l.defaultAddress),
                        value: _isDefault,
                        onChanged: enabled
                            ? (value) => setState(() => _isDefault = value)
                            : null,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          ShopActionBar(
            action: FilledButton(
              key: const Key('global-address-save'),
              onPressed: enabled && marketSupported ? _save : null,
              child: Text(
                _busy
                    ? l.loading
                    : widget.useForCheckout
                    ? l.shopUseAddress
                    : l.save,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

String _addressText(Map<String, Object?> address) => [
  if (address['countryCode'] != 'CN') commerceText(address['countryCode']),
  [
    commerceText(address['province']),
    if (address['province'] != address['city']) commerceText(address['city']),
    commerceText(address['district']),
  ].where((s) => s.isNotEmpty).join(address['countryCode'] == 'CN' ? '' : ' '),
  commerceText(address['detail']),
  commerceText(address['postalCode']),
].where((value) => value.isNotEmpty).join(' ');
