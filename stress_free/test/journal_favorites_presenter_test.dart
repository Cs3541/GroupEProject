import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:stress_free/presenters/journal_favorite_presenter.dart';
import 'package:stress_free/presenters/journal_favorites_presenter.dart';

import 'support/test_journal_store.dart';

void main() {
  late TestJournalStore store;

  setUp(() async {
    store = TestJournalStore();
    await store.saveEntry(
      '2026-11-01',
      'Important',
      stressRating: 7,
      isFavorite: true,
    );
    await store.saveEntry('2026-11-02', 'Ordinary');
    await store.saveEntry('2026-11-03', 'Also important', isFavorite: true);
  });

  test(
    'favorite dates select existing entries in newest-first order',
    () async {
      final presenter = JournalFavoritesPresenter(store: store);
      addTearDown(presenter.dispose);
      await presenter.load();
      expect(presenter.datesFor(await store.loadAll()), [
        '2026-11-03',
        '2026-11-01',
      ]);
      expect(presenter.datesFor({'2026-11-01': 'Filtered content'}), [
        '2026-11-01',
      ]);
      await store.deleteEntry('2026-11-01');
      // The content snapshot also excludes deleted or metadata-only documents.
      expect(presenter.datesFor(await store.loadAll()), ['2026-11-03']);
    },
  );

  test(
    'failed favorite refresh clears stale results and permits retry',
    () async {
      final presenter = JournalFavoritesPresenter(store: store);
      addTearDown(presenter.dispose);
      await presenter.load();
      store.failFavoriteReads = true;
      await presenter.load();
      expect(presenter.message, contains('Could not load'));
      expect(presenter.datesFor(await store.loadAll()), isEmpty);
      store.failFavoriteReads = false;
      await presenter.load();
      expect(presenter.message, isNull);
      expect(presenter.datesFor(await store.loadAll()), hasLength(2));
    },
  );

  test(
    'removing a favorite updates the list while preserving text and rating',
    () async {
      final presenter = JournalFavoritesPresenter(store: store);
      addTearDown(presenter.dispose);
      await presenter.load();
      final entries = await store.loadAll();
      await presenter.remove('2026-11-01');
      expect(presenter.datesFor(entries), ['2026-11-03']);
      expect(await store.loadFavorite('2026-11-01'), isFalse);
      expect(await store.loadAll(), entries);
      expect(await store.loadStressRating('2026-11-01'), 7);
      expect(presenter.removing('2026-11-01'), isFalse);
    },
  );

  test('delayed removal ignores duplicates and failure preserves favorite for retry', () async {
    final presenter = JournalFavoritesPresenter(store: store);
    addTearDown(presenter.dispose);
    await presenter.load();
    final completion = Completer<void>();
    store.favoriteWriteDelay = completion.future;
    store.failFavoriteWrites = true;
    final pending = presenter.remove('2026-11-01');
    expect(presenter.removing('2026-11-01'), isTrue);
    await presenter.remove('2026-11-01');
    expect(store.favoriteWrites, 0);
    completion.complete();
    await pending;
    expect(presenter.message, contains('Could not remove'));
    expect(presenter.datesFor(await store.loadAll()), contains('2026-11-01'));
    expect(presenter.removing('2026-11-01'), isFalse);
    store.failFavoriteWrites = false;
    await presenter.remove('2026-11-01');
    expect(presenter.message, isNull);
    expect(store.favoriteWrites, 1);
    expect(
      presenter.datesFor(await store.loadAll()),
      isNot(contains('2026-11-01')),
    );
  });

  test('finishing a removal after disposal does not publish state', () async {
    final presenter = JournalFavoritesPresenter(store: store);
    await presenter.load();
    final completion = Completer<void>();
    store.favoriteWriteDelay = completion.future;
    var notifications = 0;
    presenter.addListener(() => notifications++);
    final pending = presenter.remove('2026-11-01');
    expect(notifications, 1);
    presenter.dispose();
    completion.complete();
    await pending;
    expect(notifications, 1);
  });

  test(
    'editor loads existing status and omits an untouched flag from saves',
    () async {
      final presenter = JournalFavoritePresenter(store: store);
      addTearDown(presenter.dispose);
      await presenter.load('2026-11-01');
      expect(presenter.isFavorite, isTrue);
      expect(presenter.valueForSave, isNull);
      presenter.toggle();
      expect(presenter.isFavorite, isFalse);
      expect(presenter.valueForSave, isFalse);
      presenter.toggle();
      expect(presenter.valueForSave, isTrue);
      // Draft changes do not overwrite the saved entry before editor Save.
      expect(await store.reloaded.loadFavorite('2026-11-01'), isTrue);
    },
  );

  test('legacy editor entry starts unfavorited and can be marked', () async {
    final presenter = JournalFavoritePresenter(store: store);
    addTearDown(presenter.dispose);
    await presenter.load('2026-11-02');
    expect(presenter.isFavorite, isFalse);
    expect(presenter.canToggle, isTrue);
    expect(presenter.valueForSave, isNull);
    presenter.toggle();
    expect(presenter.valueForSave, isTrue);
  });

  test('editor cannot change an unverified favorite while loading', () async {
    final presenter = JournalFavoritePresenter(store: store);
    addTearDown(presenter.dispose);
    final completion = Completer<void>();
    store.favoriteReadDelay = completion.future;
    final loading = presenter.load('2026-11-01');
    expect(presenter.loading, isTrue);
    expect(presenter.canToggle, isFalse);
    presenter.toggle();
    expect(presenter.valueForSave, isNull);
    completion.complete();
    await loading;
    expect(presenter.loading, isFalse);
    expect(presenter.isFavorite, isTrue);
  });

  test('editor favorite load failure leaves the saved flag untouched and can retry', () async {
    final presenter = JournalFavoritePresenter(store: store);
    addTearDown(presenter.dispose);
    store.failFavoriteReads = true;
    await presenter.load('2026-11-01');
    expect(presenter.message, contains('Could not load'));
    expect(presenter.canToggle, isFalse);
    presenter.toggle();
    expect(presenter.valueForSave, isNull);
    store.failFavoriteReads = false;
    await presenter.load('2026-11-01');
    expect(presenter.message, isNull);
    expect(presenter.canToggle, isTrue);
    expect(presenter.isFavorite, isTrue);
  });

  test(
    'finishing an editor load after disposal does not publish state',
    () async {
      final presenter = JournalFavoritePresenter(store: store);
      final completion = Completer<void>();
      store.favoriteReadDelay = completion.future;
      var notifications = 0;
      presenter.addListener(() => notifications++);
      final loading = presenter.load('2026-11-01');
      expect(notifications, 1);
      presenter.dispose();
      completion.complete();
      await loading;
      expect(notifications, 1);
    },
  );
}
