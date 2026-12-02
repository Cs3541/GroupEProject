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

  test(
    'entries persist by user and date; text updates retain optional ratings',
    () async {
      await store.saveEntry('2026-11-01', 'Original', stressRating: 8);
      await store.saveEntry('2026-11-01', 'Edited');
      await store.saveEntry('2026-11-02', 'No rating');

      final reloaded = JournalStore(firestore: firestore, auth: auth);
      expect(await reloaded.loadAll(), {
        '2026-11-01': 'Edited',
        '2026-11-02': 'No rating',
      });
      expect(await reloaded.loadAllStressRatings(), {'2026-11-01': 8});
      expect(await reloaded.loadStressRating('2026-11-01'), 8);
      expect(await reloaded.loadStressRating('2026-11-02'), isNull);
      expect(await reloaded.loadStressRating('missing'), isNull);

      final documents = await firestore
          .collection('users')
          .doc(auth.currentUser!.uid)
          .collection('journal_entries')
          .get();
      expect(documents.docs, hasLength(2));
      final saved = documents.docs
          .singleWhere((doc) => doc.id == '2026-11-01')
          .data();
      expect(saved['date'], '2026-11-01');
      expect(saved['content'], 'Edited');
      expect(saved['updatedAt'], isA<Timestamp>());
    },
  );

  test(
    'deleting one date removes its rating and preserves other entries',
    () async {
      await store.saveEntry('2026-11-01', 'Delete', stressRating: 0);
      await store.saveEntry('2026-11-02', 'Keep', stressRating: 10);
      await store.deleteEntry('2026-11-01');
      expect(await store.loadAll(), {'2026-11-02': 'Keep'});
      expect(await store.loadAllStressRatings(), {'2026-11-02': 10});
      expect(await store.loadStressRating('2026-11-01'), isNull);
    },
  );

  test(
    'clearAll deletes multiple batches for only the signed-in user',
    () async {
      final other = JournalStore(
        firestore: firestore,
        auth: JournalTestAuth(uid: 'other-user'),
      );
      await other.saveEntry('2026-11-01', 'Other user', stressRating: 4);
      // More than the production batch size of 200, using valid date keys.
      for (var day = 0; day < 201; day++) {
        final date = DateTime(2026, 1, 1).add(Duration(days: day));
        await store.saveEntry(
          date.toIso8601String().substring(0, 10),
          'Entry $day',
          stressRating: 5,
        );
      }
      expect(await store.loadAll(), hasLength(201));
      expect(await other.loadAll(), {'2026-11-01': 'Other user'});
      await store.clearAll();
      expect(await store.loadAll(), isEmpty);
      expect(await store.loadAllStressRatings(), isEmpty);
      expect(await other.loadAll(), {'2026-11-01': 'Other user'});
      expect(await other.loadStressRating('2026-11-01'), 4);
      await store.clearAll();
      expect(await store.loadAll(), isEmpty);
    },
  );

  test(
    'invalid ratings fail before writing and malformed fields are ignored',
    () async {
      await store.saveEntry('2026-11-01', 'Keep', stressRating: 6);
      for (final rating in [-1, 11]) {
        await expectLater(
          store.saveEntry('2026-11-01', 'Invalid', stressRating: rating),
          throwsRangeError,
        );
      }
      final journals = firestore
          .collection('users')
          .doc(auth.currentUser!.uid)
          .collection('journal_entries');
      await journals.doc('2026-11-02').set({'content': 42, 'stressRating': 11});
      await journals.doc('2026-11-03').set({
        'content': 'Text',
        'stressRating': '5',
      });
      await journals.doc('2026-11-04').set({'stressRating': -1});
      expect(await store.loadAll(), {
        '2026-11-01': 'Keep',
        '2026-11-03': 'Text',
      });
      expect(await store.loadAllStressRatings(), {'2026-11-01': 6});
      expect(await store.loadStressRating('2026-11-02'), isNull);
      expect(await store.loadStressRating('2026-11-03'), isNull);
      expect(await store.loadStressRating('2026-11-04'), isNull);
    },
  );

  test(
    'signed-out access fails without reading or changing saved journals',
    () async {
      await store.saveEntry('2026-11-01', 'Private entry');
      final signedOut = JournalStore(
        firestore: firestore,
        auth: JournalTestAuth(uid: null),
      );
      await expectLater(signedOut.loadAll(), throwsStateError);
      await expectLater(signedOut.loadAllStressRatings(), throwsStateError);
      await expectLater(
        signedOut.loadStressRating('2026-11-01'),
        throwsStateError,
      );
      await expectLater(
        signedOut.saveEntry('2026-11-01', 'Changed'),
        throwsStateError,
      );
      await expectLater(signedOut.deleteEntry('2026-11-01'), throwsStateError);
      await expectLater(signedOut.clearAll(), throwsStateError);
      expect(await store.loadAll(), {'2026-11-01': 'Private entry'});
    },
  );
}
