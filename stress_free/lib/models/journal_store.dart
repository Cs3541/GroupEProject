import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

//Stores journals and optional 0–10 stress ratings in Cloud Firestore.
//Firebase must be initialized and a user must be signed in before calling
// these methods.

class JournalStore {
  JournalStore({FirebaseFirestore? firestore, FirebaseAuth? auth})
    : _firestore = firestore ?? FirebaseFirestore.instance,
      _auth = auth ?? FirebaseAuth.instance;

  final FirebaseFirestore _firestore;
  final FirebaseAuth _auth;

  CollectionReference<Map<String, dynamic>> get _journals {
    final user = _auth.currentUser;
    if (user == null) {
      throw StateError(
        'No Firebase user is signed in. Sign in before opening the journal.',
      );
    }

    return _firestore
        .collection('users')
        .doc(user.uid)
        .collection('journal_entries');
  }

  ///Reads all journal text, using each document's date as the map key.
  Future<Map<String, String>> loadAll() async {
    final snapshot = await _journals.get();
    final entries = <String, String>{};

    for (final document in snapshot.docs) {
      final content = document.data()['content'];
      if (content is String) {
        entries[document.id] = content;
      }
    }

    return entries;
  }

  /// Returns whether a non-empty journal entry exists for the given date.
  Future<bool> hasEntryForDate(String date) async {
    final document = await _journals.doc(date).get();
    final content = document.data()?['content'];
    return content is String && content.trim().isNotEmpty;
  }

  //Reads ratings for all dates that have valid rating.
  // Journals without a rating are not assigned a default value.
  Future<Map<String, int>> loadAllStressRatings() async {
    final snapshot = await _journals.get();
    final ratings = <String, int>{};

    for (final document in snapshot.docs) {
      final rating = document.data()['stressRating'];
      if (rating is int && rating >= 0 && rating <= 10) {
        ratings[document.id] = rating;
      }
    }

    return ratings;
  }

  /// Returns one day's rating, or null if that day has no saved rating.
  Future<int?> loadStressRating(String date) async {
    final document = await _journals.doc(date).get();
    final rating = document.data()?['stressRating'];
    return rating is int && rating >= 0 && rating <= 10 ? rating : null;
  }

  /// Reads stored flags; legacy entries without the field are not favorites.
  Future<Map<String, bool>> loadAllFavoriteStatuses() async {
    final snapshot = await _journals.get();
    return {
      for (final document in snapshot.docs)
        document.id: document.data()['isFavorite'] == true,
    };
  }

  Future<bool> loadFavorite(String date) async {
    final document = await _journals.doc(date).get();
    return document.data()?['isFavorite'] == true;
  }

  /// Changes only the flag on an existing entry, preserving all other fields.
  /// update also prevents a deleted entry from being recreated by a stale list.
  Future<void> setFavorite(String date, bool isFavorite) async {
    await _journals.doc(date).update({'isFavorite': isFavorite});
  }

  /// Creates or updates the entry for a date.

  Future<void> saveEntry(
    String date,
    String content, {
    int? stressRating,
    bool? isFavorite,
  }) async {
    if (stressRating != null && (stressRating < 0 || stressRating > 10)) {
      throw RangeError.range(stressRating, 0, 10, 'stressRating');
    }

    final data = <String, dynamic>{
      'date': date,
      'content': content,
      'updatedAt': FieldValue.serverTimestamp(),
    };

    if (stressRating != null) {
      data['stressRating'] = stressRating;
    }

    if (isFavorite != null) {
      data['isFavorite'] = isFavorite;
    }

    await _journals.doc(date).set(data, SetOptions(merge: true));
  }

  // Deletes the entire day's document, including its optional rating.
  Future<void> deleteEntry(String date) async {
    await _journals.doc(date).delete();
  }

  // Deletes the signed-in user's journals
  Future<void> clearAll() async {
    final journals = _journals;

    while (true) {
      final snapshot = await journals.limit(200).get();
      if (snapshot.docs.isEmpty) return;

      final batch = _firestore.batch();
      for (final document in snapshot.docs) {
        batch.delete(document.reference);
      }
      await batch.commit();
    }
  }
}
