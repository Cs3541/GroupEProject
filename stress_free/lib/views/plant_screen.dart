import 'dart:async';

import 'homescreen.dart';

import 'package:stress_free/presenters/notification_service.dart';
import 'package:stress_free/presenters/plant_presenter.dart';
import 'package:flutter/material.dart';

class PlantScreen extends StatefulWidget {
  const PlantScreen({super.key});

  @override
  State<PlantScreen> createState() => _PlantScreenState();
}

class _PlantScreenState extends State<PlantScreen> {
  Timer? _dayTimer;
  late final PlantPresenter _presenter;
  final NotificationService _notificationService = NotificationService();

  static const _states = <_PlantStateInfo>[
    _PlantStateInfo(
      'Thriving',
      'You are nurturing yourself beautifully.',
      'assets/images/plants/plant1.png',
      Color(0xFF2E7D32),
    ),
    _PlantStateInfo(
      'Healthy',
      'Your plant is doing well. Keep it up!',
      'assets/images/plants/plant2.png',
      Color(0xFF558B2F),
    ),
    _PlantStateInfo(
      'Thirsty',
      'A little care today will help your plant.',
      'assets/images/plants/plant3.png',
      Color(0xFFAF8A32),
    ),
    _PlantStateInfo(
      'Wilting',
      'Your plant misses your daily care.',
      'assets/images/plants/plant4.png',
      Color(0xFFB36B3C),
    ),
    _PlantStateInfo(
      'Dying',
      'Your plant needs your affirmation and journal today.',
      'assets/images/plants/plant5.png',
      Color(0xFF9B5148),
    ),
  ];

  _PlantStateInfo get _plantState => _states[_presenter.missedDays.clamp(0, 4)];

  @override
  void initState() {
    super.initState();
    _presenter = PlantPresenter();
    _presenter.addListener(_onPresenterChanged);
    _loadPlantState();
    _dayTimer = Timer.periodic(
      const Duration(minutes: 1),
      (_) => _checkNewDay(),
    );
  }

  @override
  void dispose() {
    _dayTimer?.cancel();
    _presenter.removeListener(_onPresenterChanged);
    _presenter.dispose();
    super.dispose();
  }

  void _onPresenterChanged() {
    if (!mounted) return;
    setState(() {});
    if (_presenter.error != null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(_presenter.error!)));
    }
  }

  Future<void> _loadPlantState() async {
    await _presenter.load();
    await _updatePlantReminder();
  }

  Future<void> _checkNewDay() async {
    final changedDay = await _presenter.checkNewDay();
    if (changedDay) await _updatePlantReminder();
    if (changedDay && _presenter.missedDays >= 4 && mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentMaterialBanner()
        ..showMaterialBanner(
          MaterialBanner(
            content: const Text(
              'Your plant is wilting. Make time for an affirmation and journal entry today.',
            ),
            leading: const Icon(Icons.notifications_active_outlined),
            actions: [
              TextButton(
                onPressed: () =>
                    ScaffoldMessenger.of(context).hideCurrentMaterialBanner(),
                child: const Text('OK'),
              ),
            ],
          ),
        );
    }
  }

  Future<void> _waterPlant() async {
    final watered = await _presenter.waterPlant();
    if (!watered || !mounted) return;
    await _updatePlantReminder();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Plant watered — great job caring for yourself!'),
      ),
    );
  }

  Future<void> _updatePlantReminder() async {
    try {
      await _notificationService.schedulePlantReminder(
        wateredToday: _presenter.wateredToday,
        missedDays: _presenter.missedDays,
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not schedule plant reminder: $error')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = _plantState;
    final canWater = _presenter.canWater;
    final colorScheme = Theme.of(context).colorScheme;


    return Scaffold(
      appBar: AppBar(
        title: const Text("Plant Care"),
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
          label: Text('Home', style: TextStyle(color: colorScheme.onPrimary),),
          style: TextButton.styleFrom(
            padding: const EdgeInsets.only(left: 8.0),
            alignment: Alignment.centerLeft,
            iconColor: colorScheme.onPrimary,
          ),
        ),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text(
              'Your progress, growing every day',
              style: Theme.of(context).textTheme.titleMedium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 20),
            Container(
              padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 18),
              decoration: BoxDecoration(
                color: state.color.withValues(alpha: 0.09),
                borderRadius: BorderRadius.circular(24),
              ),
              child: Column(
                children: [
                  Image.asset(
                    state.imageAsset,
                    height: 88,
                    fit: BoxFit.contain,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    state.name,
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      color: state.color,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(state.message, textAlign: TextAlign.center),
                  const SizedBox(height: 18),
                  Row(
                    children: List.generate(5, (index) {
                      final isHealthy = index < 5 - _presenter.missedDays;
                      return Expanded(
                        child: Container(
                          height: 8,
                          margin: EdgeInsets.only(right: index == 4 ? 0 : 6),
                          decoration: BoxDecoration(
                            color: isHealthy ? state.color : Colors.black12,
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                      );
                    }),
                  ),
                  const SizedBox(height: 8),
                  const Text('Plant health', style: TextStyle(fontSize: 12)),
                ],
              ),
            ),
            const SizedBox(height: 18),
            Card(
              child: ListTile(
                leading: const Icon(Icons.calendar_today_outlined),
                title: Text(
                  '${_presenter.daysAlive} ${_presenter.daysAlive == 1 ? 'day' : 'days'} alive',
                ),
                subtitle: const Text('Your plant’s running life total'),
              ),
            ),
            const SizedBox(height: 14),
            Text('Today’s care', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 4),
            const Text('Complete both goals to unlock watering.'),
            const SizedBox(height: 8),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              value: _presenter.affirmationDone,
              onChanged: _presenter.wateredToday
                  ? null
                  : (value) {
                      _presenter.setAffirmationDone(value ?? false);
                    },
              title: const Text('I said an affirmation'),
              secondary: const Icon(Icons.favorite_border),
            ),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              value: _presenter.journalDone,
              onChanged: null,
              title: const Text('I wrote a journal entry today'),
              secondary: const Icon(Icons.menu_book_outlined),
            ),
            const SizedBox(height: 8),
            FilledButton.icon(
              onPressed: canWater ? _waterPlant : null,
              icon: Icon(
                _presenter.wateredToday
                    ? Icons.check
                    : Icons.water_drop_outlined,
              ),
              label: Text(
                _presenter.wateredToday ? 'Watered today' : 'Water my plant',
              ),
            ),
            if (_presenter.missedDays >= 3 && !_presenter.wateredToday) ...[
              const SizedBox(height: 12),
              const Text(
                'Reminder: your plant needs care. Completing both goals will help it recover.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.deepOrange),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _PlantStateInfo {
  const _PlantStateInfo(this.name, this.message, this.imageAsset, this.color);

  final String name;
  final String message;
  final String imageAsset;
  final Color color;
}
