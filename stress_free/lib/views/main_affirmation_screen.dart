
import 'package:flutter/material.dart';
import 'package:stress_free/views/notification_settings_screen.dart';
import '../presenters/affirmation_presenter.dart';
import '../models/affirmation_model.dart';
import '../views/homescreen.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../models/notification_settings_model.dart';
import '../models/affirmation_notification_service.dart';

class MainAffirmationScreen extends StatefulWidget {
  const MainAffirmationScreen({super.key});

  @override
  State<MainAffirmationScreen> createState() =>
      _MainAffirmationScreenState();
}

class _MainAffirmationScreenState
    extends State<MainAffirmationScreen> {
  final AffirmationPresenter _presenter = AffirmationPresenter();

  List<Affirmation> _affirmations = [];
  bool _isLoading = true;

  final List<String> _categories = [
    "All",
    "Favorites",
    "Motivation",
    "Self-love",
    "Confidence",
    "Peace",
    "Success",
  ];

  String? _selectedCategory = 'All';

  @override
  void initState() {
    super.initState();
    _loadAffirmations();
  }

  Future<void> _loadAffirmations() async {
    final user = FirebaseAuth.instance.currentUser;

    if (user == null) {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
      return;
    }

    final userId = user.uid;

    try {
      final affirmations =
          await _presenter.loadAffirmations(userId);

      final settings =
          await NotificationSettingsModel.loadForUser(userId);

      await AffirmationNotificationService.instance
          .scheduleAffirmations(
        userId: userId,
        settings: settings,
      );

      if (!mounted) return;

      setState(() {
        _affirmations = affirmations;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _isLoading = false;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Unable to load affirmations.'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    if (_isLoading) {
      return const Scaffold(
        body: Center(
          child: CircularProgressIndicator(),
        ),
      );
    }

    final displayedAffirmations =
        _selectedCategory == 'All'
            ? _affirmations
            : _selectedCategory == 'Favorites'
                ? _affirmations
                    .where((a) => a.isFavorite)
                    .toList()
                : _affirmations
                    .where(
                      (a) => a.category == _selectedCategory,
                    )
                    .toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text("Affirmations"),
        centerTitle: true,
        leadingWidth: 100,
        leading: TextButton.icon(
          onPressed: () {
            Navigator.pushReplacement(
              context,
              MaterialPageRoute(
                builder: (context) => const HomePage(),
              ),
            );
          },
          icon: const Icon(Icons.arrow_back, size: 18),
          label: Text(
            'Home',
            style: TextStyle(
              color: colorScheme.onPrimary,
            ),
          ),
          style: TextButton.styleFrom(
            padding: const EdgeInsets.only(left: 8.0),
            alignment: Alignment.centerLeft,
            iconColor: colorScheme.onPrimary,
          ),
        ),
        actions: [
          IconButton(
            tooltip: "Notification Settings",
            icon: const Icon(Icons.settings),
            onPressed: () async {
              await Navigator.push<void>(
                context,
                MaterialPageRoute(
                  builder: (_) => AffirmationSettingsScreen(),
                ),
              );

              if (!mounted) return;
              setState(() {});
            },
          ),
        ],
      ),

      body: Column(
        children: [
          const SizedBox(height: 8),

          DropdownButton<String>(
            value: _selectedCategory,
            dropdownColor: colorScheme.surface,
            style: TextStyle(
              color: colorScheme.onSurface,
            ),
            iconEnabledColor: colorScheme.secondary,
            items: _categories.map((String category) {
              return DropdownMenuItem<String>(
                value: category,
                child: Text(category),
              );
            }).toList(),
            onChanged: (String? newValue) {
              setState(() {
                _selectedCategory = newValue;
              });
            },
          ),

          Expanded(
            child: displayedAffirmations.isEmpty
                ? Center(
                    child: Text(
                      "No affirmations available.",
                      style: TextStyle(
                        color: colorScheme.onSurface,
                      ),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.all(16),
                    itemCount: displayedAffirmations.length,
                    itemBuilder: (
                      BuildContext context,
                      int index,
                    ) {
                      final affirmation =
                          displayedAffirmations[index];

                      return Container(
                        margin: const EdgeInsets.only(
                          bottom: 16,
                        ),

                        decoration: BoxDecoration(
                          border: Border.all(
                            color: colorScheme.secondary,
                            width: 1.5,
                          ),
                          borderRadius: BorderRadius.circular(12),
                          color: colorScheme.surface,
                        ),

                        child: Stack(
                          children: [
                            Padding(
                              padding:
                                  const EdgeInsets.symmetric(
                                horizontal: 40,
                                vertical: 28,
                              ),
                              child: SizedBox(
                                width: double.infinity,
                                child: SelectableText(
                                  affirmation.text,
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: 18,
                                    fontWeight:
                                        affirmation.isFavorite
                                            ? FontWeight.bold
                                            : FontWeight.normal,
                                    color: colorScheme.onSurface,
                                  ),
                                ),
                              ),
                            ),

                            Positioned(
                              top: 4,
                              right: 4,
                              child: IconButton(
                                tooltip: affirmation.isFavorite
                                    ? 'Remove from favorites'
                                    : 'Add to favorites',

                                icon: Icon(
                                  affirmation.isFavorite
                                      ? Icons.star
                                      : Icons.star_border,
                                  color: colorScheme.tertiary,
                                  size: 28,
                                ),

                                onPressed: () async {
                                  final previousValue =
                                      affirmation.isFavorite;

                                  setState(() {
                                    affirmation.isFavorite =
                                        !previousValue;
                                  });

                                  final userId = FirebaseAuth
                                      .instance.currentUser!.uid;

                                  try {
                                    await _presenter.toggleFavorite(
                                      userId,
                                      affirmation,
                                    );

                                    final settings =
                                        await NotificationSettingsModel
                                            .loadForUser(userId);

                                    if (settings.isFavoritesOnly) {
                                      await AffirmationNotificationService
                                          .instance
                                          .scheduleAffirmations(
                                        userId: userId,
                                        settings: settings,
                                      );
                                    }
                                  } catch (e) {
                                    if (!mounted) return;

                                    setState(() {
                                      affirmation.isFavorite =
                                          previousValue;
                                    });

                                    ScaffoldMessenger.of(context)
                                        .showSnackBar(
                                      const SnackBar(
                                        content: Text(
                                          'Unable to update favorite.',
                                        ),
                                      ),
                                    );
                                  }
                                },
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
