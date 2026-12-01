import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/journal_store.dart';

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

  // Current suggestion. A stable ID allows additional techniques later.
  static const String _techniqueId = 'slow_breathing';
  static const String _techniqueTitle = 'Slow Breathing';
  static const String _techniqueInstructions =
      'Sit comfortably and relax your shoulders. '
      'Breathe in gently for 4 seconds, then '
      'breathe out slowly for 6 seconds. '
      'Repeat for 1–2 minutes at a comfortable pace.';

  // Favorites are saved on this device, separately for each signed-in user.
  final SharedPreferencesAsync _favoritePreferences = SharedPreferencesAsync();
  Set<String> _favoriteIds = <String>{};
  bool _favoritesLoading = true;
  bool _favoriteSaving = false;
  bool _favoritesLoadFailed = false;

  String get _favoritesStorageKey {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) {
      throw StateError('Sign in before using stress relief favorites.');
    }
    return 'stress_free_stress_relief_favorites_$uid';
  }

  bool get _isFavorite => _favoriteIds.contains(_techniqueId);

  Future<void> _loadFavorites() async {
    setState(() {
      _favoritesLoading = true;
      _favoritesLoadFailed = false;
    });
    try {
      final saved = await _favoritePreferences.getStringList(
        _favoritesStorageKey,
      );
      if (!mounted) return;
      setState(() {
        _favoriteIds = (saved ?? <String>[]).toSet();
        _favoritesLoading = false;
        _favoritesLoadFailed = false;
      });
    } catch (error) {
      debugPrint('Could not load stress relief favorites: $error');
      if (!mounted) return;
      setState(() {
        _favoritesLoading = false;
        _favoritesLoadFailed = true;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not load favorites: $error')),
      );
    }
  }

  Future<void> _toggleFavorite() async {
    if (_favoritesLoading || _favoritesLoadFailed || _favoriteSaving) return;

    final newFavorites = Set<String>.from(_favoriteIds);
    if (newFavorites.contains(_techniqueId)) {
      newFavorites.remove(_techniqueId);
    } else {
      newFavorites.add(_techniqueId);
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
    } catch (error) {
      debugPrint('Could not save stress relief favorite: $error');
      if (!mounted) return;
      setState(() => _favoriteSaving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not save favorite: $error')),
      );
    }
  }

  void _showSavedTechnique() {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text(_techniqueTitle),
        content: const Text(_techniqueInstructions),
        actions: [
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
            onPressed: _loading ? null : _loadRatings,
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

                      // User Stories 2 and 4: suggestion and saved favorites.
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(20),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  const Icon(
                                    Icons.eco,
                                    color: Colors.green,
                                    size: 28,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      'Stress Relief Suggestion',
                                      style: theme.textTheme.titleMedium,
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: _isFavorite
                                        ? 'Remove from favorites'
                                        : 'Add to favorites',
                                    onPressed: _favoritesLoading ||
                                            _favoritesLoadFailed ||
                                            _favoriteSaving
                                        ? null
                                        : _toggleFavorite,
                                    icon: Icon(
                                      _isFavorite
                                          ? Icons.favorite
                                          : Icons.favorite_border,
                                      color: Colors.red,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              Text(
                                _techniqueTitle,
                                style: theme.textTheme.titleSmall,
                              ),
                              const SizedBox(height: 8),
                              const Text(_techniqueInstructions),
                              if (_isFavorite) ...[
                                const SizedBox(height: 12),
                                const Chip(
                                  avatar: Icon(Icons.favorite, color: Colors.red),
                                  label: Text('Favorite'),
                                ),
                              ],
                              if (_favoritesLoading || _favoriteSaving) ...[
                                const SizedBox(height: 8),
                                const LinearProgressIndicator(),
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
                      else if (!_isFavorite)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 8),
                          child: Text(
                            'No favorites saved yet. Tap the heart next to a '
                            'suggestion to add it here.',
                          ),
                        )
                      else
                        Card(
                          child: ListTile(
                            leading: const Icon(
                              Icons.favorite,
                              color: Colors.red,
                            ),
                            title: const Text(_techniqueTitle),
                            subtitle: const Text('Tap to view the technique'),
                            onTap: _showSavedTechnique,
                            trailing: IconButton(
                              tooltip: 'Remove from favorites',
                              onPressed: _favoriteSaving ? null : _toggleFavorite,
                              icon: const Icon(Icons.favorite, color: Colors.red),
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
