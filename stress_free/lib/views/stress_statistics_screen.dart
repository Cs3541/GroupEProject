import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/journal_store.dart';
import '../models/stress_relief_techniques.dart';

//Shows the signed-in user's saved stress ratings from Firestore.
//Journals without a saved rating are excluded from statistics.
// Time periods are rolling windows ending on the user's current local date.
enum _TimePeriod { week, month, year, all }

class StressStatisticsScreen extends StatefulWidget {
  const StressStatisticsScreen({super.key, this.store});

  /// Optional for tests; normally the same JournalStore used by the journal UI.
  final JournalStore? store;

  @override
  State<StressStatisticsScreen> createState() =>
      _StressStatisticsScreenState();
}

class _StressStatisticsScreenState extends State<StressStatisticsScreen> {
  late final JournalStore _store;
  bool _loading = true;
  String? _error;
  List<MapEntry<String, int>> _dailyRatings = [];
  _TimePeriod _selectedPeriod = _TimePeriod.all;

  // Both the favorites and suggestion history are stored per Firebase UID.
  final SharedPreferencesAsync _favoritePreferences = SharedPreferencesAsync();
  Set<String> _favoriteIds = <String>{};
  StressReliefTechnique? _weeklyTechnique;
  bool _favoritesLoading = true;
  bool _favoriteSaving = false;
  bool _favoritesLoadFailed = false;
  bool _switchingSuggestion = false;

  // The Next button should only be enabled when another non-favorite
  // technique is available. It does not offer the same card again.
  bool get _canShowNextSuggestion => stressReliefTechniques.any(
        (technique) =>
            !_favoriteIds.contains(technique.id) &&
            technique.id != _weeklyTechnique?.id,
      );

  String get _favoritesStorageKey {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) {
      throw StateError('Sign in before using stress relief favorites.');
    }
    return 'stress_free_stress_relief_favorites_$uid';
  }

  String get _weeklyStorageKey {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) {
      throw StateError('Sign in before using stress relief suggestions.');
    }
    return 'stress_free_stress_relief_weekly_selection_$uid';
  }

  bool _isFavorite(String id) => _favoriteIds.contains(id);

  List<StressReliefTechnique> get _savedTechniques => stressReliefTechniques
      .where((technique) => _isFavorite(technique.id))
      .toList();

  // Normally keep the selected technique for the whole calendar week.
  // The Next button forces a new pick using the SAME stored history and
  // saves it as this week's active suggestion.
  Future<StressReliefTechnique?> _loadOrChooseWeeklyTechnique(
    Set<String> favorites, {
    bool forceNext = false,
  }) async {
    final weekStart = _formatDate(startOfSuggestionWeek(DateTime.now()));
    final raw = await _favoritePreferences.getString(_weeklyStorageKey);

    Map<String, dynamic> savedState = <String, dynamic>{};
    if (raw != null) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic>) savedState = decoded;
      } catch (error) {
        debugPrint('Invalid weekly suggestion history: $error');
      }
    }

    final validIds = stressReliefTechniques.map((technique) => technique.id).toSet();
    final storedIds = savedState['shownIds'];
    final shownIds = storedIds is List
        ? storedIds.whereType<String>().where(validIds.contains).toSet()
        : <String>{};
    final previousId = savedState['selectedId'] is String
        ? savedState['selectedId'] as String
        : null;

    // Keep this week's choice unchanged unless Next was explicitly pressed,
    // even if the user added it to Favorites midweek.
    if (!forceNext &&
        savedState['weekStart'] == weekStart &&
        previousId != null) {
      for (final technique in stressReliefTechniques) {
        if (technique.id == previousId) return technique;
      }
    }

    // A manual Next should never immediately repeat the current selection.
    // Include the previously selected ID if an older saved record lost it.
    if (forceNext && previousId != null) {
      shownIds.add(previousId);
    }

    final chosen = chooseNextStressReliefTechnique(
      shownIds: shownIds,
      favoriteIds: favorites,
      previousTechniqueId: previousId,
    );

    // One JSON record holds the current week, choice and full shown history.
    await _favoritePreferences.setString(
      _weeklyStorageKey,
      jsonEncode(<String, dynamic>{
        'weekStart': weekStart,
        'selectedId': chosen?.id,
        'shownIds': shownIds.toList()..sort(),
      }),
    );
    return chosen;
  }

  // Load favorites first because the weekly picker must exclude them.
  Future<void> _loadFavorites() async {
    setState(() {
      _favoritesLoading = true;
      _favoritesLoadFailed = false;
    });
    try {
      final saved = await _favoritePreferences.getStringList(
        _favoritesStorageKey,
      );
      // Remove obsolete IDs that no longer exist in the technique catalog.
      final validIds = stressReliefTechniques.map((item) => item.id).toSet();
      final favorites = (saved ?? <String>[])
          .where(validIds.contains)
          .toSet();
      final chosen = await _loadOrChooseWeeklyTechnique(favorites);
      debugPrint(
        'Weekly suggestions: ${stressReliefTechniques.length} available, '
        '${favorites.length} favorites, chosen=${chosen?.id ?? "none"}',
      );

      if (!mounted) return;
      setState(() {
        _favoriteIds = favorites;
        _weeklyTechnique = chosen;
        _favoritesLoading = false;
      });
    } catch (error) {
      debugPrint('Could not load favorites or weekly suggestion: $error');
      if (!mounted) return;
      setState(() {
        _favoritesLoading = false;
        _favoritesLoadFailed = true;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not load suggestions: $error')),
      );
    }
  }

  // Immediately switch to another unseen, non-favorite suggestion.
  // The selected ID and shown-history are persisted together, so this pick
  // remains on the card after a restart until another Next or a new week.
  Future<void> _showNextSuggestion() async {
    if (_favoritesLoading ||
        _favoritesLoadFailed ||
        _favoriteSaving ||
        _switchingSuggestion ||
        !_canShowNextSuggestion) {
      return;
    }

    setState(() => _switchingSuggestion = true);
    try {
      final next = await _loadOrChooseWeeklyTechnique(
        _favoriteIds,
        forceNext: true,
      );
      if (!mounted) return;
      setState(() => _weeklyTechnique = next);
    } catch (error) {
      debugPrint('Could not load next stress relief suggestion: $error');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not load next suggestion: $error')),
      );
    } finally {
      if (mounted) setState(() => _switchingSuggestion = false);
    }
  }

  Future<void> _toggleFavorite(String techniqueId) async {
    if (_favoritesLoading ||
        _favoritesLoadFailed ||
        _favoriteSaving ||
        _switchingSuggestion) {
      return;
    }

    final newFavorites = Set<String>.from(_favoriteIds);
    if (newFavorites.contains(techniqueId)) {
      newFavorites.remove(techniqueId);
    } else {
      newFavorites.add(techniqueId);
    }

    setState(() => _favoriteSaving = true);
    try {
      await _favoritePreferences.setStringList(
        _favoritesStorageKey,
        newFavorites.toList()..sort(),
      );
      if (!mounted) return;
      setState(() {
        _favoriteIds = newFavorites;
        _favoriteSaving = false;
      });
      // If everything was favorited, removing one can create an eligible pick.
      if (_weeklyTechnique == null) await _loadFavorites();
    } catch (error) {
      debugPrint('Could not save stress relief favorite: $error');
      if (!mounted) return;
      setState(() => _favoriteSaving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not save favorite: $error')),
      );
    }
  }

  // Show the original website address instead of opening the browser.
  void _openSource(String sourceUrl) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Original Guidance Website'),
        content: SingleChildScrollView(
          child: SelectableText(sourceUrl),
        ),
        actions: [
          TextButton.icon(
            icon: const Icon(Icons.copy),
            label: const Text('Copy Link'),
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: sourceUrl));
              if (!dialogContext.mounted) return;
              Navigator.of(dialogContext).pop();
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Source link copied')),
                );
              }
            },
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  void _showSavedTechnique(StressReliefTechnique technique) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(technique.title),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(technique.instructions),
              const SizedBox(height: 12),
              Text('Source: ${technique.sourceName}'),
            ],
          ),
        ),
        actions: [
          TextButton.icon(
            onPressed: () => _openSource(technique.sourceUrl),
            icon: const Icon(Icons.link),
            label: const Text('Show Link'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  // Number of calendar days to include, ending today (inclusive).
  // All Time has no date restriction.
  int? get _periodDays {
    switch (_selectedPeriod) {
      case _TimePeriod.week:
        return 7;
      case _TimePeriod.month:
        return 30;
      case _TimePeriod.year:
        return 365;
      case _TimePeriod.all:
        return null;
    }
  }

  String _formatDate(DateTime date) {
    final year = date.year.toString().padLeft(4, '0');
    final month = date.month.toString().padLeft(2, '0');
    final day = date.day.toString().padLeft(2, '0');
    return '$year-$month-$day';
  }

  @override
  void initState() {
    super.initState();
    _store = widget.store ?? JournalStore();
    _loadRatings();
    _loadFavorites();
  }

  Future<void> _loadRatings() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      // The Firestore-backed JournalStore returns {YYYY-MM-DD: 0..10}.
      final ratings = await _store.loadAllStressRatings();
      final sorted = ratings.entries.toList()
        ..sort((a, b) => a.key.compareTo(b.key));

      if (!mounted) return;
      setState(() {
        _dailyRatings = sorted;
        _loading = false;
      });
    } catch (error) {
      debugPrint('Could not load stress statistics: $error');
      if (!mounted) return;
      setState(() {
        _error = 'Could not load your ratings. Check Firebase login and '
            'Firestore permissions, then try again.';
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final weeklyTechnique = _weeklyTechnique;
    final favoriteTechniques = _savedTechniques;
    final suggestionWeekStart = startOfSuggestionWeek(DateTime.now());
    final suggestionWeekEnd = DateTime(
      suggestionWeekStart.year,
      suggestionWeekStart.month,
      suggestionWeekStart.day + 6,
    );

    // Date comparisons use UTC calendar dates to avoid daylight-saving
    // time errors. The user's local calendar date is the window endpoint.
    final now = DateTime.now();
    final today = DateTime.utc(now.year, now.month, now.day);
    final periodDays = _periodDays;
    final startDate = periodDays == null
        ? null
        : today.subtract(Duration(days: periodDays - 1));

    // Filter once, and use the SAME records for the graph and average.
    final ratings = startDate == null
        ? _dailyRatings
        : _dailyRatings.where((entry) {
            final parsed = DateTime.tryParse(entry.key);
            if (parsed == null) return false;
            final date = DateTime.utc(parsed.year, parsed.month, parsed.day);
            return !date.isBefore(startDate) && !date.isAfter(today);
          }).toList();

    final rangeLabel = startDate == null
        ? 'All saved journal dates'
        : '${_formatDate(startDate)} to ${_formatDate(today)}';

    final average = ratings.isEmpty
        ? null
        : ratings.fold<int>(0, (total, entry) => total + entry.value) /
            ratings.length;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Stress Statistics'),
        actions: [
          IconButton(
            tooltip: 'Refresh statistics',
            onPressed: _loading ||
                    _favoritesLoading ||
                    _favoriteSaving ||
                    _switchingSuggestion
                ? null
                : () {
                    _loadRatings();
                    _loadFavorites();
                  },
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.error_outline, size: 36),
                        const SizedBox(height: 12),
                        Text(_error!, textAlign: TextAlign.center),
                        const SizedBox(height: 12),
                        ElevatedButton(
                          onPressed: _loadRatings,
                          child: const Text('Retry'),
                        ),
                      ],
                    ),
                  ),
                )
              : SafeArea(
                  child: ListView(
                    padding: const EdgeInsets.all(20),
                    children: [
                      Text('Your stress overview',
                          style: theme.textTheme.headlineSmall),
                      const SizedBox(height: 16),

                      // One dropdown controls both the chart and the average.
                      InputDecorator(
                        decoration: const InputDecoration(
                          labelText: 'Time Period',
                          border: OutlineInputBorder(),
                          contentPadding: EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                        ),
                        child: DropdownButtonHideUnderline(
                          child: DropdownButton<_TimePeriod>(
                            value: _selectedPeriod,
                            isExpanded: true,
                            items: const [
                              DropdownMenuItem(
                                value: _TimePeriod.week,
                                child: Text('Past Week (7 days)'),
                              ),
                              DropdownMenuItem(
                                value: _TimePeriod.month,
                                child: Text('Past Month (30 days)'),
                              ),
                              DropdownMenuItem(
                                value: _TimePeriod.year,
                                child: Text('Past Year (365 days)'),
                              ),
                              DropdownMenuItem(
                                value: _TimePeriod.all,
                                child: Text('All Time'),
                              ),
                            ],
                            onChanged: (period) {
                              if (period == null) return;
                              setState(() => _selectedPeriod = period);
                            },
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Showing: $rangeLabel',
                        style: theme.textTheme.bodySmall,
                      ),
                      const SizedBox(height: 16),
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(20),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Average Stress Level',
                                  style: theme.textTheme.titleMedium),
                              const SizedBox(height: 8),
                              Text(
                                average == null
                                    ? '-- / 10'
                                    : '${average.toStringAsFixed(1)} / 10',
                                style: theme.textTheme.headlineLarge?.copyWith(
                                  fontWeight: FontWeight.bold,
                                  color: theme.colorScheme.primary,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                ratings.isEmpty
                                    ? 'No stress ratings for this time period.'
                                    : 'Based on ${ratings.length} rated '
                                        '${ratings.length == 1 ? 'journal' : 'journals'}.',
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),

                      // Weekly sourced suggestion + heart button.
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(20),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  const Icon(Icons.eco, color: Colors.green, size: 28),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      'Stress Relief Suggestion',
                                      style: theme.textTheme.titleMedium,
                                    ),
                                  ),
                                  if (weeklyTechnique != null)
                                    IconButton(
                                      tooltip: _isFavorite(weeklyTechnique.id)
                                          ? 'Remove from favorites'
                                          : 'Add to favorites',
                                      onPressed: _favoritesLoading ||
                                              _favoritesLoadFailed ||
                                              _favoriteSaving ||
                                              _switchingSuggestion
                                          ? null
                                          : () => _toggleFavorite(weeklyTechnique.id),
                                      icon: Icon(
                                        _isFavorite(weeklyTechnique.id)
                                            ? Icons.favorite
                                            : Icons.favorite_border,
                                        color: Colors.red,
                                      ),
                                    ),
                                ],
                              ),
                              Text(
                                'Weekly pick: ${_formatDate(suggestionWeekStart)} '
                                'to ${_formatDate(suggestionWeekEnd)}',
                                style: theme.textTheme.bodySmall,
                              ),
                              const SizedBox(height: 12),
                              if (_favoritesLoading)
                                const Center(child: CircularProgressIndicator())
                              else if (_favoritesLoadFailed)
                                Row(
                                  children: [
                                    const Expanded(
                                      child: Text('Could not load weekly suggestion.'),
                                    ),
                                    TextButton(
                                      onPressed: _loadFavorites,
                                      child: const Text('Retry'),
                                    ),
                                  ],
                                )
                              else if (weeklyTechnique == null)
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      stressReliefTechniques.isEmpty
                                          ? 'No techniques are loaded. Check that '
                                              'lib/models/stress_relief_techniques.dart '
                                              'contains the suggestion catalog.'
                                          : favoriteTechniques.length ==
                                                  stressReliefTechniques.length
                                              ? 'Every available technique is in your '
                                                  'Favorites. Remove one to get a new pick.'
                                              : 'No weekly suggestion was selected. '
                                                  'Reload to try choosing an available technique.',
                                    ),
                                    const SizedBox(height: 8),
                                    TextButton.icon(
                                      icon: const Icon(Icons.refresh),
                                      label: const Text('Reload suggestion'),
                                      onPressed: _loadFavorites,
                                    ),
                                  ],
                                )
                              else ...[
                                Text(
                                  weeklyTechnique.title,
                                  style: theme.textTheme.titleSmall,
                                ),
                                const SizedBox(height: 8),
                                Text(weeklyTechnique.instructions),
                                const SizedBox(height: 12),
                                Text(
                                  'Source: ${weeklyTechnique.sourceName}',
                                  style: theme.textTheme.bodySmall,
                                ),
                                Align(
                                  alignment: Alignment.centerLeft,
                                  child: TextButton.icon(
                                    onPressed: () => _openSource(
                                      weeklyTechnique.sourceUrl,
                                    ),
                                    icon: const Icon(Icons.link, size: 18),
                                    label: const Text('Show Original Source Link'),
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Align(
                                  alignment: Alignment.centerRight,
                                  child: OutlinedButton.icon(
                                    icon: const Icon(Icons.navigate_next),
                                    label: const Text('Next Suggestion'),
                                    onPressed: _favoritesLoading ||
                                            _favoritesLoadFailed ||
                                            _favoriteSaving ||
                                            _switchingSuggestion ||
                                            !_canShowNextSuggestion
                                        ? null
                                        : _showNextSuggestion,
                                  ),
                                ),
                                if (_switchingSuggestion) ...[
                                  const SizedBox(height: 4),
                                  const LinearProgressIndicator(),
                                ],
                                if (!_canShowNextSuggestion) ...[
                                  const SizedBox(height: 4),
                                  Text(
                                    'No other non-favorite techniques are available.',
                                    style: theme.textTheme.bodySmall,
                                  ),
                                ],
                                if (_isFavorite(weeklyTechnique.id)) ...[
                                  const SizedBox(height: 8),
                                  const Chip(
                                    avatar: Icon(Icons.favorite, color: Colors.red),
                                    label: Text('Favorite'),
                                  ),
                                ],
                                if (_favoriteSaving) ...[
                                  const SizedBox(height: 8),
                                  const LinearProgressIndicator(),
                                ],
                              ],
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'Favorite Stress Relief Suggestions',
                        style: theme.textTheme.titleLarge,
                      ),
                      const SizedBox(height: 8),
                      if (_favoritesLoading)
                        const Center(child: CircularProgressIndicator())
                      else if (_favoritesLoadFailed)
                        Row(
                          children: [
                            const Expanded(
                              child: Text('Could not load favorites.'),
                            ),
                            TextButton(
                              onPressed: _loadFavorites,
                              child: const Text('Retry'),
                            ),
                          ],
                        )
                      else if (favoriteTechniques.isEmpty)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 8),
                          child: Text(
                            'No favorites saved yet. Tap the heart next to a '
                            'suggestion to add it here.',
                          ),
                        )
                      else
                        ...favoriteTechniques.map(
                          (technique) => Card(
                            child: ListTile(
                              leading: const Icon(
                                Icons.favorite,
                                color: Colors.red,
                              ),
                              title: Text(technique.title),
                              subtitle: const Text('Tap to view the technique'),
                              onTap: () => _showSavedTechnique(technique),
                              trailing: IconButton(
                                tooltip: 'Remove from favorites',
                                onPressed: _favoriteSaving || _switchingSuggestion
                                    ? null
                                    : () => _toggleFavorite(technique.id),
                                icon: const Icon(
                                  Icons.favorite,
                                  color: Colors.red,
                                ),
                              ),
                            ),
                          ),
                        ),
                      const SizedBox(height: 20),
                      Text('Daily stress trend',
                          style: theme.textTheme.titleLarge),
                      const SizedBox(height: 8),
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: ratings.isEmpty
                              ? const SizedBox(
                                  height: 220,
                                  child: Center(
                                    child: Text(
                                      'No saved stress ratings in this period.\n'
                                      'Choose another period or rate a journal.',
                                      textAlign: TextAlign.center,
                                    ),
                                  ),
                                )
                              : Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Text('Stress level (0–10)',
                                        style: theme.textTheme.bodySmall),
                                    const SizedBox(height: 8),
                                    SizedBox(
                                      height: 270,
                                      child: _StressLineChart(
                                        ratings: ratings,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    Text('Date (YYYY-MM-DD)',
                                        textAlign: TextAlign.center,
                                        style: theme.textTheme.bodySmall),
                                  ],
                                ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Each point shows a saved rating for one journal date. '
                        'Only journals with a rating in the selected period are included.',
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
    );
  }
}

///Uses Flutter's built-in drawing APIs; no extra chart package required.
//Dates are ordered chronologically and plotted as equally spaced categories.
class _StressLineChart extends StatelessWidget {
  const _StressLineChart({required this.ratings});

  final List<MapEntry<String, int>> ratings;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return LayoutBuilder(
      builder: (context, constraints) {
        final contentWidth = math.max(
          constraints.maxWidth,
          math.max(320.0, ratings.length * 76.0 + 48.0),
        );

        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: SizedBox(
            width: contentWidth,
            height: 270,
            child: CustomPaint(
              painter: _StressChartPainter(
                ratings: ratings,
                lineColor: colors.primary,
                gridColor: colors.outlineVariant,
                textColor: colors.onSurfaceVariant,
              ),
            ),
          ),
        );
      },
    );
  }
}

class _StressChartPainter extends CustomPainter {
  const _StressChartPainter({
    required this.ratings,
    required this.lineColor,
    required this.gridColor,
    required this.textColor,
  });

  final List<MapEntry<String, int>> ratings;
  final Color lineColor;
  final Color gridColor;
  final Color textColor;

  @override
  void paint(Canvas canvas, Size size) {
    const left = 38.0;
    const right = 24.0;
    const top = 22.0;
    const bottom = 54.0;
    final plotWidth = size.width - left - right;
    final plotHeight = size.height - top - bottom;
    final baseline = top + plotHeight;

    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 1;
    final axisPaint = Paint()
      ..color = textColor
      ..strokeWidth = 1.2;

    double yFor(int rating) => top + (10 - rating) * plotHeight / 10;
    double xFor(int index) => ratings.length == 1
        ? left + plotWidth / 2
        : left + index * plotWidth / (ratings.length - 1);

    // Y-axis ticks and horizontal guides: 0, 2, 4, 6, 8, 10.
    for (int value = 0; value <= 10; value += 2) {
      final y = yFor(value);
      canvas.drawLine(Offset(left, y), Offset(size.width - right, y), gridPaint);
      _drawText(
        canvas,
        '$value',
        Offset(left - 10, y),
        align: TextAlign.right,
        anchor: _TextAnchor.rightCenter,
      );
    }

    canvas.drawLine(Offset(left, top), Offset(left, baseline), axisPaint);
    canvas.drawLine(
      Offset(left, baseline),
      Offset(size.width - right, baseline),
      axisPaint,
    );

    final linePaint = Paint()
      ..color = lineColor
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    final dotPaint = Paint()..color = lineColor;

    final path = Path();
    for (var i = 0; i < ratings.length; i++) {
      final point = Offset(xFor(i), yFor(ratings[i].value));
      if (i == 0) {
        path.moveTo(point.dx, point.dy);
      } else {
        path.lineTo(point.dx, point.dy);
      }
    }
    canvas.drawPath(path, linePaint);

    for (var i = 0; i < ratings.length; i++) {
      final date = ratings[i].key;
      final value = ratings[i].value;
      final x = xFor(i);
      final y = yFor(value);
      canvas.drawCircle(Offset(x, y), 4.7, dotPaint);

      // Show the saved numeric rating alongside each dot.
      _drawText(
        canvas,
        '$value',
        Offset(x, value >= 9 ? y + 9 : y - 9),
        align: TextAlign.center,
        anchor: value >= 9 ? _TextAnchor.topCenter : _TextAnchor.bottomCenter,
      );

      // Split the full YYYY-MM-DD date across two lines to avoid overlap.
      final parts = date.split('-');
      final label = parts.length == 3
          ? '${parts[1]}-${parts[2]}\n${parts[0]}'
          : date;
      _drawText(
        canvas,
        label,
        Offset(x, baseline + 8),
        align: TextAlign.center,
        anchor: _TextAnchor.topCenter,
      );
    }
  }

  void _drawText(
    Canvas canvas,
    String text,
    Offset anchorPoint, {
    required TextAlign align,
    required _TextAnchor anchor,
  }) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(color: textColor, fontSize: 11, height: 1.15),
      ),
      textAlign: align,
      textDirection: TextDirection.ltr,
    )..layout();

    late Offset offset;
    if (anchor == _TextAnchor.topCenter) {
      offset = Offset(anchorPoint.dx - painter.width / 2, anchorPoint.dy);
    } else if (anchor == _TextAnchor.bottomCenter) {
      offset = Offset(
        anchorPoint.dx - painter.width / 2,
        anchorPoint.dy - painter.height,
      );
    } else {
      offset = Offset(
        anchorPoint.dx - painter.width,
        anchorPoint.dy - painter.height / 2,
      );
    }
    painter.paint(canvas, offset);
  }

  @override
  bool shouldRepaint(covariant _StressChartPainter oldDelegate) =>
      oldDelegate.ratings != ratings ||
      oldDelegate.lineColor != lineColor ||
      oldDelegate.gridColor != gridColor ||
      oldDelegate.textColor != textColor;
}

enum _TextAnchor { topCenter, bottomCenter, rightCenter }
