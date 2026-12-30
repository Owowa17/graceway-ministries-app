
import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:just_audio_background/just_audio_background.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import 'audio_player_service.dart';
import 'helpers.dart';
import 'community.dart';
import 'live.dart';
import 'radio_rooms.dart';
import 'reading_plan.dart';
import 'grace_toolkit.dart';
import 'media_library.dart';
import 'mini_player.dart';
import 'grace_play.dart';

// ============================================================
// GRACEWAY & HEALING MINISTRIES
// MAIN APPLICATION
// ============================================================

// ------------------------------------------------------------
// APP CONFIGURATION
// ------------------------------------------------------------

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

const String _userIdKey = 'graceway_user_id';
const String _userNameKey = 'graceway_user_name';
const String _userPhoneKey = 'graceway_user_phone';

// ============================================================
// ENTRY POINT
// ============================================================

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final backgroundReady = await _initBackgroundAudio();

  await AudioPlayerService.instance.init(
    backgroundReady: backgroundReady,
  );

  runApp(const GracewayApp());
}

Future<bool> _initBackgroundAudio() async {
  try {
    await JustAudioBackground.init(
      androidNotificationChannelId: 'com.graceway.ministries.audio',
      androidNotificationChannelName: 'Graceway Audio',
      androidNotificationOngoing: true,
      androidNotificationIcon: 'mipmap/ic_launcher',
    ).timeout(_audioInitTimeout);

    debugPrint('JustAudioBackground initialised.');
    return true;
  } catch (e) {
    debugPrint('JustAudioBackground init skipped: $e');
    return false;
  }
}

// ============================================================
// SHARED HTTP HELPER
// Redirects + response-body timeout
// ============================================================

Future<http.Response> _sendAndFollowRedirects({
  required http.Client client,
  required http.BaseRequest initial,
  required Duration timeout,
  String? userAgent,
  DateTime? deadline,
}) async {
  initial.followRedirects = false;

  final requestDeadline = DateTime.now().add(timeout);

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

  final streamed = await client.send(initial).timeout(firstRemaining);
  final status = streamed.statusCode;

  if (status == 301 || status == 302 || status == 303) {
    final location = streamed.headers['location'];

    await streamed.stream.drain<void>();

    if (location == null || location.isEmpty) {
      throw Exception('Redirect without location (HTTP $status).');
    }

    final secondRemaining = remaining();

    if (secondRemaining <= Duration.zero) {
      throw TimeoutException('Redirect request timed out.');
    }

    // Google Apps Script may redirect to its response host.
    // This follows the redirect as GET, matching the existing
    // behaviour used by the devotional and POST requests.
    final followRequest =
        http.Request('GET', initial.url.resolve(location));

    followRequest.followRedirects = false;
    followRequest.headers['Accept'] = 'application/json';

    if (userAgent != null) {
      followRequest.headers['User-Agent'] = userAgent;
    }

    final followStreamed =
        await client.send(followRequest).timeout(secondRemaining);

    return collectResponse(followStreamed);
  }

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
    final bytes = List<int>.generate(12, (_) => rng.nextInt(256));

    final hex = bytes
        .map((b) => b.toRadixString(16).padLeft(2, '0'))
        .join();

    final id = 'viewer-$hex@graceway.com';

    await prefs.setString(_deviceIdKey, id);

    return id;
  } catch (_) {
    final rng = Random();
    return 'viewer-${rng.nextInt(1 << 32)}@graceway.com';
  }
}

// ============================================================
// REGISTRATION API
// ============================================================

Future<Map<String, dynamic>> _registerWithAppsScript({
  required String fullName,
  required String whatsappNumber,
  required String deviceId,
}) async {
  final client = http.Client();

  try {
    final request = http.Request('POST', Uri.parse(kScriptUrl));

    request.headers['Accept'] = 'application/json';
    request.headers['User-Agent'] = _userAgent;

    request.bodyFields = {
      'type': 'register_user',
      'fullName': fullName.trim(),
      'whatsappNumber': whatsappNumber.trim(),
      'deviceId': deviceId,
    };

    final response = await _sendAndFollowRedirects(
      client: client,
      initial: request,
      timeout: const Duration(seconds: 25),
      userAgent: _userAgent,
      deadline: DateTime.now().add(const Duration(seconds: 25)),
    );

    if (response.statusCode != 200) {
      throw Exception(
        'Registration server error: HTTP ${response.statusCode}',
      );
    }

    final decoded = jsonDecode(response.body);

    if (decoded is! Map<String, dynamic>) {
      throw Exception('Invalid registration response.');
    }

    return decoded;
  } finally {
    client.close();
  }
}

// ============================================================
// USER ACTIVITY UPDATE
// ============================================================

Future<void> _updateRegisteredUserActivity({
  required String userId,
  required String deviceId,
}) async {
  final client = http.Client();

  try {
    final request = http.Request('POST', Uri.parse(kScriptUrl));

    request.headers['Accept'] = 'application/json';
    request.headers['User-Agent'] = _userAgent;

    request.bodyFields = {
      'type': 'update_user_activity',
      'userId': userId,
      'deviceId': deviceId,
    };

    final response = await _sendAndFollowRedirects(
      client: client,
      initial: request,
      timeout: const Duration(seconds: 15),
      userAgent: _userAgent,
      deadline: DateTime.now().add(const Duration(seconds: 15)),
    );

    if (response.statusCode != 200) {
      debugPrint(
        'User activity update failed: HTTP ${response.statusCode}',
      );
    } else {
      debugPrint('Graceway user activity updated.');
    }
  } catch (e) {
    // An activity failure must never block app startup.
    debugPrint('User activity update error: $e');
  } finally {
    client.close();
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
      fit: BoxFit.contain,
      errorBuilder: (_, __, ___) => Icon(
        Icons.church,
        size: height * 0.6,
        color: kGold,
      ),
    );
  }
}

// ============================================================
// PASTOR AVATAR
// ============================================================

class PastorAvatar extends StatelessWidget {
  final double radius;

  const PastorAvatar({
    super.key,
    this.radius = 40,
  });

  @override
  Widget build(BuildContext context) {
    return ClipOval(
      child: Container(
        width: radius * 2,
        height: radius * 2,
        color: const Color(0x33C9A24B),
        child: Image.asset(
          'assets/pastor.png',
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => Icon(
            Icons.person,
            size: radius * 1.2,
            color: kGold,
          ),
        ),
      ),
    );
  }
}

// ============================================================
// REGISTRATION SCREEN
// Full Name + WhatsApp Number
// No OTP
// ============================================================

class RegistrationPage extends StatefulWidget {
  const RegistrationPage({super.key});

  @override
  State<RegistrationPage> createState() => _RegistrationPageState();
}

class _RegistrationPageState extends State<RegistrationPage> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();

  bool _submitting = false;

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  String? _validatePhone(String? value) {
    final phone = (value ?? '').trim();

    if (!phone.startsWith('+')) {
      return 'Include your country code, e.g. +234.';
    }

    final digits = phone.substring(1);

    if (!RegExp(r'^[0-9]{8,15}$').hasMatch(digits)) {
      return 'Enter a valid international number.';
    }

    return null;
  }

  Future<void> _register() async {
    if (_submitting) return;

    if (!_formKey.currentState!.validate()) return;

    setState(() => _submitting = true);

    try {
      final deviceId = await _getOrCreateDeviceId();

      final result = await _registerWithAppsScript(
        fullName: _nameController.text.trim(),
        whatsappNumber: _phoneController.text.trim(),
        deviceId: deviceId,
      );

      if (!mounted) return;

      if (result['status']?.toString().toLowerCase() != 'success') {
        throw Exception(
          result['message']?.toString() ?? 'Registration failed.',
        );
      }

      final userId = result['userId']?.toString() ?? '';

      if (userId.isEmpty) {
        throw Exception(
          'The server did not return a User ID. '
          'Check the Apps Script registration response.',
        );
      }

      final prefs = await SharedPreferences.getInstance();

      await prefs.setString(_userIdKey, userId);
      await prefs.setString(
        _userNameKey,
        _nameController.text.trim(),
      );
      await prefs.setString(
        _userPhoneKey,
        _phoneController.text.trim(),
      );

      // Update activity, but do not make successful registration
      // depend on this secondary request.
      unawaited(
        _updateRegisteredUserActivity(
          userId: userId,
          deviceId: deviceId,
        ),
      );

      if (!mounted) return;

      Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (_) => const HomeShell(),
        ),
      );
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            e.toString().replaceFirst('Exception: ', ''),
          ),
          backgroundColor: Colors.red.shade700,
          duration: const Duration(seconds: 5),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _submitting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kBg,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Form(
              key: _formKey,
              child: Column(
                children: [
                  const LogoImage(height: 115),
                  const SizedBox(height: 22),
                  const Text(
                    'Welcome to Graceway',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: kBlue,
                      fontSize: 25,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Healing for the broken. Grace for the journey.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Colors.black54,
                      fontSize: 14,
                    ),
                  ),
                  const SizedBox(height: 30),
                  Card(
                    elevation: 2,
                    color: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Text(
                            'Create your account',
                            style: TextStyle(
                              color: kBlue,
                              fontSize: 19,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 8),
                          const Text(
                            'Enter your name and WhatsApp number '
                            'to get started.',
                            style: TextStyle(
                              color: Colors.black54,
                              height: 1.5,
                            ),
                          ),
                          const SizedBox(height: 22),
                          TextFormField(
                            controller: _nameController,
                            textCapitalization:
                                TextCapitalization.words,
                            keyboardType: TextInputType.name,
                            textInputAction: TextInputAction.next,
                            decoration: InputDecoration(
                              labelText: 'Full Name',
                              hintText: 'Enter your full name',
                              prefixIcon: const Icon(
                                Icons.person_outline,
                                color: kBlue,
                              ),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            validator: (value) {
                              if (value == null ||
                                  value.trim().length < 2) {
                                return 'Please enter your full name.';
                              }
                              return null;
                            },
                          ),
                          const SizedBox(height: 18),
                          TextFormField(
                            controller: _phoneController,
                            keyboardType: TextInputType.phone,
                            textInputAction: TextInputAction.done,
                            decoration: InputDecoration(
                              labelText: 'WhatsApp Number',
                              hintText: '+2348012345678',
                              prefixIcon: const Icon(
                                Icons.phone_android,
                                color: kBlue,
                              ),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            validator: _validatePhone,
                            onFieldSubmitted: (_) => _register(),
                          ),
                          const SizedBox(height: 24),
                          SizedBox(
                            height: 52,
                            child: FilledButton.icon(
                              onPressed:
                                  _submitting ? null : _register,
                              style: FilledButton.styleFrom(
                                backgroundColor: kBlue,
                                foregroundColor: Colors.white,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              icon: _submitting
                                  ? const SizedBox(
                                      height: 19,
                                      width: 19,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: Colors.white,
                                      ),
                                    )
                                  : const Icon(Icons.arrow_forward),
                              label: Text(
                                _submitting
                                    ? 'Creating account...'
                                    : 'Continue',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 16,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  const Text(
                    'Your details help us maintain your Graceway '
                    'account and reading progress. No verification '
                    'code is required.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Colors.black54,
                      fontSize: 12,
                      height: 1.5,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ============================================================
// SPLASH SCREEN
// Existing registered users go to Home.
// New users go to Registration.
// ============================================================

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  @override
  void initState() {
    super.initState();
    _openNextScreen();
  }

  Future<void> _openNextScreen() async {
    await Future<void>.delayed(const Duration(seconds: 2));

    if (!mounted) return;

    try {
      final prefs = await SharedPreferences.getInstance();
      final userId = prefs.getString(_userIdKey);
      final deviceId = await _getOrCreateDeviceId();

      if (!mounted) return;

      if (userId != null && userId.trim().isNotEmpty) {
        unawaited(
          _updateRegisteredUserActivity(
            userId: userId,
            deviceId: deviceId,
          ),
        );

        Navigator.of(context).pushReplacement(
          MaterialPageRoute(
            builder: (_) => const HomeShell(),
          ),
        );
      } else {
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(
            builder: (_) => const RegistrationPage(),
          ),
        );
      }
    } catch (e) {
      debugPrint('Startup error: $e');

      if (!mounted) return;

      Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (_) => const RegistrationPage(),
        ),
      );
    }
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
      MaterialPageRoute(builder: (_) => page),
    );
  }

  void _openGivePage() => _navigate(const GivePage());

  void _openRadioRooms() => _navigate(const RadioRoomsPage());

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
              children: List.generate(3, (index) {
                if (index == _index) {
                  return _pageFor(index);
                }

                return _pages[index] ?? const SizedBox.shrink();
              }),
            ),
          ),
          const MiniPlayer(),
        ],
      ),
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
  // Streak + video generation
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
        throw Exception('Server HTTP ${response.statusCode}');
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

          final streakValue = data['streak'];

          if (data['status'] == 'success' ||
              streakValue != null) {
            final parsed =
                int.tryParse(streakValue?.toString() ?? '0') ?? 0;

            setState(() {
              _currentStreak = parsed;
            });

            return;
          }
        } catch (e) {
          debugPrint('Streak attempt $attempt error: $e');
        }

        if (attempt < 2) {
          const delay = Duration(seconds: 1);
          final beforeDelay = deadline.difference(DateTime.now());

          if (beforeDelay > delay) {
            await Future<void>.delayed(delay);
          }
        }
      }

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
  // STRICT DEVOTIONAL VALIDATION
  // ============================================================

  bool _isValidDevotional(Map<String, dynamic>? decoded) {
    if (decoded == null) return false;

    final status = decoded['status']?.toString().toLowerCase();

    if (status != null && status != 'success') {
      return false;
    }

    if (decoded['found'] == false) {
      return false;
    }

    final title = (decoded['title'] ?? '').toString().trim();
    final message = (decoded['message'] ?? '').toString().trim();
    final verse = (decoded['verse'] ?? '').toString().trim();

    final lowerMessage = message.toLowerCase();

    if (lowerMessage.contains('unknown request type') ||
        lowerMessage.contains('invalid action') ||
        lowerMessage.contains('script function not found')) {
      return false;
    }

    return title.isNotEmpty &&
        (message.isNotEmpty || verse.isNotEmpty);
  }

  Map<String, dynamic>? _tryParseDevotional(String rawBody) {
    final body = rawBody.trim();

    if (!body.startsWith('{')) return null;

    try {
      final decoded = jsonDecode(body);

      if (decoded is! Map<String, dynamic>) {
        return null;
      }

      if (!_isValidDevotional(decoded)) {
        debugPrint('Devotional rejected by validator.');
        return null;
      }

      return decoded;
    } catch (e) {
      debugPrint('Devotional JSON parse error: $e');
      return null;
    }
  }

  // ============================================================
  // DAILY DEVOTIONAL REQUEST
  // GET ONLY
  // ============================================================

  Future<http.Response?> _requestDevotional({
    required http.Client client,
    required DateTime deadline,
  }) async {
    final uri = Uri.parse(kScriptUrl).replace(
      queryParameters: {
        'action': 'get_devotional',
      },
    );

    final request = http.Request('GET', uri);

    request.followRedirects = false;
    request.headers['Accept'] = 'application/json';
    request.headers['User-Agent'] = _userAgent;

    final remaining = deadline.difference(DateTime.now());

    final perAttempt = remaining < _devotionalPerAttempt
        ? remaining
        : _devotionalPerAttempt;

    if (perAttempt <= Duration.zero) {
      return null;
    }

    return _sendAndFollowRedirects(
      client: client,
      initial: request,
      timeout: perAttempt,
      userAgent: _userAgent,
      deadline: deadline,
    );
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

    final deadline = DateTime.now().add(_devotionalTotalBudget);
    final client = http.Client();

    try {
      for (var attempt = 1;
          attempt <= 3 && loaded == null;
          attempt++) {
        if (deadline.difference(DateTime.now()) <=
            Duration.zero) {
          debugPrint('Devotional deadline exceeded.');
          break;
        }

        try {
          debugPrint(
            'Daily Grace devotional GET attempt $attempt',
          );

          final response = await _requestDevotional(
            client: client,
            deadline: deadline,
          );

          if (response == null) {
            debugPrint(
              'Daily Grace: request deadline reached.',
            );
          } else if (response.statusCode == 200) {
            final parsed = _tryParseDevotional(response.body);

            if (parsed != null) {
              loaded = parsed;
              debugPrint(
                'Daily Grace devotional loaded successfully.',
              );
              break;
            }

            final snippet = response.body.trim();

            debugPrint(
              'Devotional invalid JSON '
              '(${response.statusCode}): '
              '${snippet.length > 160
                  ? snippet.substring(0, 160)
                  : snippet}',
            );
          } else {
            debugPrint(
              'Devotional HTTP ${response.statusCode}: '
              '${response.body.length > 120
                  ? response.body.substring(0, 120)
                  : response.body}',
            );
          }
        } catch (e) {
          debugPrint('Devotional attempt $attempt error: $e');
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

    if (!mounted) {
      _fetching = false;
      return;
    }

    if (loaded != null) {
      await _cacheDevotional(loaded);

      _fetching = false;

      if (!mounted) return;

      _applyDevotional(loaded);
      return;
    }

    final cached = await _readCachedDevotional();

    _fetching = false;

    if (!mounted) return;

    _applyDevotional(
      cached ?? _fallbackDevotional(),
    );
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
    } catch (_) {}
  }

  Future<Map<String, dynamic>?> _readCachedDevotional() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final cached = prefs.getString(_devotionalCacheKey);

      if (cached == null || cached.isEmpty) {
        return null;
      }

      final decoded = jsonDecode(cached);

      if (decoded is Map<String, dynamic> &&
          _isValidDevotional(decoded)) {
        return decoded;
      }

      debugPrint('Discarding invalid cached devotional.');

      await prefs.remove(_devotionalCacheKey);

      return null;
    } catch (_) {
      return null;
    }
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
          'Jesus, help me to abide in You today. Let Your life flow '
          'through me to produce good fruit. Amen.',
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

      say(context, 'Could not copy — please copy manually.');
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
    } catch (_) {}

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
    } catch (_) {}

    await _copyAndConfirm(
      _installUrl,
      'App link copied.',
    );
  }

  // ============================================================
  // NAVIGATION
  // ============================================================

  void _open(Widget page) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => page),
    );
  }

  void _openReadingPlan() => _open(const ReadingPlanPage());

  void _openToolkit() => _open(const GraceToolkitPage());

  void _openRadioRooms() => _open(const RadioRoomsPage());

  void _openMediaLibrary() => _open(const MediaLibraryPage());

  void _openGracePlay() => _open(const GracePlayPage());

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

    if (streak == null) return 'Checking your progress…';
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
  // DAILY GRACE DEVOTIONAL SECTION
  // ============================================================

  Widget _buildDevotionalSection() {
    return Container(
      margin: const EdgeInsets.only(bottom: 20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: kBlue.withValues(alpha: 0.04),
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(16),
              ),
            ),
            child: const Row(
              children: [
                PastorAvatar(radius: 28),
                SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Michael Owowa',
                        style: TextStyle(
                          color: kBlue,
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      SizedBox(height: 2),
                      Text(
                        'Healing for the broken. Grace for the journey.',
                        style: TextStyle(
                          color: Colors.black54,
                          fontStyle: FontStyle.italic,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1, thickness: 1),
          Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _title,
                  style: const TextStyle(
                    color: kBlue,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 14),
                if (_verse.isNotEmpty) ...[
                  Text(
                    _verse,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      color: kGold,
                      fontSize: 15,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 10),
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
                      color: Colors.black87,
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
                        color: Colors.black87,
                      ),
                    ),
                  ],
                  const Divider(height: 32),
                  Wrap(
                    alignment: WrapAlignment.spaceEvenly,
                    spacing: 8,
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
        ],
      ),
    );
  }

  // ============================================================
  // FEATURE CARD
  // ============================================================

  Widget _featureCard({
    required IconData icon,
    required String title,
    required String subtitle,
    required IconData buttonIcon,
    required String buttonLabel,
    required VoidCallback onTap,
    String? body,
    String? thumbnail,
  }) {
    return Card(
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
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  if (thumbnail != null)
                    ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Image.asset(
                        thumbnail,
                        width: 92,
                        height: 92,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => Icon(
                          icon,
                          color: kBlue,
                          size: 50,
                        ),
                      ),
                    )
                  else
                    CircleAvatar(
                      radius: 25,
                      backgroundColor: kBlue,
                      child: Icon(
                        icon,
                        color: kGold,
                        size: 28,
                      ),
                    ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: const TextStyle(
                            color: kBlue,
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          subtitle,
                          style: const TextStyle(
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
              if (body != null) ...[
                Text(
                  body,
                  style: const TextStyle(
                    height: 1.5,
                    color: Colors.black87,
                  ),
                ),
                const SizedBox(height: 14),
              ],
              Align(
                alignment: Alignment.centerRight,
                child: FilledButton.icon(
                  onPressed: onTap,
                  style: FilledButton.styleFrom(
                    backgroundColor: kBlue,
                    foregroundColor: Colors.white,
                    side: const BorderSide(color: kGold),
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                    ),
                    textStyle: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  icon: Icon(
                    buttonIcon,
                    size: 18,
                    color: kGold,
                  ),
                  label: Text(buttonLabel),
                ),
              ),
            ],
          ),
        ),
      ),
    );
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
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 120),
          children: [
            // READING STREAK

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

            // MINISTRY LOGO

            const Center(
              child: LogoImage(height: 80),
            ),

            const SizedBox(height: 20),

            // RELATIONSHIP SERIES

            _featureCard(
              icon: Icons.favorite_outline,
              title: 'Relationship Series',
              subtitle: 'Messages on love, marriage and family',
              buttonIcon: Icons.play_circle_outline,
              buttonLabel: 'Listen',
              onTap: _openMediaLibrary,
              thumbnail: 'assets/relationship_series.png',
            ),

            // GRACE PLAY

            _featureCard(
              icon: Icons.headphones,
              title: 'Grace Play',
              subtitle: 'Listen to Daily Grace anywhere',
              buttonIcon: Icons.play_arrow_rounded,
              buttonLabel: 'Play Today',
              thumbnail: 'assets/grace_play.png',
              onTap: _openGracePlay,
            ),

            // GRACEWAY RADIO

            _featureCard(
              icon: Icons.mic_none_rounded,
              title: 'Graceway Radio — Open Line',
              subtitle: 'Audio-only live prayer & fellowship.',
              body: 'Start or join a live audio room for morning '
                  'prayer, Bible study, or fellowship. The host '
                  'speaks; listeners raise a hand to ask to speak.',
              buttonIcon: Icons.radio_rounded,
              buttonLabel: 'Join Room',
              thumbnail: 'assets/open_line.png',
              onTap: _openRadioRooms,
            ),

            // GRACE TOOLKIT

            _featureCard(
              icon: Icons.work_outline,
              title: 'Grace Toolkit',
              subtitle: 'Practical help for your next step.',
              buttonIcon: Icons.arrow_forward,
              buttonLabel: 'Explore',
              thumbnail: 'assets/grace_toolkit.png',
              onTap: _openToolkit,
            ),

            // DAILY GRACE

            _buildDevotionalSection(),

            const SizedBox(height: 16),

            // SEND TO A FRIEND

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
                        const ClipboardData(text: accNumber),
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
