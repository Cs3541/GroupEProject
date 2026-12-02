import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> confirmJournalDate(WidgetTester tester) async {
  final dialog = find.byType(DatePickerDialog);
  expect(dialog, findsOneWidget);
  final localizations = MaterialLocalizations.of(tester.element(dialog));
  await tester.tap(
    find.descendant(
      of: dialog,
      matching: find.text(localizations.okButtonLabel),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> enterJournalDate(WidgetTester tester, String date) async {
  final dialog = find.byType(DatePickerDialog);
  final localizations = MaterialLocalizations.of(tester.element(dialog));
  await tester.tap(find.byTooltip(localizations.inputDateModeButtonLabel));
  await tester.pumpAndSettle();
  await tester.enterText(
    find.descendant(of: dialog, matching: find.byType(TextField)),
    localizations.formatCompactDate(DateTime.parse(date)),
  );
  await confirmJournalDate(tester);
}
