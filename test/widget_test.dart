import 'package:e_haul_system/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('preloader shows brand, then reveals landing page', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const EHaulApp());
    await tester.pump(const Duration(milliseconds: 1200));
    expect(find.text('"WE TRANSPORT SOLUTIONS"'), findsWidgets);

    // Finish loading + reveal.
    await tester.pump(const Duration(milliseconds: 1600));
    await tester.pump(const Duration(milliseconds: 1200));
    await tester.pump(const Duration(milliseconds: 1700));
    expect(find.text('WE TRANSPORT'), findsWidgets);
    expect(find.text('BOOK HAUL'), findsWidgets);

    // Scroll through the whole page to exercise every section.
    final scrollable = find.byType(Scrollable).first;
    for (var i = 0; i < 20; i++) {
      await tester.drag(scrollable, const Offset(0, -500));
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('COMPLIANCE'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('mobile layout builds without overflow', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const EHaulApp());
    await tester.pump(const Duration(milliseconds: 2700));
    await tester.pump(const Duration(milliseconds: 1200));
    await tester.pump(const Duration(milliseconds: 1700));
    final scrollable = find.byType(Scrollable).first;
    for (var i = 0; i < 30; i++) {
      await tester.drag(scrollable, const Offset(0, -500));
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(tester.takeException(), isNull);
  });
}
