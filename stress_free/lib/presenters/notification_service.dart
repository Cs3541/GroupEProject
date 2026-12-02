import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:flutter/material.dart';

class NotificationService {
  static const int bedtimeNotificationId = 2000;
  bool _initialized = false;
  final FlutterLocalNotificationsPlugin _notificationsPlugin =
      FlutterLocalNotificationsPlugin();
  // Initialize notifications
  Future<void> initialize() async {
    if (_initialized) return;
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
    .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    await androidPlugin?.requestNotificationsPermission();

    tz.initializeTimeZones();
    final timeZoneInfo = await FlutterTimezone.getLocalTimezone();
    tz.setLocalLocation(
      tz.getLocation(timeZoneInfo.identifier),
    );

    _initialized = true;
  }

  Future<void> scheduleBedTimeNotification(TimeOfDay alarmTime) async {
    await initialize();
    await cancelNotification(bedtimeNotificationId);

    int bedtimeInMins = (alarmTime.hour*60 + alarmTime.minute -540)%1440;
    int bedtimeHour = bedtimeInMins ~/ 60;
    int bedtimeMin = bedtimeInMins % 60;

    final now = tz.TZDateTime.now(tz.local);
    var scheduledTime = tz.TZDateTime(
      tz.local, now.year, now.month, now.day,
      bedtimeHour, bedtimeMin);

    if (scheduledTime.isBefore(now)) {
      scheduledTime = scheduledTime.add(const Duration(days: 1));
    }

    await _notificationsPlugin.zonedSchedule(
      id: bedtimeNotificationId, 
      title: 'Time for Bed',
      body: 'Your alarm is set for ${alarmTime.hourOfPeriod == 0 ? 12  
      : alarmTime.hourOfPeriod}:${alarmTime.minute.toString().padLeft(2, '0')} ${
        alarmTime.period == DayPeriod.am ? 'AM' : 'PM'}. Make sure to get 8 hours of sleep!',
      scheduledDate: scheduledTime, 
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          'bedtime_channel',
          'Bedtime Notifications',
          channelDescription: 'Reminders to get ready for bed',
          importance: Importance.max,
          priority: Priority.high
        ),
      ), 
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      matchDateTimeComponents: DateTimeComponents.time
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
    await _notificationsPlugin.show(id: id, title: title,body: body, notificationDetails: notificationDetails);
  }
  // Cancel a specific notification
  Future<void> cancelNotification(int id) async {
    await _notificationsPlugin.cancel(id: id);
  }

  // Cancel bedtime notification
  Future<void> cancelBedtimeNotification() async {
    await initialize();
    await cancelNotification(bedtimeNotificationId);
  }

  // Cancel all notifications
  Future<void> cancelAllNotifications() async {
    await _notificationsPlugin.cancelAll();
  }
}