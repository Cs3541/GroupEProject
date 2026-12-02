import 'dart:async';

import 'package:flutter/material.dart';

import '../models/journal_preferences_store.dart';
import '../models/journal_store.dart';
import '../presenters/journal_favorites_presenter.dart';
import '../presenters/journal_search_presenter.dart';
import '../presenters/journal_settings_presenter.dart';
import 'homescreen.dart';
import 'journal_edit_screen.dart';
import 'journal_settings_screen.dart';
import 'stress_statistics_screen.dart';

class JournalScreen extends StatefulWidget {
  const JournalScreen({
    super.key,
    this.onOpenSettings,
    this.store,
    this.preferences,
  });

  final FutureOr<void> Function()? onOpenSettings;
  final JournalStore? store;
  final JournalPreferencesStore? preferences;

  @override
  State<JournalScreen> createState() => _JournalScreenState();
}

class _JournalScreenState extends State<JournalScreen> {
  late final JournalStore _store;
  late final JournalPreferencesStore _preferences;
  late final JournalSettingsPresenter _settings;
  late final JournalFavoritesPresenter _favorites;

  final JournalSearchPresenter _search = JournalSearchPresenter();
  final TextEditingController _keywordController = TextEditingController();
  final TextEditingController _searchController = TextEditingController();

  // The search presenter owns the current entries.
  Map<String, String> get _entries => _search.entries;

  bool _loading = true;
  bool _loadFailed = false;
  bool _searchBusy = false;
  bool _creatingNew = false;
  final Set<String> _deleting = {};

  @override
  void initState() {
    super.initState();
    _store = widget.store ?? JournalStore();
    _preferences = widget.preferences ?? JournalPreferencesStore();
    _settings = JournalSettingsPresenter(
      journals: _store,
      preferences: _preferences,
    );
    _favorites = JournalFavoritesPresenter(store: _store)
      ..addListener(_onPresenterChanged);
    _search.addListener(_onPresenterChanged);
    _refreshEntries();
  }

  void _onPresenterChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _refreshEntries() async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _loadFailed = false;
    });

    try {
      final entries = await _store.loadAll();
      await _favorites.load();
      await _settings.loadFont();
      if (!mounted) return;

      _search.updateEntries(entries);
      setState(() => _loading = false);

      if (_settings.message != null) {
        _showMessage(_settings.message!);
      }
    } catch (error) {
      debugPrint('Could not load journals: $error');
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadFailed = true;
      });
    }
  }

  Future<void> _openSettings() async {
    if (widget.onOpenSettings != null) {
      await widget.onOpenSettings!();
    } else {
      await Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => JournalSettingsScreen(
            journals: _store,
            preferences: _preferences,
          ),
        ),
      );
    }
    if (mounted) await _refreshEntries();
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _confirmDeleteEntry(String date) async {
    if (!mounted || !_deleting.add(date)) return;
    setState(() {});

    try {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Delete journal entry?'),
          content: Text('Are you sure you want to delete the entry for $date?'),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Delete'),
            ),
          ],
        ),
      );

      if (confirmed != true || !mounted) return;
      await _store.deleteEntry(date);
      if (mounted) await _refreshEntries();
    } catch (error) {
      debugPrint('Could not delete journal $date: $error');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Could not delete journal for $date. Please try again.',
          ),
          action: SnackBarAction(
            label: 'Retry',
            onPressed: () => _confirmDeleteEntry(date),
          ),
        ),
      );
    } finally {
      _deleting.remove(date);
      if (mounted) setState(() {});
    }
  }

  Future<void> _openEditor(String date) async {
    if (_loading || _loadFailed) return;

    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => JournalEditorScreen(
          store: _store,
          initialDate: date,
          initialText: _entries[date] ?? '',
          font: _settings.font,
        ),
      ),
    );
    if (mounted) await _refreshEntries();
  }

  // The search button and New Entry button use the same calendar.
  String _formatDate(DateTime date) {
    final year = date.year.toString().padLeft(4, '0');
    final month = date.month.toString().padLeft(2, '0');
    final day = date.day.toString().padLeft(2, '0');
    return '$year-$month-$day';
  }

  Future<DateTime?> _showJournalCalendar({
    required DateTime initialDate,
    required String title,
  }) {
    final firstDate = DateTime(1900);
    final lastDate = DateTime(2100, 12, 31);
    final validInitialDate = initialDate.isBefore(firstDate)
        ? firstDate
        : initialDate.isAfter(lastDate)
        ? lastDate
        : initialDate;

    return showDatePicker(
      context: context,
      initialDate: validInitialDate,
      firstDate: firstDate,
      lastDate: lastDate,
      initialEntryMode: DatePickerEntryMode.calendar,
      helpText: title,
    );
  }

  Future<void> _pickSearchDate() async {
    final initialDate =
        DateTime.tryParse(_searchController.text.trim()) ?? DateTime.now();
    final selectedDate = await _showJournalCalendar(
      initialDate: initialDate,
      title: 'Select Journal Date',
    );
    if (!mounted || selectedDate == null) return;
    _searchController.text = _formatDate(selectedDate);
  }

  Future<void> _viewByDate() async {
    if (_loading || _loadFailed || _searchBusy || _creatingNew) return;
    if (_searchController.text.trim().isEmpty) return;

    final date = validatedDate(_searchController.text);
    if (date == null) {
      _showMessage('Enter a valid date as YYYY-MM-DD.');
      return;
    }

    if (_entries.containsKey(date)) {
      await _openEditor(date);
      return;
    }

    setState(() => _searchBusy = true);
    try {
      final shouldCreate = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('No journal found'),
          content: Text(
            'No journal exists for $date. '
            'Would you like to create a new journal?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Yes, create'),
            ),
          ],
        ),
      );
      if (!mounted || shouldCreate != true) return;

      try {
        await _store.saveEntry(date, '');
      } catch (error) {
        if (mounted) _showMessage('Could not create journal: $error');
        return;
      }
      if (!mounted) return;

      // _entries comes from a read-only presenter; never mutate it directly.
      _search.updateEntries({..._entries, date: ''});
      await _openEditor(date);
    } finally {
      if (mounted) setState(() => _searchBusy = false);
    }
  }

  Future<void> _createNew() async {
    if (_loading || _loadFailed || _searchBusy || _creatingNew) return;

    setState(() => _creatingNew = true);
    try {
      final today = DateTime.now();
      final todayString = _formatDate(today);

      if (!_entries.containsKey(todayString)) {
        await _openEditor(todayString);
        return;
      }

      final shouldCreate = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Journal Already Exists'),
          content: Text(
            'You already have a journal for $todayString. '
            'Would you like to create a new journal for a different date?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Choose Date'),
            ),
          ],
        ),
      );
      if (!mounted || shouldCreate != true) return;

      final selectedDate = await _showJournalCalendar(
        initialDate: today.add(const Duration(days: 1)),
        title: 'Select a Date for New Journal',
      );
      if (!mounted || selectedDate == null) return;

      final dateString = _formatDate(selectedDate);
      if (_entries.containsKey(dateString)) {
        _showMessage(
          'A journal already exists for $dateString. '
          'Please select another date.',
        );
        return;
      }

      await _openEditor(dateString);
    } finally {
      if (mounted) setState(() => _creatingNew = false);
    }
  }

  @override
  void dispose() {
    _favorites.removeListener(_onPresenterChanged);
    _favorites.dispose();
    _search.removeListener(_onPresenterChanged);
    _search.dispose();
    _keywordController.dispose();
    _searchController.dispose();
    _settings.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final dates = _search.visibleDates;
    final favoriteDates = _favorites.datesFor(_entries);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Reflective Journaling'),
        centerTitle: true,
        leadingWidth: 100,
        leading: TextButton.icon(
          onPressed: () {
            Navigator.pushReplacement(
              context,
              MaterialPageRoute(builder: (_) => const HomePage()),
            );
          },
          icon: const Icon(Icons.arrow_back, size: 18),
          label: Text('Home', style: TextStyle(color: colorScheme.onPrimary)),
          style: TextButton.styleFrom(
            padding: const EdgeInsets.only(left: 8),
            alignment: Alignment.centerLeft,
            iconColor: colorScheme.onPrimary,
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'Journal settings',
            icon: const Icon(Icons.settings),
            onPressed: _loading ? null : _openSettings,
          ),
        ],
      ),
      body: _loading || _loadFailed
          ? Center(
              child: _loading
                  ? const CircularProgressIndicator()
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text(
                          'Could not load journals. Please try again.',
                        ),
                        const SizedBox(height: 8),
                        ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: colorScheme.secondary,
                            foregroundColor: colorScheme.onSecondary,
                          ),
                          onPressed: _refreshEntries,
                          child: const Text('Retry'),
                        ),
                      ],
                    ),
            )
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                TextField(
                  controller: _keywordController,
                  onChanged: _search.search,
                  decoration: InputDecoration(
                    border: const OutlineInputBorder(),
                    labelText: 'Search journal content',
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: _keywordController.text.isEmpty
                        ? null
                        : IconButton(
                            tooltip: 'Clear search',
                            icon: const Icon(Icons.clear),
                            onPressed: () {
                              _keywordController.clear();
                              _search.search('');
                            },
                          ),
                  ),
                ),
                const SizedBox(height: 24),
                const Text('Find an entry by date'),
                const SizedBox(height: 8),
                TextField(
                  controller: _searchController,
                  readOnly: true,
                  onTap: _searchBusy ? null : _pickSearchDate,
                  decoration: InputDecoration(
                    border: const OutlineInputBorder(),
                    labelText: 'Entry date',
                    hintText: 'YYYY-MM-DD',
                    suffixIcon: IconButton(
                      tooltip: 'Select date',
                      icon: const Icon(Icons.calendar_month),
                      onPressed: _searchBusy ? null : _pickSearchDate,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: colorScheme.secondary,
                    foregroundColor: colorScheme.onSecondary,
                  ),
                  onPressed: _searchBusy ? null : _viewByDate,
                  child: const Text('View'),
                ),
                const SizedBox(height: 24),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('Sort by date'),
                    DropdownButton<JournalSortOrder>(
                      key: const ValueKey('journal-sort-order'),
                      value: _search.sortOrder,
                      onChanged: (order) {
                        if (order != null) _search.setSortOrder(order);
                      },
                      items: JournalSortOrder.values
                          .map(
                            (order) => DropdownMenuItem<JournalSortOrder>(
                              value: order,
                              child: Text(order.label),
                            ),
                          )
                          .toList(),
                    ),
                  ],
                ),
                Text(
                  _search.searching ? 'Search results' : 'All entries',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 8),
                if (dates.isEmpty)
                  Text(
                    _search.searching
                        ? 'No journal entries match your search.'
                        : 'No journal entries yet. Tap + to start writing.',
                  )
                else
                  ...dates.map(
                    (date) => Card(
                      child: ListTile(
                        title: Text(
                          date,
                          style: TextStyle(fontFamily: _settings.font.family),
                        ),
                        subtitle: Text(
                          _entries[date]!.trim().isEmpty
                              ? '(Empty entry)'
                              : _entries[date]!.replaceAll('\n', ' '),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontFamily: _settings.font.family),
                        ),
                        trailing: IconButton(
                          tooltip: 'Delete entry for $date',
                          icon: const Icon(
                            Icons.delete_outline,
                            color: Colors.red,
                          ),
                          onPressed: _deleting.contains(date)
                              ? null
                              : () => _confirmDeleteEntry(date),
                        ),
                        onTap: () => _openEditor(date),
                      ),
                    ),
                  ),
                const SizedBox(height: 24),
                Column(
                  key: const ValueKey('favorite-journals'),
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Favorite journals',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    if (_favorites.message != null) ...[
                      Text(_favorites.message!),
                      TextButton(
                        onPressed: _favorites.load,
                        child: const Text('Retry favorites'),
                      ),
                    ],
                    if (favoriteDates.isEmpty && _favorites.message == null)
                      const Text('No favorite journals yet.'),
                    ...favoriteDates.map(
                      (date) => Card(
                        key: ValueKey('favorite-$date'),
                        child: ListTile(
                          leading: const Icon(Icons.star),
                          title: Text(
                            date,
                            style: TextStyle(fontFamily: _settings.font.family),
                          ),
                          subtitle: Text(
                            _entries[date]!.trim().isEmpty
                                ? '(Empty entry)'
                                : _entries[date]!.replaceAll('\n', ' '),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontFamily: _settings.font.family),
                          ),
                          trailing: IconButton(
                            tooltip: 'Remove $date from favorites',
                            icon: const Icon(Icons.star),
                            onPressed: _favorites.removing(date)
                                ? null
                                : () => _favorites.remove(date),
                          ),
                          onTap: () => _openEditor(date),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
      floatingActionButton: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          FloatingActionButton.extended(
            heroTag: 'journal_new_entry',
            backgroundColor: colorScheme.secondary,
            foregroundColor: colorScheme.onSecondary,
            onPressed: _loading || _loadFailed || _searchBusy || _creatingNew
                ? null
                : _createNew,
            icon: const Icon(Icons.add),
            label: const Text('New Entry'),
          ),
          const SizedBox(height: 12),
          FloatingActionButton.small(
            heroTag: 'journal_statistics',
            tooltip: 'View stress statistics',
            backgroundColor: colorScheme.tertiary,
            foregroundColor: colorScheme.onTertiary,
            onPressed: () {
              Navigator.of(context).push<void>(
                MaterialPageRoute(
                  builder: (_) => const StressStatisticsScreen(),
                ),
              );
            },
            child: const Icon(Icons.bar_chart),
          ),
        ],
      ),
    );
  }
}
