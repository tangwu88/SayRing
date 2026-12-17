import 'package:flutter/semantics.dart' show CustomSemanticsAction;
import 'package:flutter/foundation.dart' show listEquals;
import 'package:saydian_app/l10n/global_locale_controller.dart';
import 'package:flutter/material.dart';

import '../domain/home_health_cards.dart';
import '../domain/models.dart';
import '../l10n/ui_labels.dart';
import '../services/app_controller.dart';
import 'app_theme.dart';

void openHomeCardEditor(BuildContext context, AppController controller) {
  if (controller.homeHealthCardsLoading) return;
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      settings: const RouteSettings(name: 'home-health-card-editor'),
      builder: (_) => HomeHealthCardsPage(controller: controller),
    ),
  );
}

class HomeHealthCardsPage extends StatefulWidget {
  const HomeHealthCardsPage({required this.controller, super.key});
  final AppController controller;

  @override
  State<HomeHealthCardsPage> createState() => _HomeHealthCardsPageState();
}

class _HomeHealthCardsPageState extends State<HomeHealthCardsPage> {
  late HomeHealthCardLayout _draft;
  late String _owner;
  late String _session;
  bool get _changed => _session != widget.controller.ringExperienceOwner;
  bool get _blocked =>
      _saving || _changed || widget.controller.homeHealthCardsLoading;

  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _draft = widget.controller.homeHealthCardLayout;
    _owner = widget.controller.homeHealthCardOwner;
    _session = widget.controller.ringExperienceOwner;
  }

  Future<void> _save() async {
    if (_blocked) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final saved = await widget.controller.saveHomeHealthCards(
      _draft,
      expectedOwner: _owner,
    );
    if (!mounted) return;
    if (saved && !_changed) {
      Navigator.of(context).pop();
    } else {
      setState(() {
        _saving = false;
        _error = uiCopy(context, "设置未保存，请重试");
      });
    }
  }

  void _move(List<HealthMetric> shown, int from, int to) {
    if (_blocked ||
        from < 0 ||
        to < 0 ||
        from >= shown.length ||
        to >= shown.length) {
      return;
    }
    final available = _draft.visible
        .where(widget.controller.shouldShowHealthMetric)
        .toList();
    if (!listEquals(available, shown)) return;
    available.insert(to, available.removeAt(from));
    setState(() => _draft = _draft.reorderVisible(available));
  }

  Widget _tile(HealthMetric metric, List<HealthMetric> shown) {
    final index = shown.indexOf(metric);
    final visible = index >= 0;
    final label = context.l10n.metricName(metric);
    return Material(
      key: ValueKey('edit-home-card-${metric.wireName}'),
      color: Colors.white,
      borderRadius: BorderRadius.circular(14),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
            child: Row(
              children: [
                IconButton(
                  key: ValueKey(
                    '${visible ? 'hide' : 'show'}-home-card-${metric.wireName}',
                  ),
                  tooltip: '${uiCopy(context, visible ? "隐藏" : "显示")} $label',
                  onPressed: _blocked
                      ? null
                      : () => setState(() {
                          _draft = _draft.setVisible(metric, !visible);
                        }),
                  icon: Icon(
                    visible
                        ? Icons.remove_circle_outline_rounded
                        : Icons.add_circle_rounded,
                  ),
                  color: visible ? SaydianColors.muted : SaydianColors.techBlue,
                ),
                Expanded(
                  child: Text(
                    label,
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                ),
                if (visible)
                  Semantics(
                    label: uiCopy(context, "长按拖动{p0}调整顺序", parameters: [label]),
                    customSemanticsActions: {
                      if (!_blocked && index > 0)
                        CustomSemanticsAction(
                          label: uiCopy(context, '上移{p0}', parameters: [label]),
                        ): () =>
                            _move(shown, index, index - 1),
                      if (!_blocked && index < shown.length - 1)
                        CustomSemanticsAction(
                          label: uiCopy(context, '下移{p0}', parameters: [label]),
                        ): () =>
                            _move(shown, index, index + 1),
                    },
                    child: ReorderableDelayedDragStartListener(
                      index: index,
                      enabled: !_blocked,
                      child: const SizedBox.square(
                        dimension: 48,
                        child: Icon(
                          Icons.drag_handle_rounded,
                          color: SaydianColors.muted,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 2),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.controller,
    builder: (context, _) {
      final eligible = _draft.order
          .where(widget.controller.shouldShowHealthMetric)
          .toList();
      final shown = eligible
          .where((metric) => !_draft.hidden.contains(metric))
          .toList();
      final hidden = eligible.where(_draft.hidden.contains).toList();
      final heading = Theme.of(context).textTheme.titleMedium;
      return PopScope(
        canPop: !_saving,
        child: Scaffold(
          appBar: AppBar(
            title: Text(uiCopy(context, '编辑首页')),
            actions: [
              TextButton(
                key: const Key('save-home-health-cards'),
                onPressed: _blocked ? null : _save,
                child: _saving
                    ? const SizedBox.square(
                        dimension: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(uiCopy(context, '完成')),
              ),
            ],
          ),
          body: _changed
              ? Center(child: Text(uiCopy(context, '账号已切换，请返回后重新编辑')))
              : ReorderableListView.builder(
                  key: const Key('home-health-cards-reorder'),
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 36),
                  buildDefaultDragHandles: false,
                  header: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (_error != null)
                        Semantics(
                          liveRegion: true,
                          child: Text(
                            _error!,
                            style: const TextStyle(color: SaydianColors.danger),
                          ),
                        ),
                      if (eligible.isEmpty)
                        Text(
                          uiCopy(
                            context,
                            widget.controller.connectedDevice == null
                                ? '连接戒指后可添加卡片'
                                : '暂时没有可编辑的卡片',
                          ),
                        )
                      else ...[
                        SizedBox(
                          width: double.infinity,
                          child: Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 12,
                            children: [
                              Text(uiCopy(context, '已显示'), style: heading),
                              TextButton(
                                key: const Key('reset-home-health-cards'),
                                onPressed: _blocked
                                    ? null
                                    : () => setState(() {
                                        _draft = HomeHealthCardLayout(
                                          wellness: _draft.wellness,
                                        );
                                        _error = null;
                                      }),
                                child: Text(uiCopy(context, '恢复默认')),
                              ),
                            ],
                          ),
                        ),
                        if (shown.isEmpty)
                          Text(uiCopy(context, "暂无首页卡片，可从下方添加")),
                      ],
                    ],
                  ),
                  itemCount: shown.length,
                  itemBuilder: (_, index) => Padding(
                    key: ValueKey(shown[index]),
                    padding: const EdgeInsets.only(bottom: 6),
                    child: _tile(shown[index], shown),
                  ),
                  onReorderItem: (from, to) => _move(shown, from, to),
                  footer: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (hidden.isNotEmpty) ...[
                        Padding(
                          padding: const EdgeInsets.only(top: 24, bottom: 10),
                          child: Text(uiCopy(context, '已隐藏'), style: heading),
                        ),
                        for (final metric in hidden) _tile(metric, shown),
                      ],
                      if (eligible.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 18),
                          child: Text(
                            uiCopy(context, '长按右侧拖动排序。隐藏卡片会保留记录。'),
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: SaydianColors.muted),
                          ),
                        ),
                    ],
                  ),
                ),
        ),
      );
    },
  );
}
