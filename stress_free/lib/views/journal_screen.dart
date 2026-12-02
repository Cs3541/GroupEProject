import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../models/journal_preferences_store.dart';
import '../models/journal_store.dart';

import '../presenters/journal_search_presenter.dart';
import '../presenters/journal_favorites_presenter.dart';
import '../presenters/journal_settings_presenter.dart';
import 'journal_edit_screen.dart';
import 'journal_settings_screen.dart';
import 'stress_statistics_screen.dart';
import 'homescreen.dart';

class JournalScreen extends StatefulWidget {
  /// navigate to this screen from Home.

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
  Map<String, String> get _entries => _search.entries;
  bool _loading = true;
  bool _loadFailed = false;
  bool _searchBusy = false;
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
      ..addListener(_onSearchChanged);
    _search.addListener(_onSearchChanged);
    _refreshEntries();
  }

  void _onSearchChanged() => setState(() {});

  Future<void> _refreshEntries() async {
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
      setState(() {
        _loading = false;
      });
      if (_settings.message != null) _showMessage(_settings.message!);
    } catch (_) {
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
        builder: (context) => AlertDialog(
          title: const Text('Delete journal entry?'),
          content: Text('Are you sure you want to delete the entry for $date?'),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Delete'),
            ),
          ],
        ),
      );

      if (confirmed != true || !mounted) return;
      await _store.deleteEntry(date);
      if (mounted) await _refreshEntries();
    } catch (_) {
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

  // Opens an iOS-style scrolling date picker (year / month / day).
  Future<void> _pickSearchDate() async {
    final initialDate =
        DateTime.tryParse(_searchController.text.trim()) ?? DateTime.now();
    DateTime selectedDate = initialDate;

    final pickedDate = await showModalBottomSheet<DateTime>(
      context: context,
      builder: (sheetContext) => SafeArea(
        top: false,
        child: SizedBox(
          height: 340,
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  TextButton(
                    onPressed: () => Navigator.of(sheetContext).pop(),
                    child: const Text('Cancel'),
                  ),
                  const Text('Select a date'),
                  TextButton(
                    onPressed: () =>
                        Navigator.of(sheetContext).pop(selectedDate),
                    child: const Text('Done'),
                  ),
                ],
              ),
              Expanded(
                child: CupertinoDatePicker(
                  mode: CupertinoDatePickerMode.date,
                  dateOrder: DatePickerDateOrder.ymd,
                  minimumYear: 1900,
                  maximumYear: 2100,
                  initialDateTime: initialDate,
                  onDateTimeChanged: (date) => selectedDate = date,
                ),
              ),
            ],
          ),
        ),
      ),
    );

    if (!mounted || pickedDate == null) return;

    final year = pickedDate.year.toString().padLeft(4, '0');
    final month = pickedDate.month.toString().padLeft(2, '0');
    final day = pickedDate.day.toString().padLeft(2, '0');
    setState(() => _searchController.text = '$year-$month-$day');
  }

  Future<void> _viewByDate() async {
    // An empty search does nothing; prevent multiple dialogs from overlapping.
    if (_loading || _loadFailed || _searchBusy) return;
    if (_searchController.text.trim().isEmpty) return;

    final date = validatedDate(_searchController.text);
    if (date == null) {
      _showMessage('Enter a valid date as YYYY-MM-DD.');
      return;
    }

    // Open an existing journal without asking the user to create one.
    if (_entries.containsKey(date)) {
      await _openEditor(date);
      return;
    }

    // If the date is missing, ask before writing anything to local storage.
    setState(() => _searchBusy = true);
    try {
      final shouldCreate = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('No journal found'),
          content: Text(
            'No journal exists for $date. Would you like to create a new journal?',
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

      // Cancel, dismiss, or close the page: no journal is created.
      if (!mounted || shouldCreate != true) return;

      try {
        // Persist the empty entry before opening the editor.
        await _store.saveEntry(date, '');
      } catch (error) {
        if (mounted) _showMessage('Could not create journal: $error');
        return;
      }
      if (!mounted) return;

      _search.updateEntries({..._entries, date: ''});
      await _openEditor(date);
    } finally {
      if (mounted) setState(() => _searchBusy = false);
    }
  }

  void _createNew() {
    final today = DateTime.now().toIso8601String().substring(0, 10);
    // One entry per date: if today's entry already exists, reopen it.
    _openEditor(today);
  }

  @override
  void dispose() {
    _favorites.removeListener(_onSearchChanged);
    _favorites.dispose();
    _search.removeListener(_onSearchChanged);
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
              MaterialPageRoute(builder: (context) => const HomePage()),
            );
          },
          icon: const Icon(Icons.arrow_back, size: 18),
          label: Text('Home', style: TextStyle(color: colorScheme.onPrimary)),
          style: TextButton.styleFrom(
            padding: const EdgeInsets.only(left: 8.0),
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
                            (order) => DropdownMenuItem(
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
            onPressed: _loading || _loadFailed ? null : _createNew,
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
