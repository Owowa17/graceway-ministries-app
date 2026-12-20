import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'helpers.dart';
import 'audio_player_service.dart';

class AudioPlayerPage extends StatelessWidget {
  final AudioItem item;
  const AudioPlayerPage({super.key, required this.item});

  String _fmt(Duration d) {
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final svc = AudioPlayerService.instance;
    final player = svc.player;

    return Scaffold(
      backgroundColor: kBg,
      appBar: AppBar(title: Text(item.title, overflow: TextOverflow.ellipsis)),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(22),
              child: item.artworkUrl != null
                  ? Image.network(
                      item.artworkUrl!,
                      height: 240,
                      width: 240,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => Container(
                        height: 240,
                        width: 240,
                        color: kBlue,
                        child: const Icon(Icons.music_note, size: 90, color: kGold),
                      ),
                    )
                  : Container(
                      height: 240,
                      width: 240,
                      decoration: BoxDecoration(
                        color: kBlue,
                        borderRadius: BorderRadius.circular(22),
                      ),
                      child: const Icon(Icons.music_note, size: 90, color: kGold),
                    ),
            ),
            const SizedBox(height: 20),
            Text(
              item.title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: kBlue,
                fontSize: 20,
                fontWeight: FontWeight.bold,
              ),
            ),
            Text(item.artist, style: const TextStyle(color: Colors.black54)),
            const SizedBox(height: 16),
            StreamBuilder<Duration>(
              stream: player.positionStream,
              builder: (context, snap) {
                final pos = snap.data ?? Duration.zero;
                final dur = player.duration ?? Duration.zero;
                final max = dur.inMilliseconds.toDouble();
                final cur = pos.inMilliseconds.toDouble().clamp(0, max);
                return Column(
                  children: [
                    Slider(
                      value: max > 0 ? cur : 0,
                      max: max > 0 ? max : 1,
                      activeColor: kBlue,
                      onChanged: (v) => player.seek(Duration(milliseconds: v.toInt())),
                    ),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(_fmt(pos), style: const TextStyle(fontSize: 12)),
                        Text(_fmt(dur), style: const TextStyle(fontSize: 12)),
                      ],
                    ),
                  ],
                );
              },
            ),
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                IconButton(
                  icon: const Icon(Icons.replay_10),
                  onPressed: () async {
                    final p = player.position - const Duration(seconds: 10);
                    await player.seek(p < Duration.zero ? Duration.zero : p);
                  },
                ),
                StreamBuilder<PlayerState>(
                  stream: player.playerStateStream,
                  builder: (context, snap) {
                    final playing = snap.data?.playing ?? false;
                    return CircleAvatar(
                      radius: 34,
                      backgroundColor: kBlue,
                      child: IconButton(
                        iconSize: 36,
                        color: Colors.white,
                        icon: Icon(playing ? Icons.pause : Icons.play_arrow),
                        onPressed: () => playing ? player.pause() : player.play(),
                      ),
                    );
                  },
                ),
                IconButton(
                  icon: const Icon(Icons.forward_30),
                  onPressed: () async {
                    final p = player.position + const Duration(seconds: 30);
                    await player.seek(p);
                  },
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Text('Speed: ', style: TextStyle(fontWeight: FontWeight.w600)),
                DropdownButton<double>(
                  value: player.speed,
                  items: const [0.75, 1.0, 1.25, 1.5, 2.0]
                      .map((s) => DropdownMenuItem(value: s, child: Text('${s}x')))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) player.setSpeed(v);
                  },
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
