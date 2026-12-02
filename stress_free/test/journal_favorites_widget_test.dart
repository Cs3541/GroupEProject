import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stress_free/models/journal_preferences_store.dart';
import 'package:stress_free/views/journal_screen.dart';

import 'support/memory_preferences.dart';
import 'support/test_journal_store.dart';

const entryDate = '2026-11-01';
final favoritesSection = find.byKey(const ValueKey('favorite-journals'));
final keywordField = find.widgetWithText(TextField, 'Search journal content');

Finder favoriteCard(String date) => find.byKey(ValueKey('favorite-$date'));

Finder favoriteAction(String tooltip) => find.byWidgetPredicate(
  (widget) => widget is IconButton && widget.tooltip == tooltip,
);

void main() {
  late MemoryPreferences preferences;
  late TestJournalStore store;

  setUp(() async {
    preferences = MemoryPreferences();
    store = TestJournalStore();
    await store.saveEntry(entryDate, 'Important reflection', stressRating: 7);
    await store.saveEntry('2026-11-02', 'A calm day');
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

  Future<void> openFavorite(
    WidgetTester tester, [
    String date = entryDate,
  ]) async {
    final title = find.descendant(
      of: favoriteCard(date),
      matching: find.text(date),
    );
    await tester.ensureVisible(title);
    await tester.tap(title);
    await tester.pumpAndSettle();
  }

  Future<void> saveAndReturn(WidgetTester tester) async {
    await tester.tap(find.byTooltip('Save and go back'));
    await tester.pumpAndSettle();
  }

  testWidgets(
    'legacy entry can be marked favorite and saved without losing content or rating',
    (tester) async {
      await openJournals(tester);
      expect(find.text('No favorite journals yet.'), findsOneWidget);
      await tester.tap(find.text(entryDate));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<IconButton>(favoriteAction('Add to favorites'))
            .isSelected,
        isFalse,
      );
      await tester.tap(favoriteAction('Add to favorites'));
      await tester.pump();
      expect(
        tester
            .widget<IconButton>(favoriteAction('Remove from favorites'))
            .isSelected,
        isTrue,
      );
      await saveAndReturn(tester);
      expect(favoriteCard(entryDate), findsOneWidget);
      expect(
        find.descendant(
          of: favoritesSection,
          matching: find.text('Important reflection'),
        ),
        findsOneWidget,
      );
      expect(await store.reloaded.loadFavorite(entryDate), isTrue);
      expect(
        (await store.reloaded.loadAll())[entryDate],
        'Important reflection',
      );
      expect(await store.reloaded.loadStressRating(entryDate), 7);
    },
  );

  testWidgets(
    'favorite section opens an entry outside search and preserves favorite during text and rating edits',
    (tester) async {
      await store.setFavorite(entryDate, true);
      await JournalPreferencesStore(preferences: preferences)
          .saveFont(JournalFont.serif);
      await openJournals(tester);
      await tester.enterText(keywordField, 'unmatched');
      tester.testTextInput.hide();
      await tester.pumpAndSettle();
      expect(
        find.text('No journal entries match your search.'),
        findsOneWidget,
      );
      expect(favoriteCard(entryDate), findsOneWidget);
      expect(
        tester
            .widget<Text>(
              find.descendant(
                of: favoriteCard(entryDate),
                matching: find.text(entryDate),
              ),
            )
            .style!
            .fontFamily,
        JournalFont.serif.family,
      );
      await openFavorite(tester);
      expect(favoriteAction('Remove from favorites'), findsOneWidget);
      expect(
        tester.widget<TextField>(find.byType(TextField).last).controller!.text,
        'Important reflection',
      );
      expect(
        tester.widget<TextField>(find.byType(TextField).last).style!.fontFamily,
        JournalFont.serif.family,
      );
      expect(find.text('Stress Level: 7 / 10'), findsOneWidget);
      await tester.enterText(find.byType(TextField).last, 'Favorite edited');
      tester.widget<Slider>(find.byType(Slider)).onChanged!(8);
      await tester.pump();
      await saveAndReturn(tester);
      expect(
        tester.widget<TextField>(keywordField).controller!.text,
        'unmatched',
      );
      expect(
        find.descendant(
          of: favoritesSection,
          matching: find.text('Favorite edited'),
        ),
        findsOneWidget,
      );
      expect(await store.reloaded.loadFavorite(entryDate), isTrue);
      expect((await store.reloaded.loadAll())[entryDate], 'Favorite edited');
      expect(await store.reloaded.loadStressRating(entryDate), 8);
    },
  );

  testWidgets(
    'editor removes a favorite and refreshes the list without deleting its entry',
    (tester) async {
      await store.setFavorite(entryDate, true);
      await openJournals(tester);
      await openFavorite(tester);
      await tester.tap(favoriteAction('Remove from favorites'));
      await tester.pump();
      expect(favoriteAction('Add to favorites'), findsOneWidget);
      await saveAndReturn(tester);
      expect(favoriteCard(entryDate), findsNothing);
      expect(find.text('No favorite journals yet.'), findsOneWidget);
      expect(find.text('Important reflection'), findsOneWidget);
      expect(await store.reloaded.loadFavorite(entryDate), isFalse);
      expect(await store.reloaded.loadStressRating(entryDate), 7);
    },
  );

  testWidgets('favorite section removes only the favorite flag immediately', (
    tester,
  ) async {
    await store.setFavorite(entryDate, true);
    final reference = store.firestore.doc(
      'users/${store.auth.currentUser!.uid}/journal_entries/$entryDate',
    );
    final original = (await reference.get()).data()!;
    await openJournals(tester);
    await tester.tap(find.byTooltip('Remove $entryDate from favorites'));
    await tester.pumpAndSettle();
    expect(favoriteCard(entryDate), findsNothing);
    expect(find.text('Important reflection'), findsOneWidget);
    expect((await reference.get()).data(), {...original, 'isFavorite': false});
  });

  testWidgets('deleting a favorite removes it from both journal lists', (
    tester,
  ) async {
    await store.setFavorite(entryDate, true);
    await openJournals(tester);
    await tester.tap(find.byTooltip('Delete entry for $entryDate'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(favoriteCard(entryDate), findsNothing);
    expect(find.text('Important reflection'), findsNothing);
    expect(find.text('No favorite journals yet.'), findsOneWidget);
    expect(await store.reloaded.loadFavorite(entryDate), isFalse);
    expect(await store.reloaded.loadAll(), {'2026-11-02': 'A calm day'});
    expect(await store.reloaded.loadStressRating(entryDate), isNull);
  });

  testWidgets('favorite persists after recreating both the store and screen', (
    tester,
  ) async {
    await openJournals(tester);
    await tester.tap(find.text(entryDate));
    await tester.pumpAndSettle();
    await tester.tap(favoriteAction('Add to favorites'));
    await saveAndReturn(tester);
    await tester.pumpWidget(const SizedBox());
    store = TestJournalStore(firestore: store.firestore, auth: store.auth);
    await openJournals(tester);
    expect(favoriteCard(entryDate), findsOneWidget);
    await openFavorite(tester);
    expect(
      tester
          .widget<IconButton>(favoriteAction('Remove from favorites'))
          .isSelected,
      isTrue,
    );
    await saveAndReturn(tester);
  });

  testWidgets(
    'new entry saves its favorite flag together with content and stress rating',
    (tester) async {
      final today = DateTime.now().toIso8601String().substring(0, 10);
      await openJournals(tester);
      await tester.tap(find.text('New Entry'));
      await tester.pumpAndSettle();
      await tester.tap(favoriteAction('Add to favorites'));
      await tester.enterText(
        find.byType(TextField).last,
        'New important entry',
      );
      tester.widget<Slider>(find.byType(Slider)).onChanged!(3);
      await tester.pump();
      await saveAndReturn(tester);
      expect(favoriteCard(today), findsOneWidget);
      expect(await store.reloaded.loadFavorite(today), isTrue);
      expect((await store.reloaded.loadAll())[today], 'New important entry');
      expect(await store.reloaded.loadStressRating(today), 3);
      await openFavorite(tester, today);
      expect(favoriteAction('Remove from favorites'), findsOneWidget);
      await saveAndReturn(tester);
    },
  );

  testWidgets(
    'clear journals removes favorites and retains the font preference',
    (tester) async {
      await store.setFavorite(entryDate, true);
      await JournalPreferencesStore(preferences: preferences)
          .saveFont(JournalFont.serif);
      await openJournals(tester);
      await tester.tap(find.byTooltip('Journal settings'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Clear All Journals'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('No favorite journals yet.'), findsOneWidget);
      expect(favoriteCard(entryDate), findsNothing);
      expect(await store.reloaded.loadAllFavoriteStatuses(), isEmpty);
      expect(
        await JournalPreferencesStore(preferences: preferences).loadFont(),
        JournalFont.serif,
      );
    },
  );

  testWidgets('failed removal keeps the favorite visible and permits retry', (
    tester,
  ) async {
    await store.setFavorite(entryDate, true);
    store.failFavoriteWrites = true;
    await openJournals(tester);
    await tester.tap(find.byTooltip('Remove $entryDate from favorites'));
    await tester.pumpAndSettle();
    expect(
      find.text('Could not remove favorite. Please try again.'),
      findsOneWidget,
    );
    expect(favoriteCard(entryDate), findsOneWidget);
    expect(await store.reloaded.loadFavorite(entryDate), isTrue);
    store.failFavoriteWrites = false;
    await tester.tap(find.byTooltip('Remove $entryDate from favorites'));
    await tester.pumpAndSettle();
    expect(favoriteCard(entryDate), findsNothing);
    expect(await store.reloaded.loadFavorite(entryDate), isFalse);
  });

  testWidgets(
    'favorite load failure preserves normal journals and has a working retry',
    (tester) async {
      await store.setFavorite(entryDate, true);
      store.failFavoriteReads = true;
      await openJournals(tester);
      expect(
        find.text('Could not load favorite journals. Please try again.'),
        findsOneWidget,
      );
      expect(find.text('Important reflection'), findsOneWidget);
      expect(favoriteCard(entryDate), findsNothing);
      store.failFavoriteReads = false;
      await tester.tap(find.text('Retry favorites'));
      await tester.pumpAndSettle();
      expect(favoriteCard(entryDate), findsOneWidget);
      expect(
        find.text('Could not load favorite journals. Please try again.'),
        findsNothing,
      );
    },
  );

  testWidgets(
    'failed editor favorite read cannot clear an existing favorite during a text save',
    (tester) async {
      await store.setFavorite(entryDate, true);
      await openJournals(tester);
      store.failFavoriteReads = true;
      await openFavorite(tester);
      expect(
        find.text('Could not load favorite status. Please try again.'),
        findsOneWidget,
      );
      expect(
        tester.widget<IconButton>(favoriteAction('Add to favorites')).onPressed,
        isNull,
      );
      await tester.enterText(
        find.byType(TextField).last,
        'Edited with unread favorite',
      );
      store.failFavoriteReads = false;
      await saveAndReturn(tester);
      expect(favoriteCard(entryDate), findsOneWidget);
      expect(await store.reloaded.loadFavorite(entryDate), isTrue);
      expect(
        (await store.reloaded.loadAll())[entryDate],
        'Edited with unread favorite',
      );
      expect(await store.reloaded.loadStressRating(entryDate), 7);
    },
  );
}
