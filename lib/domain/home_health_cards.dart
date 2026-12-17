import 'models.dart';
import 'wellness_release_policy.dart';

/// Display preferences only. Never changes records or device capabilities.
class HomeHealthCardLayout {
  HomeHealthCardLayout({
    Iterable<HealthMetric>? order,
    Iterable<HealthMetric> hidden = const [],
    this.wellness = false,
  }) : order = List.unmodifiable({
         ...?order?.where(_catalogue(wellness).contains),
         ..._catalogue(wellness),
       }),
       hidden = Set.unmodifiable(hidden.where(_catalogue(wellness).contains));

  // The policy chooses a display catalogue, never permissions. Older Android
  // preferences keep their exact schema and never acquire activity cards.
  final bool wellness;
  static List<HealthMetric> _catalogue(bool wellness) =>
      wellness ? WellnessReleasePolicy.displayMetricOrder : defaultOrder;

  static const defaultOrder = [
    HealthMetric.bloodPressure,
    HealthMetric.heartRate,
    HealthMetric.bloodOxygen,
    HealthMetric.bloodGlucose,
    HealthMetric.bodyTemperature,
    HealthMetric.ecg,
    HealthMetric.hrv,
    HealthMetric.stress,
    HealthMetric.bodyComposition,
    HealthMetric.bloodComposition,
    HealthMetric.sleep,
  ];

  final List<HealthMetric> order;
  final Set<HealthMetric> hidden;

  List<HealthMetric> get visible =>
      order.where((metric) => !hidden.contains(metric)).toList(growable: false);

  HomeHealthCardLayout setVisible(HealthMetric metric, bool show) =>
      HomeHealthCardLayout(
        wellness: wellness,
        order: order,
        hidden: show ? (hidden.toSet()..remove(metric)) : {...hidden, metric},
      );

  /// Reorder only this device's visible subset, preserving all other positions.
  HomeHealthCardLayout reorderVisible(List<HealthMetric> reordered) {
    final selected = reordered.toSet();
    if (selected.length != reordered.length ||
        selected.any((metric) => !visible.contains(metric))) {
      return this;
    }
    var index = 0;
    return HomeHealthCardLayout(
      wellness: wellness,
      order: order.map(
        (metric) => selected.contains(metric) ? reordered[index++] : metric,
      ),
      hidden: hidden,
    );
  }

  Map<String, Object?> toJson() => {
    'schemaVersion': 1,
    if (wellness) 'catalogue': 'wellness',
    'order': order.map((metric) => metric.wireName).toList(),
    'hidden': hidden.map((metric) => metric.wireName).toList(),
  };

  factory HomeHealthCardLayout.fromJson(Object? input) {
    if (input is! Map || input['schemaVersion'] != 1) {
      return HomeHealthCardLayout();
    }
    final wellness = input['catalogue'] == 'wellness';
    final catalogue = _catalogue(wellness);
    Iterable<HealthMetric> parse(Object? values) => values is List
        ? catalogue.where((metric) => values.contains(metric.wireName))
        : const [];
    final rawOrder = input['order'];
    final byName = {for (final metric in catalogue) metric.wireName: metric};
    return HomeHealthCardLayout(
      wellness: wellness,
      order: rawOrder is List
          ? rawOrder
                .whereType<String>()
                .where(byName.containsKey)
                .map((name) => byName[name]!)
          : catalogue,
      hidden: parse(input['hidden']),
    );
  }
}
