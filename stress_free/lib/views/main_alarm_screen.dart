
import 'package:flutter/material.dart';
import '../presenters/alarm_presenter.dart';
import '../presenters/sleep_session_presenter.dart';
import 'alarm_settings_screen.dart';
import 'package:audioplayers/audioplayers.dart';
import 'dart:async';
import '../views/homescreen.dart';
import 'sleep_stats_screen.dart';
import 'dart:math';

class MainAlarmScreen extends StatefulWidget {
  const MainAlarmScreen({super.key, this.aPresenter, this.sPresenter});

  final AlarmPresenter? aPresenter;
  final SleepSessionPresenter? sPresenter;

  @override
  State<MainAlarmScreen> createState() => _MainAlarmScreenState();
}

class _MainAlarmScreenState extends State<MainAlarmScreen> {
  late final AlarmPresenter _alarmPresenter;
  late final SleepSessionPresenter _sleepPresenter;
  final AudioPlayer _audioPlayer = AudioPlayer();
  Timer? _timer;
  bool _isSleeping = false;
  bool _loadingSessions = true;
  bool _wasRinging = false;
  bool _loadingAlarm = true;
  final Random rng = Random();

  @override
  void initState() {
    super.initState();
    _alarmPresenter = widget.aPresenter ?? AlarmPresenter();
    _sleepPresenter = widget.sPresenter ?? SleepSessionPresenter();
    _audioPlayer.setReleaseMode(ReleaseMode.loop);
    initializeScreen();
  }

  Future<void> initializeScreen() async {
    loadSleepSessions();

    try {
      await _alarmPresenter.loadAlarm();
      if (!mounted) return;

      setState(() {
        _loadingAlarm = false;
      });

      _timer = Timer.periodic(
        const Duration(seconds: 1),
        playAlarm,
      );
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _loadingAlarm = false;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not load alarm settings')),
      );
    }
  }

  Future<void> loadSleepSessions() async {
    try {
      await _sleepPresenter.loadSessions();
      if (!mounted) return;

      setState(() {
        _isSleeping = _sleepPresenter.activeSession != null;
        _loadingSessions = false;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _loadingSessions = false;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not load sleep sessions')),
      );
    }
  }

  @override
  void dispose() {
    _audioPlayer.dispose();
    _timer?.cancel();
    super.dispose();
  }

  void playAlarm(Timer timer) {
    _alarmPresenter.checkAlarmTime();

    if (!_wasRinging && _alarmPresenter.isRinging) {
      _audioPlayer.play(AssetSource(_alarmPresenter.alarmSound));
    }

    if (_wasRinging && !_alarmPresenter.isRinging) {
      _audioPlayer.stop();
    }

    _wasRinging = _alarmPresenter.isRinging;

    if (mounted) {
      setState(() {});
    }
  }

  Future<bool?> doMathDialog() async {
    int a = 100 + rng.nextInt(900);
    int b = 100 + rng.nextInt(900);
    final TextEditingController controller = TextEditingController();
    bool incorrect = false;
    final end = await showDialog<bool>(
      context: context, 
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setState) {
            return AlertDialog(
              title: const Text('Complete to Stop Alarm'),
              content: 
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('${a} + ${b} = ?', style: TextStyle(fontSize: 20)),
                  TextField(
                    controller: controller,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      hintText: 'Enter Answer...'
                    ),
                  ),
                  if (incorrect) 
                    Text('Incorrect. Try again!', 
                    style: TextStyle(color: Colors.red))
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () {
                    int? input = int.tryParse(controller.text);
                    bool correct = false;
                    if (input != null) {
                      correct = _alarmPresenter.checkAnswer(a, b, input);
                    }
                    if (correct) {
                      Navigator.pop(context, true);
                    } else {
                      setState(() {incorrect = true;});
                    }
                  },
                  child: const Text('Enter'),
                ),
              ]
            );
          }
        );
      },
    );
    controller.dispose();
    return end;
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Bedtime Alarm',
          style: TextStyle(fontSize: 22),
        ),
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
            style: TextStyle(color: colorScheme.onPrimary),
          ),
          style: TextButton.styleFrom(
            padding: const EdgeInsets.only(left: 8.0),
            alignment: Alignment.centerLeft,
            iconColor: colorScheme.onPrimary,
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'Alarm settings',
            onPressed: () async {
              await Navigator.push<void>(
                context,
                MaterialPageRoute(
                  builder: (_) => AlarmSettingsScreen(
                    alarmPresenter: _alarmPresenter,
                    sleepPresenter: _sleepPresenter,
                  ),
                ),
              );

              if (!mounted) return;
              setState(() {});
            },
            icon: const Icon(Icons.settings),
          ),
        ],
      ),

      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Text(
              _alarmPresenter.alarmName,
              style: const TextStyle(fontSize: 20),
            ),

            if (_alarmPresenter.alarmOn)
              Text(
                _alarmPresenter.alarmTime.format(context),
                style: const TextStyle(fontSize: 60),
              )
            else
              const Text(
                'Alarm Off',
                style: TextStyle(fontSize: 60),
              ),

            if (_alarmPresenter.snoozing)
              Text(
                "Snoozing Until: ${TimeOfDay.fromDateTime(_alarmPresenter.snoozeTime).format(context)}",
              ),

            SizedBox(
              width: double.infinity,
              height: 90,
              child: 
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                  backgroundColor: colorScheme.secondary,
                  foregroundColor: colorScheme.onSecondary,
                ),
                  onPressed: _alarmPresenter.isRinging || _alarmPresenter.snoozing ?() async {
                    if (_alarmPresenter.mathStop == false) {
                       _alarmPresenter.stopAlarm();
                    } else {
                      bool? end = await doMathDialog();
                      if (end == true) {
                        _alarmPresenter.stopAlarm();
                      }
                    }
                  }: null,
                  child: const Text('Stop Alarm', style: TextStyle(fontSize: 20))
                ),
                onPressed:
                    _alarmPresenter.isRinging || _alarmPresenter.snoozing
                        ? () {
                            _alarmPresenter.stopAlarm();
                          }
                        : null,
                child: const Text(
                  'Stop Alarm',
                  style: TextStyle(fontSize: 20),
                ),
              ),
            ),

            const SizedBox(height: 10),

            SizedBox(
              width: double.infinity,
              height: 90,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: colorScheme.secondary,
                  foregroundColor: colorScheme.onSecondary,
                ),
                onPressed: _alarmPresenter.isRinging
                    ? () {
                        _alarmPresenter.snoozeAlarm();
                      }
                    : null,
                child: const Text(
                  'Snooze',
                  style: TextStyle(fontSize: 20),
                ),
              ),
            ),

            const SizedBox(height: 10),

            Row(
              children: [
                Expanded(
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      minimumSize: const Size(0, 120),
                      backgroundColor: colorScheme.secondary,
                      foregroundColor: colorScheme.onSecondary,
                    ),
                    onPressed: !_isSleeping && !_loadingSessions
                        ? () async {
                            try {
                              await _sleepPresenter.addSession(
                                DateTime.now(),
                              );

                              if (!mounted) return;

                              setState(() {
                                _isSleeping = true;
                              });

                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text("Rest Well!"),
                                ),
                              );
                            } catch (e) {
                              if (!mounted) return;

                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text(
                                    "Could not start sleep session",
                                  ),
                                ),
                              );
                            }
                          }
                        : null,
                    child: const Text('Sleep'),
                  ),
                ),

                const SizedBox(width: 10),

                Expanded(
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      minimumSize: const Size(0, 120),
                      backgroundColor: colorScheme.secondary,
                      foregroundColor: colorScheme.onSecondary,
                    ),
                    onPressed: _isSleeping && !_loadingSessions
                        ? () async {
                            try {
                              await _sleepPresenter.endSession(
                                DateTime.now(),
                              );

                              if (!mounted) return;

                              setState(() {
                                _isSleeping = false;
                              });

                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: const Text(
                                    "Sleep Session Saved!",
                                  ),
                                  duration: const Duration(seconds: 6),
                                  persist: false,
                                  action: SnackBarAction(
                                    label: "UNDO",
                                    onPressed: () async {
                                      try {
                                        bool undone =
                                            await _sleepPresenter.undoWakeUp();

                                        if (!mounted) return;

                                        if (undone) {
                                          setState(() {
                                            _isSleeping = true;
                                          });
                                        }
                                      } catch (e) {
                                        if (!mounted) return;

                                        ScaffoldMessenger.of(context)
                                            .showSnackBar(
                                          const SnackBar(
                                            content: Text(
                                              "Could not save sleep session",
                                            ),
                                          ),
                                        );
                                      }
                                    },
                                  ),
                                ),
                              );
                            } catch (e) {
                              if (!mounted) return;

                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    "Could not save sleep session: $e",
                                  ),
                                ),
                              );
                            }
                          }
                        : null,
                    child: const Text('Wake Up'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),

      floatingActionButton: FloatingActionButton.small(
        heroTag: 'sleep_statistics',
        tooltip: 'View sleep statistics',
        backgroundColor: colorScheme.tertiary,
        foregroundColor: colorScheme.onTertiary,
        onPressed: () {
          Navigator.of(context).push<void>(
            MaterialPageRoute(
              builder: (_) => SleepStatsScreen(
                sPresenter: _sleepPresenter,
              ),
            ),
          );
        },
        child: const Icon(Icons.bar_chart),
      ),
    );
  }
}
