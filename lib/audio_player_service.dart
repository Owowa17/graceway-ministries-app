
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

  final AudioPlayer player = AudioPlayer();

  bool _initialized = false;
  bool _backgroundReady = false;

  String? _lastError;

  List<AudioItem> _playlistItems = [];

  bool get backgroundReady => _backgroundReady;

  String? get lastError => _lastError;

  // Current playlist item.
  AudioItem? get current {
    final index = player.currentIndex;

    if (index == null ||
        index < 0 ||
        index >= _playlistItems.length) {
      return _playlistItems.length == 1
          ? _playlistItems.first
          : null;
    }

    return _playlistItems[index];
  }

  // Initialize audio session.
  Future<void> init({
    bool backgroundReady = false,
  }) async {
    if (_initialized) {
      if (backgroundReady) {
        _backgroundReady = true;
      }
      return;
    }

    _initialized = true;
    _backgroundReady = backgroundReady;

    try {
      final session = await AudioSession.instance;

      await session.configure(
        const AudioSessionConfiguration.music(),
      );
    } catch (e) {
      debugPrint('Audio session error: $e');
    }

    player.playerStateStream.listen(
      (_) => notifyListeners(),
    );

    player.currentIndexStream.listen(
      (_) => notifyListeners(),
    );

    player.positionStream.listen(
      (_) => notifyListeners(),
    );

    player.durationStream.listen(
      (_) => notifyListeners(),
    );

    player.sequenceStateStream.listen(
      (_) => notifyListeners(),
    );
  }

  // Background notification metadata.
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
      artUri: artworkUrl == null
          ? null
          : Uri.tryParse(artworkUrl),
    );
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

    _playlistItems = List<AudioItem>.unmodifiable(
      items,
    );

    final safeIndex =
        startIndex.clamp(0, items.length - 1).toInt();

    try {
      final sources = items.map((item) {
        final uri = Uri.tryParse(item.audioUrl);

        if (uri == null ||
            (uri.scheme != 'https' &&
                uri.scheme != 'http') ||
            uri.host.isEmpty) {
          throw FormatException(
            'Invalid audio URL: ${item.audioUrl}',
          );
        }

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

      await player.setAudioSource(
        playlist,
        initialIndex: safeIndex,
        initialPosition: Duration.zero,
      );

      await player.play();

      notifyListeners();
    } catch (e) {
      _lastError = e.toString();

      debugPrint('Playlist error: $e');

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

      _playlistItems = [
        AudioItem(
          id: id,
          title: title,
          artist: 'Graceway Worship',
          audioUrl: assetPath,
          album: album,
        ),
      ];

      await player.setAudioSource(
        AudioSource.asset(
          assetPath,
          tag: _tag(
            id: id,
            title: title,
            album: album,
          ),
        ),
      );

      await player.play();

      notifyListeners();
    } catch (e) {
      _lastError = e.toString();

      debugPrint('Asset playback error: $e');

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

      final uri = Uri.tryParse(url);

      if (uri == null ||
          (uri.scheme != 'https' &&
              uri.scheme != 'http') ||
          uri.host.isEmpty) {
        throw FormatException('Invalid media URL');
      }

      _playlistItems = [
        AudioItem(
          id: id,
          title: title,
          artist: 'Graceway Worship',
          audioUrl: url,
          album: album,
        ),
      ];

      await player.setAudioSource(
        AudioSource.uri(
          uri,
          tag: _tag(
            id: id,
            title: title,
            album: album,
          ),
        ),
      );

      await player.play();

      notifyListeners();
    } catch (e) {
      _lastError = e.toString();

      debugPrint('URL playback error: $e');

      notifyListeners();

      rethrow;
    }
  }

  // ==========================================================
  // PREVIOUS TRACK
  // ==========================================================

  Future<void> previous() async {
    if (player.audioSource == null) return;

    final index = player.currentIndex ?? 0;

    if (index > 0) {
      await player.seekToPrevious();
    } else {
      await player.seek(Duration.zero);
    }
  }

  // ==========================================================
  // NEXT TRACK
  // ==========================================================

  Future<void> next() async {
    if (player.audioSource == null) return;

    final index = player.currentIndex ?? 0;

    if (index < _playlistItems.length - 1) {
      await player.seekToNext();
    } else {
      await player.seek(Duration.zero);
      await player.pause();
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

  bool get isPlaying => player.playing;
}

// Global shared instance.
final audioPlayerService =
    AudioPlayerService.instance;
