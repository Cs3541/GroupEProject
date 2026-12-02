import 'package:flutter/material.dart';
import '../models/alarm_model.dart';
import 'notification_service.dart';

class AlarmPresenter {
  final Alarm _alarm;
  final NotificationService _notificationService = NotificationService();
  String? _error;

  bool _alarmStopped = false;
  bool _isRinging = false; 
  bool _snoozing = false;
  late DateTime _snoozeTime;

  final Map<String, String> _alarmSounds = {
    'Default': 'audio/alarm_sounds/alarm.wav',
    'Ambient 1': 'audio/alarm_sounds/ambient1.mp3',
    'Ambient 2': 'audio/alarm_sounds/ambient2.mp3',
    'Birds': 'audio/alarm_sounds/birds.mp3',
    'Bounce': 'audio/alarm_sounds/bounce.mp3',
    'Chimes': 'audio/alarm_sounds/chimes.mp3',
    'Harp': 'audio/alarm_sounds/harp.mp3',
    'Marimba': 'audio/alarm_sounds/marimba.mp3',
    'Piano': 'audio/alarm_sounds/piano.mp3',
    'Synth': 'audio/alarm_sounds/synth.mp3'
  };

  bool get alarmOn => _alarm.alarmOn;
  TimeOfDay get alarmTime => _alarm.alarmTime;
  String get alarmSound => _alarm.alarmSound;
  bool get notificationsOn => _alarm.notificationsOn;
  bool get mathStop => _alarm.mathStop;
  String get alarmName => _alarm.alarmName;
  String? get error => _error;

  bool get alarmStopped => _alarmStopped;
  bool get isRinging => _isRinging;
  bool get snoozing => _snoozing;
  DateTime get snoozeTime => _snoozeTime;

  Map<String, String> get alarmSounds => _alarmSounds;

  AlarmPresenter({Alarm? alarm})
      : _alarm =
            alarm ??
            Alarm(
              alarmOn: false,
              alarmTime: const TimeOfDay(hour: 8, minute: 0),
              alarmSound: 'audio/alarm_sounds/alarm.wav',
              notificationsOn: false,
              mathStop: false,
              alarmName: 'My Alarm',
            );

  Future<void> loadAlarm() async {
    final savedAlarm = await Alarm.fetchAlarm();
    if (savedAlarm != null) {
      _alarm.updateAlarm(
        savedAlarm.alarmOn,
        savedAlarm.alarmTime,
        savedAlarm.alarmSound,
        savedAlarm.notificationsOn,
        savedAlarm.mathStop,
        savedAlarm.alarmName,
      );
    }
    await _syncBedtimeNotification();
  }

  Future<bool> updateAlarm(
    bool alarmOn,
    TimeOfDay alarmTime,
    String alarmSound,
    bool notificationsOn,
    bool mathStop,
    String alarmName,
  ) async {
    final name = alarmName.trim();
    if (name.isEmpty) {
      _error = 'Enter an alarm name.';
      return false;
    }

    final oldAlarmOn = _alarm.alarmOn;
    final oldAlarmTime = _alarm.alarmTime;
    final oldAlarmSound = _alarm.alarmSound;
    final oldNotificationsOn = _alarm.notificationsOn;
    final oldMathStop = _alarm.mathStop;
    final oldAlarmName = _alarm.alarmName;

    _alarm.updateAlarm(alarmOn, alarmTime, alarmSound, notificationsOn, mathStop, name);
    try {
      await _alarm.saveAlarm();
    } catch (e) {
      _alarm.updateAlarm(
      oldAlarmOn,
      oldAlarmTime,
      oldAlarmSound,
      oldNotificationsOn,
      oldMathStop,
      oldAlarmName,
      );
      return false;
    }
    _error = null;
    try {
      await _syncBedtimeNotification();
    } catch (e) {
      debugPrint('Failed to update: $e');
    }
    return true;
  }

  void checkAlarmTime() {
    DateTime currentTime = DateTime.now(); // Current time
     if (!alarmOn) { // If the alarm is off
      _isRinging = false; // the alarm should not ring. 
      _snoozing = false; // Disable snooze
    } else if (snoozing) { // If the alarm is on, but is snoozing
      if (!currentTime.isBefore(_snoozeTime)) { // If the current time is or is after the snooze time
        _isRinging = true;
        _snoozing = false;
      } else { // current time is before the snooze time
        _isRinging = false;
      }
    } else if (_isRinging) { // Else if alarm is on, not snoozing, and is ringing
      // Keep state

    } else if ((currentTime.hour == _alarm.alarmTime.hour &&
              currentTime.minute == _alarm.alarmTime.minute)) {
      // If the alarm is on, is not snoozing, is not ringing, and current time matches
        if (!_alarmStopped) { // And it hasn't been stopped
          _isRinging = true;
        }
    } else { // If alarm is on, is not snoozing, is not ringing, but the current time doesn't match and it has been stopped
      _isRinging = false;
      _alarmStopped = false; // reset
    }
  }

  void stopAlarm() {
    _alarmStopped = true;
    _isRinging = false; 
    _snoozing = false; 
  }

  void snoozeAlarm() {
    if (_isRinging) {
      _isRinging = false;
      _snoozeTime = DateTime.now();
      _snoozeTime = _snoozeTime.add(Duration(minutes: 5));
      _snoozing = true;
    }
  }

  bool checkAnswer(int a, int b, int input) {
    int x = a + b;
    if (input == x) {
      return true;
    } else {
      return false;
    }
  }

  Future<void> _syncBedtimeNotification() async {
    if (_alarm.alarmOn && _alarm.notificationsOn) {
      await _notificationService.scheduleBedTimeNotification(
        _alarm.alarmTime);
    } else {
      await _notificationService.cancelBedtimeNotification();
    }
  }
}
