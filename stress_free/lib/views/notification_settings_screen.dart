import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../models/notification_settings_model.dart';
import '../presenters/notification_settings_presenter.dart';
import '../models/affirmation_model.dart';

class AffirmationSettingsScreen extends StatefulWidget {
  const AffirmationSettingsScreen({super.key});

  @override
  State<AffirmationSettingsScreen> createState() =>
      _AffirmationSettingsScreenState();
}

class _AffirmationSettingsScreenState
    extends State<AffirmationSettingsScreen>
    implements NotificationView {

  late NotificationSettingsModel model;
  late NotificationPresenter presenter;

  bool _isLoading = true;
  bool _isSaving = false;

  // Temporary category selections for the dialog.
  late List<String> _temporaryCategories;

  @override
  void initState() {
    super.initState();

    model = NotificationSettingsModel();

    presenter = NotificationPresenter(
      view: this,
      model: model,
    );

    presenter.loadSettings();
  }

  // Called when settings finish loading.
  @override
  void onSettingsLoaded() {
    if (!mounted) return;

    setState(() {
      _isLoading = false;
    });
  }

  // Called when settings finish saving.
  @override
  void onSettingsSaved() {
    if (!mounted) return;

    setState(() {
      _isSaving = false;
    });

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Settings saved'),
      ),
    );
  }

  // Called when something goes wrong.
  @override
  void onError(String message) {
    if (!mounted) return;

    setState(() {
      _isLoading = false;
      _isSaving = false;
    });

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Colors.red.shade700,
      ),
    );
  }

  // Update settings locally without saving immediately.
  void _updateSettings(VoidCallback update) {
    setState(update);
  }

  // Save all settings.
  Future<void> _saveSettings() async {
    if (_isSaving) return;

    if (model.isNotificationsEnabled &&
        model.selectedCategories.isEmpty) {
      _showWarning(
        'At least one category must be selected.',
      );
      return;
    }

    if (model.isFavoritesOnly && model.isNotificationsEnabled) {
      try {
        final hasFavorites = await _hasFavorites();

        if (!mounted) return;

        if (!hasFavorites) {
          _showWarning(
            'At least one affirmation must be marked as favorite.',
          );
          return;
        }
      } catch (e) {
        if (!mounted) return;

        _showWarning(
          'Unable to check your favorites. Please try again.',
        );
        return;
      }
    }

    setState(() {
      _isSaving = true;
    });

    await presenter.saveSettings();
  }

  // Open category selection dialog.
  void _showNotificationCategorySelector() {

    // Copy existing categories so changes aren't applied
    // until the user confirms.
    _temporaryCategories =
        List<String>.from(model.selectedCategories);

    showDialog(
      context: context,
      builder: (dialogContext) {

        return StatefulBuilder(
          builder: (context, setDialogState) {

            return AlertDialog(
              title: const Text('Select Categories'),

              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,

                  children: NotificationSettingsModel
                      .availableCategories
                      .map((category) {

                    return CheckboxListTile(
                      title: Text(category),

                      value: _temporaryCategories
                          .contains(category),

                      onChanged: (value) {
                        setDialogState(() {
                          if (value == true) {
                            if (!_temporaryCategories
                                .contains(category)) {
                              _temporaryCategories.add(category);
                            }
                          } else {
                            _temporaryCategories
                                .remove(category);
                          }
                        });
                      },
                    );
                  }).toList(),
                ),
              ),

              actions: [

                TextButton(
                  onPressed: () {
                    Navigator.pop(dialogContext);
                  },
                  child: const Text('Cancel'),
                ),

                TextButton(
                  onPressed: () {

                    if (_temporaryCategories.isEmpty &&
                        model.isNotificationsEnabled) {
                      _showWarning(
                        'At least one category must be selected.',
                      );
                      return;
                    }

                    setState(() {
                      model.selectedCategories =
                          List<String>.from(
                        _temporaryCategories,
                      );
                    });

                    Navigator.pop(dialogContext);
                  },
                  child: const Text('Confirm'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  // Check whether the user has any favorite affirmations.
  Future<bool> _hasFavorites() async {
    final user = FirebaseAuth.instance.currentUser;

    if (user == null) {
      throw Exception('User is not logged in.');
    }

    final affirmations =
        await Affirmation.loadAffirmations(user.uid);

    return affirmations.any(
      (affirmation) => affirmation.isFavorite,
    );
  }

  // Display warning messages.
  void _showWarning(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Colors.red.shade700,
        duration: const Duration(seconds: 3),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  // Display selected category names.
  String _getSelectedCategoryText() {
    if (model.selectedCategories.isEmpty) {
      return 'No categories selected';
    }

    return model.selectedCategories.join(', ');
  }

  // Convert notification intervals into readable labels.
  String _getRateLabel(int minutes) {
    if (minutes < 60) {
      return '$minutes Minutes';
    }

    if (minutes == 60) {
      return '1 Hour';
    }

    if (minutes < 1440) {
      return '${minutes ~/ 60} Hours';
    }

    return 'Daily';
  }

  @override
  Widget build(BuildContext context) {

    if (_isLoading) {
      return const Scaffold(
        body: Center(
          child: CircularProgressIndicator(),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Notification Settings'),
      ),

      body: ListView(
        padding: const EdgeInsets.all(16),

        children: [

          // Notifications Enabled.
          SwitchListTile(
            title: const Text('Notifications Enabled'),

            subtitle: const Text(
              'Turn affirmation notifications on or off.',
            ),

            value: model.isNotificationsEnabled,

            onChanged: (value) {
              _updateSettings(() {
                model.isNotificationsEnabled = value;
              });
            },
          ),

          const Divider(),

          // Notification Frequency.
          ListTile(
            title: const Text('Notification Frequency'),

            subtitle: const Text(
              'Choose how often notifications are sent.',
            ),

            trailing: DropdownButton<int>(
              value: model.notificationRate,

              items: NotificationSettingsModel.availableRates
                  .map((rate) {
                return DropdownMenuItem<int>(
                  value: rate,
                  child: Text(_getRateLabel(rate)),
                );
              }).toList(),

              onChanged: model.isNotificationsEnabled
                  ? (value) {
                      if (value == null) return;

                      _updateSettings(() {
                        model.notificationRate = value;
                      });
                    }
                  : null,
            ),
          ),

          const Divider(),

          // Notification Categories.
          ListTile(
            title: const Text('Notification Categories'),

            subtitle: Text(
              _getSelectedCategoryText(),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),

            trailing: TextButton(
              onPressed: model.isNotificationsEnabled
                  ? _showNotificationCategorySelector
                  : null,

              child: const Text('Select'),
            ),
          ),

          const Divider(),

          // Favorites Only.
          SwitchListTile(
            title: const Text('Only Send Favorites'),

            subtitle: const Text(
              'Only receive affirmations marked as favorites.',
            ),

            value: model.isFavoritesOnly,

            onChanged: model.isNotificationsEnabled
                ? (value) async {

                    if (value) {
                      try {
                        final hasFavorites =
                            await _hasFavorites();

                        if (!mounted) return;

                        if (!hasFavorites) {
                          _showWarning(
                            'At least one affirmation must be marked as favorite.',
                          );
                          return;
                        }
                      } catch (e) {
                        if (!mounted) return;

                        _showWarning(
                          'Unable to check your favorites. Please try again.',
                        );
                        return;
                      }
                    }

                    _updateSettings(() {
                      model.isFavoritesOnly = value;
                    });
                  }
                : null,
          ),

          const SizedBox(height: 30),

          // Save Settings.
          ElevatedButton(
            onPressed: _isSaving ? null : _saveSettings,

            style: ElevatedButton.styleFrom(
              padding: const EdgeInsets.symmetric(
                vertical: 16,
              ),
            ),

            child: _isSaving
                ? const CircularProgressIndicator()
                : const Text(
                    'Save Settings',
                    style: TextStyle(fontSize: 16),
                  ),
          ),
        ],
      ),
    );
  }
}