import 'package:calm_tasks/ui/projects/self_update.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('Download for Calm Tasks: falls back off Android', (
    tester,
  ) async {
    var opened = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SelfUpdateButton(
              number: 241,
              onElsewhere: () => opened = true,
            ),
          ),
        ),
      ),
    );
    expect(find.text('Download'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('self-update')));
    expect(opened, isTrue);
  });
}
