import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saydian_app/domain/health_report_models.dart';
import 'package:saydian_app/domain/global_account.dart';
import 'package:saydian_app/domain/models.dart';
import 'package:saydian_app/domain/feature_models.dart';
import 'package:saydian_app/domain/reading_reminder.dart';
import 'package:saydian_app/l10n/generated/app_localizations.dart';
import 'package:saydian_app/l10n/global_locale_controller.dart';
import 'package:saydian_app/services/app_controller.dart';
import 'package:saydian_app/services/api_client.dart';
import 'package:saydian_app/services/health_reminder_notifications.dart';
import 'package:saydian_app/ui/health_reports_page.dart';
import 'package:saydian_app/ui/pages.dart';
import 'package:saydian_app/ui/prototype_pages.dart';
import 'package:saydian_app/ui/global_auth_page.dart';

const _categoryId = '736c4aad-0fe2-4602-98c5-9e1973fc08ec';
const _articleId = '1b31a3cb-77ee-4cc6-ad93-0a640e496817';

class _GlobalPageController extends Fake implements AppController {
  _GlobalPageController({this.reminderMetricsAvailable = false});
  @override
  OnlineSupportApi? get onlineSupportApi => null;
  final bool reminderMetricsAvailable;
  @override
  DeviceCapabilities? get capabilities => reminderMetricsAvailable
      ? const DeviceCapabilities(
          metrics: {HealthMetric.heartRate, HealthMetric.bloodOxygen},
          manualMetrics: {HealthMetric.heartRate, HealthMetric.bloodOxygen},
        )
      : null;
  @override
  bool canMeasureHealthMetric(HealthMetric metric) =>
      reminderMetricsAvailable &&
      capabilities!.supportsManualMeasurement(metric);
  @override
  FeatureAvailability availabilityFor(DeviceFeature feature) =>
      FeatureAvailability(
        connectedDevice == null
            ? FeatureAvailabilityStatus.needsDevice
            : FeatureAvailabilityStatus.unsupportedDevice,
      );
  @override
  ReadingReminderSettings get readingReminderSettings =>
      const ReadingReminderSettings();
  @override
  bool get readingReminderSettingsSaving => false;
  @override
  bool get healthReminderRingVibrationAvailable => false;
  @override
  bool get ringReminderVibrationBusy => false;
  @override
  String get homeHealthCardOwner => 'test-owner';
  @override
  String get ringExperienceOwner => 'test-owner:1';
  @override
  bool get healthLibraryVisible => !isWellnessOnly;
  @override
  bool get isWellnessOnly => false;
  @override
  bool get healthAlertsAvailable => true;
  @override
  bool isMetricAvailableInRelease(HealthMetric metric) => true;
  @override
  bool get automaticHealthRemindersAvailable => false;
  @override
  bool get canSaveHealthReminder => false;
  @override
  List<HealthWarningAlert> get healthReminderEvents => const [];
  @override
  Map<HealthMetric, HealthRecord> get latestByMetric => const {};
  @override
  DeviceInfo? get connectedDevice => reminderMetricsAvailable
      ? const DeviceInfo(id: 'synthetic:reminder-ring', name: 'Test ring')
      : null;
  @override
  ReminderNotificationPermission get healthReminderNotificationPermission =>
      ReminderNotificationPermission.unavailable;
  @override
  Future<void> refreshHealthReminderPermissions({bool request = false}) async {}
  @override
  bool canOpenHealthReminderEvent(String? id) => false;
  bool reviewed = false;
  bool staleNotice = false;
  bool granted = false;
  String? selectedCategory;
  String? requestedArticle;
  String? grantedVersion;
  int grantCalls = 0;
  int createCalls = 0;
  int legacyCalls = 0;

  @override
  bool get isGlobalEdition => true;

  // These tests exercise legal-document consent with the AI feature available.
  @override
  bool get hideAiContent => false;

  @override
  bool get healthReportPurchasesAvailable => true;

  @override
  Future<GlobalAuthCapabilities> globalAuthCapabilities() async =>
      const GlobalAuthCapabilities(
        email: false,
        sms: false,
        smsCountries: {},
        supportedLocales: ['en'],
      );

  @override
  HealthWarningSettings get healthWarningSettings =>
      const HealthWarningSettings();

  @override
  List<Map<String, Object?>> get notifications => const [];

  @override
  String get notificationStatus => '已加载';

  @override
  List<HealthWarningAlert> get healthWarningAlerts => const [];

  @override
  void addListener(VoidCallback listener) {}

  @override
  void removeListener(VoidCallback listener) {}

  @override
  Future<void> refreshNotificationHistory({bool allPages = false}) async {}

  @override
  Future<void> markAllHealthWarningsRead() async {}

  @override
  Future<List<Map<String, Object?>>> loadGlobalArticleCategories() async => [
    {'id': _categoryId, 'title': 'Daily wellbeing'},
  ];

  @override
  Future<List<Map<String, Object?>>> loadGlobalArticles({
    String? categoryId,
    int page = 1,
  }) async {
    selectedCategory = categoryId;
    return [
      {'id': _articleId, 'title': 'Sleep and daily routines'},
    ];
  }

  @override
  Future<Map<String, Object?>> loadGlobalArticle(String id) async {
    requestedArticle = id;
    return {
      'id': id,
      'title': 'Sleep and daily routines',
      'contentHtml': '<p>Reviewed English article body.</p>',
    };
  }

  @override
  Future<Map<String, Object?>> loadArticle(int id) async {
    legacyCalls++;
    throw StateError('Domestic article APIs are forbidden in this test.');
  }

  @override
  Future<HealthReportDashboard>
  loadHealthReportDashboard() async => HealthReportDashboard(
    profile: HealthProfileSummary.fromMap({
      'memberId': 'global-member',
      'analysisConsent': {
        'granted': granted,
        'version': grantedVersion,
        'availableVersion': reviewed ? 'reviewed-en-v2' : null,
        'document': reviewed
            ? {
                'path':
                    '/api/saydian-app/v2/content/legal/health_ai_analysis?version=reviewed-en-v2&locale=en',
                'locale': 'en',
                'version': 'reviewed-en-v2',
              }
            : null,
      },
    }),
    eligibility: HealthReportEligibility.fromMap({
      'eligible': true,
      'consentRequired': !granted,
      'availableCredits': 1,
      'minimumDistinctDays': 3,
    }),
    entitlements: HealthReportEntitlements.fromMap({
      'availableReportCredits': 1,
    }),
    offers: const [],
    reports: [
      HealthReportSummary.fromMap({
        'id': 'existing-report',
        'status': 'ready',
        'freePreview': {
          'title': 'Existing English report',
          'summary': 'Saved report remains available.',
        },
      }),
    ],
  );

  @override
  Future<Map<String, Object?>> globalLegalDocument(String path) async => {
    'documentType': 'health_ai_analysis',
    'locale': 'en',
    'version': staleNotice ? 'outdated-v1' : 'reviewed-en-v2',
    'reviewed': true,
    'contentHtml':
        '<p>Reviewed notice. Qwen receives relevant health summaries.</p>',
  };

  @override
  Future<void> setHealthAnalysisConsent(bool value, {String? version}) async {
    grantCalls++;
    granted = value;
    grantedVersion = version;
  }

  @override
  Future<HealthReportSummary> createHealthReport() async {
    createCalls++;
    return HealthReportSummary.fromMap({
      'id': 'new-report',
      'status': 'queued',
    });
  }

  @override
  String healthReportErrorMessage(Object error) =>
      'Unable to load health reports.';
}

class _PagedArticleController extends _GlobalPageController {
  bool failCategories = false;
  bool failNext = false;
  final requestedPages = <int>[];
  @override
  Future<List<Map<String, Object?>>> loadGlobalArticleCategories() async {
    if (failCategories) throw StateError('synthetic categories failure');
    return super.loadGlobalArticleCategories();
  }

  @override
  Future<List<Map<String, Object?>>> loadGlobalArticles({
    String? categoryId,
    int page = 1,
  }) async {
    requestedPages.add(page);
    if (page == 2 && failNext) throw StateError('synthetic next-page failure');
    return page == 1
        ? List.generate(30, (i) => {'id': 'article-$i', 'title': 'Article $i'})
        : [
            {'id': 'article-29', 'title': 'Article 29'},
            {'id': 'article-30', 'title': 'Article 30'},
          ];
  }
}

class _SupportPageController extends _GlobalPageController {
  @override
  Future<Map<String, Object?>> loadGlobalSupportConfig() async => {
    'configured': true,
    'phone': '4001234567',
    'officialAccount': '赛电国际客服',
    'serviceHours': '工作日 09:00-18:00',
  };
}

Future<void> _pump(
  WidgetTester tester,
  Widget page, {
  Locale locale = const Locale('en'),
  Size viewport = const Size(390, 844),
}) async {
  await tester.binding.setSurfaceSize(viewport);
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    MaterialApp(
      locale: locale,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      home: page,
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  final published = DateTime.utc(2026, 10, 2, 23, 30);
  final local = published.toLocal();
  final expectedDate =
      '${local.year}-${local.month.toString().padLeft(2, '0')}-'
      '${local.day.toString().padLeft(2, '0')}';
  final dates = <String, Object>{
    'ISO UTC': '2026-10-02T23:30:00.000Z',
    'ISO offset': '2026-10-03T07:30:00+08:00',
    'DateTime': published,
    'epoch seconds': published.millisecondsSinceEpoch ~/ 1000,
    'epoch milliseconds': published.millisecondsSinceEpoch,
    'seconds string': '${published.millisecondsSinceEpoch ~/ 1000}',
    'milliseconds string': '${published.millisecondsSinceEpoch}',
  };
  for (final entry in dates.entries) {
    testWidgets('article ${entry.key} displays a local calendar date', (
      tester,
    ) async {
      final article = <String, Object?>{
        'title': '睡眠监测的原理',
        'publishedAt': entry.value,
      };
      var opened = false;
      await _pump(
        tester,
        Scaffold(
          body: ArticleTile(article: article, onTap: () => opened = true),
        ),
        locale: const Locale('zh', 'Hans'),
        viewport: const Size(320, 844),
      );
      expect(find.text(expectedDate), findsOneWidget);
      expect(
        tester.widget<ListTile>(find.byType(ListTile)).subtitle,
        isNotNull,
      );
      await tester.tap(find.text('睡眠监测的原理'));
      expect(opened, isTrue);
      expect(article['publishedAt'], entry.value);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('article missing or invalid dates are not displayed', (
    tester,
  ) async {
    for (final date in <Object?>[
      null,
      '',
      'not-a-date',
      'null',
      0,
      -1,
      double.nan,
      double.infinity,
      8640000000000001,
      true,
    ]) {
      await _pump(
        tester,
        Scaffold(
          body: ArticleTile(
            article: {'title': 'Article', 'publishedAt': date},
            onTap: () {},
          ),
        ),
      );
      expect(tester.widget<ListTile>(find.byType(ListTile)).subtitle, isNull);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('article date aliases keep publication precedence', (
    tester,
  ) async {
    for (final field in ['publishedAt', 'createdAt', 'created_at']) {
      final article = <String, Object?>{
        'title': 'Article',
        'created_at': '2020-01-01T00:00:00Z',
        field: published.toIso8601String(),
      };
      await _pump(
        tester,
        Scaffold(
          body: ArticleTile(article: article, onTap: () {}),
        ),
      );
      expect(find.text(expectedDate), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('category failure does not hide successful articles', (
    tester,
  ) async {
    final controller = _PagedArticleController()..failCategories = true;
    await _pump(tester, GlobalArticleLibraryPage(controller: controller));
    expect(
      find.byKey(const ValueKey('global-article-article-0')),
      findsOneWidget,
    );
    expect(find.text('Article 0'), findsOneWidget);
    expect(controller.legacyCalls, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'pagination retries without dropping prior pages and deduplicates IDs',
    (tester) async {
      final controller = _PagedArticleController()..failNext = true;
      await _pump(tester, GlobalArticleLibraryPage(controller: controller));
      final more = find.byKey(const Key('global-article-load-more'));
      await tester.scrollUntilVisible(more, 450);
      await tester.tap(more);
      await tester.pumpAndSettle();
      expect(find.text('Could not load. Retry.'), findsOneWidget);
      controller.failNext = false;
      await tester.tap(more);
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('global-article-article-30')),
        300,
      );
      expect(controller.requestedPages, [1, 2, 2]);
      expect(
        find.byKey(const ValueKey('global-article-article-29')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('global-article-article-30')),
        findsOneWidget,
      );
      expect(more, findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'international support does not advertise domestic phone or WeChat',
    (tester) async {
      await _pump(tester, const CustomerServicePage(isGlobalEdition: true));
      expect(find.byKey(const Key('global-customer-service')), findsOneWidget);
      expect(find.text('4006386738'), findsNothing);
      expect(find.text('赛电'), findsNothing);
      expect(find.byIcon(Icons.wechat_rounded), findsNothing);
      expect(
        find.text(
          'Other contact details are not configured. WeChat service above remains available.',
        ),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Chinese support offers available contacts only', (tester) async {
    await _pump(
      tester,
      const CustomerServicePage(isGlobalEdition: true),
      locale: const Locale('zh'),
    );
    expect(find.textContaining('暂未配置'), findsNothing);
    expect(
      find.byKey(const Key('say-ring-open-wechat-service')),
      findsOneWidget,
    );
    expect(find.text('4006386738'), findsNothing);
  });

  testWidgets(
    'configured international support matches the reference contact card',
    (tester) async {
      await _pump(
        tester,
        CustomerServicePage(
          isGlobalEdition: true,
          controller: _SupportPageController(),
        ),
        locale: const Locale('zh'),
      );
      expect(find.text('联系电话'), findsOneWidget);
      expect(find.text('4001234567'), findsOneWidget);
      expect(find.text('拨打电话'), findsOneWidget);
      expect(find.text('公众号'), findsOneWidget);
      expect(find.text('赛电国际客服'), findsOneWidget);
      expect(find.text('添加客服'), findsOneWidget);
      expect(find.text('工作日 09:00-18:00'), findsOneWidget);
      expect(find.text('4006386738'), findsNothing);
      expect(find.text('赛电'), findsNothing);
    },
  );

  testWidgets(
    'international security reset opens the global email and phone flow',
    (tester) async {
      final controller = _GlobalPageController();
      await _pump(tester, SecurityCenterPage(controller: controller));
      await tester.tap(find.byKey(const Key('security-reset-password')));
      await tester.pumpAndSettle();
      expect(find.byType(GlobalAuthPage), findsOneWidget);
      expect(
        tester
            .widget<GlobalAuthPage>(find.byType(GlobalAuthPage))
            .resetPassword,
        isTrue,
      );
      expect(find.byType(PasswordRecoveryPage), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  for (final locale in GlobalLocaleController.supportedLocales) {
    for (final scale in [1.0, 2.0]) {
      testWidgets(
        'health alert safety and controls fit ${locale.toLanguageTag()} at 375px and scale $scale',
        (tester) async {
          tester.platformDispatcher.textScaleFactorTestValue = scale;
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          final controller = _GlobalPageController(
            reminderMetricsAvailable: true,
          );
          await _pump(
            tester,
            HealthWarningPage(controller: controller),
            locale: locale,
            viewport: const Size(375, 812),
          );
          final labels = AppLocalizations.of(
            tester.element(find.byType(HealthWarningPage)),
          )!;
          expect(find.text(labels.healthAlerts), findsOneWidget);
          expect(
            find.byKey(const Key('health-reminder-urgent-help')).hitTestable(),
            findsOneWidget,
          );
          expect(
            find.byKey(const Key('warning-heart-rate-threshold')),
            findsNothing,
          );
          await tester.scrollUntilVisible(
            find.byKey(const Key('reading-reminder-high_heart_rate-enabled')),
            140,
            scrollable: find.byType(Scrollable).first,
          );
          expect(
            find.byKey(const Key('reading-reminder-high_heart_rate-enabled')),
            findsOneWidget,
          );
          expect(tester.takeException(), isNull);
        },
      );
    }
  }

  testWidgets(
    'international encyclopedia preserves UUID category and article IDs',
    (tester) async {
      final controller = _GlobalPageController();
      await _pump(tester, ArticleCategoryPage(controller: controller));
      expect(find.byKey(const Key('global-article-library')), findsOneWidget);
      await tester.tap(
        find.byKey(const ValueKey('global-article-category-$_categoryId')),
      );
      await tester.pumpAndSettle();
      expect(controller.selectedCategory, _categoryId);
      await tester.tap(
        find.byKey(const ValueKey('global-article-$_articleId')),
      );
      await tester.pumpAndSettle();
      expect(controller.requestedArticle, _articleId);
      expect(controller.legacyCalls, 0);
      expect(find.text('Reviewed English article body.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'no reviewed analysis document disables new analysis but keeps report history',
    (tester) async {
      final controller = _GlobalPageController();
      await _pump(tester, HealthProfilePage(controller: controller));
      await tester.scrollUntilVisible(
        find.byKey(const Key('health-report-generate')),
        240,
      );
      expect(
        tester
            .widget<FilledButton>(
              find.byKey(const Key('health-report-generate')),
            )
            .onPressed,
        isNull,
      );
      expect(
        find.byKey(const Key('health-analysis-consent-grant')),
        findsNothing,
      );
      await tester.scrollUntilVisible(
        find.text('Existing English report'),
        200,
      );
      expect(find.text('Existing English report'), findsOneWidget);
      expect(controller.grantCalls, 0);
      expect(controller.createCalls, 0);
    },
  );

  testWidgets(
    'a current grant generates a report without another consent prompt',
    (tester) async {
      final controller = _GlobalPageController()
        ..reviewed = true
        ..granted = true
        ..grantedVersion = 'reviewed-en-v2';
      await _pump(tester, HealthProfilePage(controller: controller));
      final generate = find.byKey(const Key('health-report-generate'));
      await tester.scrollUntilVisible(generate, 240);
      await tester.tap(generate);
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(controller.grantCalls, 0);
      expect(controller.grantedVersion, 'reviewed-en-v2');
      expect(controller.createCalls, 1);
    },
  );

  testWidgets(
    'existing accounts cannot grant or generate from an outdated notice',
    (tester) async {
      final controller = _GlobalPageController()
        ..reviewed = true
        ..staleNotice = true
        ..granted = true
        ..grantedVersion = 'outdated-v1';
      await _pump(tester, HealthProfilePage(controller: controller));
      final generate = find.byKey(const Key('health-report-generate'));
      await tester.scrollUntilVisible(generate, 240);
      expect(tester.widget<FilledButton>(generate).onPressed, isNull);
      expect(
        find.byKey(const Key('health-analysis-consent-grant')),
        findsNothing,
      );
      expect(controller.grantCalls, 0);
      expect(controller.createCalls, 0);
    },
  );

  testWidgets(
    'health AI first use grants the displayed version with the generate tap',
    (tester) async {
      final controller = _GlobalPageController()..reviewed = true;
      await _pump(tester, HealthProfilePage(controller: controller));
      final generate = find.byKey(const Key('health-report-generate'));
      await tester.scrollUntilVisible(
        generate,
        240,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Agree and generate report'), findsOneWidget);
      expect(
        find.textContaining(
          'Qwen receives relevant health summaries',
          findRichText: true,
        ),
        findsOneWidget,
      );
      expect(controller.grantCalls, 0);
      await tester.tap(generate);
      await tester.pumpAndSettle();
      expect(controller.grantCalls, 1);
      expect(controller.grantedVersion, 'reviewed-en-v2');
      expect(controller.createCalls, 1);
      expect(find.byType(AlertDialog), findsNothing);
    },
  );
}
