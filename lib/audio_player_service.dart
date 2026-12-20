import 'package:just_audio/just_audio.dart';
import 'package:just_audio_background/just_audio_background.dart';

class AudioItem {
  final String id;
  final String title;
  final String artist;
  final String audioUrl;
  final String? artworkUrl;
  final String? album;

  const AudioItem({
    required this.id,
    required this.title,
    required this.artist,
    required this.audioUrl,
    this.artworkUrl,
    this.album,
  });

  MediaItem toMediaItem() => MediaItem(
        id: id,
        album: album ?? 'Graceway Media',
        title: title,
        artist: artist,
        artUri: artworkUrl != null ? Uri.tryParse(artworkUrl!) : null,
      );

  AudioSource toAudioSource() => AudioSource.uri(
        Uri.parse(audioUrl),
        tag: toMediaItem(),
      );
}

class AudioPlayerService {
  AudioPlayerService._();
  static final AudioPlayerService instance = AudioPlayerService._();

  final AudioPlayer player = AudioPlayer();
  List<AudioItem> queue = [];
  int currentIndex = 0;

  AudioItem? get current =>
      (currentIndex >= 0 && currentIndex < queue.length)
          ? queue[currentIndex]
          : null;

  Future<void> playList(List<AudioItem> items, {int startIndex = 0}) async {
    if (items.isEmpty) return;
    queue = List<AudioItem>.from(items);
    currentIndex = startIndex.clamp(0, queue.length - 1);

    final sources = queue.map((e) => e.toAudioSource()).toList();
    final playlist = ConcatenatingAudioSource(children: sources);

    await player.setAudioSource(playlist, initialIndex: currentIndex);
    await player.play();
  }

  Future<void> playSingle(AudioItem item) async {
    await playList([item], startIndex: 0);
  }

  Future<void> next() async {
    if (player.hasNext) {
      await player.seekToNext();
      await player.play();
    }
  }

  Future<void> previous() async {
    if (player.hasPrevious) {
      await player.seekToPrevious();
      await player.play();
    }
  }
}
