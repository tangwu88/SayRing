import 'dart:async';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../l10n/global_locale_controller.dart';
import '../services/app_controller.dart';
import '../services/shop_web_checkout.dart';

/// Neither result is proof of payment. A normal back navigation returns null.
enum ShopWebCheckoutExit { returned, retry }

/// A single-use cashier for one member and order.
class GlobalShopWebCheckoutPage extends StatefulWidget {
  const GlobalShopWebCheckoutPage({
    required this.controller,
    required this.owner,
    required this.checkout,
    required this.amountDue,
    super.key,
  });

  final AppController controller;
  final Object owner;
  final ShopWebCheckout checkout;
  final String amountDue;

  @override
  State<GlobalShopWebCheckoutPage> createState() =>
      _GlobalShopWebCheckoutPageState();
}

class _GlobalShopWebCheckoutPageState extends State<GlobalShopWebCheckoutPage>
    with WidgetsBindingObserver {
  WebViewController? _web;
  Timer? _timeout;
  Timer? _handoff;
  String? _preventedUrl;
  bool _loading = true;
  String? _failure;
  bool _closed = false;
  bool _wallet = false;
  bool _leftApp = false;

  bool get _active =>
      mounted &&
      !_closed &&
      _failure == null &&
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
    _cancelTimers();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && ModalRoute.of(context)?.isCurrent == true) {
        Navigator.of(context).pop();
      }
    });
  }

  @override
  void dispose() {
    _closed = true;
    _cancelTimers();
    WidgetsBinding.instance.removeObserver(this);
    widget.controller.removeListener(_checkOwner);
    super.dispose();
  }

  void _cancelTimers() {
    _timeout?.cancel();
    _handoff?.cancel();
    _preventedUrl = null;
  }

  Future<void> _open() async {
    if (!_active) return;
    _timeout = Timer(const Duration(seconds: 30), () {
      if (!_wallet) _fail('timeout');
    });
    try {
      final web = WebViewController();
      await web.setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: _navigate,
          onPageStarted: (url) => _page(url, finished: false),
          onPageFinished: (url) => _page(url, finished: true),
          onWebResourceError: _resourceError,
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
      _fail('open');
    }
  }

  void _page(String url, {required bool finished}) {
    // WebKit may report a nil provisional URL as an empty string. Neither
    // this nor a blank document is a completed payment page.
    if (!_active || url.isEmpty || url == 'about:blank') return;
    final uri = Uri.tryParse(url);
    // Android may emit onPageFinished for the intercepted wallet URL after
    // a 302. It has no document and says nothing about the payment result.
    if (finished &&
        url == _preventedUrl &&
        uri != null &&
        ShopWebCheckout.isWallet(uri)) {
      return;
    }
    if (uri != null && widget.checkout.isReturn(uri)) {
      _finish();
    } else if (uri == null || !ShopWebCheckout.isCashier(uri)) {
      // A real document outside the allowlist must never stay visible.
      _fail('document');
    } else if (finished && _loading) {
      _timeout?.cancel();
      if (!_wallet) _handoff?.cancel();
      setState(() => _loading = false);
    }
  }

  void _resourceError(WebResourceError error) {
    if (!_active || error.isForMainFrame != true || _wallet) return;
    final code = error.errorCode;
    if (code == -999) return;
    // WebKit can report a policy interruption *after* the wallet opener
    // returns false. A rejected navigation did not invalidate the document.
    if (_preventedUrl != null &&
        (error.url == _preventedUrl || (error.url ?? '').isEmpty) &&
        (code == 102 || code == -1002 || code == -10)) {
      return;
    }
    _fail('resource', code: code);
  }

  NavigationDecision _navigate(NavigationRequest request) {
    if (!_active) return NavigationDecision.prevent;
    final uri = Uri.tryParse(request.url);
    if (uri != null && ShopWebCheckout.isCashier(uri)) {
      if (request.isMainFrame && !_wallet) _handoff?.cancel();
      return NavigationDecision.navigate;
    }
    if (!request.isMainFrame) return NavigationDecision.prevent;
    _preventedUrl = request.url;
    if (uri != null && widget.checkout.isReturn(uri)) {
      _finish();
    } else if (uri != null && ShopWebCheckout.isWallet(uri)) {
      unawaited(_openWallet(uri));
    } else if (!_wallet && _loading) {
      _waitForDocument('blocked');
    }
    // Block unsupported schemes, store links and blank probes without
    // disposing a working H5 cashier or launching a different app.
    return NavigationDecision.prevent;
  }

  void _waitForDocument(String reason) {
    if (!_active || !_loading || _wallet) return;
    _handoff?.cancel();
    _handoff = Timer(const Duration(seconds: 3), () {
      if (_loading) _fail(reason);
    });
  }

  Future<void> _openWallet(Uri uri) async {
    if (_wallet || !_active || ModalRoute.of(context)?.isCurrent != true) {
      return;
    }
    _wallet = true;
    _leftApp = false;
    _handoff?.cancel();
    final attempt = _handoff = Timer(const Duration(seconds: 6), () {
      if (!_active || _leftApp) return;
      _wallet = false;
      _waitForDocument('wallet');
    });
    try {
      if (await launchUrl(uri, mode: LaunchMode.externalApplication)) return;
    } catch (_) {
      // Keep the H5 cashier available if the wallet isn't installed.
    }
    if (!_active || !attempt.isActive || _leftApp) return;
    attempt.cancel();
    _wallet = false;
    _waitForDocument('wallet');
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!_active || !_wallet) return;
    if (state == AppLifecycleState.paused) {
      _leftApp = true;
      _handoff?.cancel();
    }
    if (state == AppLifecycleState.resumed && _leftApp) _finish();
  }

  void _finish() {
    if (!_active || ModalRoute.of(context)?.isCurrent != true) return;
    _closed = true;
    _cancelTimers();
    Navigator.of(context).pop(ShopWebCheckoutExit.returned);
  }

  void _fail(String reason, {int? code}) {
    if (!_active) return;
    _cancelTimers();
    // Never log gateway URLs, payment content or the native error description.
    debugPrint('[ShopCheckout] stage=$reason code=${code ?? 0}');
    setState(() {
      _failure = reason;
      _web = null;
    });
  }

  void _leaveFailure({bool retry = false}) {
    if (_closed || ModalRoute.of(context)?.isCurrent != true) return;
    _closed = true;
    Navigator.of(context).pop(retry ? ShopWebCheckoutExit.retry : null);
  }

  Widget _amount() => Text(
    '${context.l10n.amountDue} · ${widget.amountDue}',
    key: const Key('cashier-order-amount'),
    textAlign: TextAlign.center,
    style: Theme.of(context).textTheme.titleLarge,
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    key: const Key('global-shop-cashier'),
    appBar: AppBar(title: Text(uiCopy(context, "支付宝支付"))),
    body: SafeArea(
      child: _closed || widget.controller.shopSession != widget.owner
          ? const SizedBox.shrink()
          : _failure != null
          ? Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.receipt_long_outlined, size: 36),
                    const SizedBox(height: 12),
                    _amount(),
                    const SizedBox(height: 12),
                    Text(
                      _failure == 'wallet'
                          ? uiCopy(context, "未能打开支付宝，请确认已安装。订单已保留。")
                          : uiCopy(context, "收银台未打开，订单已保留"),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 16),
                    FilledButton(
                      key: const Key('global-cashier-retry'),
                      onPressed: () => _leaveFailure(retry: true),
                      child: Text(uiCopy(context, "重新打开收银台")),
                    ),
                    TextButton(
                      onPressed: _leaveFailure,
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
                if (_loading)
                  Positioned.fill(
                    child: ColoredBox(
                      color: Theme.of(context).scaffoldBackgroundColor,
                      child: Center(
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              _amount(),
                              const SizedBox(height: 16),
                              const LinearProgressIndicator(),
                              const SizedBox(height: 12),
                              Semantics(
                                liveRegion: true,
                                child: Text(uiCopy(context, "正在打开收银台…")),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
    ),
  );
}
