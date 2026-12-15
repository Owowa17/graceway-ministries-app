import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

import 'helpers.dart';
import 'community.dart';
import 'live.dart';
import 'ai_prayer.dart';
import 'reading_plan.dart';
import 'find_help.dart';

void main() => runApp(const GracewayApp());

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

// ==========================================
// LOGO
// ==========================================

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

// ==========================================
// SPLASH SCREEN
// ==========================================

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

    _timer = Timer(const Duration(seconds: 2), () {
      if (!mounted) return;

      Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (_) => const HomeShell(),
        ),
      );
    });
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

// ==========================================
// HOME SHELL: 3 TABS + ACTIONS
// ==========================================

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;

  static const _titles = [
    'Home',
    'Graceway Radio',
    'Community',
  ];

  // Safe whether LivePage/CommunityPage have const constructors or not.
  late final List<Widget> _pages = [
    const HomePage(),
    LivePage(),
    CommunityPage(),
  ];

  void _openGivePage() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => const GivePage(),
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_titles[_index]),
        actions: [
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

      body: IndexedStack(
        index: _index,
        children: _pages,
      ),

      floatingActionButton: _index == 0
          ? FloatingActionButton(
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const AiPrayerPage(),
                  ),
                );
              },
              backgroundColor: kGold,
              foregroundColor: kBlue,
              mini: true,
              tooltip: 'Pray Now',
              child: const Icon(
                Icons.mic,
                size: 24,
              ),
            )
          : null,

      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        indicatorColor: kGold.withValues(alpha: 0.35),
        onDestinationSelected: (i) {
          setState(() => _index = i);
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            label: 'Home',
          ),
          NavigationDestination(
            icon: Icon(Icons.radio_outlined),
            label: 'Radio',
          ),
          NavigationDestination(
            icon: Icon(Icons.people_outline),
            label: 'Community',
          ),
        ],
      ),
    );
  }
}

// ==========================================
// HOME PAGE
// ==========================================

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  String _title = 'Daily Grace';
  String _verse = '';
  String _message = 'Loading today\'s devotional...';
  String _prayer = '';

  bool _loading = true;
  bool _generatingVideo = false;

  int _currentStreak = 0;

  @override
  void initState() {
    super.initState();

    _fetchDevotional();
    _checkStreak();
  }

  // ==========================================
  // HELPER: POST TO APPS SCRIPT (HANDLES 302)
  // ==========================================

  Future<Map<String, dynamic>> _postToScript(
    Map<String, String> fields, {
    Duration timeout = const Duration(seconds: 15),
  }) async {
    final client = http.Client();

    try {
      final request = http.Request(
        'POST',
        Uri.parse(kScriptUrl),
      );

      request.followRedirects = false;
      request.bodyFields = fields;

      final streamedResponse =
          await client.send(request).timeout(timeout);

      if (streamedResponse.statusCode == 302) {
        final redirectUrl =
            streamedResponse.headers['location'];

        // Always drain the streamed response to avoid leaking sockets.
        await streamedResponse.stream.drain<void>();

        if (redirectUrl == null || redirectUrl.isEmpty) {
          throw Exception('Missing redirect location from server.');
        }

        final finalResponse = await http
            .get(Uri.parse(redirectUrl))
            .timeout(timeout);

        if (finalResponse.statusCode != 200) {
          throw Exception(
            'Server returned HTTP ${finalResponse.statusCode}',
          );
        }

        return jsonDecode(finalResponse.body) as Map<String, dynamic>;
      }

      final response =
          await http.Response.fromStream(streamedResponse);

      if (response.statusCode != 200) {
        throw Exception(
          'Server returned HTTP ${response.statusCode}',
        );
      }

      return jsonDecode(response.body) as Map<String, dynamic>;
    } finally {
      client.close();
    }
  }

  // ==========================================
  // CHECK DAILY STREAK
  // ==========================================

  Future<void> _checkStreak() async {
    try {
      final data = await _postToScript(
        {
          'type': 'check_streak',
          'email': 'viewer@graceway.com',
        },
        timeout: const Duration(seconds: 10),
      );

      if (data['status'] == 'success' && mounted) {
        setState(() {
          _currentStreak =
              int.tryParse(data['streak']?.toString() ?? '0') ?? 0;
        });
      }
    } catch (e) {
      debugPrint('Streak error: $e');
    }
  }

  // ==========================================
  // FETCH DAILY DEVOTIONAL
  // ==========================================

  Future<void> _fetchDevotional() async {
    if (mounted) {
      setState(() => _loading = true);
    }

    try {
      final res = await http
          .get(
            Uri.parse('$kScriptUrl?action=get_devotional'),
          )
          .timeout(const Duration(seconds: 15));

      if (!mounted) return;

      if (res.statusCode == 200) {
        final data = jsonDecode(res.body) as Map<String, dynamic>;

        if (data['status'] == 'success') {
          setState(() {
            _title = (data['title'] ?? 'Daily Grace').toString();
            _verse = (data['verse'] ?? '').toString();
            _message =
                (data['message'] ?? 'No message today.').toString();
            _prayer = (data['prayer'] ?? '').toString();
          });
        } else {
          setState(() {
            _message = 'Server Error: ${data['message']}';
          });
        }
      } else {
        setState(() {
          _message = 'HTTP Error: ${res.statusCode}';
        });
      }
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _message =
            'Could not load devotional. Check your internet.';
      });

      debugPrint('Devotional error: $e');
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  // ==========================================
  // GENERATE DEVOTIONAL SHORT VIDEO
  // ==========================================

  Future<void> _generateShort() async {
    if (_generatingVideo) return;

    setState(() => _generatingVideo = true);

    final videoText =
        '$_verse\n\n$_message\n\nPrayer: $_prayer';

    try {
      final data = await _postToScript(
        {
          'type': 'generate_video',
          'title': _title,
          'text': videoText,
        },
        timeout: const Duration(seconds: 20),
      );

      if (!mounted) return;

      if (data['status'] == 'success') {
        say(
          context,
          '✅ Video queued! The bot will process it shortly.',
        );
      } else {
        say(
          context,
          '❌ Server error: ${data['message']}',
        );
      }
    } catch (e) {
      debugPrint('Video generation error: $e');

      if (mounted) {
        say(context, '❌ Network error: $e');
      }
    } finally {
      if (mounted) {
        setState(() => _generatingVideo = false);
      }
    }
  }

  // ==========================================
  // NAVIGATION HELPERS
  // ==========================================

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

  // ==========================================
  // HOME PAGE UI
  // ==========================================

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: RefreshIndicator(
        onRefresh: () async {
          await _fetchDevotional();
          await _checkStreak();
        },
        color: kBlue,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          children: [
            // ==================================
            // DYNAMIC STREAK TRACKER
            // ==================================
            Container(
              padding: const EdgeInsets.all(16),
              margin: const EdgeInsets.only(bottom: 20),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    Colors.orange.shade700,
                    Colors.orange.shade900,
                  ],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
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
                      crossAxisAlignment:
                          CrossAxisAlignment.start,
                      children: [
                        Text(
                          '$_currentStreak Day Streak!',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          _currentStreak >= 7
                              ? 'Amazing! You are building a strong habit.'
                              : 'Keep going to reach your 7-day milestone.',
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
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20),
                      ),
                    ),
                    onPressed: _openReadingPlan,
                    child: const Text('View Plan'),
                  ),
                ],
              ),
            ),

            // ==================================
            // MINISTRY LOGO
            // ==================================
            const Center(
              child: LogoImage(height: 80),
            ),

            const SizedBox(height: 16),

            // ==================================
            // PASTOR IMAGE
            // ==================================
            const Center(
              child: CircleAvatar(
                radius: 40,
                backgroundColor: Color(0x33C9A24B),
                backgroundImage: AssetImage(
                  'assets/pastor.png',
                ),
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

            // ==================================
            // GRACEWAY FIND HELP CARD
            // ==================================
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
                  'Verified plumbers, electricians & artisans in Ikorodu, Ikoyi, Apapa.',
                ),
                trailing: const Icon(
                  Icons.arrow_forward_ios,
                  size: 16,
                ),
                onTap: _openFindHelp,
              ),
            ),

            // ==================================
            // DAILY DEVOTIONAL
            // ==================================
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
                  else ...[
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
                      mainAxisAlignment:
                          MainAxisAlignment.spaceEvenly,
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
                          onPressed: () {
                            final textToShare =
                                '$_title\n\n'
                                '$_verse\n\n'
                                '$_message\n\n'
                                'Prayer: $_prayer';

                            Clipboard.setData(
                              ClipboardData(
                                text: textToShare,
                              ),
                            );

                            say(
                              context,
                              'Devotional text copied to clipboard!',
                            );
                          },
                          icon: const Icon(
                            Icons.share_outlined,
                            color: kBlue,
                          ),
                          label: const Text(
                            'Share Text',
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

            // SPACE FOR FLOATING PRAYER BUTTON
            const SizedBox(height: 100),
          ],
        ),
      ),
    );
  }
}

// ==========================================
// GIVE PAGE
// ==========================================

class GivePage extends StatelessWidget {
  const GivePage({super.key});

  static const accNumber = '6011920596';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kBg,
      appBar: AppBar(
        title: const Text('Give with a Cheerful Heart'),
        backgroundColor: kBlue,
        foregroundColor: Colors.white,
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          SectionCard(
            title: 'Support the Ministry',
            child: const Text(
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
                  'Approved Temporary Account For The Ministries: Micheal Owowa',
                ),
                const Text(
                  'Account Number: 6011920596',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: () {
                    Clipboard.setData(
                      const ClipboardData(
                        text: accNumber,
                      ),
                    );

                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text(
                          'Account number copied',
                        ),
                      ),
                    );
                  },
                  icon: const Icon(
                    Icons.copy,
                    size: 18,
                  ),
                  label: const Text(
                    'Copy account number',
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
