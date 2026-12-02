import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

class PlantState {
  PlantState({
    required this.affirmationDone,
    required this.journalDone,
    required this.wateredToday,
    required this.missedDays,
    required this.daysAlive,
    required this.lastChecked,
  });

  final bool affirmationDone;
  final bool journalDone;
  final bool wateredToday;
  final int missedDays;
  final int daysAlive;
  final DateTime lastChecked;
}

class PlantStateStore {
  PlantStateStore({FirebaseFirestore? firestore, FirebaseAuth? auth})
    : _firestore = firestore ?? FirebaseFirestore.instance,
      _auth = auth ?? FirebaseAuth.instance;

  final FirebaseFirestore _firestore;
  final FirebaseAuth _auth;

  DocumentReference<Map<String, dynamic>> get _document {
    final user = _auth.currentUser;
    if (user == null) {
      throw StateError(
        'No Firebase user is signed in. Sign in before using plant care.',
      );
    }

    return _firestore
        .collection('users')
        .doc(user.uid)
        .collection('settings')
        .doc('plant');
  }

  Future<PlantState?> load() async {
    final document = await _document.get();
    if (!document.exists) return null;

    final data = document.data();
    if (data == null) return null;

    final lastChecked = data['lastChecked'];
    return PlantState(
      affirmationDone: data['affirmationDone'] == true,
      journalDone: data['journalDone'] == true,
      wateredToday: data['wateredToday'] == true,
      missedDays: (data['missedDays'] is int)
          ? (data['missedDays'] as int).clamp(0, 4).toInt()
          : 2,
      daysAlive: (data['daysAlive'] is int)
          ? (data['daysAlive'] as int).clamp(1, 2147483647).toInt()
          : 1,
      lastChecked: lastChecked is Timestamp
          ? _dateOnly(lastChecked.toDate())
          : _dateOnly(DateTime.now()),
    );
  }

  Future<void> save(PlantState state) async {
    await _document.set({
      'affirmationDone': state.affirmationDone,
      'journalDone': state.journalDone,
      'wateredToday': state.wateredToday,
      'missedDays': state.missedDays,
      'daysAlive': state.daysAlive,
      'lastChecked': Timestamp.fromDate(state.lastChecked),
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }
}

DateTime _dateOnly(DateTime date) {
  return DateTime(date.year, date.month, date.day);
}
