
import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:just_audio_background/just_audio_background.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'audio_player_service.dart';
import 'helpers.dart';

// ============================================================
// GRACEWAY & HEALING MINISTRIES
// GRACE PLAY — DAILY GRACE AUDIO LIBRARY
// ============================================================

// Cloudflare R2 audio storage.
// Expected files:
// graceplay/YYYY-MM-DD.mp3

const String _base =
    'https://pub-6be9867e6e68411d958a61977aa15f40.r2.dev/graceplay';

const String _autoplayKey = 'grace_play_autoplay';

class GracePlayPage extends StatefulWidget {
  const GracePlayPage({super.key});

  @override
  State<GracePlayPage> createState() => _GracePlayPageState();
}

class _GracePlayPageState extends State<GracePlayPage> {
  // Always use the existing shared application player.
  AudioPlayer get _player => audioPlayerService.player;

  bool _autoplay = true;
  bool _loading = true;
  bool _busy = false;

  String? _error;

  double? _dragValue;

  late final List<DateTime> _days = List.generate(7, (i) {
    final now = DateTime.now();

    return DateTime(
      now.year,
      now.month,
      now.day - i,
    );
  });

  // ==========================================================
  // DATE HELPERS
  // ==========================================================

  String _key(DateTime date) {
    return '${date.year}-'
        '${date.month.toString().padLeft(2, '0')}-'
        '${date.day.toString().padLeft(2, '0')}';
  }

  String _id(DateTime date) {
    return 'graceplay-${_key(date)}';
  }

  String _label(DateTime date) {
    if (_key(date) == _key(_days.first)) {
      return 'Today';
    }

    if (_key(date) == _key(_days[1])) {
      return 'Yesterday';
    }

    return _key(date);
  }

  // ==========================================================
  // CURRENT MEDIA
  // ==========================================================

  String? get _loadedId {
    final tag = _player.sequenceState?.currentSource?.tag;

    return tag is MediaItem ? tag.id : null;
  }

  bool _isGracePlay(DateTime date) {
    return _loadedId == _id(date);
  }

  bool get _hasGracePlayAudio {
    return (_loadedId ?? '').startsWith('graceplay-');
  }

  bool _isPlaying(DateTime date) {
    return _isGracePlay(date) &&
        _player.playing &&
        _player.processingState != ProcessingState.completed;
  }

  // ==========================================================
  // INITIALIZATION
  // ==========================================================

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    try {
      final prefs = await SharedPreferences.getInstance();

      if (!mounted) return;

      final autoplay = prefs.getBool(_autoplayKey) ?? true;

      setState(() {
        _autoplay = autoplay;
        _loading = false;
      });

      if (!autoplay) return;

      // Never interrupt an existing radio stream or another
      // audio feature.
      if (_player.audioSource != null && !_hasGracePlayAudio) {
        debugPrint(
          'Grace Play autoplay skipped: another audio source is loaded.',
        );
        return;
      }

      // Do not replace another Grace Play episode automatically.
      if (_hasGracePlayAudio &&
          _loadedId != _id(_days.first)) {
        return;
      }

      // Resume today's episode if it is already loaded.
      if (_isGracePlay(_days.first)) {
        if (_player.processingState == ProcessingState.completed) {
          await _player.seek(Duration.zero);
        }

        if (!_player.playing) {
          await _player.play();
        }

        return;
      }

      // Only autoplay when the shared player is idle.
      if (_player.audioSource == null) {
        await _loadEpisode(_days.first);
      }
    } catch (e) {
      debugPrint('Grace Play startup error: $e');

      if (mounted) {
        setState(() {
          _error = 'Grace Play could not start automatically.';
        });
      }
    }
  }

  // ==========================================================
  // AUTOPLAY SETTING
  // ==========================================================

  Future<void> _setAutoplay(bool value) async {
    setState(() {
      _autoplay = value;
    });

    try {
      final prefs = await SharedPreferences.getInstance();

      await prefs.setBool(_autoplayKey, value);
    } catch (e) {
      debugPrint('Autoplay preference error: $e');
    }

    if (!value) return;

    // Enabling autoplay should not replace an existing stream.
    if (_player.audioSource != null) return;

    await _play(_days.first);
  }

  // ==========================================================
  // LOAD EPISODE
  // ==========================================================

  Future<void> _loadEpisode(DateTime date) async {
    if (_busy) return;

    setState(() {
      _busy = true;
      _error = null;
      _dragValue = null;
    });

    try {
      final dateKey = _key(date);

      final item = AudioItem(
        id: _id(date),
        title: 'Daily Grace — $dateKey',
        artist: 'Graceway & Healing Ministries',
        album: 'Grace Play',
      audioUrl: '$_base/$dateKey.mp3',
      );

      await audioPlayerService.playList([item]);

      debugPrint('Grace Play loaded: $dateKey');
    } catch (e) {
      debugPrint('Grace Play playback error: $e');

      if (mounted) {
        setState(() {
          _error =
              'Unable to play ${_key(date)}. '
              'The audio may not have been uploaded yet, '
              'or your internet connection may be unavailable.';
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
        });
      }
    }
  }

  // ==========================================================
  // PLAY / PAUSE
  // ==========================================================

  Future<void> _play(DateTime date) async {
    if (_busy) return;

    try {
      setState(() {
        _error = null;
      });

      if (_isGracePlay(date)) {
        if (_player.processingState == ProcessingState.completed) {
          await _player.seek(Duration.zero);
          await _player.play();
        } else if (_player.playing) {
          await _player.pause();
        } else {
          await _player.play();
        }

        return;
      }

      await _loadEpisode(date);
    } catch (e) {
      debugPrint('Grace Play control error: $e');

      if (mounted) {
        setState(() {
          _error = 'Playback failed. Please try again.';
        });
      }
    }
  }

  // ==========================================================
  // SEEK
  // ==========================================================

  Future<void> _seek(Duration position) async {
    try {
      final duration = _player.duration;

      if (duration == null) return;

      final safePosition = position > duration
          ? duration
          : position;

      await _player.seek(safePosition);
    } catch (e) {
      debugPrint('Grace Play seek error: $e');
    }
  }

  // ==========================================================
  // EPISODE NAVIGATION
  // ==========================================================

  Future<void> _previousEpisode() async {
    final currentId = _loadedId;

    final index = _days.indexWhere(
      (date) => _id(date) == currentId,
    );

    if (index >= 0 && index < _days.length - 1) {
      await _play(_days[index + 1]);
    }
  }

  Future<void> _nextEpisode() async {
    final currentId = _loadedId;

    final index = _days.indexWhere(
      (date) => _id(date) == currentId,
    );

    if (index > 0) {
      await _play(_days[index - 1]);
    }
  }

  // ==========================================================
  // DURATION FORMAT
  // ==========================================================

  String _formatDuration(Duration duration) {
    final minutes = duration.inMinutes;
    final seconds = duration.inSeconds % 60;

    return '$minutes:${seconds.toString().padLeft(2, '0')}';
  }

  // ==========================================================
  // PLAYER CARD
  // ==========================================================

  Widget _buildPlayerCard() {
    return Card(
      elevation: 3,
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
      ),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: StreamBuilder<PlayerState>(
          stream: _player.playerStateStream,
          builder: (context, stateSnapshot) {
            final state = stateSnapshot.data ?? _player.playerState;

            final currentDate = _days.where(
              (date) => _isGracePlay(date),
            ).firstOrNull;

            final isGracePlay = currentDate != null;

            final playing = isGracePlay &&
                state.playing &&
                state.processingState != ProcessingState.completed;

            final duration = _player.duration ?? Duration.zero;

            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(
                      Icons.headphones,
                      color: kGold,
                      size: 25,
                    ),
                    SizedBox(width: 9),
                    Text(
                      'NOW PLAYING',
                      style: TextStyle(
                        color: kGold,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 1.3,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 18),

                Text(
                  isGracePlay
                      ? 'Daily Grace — ${_key(currentDate)}'
                      : 'Grace Play',
                  style: const TextStyle(
                    color: kBlue,
                    fontWeight: FontWeight.bold,
                    fontSize: 19,
                  ),
                ),

                const SizedBox(height: 5),

                Text(
                  isGracePlay
                      ? 'Graceway & Healing Ministries'
                      : 'Select a devotional episode to begin.',
                  style: const TextStyle(
                    color: Colors.black54,
                    fontSize: 13,
                  ),
                ),

                const SizedBox(height: 18),

                StreamBuilder<Duration>(
                  stream: _player.positionStream,
                  initialData: _player.position,
                  builder: (context, positionSnapshot) {
                    final position =
                        positionSnapshot.data ?? Duration.zero;

                    final maxMs = duration.inMilliseconds > 0
                        ? duration.inMilliseconds.toDouble()
                        : 1.0;

                    final actualValue =
                        position.inMilliseconds.toDouble();

                    final sliderValue = (_dragValue ?? actualValue)
                        .clamp(0.0, maxMs);

                    return Column(
                      children: [
                        Slider(
                          value: sliderValue,
                          min: 0,
                          max: maxMs,
                          activeColor: kGold,
                          inactiveColor:
                              kGold.withValues(alpha: 0.2),
                          onChanged: isGracePlay && duration > Duration.zero
                              ? (value) {
                                  setState(() {
                                    _dragValue = value;
                                  });
                                }
                              : null,
                          onChangeEnd: isGracePlay
                              ? (value) async {
                                  await _seek(
                                    Duration(
                                      milliseconds: value.round(),
                                    ),
                                  );

                                  if (mounted) {
                                    setState(() {
                                      _dragValue = null;
                                    });
                                  }
                                }
                              : null,
                        ),

                        Row(
                          mainAxisAlignment:
                              MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              _formatDuration(
                                Duration(
                                  milliseconds:
                                      sliderValue.round(),
                                ),
                              ),
                              style: const TextStyle(
                                color: Colors.black54,
                                fontSize: 12,
                              ),
                            ),
                            Text(
                              _formatDuration(duration),
                              style: const TextStyle(
                                color: Colors.black54,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ],
                    );
                  },
                ),

                const SizedBox(height: 12),

                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    IconButton(
                      tooltip: 'Previous episode',
                      onPressed: isGracePlay && !_busy
                          ? _previousEpisode
                          : null,
                      icon: const Icon(
                        Icons.skip_previous_rounded,
                        size: 34,
                      ),
                      color: kBlue,
                    ),

                    const SizedBox(width: 12),

                    SizedBox(
                      width: 64,
                      height: 64,
                      child: FilledButton(
                        onPressed: _busy
                            ? null
                            : isGracePlay
                                ? () => _play(currentDate)
                                : () => _play(_days.first),
                        style: FilledButton.styleFrom(
                          backgroundColor: kBlue,
                          foregroundColor: Colors.white,
                          shape: const CircleBorder(),
                          padding: EdgeInsets.zero,
                        ),
                        child: _busy
                            ? const SizedBox(
                                height: 24,
                                width: 24,
                                child: CircularProgressIndicator(
                                  color: Colors.white,
                                  strokeWidth: 2,
                                ),
                              )
                            : Icon(
                                playing
                                    ? Icons.pause_rounded
                                    : Icons.play_arrow_rounded,
                                size: 38,
                              ),
                      ),
                    ),

                    const SizedBox(width: 12),

                    IconButton(
                      tooltip: 'Next episode',
                      onPressed: isGracePlay && !_busy
                          ? _nextEpisode
                          : null,
                      icon: const Icon(
                        Icons.skip_next_rounded,
                        size: 34,
                      ),
                      color: kBlue,
                    ),
                  ],
                ),

                if (state.processingState == ProcessingState.buffering ||
                    state.processingState == ProcessingState.loading)
                  const Padding(
                    padding: EdgeInsets.only(top: 12),
                    child: LinearProgressIndicator(
                      color: kGold,
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }

  // ==========================================================
  // EPISODE LIST
  // ==========================================================

  Widget _buildEpisode(DateTime date) {
    final selected = _isGracePlay(date);
    final playing = _isPlaying(date);

    return Card(
      elevation: selected ? 2 : 0,
      color: selected
          ? kBlue.withValues(alpha: 0.06)
          : Colors.white,
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: selected ? kGold : Colors.black12,
        ),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 5,
        ),
        leading: CircleAvatar(
          backgroundColor: selected ? kBlue : kBg,
          child: Icon(
            playing
                ? Icons.equalizer_rounded
                : Icons.headphones_rounded,
            color: selected ? kGold : kBlue,
          ),
        ),
        title: Text(
          _label(date),
          style: const TextStyle(
            color: kBlue,
            fontWeight: FontWeight.bold,
          ),
        ),
        subtitle: Text(
          'Daily Grace • ${_key(date)}',
          style: const TextStyle(fontSize: 12),
        ),
        trailing: Icon(
          playing
              ? Icons.pause_circle_filled
              : Icons.play_circle_fill,
          color: kGold,
          size: 36,
        ),
        onTap: _busy ? null : () => _play(date),
      ),
    );
  }

  // ==========================================================
  // PAGE
  // ==========================================================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kBg,
      appBar: AppBar(
        title: const Text('Grace Play'),
      ),
      body: _loading
          ? const Center(
              child: CircularProgressIndicator(
                color: kGold,
              ),
            )
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                // INTRODUCTION

                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [
                        kBlue,
                        Color(0xFF253F85),
                      ],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.headphones,
                        color: kGold,
                        size: 38,
                      ),
                      SizedBox(height: 14),
                      Text(
                        'Grace Play',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 25,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      SizedBox(height: 6),
                      Text(
                        'Daily Grace. Anywhere. Anytime.',
                        style: TextStyle(
                          color: Colors.white70,
                          fontSize: 14,
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 14),

                // AUTOPLAY

                Card(
                  color: Colors.white,
                  child: SwitchListTile(
                    activeThumbColor: kGold,
                    title: const Text(
                      'Autoplay today’s devotional',
                      style: TextStyle(
                        color: kBlue,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    subtitle: const Text(
                      'Play automatically when the shared player is idle.',
                    ),
                    value: _autoplay,
                    onChanged: _setAutoplay,
                  ),
                ),

                const SizedBox(height: 14),

                // ERROR

                if (_error != null)
                  Card(
                    color: Colors.red.shade50,
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Row(
                        children: [
                          Icon(
                            Icons.error_outline,
                            color: Colors.red.shade700,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              _error!,
                              style: TextStyle(
                                color: Colors.red.shade800,
                                fontSize: 13,
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: 'Retry',
                            onPressed: _busy
                                ? null
                                : () => _play(_days.first),
                            icon: const Icon(Icons.refresh),
                          ),
                        ],
                      ),
                    ),
                  ),

                const SizedBox(height: 10),

                // PLAYER

                _buildPlayerCard(),

                const SizedBox(height: 24),

                // LIBRARY

                const Text(
                  'YOUR DAILY GRACE LIBRARY',
                  style: TextStyle(
                    color: kBlue,
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 1.1,
                  ),
                ),

                const SizedBox(height: 12),

                for (final date in _days)
                  _buildEpisode(date),

                const SizedBox(height: 20),

                const Center(
                  child: Text(
                    'Graceway & Healing Ministries',
                    style: TextStyle(
                      color: Colors.black45,
                      fontSize: 12,
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}
