import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stress_free/models/journal_preferences_store.dart';
import 'package:stress_free/presenters/journal_search_presenter.dart';
import 'package:stress_free/views/journal_screen.dart';

import 'support/memory_preferences.dart';
import 'support/journal_calendar.dart';
import 'support/test_journal_store.dart';

Future<void> openJournals(
  WidgetTester tester,
  MemoryPreferences memory,
  TestJournalStore store,
) async {
  tester.view.physicalSize = const Size(1000, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      home: JournalScreen(
        store: store,
        preferences: JournalPreferencesStore(preferences: memory),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> selectToday(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Select date'));
  await tester.pumpAndSettle();
  await confirmJournalDate(tester);
  await tester.tap(find.text('View'));
  await tester.pumpAndSettle();
}

void main() {
  late MemoryPreferences memory;
  late TestJournalStore store;
  late JournalSearchPresenter presenter;

  setUp(() async {
    memory = MemoryPreferences();
    store = TestJournalStore();
    await store.saveEntry('2026-11-01', 'A CALM walk after work.');
    await store.saveEntry('2026-11-02', 'Feeling calm and rested.');
    await store.saveEntry('2026-11-03', 'A busy morning.');
    presenter = JournalSearchPresenter();
    presenter.updateEntries(await store.loadAll());
  });

  tearDown(() => presenter.dispose());

  // Keep the storage-backed presenter assertions alongside the screen coverage
  // in journal_keyword_search_widget_test.dart.
  test(
    'saved content is filtered case-insensitively without storage writes',
    () {
      final saved = store.firestore.dump();
      presenter.search('  CaLm  ');
      expect(presenter.searching, isTrue);
      expect(presenter.visibleDates, ['2026-11-02', '2026-11-01']);
      expect(presenter.entries['2026-11-03'], 'A busy morning.');
      expect(store.firestore.dump(), saved);
    },
  );

  test('clearing and whitespace restore all saved entries', () {
    presenter.search('calm');
    expect(presenter.visibleDates, hasLength(2));
    for (final query in ['', '   ']) {
      presenter.search(query);
      expect(presenter.searching, isFalse);
      expect(presenter.visibleDates, [
        '2026-11-03',
        '2026-11-02',
        '2026-11-01',
      ]);
    }
  });

  test('date keys do not match content and clearing restores results', () {
    presenter.search('2026-11');
    expect(presenter.visibleDates, isEmpty);
    presenter.search('');
    expect(presenter.visibleDates, hasLength(3));
  });

  testWidgets(
    'editor saves content and rating; refreshed presenter reapplies query',
    (tester) async {
      presenter.search('calm');
      await openJournals(tester, memory, store);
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
      expect(find.text('Stress Level: not selected'), findsOneWidget);
      expect(await store.reloaded.loadStressRating('2026-11-01'), isNull);
      tester.widget<Slider>(find.byType(Slider)).onChanged!(8);
      await tester.pump();
      expect(find.text('Stress Level: 8 / 10'), findsOneWidget);
      await tester.enterText(fields.last, 'An energetic walk.');
      await tester.tap(find.byTooltip('Save and go back'));
      await tester.pumpAndSettle();
      expect(
        (await store.reloaded.loadAll())['2026-11-01'],
        'An energetic walk.',
      );
      expect(await store.reloaded.loadStressRating('2026-11-01'), 8);
      expect(find.text('An energetic walk.'), findsOneWidget);
      presenter.updateEntries(await store.loadAll());
      expect(presenter.searching, isTrue);
      expect(presenter.visibleDates, ['2026-11-02']);
      presenter.search('');
      expect(presenter.visibleDates, contains('2026-11-01'));
    },
  );

  testWidgets(
    'cancel preserves a result; deletion refreshes list and search data',
    (tester) async {
      presenter.search('busy');
      await openJournals(tester, memory, store);
      await tester.tap(find.byTooltip('Delete entry for 2026-11-03'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(await store.loadAll(), hasLength(3));
      await tester.tap(find.byTooltip('Delete entry for 2026-11-03'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      expect(find.text('A busy morning.'), findsNothing);
      expect(await store.reloaded.loadAll(), {
        '2026-11-01': 'A CALM walk after work.',
        '2026-11-02': 'Feeling calm and rested.',
      });
      presenter.updateEntries(await store.loadAll());
      expect(presenter.visibleDates, isEmpty);
      presenter.search('');
      expect(presenter.visibleDates, hasLength(2));
      expect(find.byType(ListTile), findsNWidgets(2));
    },
  );

  testWidgets('settings changes persist the result font and preserve entries', (
    tester,
  ) async {
    final saved = store.firestore.dump();
    await openJournals(tester, memory, store);
    await tester.tap(find.byTooltip('Journal settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(DropdownButton<JournalFont>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Serif').last);
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byType(ListTile), findsNWidgets(3));
    expect(
      tester.widget<Text>(find.text('A busy morning.')).style!.fontFamily,
      JournalFont.serif.family,
    );
    expect(store.firestore.dump(), saved);
  });

  testWidgets(
    'empty saved journal list and presenter support searching and clearing',
    (tester) async {
      await store.clearAll();
      presenter.updateEntries(await store.loadAll());
      await openJournals(tester, memory, store);
      expect(
        find.text('No journal entries yet. Tap + to start writing.'),
        findsOneWidget,
      );
      presenter.search('calm');
      expect(presenter.visibleDates, isEmpty);
      presenter.search('');
      expect(presenter.visibleDates, isEmpty);
      expect(await store.reloaded.loadAll(), isEmpty);
    },
  );

  testWidgets('date lookup opens a saved entry outside keyword results', (
    tester,
  ) async {
    final today = DateTime.now().toIso8601String().substring(0, 10);
    await store.saveEntry(today, 'Today was energetic.');
    presenter.updateEntries(await store.loadAll());
    presenter.search('calm');
    expect(presenter.visibleDates, isNot(contains(today)));
    await openJournals(tester, memory, store);
    await selectToday(tester);
    expect(
      tester.widget<TextField>(find.byType(TextField).last).controller!.text,
      'Today was energetic.',
    );
    await tester.tap(find.byTooltip('Save and go back'));
    await tester.pumpAndSettle();
    presenter.updateEntries(await store.loadAll());
    expect(presenter.visibleDates, isNot(contains(today)));
  });

  testWidgets(
    'date creation confirms before saving and refreshes search data',
    (tester) async {
      final today = DateTime.now().toIso8601String().substring(0, 10);
      presenter.search('new reflection');
      await openJournals(tester, memory, store);
      await selectToday(tester);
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
      expect(find.text('My new reflection.'), findsOneWidget);
      presenter.updateEntries(await store.loadAll());
      expect(presenter.visibleDates, [today]);
    },
  );

  testWidgets('New Entry creates and saves data that matches an active query', (
    tester,
  ) async {
    final today = DateTime.now().toIso8601String().substring(0, 10);
    presenter.search('new reflection');
    await openJournals(tester, memory, store);
    await tester.tap(find.text('New Entry'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextField>(find.byType(TextField).first).controller!.text,
      today,
    );
    await tester.enterText(find.byType(TextField).last, 'A new reflection.');
    await tester.tap(find.byTooltip('Save and go back'));
    await tester.pumpAndSettle();
    expect((await store.reloaded.loadAll())[today], 'A new reflection.');
    expect(find.text('A new reflection.'), findsOneWidget);
    presenter.updateEntries(await store.loadAll());
    expect(presenter.visibleDates, [today]);
  });
}
