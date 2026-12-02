
import 'package:flutter/material.dart';
import 'package:stress_free/views/journal_screen.dart';
import 'package:stress_free/views/main_affirmation_screen.dart';
import 'package:stress_free/views/main_alarm_screen.dart';
import 'package:stress_free/views/settings_screen.dart';
import 'package:stress_free/widgets/homescreen_nav_card.dart';
import 'package:stress_free/views/ambient_audio_screen.dart';
import 'package:stress_free/models/theme_manager.dart';
import 'package:stress_free/views/plant_screen.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {

  void onPressed(Widget state) {
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (context) => state),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = ThemeManager.instance.currentPalette;

    return Scaffold(
      appBar: AppBar(
        title: const Text("Stress Free - Home"),
        centerTitle: true,
      ),
      body: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            children: [
              NavCard(
                onPressed: () => onPressed(MainAlarmScreen()),
                title: 'Alarms',
              ),
              NavCard(
                onPressed: () => onPressed(JournalScreen()),
                title: 'Journal',
              ),
              NavCard(
                onPressed: () => onPressed(MainAffirmationScreen()),
                title: 'Affirmations',
              ),
              NavCard(
                onPressed: () => onPressed(AmbientAudioScreen()),
                title: 'Ambient Audio',
              ),
              NavCard(
                onPressed: () => onPressed(PlantScreen()),
                title: 'Plant Care',
                backgroundColor: const Color.fromARGB(255, 0, 203, 182),
              ),
              NavCard(
                onPressed: () => onPressed(SettingsScreen()),
                title: 'Settings',
              ),
            ],
          ),
        ),
      ),
    );
  }
}
