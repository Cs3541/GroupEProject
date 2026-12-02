import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stress_free/models/journal_preferences_store.dart';
import 'package:stress_free/views/journal_screen.dart';

import 'support/memory_preferences.dart';
import 'support/journal_calendar.dart';
import 'support/test_journal_store.dart';

final keywordField = find.widgetWithText(TextField, 'Search journal content');

Future<void> search(WidgetTester tester, String query) async {
  await tester.enterText(keywordField, query);
  tester.testTextInput.hide();
  await tester.pumpAndSettle();
}

void expectQuery(WidgetTester tester, String query) {
  expect(tester.widget<TextField>(keywordField).controller!.text, query);
}

void main() {
  late MemoryPreferences preferences;
  late TestJournalStore store;

  setUp(() async {
    preferences = MemoryPreferences();
    store = TestJournalStore();
    await store.saveEntry(
      '2026-11-01',
      'A CALM walk after work.',
      stressRating: 7,
    );
    await store.saveEntry('2026-11-02', 'Feeling calm and rested.');
    await store.saveEntry('2026-11-03', 'A busy morning.');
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

  Future<void> viewToday(WidgetTester tester) async {
    await tester.tap(find.byTooltip('Select date'));
    await tester.pumpAndSettle();
    await confirmJournalDate(tester);
    await tester.tap(find.text('View'));
    await tester.pumpAndSettle();
  }

  testWidgets(
    'keyword field trims and matches partial content case-insensitively',
    (tester) async {
      final saved = store.firestore.dump();
      await openJournals(tester);
      await search(tester, '  CaL  ');
      expect(find.text('Search results'), findsOneWidget);
      expect(find.text('A CALM walk after work.'), findsOneWidget);
      expect(find.text('Feeling calm and rested.'), findsOneWidget);
      expect(find.text('A busy morning.'), findsNothing);
      expect(
        tester
            .widgetList<ListTile>(find.byType(ListTile))
            .map((tile) => (tile.title! as Text).data),
        ['2026-11-02', '2026-11-01'],
      );
      expect(store.firestore.dump(), saved);
    },
  );

  testWidgets(
    'phrases match content literally without matching dates or patterns',
    (tester) async {
      final saved = store.firestore.dump();
      await openJournals(tester);
      await search(tester, '  AFTER wor  ');
      expect(find.text('A CALM walk after work.'), findsOneWidget);
      expect(find.byType(ListTile), findsOneWidget);
      for (final query in ['2026-11', '.*', 'no such reflection']) {
        await search(tester, query);
        expect(
          find.text('No journal entries match your search.'),
          findsOneWidget,
        );
        expect(find.byType(ListTile), findsNothing);
      }
      expect(store.firestore.dump(), saved);
    },
  );

  testWidgets('clear button, erasing and whitespace restore all entries', (
    tester,
  ) async {
    await openJournals(tester);
    await search(tester, 'calm');
    expect(find.byType(ListTile), findsNWidgets(2));
    await tester.tap(find.byTooltip('Clear search'));
    await tester.pumpAndSettle();
    expectQuery(tester, '');
    expect(find.byTooltip('Clear search'), findsNothing);
    expect(find.text('All entries'), findsOneWidget);
    expect(find.byType(ListTile), findsNWidgets(3));
    await search(tester, 'busy');
    expect(find.byType(ListTile), findsOneWidget);
    for (final query in ['', '   ']) {
      await search(tester, query);
      expect(find.text('All entries'), findsOneWidget);
      expect(find.byType(ListTile), findsNWidgets(3));
    }
    await tester.tap(find.byTooltip('Clear search'));
    await tester.pumpAndSettle();
    expectQuery(tester, '');
  });

  testWidgets('no-match feedback clears back to the saved list', (
    tester,
  ) async {
    await openJournals(tester);
    await search(tester, 'unmatched');
    expect(find.text('No journal entries match your search.'), findsOneWidget);
    expect(
      find.text('No journal entries yet. Tap + to start writing.'),
      findsNothing,
    );
    await tester.tap(find.byTooltip('Clear search'));
    await tester.pumpAndSettle();
    expect(find.text('No journal entries match your search.'), findsNothing);
    expect(find.byType(ListTile), findsNWidgets(3));
  });

  testWidgets(
    'matching result opens editor; save reapplies query and persists stress rating',
    (tester) async {
      await openJournals(tester);
      await search(tester, 'calm');
      await tester.tap(find.text('2026-11-01'));
      await tester.pumpAndSettle();
      final fields = find.byType(TextField);
      expect(
        tester.widget<TextField>(fields.first).controller!.text,
        '2026-11-01',
      );
      expect(
        tester.widget<TextField>(fields.last).controller!.text,
        'A CALM walk after work.',
      );
      expect(find.text('Stress Level: 7 / 10'), findsOneWidget);
      tester.widget<Slider>(find.byType(Slider)).onChanged!(8);
      await tester.pump();
      await tester.enterText(fields.last, 'An energetic walk.');
      await tester.tap(find.byTooltip('Save and go back'));
      await tester.pumpAndSettle();
      expectQuery(tester, 'calm');
      expect(find.text('2026-11-01'), findsNothing);
      expect(find.text('An energetic walk.'), findsNothing);
      expect(find.text('Feeling calm and rested.'), findsOneWidget);
      expect(
        (await store.reloaded.loadAll())['2026-11-01'],
        'An energetic walk.',
      );
      expect(await store.reloaded.loadStressRating('2026-11-01'), 8);
      await tester.tap(find.byTooltip('Clear search'));
      await tester.pumpAndSettle();
      expect(find.text('An energetic walk.'), findsOneWidget);
      await tester.tap(find.text('2026-11-01'));
      await tester.pumpAndSettle();
      expect(find.text('Stress Level: 8 / 10'), findsOneWidget);
      await tester.tap(find.byTooltip('Save and go back'));
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'deletion cancels safely then refreshes active search and preserves other entries',
    (tester) async {
      await openJournals(tester);
      await search(tester, 'busy');
      await tester.tap(find.byTooltip('Delete entry for 2026-11-03'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.text('A busy morning.'), findsOneWidget);
      expect(await store.loadAll(), hasLength(3));
      await tester.tap(find.byTooltip('Delete entry for 2026-11-03'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      expectQuery(tester, 'busy');
      expect(
        find.text('No journal entries match your search.'),
        findsOneWidget,
      );
      expect(await store.reloaded.loadAll(), {
        '2026-11-01': 'A CALM walk after work.',
        '2026-11-02': 'Feeling calm and rested.',
      });
      expect(await store.reloaded.loadStressRating('2026-11-01'), 7);
      await tester.tap(find.byTooltip('Clear search'));
      await tester.pumpAndSettle();
      expect(find.byType(ListTile), findsNWidgets(2));
    },
  );

  testWidgets(
    'font changes preserve the query and style matching previews and editor',
    (tester) async {
      final saved = store.firestore.dump();
      await openJournals(tester);
      await search(tester, 'busy');
      await tester.tap(find.byTooltip('Journal settings'));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(DropdownButton<JournalFont>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Serif').last);
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();
      expectQuery(tester, 'busy');
      expect(find.byType(ListTile), findsOneWidget);
      expect(
        tester.widget<Text>(find.text('A busy morning.')).style!.fontFamily,
        JournalFont.serif.family,
      );
      expect(store.firestore.dump(), saved);
      await tester.tap(find.text('2026-11-03'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(find.byType(TextField).last).style!.fontFamily,
        JournalFont.serif.family,
      );
      await tester.tap(find.byTooltip('Save and go back'));
      await tester.pumpAndSettle();
      expectQuery(tester, 'busy');
    },
  );

  testWidgets('date picker opens saved content excluded by keyword search', (
    tester,
  ) async {
    final today = DateTime.now().toIso8601String().substring(0, 10);
    await store.saveEntry(today, 'Today was energetic.', stressRating: 3);
    await openJournals(tester);
    await search(tester, 'calm');
    expect(find.text('Today was energetic.'), findsNothing);
    await viewToday(tester);
    expect(
      tester.widget<TextField>(find.byType(TextField).last).controller!.text,
      'Today was energetic.',
    );
    expect(find.text('Stress Level: 3 / 10'), findsOneWidget);
    await tester.tap(find.byTooltip('Save and go back'));
    await tester.pumpAndSettle();
    expectQuery(tester, 'calm');
    expect(find.text('Today was energetic.'), findsNothing);
    expect(await store.reloaded.loadStressRating(today), 3);
  });

  testWidgets(
    'date creation still confirms before saving with a keyword query',
    (tester) async {
      final today = DateTime.now().toIso8601String().substring(0, 10);
      await openJournals(tester);
      await search(tester, 'new reflection');
      await viewToday(tester);
      expect(find.text('No journal found'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect((await store.loadAll()).containsKey(today), isFalse);
      await tester.tap(find.text('View'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Yes, create'));
      await tester.pumpAndSettle();
      expect((await store.loadAll())[today], '');
      await tester.enterText(find.byType(TextField).last, 'My new reflection.');
      await tester.tap(find.byTooltip('Save and go back'));
      await tester.pumpAndSettle();
      expectQuery(tester, 'new reflection');
      expect(find.text('My new reflection.'), findsOneWidget);
      expect(find.byType(ListTile), findsOneWidget);
    },
  );

  testWidgets(
    'New Entry preserves today and the query when another date is cancelled',
    (tester) async {
      final today = DateTime.now().toIso8601String().substring(0, 10);
      await openJournals(tester);
      await search(tester, 'new reflection');
      await tester.tap(find.text('New Entry'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(find.byType(TextField).first).controller!.text,
        today,
      );
      await tester.enterText(find.byType(TextField).last, 'A new reflection.');
      await tester.tap(find.byTooltip('Save and go back'));
      await tester.pumpAndSettle();
      expectQuery(tester, 'new reflection');
      expect(find.text('A new reflection.'), findsOneWidget);
      await tester.tap(find.text('New Entry'));
      await tester.pumpAndSettle();
      expect(find.text('Journal Already Exists'), findsOneWidget);
      expect((await store.reloaded.loadAll())[today], 'A new reflection.');
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expectQuery(tester, 'new reflection');
      await tester.tap(find.text(today));
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(find.byType(TextField).last).controller!.text,
        'A new reflection.',
      );
      await tester.tap(find.byTooltip('Save and go back'));
      await tester.pumpAndSettle();
      expect((await store.reloaded.loadAll())[today], 'A new reflection.');
    },
  );

  testWidgets(
    'search finds entries beyond ten recent dates and clear restores the full list',
    (tester) async {
      await store.clearAll();
      for (var day = 1; day <= 12; day++) {
        await store.saveEntry(
          '2026-11-${day.toString().padLeft(2, '0')}',
          day == 1 ? 'Oldest reflection' : 'Reflection $day',
        );
      }
      await openJournals(tester);
      await search(tester, 'oldest');
      expect(find.text('2026-11-01'), findsOneWidget);
      expect(find.text('Oldest reflection'), findsOneWidget);
      expect(find.byType(ListTile), findsOneWidget);
      await tester.tap(find.byTooltip('Clear search'));
      await tester.pumpAndSettle();
      expect(find.text('2026-11-12'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('2026-11-01'),
        400,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Oldest reflection'), findsOneWidget);
      expect(await store.loadAll(), hasLength(12));
    },
  );

  testWidgets('empty journal list supports entering and clearing a query', (
    tester,
  ) async {
    await store.clearAll();
    await openJournals(tester);
    expect(
      find.text('No journal entries yet. Tap + to start writing.'),
      findsOneWidget,
    );
    await search(tester, 'calm');
    expect(find.text('No journal entries match your search.'), findsOneWidget);
    await tester.tap(find.byTooltip('Clear search'));
    await tester.pumpAndSettle();
    expect(
      find.text('No journal entries yet. Tap + to start writing.'),
      findsOneWidget,
    );
    expect(await store.loadAll(), isEmpty);
  });

  testWidgets(
    'clear all journals refreshes the active query and preserves font preference',
    (tester) async {
      await JournalPreferencesStore(preferences: preferences)
          .saveFont(JournalFont.serif);
      await openJournals(tester);
      await search(tester, 'calm');
      await tester.tap(find.byTooltip('Journal settings'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Clear All Journals'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();
      expectQuery(tester, 'calm');
      expect(
        find.text('No journal entries match your search.'),
        findsOneWidget,
      );
      expect(await store.reloaded.loadAll(), isEmpty);
      expect(await store.reloaded.loadAllStressRatings(), isEmpty);
      expect(
        await JournalPreferencesStore(preferences: preferences).loadFont(),
        JournalFont.serif,
      );
      await tester.tap(find.byTooltip('Clear search'));
      await tester.pumpAndSettle();
      expect(
        find.text('No journal entries yet. Tap + to start writing.'),
        findsOneWidget,
      );
    },
  );
}
