import 'package:flutter/foundation.dart';

enum JournalSortOrder {
  newestFirst('Newest first'),
  oldestFirst('Oldest first');

  const JournalSortOrder(this.label);
  final String label;
}

/// Filters and sorts saved content without changing storage or navigation.
class JournalSearchPresenter extends ChangeNotifier {
  Map<String, String> _entries = const {};
  String _query = '';
  JournalSortOrder _sortOrder = JournalSortOrder.newestFirst;

  Map<String, String> get entries => _entries;
  bool get searching => _query.isNotEmpty;
  JournalSortOrder get sortOrder => _sortOrder;

  /// Includes every matching entry, sorted by its journal date, not update time.
  List<String> get visibleDates {
    final dates = _entries.entries
        .where((entry) => entry.value.toLowerCase().contains(_query))
        .map((entry) => entry.key)
        .toList();
    dates.sort((a, b) {
      final first = DateTime.tryParse(a);
      final second = DateTime.tryParse(b);
      // Unexpected legacy keys stay accessible at the end in either order.
      if (first == null && second == null) return a.compareTo(b);
      if (first == null) return 1;
      if (second == null) return -1;
      final comparison = first.compareTo(second);
      return _sortOrder == JournalSortOrder.newestFirst
          ? -comparison
          : comparison;
    });
    return dates;
  }

  void setSortOrder(JournalSortOrder order) {
    if (_sortOrder == order) return;
    _sortOrder = order;
    notifyListeners();
  }

  void updateEntries(Map<String, String> entries) {
    _entries = Map.unmodifiable(entries);
    notifyListeners();
  }

  /// A trimmed, case-insensitive literal keyword or phrase within the content.
  void search(String query) {
    _query = query.trim().toLowerCase();
    notifyListeners();
  }
}
