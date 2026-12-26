import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:just_audio_background/just_audio_background.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'audio_player_service.dart';
import 'helpers.dart';

// Episodes live in Cloudflare R2, named by date: graceplay/2026-12-26.mp3
const String _base =
    'https://pub-6be9867e6e68411d958a61977aa15f40.r2.dev/graceplay';

const String _autoplayKey = 'grace_play_autoplay';

class GracePlayPage extends StatefulWidget {
  const GracePlayPage({super.key});

  @override
  State<GracePlayPage> createState() => _GracePlayPageState();
}

class _GracePlayPageState extends State<GracePlayPage> {
  bool _autoplay = true;
  String? _error;

  AudioPlayer get _player => audioPlayerService.player;

  // Today and the six days before it.
  late final List<DateTime> _days = List.generate(7, (i) {
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day - i);
  });

  String _key(DateTime d) => '${d.year}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  String _id(DateTime d) => 'graceplay-${_key(d)}';

  String? get _loadedId {
    final tag = _player.sequenceState?.currentSource?.tag;
    return tag is MediaItem ? tag.id : null;
  }

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;

    setState(() => _autoplay = prefs.getBool(_autoplayKey) ?? true);

    final today = _days.first;
    final alreadyOn = _loadedId == _id(today) && _player.playing;

    if (_autoplay && !alreadyOn) await _play(today);
  }

  Future<void> _setAutoplay(bool value) async {
    setState(() => _autoplay = value);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_autoplayKey, value);
  }

  Future<void> _play(DateTime day) async {
    setState(() => _error = null);

    try {
      if (_loadedId == _id(day)) {
        if (_player.processingState == ProcessingState.completed) {
          await _player.seek(Duration.zero);
          await _player.play();
        } else if (_player.playing) {
          await _player.pause();
        } else {
          await _player.play();
        }
        return;
      }

      await audioPlayerService.playList([
        AudioItem(
          id: _id(day),
          title: 'Grace Play: ${_key(day)}',
          artist: 'Graceway Ministries',
          audioUrl: '$_base/${_key(day)}.mp3',
          album: 'Grace Play',
        ),
      ]);
    } catch (e) {
      debugPrint('Grace Play error: $e');

      if (mounted) {
        setState(() {
          _error = 'Could not play ${_key(day)}. It may not be uploaded '
              'yet, or your internet is off.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kBg,
      appBar: AppBar(title: const Text('Grace Play')),
      body: StreamBuilder<PlayerState>(
        stream: _player.playerStateStream,
        builder: (context, _) {
          final loadedId = _loadedId;
          final active = _player.playing &&
              _player.processingState != ProcessingState.completed;

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              SwitchListTile(
                title: const Text('Autoplay today’s devotional'),
                value: _autoplay,
                onChanged: _setAutoplay,
              ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(
                    _error!,
                    style: const TextStyle(color: Colors.red),
                  ),
                ),
              for (final day in _days)
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.headphones, color: kBlue),
                    title: Text(
                      day == _days.first ? 'Today' : _key(day),
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    subtitle: const Text('Daily Grace'),
                    trailing: Icon(
                      active && loadedId == _id(day)
                          ? Icons.pause_circle_filled
                          : Icons.play_circle_fill,
                      color: kGold,
                      size: 36,
                    ),
                    onTap: () => _play(day),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}
