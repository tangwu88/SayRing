import 'package:saydian_app/l10n/global_locale_controller.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

import '../domain/global_commerce.dart';
import '../services/api_client.dart';
import '../services/app_controller.dart';
import '../services/app_payment_bridge.dart';
import '../services/global_environment.dart';
import 'global_shop_web_checkout_page.dart';
import 'global_shop_widgets.dart';
import '../domain/module_visibility.dart';
import 'module_content_gate.dart';

class GlobalShopPaymentPage extends StatefulWidget {
  const GlobalShopPaymentPage({
    required this.controller,
    required this.orderId,
    super.key,
  });
  final AppController controller;
  final String orderId;

  @override
  State<GlobalShopPaymentPage> createState() => _GlobalShopPaymentPageState();
}

class _GlobalShopPaymentPageState extends State<GlobalShopPaymentPage>
    with WidgetsBindingObserver {
  late final Object? _owner = widget.controller.shopSession;
  Map<String, Object?>? _order;
  GlobalShopPaymentOptions _options = const GlobalShopPaymentOptions(
    GlobalCommerceCapabilities.unavailable,
  );
  AppPaymentProvider? _selected;
  AppPaymentProvider? _launchedProvider;
  final _keys = <AppPaymentProvider, String>{};
  bool _loading = true,
      _paying = false,
      _checking = false,
      _failed = false,
      _closed = false;
  String? _message;
  bool get _current =>
      mounted &&
      !_closed &&
      _owner != null &&
      widget.controller.shopSession == _owner;
  bool get _pending =>
      _order != null && payableShopOrder(_order!, widget.orderId);

  bool get _webEnabled =>
      _pending &&
      _options.allowsWeb(_order) &&
      GlobalEnvironment.shopWebOrder(widget.orderId) != null;

  bool _enabled(AppPaymentProvider provider) =>
      widget.controller.canStartGlobalShopPayment &&
      _options.allowsNative(
        provider == AppPaymentProvider.wechat ? 'wechat_app' : 'alipay_app',
        _order,
      );

  void _updateOrder(Map<String, Object?> order) {
    if (order['id'] != widget.orderId) throw const ApiException('订单已变更');
    _order = order;
    if (_selected == null || !_enabled(_selected!)) {
      _selected = AppPaymentProvider.values.where(_enabled).firstOrNull;
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.controller.addListener(_checkOwner);
    unawaited(_load());
  }

  void _checkOwner() {
    if (!mounted || _closed || _owner == widget.controller.shopSession) return;
    setState(() {
      _closed = true;
      _order = null;
      _selected = null;
      _keys.clear();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.controller.removeListener(_checkOwner);
    super.dispose();
  }

  Future<void> _load() async {
    if (!_current) return;
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final result = await Future.wait<Object>([
        widget.controller.loadGlobalShopOrder(widget.orderId),
        widget.controller.loadGlobalShopPaymentOptions(includeWeb: true),
      ]);
      if (!_current) return;
      _options = result[1] as GlobalShopPaymentOptions;
      _updateOrder(result[0] as Map<String, Object?>);
      setState(() {
        _message = null;
      });
    } catch (_) {
      if (_current) setState(() => _failed = true);
    } finally {
      if (_current) setState(() => _loading = false);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // The embedded cashier owns its own wallet hand-off until it closes.
    if (_paying && _launchedProvider == null) return;
    if (state == AppLifecycleState.resumed && _order != null && _current) {
      unawaited(_resumePayment());
    }
  }

  Future<void> _resumePayment() async {
    await Future<void>.delayed(const Duration(milliseconds: 450));
    if (!_current ||
        _loading ||
        _checking ||
        (_paying && _launchedProvider != AppPaymentProvider.alipay)) {
      return;
    }
    final result = _launchedProvider == AppPaymentProvider.wechat
        ? await widget.controller.takeWechatPaymentResult()
        : null;
    if (!_current) return;
    if (result != null) _showResult(result);
    await _confirmOrder(onReturn: true);
  }

  void _showResult(AppPaymentResult result) {
    if (!_current || !_pending) return;
    setState(
      () => _message = result.isCancelled
          ? uiCopy(context, "已取消支付，订单仍可稍后付款")
          : result.isSuccess
          ? uiCopy(context, "正在确认付款结果，请稍候")
          : uiCopy(context, "付款尚未完成，请查看订单后重试"),
    );
    if (result.isCancelled) _keys.remove(_selected);
  }

  Future<void> _pay() async {
    final provider = _selected;
    if (!_current ||
        _paying ||
        _checking ||
        !_pending ||
        provider == null ||
        !_enabled(provider)) {
      return;
    }
    setState(() {
      _paying = true;
      _message = null;
      _launchedProvider = provider;
    });
    try {
      final result = await widget.controller.startGlobalShopPayment(
        orderId: widget.orderId,
        provider: provider,
        idempotencyKey: _keys.putIfAbsent(
          provider,
          () => 'app-pay-${const Uuid().v4()}',
        ),
      );
      if (!_current) return;
      if (result != null) {
        _showResult(result);
      } else {
        setState(() => _message = uiCopy(context, "请在微信中完成付款，返回后将更新订单状态"));
      }
    } on ApiException catch (error) {
      if (_current) {
        setState(() {
          _launchedProvider = null;
          _message = error.statusCode != null && error.statusCode! >= 500
              ? uiCopy(context, "支付暂时无法使用，请稍后重试")
              : uiErrorCopy(
                  context,
                  error.message,
                  fallback: uiCopy(context, "支付暂时无法使用，请稍后重试"),
                );
        });
      }
    } catch (_) {
      if (_current) {
        setState(() {
          _launchedProvider = null;
          _message = uiCopy(context, "支付暂时无法使用，请稍后重试");
        });
      }
    } finally {
      if (_current) setState(() => _paying = false);
    }
    if (_current && _pending) await _confirmOrder();
  }

  Future<void> _payOnWeb() async {
    if (!_current || _paying || _checking || !_webEnabled) return;
    setState(() {
      _paying = true;
      _message = null;
      _launchedProvider = null;
    });
    var returned = false;
    try {
      await widget.controller.openGlobalShopWebPayment(
        widget.orderId,
        open: (checkout) async {
          if (!_current || ModalRoute.of(context)?.isCurrent != true) return;
          final page = GlobalShopWebCheckoutPage(
            controller: widget.controller,
            owner: _owner!,
            checkout: checkout,
          );
          returned =
              await Navigator.of(
                context,
              ).push<bool>(MaterialPageRoute(builder: (_) => page)) ==
              true;
        },
      );
    } on ApiException catch (error) {
      if (_current) {
        setState(
          () => _message = uiErrorCopy(
            context,
            error.message,
            fallback: uiCopy(context, "支付暂时无法使用，请稍后重试"),
          ),
        );
      }
    } catch (_) {
      if (_current) {
        setState(() => _message = uiCopy(context, "支付暂时无法使用，请稍后重试"));
      }
    } finally {
      if (_current) setState(() => _paying = false);
    }
    if (_current && _pending) await _confirmOrder(attempts: returned ? 4 : 1);
  }

  Future<void> _confirmOrder({bool onReturn = false, int attempts = 4}) async {
    if (!_current || _checking || (_paying && !onReturn)) return;
    setState(() => _checking = true);
    try {
      for (var attempt = 0; attempt < attempts && _current; attempt++) {
        final order = await widget.controller.loadGlobalShopOrder(
          widget.orderId,
        );
        if (!_current) return;
        setState(() => _updateOrder(order));
        if (!_pending) {
          setState(() => _message = null);
          break;
        }
        if (attempt + 1 < attempts) {
          await Future<void>.delayed(const Duration(seconds: 2));
        }
      }
    } catch (_) {
      if (_current) {
        setState(() => _message = uiCopy(context, "订单状态暂未更新，请稍后刷新查看"));
      }
    } finally {
      if (_current) setState(() => _checking = false);
    }
  }

  @override
  Widget build(BuildContext context) => ModuleContentGate(
    controller: widget.controller,
    module: SayRingModule.mall,
    builder: _buildContent,
  );

  Widget _buildContent(BuildContext context) {
    if (_closed || _owner == null) {
      return Scaffold(
        appBar: AppBar(title: Text(uiCopy(context, "订单付款"))),
        body: Center(child: Text(uiCopy(context, "请登录后重新打开订单"))),
      );
    }
    final order = _order ?? const <String, Object?>{};
    final cents = commerceCents(order['payableCents']);
    return Scaffold(
      key: const Key('global-shop-payment-page'),
      appBar: AppBar(title: Text(uiCopy(context, "订单付款"))),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _failed
          ? Center(
              child: TextButton(
                onPressed: _load,
                child: Text(uiCopy(context, "重新加载订单")),
              ),
            )
          : ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Text(
                  commerceText(order['orderNo']),
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                const SizedBox(height: 16),
                Text(
                  globalShopMoney(
                    context,
                    _options.capabilities.withCurrency(order),
                    amountKey: 'payableCents',
                  ),
                  key: const Key('global-payment-amount'),
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
                const SizedBox(height: 24),
                if (_pending) ...[
                  for (final provider in AppPaymentProvider.values.where(
                    _enabled,
                  ))
                    Card(
                      child: ListTile(
                        key: Key('global-payment-${provider.name}'),
                        enabled: _enabled(provider) && !_paying && !_checking,
                        leading: Icon(
                          provider == AppPaymentProvider.wechat
                              ? Icons.chat_bubble_outline
                              : Icons.account_balance_wallet_outlined,
                        ),
                        title: Text(
                          provider == AppPaymentProvider.wechat
                              ? uiCopy(context, "微信支付")
                              : uiCopy(context, "支付宝支付"),
                        ),
                        trailing: _selected == provider
                            ? const Icon(Icons.check_circle_outline)
                            : null,
                        onTap: _enabled(provider) && !_paying && !_checking
                            ? () => setState(() => _selected = provider)
                            : null,
                      ),
                    ),
                  if (_webEnabled) ...[
                    if (_selected != null)
                      OutlinedButton.icon(
                        key: const Key('global-payment-web'),
                        onPressed: _paying || _checking ? null : _payOnWeb,
                        icon: const Icon(Icons.account_balance_wallet_outlined),
                        label: Text(uiCopy(context, "支付宝网页付款")),
                      ),
                  ] else if (_selected == null)
                    Padding(
                      padding: EdgeInsets.symmetric(vertical: 12),
                      child: Text(uiCopy(context, "当前暂无可用的支付方式，请稍后再试或联系客服")),
                    ),
                ] else
                  Text(
                    order['status'] == 'PAID'
                        ? uiCopy(context, "已付款")
                        : uiCopy(context, "订单状态已更新，请返回订单详情查看"),
                  ),
                if (_message != null)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    child: Text(_message!),
                  ),
                TextButton.icon(
                  onPressed: _paying || _checking ? null : _load,
                  icon: const Icon(Icons.refresh),
                  label: Text(
                    _checking
                        ? uiCopy(context, "正在核对订单状态…")
                        : uiCopy(context, "刷新订单状态"),
                  ),
                ),
              ],
            ),
      bottomNavigationBar: !_loading && !_failed && _pending
          ? SafeArea(
              minimum: const EdgeInsets.all(16),
              child: FilledButton(
                key: Key(
                  _selected == null && _webEnabled
                      ? 'global-payment-web'
                      : 'global-payment-submit',
                ),
                onPressed:
                    (_selected != null || _webEnabled) &&
                        !_paying &&
                        !_checking &&
                        cents != null &&
                        cents > 0
                    ? (_selected == null ? _payOnWeb : _pay)
                    : null,
                child: Text(
                  _paying
                      ? uiCopy(context, "正在打开支付…")
                      : _checking
                      ? uiCopy(context, "正在确认订单…")
                      : _selected == null && _webEnabled
                      ? uiCopy(context, "支付宝支付")
                      : uiCopy(context, "确认付款"),
                ),
              ),
            )
          : null,
    );
  }
}
