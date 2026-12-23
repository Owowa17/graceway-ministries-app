import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:just_audio_background/just_audio_background.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import 'helpers.dart';
import 'community.dart';
import 'live.dart';
import 'radio_rooms.dart';
import 'reading_plan.dart';
import 'find_help.dart';
import 'media_library.dart';
import 'mini_player.dart';

// ============================================================
// CONFIG
// ============================================================

const String _installUrl =
    'https://owowa17.github.io/graceway-ministries-app/';

const String _userAgent = 'GracewayApp/1.0 (Android)';

const Duration _audioInitTimeout = Duration(seconds: 4);
const Duration _streakTotalBudget = Duration(seconds: 10);
const Duration _videoGenTotalBudget = Duration(seconds: 20);
const Duration _devotionalTotalBudget = Duration(seconds: 15);
const Duration _devotionalPerAttempt = Duration(seconds: 5);

const String _deviceIdKey = 'device_id';
const String _devotionalCacheKey = 'devotional_cache';

// ============================================================
// ENTRY POINT
// ============================================================

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Do not block app startup while audio initialises.
  unawaited(_initBackgroundAudio());

  runApp(const GracewayApp());
}

Future<void> _initBackgroundAudio() async {
  try {
    await JustAudioBackground.init(
      androidNotificationChannelId: 'com.graceway.ministries.audio',
      androidNotificationChannelName: 'Graceway Audio',
      androidNotificationOngoing: true,
      androidNotificationIcon: 'mipmap/ic_launcher',
    ).timeout(_audioInitTimeout);

    debugPrint('JustAudioBackground initialised.');
  } catch (e) {
    debugPrint('JustAudioBackground init skipped: $e');
  }
}

// ============================================================
// SHARED HTTP HELPER
// Redirects + response-body timeout
// ============================================================

/// Sends [initial] and manually follows 301/302/303 redirects as GET.
///
/// The request is limited by both:
/// - [timeout], which limits this individual attempt.
/// - [deadline], which limits the complete operation.
///
/// The shorter remaining duration is always used.
///
/// Response-body collection is also timed out.
Future<http.Response> _sendAndFollowRedirects({
  required http.Client client,
  required http.BaseRequest initial,
  required Duration timeout,
  String? userAgent,
  DateTime? deadline,
}) async {
  final now = DateTime.now();
  final requestDeadline = now.add(timeout);

  final effectiveDeadline = deadline == null
      ? requestDeadline
      : (deadline.isBefore(requestDeadline)
          ? deadline
          : requestDeadline);

  Duration remaining() {
    final duration = effectiveDeadline.difference(DateTime.now());
    return duration.isNegative ? Duration.zero : duration;
  }

  Future<http.Response> collectResponse(
    http.StreamedResponse response,
  ) async {
    final bodyTimeout = remaining();

    if (bodyTimeout <= Duration.zero) {
      throw TimeoutException('HTTP response body timed out.');
    }

    return http.Response.fromStream(response).timeout(bodyTimeout);
  }

  final firstRemaining = remaining();

  if (firstRemaining <= Duration.zero) {
    throw TimeoutException('HTTP request timed out.');
  }

  final streamed = await client
      .send(initial)
      .timeout(firstRemaining);

  final status = streamed.statusCode;

  // Apps Script commonly redirects POST requests.
  if (status == 301 || status == 302 || status == 303) {
    final location = streamed.headers['location'];

    await streamed.stream.drain<void>();

    if (location == null || location.isEmpty) {
      throw Exception(
        'Redirect without location (HTTP $status).',
      );
    }

    final secondRemaining = remaining();

    if (secondRemaining <= Duration.zero) {
      throw TimeoutException('Redirect request timed out.');
    }

    final resolvedUrl = initial.url.resolve(location);

    final followRequest = http.Request(
      'GET',
      resolvedUrl,
    );

    followRequest.headers['Accept'] = 'application/json';

    if (userAgent != null) {
      followRequest.headers['User-Agent'] = userAgent;
    }

    final followStreamed = await client
        .send(followRequest)
        .timeout(secondRemaining);

    return collectResponse(followStreamed);
  }

  // These redirects require preserving the original method and body.
  // Apps Script does not normally use them for these endpoints.
  if (status == 307 || status == 308) {
    await streamed.stream.drain<void>();

    throw Exception(
      'Unexpected redirect $status. '
      'The original request method and body were not replayed.',
    );
  }

  return collectResponse(streamed);
}

// ============================================================
// DEVICE ID
// Per-install streak identity
// ============================================================

Future<String> _getOrCreateDeviceId() async {
  try {
    final prefs = await SharedPreferences.getInstance();

    final existing = prefs.getString(_deviceIdKey);

    if (existing != null && existing.isNotEmpty) {
      return existing;
    }

    final rng = Random.secure();

    final bytes = List<int>.generate(
      12,
      (_) => rng.nextInt(256),
    );

    final hex = bytes
        .map((b) => b.toRadixString(16).padLeft(2, '0'))
        .join();

    final id = 'viewer-$hex@graceway.com';

    await prefs.setString(_deviceIdKey, id);

    return id;
  } catch (_) {
    // Fallback: non-secure RNG is fine for a display-only ID.
    // (Random.secure() throws on Flutter web; Random() does not.)
    final rng = Random();

    return 'viewer-${rng.nextInt(1 << 32)}@graceway.com';
  }
}

// ============================================================
// APP
// ============================================================

class GracewayApp extends StatelessWidget {
  const GracewayApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Graceway Healing Ministries',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        scaffoldBackgroundColor: kBg,
        colorScheme: ColorScheme.fromSeed(
          seedColor: kBlue,
          primary: kBlue,
          secondary: kGold,
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: kBlue,
          foregroundColor: Colors.white,
          centerTitle: true,
        ),
      ),
      home: const SplashScreen(),
    );
  }
}

// ============================================================
// LOGO
// ============================================================

class LogoImage extends StatelessWidget {
  final double height;
  final String file;

  const LogoImage({
    super.key,
    this.height = 120,
    this.file = 'icon.png',
  });

  @override
  Widget build(BuildContext context) {
    return Image.asset(
      'assets/$file',
      height: height,
      errorBuilder: (_, __, ___) => Icon(
        Icons.church,
        size: height * 0.6,
        color: kGold,
      ),
    );
  }
}

// ============================================================
// SPLASH SCREEN
// ============================================================

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();

    _timer = Timer(
      const Duration(seconds: 2),
      () {
        if (!mounted) return;

        Navigator.of(context).pushReplacement(
          MaterialPageRoute(
            builder: (_) => const HomeShell(),
          ),
        );
      },
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      backgroundColor: Colors.white,
      body: Center(
        child: LogoImage(height: 220),
      ),
    );
  }
}

// ============================================================
// HOME SHELL
// ============================================================

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;

  final List<Widget?> _pages = List<Widget?>.filled(3, null);

  static const List<String> _titles = [
    'Home',
    'Graceway Radio',
    'Community',
  ];

  Widget _pageFor(int index) {
    if (_pages[index] != null) {
      return _pages[index]!;
    }

    late final Widget page;

    switch (index) {
      case 0:
        page = const HomePage();
        break;
      case 1:
        page = const LivePage();
        break;
      default:
        page = const CommunityPage();
    }

    _pages[index] = page;

    return page;
  }

  void _navigate(Widget page) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => page,
      ),
    );
  }

  void _openGivePage() {
    _navigate(const GivePage());
  }

  void _openFindHelp() {
    _navigate(const FindHelpPage());
  }

  void _openRadioRooms() {
    _navigate(const RadioRoomsPage());
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_titles[_index]),
        actions: [
          if (_index != 0)
            IconButton(
              icon: const Icon(
                Icons.mic_none_rounded,
                size: 22,
              ),
              tooltip: 'Graceway Radio — Open Line',
              onPressed: _openRadioRooms,
              visualDensity: VisualDensity.compact,
            ),
          IconButton(
            icon: const Icon(Icons.handyman_outlined),
            tooltip: 'Find Help',
            onPressed: _openFindHelp,
          ),
          IconButton(
            icon: const Icon(Icons.volunteer_activism),
            tooltip: 'Give',
            onPressed: _openGivePage,
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: IndexedStack(
              index: _index,
              children: List.generate(
                3,
                (index) {
                  if (index == _index) {
                    return _pageFor(index);
                  }

                  return _pages[index] ?? const SizedBox.shrink();
                },
              ),
            ),
          ),
          const MiniPlayer(),
        ],
      ),
      floatingActionButton: _index == 0
          ? FloatingActionButton.small(
              onPressed: _openRadioRooms,
              backgroundColor: kBlue,
              foregroundColor: kGold,
              elevation: 4,
              tooltip: 'Graceway Radio — Open Line',
              child: const Icon(
                Icons.mic_none_rounded,
                size: 23,
              ),
            )
          : null,
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        indicatorColor: kGold.withValues(alpha: 0.35),
        onDestinationSelected: (index) {
          setState(() {
            _index = index;
          });
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home),
            label: 'Home',
          ),
          NavigationDestination(
            icon: Icon(Icons.radio_outlined),
            selectedIcon: Icon(Icons.radio),
            label: 'Radio',
          ),
          NavigationDestination(
            icon: Icon(Icons.people_outline),
            selectedIcon: Icon(Icons.people),
            label: 'Community',
          ),
        ],
      ),
    );
  }
}

// ============================================================
// HOME PAGE
// ============================================================

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  String _title = 'Daily Grace';
  String _verse = '';
  String _message = '';
  String _prayer = '';

  bool _loading = true;
  bool _refreshing = false;
  bool _fetching = false;
  bool _checkingStreak = false;
  bool _generatingVideo = false;

  int? _currentStreak;

  @override
  void initState() {
    super.initState();

    _fetchDevotional();
    _checkStreak();
  }

  // ============================================================
  // APPS SCRIPT POST
  // ============================================================

  Future<Map<String, dynamic>> _postToScript(
    Map<String, String> fields, {
    Duration totalBudget = const Duration(seconds: 20),
  }) async {
    final client = http.Client();

    try {
      final request = http.Request(
        'POST',
        Uri.parse(kScriptUrl),
      );

      request.headers['Accept'] = 'application/json';
      request.headers['User-Agent'] = _userAgent;
      request.bodyFields = fields;

      final response = await _sendAndFollowRedirects(
        client: client,
        initial: request,
        timeout: totalBudget,
        userAgent: _userAgent,
        deadline: DateTime.now().add(totalBudget),
      );

      if (response.statusCode != 200) {
        throw Exception(
          'Server HTTP ${response.statusCode}',
        );
      }

      final decoded = jsonDecode(response.body);

      if (decoded is! Map<String, dynamic>) {
        throw Exception('Invalid server response.');
      }

      return decoded;
    } finally {
      client.close();
    }
  }

  // ============================================================
  // DAILY READING STREAK
  // ============================================================

  Future<void> _checkStreak() async {
    if (_checkingStreak) return;
    _checkingStreak = true;

    try {
      final deviceId = await _getOrCreateDeviceId();

      if (!mounted) return;

      final deadline = DateTime.now().add(_streakTotalBudget);

      for (var attempt = 1; attempt <= 2; attempt++) {
        final remaining = deadline.difference(DateTime.now());

        if (remaining <= Duration.zero) break;

        try {
          final data = await _postToScript(
            {
              'type': 'check_streak',
              'email': deviceId,
            },
            totalBudget: remaining,
          );

          if (!mounted) return;

          if (data['status'] == 'success') {
            final parsed = int.tryParse(
                  data['streak']?.toString() ?? '0',
                ) ??
                0;

            setState(() {
              _currentStreak = parsed;
            });

            return;
          }
        } catch (e) {
          debugPrint(
            'Streak attempt $attempt error: $e',
          );
        }

        if (attempt < 2) {
          const delay = Duration(seconds: 1);
          final beforeDelay = deadline.difference(DateTime.now());

          if (beforeDelay > delay) {
            await Future<void>.delayed(delay);
          }
        }
      }

      // Only fall back to 0 if we have never loaded a value.
      // A refresh failure must not erase a valid streak.
      if (mounted && _currentStreak == null) {
        setState(() {
          _currentStreak = 0;
        });
      }
    } finally {
      _checkingStreak = false;
    }
  }

  // ============================================================
  // DAILY DEVOTIONAL
  // ============================================================

  Future<void> _fetchDevotional() async {
    if (_fetching) return;

    _fetching = true;

    final hasContent = _message.isNotEmpty;

    if (mounted) {
      setState(() {
        if (hasContent) {
          _refreshing = true;
        } else {
          _loading = true;
        }
      });
    }

    Map<String, dynamic>? loaded;

    final deadline = DateTime.now().add(
      _devotionalTotalBudget,
    );

    final client = http.Client();

    try {
      for (
        var attempt = 1;
        attempt <= 3 && loaded == null;
        attempt++
      ) {
        final remaining = deadline.difference(
          DateTime.now(),
        );

        if (remaining <= Duration.zero) {
          break;
        }

        final perAttempt = remaining < _devotionalPerAttempt
            ? remaining
            : _devotionalPerAttempt;

        try {
          final uri = Uri.parse(kScriptUrl).replace(
            queryParameters: {
              'action': 'get_devotional',
            },
          );

          final request = http.Request(
            'GET',
            uri,
          );

          request.headers['Accept'] = 'application/json';
          request.headers['User-Agent'] = _userAgent;

          final response = await _sendAndFollowRedirects(
            client: client,
            initial: request,
            timeout: perAttempt,
            userAgent: _userAgent,
            deadline: deadline,
          );

          if (response.statusCode == 200) {
            final body = response.body.trim();

            if (body.startsWith('{')) {
              final decoded = jsonDecode(body);

              if (decoded is Map<String, dynamic> &&
                  decoded['status'] == 'success') {
                loaded = decoded;
                break;
              }
            }

            debugPrint(
              'Devotional non-JSON (${response.statusCode}): '
              '${body.length > 120 ? body.substring(0, 120) : body}',
            );
          } else {
            debugPrint(
              'Devotional HTTP ${response.statusCode}',
            );
          }
        } catch (e) {
          debugPrint(
            'Devotional attempt $attempt error: $e',
          );
        }

        if (attempt < 3) {
          await Future<void>.delayed(
            Duration(seconds: attempt),
          );
        }
      }
    } finally {
      client.close();
    }

    // Successful response: save it locally.
    if (loaded != null) {
      await _cacheDevotional(loaded);

      _fetching = false;

      if (!mounted) return;

      _applyDevotional(loaded);

      return;
    }

    // Try the offline cache.
    final cached = await _readCachedDevotional();

    _fetching = false;

    if (!mounted) return;

    if (cached != null) {
      _applyDevotional(cached);
      return;
    }

    // Final fallback: Daily Grace should never be blank.
    _applyDevotional(_fallbackDevotional());
  }

  Future<void> _cacheDevotional(
    Map<String, dynamic> data,
  ) async {
    try {
      final prefs = await SharedPreferences.getInstance();

      await prefs.setString(
        _devotionalCacheKey,
        jsonEncode(data),
      );
    } catch (_) {
      // Cache failure must not stop the devotional from displaying.
    }
  }

  Future<Map<String, dynamic>?> _readCachedDevotional() async {
    try {
      final prefs = await SharedPreferences.getInstance();

      final cached = prefs.getString(
        _devotionalCacheKey,
      );

      if (cached == null || cached.isEmpty) {
        return null;
      }

      final decoded = jsonDecode(cached);

      if (decoded is Map<String, dynamic> &&
          decoded['status'] == 'success') {
        return decoded;
      }
    } catch (_) {
      // Invalid or unavailable cache.
    }

    return null;
  }

  Map<String, dynamic> _fallbackDevotional() {
    return {
      'status': 'success',
      'title': 'Abide in Me',
      'verse':
          'I am the vine, ye are the branches: He that abideth in me, '
          'and I in him, the same bringeth forth much fruit: for without '
          'me ye can do nothing. (John 15:5)',
      'message':
          'You cannot produce spiritual fruit on your own. Stay connected '
          'to Jesus today. The closer you are to Him, the more your life '
          'will overflow with goodness.',
      'prayer':
          'Jesus, help me to abide in You today. Let Your life flow through '
          'me to produce good fruit. Amen.',
    };
  }

  void _applyDevotional(Map<String, dynamic> data) {
    if (!mounted) return;

    setState(() {
      _title = (data['title'] ?? 'Daily Grace').toString();
      _verse = (data['verse'] ?? '').toString();
      _message = (data['message'] ?? 'No message today.').toString();
      _prayer = (data['prayer'] ?? '').toString();

      _loading = false;
      _refreshing = false;
    });
  }

  // ============================================================
  // GENERATE DEVOTIONAL SHORT VIDEO
  // ============================================================

  Future<void> _generateShort() async {
    if (_generatingVideo) return;

    setState(() {
      _generatingVideo = true;
    });

    final videoText = '$_verse\n\n$_message\n\nPrayer: $_prayer';

    try {
      final data = await _postToScript(
        {
          'type': 'generate_video',
          'title': _title,
          'text': videoText,
        },
        totalBudget: _videoGenTotalBudget,
      );

      if (!mounted) return;

      if (data['status'] == 'success') {
        say(
          context,
          'Video queued! The bot will process it shortly.',
        );
      } else {
        say(
          context,
          'Server error: ${data['message'] ?? 'Unknown error'}',
        );
      }
    } catch (e) {
      debugPrint('Video generation error: $e');

      if (mounted) {
        say(
          context,
          'Could not reach the server. Please try again.',
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _generatingVideo = false;
        });
      }
    }
  }

  // ============================================================
  // SHARE HELPERS
  // ============================================================

  Future<void> _copyAndConfirm(
    String text,
    String confirmMsg,
  ) async {
    try {
      await Clipboard.setData(
        ClipboardData(text: text),
      );

      if (!mounted) return;

      say(context, confirmMsg);
    } catch (_) {
      if (!mounted) return;

      say(
        context,
        'Could not copy — please copy manually.',
      );
    }
  }

  Future<void> _shareDevotional() async {
    final textToShare = '$_title\n\n'
        '$_verse\n\n'
        '$_message\n\n'
        'Prayer: $_prayer\n\n'
        'Read more in the Graceway app: $_installUrl';

    final uri = Uri.parse(
      'https://wa.me/?text=${Uri.encodeComponent(textToShare)}',
    );

    try {
      if (await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      )) {
        return;
      }
    } catch (_) {
      // Fall back to clipboard.
    }

    await _copyAndConfirm(
      textToShare,
      'Devotional copied to clipboard.',
    );
  }

  Future<void> _shareApp() async {
    const message =
        'Check out the Graceway & Healing Ministries app — '
        'Daily Grace, Graceway Radio (live audio prayer rooms), '
        'live video broadcasts, and community.\n\n'
        'Install or open: $_installUrl';

    final uri = Uri.parse(
      'https://wa.me/?text=${Uri.encodeComponent(message)}',
    );

    try {
      if (await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      )) {
        return;
      }
    } catch (_) {
      // Fall back to clipboard.
    }

    await _copyAndConfirm(
      _installUrl,
      'App link copied.',
    );
  }

  // ============================================================
  // NAVIGATION
  // ============================================================

  void _openReadingPlan() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => const ReadingPlanPage(),
      ),
    );
  }

  void _openFindHelp() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => const FindHelpPage(),
      ),
    );
  }

  void _openRadioRooms() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => const RadioRoomsPage(),
      ),
    );
  }

  void _openMediaLibrary() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => const MediaLibraryPage(),
      ),
    );
  }

  // ============================================================
  // STREAK COPY
  // ============================================================

  String _streakTitle() {
    final streak = _currentStreak;

    if (streak == null) return 'Daily Streak';
    if (streak == 0) return 'Start your streak today';
    if (streak == 1) return '1 Day Streak!';

    return '$streak Day Streak!';
  }

  String _streakSubtitle() {
    final streak = _currentStreak;

    if (streak == null) {
      return 'Checking your progress…';
    }

    if (streak == 0) {
      return 'Open Daily Grace each day to build your streak.';
    }

    if (streak < 7) {
      return 'Keep going to reach your 7-day milestone.';
    }

    if (streak < 30) {
      return 'Amazing! You are building a strong habit.';
    }

    if (streak < 90) {
      return 'One month in — the habit is taking root.';
    }

    return '$streak days of daily grace. That is faithfulness.';
  }

  // ============================================================
  // HOME UI
  // ============================================================

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: RefreshIndicator(
        onRefresh: () async {
          await Future.wait([
            _fetchDevotional(),
            _checkStreak(),
          ]);
        },
        color: kBlue,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          children: [
            // ---------------- READING STREAK ----------------

            Container(
              padding: const EdgeInsets.all(16),
              margin: const EdgeInsets.only(bottom: 20),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    Colors.orange.shade700,
                    Colors.orange.shade900,
                  ],
                ),
                borderRadius: BorderRadius.circular(16),
                boxShadow: [
                  BoxShadow(
                    color: Colors.orange.withValues(alpha: 0.3),
                    blurRadius: 10,
                    offset: const Offset(0, 5),
                  ),
                ],
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.local_fire_department,
                    color: Colors.white,
                    size: 40,
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _streakTitle(),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          _streakSubtitle(),
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: Colors.orange.shade900,
                    ),
                    onPressed: _openReadingPlan,
                    child: const Text('View Plan'),
                  ),
                ],
              ),
            ),

            // ---------------- MINISTRY LOGO ----------------

            const Center(
              child: LogoImage(height: 80),
            ),

            const SizedBox(height: 16),

            // ---------------- PASTOR ----------------

            const Center(
              child: CircleAvatar(
                radius: 40,
                backgroundColor: Color(0x33C9A24B),
                backgroundImage: AssetImage('assets/pastor.png'),
              ),
            ),

            const SizedBox(height: 12),

            const Center(
              child: Text(
                'Michael Owowa',
                style: TextStyle(
                  color: kBlue,
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),

            const Center(
              child: Text(
                'Healing for the broken. Grace for the journey.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Colors.black54,
                  fontStyle: FontStyle.italic,
                  fontSize: 14,
                ),
              ),
            ),

            const SizedBox(height: 24),

            // ---------------- MEDIA LIBRARY CARD ----------------

            Card(
              elevation: 3,
              margin: const EdgeInsets.only(bottom: 20),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
                side: BorderSide(
                  color: kGold.withValues(alpha: 0.55),
                ),
              ),
              child: InkWell(
                borderRadius: BorderRadius.circular(18),
                onTap: _openMediaLibrary,
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const CircleAvatar(
                            radius: 25,
                            backgroundColor: kBlue,
                            child: Icon(
                              Icons.library_music_outlined,
                              color: kGold,
                              size: 28,
                            ),
                          ),
                          const SizedBox(width: 12),
                          const Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Sermons & Worship Media',
                                  style: TextStyle(
                                    color: kBlue,
                                    fontSize: 17,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                SizedBox(height: 3),
                                Text(
                                  'Play worship tracks, sermons & watch videos',
                                  style: TextStyle(
                                    color: Colors.black54,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const Icon(
                            Icons.arrow_forward_ios,
                            color: kGold,
                            size: 17,
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          onPressed: _openMediaLibrary,
                          style: FilledButton.styleFrom(
                            backgroundColor: kBlue,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(
                              vertical: 13,
                            ),
                          ),
                          icon: const Icon(
                            Icons.play_circle_outline,
                          ),
                          label: const Text('Open Media Library'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),

            // ---------------- GRACEWAY RADIO CARD ----------------

            Card(
              elevation: 3,
              margin: const EdgeInsets.only(bottom: 20),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
                side: BorderSide(
                  color: kGold.withValues(alpha: 0.55),
                ),
              ),
              child: InkWell(
                borderRadius: BorderRadius.circular(18),
                onTap: _openRadioRooms,
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const CircleAvatar(
                            radius: 25,
                            backgroundColor: kBlue,
                            child: Icon(
                              Icons.mic_none_rounded,
                              color: kGold,
                              size: 28,
                            ),
                          ),
                          const SizedBox(width: 12),
                          const Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Graceway Radio — Open Line',
                                  style: TextStyle(
                                    color: kBlue,
                                    fontSize: 17,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                SizedBox(height: 3),
                                Text(
                                  'Audio-only live prayer & fellowship.',
                                  style: TextStyle(
                                    color: Colors.black54,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const Icon(
                            Icons.arrow_forward_ios,
                            color: kGold,
                            size: 17,
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      const Text(
                        'Start or join a live audio room for morning '
                        'prayer, Bible study, or fellowship. The host '
                        'speaks; listeners raise a hand to ask to speak.',
                        style: TextStyle(
                          height: 1.5,
                          color: Colors.black87,
                        ),
                      ),
                      const SizedBox(height: 14),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          onPressed: _openRadioRooms,
                          style: FilledButton.styleFrom(
                            backgroundColor: kBlue,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(
                              vertical: 13,
                            ),
                          ),
                          icon: const Icon(Icons.radio_rounded),
                          label: const Text('Open Graceway Radio'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),

            // ---------------- FIND HELP CARD ----------------

            Card(
              elevation: 2,
              margin: const EdgeInsets.only(bottom: 20),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              child: ListTile(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                leading: const CircleAvatar(
                  backgroundColor: Color(0xFF0F7B3F),
                  foregroundColor: Colors.white,
                  child: Icon(Icons.handyman),
                ),
                title: const Text(
                  'Graceway Find Help',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: kBlue,
                  ),
                ),
                subtitle: const Text(
                  'Find service providers: Plumbers, electricians, '
                  'phone repairers, carpenters, painters and cleaners '
                  'in Ikorodu, Apapa, Ikoyi, Lekki and Ajah.',
                ),
                trailing: const Icon(
                  Icons.arrow_forward_ios,
                  size: 16,
                ),
                onTap: _openFindHelp,
              ),
            ),

            // ---------------- DAILY DEVOTIONAL CARD ----------------

            SectionCard(
              title: _title,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (_verse.isNotEmpty) ...[
                    Text(
                      _verse,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        color: kGold,
                        fontSize: 15,
                      ),
                    ),
                    const SizedBox(height: 8),
                  ],

                  if (_loading)
                    const Center(
                      child: Padding(
                        padding: EdgeInsets.all(16),
                        child: CircularProgressIndicator(
                          color: kGold,
                        ),
                      ),
                    )
                  else if (_message.isEmpty)
                    const Text(
                      'No content available. Pull down to refresh.',
                      style: TextStyle(
                        fontSize: 15,
                        height: 1.5,
                        color: Colors.black54,
                      ),
                    )
                  else ...[
                    if (_refreshing)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: LinearProgressIndicator(
                          color: kGold,
                          backgroundColor:
                              kGold.withValues(alpha: 0.15),
                          minHeight: 2,
                        ),
                      ),

                    Text(
                      _message,
                      style: const TextStyle(
                        fontSize: 15,
                        height: 1.5,
                      ),
                    ),

                    if (_prayer.isNotEmpty) ...[
                      const SizedBox(height: 16),
                      const Text(
                        'Prayer',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: kBlue,
                          fontSize: 15,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        _prayer,
                        style: const TextStyle(
                          fontSize: 15,
                          height: 1.5,
                          fontStyle: FontStyle.italic,
                        ),
                      ),
                    ],

                    const Divider(height: 32),

                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        TextButton.icon(
                          onPressed: _generatingVideo
                              ? null
                              : _generateShort,
                          icon: _generatingVideo
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: kBlue,
                                  ),
                                )
                              : const Icon(
                                  Icons.videocam_outlined,
                                  color: kBlue,
                                ),
                          label: Text(
                            _generatingVideo
                                ? 'Queueing...'
                                : 'Create Short',
                            style: const TextStyle(
                              color: kBlue,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),

                        TextButton.icon(
                          onPressed: _shareDevotional,
                          icon: const Icon(
                            Icons.share_outlined,
                            color: kBlue,
                          ),
                          label: const Text(
                            'Share on WhatsApp',
                            style: TextStyle(
                              color: kBlue,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),

            const SizedBox(height: 16),

            // ---------------- SEND TO A FRIEND ----------------

            Card(
              elevation: 2,
              margin: const EdgeInsets.only(bottom: 20),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              child: ListTile(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                leading: const CircleAvatar(
                  backgroundColor: kBlue,
                  foregroundColor: Colors.white,
                  child: Icon(Icons.share),
                ),
                title: const Text(
                  'Send to a friend',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: kBlue,
                  ),
                ),
                subtitle: const Text(
                  'Share the Graceway app on WhatsApp',
                ),
                trailing: const Icon(
                  Icons.arrow_forward_ios,
                  size: 16,
                ),
                onTap: _shareApp,
              ),
            ),

            const SizedBox(height: 100),
          ],
        ),
      ),
    );
  }
}

// ============================================================
// GIVE PAGE
// ============================================================

class GivePage extends StatelessWidget {
  const GivePage({super.key});

  static const accNumber = '6011920596';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kBg,
      appBar: AppBar(
        title: const Text('Give with a Cheerful Heart'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const SectionCard(
            title: 'Support the Ministry',
            child: Text(
              'Your tithes and offerings support the work of the ministry.',
            ),
          ),
          SectionCard(
            title: 'Bank transfer',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Bank: Fidelity Bank'),
                const Text(
                  'Approved Temporary Account For The Ministries: '
                  'Michael Owowa',
                ),
                const SizedBox(height: 8),
                const Text(
                  'Account Number: 6011920596',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: () async {
                    try {
                      await Clipboard.setData(
                        const ClipboardData(
                          text: accNumber,
                        ),
                      );

                      if (!context.mounted) return;

                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Account number copied'),
                        ),
                      );
                    } catch (_) {
                      if (!context.mounted) return;

                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                            'Could not copy — please copy manually.',
                          ),
                        ),
                      );
                    }
                  },
                  icon: const Icon(
                    Icons.copy,
                    size: 18,
                  ),
                  label: const Text('Copy account number'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
