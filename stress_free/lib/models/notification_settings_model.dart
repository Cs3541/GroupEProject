import 'package:cloud_firestore/cloud_firestore.dart';

class NotificationSettingsModel {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  bool isNotificationsEnabled;
  int notificationRate;
  bool isFavoritesOnly;

  List<String> selectedCategories;

  static const List<String> availableCategories = [
    'Motivation',
    'Self-love',
    'Confidence',
    'Peace',
    'Success',
  ];

  static const List<int> availableRates = [
    15,
    30,
    60,
    180,
    480,
    1440,
  ];

  NotificationSettingsModel({
    this.isNotificationsEnabled = true,
    this.notificationRate = 60,
    this.isFavoritesOnly = false,
    List<String>? selectedCategories,
  }) : selectedCategories =
            selectedCategories ?? List.from(availableCategories);

  Future<void> loadSettings(String uid) async {
    final doc = await _firestore
        .collection('users')
        .doc(uid)
        .collection('settings')
        .doc('notifications')
        .get();

    if (!doc.exists) return;

    final data = doc.data()!;

    isNotificationsEnabled =
        data['isNotificationsEnabled'] ?? true;

    notificationRate = data['notificationRate'] ?? 60;

    isFavoritesOnly = data['isFavoritesOnly'] ?? false;

    // Load the new list format.
    if (data['selectedCategories'] != null) {
      selectedCategories =
          List<String>.from(data['selectedCategories']);
    } else {
      // Backwards compatibility with your previous Firestore format.
      selectedCategories = [];

      if (data['isMotivation'] ?? true) {
        selectedCategories.add('Motivation');
      }
      if (data['isSelfLove'] ?? true) {
        selectedCategories.add('Self-love');
      }
      if (data['isConfidence'] ?? true) {
        selectedCategories.add('Confidence');
      }
      if (data['isPeace'] ?? true) {
        selectedCategories.add('Peace');
      }
      if (data['isSuccess'] ?? true) {
        selectedCategories.add('Success');
      }
    }
  }

  Future<void> saveSettings(String uid) async {
    await _firestore
        .collection('users')
        .doc(uid)
        .collection('settings')
        .doc('notifications')
        .set({
      'isNotificationsEnabled': isNotificationsEnabled,
      'notificationRate': notificationRate,
      'isFavoritesOnly': isFavoritesOnly,
      'selectedCategories': selectedCategories,
    });
  }

  static Future<NotificationSettingsModel> loadForUser(String uid) async {
    final settings = NotificationSettingsModel();
    await settings.loadSettings(uid);
    return settings;
  }
}