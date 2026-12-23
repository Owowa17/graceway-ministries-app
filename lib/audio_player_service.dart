import 'dart:async';

import 'package:audio_session/audio_session.dart';
import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';
import 'package:just_audio_background/just_audio_background.dart';

class AudioPlayerService extends ChangeNotifier {
  AudioPlayerService._();

  static final AudioPlayerService instance = AudioPlayerService._();

  final AudioPlayer player = AudioPlayer();

  bool _initialized = false;
  bool _backgroundReady = false;
  String? _lastError;

  bool get backgroundReady => _backgroundReady;
  String? get lastError => _lastError;

  Future<void> init({bool backgroundReady = false}) async {
    if (_initialized) return;
    _initialized = true;
    _backgroundReady = backgroundReady;

    try {
      final session = await AudioSession.instance;
      await session.configure(const AudioSessionConfiguration.music());
    } catch (e) {
      debugPrint('AudioSession configure failed: $e');
    }

    player.playerStateStream.listen((_) => notifyListeners());
    player.currentIndexStream.listen((_) => notifyListeners());
    player.positionStream.listen((_) => notifyListeners());
    player.durationStream.listen((_) => notifyListeners());
    player.sequenceStateStream.listen((_) => notifyListeners());
  }

  MediaItem _tag({
    required String id,
    required String title,
    String album = 'Graceway Radio',
  }) {
    return MediaItem(
      id: id,
      album: album,
      title: title,
    );
  }

  Future<void> playAsset(
    String assetPath, {
    required String id,
    required String title,
    String album = 'Graceway Radio',
  }) async {
    await init();

    try {
      _lastError = null;

      final source = _backgroundReady
          ? AudioSource.asset(
              assetPath,
              tag: _tag(id: id, title: title, album: album),
            )
          : AudioSource.asset(assetPath);

      await player.setAudioSource(source);
      await player.play();
      notifyListeners();
    } catch (e) {
      _lastError = e.toString();
      debugPrint('playAsset error: $e');
      notifyListeners();
      rethrow;
    }
  }

  Future<void> playUrl(
    String url, {
    required String id,
    required String title,
    String album = 'Graceway Radio',
  }) async {
    await init();

    try {
      _lastError = null;
      final uri = Uri.parse(url);
      if (!uri.hasScheme) {
        throw Exception('Invalid media URL');
      }

      final source = _backgroundReady
          ? AudioSource.uri(
              uri,
              tag: _tag(id: id, title: title, album: album),
            )
          : AudioSource.uri(uri);

      await player.setAudioSource(source);
      await player.play();
      notifyListeners();
    } catch (e) {
      _lastError = e.toString();
      debugPrint('playUrl error: $e');
      notifyListeners();
      rethrow;
    }
  }

  Future<void> togglePlayPause() async {
    if (player.playing) {
      await player.pause();
    } else {
      await player.play();
    }
    notifyListeners();
  }

  Future<void> stop() async {
    await player.stop();
    await player.seek(Duration.zero);
    notifyListeners();
  }

  Future<void> seek(Duration position) async {
    await player.seek(position);
    notifyListeners();
  }

  MediaItem? get currentMediaItem {
    final seq = player.sequenceState;
    if (seq == null) return null;
    final current = seq.currentSource;
    final tag = current?.tag;
    return tag is MediaItem ? tag : null;
  }

  bool get isPlaying => player.playing;
}

final audioPlayerService = AudioPlayerService.instance;
