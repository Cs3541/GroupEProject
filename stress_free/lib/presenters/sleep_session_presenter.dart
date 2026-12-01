import '../models/sleep_session_model.dart';

class SleepSessionPresenter {
  final List<SleepSession> _sleepSessions = [];
  SleepSession? _activeSession;

  List<SleepSession> get sleepSessions => _sleepSessions;
  SleepSession? get activeSession => _activeSession;

  

  Future<void> loadSessions() async {
    final sessions = await SleepSession.fetchSessions();
    _sleepSessions.clear();
    _activeSession = null;
    for (final session in sessions) {
      if (session.wakeUpTime == null) {
        if (_activeSession != null) {
          throw StateError('ERROR: Multiple active sessions found');
        }
        _activeSession = session;
      } else {
        _sleepSessions.add(session);
      }
    }
  }

  Future<void> addSession(DateTime sleep) async {
    if (_activeSession == null) {
      final newSession = SleepSession(sleepTime: sleep);
      await newSession.addSession();
      _activeSession = newSession;
    } else {
      print("ERROR: Sleep session already in progress");
      return;
    }
  }

  Future<void> endSession(DateTime wakeUp) async {
    if (_activeSession != null) {
      final finished = _activeSession!; // ! -> Assured activeSession is not null
      finished.wakeUpTime = wakeUp;
      try {
        await finished.updateSession();
        _sleepSessions.add(finished);
        _activeSession = null;
      } catch (e) {
        finished.wakeUpTime = null;
        rethrow;
      } 
    } else {
      print("ERROR: No active session to end");
      return;
    }
  }

  Future<bool> undoWakeUp()  async {
    if (_sleepSessions.isNotEmpty && _activeSession == null) { // If there are sleep sessions and no active session
      final previous = _sleepSessions.last;
      final originalWakeUpTime = previous.wakeUpTime;
      previous.wakeUpTime = null;
      try {
        await previous.updateSession();
        _sleepSessions.removeLast();
        _activeSession = previous;
        return true;
      } catch (e) {
        previous.wakeUpTime = originalWakeUpTime;
        rethrow;
        
      }
    } else {
      return false;
    } 
  }

  Future<void> clearSleepSessions() async {
    final sessions = await SleepSession.fetchSessions();
    for (SleepSession ss in sessions) {
      await ss.deleteSession();
    }
    _sleepSessions.clear();
    _activeSession = null;
  }

  List<SleepSession> getFilteredSessions(DateTime? startDate) {
    List<SleepSession> filteredSessions = [];
    if (startDate != null) {
      for (SleepSession ss in sleepSessions) {
        if (!ss.sleepTime.isBefore(startDate)) { 
          filteredSessions.add(ss); 
        }
      }
    } else {
      filteredSessions = sleepSessions.toList();
    }
    return filteredSessions;
  }
  
  int getSampleSize(List<SleepSession> sessions) {
    return sessions.length;
  }

  Duration getAvgSleepDuration(List<SleepSession> sessions, int n) {
    if (n == 0) {return Duration.zero;}
    Duration total = Duration.zero;
    for (SleepSession ss in sessions) {
      Duration duration = ss.calcSleepDuration()!;
      total = total + duration;
    }
    return Duration(seconds: total.inSeconds ~/ n);
  }

  DateTime? getAvgSleepTime(List<SleepSession> sessions, int n) {
    if (n == 0) {return null;}
    int minsAfterMidnight = 0;
    for (SleepSession ss in sessions) {
      int minutes = ss.sleepTime.hour * 60 + ss.sleepTime.minute;
      if (ss.sleepTime.hour >= 0 && ss.sleepTime.hour < 12) {
        minutes = minutes + 1440;
      }
      minsAfterMidnight = minsAfterMidnight + minutes;
    }
    double avgInMinutes = minsAfterMidnight / n;
    int roundedAvg = avgInMinutes.round();
    int avgHour = (roundedAvg ~/ 60) % 24;
    int avgMinute = roundedAvg.remainder(60);
    DateTime now = DateTime.now();
    return DateTime(now.year, now.month, now.day, avgHour, avgMinute);
  }


  DateTime? getAvgWakeUpTime(List<SleepSession> sessions, int n) {
    if (n == 0) {return null;}
    int minsAfterNoon = 0;
    for (SleepSession ss in sessions) {
      if (ss.wakeUpTime != null) {
        int minutes = ss.wakeUpTime!.hour * 60 + ss.wakeUpTime!.minute;
        if (ss.wakeUpTime!.hour >= 12 && ss.wakeUpTime!.hour < 24) {
          minutes = minutes + 1440;
        }
        minsAfterNoon = minsAfterNoon + minutes;
      }
      
    }
    double avgInMinutes = minsAfterNoon / n;
    int roundedAvg = avgInMinutes.round();
    int avgHour = (roundedAvg ~/ 60) % 24;
    int avgMinute = roundedAvg.remainder(60);
    DateTime now = DateTime.now();
    return DateTime(now.year, now.month, now.day, avgHour, avgMinute);
  }

  List<List<double>> getGraphData(List<SleepSession> sessions) {
    List<SleepSession> dataSessions = sortSessions(sessions);
    List<List<double>> dataPoints = [];
    double x;
    double y;
    if (dataSessions.isEmpty) {
      return dataPoints;
    }
    SleepSession referenceDate = dataSessions[0];
    for (SleepSession ss in dataSessions) {
      Duration daysBetween = ss.sleepTime.difference(referenceDate.sleepTime);
      x = daysBetween.inSeconds / Duration.secondsPerDay;
      Duration? duration = ss.calcSleepDuration();
      y = duration!.inMicroseconds / 3600000000.0;
      dataPoints.add([x, y]);
    }
    return dataPoints;
  }

  List<SleepSession> sortSessions(List<SleepSession> sessions) {
    List<SleepSession> sortedSessions = sessions.toList();
    sortedSessions.sort((a, b) => a.sleepTime.compareTo(b.sleepTime));
    return sortedSessions;
  }

  
}