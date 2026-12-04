import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'helpers.dart';
import 'community.dart';
import 'health_tips.dart';
import 'live.dart'; // ✅ Imports the new Live Radio page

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

class LogoImage extends StatelessWidget {
  final double height;
  final String file;
  const LogoImage({super.key, this.height = 120, this.file = 'icon.png'});

  @override
  Widget build(BuildContext context) {
    return Image.asset(
      'assets/$file',
      height: height,
      errorBuilder: (_, __, ___) =>
          Icon(Icons.church, size: height * 0.6, color: kGold),
    );
  }
}

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});
  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  @override
  void initState() {
    super.initState();
    Future.delayed(const Duration(seconds: 2), () {
      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (_) => const HomeShell()),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      backgroundColor: Colors.white,
      body: Center(child: LogoImage(height: 220)),
    );
  }
}

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});
  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;

  static const _titles = ['Home', 'Sermons', 'Events', 'Give', 'Community'];
  final _pages = const [
    HomePage(),
    SermonsPage(),
    EventsPage(),
    GivePage(),
    CommunityPage(),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(_titles[_index])),
      body: _pages[_index],
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        indicatorColor: kGold.withValues(alpha: 0.35),
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home_outlined), label: 'Home'),
          NavigationDestination(icon: Icon(Icons.play_circle_outline), label: 'Sermons'),
          NavigationDestination(icon: Icon(Icons.event_outlined), label: 'Events'),
          NavigationDestination(icon: Icon(Icons.volunteer_activism_outlined), label: 'Give'),
          NavigationDestination(icon: Icon(Icons.people_outline), label: 'Community'),
        ],
      ),
    );
  }
}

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

  Future<void> _fetchDevotional() async {
    setState(() => _loading = true);
    try {
      final res = await http.get(Uri.parse('$kScriptUrl?action=get_devotional'))
          .timeout(const Duration(seconds: 15));
      
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        if (data['status'] == 'success') {
          setState(() {
            _title = data['title'] ?? 'Daily Grace';
            _verse = data['verse'] ?? '';
            _message = data['message'] ?? 'No message today.';
            _prayer = data['prayer'] ?? '';
          });
        }
      }
    } catch (e) {
      setState(() => _message = 'Could not load devotional. Check your internet.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _generateShort() async {
    setState(() => _generatingVideo = true);
    final videoText = '$_verse\n\n$_message\n\nPrayer: $_prayer';
    final client = http.Client();

    try {
      final request = http.Request('POST', Uri.parse(kScriptUrl));
      request.followRedirects = false; 
      request.bodyFields = {
        'type': 'generate_video',
        'title': _title,
        'text': videoText,
      };

      final streamedResponse = await client.send(request).timeout(const Duration(seconds: 20));

      if (streamedResponse.statusCode == 302) {
        final redirectUrl = streamedResponse.headers['location'];
        if (redirectUrl != null) {
          final finalResponse = await http.get(Uri.parse(redirectUrl));
          if (finalResponse.statusCode == 200) {
            final data = jsonDecode(finalResponse.body);
            if (data['status'] == 'success') {
              say(context, '✅ Video queued! The bot will process it shortly.');
            } else {
              say(context, '❌ Server error: ${data['message']}');
            }
          }
        }
      } else if (streamedResponse.statusCode == 200) {
        final response = await http.Response.fromStream(streamedResponse);
        final data = jsonDecode(response.body);
        if (data['status'] == 'success') {
          say(context, '✅ Video queued! The bot will process it shortly.');
        } else {
          say(context, '❌ Server error: ${data['message']}');
        }
      }
    } catch (e) {
      say(context, '❌ Network error: $e');
    } finally {
      client.close();
      if (mounted) setState(() => _generatingVideo = false);
    }
  }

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
            const Center(child: LogoImage(height: 100)), 
            const SizedBox(height: 16),
            
            Center(
              child: CircleAvatar(
                radius: 50,
                backgroundColor: kGold.withValues(alpha: 0.2),
                backgroundImage: const AssetImage('assets/pastor.png'),
              ),
            ),
            const SizedBox(height: 12),
            const Center(
              child: Text(
                'Michael Owowa',
                style: TextStyle(color: kBlue, fontSize: 18, fontWeight: FontWeight.bold),
              ),
            ),
            const Center(
              child: Text(
                'Healing for the broken. Grace for the journey.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.black54, fontStyle: FontStyle.italic, fontSize: 14),
              ),
            ),
            const SizedBox(height: 24),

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
                    const Center(child: Padding(
                      padding: EdgeInsets.all(16.0),
                      child: CircularProgressIndicator(color: kGold),
                    ))
                  else ...[
                    Text(
                      _message,
                      style: const TextStyle(fontSize: 15, height: 1.5),
                    ),
                    if (_prayer.isNotEmpty) ...[
                      const SizedBox(height: 16),
                      const Text(
                        'Prayer',
                        style: TextStyle(fontWeight: FontWeight.bold, color: kBlue, fontSize: 15),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        _prayer,
                        style: const TextStyle(fontSize: 15, height: 1.5, fontStyle: FontStyle.italic),
                      ),
                    ],
                    const Divider(height: 32),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        TextButton.icon(
                          onPressed: _generatingVideo ? null : _generateShort,
                          icon: _generatingVideo 
                              ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: kBlue))
                              : const Icon(Icons.videocam_outlined, color: kBlue),
                          label: Text(
                            _generatingVideo ? 'Queueing...' : 'Create Short',
                            style: const TextStyle(color: kBlue, fontWeight: FontWeight.bold),
                          ),
                        ),
                        TextButton.icon(
                          onPressed: () {
                            final textToShare = '$_title\n\n$_verse\n\n$_message\n\nPrayer: $_prayer';
                            Clipboard.setData(ClipboardData(text: textToShare));
                            say(context, 'Devotional text copied to clipboard!');
                          },
                          icon: const Icon(Icons.share_outlined, color: kBlue),
                          label: const Text(
                            'Share Text',
                            style: TextStyle(color: kBlue, fontWeight: FontWeight.bold),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),

            const SizedBox(height: 8), 

            // ✅ NEW: Graceway Live Radio Card
            GestureDetector(
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (context) => const LivePage()),
                );
              },
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [kBlue, Color(0xFF1E4A9C)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: [
                    BoxShadow(
                      color: kBlue.withValues(alpha: 0.3),
                      blurRadius: 10,
                      offset: const Offset(0, 5),
                    )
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
                      child: const Icon(Icons.radio, color: kGold, size: 30),
                    ),
                    const SizedBox(width: 16),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(Icons.circle, color: Colors.red, size: 10),
                              SizedBox(width: 6),
                              Text('LIVE NOW', style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold, fontSize: 11)),
                            ],
                          ),
                          SizedBox(height: 4),
                          Text('Graceway Live', style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
                          Text('Tap to listen to worship & prayer', style: TextStyle(color: Colors.white70, fontSize: 13)),
                        ],
                      ),
                    ),
                    const Icon(Icons.play_circle_fill, color: kGold, size: 36),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 16), 
            
            // ✅ HEALTH TIPS UI
            const HealthTipCard(),
            const SizedBox(height: 24), 
          ],
        ),
      ),
    );
  }
}

class SermonsPage extends StatelessWidget {
  const SermonsPage({super.key});

  static const _sermons = [
    ['Grace That Restores', 'Sunday Service'],
    ['Walking in Healing', 'Midweek Service'],
    ['Faith for the Journey', 'Sunday Service'],
  ];

  @override
  Widget build(BuildContext context) {
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: _sermons.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (_, i) => Card(
        color: Colors.white,
        elevation: 0,
        child: ListTile(
          leading: const CircleAvatar(
            backgroundColor: kBlue,
            child: Icon(Icons.play_arrow, color: Colors.white),
          ),
          title: Text(_sermons[i][0],
              style: const TextStyle(fontWeight: FontWeight.w600)),
          subtitle: Text(_sermons[i][1]),
          trailing: const Icon(Icons.download_outlined, color: kGold),
          onTap: () => ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Audio and video playback coming soon')),
          ),
        ),
      ),
    );
  }
}

class EventsPage extends StatelessWidget {
  const EventsPage({super.key});

  static const _events = [
    ['Sunday Worship Service', 'Every Sunday, 9:00 AM'],
    ['Midweek Prayer Meeting', 'Every Wednesday, 6:00 PM'],
    ['Healing Night', 'Last Friday of the month, 7:00 PM'],
  ];

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        for (final e in _events)
          SectionCard(
            title: e[0],
            child: Row(
              children: [
                const Icon(Icons.schedule, size: 18, color: kGold),
                const SizedBox(width: 8),
                Text(e[1]),
              ],
            ),
          ),
      ],
    );
  }
}

class GivePage extends StatelessWidget {
  const GivePage({super.key});

  static const accNumber = '6011920596';

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const SectionCard(
          title: 'Give with a cheerful heart',
          child: Text('Your tithes and offerings support the work of the ministry.'),
        ),
        SectionCard(
          title: 'Bank transfer',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Bank: Fidelity Bank'), 
              const Text('Approved Temporary Account For The Ministries: Micheal Owowa'),
              const Text('Account Number: 6011920596',
                  style: TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: () {
                  Clipboard.setData(const ClipboardData(text: accNumber));
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Account number copied')),
                  );
                },
                icon: const Icon(Icons.copy, size: 18),
                label: const Text('Copy account number'),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
