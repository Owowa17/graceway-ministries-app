
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

import 'helpers.dart';
import 'community.dart';
import 'health_tips.dart';
import 'live.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const GracewayApp());
}

// =====================================================
// GRACEWAY APPLICATION
// =====================================================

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

// =====================================================
// LOGO
// =====================================================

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
      errorBuilder: (_, __, ___) {
        return Icon(
          Icons.church,
          size: height * 0.6,
          color: kGold,
        );
      },
    );
  }
}

// =====================================================
// SPLASH SCREEN
// =====================================================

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

// =====================================================
// MAIN NAVIGATION
// =====================================================

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;

  static const List<String> _titles = [
    'Home',
    'Sermons',
    'Events',
    'Give',
    'Community',
  ];

  static const List<Widget> _pages = [
    HomePage(),
    SermonsPage(),
    EventsPage(),
    GivePage(),
    CommunityPage(),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_titles[_index]),
      ),
      body: IndexedStack(
        index: _index,
        children: _pages,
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
            icon: Icon(Icons.play_circle_outline),
            selectedIcon: Icon(Icons.play_circle),
            label: 'Sermons',
          ),
          NavigationDestination(
            icon: Icon(Icons.event_outlined),
            selectedIcon: Icon(Icons.event),
            label: 'Events',
          ),
          NavigationDestination(
            icon: Icon(Icons.volunteer_activism_outlined),
            selectedIcon: Icon(Icons.volunteer_activism),
            label: 'Give',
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

// =====================================================
// HOME PAGE
// =====================================================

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

  @override
  void initState() {
    super.initState();
    _fetchDevotional();
  }

  // ===================================================
  // FETCH DAILY DEVOTIONAL
  // ===================================================

  Future<void> _fetchDevotional() async {
    if (!mounted) return;

    setState(() {
      _loading = true;
    });

    try {
      final response = await http
          .get(
            Uri.parse('$kScriptUrl?action=get_devotional'),
          )
          .timeout(const Duration(seconds: 15));

      if (!mounted) return;

      if (response.statusCode != 200) {
        setState(() {
          _message = 'Unable to load devotional. Please try again.';
        });
        return;
      }

      final decoded = jsonDecode(response.body);

      if (decoded is! Map || decoded['status'] != 'success') {
        setState(() {
          _message = 'No devotional is currently available.';
        });
        return;
      }

      setState(() {
        _title = decoded['title']?.toString() ?? 'Daily Grace';
        _verse = decoded['verse']?.toString() ?? '';
        _message =
            decoded['message']?.toString() ?? 'No message today.';
        _prayer = decoded['prayer']?.toString() ?? '';
      });
    } catch (error) {
      if (!mounted) return;

      setState(() {
        _message =
            'Could not load devotional. Please check your internet connection.';
      });
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
        });
      }
    }
  }

  // ===================================================
  // GENERATE DAILY GRACE SHORT
  // ===================================================

  Future<void> _generateShort() async {
    if (!mounted || _generatingVideo) return;

    setState(() {
      _generatingVideo = true;
    });

    final client = http.Client();

    final videoText = '$_verse\n\n$_message\n\nPrayer: $_prayer';

    void showResult(String message) {
      if (!mounted) return;
      say(context, message);
    }

    try {
      final request = http.Request(
        'POST',
        Uri.parse(kScriptUrl),
      )
        ..followRedirects = false
        ..bodyFields = {
          'type': 'generate_video',
          'title': _title,
          'text': videoText,
        };

      final streamedResponse = await client
          .send(request)
          .timeout(const Duration(seconds: 20));

      http.Response response;

      if (streamedResponse.statusCode >= 300 &&
          streamedResponse.statusCode < 400) {
        final redirectUrl =
            streamedResponse.headers['location'];

        if (redirectUrl == null) {
          showResult(
            'Server redirect did not provide a destination.',
          );
          return;
        }

        final uri = Uri.parse(redirectUrl);

        if (uri.scheme != 'https' && uri.scheme != 'http') {
          showResult('Invalid server redirect destination.');
          return;
        }

        response = await client
            .get(uri)
            .timeout(const Duration(seconds: 20));
      } else {
        response = await http.Response.fromStream(
          streamedResponse,
        );
      }

      if (!mounted) return;

      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);

        if (decoded is Map && decoded['status'] == 'success') {
          showResult(
            'Video queued! The bot will process it shortly.',
          );
        } else {
          final serverMessage = decoded is Map
              ? decoded['message']?.toString() ?? 'Unknown error'
              : 'Invalid server response';

          showResult('Server error: $serverMessage');
        }
      } else {
        showResult(
          'Video request failed: HTTP ${response.statusCode}',
        );
      }
    } on TimeoutException {
      showResult(
        'Request timed out. Please try again.',
      );
    } catch (error) {
      showResult('Network error: $error');
    } finally {
      client.close();

      if (mounted) {
        setState(() {
          _generatingVideo = false;
        });
      }
    }
  }

  // ===================================================
  // SHARE DEVOTIONAL TEXT
  // ===================================================

  Future<void> _shareDevotional() async {
    final textToShare =
        '$_title\n\n$_verse\n\n$_message\n\nPrayer: $_prayer';

    try {
      await Clipboard.setData(
        ClipboardData(text: textToShare),
      );

      if (!mounted) return;

      say(context, 'Devotional text copied to clipboard!');
    } catch (error) {
      if (!mounted) return;

      say(context, 'Unable to copy devotional text.');
    }
  }

  // ===================================================
  // OPEN GRACEWAY RADIO
  // ===================================================

  void _openRadio() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => const LivePage(),
      ),
    );
  }

  // ===================================================
  // HOME PAGE UI
  // ===================================================

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: RefreshIndicator(
        onRefresh: _fetchDevotional,
        color: kBlue,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          children: [
            const Center(
              child: LogoImage(height: 100),
            ),

            const SizedBox(height: 16),

            Center(
              child: CircleAvatar(
                radius: 50,
                backgroundColor: kGold.withValues(alpha: 0.2),
                backgroundImage: const AssetImage(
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

            // DAILY GRACE CARD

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
                        Flexible(
                          child: TextButton.icon(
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
                        ),

                        Flexible(
                          child: TextButton.icon(
                            onPressed: _shareDevotional,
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
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),

            const SizedBox(height: 16),

            // =========================================
            // GRACEWAY RADIO CARD
            // =========================================

            GestureDetector(
              onTap: _openRadio,
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [
                      kBlue,
                      Color(0xFF1E4A9C),
                    ],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: [
                    BoxShadow(
                      color: kBlue.withValues(alpha: 0.3),
                      blurRadius: 10,
                      offset: const Offset(0, 5),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.2),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.radio,
                        color: kGold,
                        size: 30,
                      ),
                    ),

                    const SizedBox(width: 16),

                    const Expanded(
                      child: Column(
                        crossAxisAlignment:
                            CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(
                                Icons.radio,
                                color: kGold,
                                size: 13,
                              ),
                              SizedBox(width: 6),
                              Text(
                                'GRACEWAY RADIO',
                                style: TextStyle(
                                  color: Colors.white70,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 11,
                                ),
                              ),
                            ],
                          ),

                          SizedBox(height: 4),

                          Text(
                            'Graceway Radio',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                            ),
                          ),

                          Text(
                            'Tap to listen to worship & prayer',
                            style: TextStyle(
                              color: Colors.white70,
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                    ),

                    const Icon(
                      Icons.play_circle_fill,
                      color: kGold,
                      size: 36,
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 16),

            // HEALTH TIPS

            const HealthTipCard(),

            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }
}

// =====================================================
// SERMONS PAGE
// =====================================================

class SermonsPage extends StatelessWidget {
  const SermonsPage({super.key});

  static const List<List<String>> _sermons = [
    ['Grace That Restores', 'Sunday Service'],
    ['Walking in Healing', 'Midweek Service'],
    ['Faith for the Journey', 'Sunday Service'],
  ];

  @override
  Widget build(BuildContext context) {
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: _sermons.length,
      separatorBuilder: (_, __) =>
          const SizedBox(height: 10),
      itemBuilder: (context, index) {
        return Card(
          color: Colors.white,
          elevation: 0,
          child: ListTile(
            leading: const CircleAvatar(
              backgroundColor: kBlue,
              child: Icon(
                Icons.play_arrow,
                color: Colors.white,
              ),
            ),
            title: Text(
              _sermons[index][0],
              style: const TextStyle(
                fontWeight: FontWeight.w600,
              ),
            ),
            subtitle: Text(_sermons[index][1]),
            trailing: const Icon(
              Icons.download_outlined,
              color: kGold,
            ),
            onTap: () {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text(
                    'Audio and video playback coming soon',
                  ),
                ),
              );
            },
          ),
        );
      },
    );
  }
}

// =====================================================
// EVENTS PAGE
// =====================================================

class EventsPage extends StatelessWidget {
  const EventsPage({super.key});

  static const List<List<String>> _events = [
    ['Sunday Worship Service', 'Every Sunday, 9:00 AM'],
    ['Midweek Prayer Meeting', 'Every Wednesday, 6:00 PM'],
    ['Healing Night', 'Last Friday of the month, 7:00 PM'],
  ];

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        for (final event in _events)
          SectionCard(
            title: event[0],
            child: Row(
              children: [
                const Icon(
                  Icons.schedule,
                  size: 18,
                  color: kGold,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(event[1]),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

// =====================================================
// GIVE PAGE
// =====================================================

class GivePage extends StatelessWidget {
  const GivePage({super.key});

  static const String accNumber = '6011920596';

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const SectionCard(
          title: 'Give with a cheerful heart',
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
                onPressed: () async {
                  try {
                    await Clipboard.setData(
                      const ClipboardData(text: accNumber),
                    );

                    if (!context.mounted) return;

                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text(
                          'Account number copied',
                        ),
                      ),
                    );
                  } catch (error) {
                    if (!context.mounted) return;

                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text(
                          'Unable to copy account number',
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
    );
  }
}
