import 'package:flutter/foundation.dart';

import '../models/journal_store.dart';

/// Selects and orders favorite entries independently of the keyword query.
class JournalFavoritesPresenter extends ChangeNotifier {
  JournalFavoritesPresenter({required this.store});

  final JournalStore store;
  Map<String, bool> _statuses = const {};
  final Set<String> _removing = {};
  bool _disposed = false;
  String? _message;

  String? get message => _message;
  bool removing(String date) => _removing.contains(date);

  List<String> datesFor(Map<String, String> entries) {
    final dates = entries.keys
        .where((date) => _statuses[date] == true)
        .toList();
    dates.sort((a, b) => b.compareTo(a));
    return dates;
  }

  void _publish() {
    if (!_disposed) notifyListeners();
  }

  Future<void> load() async {
    if (_disposed) return;
    _message = null;
    try {
      final statuses = await store.loadAllFavoriteStatuses();
      if (_disposed) return;
      _statuses = Map.unmodifiable(statuses);
    } catch (_) {
      // Do not present a stale favorites list as current after a failed refresh.
      _statuses = const {};
      _message = 'Could not load favorite journals. Please try again.';
    }
    _publish();
  }

  Future<void> remove(String date) async {
    if (_disposed || !_removing.add(date)) return;
    _message = null;
    _publish();
    try {
      await store.setFavorite(date, false);
      if (_disposed) return;
      _statuses = Map.unmodifiable({..._statuses, date: false});
    } catch (_) {
      _message = 'Could not remove favorite. Please try again.';
    } finally {
      _removing.remove(date);
      _publish();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
