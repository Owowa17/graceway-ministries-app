
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';

import 'helpers.dart';

// ============================================================
// GRACEWAY RADIO CONFIGURATION
// ============================================================

class GracewayRadioConfig {
  static const String streamUrl =
      'https://stream.zeno.fm/0r0xa792kwzuv';

  static const String stationName = 'Graceway Radio';

  static const String tagline =
      'Worship, prayer and the Word of God.';
}

// ============================================================
// GRACEWAY RADIO PAGE
// ============================================================

class LivePage extends StatefulWidget {
  const LivePage({super.key});

  @override
  State<LivePage> createState() => _LivePageState();
}

class _LivePageState extends State<LivePage> {
  late final AudioPlayer _player;

  bool _loading = true;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();

    _player = AudioPlayer();
    _prepareRadio();
  }

  Future<void> _prepareRadio() async {
    try {
      await _player.setUrl(GracewayRadioConfig.streamUrl);

      if (!mounted) return;

      setState(() {
        _loading = false;
        _errorMessage = null;
      });
    } catch (_) {
      if (!mounted) return;

      setState(() {
        _loading = false;
        _errorMessage =
            'Unable to connect to Graceway Radio. Please try again.';
      });
    }
  }

  Future<void> _togglePlayback() async {
    try {
      if (_player.playing) {
        await _player.pause();
      } else {
        await _player.play();
      }
    } catch (_) {
      if (!mounted) return;

      setState(() {
        _errorMessage = 'Playback failed. Please reconnect.';
      });
    }
  }

  Future<void> _reconnect() async {
    if (!mounted) return;

    setState(() {
      _loading = true;
      _errorMessage = null;
    });

    try {
      await _player.stop();
      await _player.setUrl(GracewayRadioConfig.streamUrl);

      if (!mounted) return;

      setState(() {
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;

      setState(() {
        _loading = false;
        _errorMessage =
            'Connection failed. Please check your internet connection.';
      });
    }
  }

  @override
  void dispose() {
    unawaited(_player.dispose());
    super.dispose();
  }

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

            // RADIO PLAYER CARD

            Container(
              padding: const EdgeInsets.all(28),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [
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
                    color: kBlue.withOpacity(0.20),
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
                      color: Colors.white.withOpacity(0.12),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: kGold,
                        width: 2,
                      ),
                    ),
                    child: const Icon(
                      Icons.radio,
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

                  const Text(
                    'A place of grace and healing',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 21,
                      fontWeight: FontWeight.bold,
                    ),
                  ),

                  const SizedBox(height: 8),

                  const Text(
                    GracewayRadioConfig.tagline,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Colors.white70,
                      height: 1.5,
                    ),
                  ),

                  const SizedBox(height: 24),

                  StreamBuilder<PlayerState>(
                    stream: _player.playerStateStream,
                    builder: (context, snapshot) {
                      final playerState = snapshot.data;

                      final playing =
                          playerState?.playing ?? false;

                      final processingState =
                          playerState?.processingState;

                      final buffering =
                          processingState ==
                              ProcessingState.loading ||
                          processingState ==
                              ProcessingState.buffering;

                      final waiting = _loading || buffering;

                      String status;

                      if (waiting) {
                        status = 'CONNECTING...';
                      } else if (playing) {
                        status = 'NOW PLAYING';
                      } else {
                        status = 'READY TO LISTEN';
                      }

                      return Column(
                        children: [
                          Text(
                            status,
                            style: const TextStyle(
                              color: kGold,
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 1.5,
                            ),
                          ),

                          const SizedBox(height: 16),

                          SizedBox(
                            width: 82,
                            height: 82,
                            child: ElevatedButton(
                              onPressed:
                                  waiting ? null : _togglePlayback,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: kGold,
                                foregroundColor: kBlue,
                                disabledBackgroundColor:
                                    kGold.withOpacity(0.5),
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
                      onPressed: _loading ? null : _reconnect,
                      icon: const Icon(
                        Icons.refresh,
                        color: kGold,
                      ),
                      label: const Text(
                        'Reconnect',
                        style: TextStyle(color: kGold),
                      ),
                    ),
                  ],
                ],
              ),
            ),

            const SizedBox(height: 24),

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
              'prayer and the message of God.',
              style: TextStyle(
                height: 1.6,
                color: Colors.black87,
              ),
            ),

            const SizedBox(height: 24),

            // GRACEWAY LIVE STUDIO ENTRY

            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: kGold.withOpacity(0.45),
                ),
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
                    'Prepare your camera, connect streaming platforms '
                    'and explore the planned virtual gifting experience.',
                    style: TextStyle(
                      height: 1.5,
                      color: Colors.black87,
                    ),
                  ),

                  const SizedBox(height: 16),

                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: kBlue,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(
                          vertical: 14,
                        ),
                      ),
                      onPressed: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) =>
                                const GracewayLiveStudioPage(),
                          ),
                        );
                      },
                      icon: const Icon(Icons.video_call),
                      label: const Text('Open Live Studio'),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================
// GRACEWAY LIVE STUDIO
// ============================================================

class GracewayLiveStudioPage extends StatelessWidget {
  const GracewayLiveStudioPage({super.key});

  Widget _platformTile(
    String name,
    IconData icon,
  ) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(
          color: kGold.withOpacity(0.35),
        ),
      ),
      child: Row(
        children: [
          Icon(
            icon,
            color: kBlue,
            size: 28,
          ),

          const SizedBox(width: 14),

          Expanded(
            child: Text(
              name,
              style: const TextStyle(
                fontWeight: FontWeight.w600,
                color: kBlue,
              ),
            ),
          ),

          const Icon(
            Icons.lock_outline,
            color: Colors.black45,
            size: 19,
          ),

          const SizedBox(width: 5),

          const Text(
            'Setup pending',
            style: TextStyle(
              fontSize: 11,
              color: Colors.black54,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kBg,
      appBar: AppBar(
        title: const Text('Graceway Live Studio'),
        backgroundColor: kBlue,
        foregroundColor: Colors.white,
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          // STUDIO HEADER

          Container(
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [
                  kBlue,
                  Color(0xFF244E9D),
                ],
              ),
              borderRadius: BorderRadius.circular(22),
            ),
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.video_camera_front,
                  color: kGold,
                  size: 42,
                ),

                SizedBox(height: 14),

                Text(
                  'Broadcast your ministry',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 23,
                    fontWeight: FontWeight.bold,
                  ),
                ),

                SizedBox(height: 8),

                Text(
                  'One ministry. Multiple platforms. '
                  'A wider community.',
                  style: TextStyle(
                    color: Colors.white70,
                    height: 1.5,
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 24),

          const Text(
            'Streaming destinations',
            style: TextStyle(
              color: kBlue,
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),

          const SizedBox(height: 12),

          _platformTile(
            'Facebook Live',
            Icons.public,
          ),

          _platformTile(
            'Instagram Live',
            Icons.camera_alt,
          ),

          _platformTile(
            'TikTok Live',
            Icons.music_note,
          ),

          _platformTile(
            'YouTube Live',
            Icons.smart_display,
          ),

          const SizedBox(height: 20),

          // VIRTUAL GIFTS

          const Text(
            'Graceway Virtual Gifts',
            style: TextStyle(
              color: kBlue,
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),

          const SizedBox(height: 12),

          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: kGold.withOpacity(0.4),
              ),
            ),
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.card_giftcard,
                  color: kGold,
                  size: 38,
                ),

                SizedBox(height: 12),

                Text(
                  'Grace Gift',
                  style: TextStyle(
                    color: kBlue,
                    fontWeight: FontWeight.bold,
                    fontSize: 17,
                  ),
                ),

                SizedBox(height: 6),

                Text(
                  'The official Graceway logo gift will be '
                  'added here, with a premium golden glow '
                  'and gentle floating animation.',
                  style: TextStyle(height: 1.5),
                ),

                SizedBox(height: 12),

                Text(
                  'Virtual gifts and donation support are planned. '
                  'Secure payment processing, gift delivery and '
                  'sender recognition must be connected to a backend '
                  'before real transactions can take place.',
                  style: TextStyle(
                    color: Colors.black54,
                    fontSize: 12,
                    height: 1.5,
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 20),

          // SETUP NOTICE

          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFFFFF8E8),
              borderRadius: BorderRadius.circular(15),
              border: Border.all(
                color: kGold,
              ),
            ),
            child: const Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.info_outline,
                  color: kBlue,
                ),

                SizedBox(width: 10),

                Expanded(
                  child: Text(
                    'Live broadcasting is not connected yet. '
                    'Camera and microphone permissions, streaming '
                    'provider setup, platform authorization and '
                    'secure gifting services must be integrated '
                    'before this screen can broadcast.',
                    style: TextStyle(
                      fontSize: 12,
                      height: 1.5,
                    ),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 24),
        ],
      ),
    );
  }
}
