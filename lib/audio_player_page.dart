import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';

import 'audio_player_service.dart';
import 'helpers.dart';

class AudioPlayerPage extends StatefulWidget {
  final AudioItem item;

  const AudioPlayerPage({super.key, required this.item});

  @override
  State<AudioPlayerPage> createState() => _AudioPlayerPageState();
}

class _AudioPlayerPageState extends State<AudioPlayerPage> {
  late final AudioPlayer _player;

  @override
  void initState() {
    super.initState();
    _player = AudioPlayerService.instance.player;
  }

  String _fmt(Duration d) {
    final h = d.inHours;
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return h > 0 ? '$h:$m:$s' : '$m:$s';
  }

  Future<void> _skip(Duration delta) async {
    final pos = _player.position + delta;
    final dur = _player.duration ?? Duration.zero;

    Duration target;
    if (pos < Duration.zero) {
      target = Duration.zero;
    } else if (dur > Duration.zero && pos > dur) {
      target = dur;
    } else {
      target = pos;
    }

    await _player.seek(target);
  }

  Widget _artwork() {
    final url = widget.item.artworkUrl;
    final hasArt = url != null && url.trim().isNotEmpty;

    return ClipRRect(
      borderRadius: BorderRadius.circular(22),
      child: hasArt
          ? Image.network(
              url,
              height: 240,
              width: 240,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => _artworkPlaceholder(),
            )
          : _artworkPlaceholder(),
    );
  }

  Widget _artworkPlaceholder() {
    return Container(
      height: 240,
      width: 240,
      decoration: BoxDecoration(
        color: kBlue,
        borderRadius: BorderRadius.circular(22),
      ),
      child: const Icon(Icons.music_note, size: 90, color: kGold),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kBg,
      appBar: AppBar(
        title: Text(
          widget.item.title,
          overflow: TextOverflow.ellipsis,
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            children: [
              const SizedBox(height: 8),
              _artwork(),
              const SizedBox(height: 20),
              Text(
                widget.item.title,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: kBlue,
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                widget.item.artist,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.black54),
              ),

              const SizedBox(height: 20),

              // ---------- SEEK BAR ----------
              StreamBuilder<Duration>(
                stream: _player.positionStream,
                builder: (context, snap) {
                  final pos = snap.data ?? Duration.zero;
                  final dur = _player.duration ?? Duration.zero;
                  final maxMs = dur.inMilliseconds.toDouble();
                  final posMs = pos.inMilliseconds.toDouble();

                  // FIX: clamp returns num, cast back to double.
                  final double safeValue = maxMs > 0
                      ? posMs.clamp(0.0, maxMs).toDouble()
                      : 0.0;
                  final double safeMax = maxMs > 0 ? maxMs : 1.0;

                  return Column(
                    children: [
                      Slider(
                        value: safeValue,
                        max: safeMax,
                        activeColor: kBlue,
                        inactiveColor: kBlue.withValues(alpha: 0.2),
                        onChanged: maxMs > 0
                            ? (v) => _player
                                .seek(Duration(milliseconds: v.toInt()))
                            : null,
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(_fmt(pos),
                                style: const TextStyle(fontSize: 12)),
                            Text(_fmt(dur),
                                style: const TextStyle(fontSize: 12)),
                          ],
                        ),
                      ),
                    ],
                  );
                },
              ),

              const SizedBox(height: 10),

              // ---------- TRANSPORT CONTROLS ----------
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  IconButton(
                    tooltip: 'Previous',
                    icon: const Icon(Icons.skip_previous_rounded),
                    onPressed: () => AudioPlayerService.instance.previous(),
                  ),
                  IconButton(
                    tooltip: 'Back 10s',
                    icon: const Icon(Icons.replay_10),
                    onPressed: () => _skip(const Duration(seconds: -10)),
                  ),
                  StreamBuilder<PlayerState>(
                    stream: _player.playerStateStream,
                    builder: (context, snap) {
                      final playing = snap.data?.playing ?? false;
                      final processing = snap.data?.processingState;

                      final isBuffering =
                          processing == ProcessingState.loading ||
                              processing == ProcessingState.buffering;

                      return CircleAvatar(
                        radius: 34,
                        backgroundColor: kBlue,
                        child: IconButton(
                          iconSize: 36,
                          color: Colors.white,
                          icon: isBuffering
                              ? const SizedBox(
                                  width: 26,
                                  height: 26,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2.5,
                                    color: Colors.white,
                                  ),
                                )
                              : Icon(
                                  playing
                                      ? Icons.pause_rounded
                                      : Icons.play_arrow_rounded,
                                ),
                          onPressed: isBuffering
                              ? null
                              : () => playing
                                  ? _player.pause()
                                  : _player.play(),
                        ),
                      );
                    },
                  ),
                  IconButton(
                    tooltip: 'Forward 30s',
                    icon: const Icon(Icons.forward_30),
                    onPressed: () => _skip(const Duration(seconds: 30)),
                  ),
                  IconButton(
                    tooltip: 'Next',
                    icon: const Icon(Icons.skip_next_rounded),
                    onPressed: () => AudioPlayerService.instance.next(),
                  ),
                ],
              ),

              const SizedBox(height: 16),

              // ---------- SPEED ----------
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Text(
                    'Speed: ',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  DropdownButton<double>(
                    value: _player.speed,
                    items: const [0.75, 1.0, 1.25, 1.5, 2.0]
                        .map(
                          (s) => DropdownMenuItem<double>(
                            value: s,
                            child: Text('${s}x'),
                          ),
                        )
                        .toList(),
                    onChanged: (v) async {
                      if (v == null) return;
                      await _player.setSpeed(v);
                      if (mounted) setState(() {});
                    },
                  ),
                ],
              ),

              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }
}
