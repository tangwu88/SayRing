import 'package:flutter/material.dart';
import 'package:html/parser.dart' as html;

import '../services/app_controller.dart';

typedef PublishedHealthAiNotice = ({String version, String text});

Future<PublishedHealthAiNotice?> loadPublishedHealthAiNotice(
  AppController controller,
  Object? reference,
  Object? version,
) async {
  if (reference is! Map ||
      version is! String ||
      version.isEmpty ||
      reference['version'] != version ||
      reference['path'] is! String ||
      reference['locale'] is! String) {
    return null;
  }
  final path = reference['path'] as String;
  final uri = Uri.tryParse(path);
  if (uri == null ||
      uri.pathSegments.lastOrNull != 'health_ai_analysis' ||
      uri.queryParameters['version'] != version ||
      uri.queryParameters['locale'] != reference['locale']) {
    return null;
  }
  final document = await controller.globalLegalDocument(path);
  final content = document['contentHtml'];
  if (document['documentType'] != 'health_ai_analysis' ||
      document['version'] != version ||
      document['locale'] != reference['locale'] ||
      document['reviewed'] != true ||
      content is! String) {
    return null;
  }
  final parsed = html.parse(
    content.replaceAll(
      RegExp(r'</(?:p|div|li|h[1-6])>|<br\s*/?>', caseSensitive: false),
      '\n\n',
    ),
  );
  for (final node in parsed.querySelectorAll(
    'script,style,noscript,template',
  )) {
    node.remove();
  }
  final text = parsed.body?.text.trim() ?? '';
  return text.isEmpty ? null : (version: version, text: text);
}

bool _chinese(BuildContext context) =>
    Localizations.localeOf(context).languageCode == 'zh';

String healthAiUseTitle(BuildContext context) =>
    _chinese(context) ? '健康 AI 数据使用说明' : 'How health AI uses your data';

String healthAiRegistrationText(BuildContext context) => _chinese(context)
    ? '你主动生成健康 AI 分析时，相关健康摘要会交给分析说明中列明的 AI 服务。已有有效授权可直接生成，可在报告选项中撤回。'
    : 'When you request health AI analysis, relevant health summaries are sent to the AI service identified in the analysis notice. Existing permission is reused and can be withdrawn in report options.';

class HealthAiNoticeDetails extends StatelessWidget {
  const HealthAiNoticeDetails({
    required this.notice,
    this.initiallyExpanded = false,
    super.key,
  });

  final PublishedHealthAiNotice notice;
  final bool initiallyExpanded;

  @override
  Widget build(BuildContext context) => ExpansionTile(
    title: Text(healthAiUseTitle(context)),
    initiallyExpanded: initiallyExpanded,
    tilePadding: EdgeInsets.zero,
    expandedCrossAxisAlignment: CrossAxisAlignment.start,
    children: [
      SelectableText(notice.text, style: Theme.of(context).textTheme.bodySmall),
    ],
  );
}
