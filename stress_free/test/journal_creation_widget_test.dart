import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stress_free/models/journal_preferences_store.dart';
import 'package:stress_free/views/journal_edit_screen.dart';
import 'package:stress_free/views/journal_screen.dart';

import 'support/journal_calendar.dart';
import 'support/memory_preferences.dart';
import 'support/test_journal_store.dart';

void main() {
  late TestJournalStore store;
  late String today;
  late String existingDate;
  late String newDate;

  setUp(() async {
    store = TestJournalStore();
    final now = DateTime.now();
    today = now.toIso8601String().substring(0, 10);
    existingDate = now
        .add(const Duration(days: 2))
        .toIso8601String()
        .substring(0, 10);
    newDate = now
        .add(const Duration(days: 3))
        .toIso8601String()
        .substring(0, 10);
    await store.saveEntry(
      today,
      'Today is protected',
      stressRating: 8,
      isFavorite: true,
    );
    await store.saveEntry(
      existingDate,
      'Another protected day',
      stressRating: 2,
    );
  });

  Future<void> openList(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1000, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        home: JournalScreen(
          store: store,
          preferences: JournalPreferencesStore(
            preferences: MemoryPreferences(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> chooseAnotherDate(WidgetTester tester) async {
    await tester.tap(find.text('New Entry'));
    await tester.pumpAndSettle();
    expect(find.text('Journal Already Exists'), findsOneWidget);
    await tester.tap(find.text('Choose Date'));
    await tester.pumpAndSettle();
    expect(find.byType(DatePickerDialog), findsOneWidget);
  }

  testWidgets(
    'existing today requires confirmation and Cancel preserves every field',
    (tester) async {
      final original = store.firestore.dump();
      await openList(tester);
      await tester.tap(find.text('New Entry'));
      await tester.pumpAndSettle();
      expect(find.text('Journal Already Exists'), findsOneWidget);
      expect(find.byType(JournalEditorScreen), findsNothing);
      expect(
        tester
            .widget<FloatingActionButton>(
              find.widgetWithText(FloatingActionButton, 'New Entry'),
            )
            .onPressed,
        isNull,
      );
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(store.firestore.dump(), original);
      expect(find.byType(JournalEditorScreen), findsNothing);
    },
  );

  testWidgets(
    'cancelling the shared calendar writes nothing and permits retry',
    (tester) async {
      final original = store.firestore.dump();
      await openList(tester);
      await chooseAnotherDate(tester);
      final dialog = find.byType(DatePickerDialog);
      final localizations = MaterialLocalizations.of(tester.element(dialog));
      await tester.tap(
        find.descendant(
          of: dialog,
          matching: find.text(localizations.cancelButtonLabel),
        ),
      );
      await tester.pumpAndSettle();
      expect(store.firestore.dump(), original);
      expect(find.byType(JournalEditorScreen), findsNothing);
      await chooseAnotherDate(tester);
      expect(store.firestore.dump(), original);
    },
  );

  testWidgets('choosing an existing date cannot overwrite its text or metadata', (
    tester,
  ) async {
    final original = store.firestore.dump();
    await openList(tester);
    await chooseAnotherDate(tester);
    await enterJournalDate(tester, existingDate);
    expect(
      find.text(
        'A journal already exists for $existingDate. Please select another date.',
      ),
      findsOneWidget,
    );
    expect(find.byType(JournalEditorScreen), findsNothing);
    expect(store.firestore.dump(), original);
  });

  testWidgets(
    'another date saves its own text favorite and rating while preserving existing days',
    (tester) async {
      await openList(tester);
      await chooseAnotherDate(tester);
      await enterJournalDate(tester, newDate);
      expect(find.byType(JournalEditorScreen), findsOneWidget);
      final dateField = tester.widget<TextField>(
        find.widgetWithText(TextField, 'Date (YYYY-MM-DD)'),
      );
      expect(dateField.readOnly, isTrue);
      expect(dateField.controller!.text, newDate);
      expect((await store.reloaded.loadAll()).containsKey(newDate), isFalse);
      await tester.enterText(
        find.byType(TextField).last,
        'A separate reflection',
      );
      await tester.tap(find.byTooltip('Add to favorites'));
      tester.widget<Slider>(find.byType(Slider)).onChanged!(4);
      await tester.pump();
      await tester.tap(find.byTooltip('Save and go back'));
      await tester.pumpAndSettle();
      expect(find.byType(JournalEditorScreen), findsNothing);
      expect(await store.reloaded.loadAll(), {
        today: 'Today is protected',
        existingDate: 'Another protected day',
        newDate: 'A separate reflection',
      });
      expect(await store.reloaded.loadAllStressRatings(), {
        today: 8,
        existingDate: 2,
        newDate: 4,
      });
      expect(await store.reloaded.loadAllFavoriteStatuses(), {
        today: true,
        existingDate: false,
        newDate: true,
      });
      expect(find.byKey(ValueKey('favorite-$newDate')), findsOneWidget);
    },
  );
}
