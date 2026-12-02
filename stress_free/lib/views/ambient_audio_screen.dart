
import 'package:audioplayers/audioplayers.dart';
import 'package:stress_free/views/homescreen.dart';
import 'package:flutter/material.dart';
import 'package:stress_free/presenters/ambient_audio_presenter.dart';

class AmbientAudioScreen extends StatefulWidget {
  const AmbientAudioScreen({super.key});

  @override
  State<AmbientAudioScreen> createState() =>
      _AmbientAudioScreenState();
}

class _AmbientAudioScreenState extends State<AmbientAudioScreen> {
  final AmbientAudioPresenter _presenter = AmbientAudioPresenter();
  final AudioPlayer _audioPlayer = AudioPlayer();

  bool _isPlaying = false;

  Duration _duration = const Duration();
  Duration _position = const Duration();

  @override
  void initState() {
    super.initState();

    _audioPlayer.setReleaseMode(ReleaseMode.loop);

    _audioPlayer.onDurationChanged.listen((d) {
      if (!mounted) return;
      setState(() => _duration = d);
    });

    _audioPlayer.onPositionChanged.listen((p) {
      if (!mounted) return;
      setState(() => _position = p);
    });

    _audioPlayer.onPlayerComplete.listen((event) {
      if (!mounted) return;
      setState(() => _position = _duration);
    });
  }

  @override
  void dispose() {
    _audioPlayer.dispose();
    super.dispose();
  }

  void _toggleAudio() {
    if (_isPlaying) {
      _audioPlayer.pause();
    } else {
      _audioPlayer.play(
        AssetSource(_presenter.selectedAudio.filePath),
      );
    }

    setState(() {
      _isPlaying = !_isPlaying;
    });
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    final maxDuration = _duration.inSeconds.toDouble();

    return Scaffold(
      appBar: AppBar(
        title: const Text("Ambient Audio"),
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

      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          children: [
            DropdownButton<String>(
              value: _presenter.selectedAudio.name,
              isExpanded: true,
              dropdownColor: colorScheme.surface,
              style: TextStyle(
                color: colorScheme.onSurface,
              ),
              iconEnabledColor: colorScheme.secondary,
              items: _presenter.audioList.map((audio) {
                return DropdownMenuItem<String>(
                  value: audio.name,
                  child: Text(audio.name),
                );
              }).toList(),
              onChanged: (String? newValue) {
                if (newValue == null) return;

                setState(() {
                  _presenter.selectAudio(
                    _presenter.audioList.firstWhere(
                      (audio) => audio.name == newValue,
                    ),
                  );
                });

                if (_isPlaying) {
                  _audioPlayer.stop();
                  _audioPlayer.play(
                    AssetSource(
                      _presenter.selectedAudio.filePath,
                    ),
                  );
                }
              },
            ),

            const Spacer(),

            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  onPressed: _toggleAudio,
                  icon: Icon(
                    _isPlaying
                        ? Icons.stop_circle_outlined
                        : Icons.play_circle_outline,
                    size: 65,
                    color: colorScheme.secondary,
                  ),
                ),

                const SizedBox(height: 12),

                Row(
                  children: [
                    Icon(
                      Icons.volume_down,
                      color: colorScheme.secondary,
                    ),

                    Expanded(
                      child: Slider(
                        value: _audioPlayer.volume,
                        onChanged: (value) {
                          setState(() {
                            _audioPlayer.setVolume(value);
                          });
                        },
                        activeColor: colorScheme.secondary,
                        inactiveColor:
                            colorScheme.secondary.withValues(alpha: 0.3),
                        min: 0.0,
                        max: 1.0,
                        divisions: 5,
                        label: 'Volume',
                      ),
                    ),

                    Icon(
                      Icons.volume_up,
                      color: colorScheme.secondary,
                    ),
                  ],
                ),
              ],
            ),

            const SizedBox(height: 24),

            Slider(
              value: maxDuration > 0
                  ? _position.inSeconds
                      .toDouble()
                      .clamp(0.0, maxDuration)
                  : 0.0,
              onChanged: maxDuration > 0
                  ? (value) async {
                      await _audioPlayer.seek(
                        Duration(seconds: value.toInt()),
                      );

                      if (!mounted) return;
                      setState(() {
                        _position = Duration(
                          seconds: value.toInt(),
                        );
                      });
                    }
                  : null,
              min: 0.0,
              max: maxDuration > 0 ? maxDuration : 1.0,
              activeColor: colorScheme.tertiary,
              inactiveColor:
                  colorScheme.tertiary.withValues(alpha: 0.3),
            ),

            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    _formatDuration(_position),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  Text(
                    _formatDuration(_duration),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),

            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }

  String _formatDuration(Duration duration) {
    final minutes = duration.inMinutes;
    final seconds = duration.inSeconds.remainder(60);

    return '$minutes:${seconds.toString().padLeft(2, '0')}';
  }
}
