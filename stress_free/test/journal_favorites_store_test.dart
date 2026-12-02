import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stress_free/models/journal_store.dart';

import 'support/test_journal_store.dart';

void main() {
  late FakeFirebaseFirestore firestore;
  late JournalTestAuth auth;
  late JournalStore store;

  setUp(() {
    firestore = FakeFirebaseFirestore();
    auth = JournalTestAuth();
    store = JournalStore(firestore: firestore, auth: auth);
  });

  DocumentReference<Map<String, dynamic>> entry(String date) => firestore
      .collection('users')
      .doc(auth.currentUser!.uid)
      .collection('journal_entries')
      .doc(date);

  test('missing and non-boolean favorite fields load as false', () async {
    await store.saveEntry('2026-11-01', 'Legacy entry', stressRating: 4);
    await entry('2026-11-02')
        .set({'content': 'Malformed flag', 'isFavorite': 'true'});
    await entry('2026-11-03').set({'content': 'Numeric flag', 'isFavorite': 1});
    expect(await store.loadFavorite('2026-11-01'), isFalse);
    expect(await store.loadFavorite('missing'), isFalse);
    expect(await store.loadAllFavoriteStatuses(), {
      '2026-11-01': false,
      '2026-11-02': false,
      '2026-11-03': false,
    });
    expect(
      (await entry('2026-11-01').get()).data()!.containsKey('isFavorite'),
      isFalse,
    );
  });

  test(
    'favorite and unfavorite update only the flag on the existing document',
    () async {
      await store.saveEntry(
        '2026-11-01',
        'Keep my reflection',
        stressRating: 7,
      );
      await entry('2026-11-01')
          .set({'teammateField': 'keep'}, SetOptions(merge: true));
      final original = (await entry('2026-11-01').get()).data()!;
      await store.setFavorite('2026-11-01', true);
      expect((await entry('2026-11-01').get()).data(), {
        ...original,
        'isFavorite': true,
      });
      expect(await store.loadFavorite('2026-11-01'), isTrue);
      await store.setFavorite('2026-11-01', false);
      expect((await entry('2026-11-01').get()).data(), {
        ...original,
        'isFavorite': false,
      });
      expect(await store.loadFavorite('2026-11-01'), isFalse);
    },
  );

  test(
    'favorite draft saves atomically with a new entry and survives a new store',
    () async {
      await store.saveEntry(
        '2026-11-01',
        'Important',
        stressRating: 3,
        isFavorite: true,
      );
      final reloaded = JournalStore(firestore: firestore, auth: auth);
      expect(await reloaded.loadFavorite('2026-11-01'), isTrue);
      expect(await reloaded.loadAllFavoriteStatuses(), {'2026-11-01': true});
      expect(await reloaded.loadAll(), {'2026-11-01': 'Important'});
      expect(await reloaded.loadStressRating('2026-11-01'), 3);
      expect((await entry('2026-11-01').get()).data()!['date'], '2026-11-01');
    },
  );

  test('normal text and rating saves preserve favorites and explicit false removes them', () async {
    await store.saveEntry(
      '2026-11-01',
      'Original',
      stressRating: 7,
      isFavorite: true,
    );
    await store.saveEntry('2026-11-01', 'Edited');
    expect(await store.loadFavorite('2026-11-01'), isTrue);
    expect(await store.loadStressRating('2026-11-01'), 7);
    await store.saveEntry('2026-11-01', 'Edited again', stressRating: 9);
    expect(await store.loadFavorite('2026-11-01'), isTrue);
    await store.saveEntry('2026-11-01', 'Edited again', isFavorite: false);
    expect(await store.loadFavorite('2026-11-01'), isFalse);
    expect(await store.loadAll(), {'2026-11-01': 'Edited again'});
    expect(await store.loadStressRating('2026-11-01'), 9);
  });

  test('entry deletion and clearAll remove favorites without touching affirmation favorites', () async {
    await store.saveEntry('2026-11-01', 'First', isFavorite: true);
    await store.saveEntry('2026-11-02', 'Second', isFavorite: true);
    final affirmation = firestore
        .collection('users')
        .doc(auth.currentUser!.uid)
        .collection('favorites')
        .doc('affirmation');
    await affirmation.set({'text': 'Keep affirmation'});
    await store.deleteEntry('2026-11-01');
    expect(await store.loadFavorite('2026-11-01'), isFalse);
    expect(await store.loadAllFavoriteStatuses(), {'2026-11-02': true});
    await store.clearAll();
    expect(await store.loadAllFavoriteStatuses(), isEmpty);
    expect(await store.loadAll(), isEmpty);
    expect((await affirmation.get()).data(), {'text': 'Keep affirmation'});
  });

  test('favorite reads and writes stay isolated between users including session changes', () async {
    final other = JournalStore(
      firestore: firestore,
      auth: JournalTestAuth(uid: 'other-user'),
    );
    await store.saveEntry(
      '2026-11-01',
      'First user',
      stressRating: 7,
      isFavorite: true,
    );
    await other.saveEntry('2026-11-01', 'Other user', stressRating: 2);
    expect(await other.loadFavorite('2026-11-01'), isFalse);
    await other.setFavorite('2026-11-01', true);
    await store.setFavorite('2026-11-01', false);
    expect(await other.loadFavorite('2026-11-01'), isTrue);
    expect(await store.loadFavorite('2026-11-01'), isFalse);
    auth.currentUser = JournalTestUser('other-user');
    expect(await store.loadAllFavoriteStatuses(), {'2026-11-01': true});
    await store.setFavorite('2026-11-01', false);
    expect(await other.loadFavorite('2026-11-01'), isFalse);
    expect(await other.loadAll(), {'2026-11-01': 'Other user'});
    expect(await other.loadStressRating('2026-11-01'), 2);
  });

  test(
    'signed-out favorite access fails without modifying journal data',
    () async {
      await store.saveEntry('2026-11-01', 'Private', isFavorite: true);
      final original = firestore.dump();
      final signedOut = JournalStore(
        firestore: firestore,
        auth: JournalTestAuth(uid: null),
      );
      await expectLater(signedOut.loadFavorite('2026-11-01'), throwsStateError);
      await expectLater(signedOut.loadAllFavoriteStatuses(), throwsStateError);
      await expectLater(
        signedOut.setFavorite('2026-11-01', false),
        throwsStateError,
      );
      await expectLater(
        signedOut.saveEntry('2026-11-01', 'Changed', isFavorite: false),
        throwsStateError,
      );
      expect(firestore.dump(), original);
    },
  );

  test('a stale favorite update cannot recreate a deleted entry', () async {
    await store.saveEntry('2026-11-01', 'Delete', isFavorite: true);
    await store.deleteEntry('2026-11-01');
    await expectLater(
      store.setFavorite('2026-11-01', false),
      throwsA(isA<FirebaseException>()),
    );
    expect((await entry('2026-11-01').get()).exists, isFalse);
    expect(await store.loadAllFavoriteStatuses(), isEmpty);
  });
}
