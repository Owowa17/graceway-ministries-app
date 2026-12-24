import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';

import 'audio_player_service.dart';
import 'helpers.dart';

class AudioPlayerPage extends StatefulWidget {
  final AudioItem item;

  const AudioPlayerPage({
    super.key,
    required this.item,
  });

  @override
  State<AudioPlayerPage> createState() => _AudioPlayerPageState();
}

class _AudioPlayerPageState extends State<AudioPlayerPage> {
  // Always use the shared application player.
  AudioPlayer get _player => AudioPlayerService.instance.player;

  String _fmt(Duration duration) {
    final hours = duration.inHours;
    final minutes = duration.inMinutes.remainder(60)
        .toString().padLeft(2, '0');
    final seconds = duration.inSeconds.remainder(60)
        .toString().padLeft(2, '0');

    return hours > 0
        ? '$hours:$minutes:$seconds'
        : '$minutes:$seconds';
  }

  Future<void> _skip(Duration delta) async {
    try {
      final current = _player.position;
      final duration = _player.duration ?? Duration.zero;

      var target = current + delta;

      if (target < Duration.zero) {
        target = Duration.zero;
      }

      if (duration > Duration.zero && target > duration) {
        target = duration;
      }

      await AudioPlayerService.instance.seek(target);
    } catch (e) {
      debugPrint('Graceway seek error: $e');
    }
  }

  Future<void> _togglePlayback() async {
    try {
      await AudioPlayerService.instance.togglePlayPause();
    } catch (e) {
      debugPrint('Graceway playback error: $e');

      if (mounted) {
        say(context, 'Unable to control playback: $e', error: true);
      }
    }
  }

  Future<void> _changeSpeed(double? speed) async {
    if (speed == null) return;

    try {
      await _player.setSpeed(speed);
    } catch (e) {
      debugPrint('Graceway speed error: $e');
    }
  }

  Widget _artwork() {
    final url = widget.item.artworkUrl;

    return ClipRRect(
      borderRadius: BorderRadius.circular(22),
      child: url != null && url.trim().isNotEmpty
          ? Image.network(
              url,
              height: 240,
              width: 240,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => _artworkPlaceholder(),
            )
          : _artworkPlaceholder(),
    );
  }

  Widget _artworkPlaceholder() {
    return Container(
      height: 240,
      width: 240,
      decoration: BoxDecoration(
        color: kBlue,
        borderRadius: BorderRadius.circular(22),
      ),
      child: const Icon(
        Icons.music_note,
        size: 90,
        color: kGold,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kBg,
      appBar: AppBar(
        backgroundColor: kBlue,
        foregroundColor: Colors.white,
        title: Text(
          widget.item.title,
          overflow: TextOverflow.ellipsis,
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            children: [
              const SizedBox(height: 8),
              _artwork(),
              const SizedBox(height: 20),

              Text(
                widget.item.title,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: kBlue,
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
              ),

              const SizedBox(height: 4),

              Text(
                widget.item.artist,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.black54),
              ),

              const SizedBox(height: 20),

              // SEEK BAR
              StreamBuilder<Duration>(
                stream: _player.positionStream,
                builder: (context, snapshot) {
                  final position = snapshot.data ?? Duration.zero;
                  final duration = _player.duration ?? Duration.zero;

                  final max = duration.inMilliseconds.toDouble();
                  final current = position.inMilliseconds.toDouble();

                  final safeMax = max > 0 ? max : 1.0;
                  final safeValue = max > 0
                      ? current.clamp(0.0, max).toDouble()
                      : 0.0;

                  return Column(
                    children: [
                      Slider(
                        value: safeValue,
                        max: safeMax,
                        activeColor: kBlue,
                        inactiveColor: kBlue.withValues(alpha: 0.2),
                        onChanged: max > 0
                            ? (value) {
                                AudioPlayerService.instance.seek(
                                  Duration(milliseconds: value.toInt()),
                                );
                              }
                            : null,
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(_fmt(position)),
                            Text(_fmt(duration)),
                          ],
                        ),
                      ),
                    ],
                  );
                },
              ),

              const SizedBox(height: 12),

              // PLAYBACK CONTROLS
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  IconButton(
                    tooltip: 'Previous',
                    iconSize: 30,
                    icon: const Icon(Icons.skip_previous_rounded),
                    onPressed: () async {
                      try {
                        await AudioPlayerService.instance.previous();
                      } catch (e) {
                        debugPrint('Previous track error: $e');
                      }
                    },
                  ),

                  IconButton(
                    tooltip: 'Back 10 seconds',
                    iconSize: 30,
                    icon: const Icon(Icons.replay_10),
                    onPressed: () => _skip(
                      const Duration(seconds: -10),
                    ),
                  ),

                  StreamBuilder<PlayerState>(
                    stream: _player.playerStateStream,
                    builder: (context, snapshot) {
                      final state = snapshot.data ?? _player.playerState;
                      final playing = state.playing;

                      final buffering =
                          state.processingState == ProcessingState.loading ||
                          state.processingState == ProcessingState.buffering;

                      return CircleAvatar(
                        radius: 34,
                        backgroundColor: kBlue,
                        child: IconButton(
                          iconSize: 36,
                          color: Colors.white,
                          onPressed: buffering ? null : _togglePlayback,
                          icon: buffering
                              ? const SizedBox(
                                  height: 25,
                                  width: 25,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2.5,
                                    color: Colors.white,
                                  ),
                                )
                              : Icon(
                                  playing
                                      ? Icons.pause_rounded
                                      : Icons.play_arrow_rounded,
                                ),
                        ),
                      );
                    },
                  ),

                  IconButton(
                    tooltip: 'Forward 30 seconds',
                    iconSize: 30,
                    icon: const Icon(Icons.forward_30),
                    onPressed: () => _skip(
                      const Duration(seconds: 30),
                    ),
                  ),

                  IconButton(
                    tooltip: 'Next',
                    iconSize: 30,
                    icon: const Icon(Icons.skip_next_rounded),
                    onPressed: () async {
                      try {
                        await AudioPlayerService.instance.next();
                      } catch (e) {
                        debugPrint('Next track error: $e');
                      }
                    },
                  ),
                ],
              ),

              const SizedBox(height: 20),

              // PLAYBACK SPEED
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Text(
                    'Speed:',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(width: 8),

                  StreamBuilder<double>(
                    stream: _player.speedStream,
                    initialData: _player.speed,
                    builder: (context, snapshot) {
                      final speed = snapshot.data ?? 1.0;

                      const speeds = [
                        0.75,
                        1.0,
                        1.25,
                        1.5,
                        2.0,
                      ];

                      final selected = speeds.contains(speed)
                          ? speed
                          : 1.0;

                      return DropdownButton<double>(
                        value: selected,
                        items: speeds.map((value) {
                          return DropdownMenuItem<double>(
                            value: value,
                            child: Text('${value}x'),
                          );
                        }).toList(),
                        onChanged: _changeSpeed,
                      );
                    },
                  ),
                ],
              ),

              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }
}
