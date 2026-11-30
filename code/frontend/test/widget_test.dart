// Replaces the generated counter template, which referenced a `MyApp` class
// that never existed in this project and so prevented the suite from compiling.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thapar_auto_app/screens/role_select_screen.dart';

void main() {
  testWidgets('role select offers both student and driver entry', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: RoleSelectScreen()));

    expect(find.text('Thapar Auto'), findsOneWidget);
    expect(find.text("I'm a Student"), findsOneWidget);
    expect(find.text("I'm a Captain (driver)"), findsOneWidget);
  });
}
