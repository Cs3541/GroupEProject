
import 'package:flutter/material.dart';
import '../models/theme_manager.dart';

class ThemeSettingsScreen extends StatelessWidget {
  const ThemeSettingsScreen({super.key});

  Widget _colorCircle(Color color) {
    return Container(
      margin: const EdgeInsets.only(right: 4),
      width: 15,
      height: 15,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
      ),
    );
  }

  Future<void> _showError(
    BuildContext context,
    String message,
  ) async {
    if (!context.mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Theme Settings'),
        centerTitle: true,
      ),

      body: Padding(
        padding: const EdgeInsets.all(24),

        child: AnimatedBuilder(
          animation: ThemeManager.instance,

          builder: (context, child) {
            final manager = ThemeManager.instance;
            final cyclingEnabled =
                manager.timeOfDayCycleEnabled;

            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Choose your app theme',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                ),

                const SizedBox(height: 20),

                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text(
                    'Automatic Theme Cycling',
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  subtitle: const Text(
                    'Automatically change your theme '
                    'based on the time of day.',
                  ),
                  value: cyclingEnabled,

                  onChanged: (enabled) async {
                    try {
                      await manager.setTimeOfDayCycleEnabled(
                        enabled,
                      );
                    } catch (e) {
                      await _showError(
                        context,
                        'Unable to update automatic theme cycling: $e',
                      );
                    }
                  },
                ),

                const SizedBox(height: 20),

                AnimatedOpacity(
                  opacity: cyclingEnabled ? 0.4 : 1.0,
                  duration: const Duration(milliseconds: 250),

                  child: IgnorePointer(
                    ignoring: cyclingEnabled,

                    child: DropdownButtonFormField<String>(
                      key: ValueKey(manager.selectedThemeId),

                      initialValue: cyclingEnabled
                          ? manager.selectedThemeId
                          : manager.manualThemeId,

                      decoration: const InputDecoration(
                        labelText: 'App Theme',
                        prefixIcon: Icon(Icons.palette),
                        border: OutlineInputBorder(),
                      ),

                      items: ThemeManager.palettes.entries.map(
                        (entry) {
                          final palette = entry.value;

                          return DropdownMenuItem<String>(
                            value: entry.key,

                            child: Row(
                              children: [
                                Row(
                                  children: [
                                    _colorCircle(palette.primary),
                                    _colorCircle(palette.secondary),
                                    _colorCircle(palette.tertiary),
                                  ],
                                ),

                                const SizedBox(width: 12),

                                Text(palette.name),
                              ],
                            ),
                          );
                        },
                      ).toList(),

                      onChanged: cyclingEnabled
                          ? null
                          : (themeId) async {
                              if (themeId == null) return;

                              try {
                                await manager.setTheme(themeId);
                              } catch (e) {
                                await _showError(
                                  context,
                                  'Unable to save theme: $e',
                                );
                              }
                            },
                    ),
                  ),
                ),

                if (cyclingEnabled) ...[
                  const SizedBox(height: 12),

                  Row(
                    children: [
                      Icon(
                        Icons.lock_outline,
                        size: 18,
                        color: colorScheme.secondary,
                      ),

                      const SizedBox(width: 8),

                      Expanded(
                        child: Text(
                          'Manual theme selection is locked '
                          'while automatic cycling is enabled.',
                          style: TextStyle(
                            fontSize: 13,
                            color: colorScheme.onSurface,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}
