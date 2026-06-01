import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geotransact_habit_tracker/main.dart';

void main() {
  testWidgets('GeoTransact login screen test', (WidgetTester tester) async {
    // Dahil gumagamit ang main.dart ng Firebase.initializeApp sa main(),
    // kailangan nating i-pump ang app na hindi nag-e-error sa Firebase initialization sa test.
    
    await tester.pumpWidget(const GeoTransactApp());

    // I-check kung nandoon ang "GEOTRANSACT." title sa login screen
    expect(find.text('GEOTRANSACT.'), findsOneWidget);

    // I-check kung nandoon ang "Login now" button
    expect(find.text('Login now'), findsOneWidget);
  });
}
