import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'helpers.dart';
import 'audio_player_service.dart';

class MiniPlayer extends StatelessWidget {
  const MiniPlayer({super.key});

  @override
  Widget build(BuildContext context) {
    final svc = AudioPlayerService.instance;
    final player = svc.player;

    return StreamBuilder<PlayerState>(
      stream: player.playerStateStream,
      builder: (context, snapshot) {
        final state = snapshot.data;
        final processing = state?.processingState;
        if (processing == ProcessingState.idle || svc.current == null) {
          return const SizedBox.shrink();
        }

        final playing = state?.playing ?? false;
        final item = svc.current!;

        return Material(
          elevation: 10,
          color: kBlue,
          child: InkWell(
            onTap: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => AudioPlayerPage(item: item),
                ),
              );
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: item.artworkUrl != null
                        ? Image.network(
                            item.artworkUrl!,
                            width: 42,
                            height: 42,
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) =>
                                const Icon(Icons.music_note, color: kGold, size: 36),
                          )
                        : const Icon(Icons.music_note, color: kGold, size: 36),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          item.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                          ),
                        ),
                        Text(
                          item.artist,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ),
                  StreamBuilder<Duration>(
                    stream: player.positionStream,
                    builder: (context, posSnap) {
                      final pos = posSnap.data ?? Duration.zero;
                      final dur = player.duration ?? Duration.zero;
                      final value = dur.inMilliseconds > 0
                          ? (pos.inMilliseconds / dur.inMilliseconds).clamp(0.0, 1.0)
                          : 0.0;
                      return SizedBox(
                        width: 34,
                        height: 34,
                        child: CircularProgressIndicator(
                          value: value,
                          strokeWidth: 2.5,
                          color: kGold,
                          backgroundColor: Colors.white24,
                        ),
                      );
                    },
                  ),
                  IconButton(
                    icon: Icon(
                      playing ? Icons.pause : Icons.play_arrow,
                      color: Colors.white,
                    ),
                    onPressed: () => playing ? player.pause() : player.play(),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, color: Colors.white70, size: 20),
                    onPressed: () async {
                      await player.stop();
                    },
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
