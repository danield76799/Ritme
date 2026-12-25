import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ritme/widgets/owned_controllers.dart';

void main() {
  group('OwnedControllers', () {
    testWidgets('disposed alle controllers zodra de widget unmount', (tester) async {
      final c1 = TextEditingController(text: 'a');
      final c2 = TextEditingController(text: 'b');

      await tester.pumpWidget(
        MaterialApp(
          home: OwnedControllers(
            controllers: [c1, c2],
            child: const SizedBox.shrink(),
          ),
        ),
      );

      // Verwijder de widget uit de tree.
      await tester.pumpWidget(const MaterialApp(home: SizedBox.shrink()));

      expect(() => c1.addListener(() {}), throwsFlutterError);
      expect(() => c2.addListener(() {}), throwsFlutterError);
    });
  });
}
