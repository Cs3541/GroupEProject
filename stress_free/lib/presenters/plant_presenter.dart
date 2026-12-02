import 'package:flutter/material.dart';

import '../models/journal_store.dart';
import '../models/plant_state_model.dart';

class PlantPresenter extends ChangeNotifier {
  PlantPresenter({PlantStateStore? store, JournalStore? journals})
    : _store = store ?? PlantStateStore(),
      _journals = journals ?? JournalStore();

  final PlantStateStore _store;
  final JournalStore _journals;

  bool _affirmationDone = false;
  bool _journalDone = false;
  bool _wateredToday = false;
  int _missedDays = 2;
  int _daysAlive = 1;
  DateTime _lastChecked = DateUtils.dateOnly(DateTime.now());
  String? _error;

  bool get affirmationDone => _affirmationDone;
  bool get journalDone => _journalDone;
  bool get wateredToday => _wateredToday;
  int get missedDays => _missedDays;
  int get daysAlive => _daysAlive;
  String? get error => _error;
  bool get canWater => _affirmationDone && _journalDone && !_wateredToday;

  Future<void> load() async {
    try {
      final saved = await _store.load();
      if (saved != null) {
        _affirmationDone = saved.affirmationDone;
        _journalDone = saved.journalDone;
        _wateredToday = saved.wateredToday;
        _missedDays = saved.missedDays;
        _daysAlive = saved.daysAlive;
        _lastChecked = saved.lastChecked;
      }
      _error = null;
      notifyListeners();
      await checkNewDay();
      await refreshJournalEntry();
    } catch (error) {
      _error = 'Could not load plant state: $error';
      notifyListeners();
    }
  }

  Future<void> setAffirmationDone(bool value) async {
    _affirmationDone = value;
    notifyListeners();
    await _save();
  }

  Future<void> refreshJournalEntry() async {
    try {
      final today = DateUtils.dateOnly(DateTime.now())
          .toIso8601String()
          .substring(0, 10);
      _journalDone = await _journals.hasEntryForDate(today);
      _error = null;
    } catch (error) {
      _error = 'Could not check today’s journal entry: $error';
    }
    notifyListeners();
  }

  Future<bool> checkNewDay() async {
    final today = DateUtils.dateOnly(DateTime.now());
    final daysPassed = today.difference(_lastChecked).inDays;
    if (daysPassed <= 0) return false;

    _daysAlive += daysPassed;
    if (!_wateredToday) {
      _missedDays = (_missedDays + daysPassed).clamp(0, 4).toInt();
    }
    _lastChecked = today;
    _affirmationDone = false;
    _journalDone = false;
    _wateredToday = false;
    notifyListeners();
    await _save();
    await refreshJournalEntry();
    return true;
  }

  Future<bool> waterPlant() async {
    await checkNewDay();
    if (!canWater) return false;

    _wateredToday = true;
    _missedDays = (_missedDays - 1).clamp(0, 4).toInt();
    notifyListeners();
    await _save();
    return true;
  }

  Future<void> _save() async {
    try {
      await _store.save(
        PlantState(
          affirmationDone: _affirmationDone,
          journalDone: _journalDone,
          wateredToday: _wateredToday,
          missedDays: _missedDays,
          daysAlive: _daysAlive,
          lastChecked: _lastChecked,
        ),
      );
      _error = null;
    } catch (error) {
      _error = 'Could not save plant state: $error';
    }
    notifyListeners();
  }
}
