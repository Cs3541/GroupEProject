
import 'dart:math';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;
import 'package:flutter_timezone/flutter_timezone.dart';

import '../models/affirmation_model.dart';
import '../models/notification_settings_model.dart';

class AffirmationNotificationService {
  static final AffirmationNotificationService instance =
      AffirmationNotificationService._internal();

  factory AffirmationNotificationService() => instance;

  AffirmationNotificationService._internal();

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  static const int _notificationId = 1000;

  static const int _maximumScheduledNotifications = 60;

  bool _initialized = false;

  Future<void> initialize() async {
    if (_initialized) return;

    const androidSettings =
        AndroidInitializationSettings('@mipmap/ic_launcher');


    const initializationSettings = InitializationSettings(
      android: androidSettings
    );

    await _plugin.initialize(
      settings: initializationSettings,
    );

    tz.initializeTimeZones();

    final timezoneInfo =
        await FlutterTimezone.getLocalTimezone();

    tz.setLocalLocation(
      tz.getLocation(timezoneInfo.identifier),
    );

    final androidPlugin = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();

    await androidPlugin?.requestNotificationsPermission();

    _initialized = true;
  }

  Future<void> cancelScheduledNotifications() async {
    for (int i = 0; i < _maximumScheduledNotifications; i++) {
      await _plugin.cancel(id: _notificationId + i);
    }
  }

  Future<void> scheduleAffirmations({
    required String userId,
    required NotificationSettingsModel settings,
  }) async {
    await initialize();

    await cancelScheduledNotifications();

    if (!settings.isNotificationsEnabled) {
      return;
    }

    final affirmations =
        await Affirmation.loadNotificationAffirmations(userId);

    var filteredAffirmations = affirmations.where((affirmation) {
      return settings.selectedCategories.contains(
        affirmation.category,
      );
    }).toList();

    if (settings.isFavoritesOnly) {
      filteredAffirmations = filteredAffirmations
          .where((affirmation) => affirmation.isFavorite)
          .toList();
    }

    if (filteredAffirmations.isEmpty) {
      return;
    }

    filteredAffirmations.shuffle(Random());

    final interval = Duration(
      minutes: settings.notificationRate,
    );

    final now = tz.TZDateTime.now(tz.local);

    for (int i = 0;
        i < _maximumScheduledNotifications;
        i++) {
      final affirmation =
          filteredAffirmations[i % filteredAffirmations.length];

      final scheduledTime = now.add(
        Duration(
          milliseconds: interval.inMilliseconds * (i + 1),
        ),
      );

      await _plugin.zonedSchedule(
        id: _notificationId + i,
        title: 'Daily Affirmation',
        body: affirmation.text,
        scheduledDate: scheduledTime,
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails(
            'affirmation_channel',
            'Affirmation Notifications',
            channelDescription:
                'Receive positive affirmations throughout the day.',
            importance: Importance.max,
            priority: Priority.high,
          ),
        ),
        androidScheduleMode:
            AndroidScheduleMode.inexactAllowWhileIdle,
      );
    }
  }
}
