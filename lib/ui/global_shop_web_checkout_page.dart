import 'dart:async';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../l10n/global_locale_controller.dart';
import '../services/app_controller.dart';
import '../services/shop_web_checkout.dart';

/// A single-use cashier for one member and order. A return (true) asks the
/// order page to poll the server. It never represents successful settlement.
class GlobalShopWebCheckoutPage extends StatefulWidget {
  const GlobalShopWebCheckoutPage({
    required this.controller,
    required this.owner,
    required this.checkout,
    super.key,
  });

  final AppController controller;
  final Object owner;
  final ShopWebCheckout checkout;

  @override
  State<GlobalShopWebCheckoutPage> createState() =>
      _GlobalShopWebCheckoutPageState();
}

class _GlobalShopWebCheckoutPageState extends State<GlobalShopWebCheckoutPage>
    with WidgetsBindingObserver {
  WebViewController? _web;
  Timer? _timeout;
  bool _loading = true;
  bool _failed = false;
  bool _closed = false;
  bool _wallet = false;
  bool _leftApp = false;

  bool get _active =>
      mounted &&
      !_closed &&
      !_failed &&
      widget.controller.shopSession == widget.owner;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_checkOwner);
    WidgetsBinding.instance.addObserver(this);
    unawaited(_open());
  }

  void _checkOwner() {
    if (!mounted || _closed || widget.controller.shopSession == widget.owner) {
      return;
    }
    setState(() {
      _closed = true;
      _web = null;
    });
    _timeout?.cancel();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && ModalRoute.of(context)?.isCurrent == true) {
        Navigator.of(context).pop(false);
      }
    });
  }

  @override
  void dispose() {
    _closed = true;
    _timeout?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    widget.controller.removeListener(_checkOwner);
    super.dispose();
  }

  Future<void> _open() async {
    if (!_active) return;
    _timeout = Timer(const Duration(seconds: 30), _fail);
    try {
      final web = WebViewController();
      await web.setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: _navigate,
          onPageStarted: (url) {
            if (!_active || url == 'about:blank') return;
            final uri = Uri.tryParse(url);
            if (uri != null && widget.checkout.isReturn(uri)) {
              _finish();
            } else if (uri == null || !ShopWebCheckout.isCashier(uri)) {
              _fail();
            }
          },
          onPageFinished: (url) {
            if (!_active || !_loading || url == 'about:blank') return;
            _timeout?.cancel();
            setState(() => _loading = false);
          },
          onWebResourceError: (error) {
            if (error.isForMainFrame == true &&
                !_wallet &&
                error.errorCode != -999) {
              _fail();
            }
          },
        ),
      );
      await web.setJavaScriptMode(JavaScriptMode.unrestricted);
      if (!mounted || !_active || ModalRoute.of(context)?.isCurrent != true) {
        return;
      }
      setState(() => _web = web);
      await web.loadRequest(
        widget.checkout.gateway,
        method: LoadRequestMethod.post,
        headers: const {
          'Content-Type': 'application/x-www-form-urlencoded; charset=UTF-8',
        },
        body: widget.checkout.body,
      );
    } catch (_) {
      _fail();
    }
  }

  NavigationDecision _navigate(NavigationRequest request) {
    if (!_active) return NavigationDecision.prevent;
    final uri = Uri.tryParse(request.url);
    if (uri == null) return NavigationDecision.prevent;
    if (ShopWebCheckout.isCashier(uri)) return NavigationDecision.navigate;
    if (request.isMainFrame && widget.checkout.isReturn(uri)) {
      _finish();
    } else if (request.isMainFrame && ShopWebCheckout.isWallet(uri)) {
      unawaited(_openWallet(uri));
    } else if (request.isMainFrame) {
      _fail();
    }
    return NavigationDecision.prevent;
  }

  Future<void> _openWallet(Uri uri) async {
    if (_wallet || !_active || ModalRoute.of(context)?.isCurrent != true) {
      return;
    }
    _wallet = true;
    _leftApp = false;
    try {
      if (await launchUrl(uri, mode: LaunchMode.externalApplication)) return;
    } catch (_) {
      // Keep the H5 cashier available if the wallet isn't installed.
    }
    _wallet = false;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!_active || !_wallet) return;
    if (state == AppLifecycleState.paused) _leftApp = true;
    if (state == AppLifecycleState.resumed && _leftApp) _finish();
  }

  void _finish() {
    if (!_active || ModalRoute.of(context)?.isCurrent != true) return;
    _closed = true;
    _timeout?.cancel();
    Navigator.of(context).pop(true);
  }

  void _fail() {
    if (!_active || _wallet) return;
    _timeout?.cancel();
    setState(() {
      _failed = true;
      _web = null;
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    key: const Key('global-shop-cashier'),
    appBar: AppBar(title: Text(uiCopy(context, "支付宝支付"))),
    body: SafeArea(
      child: _closed || widget.controller.shopSession != widget.owner
          ? const SizedBox.shrink()
          : _failed
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(uiCopy(context, "收银台暂时无法打开，请返回订单重试")),
                    TextButton(
                      onPressed: () => Navigator.of(context).pop(false),
                      child: Text(uiCopy(context, "返回订单")),
                    ),
                  ],
                ),
              ),
            )
          : Stack(
              children: [
                if (_web != null)
                  Positioned.fill(child: WebViewWidget(controller: _web!)),
                if (_loading) const LinearProgressIndicator(),
              ],
            ),
    ),
  );
}
