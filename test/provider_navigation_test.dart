import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:tolet_app/services/customer_navigation_controller.dart';

void main() {
  testWidgets(
    'customer action signals Services and removes nested provider routes',
    (tester) async {
      final controller = CustomerNavigationController();
      final navigator = GlobalKey<NavigatorState>();
      var servicesSelections = 0;
      controller.addListener(() => servicesSelections++);

      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: navigator,
          home: const Scaffold(body: Text('Customer shell')),
        ),
      );
      navigator.currentState!.push(
        MaterialPageRoute<void>(
          builder: (_) => const Scaffold(body: Text('Intermediate page')),
        ),
      );
      await tester.pumpAndSettle();
      navigator.currentState!.push(
        MaterialPageRoute<void>(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => controller.returnToServices(context),
              child: const Text('Customer Mode'),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Customer Mode'));
      await tester.pumpAndSettle();

      expect(servicesSelections, 1);
      expect(find.text('Customer shell'), findsOneWidget);
      expect(find.text('Intermediate page'), findsNothing);
      expect(navigator.currentState!.canPop(), isFalse);

      // A later visit must notify again rather than ignoring a repeated mode.
      controller.showServices();
      expect(servicesSelections, 2);
      controller.dispose();
    },
  );
}
