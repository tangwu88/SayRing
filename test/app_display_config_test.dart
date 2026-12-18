import 'support/home_actions.dart';
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:saydian_app/domain/health_report_models.dart';
import 'package:saydian_app/domain/models.dart';
import 'package:saydian_app/services/api_client.dart';
import 'package:saydian_app/services/app_controller.dart';
import 'package:saydian_app/services/local_health_store.dart';
import 'package:saydian_app/services/secure_vault.dart';
import 'package:saydian_app/services/wearable_bridge.dart';
import 'package:saydian_app/ui/app_theme.dart';
import 'package:saydian_app/ui/ai_content_gate.dart';
import 'package:saydian_app/ui/health_reports_page.dart';
import 'package:saydian_app/ui/pages.dart';

void main() {
  setUpAll(() => initializeDateFormatting('zh_Hans'));
  test('sleep AI flag is independent and absent flags fail closed', () async {
    for (final value in [true, false, null]) {
      final api = GlobalSaydianApiClient(
        MemorySessionVault(),
        client: MockClient(
          (_) async => _ok({
            'product': 'say-ring',
            'hideAi': true,
            'sleepAiEnabled': ?value,
          }),
        ),
      );
      expect(await api.getSayRingHideAi(), isTrue);
      expect(api.sleepAiEnabled, value == true);
    }
    final invalid = GlobalSaydianApiClient(
      MemorySessionVault(),
      client: MockClient(
        (_) async => _ok({
          'product': 'say-ring',
          'hideAi': true,
          'sleepAiEnabled': 'true',
        }),
      ),
    );
    await expectLater(invalid.getSayRingHideAi(), throwsA(isA<ApiException>()));
    expect(invalid.sleepAiEnabled, isFalse);
  });
  test('display request is public, product-bound and isolated', () async {
    for (final hidden in [true, false]) {
      final api = GlobalSaydianApiClient(
        MemorySessionVault(),
        client: MockClient((request) async {
          expect(request.method, 'GET');
          expect(request.url.scheme, 'https');
          expect(request.url.host, 'app.saydian.cn');
          expect(
            request.url.path,
            '/global/api/saydian-app/v2/support/app-display',
          );
          expect(request.url.queryParameters, {'product': 'say-ring'});
          expect(request.headers.containsKey('Authorization'), isFalse);
          return _ok({'product': 'say-ring', 'hideAi': hidden});
        }),
      );
      expect(await api.getSayRingHideAi(), hidden);
    }
  });

  test(
    'display response rejects wrong product and non-boolean flags',
    () async {
      for (final data in [
        {'product': 'watch', 'hideAi': false},
        {'product': 'say-ring', 'hideAi': 'false'},
        {'product': 'say-ring'},
      ]) {
        final api = GlobalSaydianApiClient(
          MemorySessionVault(),
          client: MockClient((_) async => _ok(data)),
        );
        await expectLater(api.getSayRingHideAi(), throwsA(isA<ApiException>()));
      }
    },
  );

  test(
    'first load stays hidden; accepted setting survives failed refresh and restart',
    () async {
      final vault = MemorySessionVault();
      final api = _DisplayApi()..fail = true;
      final controller = _controller(api, vault: vault);
      addTearDown(controller.dispose);
      expect(controller.hideAiContent, isTrue);
      await controller.refreshAppDisplayConfig();
      expect(controller.hideAiContent, isTrue);
      api
        ..fail = false
        ..hidden = false;
      await controller.refreshAppDisplayConfig();
      expect(controller.hideAiContent, isFalse);
      expect(vault.sayRingHideAi, isFalse);
      api.fail = true;
      await controller.refreshAppDisplayConfig();
      expect(controller.hideAiContent, isFalse);
      final restarted = _controller(api, vault: vault);
      addTearDown(restarted.dispose);
      await restarted.refreshAppDisplayConfig();
      expect(restarted.hideAiContent, isFalse);
      api
        ..fail = false
        ..hidden = true;
      await restarted.refreshAppDisplayConfig();
      expect(restarted.hideAiContent, isTrue);
      expect(vault.sayRingHideAi, isTrue);
    },
  );

  test(
    'resume refreshes display setting without requiring a session',
    () async {
      final api = _DisplayApi()..hidden = false;
      final controller = _controller(api);
      addTearDown(controller.dispose);
      await controller.refreshAppDisplayConfig();
      api.hidden = true;
      await controller.handleAppResumed();
      await controller.refreshAppDisplayConfig();
      expect(controller.hideAiContent, isTrue);
    },
  );

  test(
    'release ceiling blocks stale and server-enabled general AI without blocking sleep AI',
    () async {
      final vault = MemorySessionVault()..sayRingHideAi = false;
      final api = _SleepDisplayApi()
        ..hidden = false
        ..fail = true;
      final controller = _controller(
        api,
        vault: vault,
        generalAiEnabled: false,
      );
      addTearDown(controller.dispose);
      await controller.refreshAppDisplayConfig();
      expect(controller.hideAiContent, isTrue);

      api.fail = false;
      await controller.refreshAppDisplayConfig();
      expect(controller.hideAiContent, isTrue);
      expect(vault.sayRingHideAi, isFalse);
      controller.session = Session(
        accessToken: 'test',
        refreshToken: 'test',
        expiresAt: DateTime.utc(2099),
        memberId: 'test',
        displayName: 'Test',
        accountKey: 'test',
      );
      expect(controller.sleepAiEnabled, isTrue);
      await controller.refreshAiMessages(app: 1);
      expect(await controller.sendAiMessage(app: 1, message: 'test'), isFalse);
      await expectLater(
        controller.loadHealthReportDashboard(),
        throwsA(isA<FeatureNotConfiguredException>()),
      );
      expect(api.aiRequests, 0);
    },
  );

  test('iOS production keeps general AI closed', () {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final controller = AppController.production();
    addTearDown(controller.dispose);
    expect(controller.generalAiEnabled, isFalse);
    expect(controller.hideAiContent, isTrue);
  });

  test('Android production retains existing AI eligibility', () {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final controller = AppController.production();
    addTearDown(controller.dispose);
    expect(controller.isWellnessOnly, isFalse);
    expect(controller.generalAiEnabled, isTrue);
  });

  test(
    'hidden AI blocks chat, reports, consent and new purchases before API calls',
    () async {
      final api = _DisplayApi();
      final controller = _controller(api);
      addTearDown(controller.dispose);
      await controller.refreshAiMessages(app: 1);
      expect(await controller.sendAiMessage(app: 1, message: 'test'), isFalse);
      for (final action in <Future<Object?> Function()>[
        controller.loadHealthReportDashboard,
        controller.createHealthReport,
        () => controller.retryHealthReport('report'),
        () => controller.loadFullHealthReport('report'),
        () => controller.exportHealthReport('report'),
        () => controller.setHealthAnalysisConsent(true, version: 'test'),
        () => controller.startHealthPurchase(
          offer: HealthReportOffer.fromMap({'id': 'test'}),
          report: HealthReportSummary.fromMap({
            'id': 'test',
            'status': 'awaiting_payment',
          }),
        ),
        controller.restoreAppleHealthPurchases,
      ]) {
        await expectLater(
          action(),
          throwsA(isA<FeatureNotConfiguredException>()),
        );
      }
      expect(api.aiRequests, 0);
    },
  );

  test(
    'late chat reply does not reappear after hiding and re-enabling',
    () async {
      final api = _DisplayApi()..hidden = false;
      final controller = _controller(api);
      addTearDown(controller.dispose);
      await controller.refreshAppDisplayConfig();
      controller.session = Session(
        accessToken: 'test',
        refreshToken: 'test',
        expiresAt: DateTime.utc(2099),
        memberId: 'test',
        displayName: 'Test',
        accountKey: 'test',
      );
      api.reply = Completer<Map<String, Object?>>();
      final send = controller.sendAiMessage(app: 1, message: 'hello');
      api.hidden = true;
      await controller.refreshAppDisplayConfig();
      expect(controller.aiMessages, isEmpty);
      api.hidden = false;
      await controller.refreshAppDisplayConfig();
      api.reply!.complete({'message': 'late reply'});
      expect(await send, isFalse);
      expect(controller.aiMessages, isEmpty);
      expect(controller.isBusy, isFalse);
    },
  );

  testWidgets(
    'failed chat keeps provider diagnostics internal and offers a retry',
    (tester) async {
      final api = _DisplayApi()..hidden = false;
      final controller = _controller(api);
      addTearDown(controller.dispose);
      await controller.refreshAppDisplayConfig();
      controller.session = Session(
        accessToken: 'test',
        refreshToken: 'test',
        expiresAt: DateTime.utc(2099),
        memberId: 'test',
        displayName: 'Test',
        accountKey: 'test',
      );
      api.reply = Completer<Map<String, Object?>>();
      await tester.pumpWidget(
        MaterialApp(home: AiChatPage(controller: controller, app: 1)),
      );
      await tester.pumpAndSettle();
      final sending = controller.sendAiMessage(
        app: 1,
        message: 'Synthetic question',
      );
      api.reply!.completeError(
        const AiProviderApiException(
          'PRIVATE_SENTINEL',
          statusCode: 503,
          code: 'AI_PROVIDER_REJECTED',
          upstreamStatus: 400,
          providerCode: '1211',
        ),
      );
      expect(await sending, isFalse);
      expect(controller.aiMessages.single['send_failed'], isTrue);
      expect(controller.aiMessages.single['send_error'], '问答暂不可用，请稍后重试');
      expect(controller.errorMessage, isNull);
      await tester.pumpAndSettle();
      expect(find.text('问答暂不可用，请稍后重试'), findsOneWidget);
      expect(find.textContaining('服务代码'), findsNothing);
      expect(find.textContaining('检查网络'), findsNothing);
      expect(find.textContaining('PRIVATE_SENTINEL'), findsNothing);
    },
  );

  testWidgets('home hides AI while health, sport and encyclopedia remain', (
    tester,
  ) async {
    final api = _DisplayApi()..hidden = false;
    final controller = _controller(api);
    addTearDown(controller.dispose);
    await controller.refreshAppDisplayConfig();
    await tester.pumpWidget(
      MaterialApp(
        theme: buildSaydianTheme(),
        home: Scaffold(body: DashboardPage(controller: controller)),
      ),
    );
    expect(find.byKey(const Key('dashboard-ai-assistant')), findsNothing);
    await expandHomeActions(tester);
    expect(find.byKey(const Key('dashboard-ai-assistant')), findsOneWidget);
    api.hidden = true;
    await controller.refreshAppDisplayConfig();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('dashboard-ai-assistant')), findsNothing);
    expect(find.text('运动'), findsOneWidget);
    expect(find.text('健康百科'), findsOneWidget);
    expect(find.byKey(const Key('dashboard-functions')), findsOneWidget);
  });

  testWidgets(
    'profile excludes chat and AI health archive but keeps normal services',
    (tester) async {
      final api = _DisplayApi()..hidden = true;
      final controller = _controller(api);
      addTearDown(controller.dispose);
      await controller.refreshAppDisplayConfig();
      await tester.pumpWidget(
        MaterialApp(
          theme: buildSaydianTheme(),
          home: Scaffold(body: SettingsPage(controller: controller)),
        ),
      );
      await tester.drag(
        find.byKey(const Key('my-page')),
        const Offset(0, -600),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('my-ai-question')), findsNothing);
      expect(find.text('健康档案'), findsNothing);
      expect(find.text('联系客服'), findsOneWidget);
      expect(find.text('单位设置'), findsOneWidget);
      api.hidden = false;
      await controller.refreshAppDisplayConfig();
      await tester.pumpAndSettle();
      expect(find.text('健康档案'), findsOneWidget);
      expect(find.byKey(const Key('my-ai-question')), findsOneWidget);
    },
  );

  testWidgets('already open chat and its dialog close when hiding is enabled', (
    tester,
  ) async {
    final api = _DisplayApi()..hidden = false;
    final controller = _controller(api);
    addTearDown(controller.dispose);
    await controller.refreshAppDisplayConfig();
    final navigator = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navigator,
        home: const Scaffold(body: Text('home')),
      ),
    );
    unawaited(
      navigator.currentState!.push(
        MaterialPageRoute<void>(
          builder: (_) => AiChatPage(controller: controller, app: 1),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('健康问答'), findsOneWidget);
    unawaited(
      showDialog<void>(
        context: tester.element(find.byType(AiChatPage)),
        builder: (_) => const AlertDialog(title: Text('dialog')),
      ),
    );
    await tester.pumpAndSettle();
    api.hidden = true;
    await controller.refreshAppDisplayConfig();
    await tester.pumpAndSettle();
    expect(find.byType(AiChatPage), findsNothing);
    expect(find.text('dialog'), findsNothing);
    expect(find.text('home'), findsOneWidget);
  });

  testWidgets(
    'nested AI routes close without removing the preceding normal page',
    (tester) async {
      final api = _DisplayApi()..hidden = false;
      final controller = _controller(api);
      addTearDown(controller.dispose);
      await controller.refreshAppDisplayConfig();
      final navigator = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: navigator,
          home: const Scaffold(body: Text('home')),
        ),
      );
      unawaited(
        navigator.currentState!.push(
          MaterialPageRoute<void>(
            builder: (_) => const Scaffold(body: Text('normal page')),
          ),
        ),
      );
      await tester.pumpAndSettle();
      for (final label in ['first AI page', 'second AI page']) {
        unawaited(
          navigator.currentState!.push(
            MaterialPageRoute<void>(
              builder: (_) => AiContentGate(
                controller: controller,
                builder: (_) => Scaffold(body: Text(label)),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
      }
      api.hidden = true;
      await controller.refreshAppDisplayConfig();
      await tester.pumpAndSettle();
      expect(find.byType(AiContentGate), findsNothing);
      expect(find.text('normal page'), findsOneWidget);
      expect(navigator.currentState!.canPop(), isTrue);
    },
  );

  testWidgets('direct AI and report routes stay empty while hidden', (
    tester,
  ) async {
    final api = _DisplayApi();
    final controller = _controller(api);
    addTearDown(controller.dispose);
    for (final page in <Widget>[
      AiPage(controller: controller),
      AiChatPage(controller: controller, app: 2),
      HealthProfilePage(controller: controller),
      HealthReportDetailPage(
        controller: controller,
        report: HealthReportSummary.fromMap({'id': 'test'}),
      ),
    ]) {
      await tester.pumpWidget(MaterialApp(home: page));
      await tester.pumpAndSettle();
      expect(find.text('此功能暂未开放'), findsOneWidget);
      expect(find.byKey(const Key('health-report-pay')), findsNothing);
      expect(find.byKey(const Key('health-report-share')), findsNothing);
    }
    expect(api.aiRequests, 0);
  });
}

http.Response _ok(Map<String, Object?> data) =>
    http.Response(jsonEncode({'code': 200, 'data': data}), 200);

AppController _controller(
  _DisplayApi api, {
  MemorySessionVault? vault,
  bool generalAiEnabled = true,
}) => AppController(
  vault ?? MemorySessionVault(),
  api,
  MemoryHealthStore(),
  _Wearable(),
  generalAiEnabled: generalAiEnabled,
);

class _DisplayApi implements SaydianApi, SayRingAppDisplayApi {
  bool hidden = true;
  bool fail = false;
  int aiRequests = 0;
  Completer<Map<String, Object?>>? reply;

  @override
  Future<bool> getSayRingHideAi() async {
    if (fail) throw const ApiException('test offline');
    return hidden;
  }

  @override
  Future<List<Map<String, Object?>>> getAiMessages({
    required int app,
    int page = 1,
  }) async {
    aiRequests++;
    return [];
  }

  @override
  Future<Map<String, Object?>> sendAiMessage({
    required int app,
    required String message,
    String? sessionId,
  }) {
    aiRequests++;
    return reply!.future;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Wearable implements WearableBridge {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _SleepDisplayApi extends _DisplayApi implements SayRingSleepReportApi {
  @override
  bool get sleepAiEnabled => true;
}
