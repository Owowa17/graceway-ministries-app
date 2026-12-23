import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:just_audio/just_audio.dart';
import 'package:just_audio_background/just_audio_background.dart';

import 'audio_player_service.dart';
import 'helpers.dart';
import 'live_studio.dart';

// ============================================================
// GRACEWAY RADIO CONFIGURATION
// ============================================================

class GracewayRadioConfig {
  static const String apiUrl =
      'https://graceway-radio.gracewayandhealingministries.workers.dev';

  static const String stationName = 'Graceway Radio';

  static const String tagline =
      'Worship, Prayer and the Word of God.';

  static const Duration requestTimeout =
      Duration(seconds: 10);

  static const Duration liveCheckInterval =
      Duration(seconds: 15);
}

// ============================================================
// GRACEWAY RADIO PAGE — AUDIO ONLY
// Uses the shared AudioPlayerService player.
// ============================================================

class LivePage extends StatefulWidget {
  const LivePage({super.key});

  @override
  State<LivePage> createState() => _LivePageState();
}

class _LivePageState extends State<LivePage> {
  // IMPORTANT:
  // Never create another AudioPlayer in this page.
  // Radio, Media Library and Mini Player share this player.
  AudioPlayer get _player => audioPlayerService.player;

  StreamSubscription<PlayerState>? _stateSub;

  Timer? _syncTimer;
  Timer? _livePollTimer;

  bool _loading = true;
  bool _wantPlaying = false;

  bool _syncing = false;
  bool _syncRequested = false;
  bool _pendingAutoPlay = false;

  bool _checkingLive = false;

  bool _idle = false;
  bool _isOfflineMode = false;
  bool _isLiveNow = false;

  DateTime _lastSync =
      DateTime.fromMillisecondsSinceEpoch(0);

  String? _errorMessage;

  String _program = '';
  String _track = '';
  String _nextText = '';

  static const String _offlineAsset =
      'assets/audio/offline_worship.mp3';

  // ==========================================================
  // INITIALIZATION
  // ==========================================================

  @override
  void initState() {
    super.initState();

    // Listen to the shared player.
    _stateSub = _player.playerStateStream.listen(
      _onPlayerStateChanged,
    );

    // Check whether Graceway is broadcasting.
    _checkLiveStatus();

    // Live status is independent of radio playback.
    _livePollTimer = Timer.periodic(
      GracewayRadioConfig.liveCheckInterval,
      (_) => _checkLiveStatus(),
    );

    // Load the current radio programme.
    _sync(autoPlay: false);
  }

  // ==========================================================
  // PLAYER STATE
  // ==========================================================

  void _onPlayerStateChanged(PlayerState state) {
    if (!mounted) return;

    if (state.processingState == ProcessingState.completed &&
        _wantPlaying) {
      _scheduleSync(
        const Duration(seconds: 1),
        autoPlay: true,
      );
    }
  }

  // ==========================================================
  // SYNC SCHEDULER
  // ==========================================================

  void _scheduleSync(
    Duration delay, {
    required bool autoPlay,
  }) {
    _syncTimer?.cancel();

    _syncTimer = Timer(delay, () {
      if (mounted) {
        _sync(autoPlay: autoPlay);
      }
    });
  }

  // ==========================================================
  // NEXT PROGRAMME LABEL
  // ==========================================================

  String _nextLabel(dynamic next) {
    if (next is! Map) return '';

    final startsAt = DateTime.tryParse(
      next['startsAt']?.toString() ?? '',
    );

    if (startsAt == null) return '';

    final title =
        next['title']?.toString() ?? 'Next programme';

    final localTime = startsAt.toLocal();

    final hh = localTime.hour.toString().padLeft(2, '0');
    final mm = localTime.minute.toString().padLeft(2, '0');

    return 'Up next: $title at $hh:$mm';
  }

  // ==========================================================
  // INDEPENDENT LIVE STATUS CHECK
  // ==========================================================

  Future<void> _checkLiveStatus() async {
    if (!mounted || _checkingLive) return;

    _checkingLive = true;

    try {
      final response = await http
          .get(
            Uri.parse(
              '${GracewayRadioConfig.apiUrl}/live_status',
            ),
          )
          .timeout(GracewayRadioConfig.requestTimeout);

      if (response.statusCode != 200) return;

      final dynamic data = jsonDecode(response.body);

      if (data is! Map) return;

      final bool isLive = data['isLive'] == true;

      if (!mounted || isLive == _isLiveNow) return;

      setState(() {
        _isLiveNow = isLive;
      });
    } catch (_) {
      // Keep the last known status during temporary network errors.
    } finally {
      _checkingLive = false;
    }
  }

  // ==========================================================
  // RADIO SERVER SYNCHRONISATION
  // ==========================================================

  Future<void> _sync({
    required bool autoPlay,
  }) async {
    if (!mounted) return;

    // Queue requests instead of running overlapping syncs.
    if (_syncing) {
      _syncRequested = true;
      _pendingAutoPlay =
          _pendingAutoPlay || autoPlay;
      return;
    }

    _syncing = true;
    _syncTimer?.cancel();

    if (!_isOfflineMode) {
      setState(() {
        _loading = true;
        _errorMessage = null;
      });
    }

    try {
      // Avoid excessive server requests.
      final since = DateTime.now().difference(_lastSync);

      if (since < const Duration(seconds: 3)) {
        await Future<void>.delayed(
          const Duration(seconds: 3) - since,
        );
      }

      if (!mounted) return;

      _lastSync = DateTime.now();

      // ------------------------------------------------------
      // GET CURRENT RADIO PROGRAMME
      // ------------------------------------------------------

      final stopwatch = Stopwatch()..start();

      final response = await http
          .get(
            Uri.parse(
              '${GracewayRadioConfig.apiUrl}/now',
            ),
          )
          .timeout(GracewayRadioConfig.requestTimeout);

      if (response.statusCode != 200) {
        throw Exception(
          'Radio server replied ${response.statusCode}',
        );
      }

      final dynamic data = jsonDecode(response.body);

      if (data is! Map) {
        throw Exception(
          'Unexpected radio server response',
        );
      }

      final int refresh =
          (data['refreshAfter'] as num?)?.toInt() ?? 60;

      // ------------------------------------------------------
      // RADIO OFF AIR
      // ------------------------------------------------------

      if (data['status'] != 'playing') {
        await _player.stop();
        await _player.setLoopMode(LoopMode.off);

        _wantPlaying = false;
        _isOfflineMode = false;

        if (!mounted) return;

        setState(() {
          _idle = true;
          _loading = false;

          _program = '';
          _track = '';

          _nextText = _nextLabel(data['next']);
          _errorMessage = null;
        });

        _scheduleSync(
          Duration(
            seconds: refresh.clamp(5, 300).toInt(),
          ),
          autoPlay: false,
        );

        return;
      }

      // ------------------------------------------------------
      // VALIDATE AUDIO URL
      // ------------------------------------------------------

      final String? url = data['url']?.toString();

      if (url == null || url.trim().isEmpty) {
        throw Exception(
          'Radio audio URL is missing',
        );
      }

      final Uri? audioUri = Uri.tryParse(url);

      if (audioUri == null ||
          audioUri.scheme != 'https' ||
          audioUri.host.isEmpty) {
        throw Exception(
          'Radio audio URL is invalid',
        );
      }

      final int offset =
          (data['offsetSeconds'] as num?)?.toInt() ?? 0;

      final String programTitle =
          data['programTitle']?.toString() ??
              GracewayRadioConfig.stationName;

      final String trackTitle =
          data['trackTitle']?.toString() ??
              'Graceway Radio';

      // ------------------------------------------------------
      // LOAD RADIO AUDIO WITH BACKGROUND METADATA
      // ------------------------------------------------------

      await _player.setLoopMode(LoopMode.off);

      await _player.setAudioSource(
        AudioSource.uri(
          audioUri,
          tag: MediaItem(
            id: audioUri.toString(),
            title: trackTitle,
            artist: programTitle,
            album: GracewayRadioConfig.stationName,
          ),
        ),
      );

      if (!mounted) return;

      // ------------------------------------------------------
      // OPTIONAL AUDIO SYNCHRONISATION
      // ------------------------------------------------------

      final int elapsedSeconds =
          stopwatch.elapsed.inSeconds;

      final Duration targetPosition = Duration(
        seconds: (offset + elapsedSeconds)
            .clamp(0, 86400),
      );

      // Some servers do not support seeking.
      // Seeking errors must never prevent audio playback.

      if (targetPosition > Duration.zero) {
        try {
          final Duration? duration = _player.duration;

          if (duration == null ||
              targetPosition < duration) {
            await _player.seek(targetPosition);
          }
        } catch (_) {
          // Continue from the available starting position.
        }
      }

      if (!mounted) return;

      // ------------------------------------------------------
      // PLAY ONLY WHEN REQUESTED BY THE LISTENER
      // ------------------------------------------------------

      _isOfflineMode = false;

      if (autoPlay && _wantPlaying) {
        await _player.play();
      }

      if (!mounted) return;

      setState(() {
        _idle = false;
        _loading = false;

        _errorMessage = null;

        _program = programTitle;
        _track = trackTitle;

        _nextText = _nextLabel(data['next']);
      });

      // ------------------------------------------------------
      // REFRESH WHILE LISTENING
      // ------------------------------------------------------

      if (_wantPlaying) {
        _scheduleSync(
          Duration(
            seconds: refresh.clamp(5, 300).toInt() + 1,
          ),
          autoPlay: true,
        );
      }
    } catch (error) {
      if (mounted) {
        await _playOfflineFallback(
          error: error,
        );
      }
    } finally {
      _syncing = false;

      // Process any Play request received during synchronisation.
      if (mounted && _syncRequested) {
        final bool shouldAutoPlay =
            _pendingAutoPlay;

        _syncRequested = false;
        _pendingAutoPlay = false;

        _scheduleSync(
          const Duration(milliseconds: 300),
          autoPlay: shouldAutoPlay,
        );
      }
    }
  }

  // ==========================================================
  // OFFLINE WORSHIP FALLBACK
  // ==========================================================

  Future<void> _playOfflineFallback({
    Object? error,
  }) async {
    try {
      if (!_isOfflineMode) {
        await _player.setAudioSource(
          AudioSource.asset(
            _offlineAsset,
            tag: const MediaItem(
              id: 'graceway-offline-worship',
              title: 'Worship and Encouragement',
              artist: 'Graceway Radio',
              album: 'Graceway Offline Worship',
            ),
          ),
        );

        await _player.setLoopMode(LoopMode.one);
      }

      _isOfflineMode = true;

      if (_wantPlaying) {
        await _player.play();
      }

      if (!mounted) return;

      setState(() {
        _loading = false;
        _idle = false;

        _errorMessage = null;

        _program = 'OFFLINE MODE';

        _track = 'Worship and Encouragement';

        _nextText =
            'Waiting for internet to reconnect...';
      });

      // Retry the radio server periodically.
      _scheduleSync(
        const Duration(seconds: 30),
        autoPlay: _wantPlaying,
      );
    } catch (fallbackError) {
      _wantPlaying = false;
      _isOfflineMode = false;

      try {
        await _player.stop();
      } catch (_) {}

      if (!mounted) return;

      setState(() {
        _loading = false;

        _errorMessage =
            'Unable to play Graceway Radio. '
            'Please check your internet connection '
            'and confirm that the offline worship audio '
            'asset is included in the app.';
      });

      debugPrint(
        'Graceway Radio fallback error: $fallbackError',
      );
    }
  }

  // ==========================================================
  // PLAY / PAUSE
  // ==========================================================

  Future<void> _toggle() async {
    if (_wantPlaying) {
      _wantPlaying = false;

      _syncTimer?.cancel();

      try {
        await _player.pause();
      } catch (_) {}

      if (mounted) {
        setState(() {});
      }

      return;
    }

    _wantPlaying = true;

    if (mounted) {
      setState(() {});
    }

    // Offline worship is already loaded.
    if (_isOfflineMode) {
      try {
        await _player.play();
      } catch (_) {
        await _playOfflineFallback();
      }

      return;
    }

    await _sync(autoPlay: true);
  }

  // ==========================================================
  // MANUAL RETRY
  // ==========================================================

  Future<void> _retryRadio() async {
    if (!mounted) return;

    _syncTimer?.cancel();

    _lastSync =
        DateTime.fromMillisecondsSinceEpoch(0);

    if (_isOfflineMode) {
      try {
        await _player.stop();
      } catch (_) {}

      _isOfflineMode = false;
    }

    await _sync(autoPlay: _wantPlaying);
  }

  // ==========================================================
  // OPEN GRACEWAY LIVE
  // ==========================================================

  Future<void> _openLiveStream() async {
    final bool wasPlaying = _wantPlaying;

    _wantPlaying = false;

    _syncTimer?.cancel();

    try {
      await _player.pause();
    } catch (_) {}

    if (mounted) {
      setState(() {});
    }

    if (!mounted) return;

    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => const GracewayLivePage(
          broadcaster: false,
        ),
      ),
    );

    if (wasPlaying && mounted) {
      _wantPlaying = true;

      _lastSync =
          DateTime.fromMillisecondsSinceEpoch(0);

      await _sync(autoPlay: true);
    }

    if (mounted) {
      _checkLiveStatus();
    }
  }

  // ==========================================================
  // OPEN LIVE STUDIO
  // ==========================================================

  void _openLiveStudio() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => const GracewayLiveStudioPage(),
      ),
    );
  }

  // ==========================================================
  // DISPOSE
  // ==========================================================

  @override
  void dispose() {
    _syncTimer?.cancel();
    _livePollTimer?.cancel();

    _stateSub?.cancel();

    // DO NOT dispose _player.
    // It belongs to AudioPlayerService and is shared
    // with Media Library, Mini Player and audio pages.

    super.dispose();
  }

  // ==========================================================
  // USER INTERFACE
  // ==========================================================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kBg,

      appBar: AppBar(
        title: const Text('Graceway Radio'),
        backgroundColor: kBlue,
        foregroundColor: Colors.white,
      ),

      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),

          children: [
            const SizedBox(height: 12),

            // ==================================================
            // GRACEWAY LIVE NOW BANNER
            // ==================================================

            if (_isLiveNow) ...[
              GestureDetector(
                onTap: _openLiveStream,

                child: Container(
                  margin: const EdgeInsets.only(bottom: 20),
                  padding: const EdgeInsets.all(16),

                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        Colors.red.shade700,
                        Colors.red.shade900,
                      ],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),

                    borderRadius: BorderRadius.circular(16),

                    boxShadow: [
                      BoxShadow(
                        color: Colors.red.withValues(alpha: 0.3),
                        blurRadius: 12,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),

                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),

                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.2),
                          shape: BoxShape.circle,
                        ),

                        child: const Icon(
                          Icons.sensors,
                          color: Colors.white,
                          size: 28,
                        ),
                      ),

                      const SizedBox(width: 16),

                      const Expanded(
                        child: Column(
                          crossAxisAlignment:
                              CrossAxisAlignment.start,

                          children: [
                            Row(
                              children: [
                                Icon(
                                  Icons.circle,
                                  color: Colors.white,
                                  size: 10,
                                ),

                                SizedBox(width: 6),

                                Text(
                                  'PASTOR IS LIVE NOW',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 12,
                                    letterSpacing: 1,
                                  ),
                                ),
                              ],
                            ),

                            SizedBox(height: 4),

                            Text(
                              'Tap to watch, listen and chat',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ),

                      const Icon(
                        Icons.play_circle_fill,
                        color: Colors.white,
                        size: 36,
                      ),
                    ],
                  ),
                ),
              ),
            ],

            // ==================================================
            // AUDIO RADIO PLAYER
            // ==================================================

            Container(
              padding: const EdgeInsets.all(28),

              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: _isOfflineMode
                      ? [
                          Colors.grey.shade700,
                          Colors.grey.shade900,
                        ]
                      : const [
                          kBlue,
                          Color(0xFF244E9D),
                          Color(0xFF10245B),
                        ],

                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),

                borderRadius: BorderRadius.circular(28),

                boxShadow: [
                  BoxShadow(
                    color: (_isOfflineMode
                            ? Colors.grey
                            : kBlue)
                        .withValues(alpha: 0.20),
                    blurRadius: 24,
                    offset: const Offset(0, 12),
                  ),
                ],
              ),

              child: Column(
                children: [
                  // RADIO ICON

                  Container(
                    width: 110,
                    height: 110,

                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.12),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: kGold,
                        width: 2,
                      ),
                    ),

                    child: Icon(
                      _isOfflineMode
                          ? Icons.wifi_off
                          : Icons.graphic_eq,
                      size: 58,
                      color: kGold,
                    ),
                  ),

                  const SizedBox(height: 22),

                  const Text(
                    'GRACEWAY RADIO',
                    style: TextStyle(
                      color: kGold,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 2,
                      fontSize: 13,
                    ),
                  ),

                  const SizedBox(height: 8),

                  Text(
                    _isOfflineMode
                        ? 'Offline Fallback'
                        : 'Worship, Prayer and the Word of God',

                    textAlign: TextAlign.center,

                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 21,
                      fontWeight: FontWeight.bold,
                    ),
                  ),

                  const SizedBox(height: 8),

                  Text(
                    _isOfflineMode
                        ? 'Playing local worship while we try to reconnect.'
                        : GracewayRadioConfig.tagline,

                    textAlign: TextAlign.center,

                    style: const TextStyle(
                      color: Colors.white70,
                      height: 1.5,
                    ),
                  ),

                  const SizedBox(height: 24),

                  // PLAYER STATUS AND CONTROLS

                  StreamBuilder<PlayerState>(
                    stream: _player.playerStateStream,

                    builder: (context, snapshot) {
                      final state = snapshot.data;

                      final playing =
                          (state?.playing ?? false) &&
                          _wantPlaying;

                      final waiting = _loading;

                      String status;

                      if (waiting) {
                        status = 'CONNECTING...';
                      } else if (_idle) {
                        status = 'OFF AIR';
                      } else if (_isOfflineMode) {
                        status = playing
                            ? 'OFFLINE PLAYBACK'
                            : 'OFFLINE MODE';
                      } else if (playing) {
                        status = 'ON AIR';
                      } else {
                        status = 'READY TO LISTEN';
                      }

                      return Column(
                        children: [
                          Text(
                            status,

                            style: TextStyle(
                              color: _isOfflineMode
                                  ? Colors.orange
                                  : kGold,
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 1.5,
                            ),
                          ),

                          if (_program.isNotEmpty) ...[
                            const SizedBox(height: 12),

                            Text(
                              _program,
                              textAlign: TextAlign.center,

                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],

                          if (_track.isNotEmpty) ...[
                            const SizedBox(height: 4),

                            Text(
                              _track,
                              textAlign: TextAlign.center,

                              style: const TextStyle(
                                color: Colors.white70,
                              ),
                            ),
                          ],

                          if (_idle) ...[
                            const SizedBox(height: 10),

                            const Text(
                              'Graceway Radio is off air right now. '
                              'Please check back soon.',

                              textAlign: TextAlign.center,

                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 13,
                                height: 1.4,
                              ),
                            ),
                          ],

                          if (_nextText.isNotEmpty) ...[
                            const SizedBox(height: 8),

                            Text(
                              _nextText,
                              textAlign: TextAlign.center,

                              style: const TextStyle(
                                color: kGold,
                                fontSize: 12,
                              ),
                            ),
                          ],

                          const SizedBox(height: 16),

                          // PLAY / PAUSE BUTTON

                          SizedBox(
                            width: 82,
                            height: 82,

                            child: ElevatedButton(
                              onPressed: waiting ? null : _toggle,

                              style: ElevatedButton.styleFrom(
                                backgroundColor: kGold,
                                foregroundColor: kBlue,

                                disabledBackgroundColor:
                                    kGold.withValues(alpha: 0.5),

                                shape: const CircleBorder(),
                                padding: EdgeInsets.zero,
                              ),

                              child: waiting
                                  ? const CircularProgressIndicator(
                                      color: kBlue,
                                    )
                                  : Icon(
                                      playing
                                          ? Icons.pause
                                          : Icons.play_arrow,
                                      size: 44,
                                    ),
                            ),
                          ),
                        ],
                      );
                    },
                  ),

                  // ERROR AND RETRY

                  if (_errorMessage != null) ...[
                    const SizedBox(height: 18),

                    Text(
                      _errorMessage!,
                      textAlign: TextAlign.center,

                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 13,
                      ),
                    ),

                    TextButton.icon(
                      onPressed: _loading ? null : _retryRadio,

                      icon: const Icon(
                        Icons.refresh,
                        color: kGold,
                      ),

                      label: const Text(
                        'Try again',
                        style: TextStyle(color: kGold),
                      ),
                    ),
                  ],
                ],
              ),
            ),

            const SizedBox(height: 24),

            // ==================================================
            // WELCOME SECTION
            // ==================================================

            const Text(
              'Welcome to Graceway Radio',

              style: TextStyle(
                color: kBlue,
                fontSize: 20,
                fontWeight: FontWeight.bold,
              ),
            ),

            const SizedBox(height: 8),

            const Text(
              'Stay connected through worship, encouragement, '
              'prayer and the message of God. '
              'Graceway Radio brings you spiritual nourishment '
              'wherever you are.',

              style: TextStyle(
                height: 1.6,
                color: Colors.black87,
              ),
            ),

            const SizedBox(height: 24),

            // ==================================================
            // GRACEWAY LIVE STUDIO
            // ==================================================

            Container(
              padding: const EdgeInsets.all(18),

              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),

                border: Border.all(
                  color: kGold.withValues(alpha: 0.45),
                ),
              ),

              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,

                children: [
                  const Row(
                    children: [
                      Icon(
                        Icons.video_camera_front,
                        color: kBlue,
                        size: 28,
                      ),

                      SizedBox(width: 10),

                      Expanded(
                        child: Text(
                          'Graceway Live Studio',

                          style: TextStyle(
                            color: kBlue,
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 10),

                  const Text(
                    'Your ministry broadcasting centre. '
                    'Go live, watch live and follow Graceway '
                    'on your favourite platforms. '
                    'Video and audio broadcasting remain available.',

                    style: TextStyle(
                      height: 1.5,
                      color: Colors.black87,
                    ),
                  ),

                  const SizedBox(height: 16),

                  SizedBox(
                    width: double.infinity,

                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: kBlue,
                        foregroundColor: Colors.white,

                        padding: const EdgeInsets.symmetric(
                          vertical: 14,
                        ),
                      ),

                      onPressed: _openLiveStudio,

                      icon: const Icon(Icons.video_call),

                      label: const Text('Open Live Studio'),
                    ),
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
}
