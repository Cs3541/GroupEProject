import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as timezone_data;
import 'package:timezone/timezone.dart' as timezone;
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';

class NotificationService {
  static const int bedtimeNotificationId = 2000;
  static const int plantReminderId = 3541;

  static bool _initialized = false;

  static final FlutterLocalNotificationsPlugin _notificationsPlugin =
      FlutterLocalNotificationsPlugin();

  // Initialize notifications
  Future<void> initialize() async {
    if (kIsWeb) {
      _initialized = true;
      return;
    }
    if (_initialized) return;

    timezone_data.initializeTimeZones();
    final localTimezone = await FlutterTimezone.getLocalTimezone();
    timezone.setLocalLocation(
      timezone.getLocation(localTimezone.identifier),
    );

    // Android initialization settings
    const AndroidInitializationSettings androidSettings =
        AndroidInitializationSettings('@mipmap/ic_launcher');
    // iOS initialization settings
    const DarwinInitializationSettings iosSettings =
        DarwinInitializationSettings(
          requestAlertPermission: true,
          requestBadgePermission: true,
          requestSoundPermission: true,
        );
    // Combined initialization settings
    const InitializationSettings initializationSettings =
        InitializationSettings(android: androidSettings, iOS: iosSettings);
    // Initialize the plugin
    await _notificationsPlugin.initialize(settings: initializationSettings);
    final androidPlugin = _notificationsPlugin
       .resolvePlatformSpecificImplementation<
           AndroidFlutterLocalNotificationsPlugin>();
    await androidPlugin?.requestNotificationsPermission();

    _initialized = true;
  }

  Future<void> scheduleBedTimeNotification(TimeOfDay alarmTime) async {
    if (kIsWeb) return;
    await initialize();
    await cancelNotification(bedtimeNotificationId);

    int bedtimeInMins =
        (alarmTime.hour * 60 + alarmTime.minute - 540) % 1440;
    int bedtimeHour = bedtimeInMins ~/ 60;
    int bedtimeMin = bedtimeInMins % 60;

    final now = timezone.TZDateTime.now(timezone.local);
    var scheduledTime = timezone.TZDateTime(
      timezone.local,
      now.year,
      now.month,
      now.day,
      bedtimeHour,
      bedtimeMin,
    );

    if (scheduledTime.isBefore(now)) {
      scheduledTime = scheduledTime.add(const Duration(days: 1));
    }

    await _notificationsPlugin.zonedSchedule(
      id: bedtimeNotificationId,
      title: 'Time for Bed',
      body:
          'Your alarm is set for ${alarmTime.hourOfPeriod == 0 ? 12 : alarmTime.hourOfPeriod}:${alarmTime.minute.toString().padLeft(2, '0')} ${alarmTime.period == DayPeriod.am ? 'AM' : 'PM'}. Make sure to get 8 hours of sleep!',
      scheduledDate: scheduledTime,
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          'bedtime_channel',
          'Bedtime Notifications',
          channelDescription: 'Reminders to get ready for bed',
          importance: Importance.max,
          priority: Priority.high,
        ),
      ),
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      matchDateTimeComponents: DateTimeComponents.time,
    );
  }

  Future<void> schedulePlantReminder({
    required bool wateredToday,
    required int missedDays,
  }) async {
    await initialize();
    await cancelNotification(plantReminderId);

    if (missedDays >= 4) return;

    final now = timezone.TZDateTime.now(timezone.local);
    var reminderTime = timezone.TZDateTime(
      timezone.local,
      now.year,
      now.month,
      now.day,
      20,
    );

    if (wateredToday || !reminderTime.isAfter(now)) {
      reminderTime = timezone.TZDateTime(
        timezone.local,
        now.year,
        now.month,
        now.day + 1,
        20,
      );
    }

    const notificationDetails = NotificationDetails(
      android: AndroidNotificationDetails(
        'plant_care_reminders',
        'Plant care reminders',
        channelDescription:
            'Reminders to water your plant before it loses health.',
        importance: Importance.high,
        priority: Priority.high,
      ),
      iOS: DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: true,
        presentSound: true,
      ),
    );

    await _notificationsPlugin.zonedSchedule(
      id: plantReminderId,
      title: 'Water your plant',
      body: 'Your plant may lose a health state in one hour. Water it today!',
      scheduledDate: reminderTime,
      notificationDetails: notificationDetails,
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      matchDateTimeComponents: DateTimeComponents.time,
    );
  }

  // Show a simple notification
  Future<void> showNotification({
    int id = 0,
    String title = 'Notification',
    String body = 'This is a notification message',
  }) async {
    // Android notification details
    const AndroidNotificationDetails androidDetails =
        AndroidNotificationDetails(
          'default_channel',
          'Default Channel',
          channelDescription: 'This is the default notification channel',
          importance: Importance.max,
          priority: Priority.high,
          showWhen: true,
        );
    // iOS notification details
    const DarwinNotificationDetails iosDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
    );
    // Combined notification details
    const NotificationDetails notificationDetails = NotificationDetails(
      android: androidDetails,
      iOS: iosDetails,
    );
    // Show the notification
    await _notificationsPlugin.show(
      id: id,
      title: title,
      body: body,
      notificationDetails: notificationDetails,
    );
  }

  // Cancel a specific notification
  Future<void> cancelNotification(int id) async {
    await _notificationsPlugin.cancel(id: id);
  }

  // Cancel bedtime notification
  Future<void> cancelBedtimeNotification() async {
    if (kIsWeb) return;
    await initialize();
    await cancelNotification(bedtimeNotificationId);
  }

  // Cancel all notifications
  Future<void> cancelAllNotifications() async {
    await _notificationsPlugin.cancelAll();
  }
}
