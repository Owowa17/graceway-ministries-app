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
  static const String offlineAlbum = 'Graceway Offline Worship';

  static const String tagline = 'Worship, Prayer and the Word of God.';

  static const Duration requestTimeout = Duration(seconds: 10);
  static const Duration loadTimeout = Duration(seconds: 15);
  static const Duration liveCheckInterval = Duration(seconds: 15);
}

// ============================================================
// GRACEWAY RADIO PAGE
// Shared AudioPlayerService player.
// ============================================================

class LivePage extends StatefulWidget {
  const LivePage({super.key});

  @override
  State<LivePage> createState() => _LivePageState();
}

class _LivePageState extends State<LivePage> {
  AudioPlayer get _player => audioPlayerService.player;

  // True when another screen (e.g. the Media Library) owns the player.
  bool get _libraryInUse {
    final tag = _player.sequenceState?.currentSource?.tag;

    return tag is MediaItem &&
        tag.album != GracewayRadioConfig.stationName &&
        tag.album != GracewayRadioConfig.offlineAlbum;
  }

  StreamSubscription<PlayerState>? _stateSub;

  Timer? _syncTimer;
  Timer? _livePollTimer;

  bool _loading = true;
  bool _wantPlaying = false;
  bool _syncing = false;
  bool _syncRequested = false;
  bool _pendingAutoPlay = false;
  bool _checkingLive = false;
  bool _initialized = false;

  bool _idle = false;
  bool _isOfflineMode = false;
  bool _isLiveNow = false;

  DateTime _lastSync = DateTime.fromMillisecondsSinceEpoch(0);

  String? _errorMessage;

  String _program = '';
  String _track = '';
  String _nextText = '';

  // Tracks the source currently loaded by this page.
  // This prevents reloading the same MP3 on every refresh.
  String? _loadedSourceKey;

  static const String _offlineAsset = 'assets/audio/offline_worship.mp3';

  static const String _offlineSourceKey =
      'asset:assets/audio/offline_worship.mp3';

  // ==========================================================
  // INITIALIZATION
  // ==========================================================

  @override
  void initState() {
    super.initState();

    _livePollTimer = Timer.periodic(
      GracewayRadioConfig.liveCheckInterval,
      (_) => _checkLiveStatus(),
    );

    _initializeRadio();
  }

  Future<void> _initializeRadio() async {
    try {
      await audioPlayerService.init();

      if (!mounted) return;

      _stateSub = _player.playerStateStream.listen(_onPlayerStateChanged);

      _initialized = true;

      await _checkLiveStatus();

      if (!mounted) return;

      await _sync(autoPlay: false);
    } catch (error) {
      debugPrint('Graceway Radio initialization error: $error');

      if (!mounted) return;

      await _playOfflineFallback(error: error);
    }
  }

  // ==========================================================
  // PLAYER STATE
  // ==========================================================

  void _onPlayerStateChanged(PlayerState state) {
    if (!mounted) return;

    // Follow play/pause/stop from the mini player or notification.
    final settled = state.processingState == ProcessingState.ready ||
        state.processingState == ProcessingState.idle;
    final playing =
        state.playing && state.processingState == ProcessingState.ready;

    if (settled &&
        !_syncing &&
        !_libraryInUse &&
        _loadedSourceKey != null &&
        playing != _wantPlaying) {
      setState(() => _wantPlaying = playing);

      if (playing) {
        _scheduleSync(const Duration(seconds: 45), autoPlay: true);
      } else {
        _syncTimer?.cancel();
      }
    }

    if (state.processingState == ProcessingState.completed &&
        _wantPlaying) {
      _scheduleSync(const Duration(seconds: 1), autoPlay: true);
    }
  }

  // ==========================================================
  // SAFE PLAYBACK
  // Do not await player.play() inside synchronization.
  // Its future may remain pending until playback ends.
  // ==========================================================

  void _startPlayback() {
    unawaited(_startPlaybackAsync());
  }

  Future<void> _startPlaybackAsync() async {
    try {
      await _player.play();
    } catch (error) {
      debugPrint('Graceway Radio playback error: $error');

      if (mounted && _wantPlaying && !_isOfflineMode) {
        await _playOfflineFallback(error: error);
      }
    }
  }

  // ==========================================================
  // SYNC SCHEDULER
  // ==========================================================

  void _scheduleSync(Duration delay, {required bool autoPlay}) {
    _syncTimer?.cancel();

    _syncTimer = Timer(delay, () {
      if (!mounted) return;

      // Never take over audio started elsewhere.
      if (_libraryInUse) {
        _wantPlaying = false;
        setState(() {});
        return;
      }

      _sync(autoPlay: autoPlay);
    });
  }

  // ==========================================================
  // NEXT PROGRAMME LABEL
  // ==========================================================

  String _nextLabel(dynamic next) {
    if (next is! Map) return '';

    final startsAt = DateTime.tryParse(next['startsAt']?.toString() ?? '');

    if (startsAt == null) return '';

    final title = next['title']?.toString() ?? 'Next programme';

    final localTime = startsAt.toLocal();

    final hh = localTime.hour.toString().padLeft(2, '0');
    final mm = localTime.minute.toString().padLeft(2, '0');

    return 'Up next: $title at $hh:$mm';
  }

  // ==========================================================
  // LIVE STATUS CHECK
  // ==========================================================

  Future<void> _checkLiveStatus() async {
    if (!mounted || _checkingLive) return;

    _checkingLive = true;

    try {
      final response = await http
          .get(Uri.parse('${GracewayRadioConfig.apiUrl}/live_status'))
          .timeout(GracewayRadioConfig.requestTimeout);

      if (response.statusCode != 200) return;

      final dynamic data = jsonDecode(response.body);

      if (data is! Map) return;

      final bool isLive = data['isLive'] == true;

      if (!mounted || isLive == _isLiveNow) return;

      setState(() {
        _isLiveNow = isLive;
      });
    } catch (error) {
      debugPrint('Graceway live status check: $error');
    } finally {
      _checkingLive = false;
    }
  }

  // ==========================================================
  // RADIO SERVER SYNCHRONISATION
  // ==========================================================

  Future<void> _sync({required bool autoPlay}) async {
    if (!mounted || !_initialized) return;

    // Opening the Radio tab must not interrupt the library.
    if (!autoPlay && _libraryInUse) {
      setState(() => _loading = false);
      return;
    }

    if (_syncing) {
      _syncRequested = true;
      _pendingAutoPlay = _pendingAutoPlay || autoPlay;
      return;
    }

    _syncing = true;
    _syncTimer?.cancel();

    if (!_isOfflineMode && mounted) {
      setState(() {
        _loading = true;
        _errorMessage = null;
      });
    }

    try {
      final since = DateTime.now().difference(_lastSync);

      if (since < const Duration(seconds: 3)) {
        await Future<void>.delayed(const Duration(seconds: 3) - since);
      }

      if (!mounted) return;

      _lastSync = DateTime.now();

      final stopwatch = Stopwatch()..start();

      final response = await http
          .get(Uri.parse('${GracewayRadioConfig.apiUrl}/now'))
          .timeout(GracewayRadioConfig.requestTimeout);

      if (response.statusCode != 200) {
        throw Exception('Radio server replied ${response.statusCode}');
      }

      final dynamic data = jsonDecode(response.body);

      if (data is! Map) {
        throw Exception('Unexpected radio server response');
      }

      final int refresh = (data['refreshAfter'] as num?)?.toInt() ?? 60;

      // ------------------------------------------------------
      // RADIO OFF AIR
      // ------------------------------------------------------

      if (data['status'] != 'playing') {
        await _player.pause();
        await _player.setLoopMode(LoopMode.off);

        _loadedSourceKey = null;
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
          Duration(seconds: refresh.clamp(5, 300).toInt()),
          autoPlay: false,
        );

        return;
      }

      // ------------------------------------------------------
      // VALIDATE AUDIO URL
      // ------------------------------------------------------

      final String? url = data['url']?.toString();

      if (url == null || url.trim().isEmpty) {
        throw Exception('Radio audio URL is missing');
      }

      final Uri? audioUri = Uri.tryParse(url);

      if (audioUri == null ||
          audioUri.scheme != 'https' ||
          audioUri.host.isEmpty) {
        throw Exception('Radio audio URL is invalid');
      }

      final int offset = (data['offsetSeconds'] as num?)?.toInt() ?? 0;

      final String programTitle = data['programTitle']?.toString() ??
          GracewayRadioConfig.stationName;

      final String trackTitle =
          data['trackTitle']?.toString() ?? 'Graceway Radio';

      final String sourceKey = audioUri.toString();

      // ------------------------------------------------------
      // LOAD AUDIO ONLY WHEN THE URL CHANGES
      // ------------------------------------------------------

      if (_loadedSourceKey != sourceKey) {
        await _player.pause();
        await _player.setLoopMode(LoopMode.off);

        await _player
            .setAudioSource(
              AudioSource.uri(
                audioUri,
                tag: MediaItem(
                  id: sourceKey,
                  title: trackTitle,
                  artist: programTitle,
                  album: GracewayRadioConfig.stationName,
                ),
              ),
            )
            .timeout(GracewayRadioConfig.loadTimeout);

        _loadedSourceKey = sourceKey;

        // Synchronize only when a new source is loaded.
        final Duration targetPosition = Duration(
          seconds: (offset + stopwatch.elapsed.inSeconds).clamp(0, 86400),
        );

        if (targetPosition > Duration.zero) {
          try {
            final Duration? duration = _player.duration;

            if (duration == null || targetPosition < duration) {
              await _player.seek(targetPosition);
            }
          } catch (error) {
            debugPrint('Radio seek skipped: $error');
          }
        }
      }

      if (!mounted) return;

      _isOfflineMode = false;

      // Do not restart audio if it is already playing.
      if (autoPlay && _wantPlaying && !_player.playing) {
        _startPlayback();
      }

      setState(() {
        _idle = false;
        _loading = false;
        _errorMessage = null;
        _program = programTitle;
        _track = trackTitle;
        _nextText = _nextLabel(data['next']);
      });

      // Refresh server metadata without reloading the same MP3.
      if (_wantPlaying) {
        _scheduleSync(
          Duration(seconds: refresh.clamp(5, 300).toInt() + 1),
          autoPlay: true,
        );
      }
    } catch (error) {
      debugPrint('Graceway Radio sync error: $error');

      if (mounted) {
        await _playOfflineFallback(error: error);
      }
    } finally {
      _syncing = false;

      if (mounted && _syncRequested) {
        final bool shouldAutoPlay = _pendingAutoPlay;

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

  Future<void> _playOfflineFallback({Object? error}) async {
    if (!_wantPlaying && _libraryInUse) {
      if (mounted) setState(() => _loading = false);
      return;
    }

    try {
      if (_loadedSourceKey != _offlineSourceKey) {
        await _player.pause();

        await _player
            .setAudioSource(
              AudioSource.asset(
                _offlineAsset,
                tag: const MediaItem(
                  id: 'graceway-offline-worship',
                  title: 'Worship and Encouragement',
                  artist: 'Graceway Radio',
                  album: GracewayRadioConfig.offlineAlbum,
                ),
              ),
            )
            .timeout(GracewayRadioConfig.loadTimeout);

        await _player.setLoopMode(LoopMode.one);

        _loadedSourceKey = _offlineSourceKey;
      }

      _isOfflineMode = true;

      if (_wantPlaying && !_player.playing) {
        _startPlayback();
      }

      if (!mounted) return;

      setState(() {
        _loading = false;
        _idle = false;
        _errorMessage = null;
        _program = 'OFFLINE MODE';
        _track = 'Worship and Encouragement';
        _nextText = 'Waiting for internet to reconnect...';
      });

      _scheduleSync(const Duration(seconds: 30), autoPlay: _wantPlaying);
    } catch (fallbackError) {
      _wantPlaying = false;
      _isOfflineMode = false;
      _loadedSourceKey = null;

      try {
        await _player.pause();
      } catch (_) {}

      if (!mounted) return;

      setState(() {
        _loading = false;
        _errorMessage = 'Unable to play Graceway Radio. '
            'Please check your internet connection and try again.';
      });

      debugPrint('Graceway Radio fallback error: $fallbackError');
      debugPrint('Original radio error: $error');
    }
  }

  // ==========================================================
  // PLAY / PAUSE
  // ==========================================================

  Future<void> _toggle() async {
    if (!_initialized || _loading) return;

    // Reload the radio if something else replaced its audio.
    final tag = _player.sequenceState?.currentSource?.tag;
    final radioId =
        _isOfflineMode ? 'graceway-offline-worship' : _loadedSourceKey;

    if (tag is! MediaItem || tag.id != radioId) {
      _syncTimer?.cancel();
      _loadedSourceKey = null;
      _isOfflineMode = false;
      _wantPlaying = false;
    }

    if (_wantPlaying) {
      _wantPlaying = false;
      _syncTimer?.cancel();

      try {
        await _player.pause();
      } catch (error) {
        debugPrint('Radio pause error: $error');
      }

      if (mounted) setState(() {});
      return;
    }

    _wantPlaying = true;

    if (mounted) setState(() {});

    // Resume an already-loaded source immediately.
    if (_loadedSourceKey != null && !_idle) {
      _startPlayback();

      _scheduleSync(
        Duration(seconds: _isOfflineMode ? 30 : 45),
        autoPlay: true,
      );

      return;
    }

    await _sync(autoPlay: true);
  }

  // ==========================================================
  // MANUAL RETRY
  // ==========================================================

  Future<void> _retryRadio() async {
    if (!mounted || !_initialized) return;

    _syncTimer?.cancel();

    _lastSync = DateTime.fromMillisecondsSinceEpoch(0);

    if (_isOfflineMode) {
      try {
        await _player.pause();
      } catch (_) {}

      _isOfflineMode = false;
      _loadedSourceKey = null;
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

    if (mounted) setState(() {});

    if (!mounted) return;

    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => const GracewayLivePage(broadcaster: false),
      ),
    );

    if (wasPlaying && mounted) {
      _wantPlaying = true;

      _lastSync = DateTime.fromMillisecondsSinceEpoch(0);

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
      MaterialPageRoute(builder: (_) => const GracewayLiveStudioPage()),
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

    // Do not dispose the shared AudioPlayer.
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

            // GRACEWAY LIVE NOW BANNER

            if (_isLiveNow) ...[
              GestureDetector(
                onTap: _openLiveStream,
                child: Container(
                  margin: const EdgeInsets.only(bottom: 20),
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [Colors.red.shade700, Colors.red.shade900],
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
                          crossAxisAlignment: CrossAxisAlignment.start,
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

            // RADIO PLAYER CARD

            Container(
              padding: const EdgeInsets.all(28),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: _isOfflineMode
                      ? [Colors.grey.shade700, Colors.grey.shade900]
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
                    color: (_isOfflineMode ? Colors.grey : kBlue)
                        .withValues(alpha: 0.20),
                    blurRadius: 24,
                    offset: const Offset(0, 12),
                  ),
                ],
              ),
              child: Column(
                children: [
                  Container(
                    width: 110,
                    height: 110,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.12),
                      shape: BoxShape.circle,
                      border: Border.all(color: kGold, width: 2),
                    ),
                    child: Icon(
                      _isOfflineMode ? Icons.wifi_off : Icons.graphic_eq,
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

                  StreamBuilder<PlayerState>(
                    stream: _player.playerStateStream,
                    builder: (context, snapshot) {
                      final state = snapshot.data;

                      final playing =
                          (state?.playing ?? false) && _wantPlaying;

                      final waiting = _loading;

                      String status;

                      if (waiting) {
                        status = 'CONNECTING...';
                      } else if (_idle) {
                        status = 'OFF AIR';
                      } else if (_isOfflineMode) {
                        status =
                            playing ? 'OFFLINE PLAYBACK' : 'OFFLINE MODE';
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
                              color: _isOfflineMode ? Colors.orange : kGold,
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
                              style: const TextStyle(color: Colors.white70),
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
                      icon: const Icon(Icons.refresh, color: kGold),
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

            // WELCOME SECTION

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
              style: TextStyle(height: 1.6, color: Colors.black87),
            ),

            const SizedBox(height: 24),

            // GRACEWAY LIVE STUDIO

            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: kGold.withValues(alpha: 0.45)),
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
                    style: TextStyle(height: 1.5, color: Colors.black87),
                  ),

                  const SizedBox(height: 16),

                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: kBlue,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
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
