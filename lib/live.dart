import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:just_audio/just_audio.dart';
import 'package:livekit_client/livekit_client.dart' as lk;
import 'package:permission_handler/permission_handler.dart';
import 'package:url_launcher/url_launcher.dart';

import 'helpers.dart';

// ============================================================
// GRACEWAY RADIO CONFIGURATION
// ============================================================

class GracewayRadioConfig {
  // Your radio Worker address, no trailing slash
  static const String apiUrl =
      'https://graceway-radio.gracewayandhealingministries.workers.dev';
  static const String stationName = 'Graceway Radio';
  static const String tagline = 'Worship, prayer and the Word of God.';

  // Bundled loop that plays when the network is unavailable
  static const String offlineAsset = 'assets/audio/offline_loop.mp3';
}

// ============================================================
// GRACEWAY LIVE (LIVEKIT) CONFIGURATION
// ============================================================

class GracewayLiveConfig {
  // Live-video Worker address: no trailing slash, no /token
  static const String workerUrl =
      'https://graceway-live.gracewayandhealingministries.workers.dev';

  // Must match GRACEWAY_TEST_SECRET in Cloudflare (TEST ONLY)
  static const String testSecret = 'PUT-YOUR-REAL-SECRET-HERE';

  // Broadcaster and viewers must use the same room name
  static const String roomName = 'graceway-live';
}

// ============================================================
// GRACEWAY SOCIAL LINKS
// ============================================================

class GracewaySocialLinks {
  static const String facebook =
      'https://www.facebook.com/share/19MvaaSmAU/';
  static const String instagram = 'https://www.instagram.com/gracewayapp';
  static const String tiktok =
      'https://www.tiktok.com/@gracewayhealingministry';
  static const String youtube =
      'https://www.youtube.com/@gracewayhealingministrirs';

  static const String install =
      'https://owowa17.github.io/graceway-ministries-app/';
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
  StreamSubscription<PlayerState>? _stateSub;
  Timer? _syncTimer;

  bool _loading = true;
  bool _wantPlaying = false;
  bool _syncing = false;
  bool _idle = false;
  bool _offline = false;
  DateTime _lastSync = DateTime.fromMillisecondsSinceEpoch(0);

  String? _errorMessage;
  String _program = '';
  String _track = '';
  String _nextText = '';

  @override
  void initState() {
    super.initState();
    _player = AudioPlayer();
    _stateSub = _player.playerStateStream.listen((state) {
      if (state.processingState == ProcessingState.completed &&
          _wantPlaying) {
        _scheduleSync(const Duration(seconds: 1), autoPlay: true);
      }
    });
    _sync(autoPlay: false);
  }

  void _scheduleSync(Duration delay, {required bool autoPlay}) {
    _syncTimer?.cancel();
    _syncTimer = Timer(delay, () => _sync(autoPlay: autoPlay));
  }

  String _nextLabel(dynamic next) {
    if (next is! Map) return '';
    final startsAt = DateTime.tryParse(next['startsAt']?.toString() ?? '');
    if (startsAt == null) return '';
    final title = next['title']?.toString() ?? 'Next programme';
    final t = startsAt.toLocal();
    final hh = t.hour.toString().padLeft(2, '0');
    final mm = t.minute.toString().padLeft(2, '0');
    return 'Up next: $title at $hh:$mm';
  }

  Future<void> _sync({required bool autoPlay}) async {
    if (_syncing) return;
    _syncing = true;
    _syncTimer?.cancel();

    // No spinner during background retries while offline
    if (mounted && !_offline) {
      setState(() {
        _loading = true;
        _errorMessage = null;
      });
    }

    try {
      // Avoid hammering the server if a track ends instantly
      final since = DateTime.now().difference(_lastSync);
      if (since < const Duration(seconds: 3)) {
        await Future.delayed(const Duration(seconds: 3) - since);
      }
      _lastSync = DateTime.now();

      final watch = Stopwatch()..start();

      final response = await http
          .get(Uri.parse('${GracewayRadioConfig.apiUrl}/now'))
          .timeout(const Duration(seconds: 15));

      if (response.statusCode != 200) {
        throw Exception('Server replied ${response.statusCode}');
      }

      final data = jsonDecode(response.body);
      if (data is! Map) throw Exception('Unexpected reply');

      final refresh = (data['refreshAfter'] as num?)?.toInt() ?? 60;

      if (data['status'] != 'playing') {
        await _player.stop();
        _wantPlaying = false;
        _offline = false;
        if (!mounted) return;
        setState(() {
          _idle = true;
          _loading = false;
          _program = '';
          _track = '';
          _nextText = _nextLabel(data['next']);
        });
        _scheduleSync(
          Duration(seconds: refresh.clamp(5, 300).toInt()),
          autoPlay: false,
        );
        return;
      }

      final url = data['url'] as String;
      final offset = (data['offsetSeconds'] as num).toInt();

      // Back online: stop looping the offline file and play the schedule
      await _player.setLoopMode(LoopMode.off);
      await _player.setUrl(url);
      await _player.seek(Duration(seconds: offset) + watch.elapsed);

      if (autoPlay) {
        unawaited(_player.play().catchError((_) {}));
      }

      _offline = false;

      if (!mounted) return;
      setState(() {
        _idle = false;
        _loading = false;
        _errorMessage = null;
        _program = data['programTitle']?.toString() ?? '';
        _track = data['trackTitle']?.toString() ?? '';
        _nextText = _nextLabel(data['next']);
      });

      if (_wantPlaying) {
        _scheduleSync(Duration(seconds: refresh + 1), autoPlay: true);
      }
    } catch (_) {
      await _startOfflineFallback();
    } finally {
      _syncing = false;
    }
  }

  Future<void> _startOfflineFallback() async {
    try {
      if (!_offline) {
        await _player.setAsset(GracewayRadioConfig.offlineAsset);
        await _player.setLoopMode(LoopMode.one);
      }
      _offline = true;

      if (_wantPlaying) {
        unawaited(_player.play().catchError((_) {}));
      }

      if (!mounted) return;
      setState(() {
        _loading = false;
        _idle = false;
        _errorMessage = null;
        _program = 'Offline mode';
        _track = 'Graceway offline loop';
        _nextText = 'Reconnecting to Graceway Radio...';
      });

      // Keep trying to get back to the live schedule
      _scheduleSync(const Duration(seconds: 30), autoPlay: _wantPlaying);
    } catch (_) {
      _offline = false;
      _wantPlaying = false;
      try {
        await _player.stop();
      } catch (_) {}
      if (!mounted) return;
      setState(() {
        _loading = false;
        _errorMessage =
            'Unable to reach Graceway Radio. You are currently offline.';
      });
    }
  }

  Future<void> _toggle() async {
    if (_wantPlaying) {
      _wantPlaying = false;
      _syncTimer?.cancel();
      await _player.pause();
      if (mounted) setState(() {});
    } else {
      _wantPlaying = true;
      await _sync(autoPlay: true);
    }
  }

  @override
  void dispose() {
    _syncTimer?.cancel();
    _stateSub?.cancel();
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
                    color: kBlue.withValues(alpha: 0.20),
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
                      color: Colors.white.withValues(alpha: 0.12),
                      shape: BoxShape.circle,
                      border: Border.all(color: kGold, width: 2),
                    ),
                    child: const Icon(Icons.radio, size: 58, color: kGold),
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
                    style: TextStyle(color: Colors.white70, height: 1.5),
                  ),
                  const SizedBox(height: 24),
                  StreamBuilder<PlayerState>(
                    stream: _player.playerStateStream,
                    builder: (context, snapshot) {
                      final st = snapshot.data;
                      final playing = (st?.playing ?? false) && _wantPlaying;
                      final buffering =
                          st?.processingState == ProcessingState.loading ||
                              st?.processingState == ProcessingState.buffering;
                      final waiting = _loading || (_wantPlaying && buffering);

                      String status;
                      if (waiting) {
                        status = 'CONNECTING...';
                      } else if (_offline) {
                        status = 'OFFLINE MODE';
                      } else if (_idle) {
                        status = 'OFF AIR';
                      } else if (playing) {
                        status = 'ON AIR';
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
                          if (_program.isNotEmpty) ...[
                            const SizedBox(height: 12),
                            Text(
                              _program,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                          if (_track.isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Text(
                              _track,
                              textAlign: TextAlign.center,
                              style: const TextStyle(color: Colors.white70),
                            ),
                          ],
                          if (_idle) ...[
                            const SizedBox(height: 10),
                            const Text(
                              'Graceway Radio is off air right now. '
                              'Please check back soon.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 13,
                                height: 1.4,
                              ),
                            ),
                          ],
                          if (_nextText.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            Text(
                              _nextText,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: kGold,
                                fontSize: 12,
                              ),
                            ),
                          ],
                          const SizedBox(height: 16),
                          SizedBox(
                            width: 82,
                            height: 82,
                            child: ElevatedButton(
                              onPressed: waiting ? null : _toggle,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: kGold,
                                foregroundColor: kBlue,
                                disabledBackgroundColor:
                                    kGold.withValues(alpha: 0.5),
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
                      onPressed:
                          _loading ? null : () => _sync(autoPlay: false),
                      icon: const Icon(Icons.refresh, color: kGold),
                      label: const Text(
                        'Try again',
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
              style: TextStyle(height: 1.6, color: Colors.black87),
            ),

            const SizedBox(height: 24),

            // GRACEWAY LIVE STUDIO ENTRY
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: kGold.withValues(alpha: 0.45)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.video_camera_front, color: kBlue, size: 28),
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
                    'Go live, watch live and follow Graceway on '
                    'your favourite platforms.',
                    style: TextStyle(height: 1.5, color: Colors.black87),
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: kBlue,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                      onPressed: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => const GracewayLiveStudioPage(),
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

  void _open(BuildContext context, bool broadcaster) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => GracewayLivePage(broadcaster: broadcaster),
      ),
    );
  }

  void _snack(BuildContext context, String message) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  Future<void> _openLink(BuildContext context, String url) async {
    if (url.trim().isEmpty) {
      _snack(context, 'Link coming soon.');
      return;
    }
    try {
      final ok = await launchUrl(
        Uri.parse(url),
        mode: LaunchMode.externalApplication,
      );
      if (!ok) _snack(context, 'Could not open the link.');
    } catch (_) {
      _snack(context, 'Could not open the link.');
    }
  }

  Future<void> _copyLink(BuildContext context, String url) async {
    if (url.trim().isEmpty) {
      _snack(context, 'Install link coming soon.');
      return;
    }
    try {
      await Clipboard.setData(ClipboardData(text: url));
      _snack(context, 'Link copied');
    } catch (_) {
      _snack(context, 'Unable to copy link.');
    }
  }

  Widget _platformTile(
    BuildContext context,
    String name,
    IconData icon,
    String url,
  ) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: kGold.withValues(alpha: 0.35)),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(15),
        onTap: () => _openLink(context, url),
        child: Padding(
          padding: const EdgeInsets.all(15),
          child: Row(
            children: [
              Icon(icon, color: kBlue, size: 28),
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
              const Icon(Icons.open_in_new, color: kGold, size: 20),
            ],
          ),
        ),
      ),
    );
  }

  Widget _installTile(BuildContext context) {
    const url = GracewaySocialLinks.install;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: kGold.withValues(alpha: 0.35)),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(15),
        onTap: () => _openLink(context, url),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(15, 8, 8, 8),
          child: Row(
            children: [
              const Icon(Icons.download_rounded, color: kBlue, size: 28),
              const SizedBox(width: 14),
              const Expanded(
                child: Text(
                  'Install Graceway App',
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: kBlue,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Copy link',
                onPressed: () => _copyLink(context, url),
                icon: const Icon(Icons.copy, color: kGold, size: 20),
              ),
              const Icon(Icons.open_in_new, color: kGold, size: 20),
              const SizedBox(width: 8),
            ],
          ),
        ),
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
                colors: [kBlue, Color(0xFF244E9D)],
              ),
              borderRadius: BorderRadius.circular(22),
            ),
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.video_camera_front, color: kGold, size: 42),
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
                  'One ministry. Multiple platforms. A wider community.',
                  style: TextStyle(color: Colors.white70, height: 1.5),
                ),
              ],
            ),
          ),

          const SizedBox(height: 20),

          // GO LIVE / WATCH
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: Colors.red.shade700,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
              onPressed: () => _open(context, true),
              icon: const Icon(Icons.sensors),
              label: const Text('Go Live'),
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: kBlue,
                side: const BorderSide(color: kBlue),
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
              onPressed: () => _open(context, false),
              icon: const Icon(Icons.play_circle_outline),
              label: const Text('Watch Live'),
            ),
          ),

          const SizedBox(height: 24),

          const Text(
            'Follow Graceway',
            style: TextStyle(
              color: kBlue,
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 12),

          _platformTile(
            context,
            'Facebook',
            Icons.public,
            GracewaySocialLinks.facebook,
          ),
          _platformTile(
            context,
            'Instagram',
            Icons.camera_alt,
            GracewaySocialLinks.instagram,
          ),
          _platformTile(
            context,
            'TikTok',
            Icons.music_note,
            GracewaySocialLinks.tiktok,
          ),
          _platformTile(
            context,
            'YouTube',
            Icons.smart_display,
            GracewaySocialLinks.youtube,
          ),

          const SizedBox(height: 10),

          _installTile(context),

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
              border: Border.all(color: kGold.withValues(alpha: 0.4)),
            ),
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.card_giftcard, color: kGold, size: 38),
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
              border: Border.all(color: kGold),
            ),
            child: const Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.info_outline, color: kBlue),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'In-app live video is in testing. Streaming directly '
                    'to Facebook, Instagram, TikTok and YouTube, and '
                    'secure gifting services, must be integrated before '
                    'they are available.',
                    style: TextStyle(fontSize: 12, height: 1.5),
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

// ============================================================
// GRACEWAY LIVE VIDEO (BROADCASTER / VIEWER)
// ============================================================

class GracewayLivePage extends StatefulWidget {
  final bool broadcaster;

  const GracewayLivePage({super.key, required this.broadcaster});

  @override
  State<GracewayLivePage> createState() => _GracewayLivePageState();
}

class _GracewayLivePageState extends State<GracewayLivePage> {
  lk.Room? _room;
  bool _connecting = true;
  bool _connected = false;
  bool _micOn = true;
  bool _camOn = true;
  String _status = 'Preparing...';

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<bool> _requestPermissions() async {
    final statuses = await [Permission.camera, Permission.microphone].request();

    final ok = (statuses[Permission.camera]?.isGranted ?? false) &&
        (statuses[Permission.microphone]?.isGranted ?? false);
    if (ok) return true;

    if (!mounted) return false;

    final permanent =
        statuses[Permission.camera]?.isPermanentlyDenied == true ||
            statuses[Permission.microphone]?.isPermanentlyDenied == true;

    setState(() {
      _connecting = false;
      _status = permanent
          ? 'Camera or microphone permission is disabled. '
              'Open app settings to allow access.'
          : 'Camera and microphone permissions are required to broadcast.';
    });

    if (permanent) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text(
            'Please enable camera and microphone access in Settings.',
          ),
          action: SnackBarAction(
            label: 'Settings',
            onPressed: () {
              openAppSettings();
            },
          ),
        ),
      );
    }
    return false;
  }

  Future<Map<String, dynamic>> _fetchToken() async {
    final identity = '${widget.broadcaster ? 'host' : 'viewer'}_'
        '${DateTime.now().millisecondsSinceEpoch}';

    final response = await http
        .post(
          Uri.parse('${GracewayLiveConfig.workerUrl}/token'),
          headers: {
            'Content-Type': 'application/json',
            'X-Graceway-Test-Secret': GracewayLiveConfig.testSecret,
          },
          body: jsonEncode({
            'roomName': GracewayLiveConfig.roomName,
            'participantName': identity,
            'role': widget.broadcaster ? 'broadcaster' : 'viewer',
          }),
        )
        .timeout(const Duration(seconds: 15));

    dynamic data;
    try {
      data = jsonDecode(response.body);
    } catch (_) {
      throw Exception(
        'Server replied (${response.statusCode}): ${response.body}',
      );
    }

    if (response.statusCode != 200 || data is! Map<String, dynamic>) {
      final msg = data is Map ? data['error'] : response.body;
      throw Exception('Token request failed (${response.statusCode}): $msg');
    }
    return data;
  }

  Future<void> _start() async {
    try {
      if (widget.broadcaster) {
        final granted = await _requestPermissions();
        if (!granted || !mounted) return;
      }

      if (mounted) {
        setState(() {
          _status = 'Connecting...';
        });
      }

      final data = await _fetchToken();

      final room = lk.Room();
      room.addListener(_onRoomChanged);

      await room.connect(
        data['serverUrl'] as String,
        data['token'] as String,
      );

      if (widget.broadcaster) {
        await room.localParticipant?.setCameraEnabled(true);
        await room.localParticipant?.setMicrophoneEnabled(true);
      }

      if (!mounted) {
        room.removeListener(_onRoomChanged);
        await room.disconnect();
        await room.dispose();
        return;
      }

      setState(() {
        _room = room;
        _connecting = false;
        _connected = true;
        _status = widget.broadcaster
            ? 'You are LIVE'
            : 'Connected. Waiting for the broadcaster...';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _connecting = false;
        _connected = false;
        _status = 'Connection failed: $e';
      });
    }
  }

  void _onRoomChanged() {
    if (mounted) setState(() {});
  }

  lk.VideoTrack? _videoTrack() {
    final room = _room;
    if (room == null) return null;

    if (widget.broadcaster) {
      final local = room.localParticipant;
      if (local == null) return null;
      for (final pub in local.videoTrackPublications) {
        final t = pub.track;
        if (t != null) return t;
      }
      return null;
    }

    for (final p in room.remoteParticipants.values) {
      for (final pub in p.videoTrackPublications) {
        final t = pub.track;
        if (t != null && pub.subscribed) return t;
      }
    }
    return null;
  }

  Future<void> _toggleMic() async {
    final next = !_micOn;
    await _room?.localParticipant?.setMicrophoneEnabled(next);
    if (mounted) setState(() => _micOn = next);
  }

  Future<void> _toggleCam() async {
    final next = !_camOn;
    await _room?.localParticipant?.setCameraEnabled(next);
    if (mounted) setState(() => _camOn = next);
  }

  Future<void> _leave() async {
    final room = _room;
    _room = null;
    if (room != null) {
      room.removeListener(_onRoomChanged);
      await room.disconnect();
      await room.dispose();
    }
    if (mounted) Navigator.of(context).pop();
  }

  @override
  void dispose() {
    final room = _room;
    if (room != null) {
      room.removeListener(_onRoomChanged);
      unawaited(room.disconnect().then((_) => room.dispose()));
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final track = _videoTrack();

    return Scaffold(
      backgroundColor: kBg,
      appBar: AppBar(
        title: Text(widget.broadcaster ? 'Go Live' : 'Watch Live'),
        backgroundColor: kBlue,
        foregroundColor: Colors.white,
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(20),
                  child: Container(
                    width: double.infinity,
                    color: Colors.black,
                    child: track != null
                        ? lk.VideoTrackRenderer(track)
                        : Center(
                            child: _connecting
                                ? const CircularProgressIndicator(
                                    color: kGold,
                                  )
                                : Padding(
                                    padding: const EdgeInsets.all(20),
                                    child: Text(
                                      _status,
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        height: 1.5,
                                      ),
                                    ),
                                  ),
                          ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  if (_connected && widget.broadcaster)
                    const Padding(
                      padding: EdgeInsets.only(right: 8),
                      child: Icon(
                        Icons.fiber_manual_record,
                        color: Colors.red,
                        size: 16,
                      ),
                    ),
                  Expanded(
                    child: Text(
                      _status,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: kBlue,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  if (widget.broadcaster && _connected) ...[
                    IconButton.filledTonal(
                      onPressed: _toggleMic,
                      icon: Icon(_micOn ? Icons.mic : Icons.mic_off),
                    ),
                    const SizedBox(width: 8),
                    IconButton.filledTonal(
                      onPressed: _toggleCam,
                      icon: Icon(
                        _camOn ? Icons.videocam : Icons.videocam_off,
                      ),
                    ),
                    const SizedBox(width: 12),
                  ],
                  Expanded(
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: Colors.red.shade700,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                      onPressed: _leave,
                      child: Text(
                        widget.broadcaster ? 'End Live' : 'Leave',
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
