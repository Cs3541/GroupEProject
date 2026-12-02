import 'package:flutter/foundation.dart';

import '../models/journal_store.dart';

/// Owns the editor's favorite draft. The editor saves it with text and rating.
class JournalFavoritePresenter extends ChangeNotifier {
  JournalFavoritePresenter({required this.store});

  final JournalStore store;
  bool _isFavorite = false;
  bool _loading = true;
  bool _changed = false;
  bool _disposed = false;
  String? _message;

  bool get isFavorite => _isFavorite;
  bool get loading => _loading;
  String? get message => _message;
  bool get canToggle => !_loading && _message == null;

  // An untouched or unread flag is omitted so normal edits cannot reset it.
  bool? get valueForSave => _changed ? _isFavorite : null;

  void _publish() {
    if (!_disposed) notifyListeners();
  }

  Future<void> load(String date) async {
    if (_disposed) return;
    _loading = true;
    _message = null;
    _publish();
    try {
      final favorite = await store.loadFavorite(date);
      if (_disposed) return;
      _isFavorite = favorite;
      _changed = false;
    } catch (_) {
      _message = 'Could not load favorite status. Please try again.';
    } finally {
      _loading = false;
      _publish();
    }
  }

  void toggle() {
    if (_disposed || !canToggle) return;
    _isFavorite = !_isFavorite;
    _changed = true;
    _publish();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
