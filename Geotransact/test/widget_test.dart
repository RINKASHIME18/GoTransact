// This is a basic Flutter widget test.
//
// To perform an interaction with a widget in your test, use the WidgetTester
// utility in the flutter_test package. For example, you can send tap and scroll
// gestures. You can also use WidgetTester to find child widgets in the widget
// tree, read text, and verify that the values of widget properties are correct.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:geotransact_habit_tracker/main.dart';

void main() {
  testWidgets('GeoTransact main app smoke test', (WidgetTester tester) async {
    // Build our app and trigger a frame.
    await tester.pumpWidget(const GeoTransactApp());

    // Verify that the title 'GeoTransact' is present.
    expect(find.text('GeoTransact'), findsOneWidget);

    // Verify initial navigation items
    expect(find.byIcon(Icons.map_rounded), findsOneWidget);
    expect(find.byIcon(Icons.inventory_2_rounded), findsOneWidget);
  });
}
