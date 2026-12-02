import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stress_free/models/journal_store.dart';

class JournalTestUser extends Fake implements User {
  JournalTestUser(this.uid);

  @override
  final String uid;
}

class JournalTestAuth extends Fake implements FirebaseAuth {
  JournalTestAuth({String? uid = 'journal-test-user'})
    : currentUser = uid == null ? null : JournalTestUser(uid);

  @override
  User? currentUser;
}

/// Uses the production Firestore store with an in-memory backend and signed-in
/// user. Only timing and failures are controlled here; persistence, document
/// paths, merges, ratings and batched deletion still run in JournalStore.
class TestJournalStore extends JournalStore {
  TestJournalStore({FakeFirebaseFirestore? firestore, JournalTestAuth? auth})
    : this._(firestore ?? FakeFirebaseFirestore(), auth ?? JournalTestAuth());

  TestJournalStore._(this.firestore, this.auth)
    : super(firestore: firestore, auth: auth);

  final FakeFirebaseFirestore firestore;
  final JournalTestAuth auth;

  JournalStore get reloaded => JournalStore(firestore: firestore, auth: auth);

  bool failReads = false;
  bool failDeletion = false;
  bool failRatingReads = false;
  Future<void>? ratingReadDelay;
  bool failEntryDeletion = false;
  Future<void>? entryDeletionDelay;
  int entryDeletionAttempts = 0;
  Future<void>? readDelay;
  Future<void>? deletionDelay;
  int deletions = 0;
  bool failFavoriteReads = false;
  bool failFavoriteWrites = false;
  Future<void>? favoriteReadDelay;
  Future<void>? favoriteWriteDelay;
  int favoriteWrites = 0;

  @override
  Future<int?> loadStressRating(String date) async {
    await ratingReadDelay;
    if (failRatingReads) throw StateError('rating read failed');
    return super.loadStressRating(date);
  }

  @override
  Future<void> deleteEntry(String date) async {
    entryDeletionAttempts++;
    await entryDeletionDelay;
    if (failEntryDeletion) throw StateError('entry deletion failed');
    return super.deleteEntry(date);
  }

  Future<void> _readFavorites() async {
    await favoriteReadDelay;
    if (failFavoriteReads) throw StateError('favorite read failed');
  }

  @override
  Future<bool> loadFavorite(String date) async {
    await _readFavorites();
    return super.loadFavorite(date);
  }

  @override
  Future<Map<String, bool>> loadAllFavoriteStatuses() async {
    await _readFavorites();
    return super.loadAllFavoriteStatuses();
  }

  @override
  Future<void> setFavorite(String date, bool isFavorite) async {
    await favoriteWriteDelay;
    if (failFavoriteWrites) throw StateError('favorite write failed');
    await super.setFavorite(date, isFavorite);
    favoriteWrites++;
  }

  @override
  Future<Map<String, String>> loadAll() async {
    await readDelay;
    if (failReads) throw StateError('journal read failed');
    return super.loadAll();
  }

  @override
  Future<void> clearAll() async {
    await deletionDelay;
    if (failDeletion) throw StateError('journal deletion failed');
    await super.clearAll();
    deletions++;
  }
}
