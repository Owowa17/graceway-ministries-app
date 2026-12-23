
import 'dart:async';

import 'package:audio_session/audio_session.dart';
import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';
import 'package:just_audio_background/just_audio_background.dart';

// ============================================================
// GRACEWAY AUDIO ITEM
// ============================================================

@immutable
class AudioItem {
  final String id;
  final String title;
  final String artist;
  final String audioUrl;
  final String? artworkUrl;
  final String album;

  const AudioItem({
    required this.id,
    required this.title,
    required this.artist,
    required this.audioUrl,
    this.artworkUrl,
    this.album = 'Graceway Media',
  });
}

// ============================================================
// GRACEWAY AUDIO PLAYER SERVICE
// ============================================================

class AudioPlayerService extends ChangeNotifier {
  AudioPlayerService._();

  static final AudioPlayerService instance =
      AudioPlayerService._();

  // One shared player for the entire application.
  final AudioPlayer player = AudioPlayer();

  // Initialization state.
  bool _initialized = false;
  bool _backgroundReady = false;

  // Prevent simultaneous initialization.
  Future<void>? _initializationFuture;

  // Retain stream subscriptions.
  final List<StreamSubscription<dynamic>> _subscriptions = [];

  // Error state.
  String? _lastError;

  // Current playlist metadata.
  List<AudioItem> _playlistItems = [];

  // ==========================================================
  // PUBLIC GETTERS
  // ==========================================================

  bool get isInitialized => _initialized;

  bool get backgroundReady => _backgroundReady;

  String? get lastError => _lastError;

  bool get isPlaying => player.playing;

  bool get hasAudioSource => player.audioSource != null;

  Duration get position => player.position;

  Duration? get duration => player.duration;

  Duration get bufferedPosition => player.bufferedPosition;

  int? get currentIndex => player.currentIndex;

  List<AudioItem> get playlistItems =>
      List<AudioItem>.unmodifiable(_playlistItems);

  // Current playlist item.
  AudioItem? get current {
    final index = player.currentIndex;

    if (_playlistItems.isEmpty) {
      return null;
    }

    if (index == null) {
      return _playlistItems.length == 1
          ? _playlistItems.first
          : null;
    }

    if (index < 0 || index >= _playlistItems.length) {
      return null;
    }

    return _playlistItems[index];
  }

  // ==========================================================
  // INITIALIZATION
  // ==========================================================

  Future<void> init({
    bool backgroundReady = false,
  }) {
    // Do not initialize twice.
    if (_initialized) {
      if (backgroundReady && !_backgroundReady) {
        _backgroundReady = true;
        notifyListeners();
      }

      return Future<void>.value();
    }

    // Reuse an initialization already in progress.
    if (_initializationFuture != null) {
      return _initializationFuture!.then((_) {
        if (backgroundReady && !_backgroundReady) {
          _backgroundReady = true;
          notifyListeners();
        }
      });
    }

    _initializationFuture = _initialize(
      backgroundReady: backgroundReady,
    );

    return _initializationFuture!;
  }

  Future<void> _initialize({
    required bool backgroundReady,
  }) async {
    try {
      // Configure Android/iOS audio session.
      try {
        final session = await AudioSession.instance;

        await session.configure(
          const AudioSessionConfiguration.music(),
        );
      } catch (e) {
        debugPrint('Graceway audio session error: $e');
      }

      // Listen for playback state changes.
      _subscriptions.add(
        player.playerStateStream.listen(
          (_) => _notifySafely(),
          onError: (Object error) {
            debugPrint('Player state stream error: $error');
          },
        ),
      );

      // Listen for playlist index changes.
      _subscriptions.add(
        player.currentIndexStream.listen(
          (_) => _notifySafely(),
          onError: (Object error) {
            debugPrint('Current index stream error: $error');
          },
        ),
      );

      // Listen for playback position changes.
      _subscriptions.add(
        player.positionStream.listen(
          (_) => _notifySafely(),
          onError: (Object error) {
            debugPrint('Position stream error: $error');
          },
        ),
      );

      // Listen for duration changes.
      _subscriptions.add(
        player.durationStream.listen(
          (_) => _notifySafely(),
          onError: (Object error) {
            debugPrint('Duration stream error: $error');
          },
        ),
      );

      // Listen for sequence changes.
      _subscriptions.add(
        player.sequenceStateStream.listen(
          (_) => _notifySafely(),
          onError: (Object error) {
            debugPrint('Sequence stream error: $error');
          },
        ),
      );

      _backgroundReady = backgroundReady;
      _initialized = true;

      debugPrint('Graceway Audio Player initialized.');

      notifyListeners();
    } catch (e) {
      _initialized = false;
      _backgroundReady = false;

      // Clean up any subscriptions created before failure.
      await _cancelSubscriptions();

      debugPrint('Graceway audio initialization failed: $e');

      rethrow;
    } finally {
      _initializationFuture = null;
    }
  }

  // Safely notify listeners.
  void _notifySafely() {
    notifyListeners();
  }

  // ==========================================================
  // BACKGROUND AUDIO STATUS
  // ==========================================================

  // Call this only after JustAudioBackground.init()
  // has successfully completed in main.dart.
  Future<void> markBackgroundReady() async {
    await init();

    if (_backgroundReady) return;

    _backgroundReady = true;

    notifyListeners();
  }

  // ==========================================================
  // BACKGROUND NOTIFICATION METADATA
  // ==========================================================

  MediaItem _tag({
    required String id,
    required String title,
    String artist = 'Graceway Worship',
    String album = 'Graceway Media',
    String? artworkUrl,
  }) {
    return MediaItem(
      id: id,
      title: title,
      artist: artist,
      album: album,
      artUri: artworkUrl == null || artworkUrl.trim().isEmpty
          ? null
          : Uri.tryParse(artworkUrl),
    );
  }

  // ==========================================================
  // URL VALIDATION
  // ==========================================================

  Uri _validateNetworkUrl(String url) {
    final uri = Uri.tryParse(url);

    if (uri == null ||
        (uri.scheme != 'https' && uri.scheme != 'http') ||
        uri.host.isEmpty) {
      throw FormatException(
        'Invalid audio URL: $url',
      );
    }

    return uri;
  }

  // ==========================================================
  // PLAYLIST
  // ==========================================================

  Future<void> playList(
    List<AudioItem> items, {
    int startIndex = 0,
  }) async {
    if (items.isEmpty) {
      throw ArgumentError(
        'The audio playlist is empty.',
      );
    }

    await init();

    _lastError = null;

    final safeIndex =
        startIndex.clamp(0, items.length - 1).toInt();

    try {
      // Validate and prepare all playlist sources.
      final sources = items.map((item) {
        final uri = _validateNetworkUrl(item.audioUrl);

        return AudioSource.uri(
          uri,
          tag: _tag(
            id: item.id,
            title: item.title,
            artist: item.artist,
            album: item.album,
            artworkUrl: item.artworkUrl,
          ),
        );
      }).toList();

      final playlist = ConcatenatingAudioSource(
        children: sources,
      );

      // Set playlist before updating local metadata.
      await player.setAudioSource(
        playlist,
        initialIndex: safeIndex,
        initialPosition: Duration.zero,
      );

      _playlistItems = List<AudioItem>.unmodifiable(
        items,
      );

      await player.play();

      notifyListeners();
    } catch (e) {
      _lastError = e.toString();

      debugPrint('Graceway playlist error: $e');

      notifyListeners();

      rethrow;
    }
  }

  // ==========================================================
  // PLAY LOCAL ASSET
  // ==========================================================

  Future<void> playAsset(
    String assetPath, {
    required String id,
    required String title,
    String album = 'Graceway Radio',
  }) async {
    await init();

    try {
      _lastError = null;

      final source = AudioSource.asset(
        assetPath,
        tag: _tag(
          id: id,
          title: title,
          album: album,
        ),
      );

      await player.setAudioSource(source);

      _playlistItems = [
        AudioItem(
          id: id,
          title: title,
          artist: 'Graceway Worship',
          audioUrl: assetPath,
          album: album,
        ),
      ];

      await player.play();

      notifyListeners();
    } catch (e) {
      _lastError = e.toString();

      debugPrint('Graceway asset playback error: $e');

      notifyListeners();

      rethrow;
    }
  }

  // ==========================================================
  // PLAY URL
  // ==========================================================

  Future<void> playUrl(
    String url, {
    required String id,
    required String title,
    String album = 'Graceway Radio',
  }) async {
    await init();

    try {
      _lastError = null;

      final uri = _validateNetworkUrl(url);

      final source = AudioSource.uri(
        uri,
        tag: _tag(
          id: id,
          title: title,
          album: album,
        ),
      );

      await player.setAudioSource(source);

      _playlistItems = [
        AudioItem(
          id: id,
          title: title,
          artist: 'Graceway Worship',
          audioUrl: url,
          album: album,
        ),
      ];

      await player.play();

      notifyListeners();
    } catch (e) {
      _lastError = e.toString();

      debugPrint('Graceway URL playback error: $e');

      notifyListeners();

      rethrow;
    }
  }

  // ==========================================================
  // PREVIOUS TRACK
  // ==========================================================

  Future<void> previous() async {
    if (player.audioSource == null) return;

    try {
      final index = player.currentIndex ?? 0;

      if (index > 0) {
        await player.seekToPrevious();
      } else {
        await player.seek(Duration.zero);
      }

      notifyListeners();
    } catch (e) {
      _lastError = e.toString();

      debugPrint('Previous track error: $e');

      notifyListeners();

      rethrow;
    }
  }

  // ==========================================================
  // NEXT TRACK
  // ==========================================================

  Future<void> next() async {
    if (player.audioSource == null) return;

    try {
      final index = player.currentIndex ?? 0;

      if (index < _playlistItems.length - 1) {
        await player.seekToNext();
      } else {
        // Stop at the end of the playlist.
        await player.seek(Duration.zero);
        await player.pause();
      }

      notifyListeners();
    } catch (e) {
      _lastError = e.toString();

      debugPrint('Next track error: $e');

      notifyListeners();

      rethrow;
    }
  }

  // ==========================================================
  // PLAY / PAUSE
  // ==========================================================

  Future<void> togglePlayPause() async {
    if (player.playing) {
      await player.pause();
    } else if (player.audioSource != null) {
      await player.play();
    }

    notifyListeners();
  }

  Future<void> play() async {
    if (player.audioSource == null) return;

    await player.play();

    notifyListeners();
  }

  Future<void> pause() async {
    await player.pause();

    notifyListeners();
  }

  // ==========================================================
  // STOP
  // ==========================================================

  Future<void> stop() async {
    if (player.audioSource == null) return;

    await player.stop();

    notifyListeners();
  }

  // ==========================================================
  // SEEK
  // ==========================================================

  Future<void> seek(Duration position) async {
    if (player.audioSource == null) return;

    await player.seek(position);

    notifyListeners();
  }

  // ==========================================================
  // CURRENT BACKGROUND MEDIA ITEM
  // ==========================================================

  MediaItem? get currentMediaItem {
    final item = current;

    if (item == null) return null;

    return _tag(
      id: item.id,
      title: item.title,
      artist: item.artist,
      album: item.album,
      artworkUrl: item.artworkUrl,
    );
  }

  // ==========================================================
  // PLAYBACK STATE
  // ==========================================================

  PlayerState get playerState => player.playerState;

  ProcessingState get processingState =>
      player.processingState;

  bool get isBuffering =>
      player.processingState == ProcessingState.loading ||
      player.processingState == ProcessingState.buffering;

  bool get isCompleted =>
      player.processingState == ProcessingState.completed;

  // ==========================================================
  // CLEANUP
  // ==========================================================

  Future<void> _cancelSubscriptions() async {
    for (final subscription in _subscriptions) {
      await subscription.cancel();
    }

    _subscriptions.clear();
  }

  // The service is a singleton for the lifetime of the app.
  // Do not call dispose() during normal page navigation.
}

// ============================================================
// GLOBAL SHARED INSTANCE
// ============================================================

final audioPlayerService = AudioPlayerService.instance;
