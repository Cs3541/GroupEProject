import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stress_free/models/journal_preferences_store.dart';
import 'package:stress_free/models/theme_manager.dart';
import 'package:stress_free/views/journal_edit_screen.dart';
import 'package:stress_free/views/journal_screen.dart';

import 'support/memory_preferences.dart';
import 'support/test_journal_store.dart';

const originalDate = '2026-11-01';
const otherDate = '2026-11-02';

void main() {
  late TestJournalStore store;

  setUp(() => store = TestJournalStore());

  Future<void> openList(WidgetTester tester, {ThemeData? theme}) async {
    tester.view.physicalSize = const Size(1000, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: theme,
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

  Future<void> openEditor(WidgetTester tester) async {
    await tester.tap(find.text(originalDate).first);
    await tester.pumpAndSettle();
  }

  Future<void> save(WidgetTester tester) async {
    await tester.tap(find.byTooltip('Save and go back'));
    await tester.pumpAndSettle();
    expect(find.byType(JournalEditorScreen), findsNothing);
  }

  Future<void> seed() async {
    await store.saveEntry(
      originalDate,
      'Original',
      stressRating: 8,
      isFavorite: true,
    );
    await store.saveEntry(
      otherDate,
      'Other',
      stressRating: 2,
      isFavorite: false,
    );
  }

  testWidgets(
    'date identity is fixed and cannot overwrite another entry or copy its metadata',
    (tester) async {
      await seed();
      await openList(tester);
      await openEditor(tester);
      final date = tester.widget<TextField>(
        find.widgetWithText(TextField, 'Date (YYYY-MM-DD)'),
      );
      expect(date.readOnly, isTrue);
      expect(
        find.text('To write for another date, select it in the journal list.'),
        findsOneWidget,
      );
      // Even a stale/programmatically altered display cannot redirect the save.
      date.controller!.text = otherDate;
      await tester.enterText(find.byType(TextField).last, 'Edited original');
      await tester.tap(find.byTooltip('Remove from favorites'));
      tester.widget<Slider>(find.byType(Slider)).onChanged!(0);
      await tester.pump();
      await save(tester);
      expect(await store.reloaded.loadAll(), {
        originalDate: 'Edited original',
        otherDate: 'Other',
      });
      expect(await store.reloaded.loadAllStressRatings(), {
        originalDate: 0,
        otherDate: 2,
      });
      expect(await store.reloaded.loadAllFavoriteStatuses(), {
        originalDate: false,
        otherDate: false,
      });
      expect(await store.reloaded.hasEntryForDate(originalDate), isTrue);
    },
  );

  testWidgets(
    'altering the displayed date to an unused date never creates a duplicate',
    (tester) async {
      await seed();
      await openList(tester);
      await openEditor(tester);
      tester.widget<TextField>(find.byType(TextField).first).controller!.text =
          '2026-11-03';
      await save(tester);
      expect(await store.reloaded.loadAll(), {
        originalDate: 'Original',
        otherDate: 'Other',
      });
      expect(await store.reloaded.loadAllStressRatings(), {
        originalDate: 8,
        otherDate: 2,
      });
      expect(await store.reloaded.loadFavorite(originalDate), isTrue);
    },
  );

  testWidgets(
    'failed rating load disables rating edits and text save preserves stored rating and favorite',
    (tester) async {
      await seed();
      store.failRatingReads = true;
      await openList(tester);
      await openEditor(tester);
      expect(find.text('Stress Level: unavailable'), findsOneWidget);
      expect(find.text('Retry stress rating'), findsOneWidget);
      expect(tester.widget<Slider>(find.byType(Slider)).onChanged, isNull);
      await tester.enterText(
        find.byType(TextField).last,
        'Saved despite rating failure',
      );
      await save(tester);
      expect(
        (await store.reloaded.loadAll())[originalDate],
        'Saved despite rating failure',
      );
      expect(await store.reloaded.loadStressRating(originalDate), 8);
      expect(await store.reloaded.loadFavorite(originalDate), isTrue);
      expect(await store.reloaded.loadStressRating(otherDate), 2);
    },
  );

  testWidgets(
    'failed rating load retries and then allows an explicit rating change',
    (tester) async {
      await seed();
      store.failRatingReads = true;
      await openList(tester);
      await openEditor(tester);
      store.failRatingReads = false;
      await tester.tap(find.text('Retry stress rating'));
      await tester.pumpAndSettle();
      expect(find.text('Stress Level: 8 / 10'), findsOneWidget);
      expect(find.text('Retry stress rating'), findsNothing);
      tester.widget<Slider>(find.byType(Slider)).onChanged!(10);
      await tester.pump();
      await save(tester);
      expect(await store.reloaded.loadAllStressRatings(), {
        originalDate: 10,
        otherDate: 2,
      });
      expect(await store.reloaded.loadFavorite(originalDate), isTrue);
    },
  );

  for (final newEntry in [false, true]) {
    testWidgets(
      '${newEntry ? 'new' : 'existing unrated'} entry stays unrated unless the user selects a rating',
      (tester) async {
        if (!newEntry) await store.saveEntry(originalDate, 'Unrated');
        await openList(tester);
        final date = newEntry
            ? DateTime.now().toIso8601String().substring(0, 10)
            : originalDate;
        if (newEntry) {
          await tester.tap(find.text('New Entry'));
          await tester.pumpAndSettle();
        } else {
          await openEditor(tester);
        }
        expect(find.text('Stress Level: not selected'), findsOneWidget);
        await tester.enterText(find.byType(TextField).last, 'Still unrated');
        await save(tester);
        expect((await store.reloaded.loadAll())[date], 'Still unrated');
        expect(await store.reloaded.loadStressRating(date), isNull);
        expect(await store.reloaded.loadAllStressRatings(), isEmpty);
        await tester.tap(find.text(date));
        await tester.pumpAndSettle();
        tester.widget<Slider>(find.byType(Slider)).onChanged!(5);
        await tester.pump();
        await save(tester);
        expect(await store.reloaded.loadAllStressRatings(), {date: 5});
      },
    );
  }

  testWidgets(
    'save waits for rating load and untouched rating does not overwrite a more recent rating',
    (tester) async {
      await store.saveEntry(originalDate, 'Original', stressRating: 0);
      final pending = Completer<void>();
      store.ratingReadDelay = pending.future;
      await openList(tester);
      await tester.tap(find.text(originalDate));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(tester.widget<Slider>(find.byType(Slider)).onChanged, isNull);
      await tester.tap(find.byTooltip('Save and go back'));
      await tester.pump();
      expect(find.byType(JournalEditorScreen), findsOneWidget);
      pending.complete();
      await tester.pumpAndSettle();
      expect(find.text('Stress Level: 0 / 10'), findsOneWidget);
      await store.reloaded.saveEntry(originalDate, 'Original', stressRating: 9);
      await tester.enterText(find.byType(TextField).last, 'Text only');
      await save(tester);
      expect(await store.reloaded.loadStressRating(originalDate), 9);
    },
  );

  testWidgets(
    'failed single deletion keeps data and both lists, then retries with confirmation',
    (tester) async {
      await seed();
      store.failEntryDeletion = true;
      await openList(tester);
      await tester.tap(find.byTooltip('Delete entry for $originalDate'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Could not delete journal for $originalDate. Please try again.',
        ),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('favorite-$originalDate')),
        findsOneWidget,
      );
      expect(find.text('Original'), findsNWidgets(2));
      expect(await store.reloaded.loadAllStressRatings(), {
        originalDate: 8,
        otherDate: 2,
      });
      expect(await store.reloaded.loadFavorite(originalDate), isTrue);
      expect(tester.takeException(), isNull);
      store.failEntryDeletion = false;
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(find.text('Delete journal entry?'), findsOneWidget);
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      expect(store.entryDeletionAttempts, 2);
      expect(find.text('Original'), findsNothing);
      expect(
        find.byKey(const ValueKey('favorite-$originalDate')),
        findsNothing,
      );
      expect(await store.reloaded.loadAll(), {otherDate: 'Other'});
      expect(await store.reloaded.loadAllStressRatings(), {otherDate: 2});
      expect(await store.reloaded.loadAllFavoriteStatuses(), {
        otherDate: false,
      });
    },
  );

  testWidgets(
    'cancel and duplicate delete taps cannot issue extra deletion requests',
    (tester) async {
      await seed();
      await openList(tester);
      await tester.tap(find.byTooltip('Delete entry for $originalDate'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(store.entryDeletionAttempts, 0);
      final pending = Completer<void>();
      store.entryDeletionDelay = pending.future;
      await tester.tap(find.byTooltip('Delete entry for $originalDate'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<IconButton>(
              find.byWidgetPredicate(
                (widget) =>
                    widget is IconButton &&
                    widget.tooltip == 'Delete entry for $originalDate',
              ),
            )
            .onPressed,
        isNull,
      );
      expect(store.entryDeletionAttempts, 1);
      pending.complete();
      await tester.pumpAndSettle();
      expect(await store.reloaded.loadAll(), {otherDate: 'Other'});
    },
  );

  testWidgets(
    'journal controls, editor and prompts follow the selected theme',
    (tester) async {
      await store.saveEntry(originalDate, 'Themed entry');
      final theme = ThemeManager.themes['nighttime']!;
      await openList(tester, theme: theme);
      expect(
        tester.widget<AppBar>(find.byType(AppBar)).backgroundColor,
        isNull,
      );
      final home = tester.widget<TextButton>(
        find.widgetWithText(TextButton, 'Home'),
      );
      expect(home.style!.iconColor!.resolve({}), theme.colorScheme.onPrimary);
      final newEntry = tester.widget<FloatingActionButton>(
        find.widgetWithText(FloatingActionButton, 'New Entry'),
      );
      expect(newEntry.backgroundColor, theme.colorScheme.secondary);
      await openEditor(tester);
      expect(
        Theme.of(tester.element(find.byType(Slider))).colorScheme,
        theme.colorScheme,
      );
      await tester.tap(find.byTooltip('Writing Prompts'));
      await tester.pumpAndSettle();
      final sheet = find.byKey(const ValueKey('writing-prompts-sheet'));
      expect(sheet, findsOneWidget);
      expect(Theme.of(tester.element(sheet)).colorScheme, theme.colorScheme);
      expect(tester.takeException(), isNull);
    },
  );
}
