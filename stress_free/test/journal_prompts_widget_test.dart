import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stress_free/models/journal_preferences_store.dart';
import 'package:stress_free/presenters/journal_prompts_presenter.dart';
import 'package:stress_free/views/journal_screen.dart';

import 'support/memory_preferences.dart';
import 'support/test_journal_store.dart';

const entryDate = '2026-10-28';
const originalText = 'My own reflection 🌱\nKeep these lines and spaces.  \n';
final promptSheet = find.byKey(const ValueKey('writing-prompts-sheet'));

void main() {
  final prompts = JournalPromptsPresenter().prompts;
  late TestJournalStore store;
  late MemoryPreferences preferences;

  setUp(() async {
    store = TestJournalStore();
    preferences = MemoryPreferences();
    await store.saveEntry(
      entryDate,
      originalText,
      stressRating: 7,
      isFavorite: true,
    );
    await JournalPreferencesStore(preferences: preferences)
        .saveFont(JournalFont.serif);
  });

  Future<void> openJournals(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1000, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        home: JournalScreen(
          store: store,
          preferences: JournalPreferencesStore(preferences: preferences),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> openPrompts(WidgetTester tester) async {
    await tester.tap(find.byTooltip('Writing Prompts'));
    await tester.pumpAndSettle();
  }

  testWidgets(
    'a prompt starts a new entry and lets the user continue typing and save',
    (tester) async {
      await openJournals(tester);
      await tester.tap(find.text('New Entry'));
      await tester.pumpAndSettle();
      final original = store.firestore.dump();
      await openPrompts(tester);
      await tester.tap(find.text(prompts.first.question));
      await tester.pumpAndSettle();
      expect(promptSheet, findsNothing);
      final field = tester.widget<TextField>(find.byType(TextField).last);
      final text = '${prompts.first.question}\n\n';
      expect(field.controller!.text, text);
      expect(
        field.controller!.selection,
        TextSelection.collapsed(offset: text.length),
      );
      expect(field.focusNode!.hasFocus, isTrue);
      expect(store.firestore.dump(), original);
      await tester.enterText(
        find.byType(TextField).last,
        '${text}My response.',
      );
      await tester.tap(find.byTooltip('Save and go back'));
      await tester.pumpAndSettle();
      final today = DateTime.now().toIso8601String().substring(0, 10);
      expect((await store.reloaded.loadAll())[today], '${text}My response.');
      expect(await store.reloaded.loadStressRating(today), isNull);
    },
  );

  testWidgets(
    'choosing a prompt appends without replacing selected existing text or changing favorites and ratings',
    (tester) async {
      await openJournals(tester);
      await tester.tap(find.text(entryDate).first);
      await tester.pumpAndSettle();
      final controller = tester
          .widget<TextField>(find.byType(TextField).last)
          .controller!;
      controller.selection = const TextSelection(
        baseOffset: 0,
        extentOffset: originalText.length,
      );
      final original = store.firestore.dump();
      await openPrompts(tester);
      await tester.tap(find.text(prompts[1].question));
      await tester.pumpAndSettle();
      final expected = '$originalText\n\n${prompts[1].question}\n\n';
      expect(controller.text, expected);
      expect(store.firestore.dump(), original);
      expect(find.text('Stress Level: 7 / 10'), findsOneWidget);
      expect(find.byTooltip('Remove from favorites'), findsOneWidget);
      expect(
        tester.widget<TextField>(find.byType(TextField).last).style!.fontFamily,
        JournalFont.serif.family,
      );
      await tester.tap(find.byTooltip('Save and go back'));
      await tester.pumpAndSettle();
      expect((await store.reloaded.loadAll())[entryDate], expected);
      expect(await store.reloaded.loadFavorite(entryDate), isTrue);
      expect(await store.reloaded.loadStressRating(entryDate), 7);
    },
  );

  testWidgets(
    'closing or dismissing prompts leaves unsaved writing and Firestore unchanged',
    (tester) async {
      await openJournals(tester);
      await tester.tap(find.text(entryDate).first);
      await tester.pumpAndSettle();
      const draft = '$originalText\nAn unsaved addition.';
      await tester.enterText(find.byType(TextField).last, draft);
      final original = store.firestore.dump();
      await openPrompts(tester);
      await tester.tap(find.byTooltip('Close writing prompts'));
      await tester.pumpAndSettle();
      expect(promptSheet, findsNothing);
      expect(
        tester.widget<TextField>(find.byType(TextField).last).controller!.text,
        draft,
      );
      await openPrompts(tester);
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      expect(promptSheet, findsNothing);
      expect(
        tester.widget<TextField>(find.byType(TextField).last).controller!.text,
        draft,
      );
      expect(store.firestore.dump(), original);
    },
  );

  testWidgets(
    'users can browse the entire offline catalog and select the last prompt',
    (tester) async {
      await openJournals(tester);
      await tester.tap(find.text(entryDate).first);
      await tester.pumpAndSettle();
      await openPrompts(tester);
      await tester.scrollUntilVisible(
        find.text(prompts.last.question),
        300,
        scrollable: find
            .descendant(of: promptSheet, matching: find.byType(Scrollable))
            .first,
      );
      await tester.tap(find.text(prompts.last.question));
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(find.byType(TextField).last).controller!.text,
        '$originalText\n\n${prompts.last.question}\n\n',
      );
    },
  );
}
