
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:just_audio_background/just_audio_background.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'audio_player_service.dart';
import 'helpers.dart';

// ============================================================
// GRACEWAY & HEALING MINISTRIES
// GRACE PLAY — LIVE DAILY GRACE AUDIO LIBRARY
// VERSION 2.0
//
// Source: Google Apps Script GracePlay library
// Playback: Existing shared AudioPlayerService
// ============================================================

const String _autoplayKey = 'grace_play_autoplay';

class GracePlayEpisode {
  final String date;
  final String title;
  final String verse;
  final String audioUrl;
  final String audioFileId;
  final String status;

  const GracePlayEpisode({
    required this.date,
    required this.title,
    required this.verse,
    required this.audioUrl,
    required this.audioFileId,
    required this.status,
  });

  factory GracePlayEpisode.fromJson(Map<String, dynamic> json) {
    return GracePlayEpisode(
      date: (json['date'] ?? '').toString(),
      title: (json['title'] ?? 'Daily Grace').toString(),
      verse: (json['verse'] ?? '').toString(),
      audioUrl: (json['audioUrl'] ?? '').toString(),
      audioFileId: (json['audioFileId'] ?? '').toString(),
      status: (json['status'] ?? '').toString(),
    );
  }

  String get id => 'graceplay-$date-$audioFileId';
}

class GracePlayPage extends StatefulWidget {
  const GracePlayPage({super.key});

  @override
  State<GracePlayPage> createState() => _GracePlayPageState();
}

class _GracePlayPageState extends State<GracePlayPage> {
  // Always use the existing shared application player.
  AudioPlayer get _player => audioPlayerService.player;

  final List<GracePlayEpisode> _episodes = [];

  bool _autoplay = true;
  bool _loading = true;
  bool _busy = false;
  bool _refreshing = false;

  String? _error;
  double? _dragValue;

  // ==========================================================
  // CURRENT MEDIA
  // ==========================================================

  String? get _loadedId {
    final tag = _player.sequenceState?.currentSource?.tag;
    return tag is MediaItem ? tag.id : null;
  }

  GracePlayEpisode? get _currentEpisode {
    final id = _loadedId;

    if (id == null) return null;

    for (final episode in _episodes) {
      if (episode.id == id) return episode;
    }

    return null;
  }

  bool _isCurrent(GracePlayEpisode episode) {
    return _loadedId == episode.id;
  }

  bool get _hasGracePlayAudio {
    return (_loadedId ?? '').startsWith('graceplay-');
  }

  bool _isPlaying(GracePlayEpisode episode) {
    return _isCurrent(episode) &&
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

      _autoplay = prefs.getBool(_autoplayKey) ?? true;

      await _fetchLibrary(initial: true);

      if (!mounted || !_autoplay || _episodes.isEmpty) return;

      // Never interrupt Graceway Radio or another audio feature.
      if (_player.audioSource != null && !_hasGracePlayAudio) {
        debugPrint(
          'Grace Play autoplay skipped: another audio source is loaded.',
        );
        return;
      }

      // Do not replace an already loaded Grace Play episode.
      if (_hasGracePlayAudio) {
        final current = _currentEpisode;

        if (current != null) {
          if (_player.processingState == ProcessingState.completed) {
            await _player.seek(Duration.zero);
          }

          if (!_player.playing) {
            await _player.play();
          }
        }

        return;
      }

      // Autoplay the newest published episode only when idle.
      if (_player.audioSource == null) {
        await _loadEpisode(_episodes.first);
      }
    } catch (e) {
      debugPrint('Grace Play startup error: $e');

      if (mounted) {
        setState(() {
          _error = 'Grace Play could not start. Please refresh the library.';
          _loading = false;
        });
      }
    }
  }

  // ==========================================================
  // FETCH PUBLISHED GRACE PLAY LIBRARY
  // ==========================================================

  Future<void> _fetchLibrary({bool initial = false}) async {
    if (!initial && _refreshing) return;

    if (mounted) {
      setState(() {
        if (initial) {
          _loading = true;
        } else {
          _refreshing = true;
        }

        _error = null;
      });
    }

    try {
      final uri = Uri.parse(kScriptUrl).replace(
        queryParameters: {
          'action': 'get_grace_play',
        },
      );

      final response = await http.get(
        uri,
        headers: const {
          'Accept': 'application/json',
        },
      ).timeout(const Duration(seconds: 35));

      if (response.statusCode < 200 ||
          response.statusCode >= 300) {
        throw Exception(
          'Server returned HTTP ${response.statusCode}.',
        );
      }

      final body = response.body.trim();

      if (body.isEmpty) {
        throw Exception('The server returned an empty response.');
      }

      final decoded = jsonDecode(body);

      if (decoded is! Map) {
        throw Exception('Invalid Grace Play server response.');
      }

      final result = Map<String, dynamic>.from(decoded);

      if (result['success'] != true) {
        throw Exception(
          result['message']?.toString() ??
              'Unable to retrieve the Grace Play library.',
        );
      }

      final rawItems = result['items'];

      if (rawItems is! List) {
        throw Exception('The Grace Play library format is invalid.');
      }

      final loadedEpisodes = <GracePlayEpisode>[];

      for (final raw in rawItems) {
        if (raw is! Map) continue;

        final episode = GracePlayEpisode.fromJson(
          Map<String, dynamic>.from(raw),
        );

        final audioUri = Uri.tryParse(episode.audioUrl);

        final validUrl = audioUri != null &&
            audioUri.scheme == 'https' &&
            audioUri.host.isNotEmpty;

        if (episode.status.toLowerCase() != 'ready' ||
            episode.date.isEmpty ||
            episode.audioUrl.isEmpty ||
            !validUrl) {
          continue;
        }

        loadedEpisodes.add(episode);
      }

      if (!mounted) return;

      setState(() {
        _episodes
          ..clear()
          ..addAll(loadedEpisodes);

        _error = loadedEpisodes.isEmpty
            ? 'No published devotional audio is available yet.'
            : null;
      });

      debugPrint(
        'Grace Play library loaded: ${loadedEpisodes.length} episodes.',
      );
    } catch (e) {
      debugPrint('Grace Play library error: $e');

      if (mounted) {
        setState(() {
          _error =
              'Unable to load the Grace Play library. '
              'Check your internet connection and try again.';
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
          _refreshing = false;
        });
      }
    }
  }

  Future<void> _refreshLibrary() async {
    await _fetchLibrary();

    if (!mounted) return;

    if (_episodes.isNotEmpty) {
      say(
        context,
        'Grace Play library refreshed.',
        success: true,
      );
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

    if (!value || _episodes.isEmpty) return;

    // Never replace another active audio source.
    if (_player.audioSource != null) return;

    await _play(_episodes.first);
  }

  // ==========================================================
  // LOAD EPISODE
  // ==========================================================

  Future<void> _loadEpisode(GracePlayEpisode episode) async {
    if (_busy) return;

    setState(() {
      _busy = true;
      _error = null;
      _dragValue = null;
    });

    try {
      final item = AudioItem(
        id: episode.id,
        title: episode.title,
        artist: 'Graceway & Healing Ministries',
        album: 'Grace Play',
        audioUrl: episode.audioUrl,
      );

      // Use the existing shared player service.
      await audioPlayerService.playList([item]);

      debugPrint(
        'Grace Play episode loaded: ${episode.title} (${episode.date})',
      );
    } catch (e) {
      debugPrint('Grace Play playback error: $e');

      if (mounted) {
        setState(() {
          _error =
              'Unable to play "${episode.title}". '
              'Please check your connection or try again.';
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

  Future<void> _play(GracePlayEpisode episode) async {
    if (_busy) return;

    try {
      setState(() {
        _error = null;
      });

      if (_isCurrent(episode)) {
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

      await _loadEpisode(episode);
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

      final safePosition =
          position > duration ? duration : position;

      await _player.seek(safePosition);
    } catch (e) {
      debugPrint('Grace Play seek error: $e');
    }
  }

  // ==========================================================
  // EPISODE NAVIGATION
  // ==========================================================

  Future<void> _previousEpisode() async {
    final current = _currentEpisode;
    if (current == null) return;

    final index = _episodes.indexOf(current);

    // Library is newest first, so older is the next index.
    if (index >= 0 && index < _episodes.length - 1) {
      await _play(_episodes[index + 1]);
    }
  }

  Future<void> _nextEpisode() async {
    final current = _currentEpisode;
    if (current == null) return;

    final index = _episodes.indexOf(current);

    // Previous index is a newer episode.
    if (index > 0) {
      await _play(_episodes[index - 1]);
    }
  }

  // ==========================================================
  // DATE LABEL
  // ==========================================================

  String _label(GracePlayEpisode episode) {
    final today = DateTime.now();

    final todayKey =
        '${today.year}-'
        '${today.month.toString().padLeft(2, '0')}-'
        '${today.day.toString().padLeft(2, '0')}';

    final yesterday = today.subtract(const Duration(days: 1));

    final yesterdayKey =
        '${yesterday.year}-'
        '${yesterday.month.toString().padLeft(2, '0')}-'
        '${yesterday.day.toString().padLeft(2, '0')}';

    if (episode.date == todayKey) return 'Today';
    if (episode.date == yesterdayKey) return 'Yesterday';

    return episode.date;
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
            final state =
                stateSnapshot.data ?? _player.playerState;

            final currentEpisode = _currentEpisode;
            final isGracePlay = currentEpisode != null;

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
                      ? currentEpisode.title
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
                      ? currentEpisode.date
                      : 'Select a devotional episode to begin.',
                  style: const TextStyle(
                    color: Colors.black54,
                    fontSize: 13,
                  ),
                ),

                if (isGracePlay &&
                    currentEpisode.verse.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Text(
                    currentEpisode.verse,
                    style: const TextStyle(
                      color: Colors.black87,
                      fontSize: 13,
                      height: 1.5,
                    ),
                  ),
                ],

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

                    final sliderValue =
                        (_dragValue ?? actualValue).clamp(0.0, maxMs);

                    return Column(
                      children: [
                        Slider(
                          value: sliderValue,
                          min: 0,
                          max: maxMs,
                          activeColor: kGold,
                          inactiveColor: kGold.withValues(alpha: 0.2),
                          onChanged:
                              isGracePlay && duration > Duration.zero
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
                                  milliseconds: sliderValue.round(),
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
                                ? () => _play(currentEpisode)
                                : _episodes.isNotEmpty
                                    ? () => _play(_episodes.first)
                                    : null,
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
  // EPISODE LIST ITEM
  // ==========================================================

  Widget _buildEpisode(GracePlayEpisode episode) {
    final selected = _isCurrent(episode);
    final playing = _isPlaying(episode);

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
          vertical: 7,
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
          episode.title,
          style: const TextStyle(
            color: kBlue,
            fontWeight: FontWeight.bold,
          ),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 4),
            Text(
              '${_label(episode)} • ${episode.date}',
              style: const TextStyle(fontSize: 12),
            ),
            if (episode.verse.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                episode.verse,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 11,
                  color: Colors.black54,
                ),
              ),
            ],
          ],
        ),
        trailing: Icon(
          playing
              ? Icons.pause_circle_filled
              : Icons.play_circle_fill,
          color: kGold,
          size: 36,
        ),
        onTap: _busy ? null : () => _play(episode),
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
        actions: [
          IconButton(
            tooltip: 'Refresh library',
            onPressed: _loading || _refreshing
                ? null
                : _refreshLibrary,
            icon: _refreshing
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                    ),
                  )
                : const Icon(Icons.refresh_rounded),
          ),
        ],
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
                    activeColor: kGold,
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
                            onPressed: _busy || _episodes.isEmpty
                                ? null
                                : () => _play(_episodes.first),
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

                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'YOUR DAILY GRACE LIBRARY',
                        style: TextStyle(
                          color: kBlue,
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 1.1,
                        ),
                      ),
                    ),
                    Text(
                      '${_episodes.length} episode${_episodes.length == 1 ? '' : 's'}',
                      style: const TextStyle(
                        color: Colors.black54,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 12),

                if (_episodes.isEmpty)
                  Card(
                    color: Colors.white,
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        children: [
                          const Icon(
                            Icons.library_music_outlined,
                            color: kGold,
                            size: 42,
                          ),
                          const SizedBox(height: 10),
                          const Text(
                            'No published episodes yet',
                            style: TextStyle(
                              color: kBlue,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 6),
                          const Text(
                            'Published Daily Grace audio will appear here.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: Colors.black54,
                              fontSize: 13,
                            ),
                          ),
                          const SizedBox(height: 12),
                          OutlinedButton.icon(
                            onPressed: _refreshing
                                ? null
                                : _refreshLibrary,
                            icon: const Icon(Icons.refresh),
                            label: const Text('Refresh library'),
                          ),
                        ],
                      ),
                    ),
                  )
                else
                  for (final episode in _episodes)
                    _buildEpisode(episode),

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
