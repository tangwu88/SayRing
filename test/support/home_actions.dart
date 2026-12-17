import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> expandHomeActions(WidgetTester tester) async {
  final more = find.byKey(const Key('dashboard-more'));
  await tester.ensureVisible(more);
  await tester.pumpAndSettle();
  await tester.tap(more);
  await tester.pumpAndSettle();
}
