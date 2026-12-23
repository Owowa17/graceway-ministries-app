
import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:just_audio_background/just_audio_background.dart';

import 'audio_player_service.dart';

class MiniPlayer extends StatelessWidget {
  const MiniPlayer({super.key});

  @override
  Widget build(BuildContext context) {
    final service = audioPlayerService;

    return AnimatedBuilder(
      animation: service,
      builder: (context, _) {
        final player = service.player;
        final item = service.currentMediaItem;
        final hasSource = player.audioSource != null;

        if (!hasSource) return const SizedBox.shrink();

        final title = item?.title ?? 'Graceway Radio';
        final subtitle = item?.album ?? '';

        return Material(
          color: const Color(0xFF14307A),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                LinearProgressIndicator(
                  value: player.duration != null &&
                          player.duration!.inMilliseconds > 0
                      ? (player.position.inMilliseconds /
                              player.duration!.inMilliseconds)
                          .clamp(0.0, 1.0)
                      : 0,
                  minHeight: 2,
                  color: const Color(0xFFC9A24B),
                  backgroundColor: Colors.white24,
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.music_note,
                        color: Color(0xFFC9A24B),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: 13,
                              ),
                            ),
                            if (subtitle.isNotEmpty)
                              Text(
                                subtitle,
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
                      if (player.processingState ==
                              ProcessingState.loading ||
                          player.processingState ==
                              ProcessingState.buffering)
                        const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Color(0xFFC9A24B),
                          ),
                        )
                      else
                        IconButton(
                          icon: Icon(
                            player.playing
                                ? Icons.pause_circle_filled
                                : Icons.play_circle_fill,
                            color: const Color(0xFFC9A24B),
                            size: 34,
                          ),
                          onPressed: service.togglePlayPause,
                        ),
                      IconButton(
                        icon: const Icon(
                          Icons.stop,
                          color: Colors.white,
                        ),
                        onPressed: service.stop,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
