
import 'dart:async';

import 'package:flutter/material.dart';

import '../models/journal_preferences_store.dart';
import '../models/journal_store.dart';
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

  final TextEditingController _searchController =
      TextEditingController();

  Map<String, String> _entries = {};

  bool _loading = true;
  bool _loadFailed = false;
  bool _searchBusy = false;
  bool _creatingNew = false;

  @override
  void initState() {
    super.initState();

    _store = widget.store ?? JournalStore();
    _preferences =
        widget.preferences ?? JournalPreferencesStore();

    _settings = JournalSettingsPresenter(
      journals: _store,
      preferences: _preferences,
    );

    _refreshEntries();
  }

  
  // LOAD JOURNAL ENTRIES
  

  Future<void> _refreshEntries() async {
    setState(() {
      _loading = true;
      _loadFailed = false;
    });

    try {
      final entries = await _store.loadAll();
      await _settings.loadFont();

      if (!mounted) return;

      setState(() {
        _entries = entries;
        _loading = false;
      });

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

  
  // JOURNAL SETTINGS
  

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

    if (mounted) {
      await _refreshEntries();
    }
  }

  // Display a message to the user.
  void _showMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  
  // DELETE JOURNAL
  

  Future<void> _confirmDeleteEntry(String date) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete journal entry?'),
        content: Text(
          'Are you sure you want to delete the entry for $date?',
        ),
        actions: [
          TextButton(
            onPressed: () =>
                Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () =>
                Navigator.of(dialogContext).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    try {
      await _store.deleteEntry(date);

      if (mounted) {
        await _refreshEntries();
      }
    } catch (error) {
      if (mounted) {
        _showMessage('Could not delete journal: $error');
      }
    }
  }


  // OPEN JOURNAL EDITOR
  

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

    if (mounted) {
      await _refreshEntries();
    }
  }

  
  // SHARED CALENDAR FUNCTIONS
  

  // Convert a DateTime into YYYY-MM-DD.
  String _formatDate(DateTime date) {
    final year = date.year.toString().padLeft(4, '0');
    final month = date.month.toString().padLeft(2, '0');
    final day = date.day.toString().padLeft(2, '0');

    return '$year-$month-$day';
  }

  // Shared calendar for both searching and creating journals.
  Future<DateTime?> _showJournalCalendar({
    required DateTime initialDate,
    required String title,
  }) {
    final firstDate = DateTime(1900);
    final lastDate = DateTime(2100, 12, 31);

    // Ensure the initial date is inside the allowed range.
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

  
  // PICK DATE FOR SEARCH
  

  Future<void> _pickSearchDate() async {
    final initialDate =
        DateTime.tryParse(_searchController.text.trim()) ??
        DateTime.now();

    final selectedDate = await _showJournalCalendar(
      initialDate: initialDate,
      title: 'Select Journal Date',
    );

    if (!mounted || selectedDate == null) return;

    _searchController.text = _formatDate(selectedDate);
  }

  
  // SEARCH JOURNALS BY DATE
  

  Future<void> _viewByDate() async {
    if (_loading || _loadFailed || _searchBusy) return;

    if (_searchController.text.trim().isEmpty) return;

    final date = validatedDate(_searchController.text);

    if (date == null) {
      _showMessage('Enter a valid date as YYYY-MM-DD.');
      return;
    }

    // Open an existing journal.
    if (_entries.containsKey(date)) {
      await _openEditor(date);
      return;
    }

    // Ask before creating a journal for a missing date.
    setState(() {
      _searchBusy = true;
    });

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
              onPressed: () =>
                  Navigator.of(dialogContext).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () =>
                  Navigator.of(dialogContext).pop(true),
              child: const Text('Yes, create'),
            ),
          ],
        ),
      );

      if (!mounted || shouldCreate != true) return;

      try {
        await _store.saveEntry(date, '');
      } catch (error) {
        if (mounted) {
          _showMessage('Could not create journal: $error');
        }
        return;
      }

      if (!mounted) return;

      setState(() {
        _entries[date] = '';
      });

      await _openEditor(date);
    } finally {
      if (mounted) {
        setState(() {
          _searchBusy = false;
        });
      }
    }
  }

  // ---------------------------------------
  // CREATE NEW JOURNAL
  // ---------------------------------------

  Future<void> _createNew() async {
    if (_loading ||
        _loadFailed ||
        _searchBusy ||
        _creatingNew) {
      return;
    }

    setState(() {
      _creatingNew = true;
    });

    try {
      final today = DateTime.now();
      final todayString = _formatDate(today);

      // No journal exists today: create one normally.
      if (!_entries.containsKey(todayString)) {
        await _openEditor(todayString);
        return;
      }

      // A journal already exists today.
      // Ask whether the user wants another date.
      final shouldCreate = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Journal Already Exists'),
          content: Text(
            'You already have a journal for $todayString. '
            'Would you like to create a new journal '
            'for a different date?',
          ),
          actions: [
            TextButton(
              onPressed: () =>
                  Navigator.of(dialogContext).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () =>
                  Navigator.of(dialogContext).pop(true),
              child: const Text('Choose Date'),
            ),
          ],
        ),
      );

      // Cancel leaves everything unchanged.
      if (!mounted || shouldCreate != true) return;

      // Open the shared calendar.
      // Start at tomorrow, but allow other dates too.
      final selectedDate = await _showJournalCalendar(
        initialDate: today.add(const Duration(days: 1)),
        title: 'Select a Date for New Journal',
      );

      if (!mounted || selectedDate == null) return;

      final dateString = _formatDate(selectedDate);

      // Never open an existing journal as a new entry.
      if (_entries.containsKey(dateString)) {
        _showMessage(
          'A journal already exists for $dateString. '
          'Please select another date.',
        );
        return;
      }

      // Open an empty journal for the selected date.
      await _openEditor(dateString);
    } finally {
      if (mounted) {
        setState(() {
          _creatingNew = false;
        });
      }
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    _settings.dispose();
    super.dispose();
  }

  // ---------------------------------------
  // JOURNAL SCREEN UI
  // ---------------------------------------

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final dates = _entries.keys.toList()
      ..sort((a, b) => b.compareTo(a));

    return Scaffold(
      appBar: AppBar(
        backgroundColor:
            const Color.fromARGB(255, 0, 203, 182),

        title: const Text('Reflective Journaling'),
        centerTitle: true,
        leadingWidth: 100,

        // Return to Home.
        leading: TextButton.icon(
          onPressed: () {
            Navigator.pushReplacement(
              context,
              MaterialPageRoute(
                builder: (_) => HomePage(),
              ),
            );
          },
          icon: const Icon(
            Icons.arrow_back,
            size: 18,
          ),
          label: const Text(
            'Home',
            style: TextStyle(color: Colors.black),
          ),
          style: TextButton.styleFrom(
            padding: const EdgeInsets.only(left: 8),
            alignment: Alignment.centerLeft,
            iconColor: Colors.black,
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

      
      // JOURNAL CONTENT
      

      body: _loading || _loadFailed
          ? Center(
              child: _loading
                  ? const CircularProgressIndicator()
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text(
                          'Could not load journals. '
                          'Please try again.',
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
                // Date search.
                const Text('Find an entry by date'),

                const SizedBox(height: 8),

                TextField(
                  controller: _searchController,
                  readOnly: true,
                  onTap:
                      _searchBusy ? null : _pickSearchDate,
                  decoration: InputDecoration(
                    border: const OutlineInputBorder(),
                    labelText: 'Entry date',
                    hintText: 'YYYY-MM-DD',
                    suffixIcon: IconButton(
                      tooltip: 'Select date',
                      icon: const Icon(
                        Icons.calendar_month,
                      ),
                      onPressed: _searchBusy
                          ? null
                          : _pickSearchDate,
                    ),
                  ),
                ),

                const SizedBox(height: 8),

                ElevatedButton(
                  onPressed:
                      _searchBusy ? null : _viewByDate,
                  child: const Text('View'),
                ),

                const SizedBox(height: 24),

                // Recent journals.
                Text(
                  'Recent entries',
                  style: Theme.of(context)
                      .textTheme
                      .titleLarge,
                ),

                const SizedBox(height: 8),

                if (dates.isEmpty)
                  const Text(
                    'No journal entries yet. '
                    'Tap + to start writing.',
                  )
                else
                  ...dates.take(10).map(
                    (date) => Card(
                      child: ListTile(
                        title: Text(
                          date,
                          style: TextStyle(
                            fontFamily:
                                _settings.font.family,
                          ),
                        ),

                        subtitle: Text(
                          _entries[date]!.trim().isEmpty
                              ? '(Empty entry)'
                              : _entries[date]!
                                  .replaceAll('\n', ' '),
                          maxLines: 2,
                          overflow:
                              TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily:
                                _settings.font.family,
                          ),
                        ),

                        trailing: IconButton(
                          tooltip:
                              'Delete entry for $date',
                          icon: const Icon(
                            Icons.delete_outline,
                            color: Colors.red,
                          ),
                          onPressed: () =>
                              _confirmDeleteEntry(date),
                        ),

                        onTap: () => _openEditor(date),
                      ),
                    ),
                  ),

                const SizedBox(height: 24),

                // Favorite journals placeholder.
                Text(
                  'Favorite journals',
                  style: Theme.of(context)
                      .textTheme
                      .titleLarge,
                ),

                const Text(
                  'Favorites will be added '
                  'in a future user story.',
                ),
              ],
            ),

    
      // NEW ENTRY AND STATISTICS BUTTONS
    

      floatingActionButton: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          FloatingActionButton.extended(
            heroTag: 'journal_new_entry',
            onPressed: _loading ||
                    _loadFailed ||
                    _creatingNew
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
                  builder: (_) =>
                      const StressStatisticsScreen(),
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
