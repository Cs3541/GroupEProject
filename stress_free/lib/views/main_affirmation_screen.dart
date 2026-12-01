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
  State<MainAffirmationScreen> createState() => _MainAffirmationScreenState();
  
}

class _MainAffirmationScreenState extends State<MainAffirmationScreen> {
  final AffirmationPresenter _presenter = AffirmationPresenter();
  List<Affirmation> _affirmations = [];
  bool _isLoading = true;
  //List of categories for the dropdown menu
  final List<String> _categories = ["All", 'Favorites', "Motivation", "Self-love", "Confidence", "Peace", "Success",];
  String? _selectedCategory = 'All';

// Load affirmations when the screen is initialized
  @override
  void initState() {
    super.initState();
    _loadAffirmations();
  }
    
  Future<void> _loadAffirmations() async {
    final user = FirebaseAuth.instance.currentUser;

    if (user == null) return;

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
  //If loading show a loading indicator, otherwise show the affirmations
  if (_isLoading) {
    return const Center(child: CircularProgressIndicator());
  }
  //list of affirmations to display based on the selected category
  final displayedAffirmations = _selectedCategory == 'All'
      ? _affirmations
      : _selectedCategory == 'Favorites'
          ? _affirmations.where((a) => a.isFavorite).toList()
          : _affirmations.where((a) => a.category == _selectedCategory).toList();

  return Center(
    child: Scaffold(
      appBar: AppBar(
        backgroundColor: const Color.fromARGB(255, 59, 232, 255),
        title: const Text("Affirmations"),
        centerTitle: true,
        leadingWidth: 100, 
        leading: TextButton.icon(
          onPressed: () {
            Navigator.pushReplacement(
              context,
              MaterialPageRoute(builder: (context) => HomePage()),
            );
          },
          icon: const Icon(Icons.arrow_back, size: 18),
          label: const Text('Home', style: TextStyle(color: Colors.black),),
          style: TextButton.styleFrom(
            padding: const EdgeInsets.only(left: 8.0),
            alignment: Alignment.centerLeft,
            iconColor: Colors.black
          ),
        ),
        actions: [
          IconButton(
            tooltip:"Notification Settings",
            icon: const Icon(Icons.settings),
            onPressed:  () async {
              await Navigator.push<void>(
                context,
                MaterialPageRoute(
                  builder: (_) =>
                      AffirmationSettingsScreen(),
                ),
              );
              if (!mounted) return;
              setState(() {});
            }
          ),
        ],
      ),
      body: Column(
        children: [
        DropdownButton<String>(
          value: _selectedCategory,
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
              ? const Center(child: Text("No affirmations available."))
              : ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: displayedAffirmations.length,
                  itemBuilder: (BuildContext context, int index) {
                    final affirmation = displayedAffirmations[index];
                    if (_selectedCategory == 'All' || affirmation.category == _selectedCategory || (_selectedCategory == 'Favorites' && affirmation.isFavorite)) {
                return SelectableText( // Allows users to select affirmation and select it as a favorite
                  affirmation.text,
                  textAlign: TextAlign.center,
                  onTap: () async {
                    setState(() {
                      affirmation.isFavorite = !affirmation.isFavorite;
                    });
                    final userId = FirebaseAuth.instance.currentUser!.uid;
                    try {
                      await _presenter.toggleFavorite(userId, affirmation,);
                      final settings = await NotificationSettingsModel.loadForUser(userId);
                      if (settings.isFavoritesOnly) {
                        await AffirmationNotificationService.instance
                            .scheduleAffirmations(
                          userId: userId,
                          settings: settings,
                        );
                      }
                    } catch (e) {
                      if (!mounted) return;
                      setState(() {
                        affirmation.isFavorite = !affirmation.isFavorite;
                      });
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Unable to update favorite.'),
                        ),
                      );
                    }
                  },
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: affirmation.isFavorite ? FontWeight.bold : FontWeight.normal,
                    color: affirmation.isFavorite ? Colors.purple : Colors.black,
                  ),   
                );
              } else {
                return const SizedBox.shrink(); // Return an empty widget for non-matching categories
              }
            },
          ),
        ),
      ],
    ),
    ),
  );
}
 
}
