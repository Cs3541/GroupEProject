
import 'package:flutter/material.dart';

import '../presenters/auth_presenter.dart';
import '../presenters/alarm_presenter.dart';
import '../presenters/sleep_session_presenter.dart';
import '../widgets/auth_service_scope.dart';

import '../views/homescreen.dart';
import 'theme_settings_screen.dart';
import 'journal_settings_screen.dart';
import 'alarm_settings_screen.dart';
import 'notification_settings_screen.dart';

import '../models/journal_store.dart';
import '../models/journal_preferences_store.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  // Reusable navigation function for settings pages.
  void _navigateToSettings(
    BuildContext context,
    Widget page,
  ) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => page,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Settings'),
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
      ),

      body: Align(
        alignment: Alignment.topCenter,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[

            // Journal Settings
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: colorScheme.secondary,
                foregroundColor: colorScheme.onSecondary,
              ),
              onPressed: () => _navigateToSettings(
                context,
                JournalSettingsScreen(
                  journals: JournalStore(),
                  preferences: JournalPreferencesStore(),
                ),
              ),
              child: const Text('Journal Settings'),
            ),

            // Notification Settings
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: colorScheme.secondary,
                foregroundColor: colorScheme.onSecondary,
              ),
              onPressed: () => _navigateToSettings(
                context,
                const AffirmationSettingsScreen(),
              ),
              child: const Text('Notification Settings'),
            ),

            // Alarm Settings
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: colorScheme.secondary,
                foregroundColor: colorScheme.onSecondary,
              ),
              onPressed: () => _navigateToSettings(
                context,
                AlarmSettingsScreen(
                  alarmPresenter: AlarmPresenter(),
                  sleepPresenter: SleepSessionPresenter(),
                ),
              ),
              child: const Text('Alarm Settings'),
            ),

            // Theme Settings
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: colorScheme.secondary,
                foregroundColor: colorScheme.onSecondary,
              ),
              onPressed: () => _navigateToSettings(
                context,
                const ThemeSettingsScreen(),
              ),
              child: const Text('Theme Settings'),
            ),

            const SizedBox(height: 24),

            const _LogoutButton(),
          ],
        ),
      ),
    );
  }
}

class _LogoutButton extends StatefulWidget {
  const _LogoutButton();

  @override
  State<_LogoutButton> createState() => _LogoutButtonState();
}

class _LogoutButtonState extends State<_LogoutButton> {
  AuthPresenter? _presenter;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    _presenter ??= AuthPresenter(
      AuthServiceScope.of(context),
    );
  }

  @override
  void dispose() {
    _presenter?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final presenter = _presenter!;
    final colorScheme = Theme.of(context).colorScheme;

    return ListenableBuilder(
      listenable: presenter,
      builder: (context, _) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: colorScheme.tertiary,
              foregroundColor: colorScheme.onTertiary,
            ),
            onPressed: presenter.busy
                ? null
                : () => presenter.logout(),
            icon: presenter.busy
                ? SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: colorScheme.onTertiary,
                      semanticsLabel: 'Logging out',
                    ),
                  )
                : const Icon(Icons.logout),
            label: const Text('Log out'),
          ),

          if (presenter.error != null)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Semantics(
                liveRegion: true,
                child: Text(
                  presenter.error!,
                  style: TextStyle(
                    color: colorScheme.error,
                  ),
                  textAlign: TextAlign.center,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
