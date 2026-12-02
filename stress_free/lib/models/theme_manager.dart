
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class ThemePalette {
  final String name;
  final Color primary;
  final Color secondary;
  final Color tertiary;
  final Color textColor;

  const ThemePalette({
    required this.name,
    required this.primary,
    required this.secondary,
    required this.tertiary,
    required this.textColor,
  });

  ThemeData get themeData {
    final colorScheme = ColorScheme.light(
      primary: primary,
      onPrimary: textColor,
      secondary: secondary,
      onSecondary: textColor,
      tertiary: tertiary,
      onTertiary: textColor,
      surface: const Color(0xFFF8F7F5),
      onSurface: const Color(0xFF292929),
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: const Color(0xFFF8F7F5),

      appBarTheme: AppBarTheme(
        backgroundColor: primary,
        foregroundColor: textColor,
        centerTitle: true,
      ),

      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: secondary,
          foregroundColor: textColor,
        ),
      ),

      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: secondary,
          foregroundColor: textColor,
        ),
      ),

      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: tertiary,
        foregroundColor: textColor,
      ),

      textSelectionTheme: TextSelectionThemeData(
        cursorColor: primary,
        selectionColor: secondary.withValues(alpha: 0.3),
        selectionHandleColor: primary,
      ),

      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return tertiary;
          }
          return null;
        }),
      ),

      radioTheme: RadioThemeData(
        fillColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return tertiary;
          }
          return null;
        }),
      ),

      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return textColor;
          }
          return null;
        }),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return secondary;
          }
          return null;
        }),
      ),

      inputDecorationTheme: InputDecorationTheme(
        focusedBorder: OutlineInputBorder(
          borderSide: BorderSide(color: primary, width: 2),
        ),
        floatingLabelStyle: TextStyle(color: primary),
      ),

      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: primary,
      ),

      chipTheme: ChipThemeData(
        backgroundColor: tertiary,
        selectedColor: secondary,
        labelStyle: TextStyle(color: textColor),
        secondaryLabelStyle: TextStyle(color: textColor),
      ),
    );
  }
}

class ThemeManager extends ChangeNotifier {
  ThemeManager._();

  static final ThemeManager instance = ThemeManager._();

  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;

  String _selectedThemeId = 'early_morning';
  String _manualThemeId = 'early_morning';

  bool _timeOfDayCycleEnabled = false;

  Timer? _themeTimer;
  StreamSubscription<User?>? _authSubscription;

  bool _initialized = false;

  String get selectedThemeId => _selectedThemeId;

  String get manualThemeId => _manualThemeId;

  bool get timeOfDayCycleEnabled => _timeOfDayCycleEnabled;

  static const Map<String, ThemePalette> palettes = {
    'early_morning': ThemePalette(
      name: 'Early Morning',
      primary: Color(0xFF76536D),
      secondary: Color(0xFFA65F69),
      tertiary: Color(0xFFB87955),
      textColor: Color(0xFFFFFFFF),
    ),

    'daytime': ThemePalette(
      name: 'Daytime',
      primary: Color(0xFF245B78),
      secondary: Color(0xFF287F83),
      tertiary: Color(0xFF946A26),
      textColor: Color(0xFFFFFFFF),
    ),

    'evening': ThemePalette(
      name: 'Evening',
      primary: Color(0xFF713C50),
      secondary: Color(0xFFA34F42),
      tertiary: Color(0xFFA66C32),
      textColor: Color(0xFFFFFFFF),
    ),

    'nighttime': ThemePalette(
      name: 'Nighttime',
      primary: Color(0xFF202D50),
      secondary: Color(0xFF414C79),
      tertiary: Color(0xFF286A70),
      textColor: Color(0xFFFFFFFF),
    ),

    'forest': ThemePalette(
      name: 'Forest',
      primary: Color(0xFF315C46),
      secondary: Color(0xFF54734A),
      tertiary: Color(0xFF92713A),
      textColor: Color(0xFFFFFFFF),
    ),

    'ocean': ThemePalette(
      name: 'Ocean',
      primary: Color(0xFF174C69),
      secondary: Color(0xFF247C89),
      tertiary: Color(0xFF426B83),
      textColor: Color(0xFFFFFFFF),
    ),
    'tundra': ThemePalette(
      name: 'Tundra',
      primary: Color(0xFF405B68),    // Cold slate blue
      secondary: Color(0xFF6F8990),  // Frosty blue-grey
      tertiary: Color(0xFF8C987A),   // Muted moss green
      textColor: Color(0xFFFFFFFF),
    ),
    'desert': ThemePalette(
      name: 'Desert',
      primary: Color(0xFF79512F),    // Warm brown
      secondary: Color(0xFFAD7546),  // Terracotta
      tertiary: Color(0xFFB69A55),   // Muted golden sand
      textColor: Color(0xFFFFFFFF),
    ),
  };

  static final Map<String, ThemeData> themes = {
    for (final entry in palettes.entries)
      entry.key: entry.value.themeData,
  };

  static Map<String, String> get themeNames => {
    for (final entry in palettes.entries)
      entry.key: entry.value.name,
  };

  ThemeData get currentTheme => themes[_selectedThemeId]!;

  ThemePalette get currentPalette => palettes[_selectedThemeId]!;

  DocumentReference<Map<String, dynamic>> _preferencesDocument(
    User user,
  ) {
    return _firestore
        .collection('users')
        .doc(user.uid)
        .collection('settings')
        .doc('preferences');
  }

  Future<void> initialize() async {
    if (_initialized) return;
    _initialized = true;

    await _loadThemeForUser(_auth.currentUser);

    _authSubscription = _auth.authStateChanges().listen((user) {
      _loadThemeForUser(user);
    });

    _themeTimer = Timer.periodic(
      const Duration(minutes: 1),
      (_) => _updateAutomaticTheme(),
    );
  }

  Future<void> _loadThemeForUser(User? user) async {
    if (user == null) {
      _manualThemeId = 'early_morning';
      _selectedThemeId = 'early_morning';
      _timeOfDayCycleEnabled = false;
      notifyListeners();
      return;
    }

    try {
      final document = await _preferencesDocument(user).get();

      if (_auth.currentUser?.uid != user.uid) return;

      final data = document.data();

      final savedTheme = data?['themeId'];
      final cycleEnabled = data?['timeOfDayCycleEnabled'];

      _manualThemeId =
          savedTheme is String && themes.containsKey(savedTheme)
              ? savedTheme
              : 'early_morning';

      _timeOfDayCycleEnabled = cycleEnabled == true;

      if (_timeOfDayCycleEnabled) {
        _selectedThemeId = _getThemeForCurrentTime();
      } else {
        _selectedThemeId = _manualThemeId;
      }
    } catch (e) {
      debugPrint('Error loading theme settings: $e');

      if (_auth.currentUser?.uid != user.uid) return;

      _manualThemeId = 'early_morning';
      _selectedThemeId = 'early_morning';
      _timeOfDayCycleEnabled = false;
    }

    notifyListeners();
  }

  String _getThemeForCurrentTime() {
    final hour = DateTime.now().hour;

    if (hour >= 5 && hour < 11) {
      return 'early_morning';
    }

    if (hour >= 11 && hour < 17) {
      return 'daytime';
    }

    if (hour >= 17 && hour < 21) {
      return 'evening';
    }

    return 'nighttime';
  }

  void _updateAutomaticTheme() {
    if (!_timeOfDayCycleEnabled) return;

    final newThemeId = _getThemeForCurrentTime();

    if (newThemeId != _selectedThemeId) {
      _selectedThemeId = newThemeId;
      notifyListeners();
    }
  }

  Future<void> setTimeOfDayCycleEnabled(bool enabled) async {
    final user = _auth.currentUser;

    if (user == null) {
      throw Exception('You must be logged in to change your theme settings.');
    }

    await _preferencesDocument(user).set({
      'timeOfDayCycleEnabled': enabled,
    }, SetOptions(merge: true));

    _timeOfDayCycleEnabled = enabled;

    if (enabled) {
      _selectedThemeId = _getThemeForCurrentTime();
    } else {
      _selectedThemeId = _manualThemeId;
    }

    notifyListeners();
  }

  Future<void> setTheme(String themeId) async {
    if (!themes.containsKey(themeId)) {
      throw ArgumentError('Invalid theme ID: $themeId');
    }

    if (_timeOfDayCycleEnabled) {
      throw StateError(
        'Manual theme selection is disabled while automatic cycling is enabled.',
      );
    }

    final user = _auth.currentUser;

    if (user == null) {
      throw Exception('You must be logged in to change your theme.');
    }

    await _preferencesDocument(user).set({
      'themeId': themeId,
    }, SetOptions(merge: true));

    _manualThemeId = themeId;
    _selectedThemeId = themeId;

    notifyListeners();
  }

  @override
  void dispose() {
    _themeTimer?.cancel();
    _authSubscription?.cancel();
    super.dispose();
  }
}
