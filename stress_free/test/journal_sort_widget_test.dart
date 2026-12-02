import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stress_free/models/journal_preferences_store.dart';
import 'package:stress_free/presenters/journal_search_presenter.dart';
import 'package:stress_free/views/journal_screen.dart';

import 'support/memory_preferences.dart';
import 'support/test_journal_store.dart';

final sortControl = find.byKey(const ValueKey('journal-sort-order'));
final keywordField = find.widgetWithText(TextField, 'Search journal content');

List<String> entryOrder(WidgetTester tester) => tester
    .widgetList<ListTile>(find.byType(ListTile))
    .where((tile) => tile.leading == null)
    .map((tile) => (tile.title! as Text).data!)
    .toList();

Future<void> chooseSort(WidgetTester tester, JournalSortOrder order) async {
  await tester.tap(sortControl);
  await tester.pumpAndSettle();
  await tester.tap(find.text(order.label).last);
  await tester.pumpAndSettle();
}

Future<void> search(WidgetTester tester, String query) async {
  await tester.enterText(keywordField, query);
  tester.testTextInput.hide();
  await tester.pumpAndSettle();
}

void main() {
  late TestJournalStore store;
  late MemoryPreferences preferences;

  setUp(() async {
    store = TestJournalStore();
    preferences = MemoryPreferences();
    // Creation order differs from journal-date order.
    await store.saveEntry('2027-01-01', 'The newest calm moment');
    await store.saveEntry('2026-01-02', 'A calm reflection', stressRating: 7);
    await store.saveEntry('2026-05-10', 'A busy day');
    await store.saveEntry('2025-12-31', 'The oldest calm moment');
  });

  Future<void> openJournals(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1000, 1200);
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

  testWidgets(
    'newest is the default and switching both ways changes only displayed order',
    (tester) async {
      final saved = store.firestore.dump();
      await openJournals(tester);
      expect(
        tester.widget<DropdownButton<JournalSortOrder>>(sortControl).value,
        JournalSortOrder.newestFirst,
      );
      expect(entryOrder(tester), [
        '2027-01-01',
        '2026-05-10',
        '2026-01-02',
        '2025-12-31',
      ]);
      await chooseSort(tester, JournalSortOrder.oldestFirst);
      expect(entryOrder(tester), [
        '2025-12-31',
        '2026-01-02',
        '2026-05-10',
        '2027-01-01',
      ]);
      expect(store.firestore.dump(), saved);
      await chooseSort(tester, JournalSortOrder.newestFirst);
      expect(entryOrder(tester), [
        '2027-01-01',
        '2026-05-10',
        '2026-01-02',
        '2025-12-31',
      ]);
      expect(store.firestore.dump(), saved);
    },
  );

  testWidgets(
    'search results use the selected order and clearing restores the sorted full list',
    (tester) async {
      final saved = store.firestore.dump();
      await openJournals(tester);
      await chooseSort(tester, JournalSortOrder.oldestFirst);
      await search(tester, ' CaLm ');
      expect(entryOrder(tester), ['2025-12-31', '2026-01-02', '2027-01-01']);
      await chooseSort(tester, JournalSortOrder.newestFirst);
      expect(entryOrder(tester), ['2027-01-01', '2026-01-02', '2025-12-31']);
      expect(tester.widget<TextField>(keywordField).controller!.text, ' CaLm ');
      await tester.tap(find.byTooltip('Clear search'));
      await tester.pumpAndSettle();
      expect(entryOrder(tester), [
        '2027-01-01',
        '2026-05-10',
        '2026-01-02',
        '2025-12-31',
      ]);
      expect(store.firestore.dump(), saved);
    },
  );

  testWidgets(
    'editing refreshes search results while retaining oldest-first sorting',
    (tester) async {
      await openJournals(tester);
      await chooseSort(tester, JournalSortOrder.oldestFirst);
      await search(tester, 'calm');
      await tester.tap(find.text('2026-01-02'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byType(TextField).last,
        'An energetic reflection',
      );
      await tester.tap(find.byTooltip('Save and go back'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<DropdownButton<JournalSortOrder>>(sortControl).value,
        JournalSortOrder.oldestFirst,
      );
      expect(tester.widget<TextField>(keywordField).controller!.text, 'calm');
      expect(entryOrder(tester), ['2025-12-31', '2027-01-01']);
      expect(
        (await store.reloaded.loadAll())['2026-01-02'],
        'An energetic reflection',
      );
      expect(await store.reloaded.loadStressRating('2026-01-02'), 7);
      await tester.tap(find.byTooltip('Clear search'));
      await tester.pumpAndSettle();
      expect(entryOrder(tester), [
        '2025-12-31',
        '2026-01-02',
        '2026-05-10',
        '2027-01-01',
      ]);
    },
  );

  testWidgets(
    'favorites remain accessible and refresh correctly alongside oldest-first entries',
    (tester) async {
      await store.setFavorite('2025-12-31', true);
      await store.setFavorite('2027-01-01', true);
      final saved = store.firestore.dump();
      await openJournals(tester);
      await chooseSort(tester, JournalSortOrder.oldestFirst);
      expect(entryOrder(tester), [
        '2025-12-31',
        '2026-01-02',
        '2026-05-10',
        '2027-01-01',
      ]);
      final favorites = find.byKey(const ValueKey('favorite-journals'));
      expect(
        tester
            .widgetList<ListTile>(
              find.descendant(of: favorites, matching: find.byType(ListTile)),
            )
            .map((tile) => (tile.title! as Text).data),
        ['2027-01-01', '2025-12-31'],
      );
      expect(store.firestore.dump(), saved);
      final favorite = find.byKey(const ValueKey('favorite-2025-12-31'));
      await tester.tap(
        find.descendant(of: favorite, matching: find.text('2025-12-31')),
      );
      await tester.pumpAndSettle();
      expect(find.byTooltip('Remove from favorites'), findsOneWidget);
      await tester.tap(find.byTooltip('Save and go back'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<DropdownButton<JournalSortOrder>>(sortControl).value,
        JournalSortOrder.oldestFirst,
      );
      expect(await store.reloaded.loadFavorite('2025-12-31'), isTrue);
      await tester.tap(find.byTooltip('Remove 2025-12-31 from favorites'));
      await tester.pumpAndSettle();
      expect(favorite, findsNothing);
      expect(entryOrder(tester), [
        '2025-12-31',
        '2026-01-02',
        '2026-05-10',
        '2027-01-01',
      ]);
    },
  );

  testWidgets('oldest-first sorting includes entries beyond the newest ten', (
    tester,
  ) async {
    await store.clearAll();
    for (var day = 1; day <= 12; day++) {
      await store.saveEntry(
        '2026-11-${day.toString().padLeft(2, '0')}',
        'Reflection $day',
      );
    }
    final saved = store.firestore.dump();
    await openJournals(tester);
    expect(entryOrder(tester).first, '2026-11-12');
    await chooseSort(tester, JournalSortOrder.oldestFirst);
    expect(entryOrder(tester).first, '2026-11-01');
    await tester.scrollUntilVisible(
      find.text('2026-11-12'),
      400,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Reflection 12'), findsOneWidget);
    expect(store.firestore.dump(), saved);
  });

  testWidgets(
    'empty states remain appropriate in either sort order and while searching',
    (tester) async {
      await store.clearAll();
      final saved = store.firestore.dump();
      await openJournals(tester);
      expect(
        find.text('No journal entries yet. Tap + to start writing.'),
        findsOneWidget,
      );
      await chooseSort(tester, JournalSortOrder.oldestFirst);
      expect(
        find.text('No journal entries yet. Tap + to start writing.'),
        findsOneWidget,
      );
      await search(tester, 'calm');
      expect(
        find.text('No journal entries match your search.'),
        findsOneWidget,
      );
      expect(find.text('No favorite journals yet.'), findsOneWidget);
      expect(store.firestore.dump(), saved);
    },
  );
}
