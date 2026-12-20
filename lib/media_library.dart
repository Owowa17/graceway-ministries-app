import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import 'audio_player_page.dart';
import 'audio_player_service.dart';
import 'helpers.dart';
import 'video_media_page.dart';

// ============================================================
// GRACEWAY MEDIA LIBRARY
// Fetches /media_list from the graceway-live Worker (KV LOCK)
// and falls back to the built-in R2 catalog if the endpoint
// is unreachable or returns an empty list.
// Supports both audio (just_audio + background) and video (chewie).
// ============================================================

class MediaLibraryPage extends StatefulWidget {
  const MediaLibraryPage({super.key});

  @override
  State<MediaLibraryPage> createState() => _MediaLibraryPageState();
}

class _MediaLibraryPageState extends State<MediaLibraryPage> {
  static const String _worker =
      'https://graceway-live.gracewayandhealingministries.workers.dev';
  static const String _testSecret = 'AmazingJesusgoodeveryday1';
  static const String _r2Base =
      'https://pub-6be9867e6e68411d958a61977aa15f40.r2.dev/music';

  final TextEditingController _searchController = TextEditingController();

  bool _loading = true;
  String? _error;
  String _filter = 'all'; // 'all' | 'audio' | 'video'

  List<Map<String, dynamic>> _allItems = [];
  List<Map<String, dynamic>> _visibleItems = [];

  // Fallback catalog matching the files currently in graceway-media/music/
  static final List<Map<String, dynamic>> _fallbackCatalog = [
    {
      'id': 'gracewayradio',
      'type': 'audio',
      'title': 'Graceway Radio Theme',
      'speaker': 'Graceway Worship',
      'date': '2026-12-20',
      'album': 'Worship',
      'url': '$_r2Base/gracewayradio.mp3',
    },
    {
      'id': 'breathagain',
      'type': 'audio',
      'title': 'Breathe Again',
      'speaker': 'Graceway Worship',
      'date': '2026-12-20',
      'album': 'Worship',
      'url': '$_r2Base/breathagain.mp3',
    },
    {
      'id': 'findinthedark',
      'type': 'audio',
      'title': 'Find in the Dark',
      'speaker': 'Graceway Worship',
      'date': '2026-12-20',
      'album': 'Worship',
      'url': '$_r2Base/findinthedark.mp3',
    },
    {
      'id': 'jehovahrapha',
      'type': 'audio',
      'title': 'Jehovah Rapha',
      'speaker': 'Graceway Worship',
      'date': '2026-12-20',
      'album': 'Worship',
      'url': '$_r2Base/jehovahrapha.mp3',
    },
    {
      'id': 'mainmasterhealer',
      'type': 'audio',
      'title': 'Main Master Healer',
      'speaker': 'Graceway Worship',
      'date': '2026-12-20',
      'album': 'Worship',
      'url': '$_r2Base/mainmasterhealer.mp3',
    },
    {
      'id': 'thereisstillhopeforyou',
      'type': 'audio',
      'title': 'There Is Still Hope For You',
      'speaker': 'Graceway Worship',
      'date': '2026-12-20',
      'album': 'Worship',
      'url': '$_r2Base/thereisstillhopeforyou.mp3',
    },
    {
      'id': 'thetearsgodneverignored',
      'type': 'audio',
      'title': 'The Tears God Never Ignored',
      'speaker': 'Graceway Worship',
      'date': '2026-12-20',
      'album': 'Worship',
      'url': '$_r2Base/thetearsgodneverignored.mp3',
    },
    {
      'id': 'unreservedpraise',
      'type': 'audio',
      'title': 'Unreserved Praise',
      'speaker': 'Graceway Worship',
      'date': '2026-12-20',
      'album': 'Worship',
      'url': '$_r2Base/unreservedpraise.mp3',
    },
  ];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }

    List<Map<String, dynamic>> fetched = [];

    try {
      final resp = await http
          .get(
            Uri.parse('$_worker/media_list'),
            headers: const {
              'Accept': 'application/json',
              'X-Graceway-Test-Secret': _testSecret,
            },
          )
          .timeout(const Duration(seconds: 15));

      if (resp.statusCode == 200) {
        final decoded = jsonDecode(resp.body);
        if (decoded is Map && decoded['items'] is List) {
          fetched = (decoded['items'] as List)
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .where((m) => (m['url']?.toString().isNotEmpty ?? false))
              .toList();
        }
      }
    } catch (e) {
      debugPrint('media_list fetch error: $e');
    }

    if (!mounted) return;

    if (fetched.isEmpty) {
      // Use built-in catalog if the Worker/KV returns nothing
      _allItems = List<Map<String, dynamic>>.from(_fallbackCatalog);
    } else {
      _allItems = fetched;
    }

    setState(() {
      _loading = false;
      _applyFilter();
    });
  }

  void _applyFilter() {
    final q = _searchController.text.trim().toLowerCase();

    _visibleItems = _allItems.where((item) {
      final type = item['type']?.toString().toLowerCase() ?? 'audio';
      if (_filter != 'all' && type != _filter) return false;

      if (q.isEmpty) return true;

      final title = item['title']?.toString().toLowerCase() ?? '';
      final speaker = item['speaker']?.toString().toLowerCase() ?? '';
      final album = item['album']?.toString().toLowerCase() ?? '';
      return title.contains(q) || speaker.contains(q) || album.contains(q);
    }).toList();
  }

  Future<void> _openItem(Map<String, dynamic> item) async {
    final type = item['type']?.toString().toLowerCase() ?? 'audio';

    // ---------------- VIDEO ----------------
    if (type == 'video') {
      final url = item['url']?.toString() ?? '';
      if (url.isEmpty) {
        say(context, 'Video link is missing.', error: true);
        return;
      }

      if (!mounted) return;
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => VideoMediaPage(
            title: item['title']?.toString() ?? 'Graceway Video',
            videoUrl: url,
          ),
        ),
      );
      return;
    }

    // ---------------- AUDIO ----------------
    final audioItems = _allItems
        .where((i) =>
            (i['type']?.toString().toLowerCase() ?? 'audio') == 'audio' &&
            (i['url']?.toString().isNotEmpty ?? false))
        .map((i) {
          final url = i['url']!.toString();
          return AudioItem(
            id: i['id']?.toString() ?? url,
            title: i['title']?.toString() ?? 'Untitled',
            artist: i['speaker']?.toString() ??
                i['artist']?.toString() ??
                'Graceway Worship',
            audioUrl: url,
            artworkUrl: i['artwork']?.toString(),
            album: i['album']?.toString() ?? 'Graceway Media',
          );
        })
        .toList();

    if (audioItems.isEmpty) {
      say(context, 'No audio tracks available.', error: true);
      return;
    }

    final targetId = item['id']?.toString() ?? item['url']?.toString() ?? '';
    final idx = audioItems.indexWhere((a) => a.id == targetId);

    try {
      await AudioPlayerService.instance.playList(
        audioItems,
        startIndex: idx < 0 ? 0 : idx,
      );

      if (!mounted) return;
      final current = AudioPlayerService.instance.current;
      if (current == null) return;

      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => AudioPlayerPage(item: current),
        ),
      );
    } catch (e) {
      if (mounted) {
        say(context, 'Could not play audio: $e', error: true);
      }
    }
  }

  Future<void> _playAllAudio() async {
    final audioItems = _allItems
        .where((i) =>
            (i['type']?.toString().toLowerCase() ?? 'audio') == 'audio' &&
            (i['url']?.toString().isNotEmpty ?? false))
        .map((i) {
          final url = i['url']!.toString();
          return AudioItem(
            id: i['id']?.toString() ?? url,
            title: i['title']?.toString() ?? 'Untitled',
            artist: i['speaker']?.toString() ?? 'Graceway Worship',
            audioUrl: url,
            artworkUrl: i['artwork']?.toString(),
            album: i['album']?.toString() ?? 'Graceway Media',
          );
        })
        .toList();

    if (audioItems.isEmpty) {
      say(context, 'No audio tracks available.', error: true);
      return;
    }

    try {
      await AudioPlayerService.instance.playList(audioItems, startIndex: 0);
      if (!mounted) return;
      final current = AudioPlayerService.instance.current;
      if (current != null) {
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => AudioPlayerPage(item: current),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        say(context, 'Could not start playlist: $e', error: true);
      }
    }
  }

  Widget _filterChip(String value, String label, IconData icon) {
    final selected = _filter == value;
    return ChoiceChip(
      avatar: Icon(
        icon,
        size: 16,
        color: selected ? Colors.white : kBlue,
      ),
      label: Text(label),
      selected: selected,
      selectedColor: kBlue,
      backgroundColor: Colors.white,
      labelStyle: TextStyle(
        color: selected ? Colors.white : kBlue,
        fontWeight: FontWeight.w600,
        fontSize: 12,
      ),
      side: BorderSide(color: kBlue.withValues(alpha: 0.25)),
      onSelected: (_) {
        setState(() {
          _filter = value;
          _applyFilter();
        });
      },
    );
  }

  Widget _mediaTile(Map<String, dynamic> item) {
    final isVideo = (item['type']?.toString().toLowerCase() ?? 'audio') == 'video';
    final title = item['title']?.toString() ?? 'Untitled';
    final speaker = item['speaker']?.toString() ??
        item['artist']?.toString() ??
        'Graceway Worship';
    final album = item['album']?.toString() ?? '';
    final date = item['date']?.toString() ?? '';

    final subtitleParts = <String>[
      if (speaker.isNotEmpty) speaker,
      if (album.isNotEmpty) album,
      if (date.isNotEmpty) date,
    ];

    return Card(
      elevation: 1.5,
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        leading: CircleAvatar(
          backgroundColor: isVideo
              ? Colors.red.shade700
              : kBlue,
          foregroundColor: kGold,
          child: Icon(
            isVideo ? Icons.videocam_rounded : Icons.headphones_rounded,
          ),
        ),
        title: Text(
          title,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontWeight: FontWeight.bold,
            color: kBlue,
          ),
        ),
        subtitle: Text(
          subtitleParts.join(' • '),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 12, color: Colors.black54),
        ),
        trailing: Icon(
          isVideo ? Icons.play_circle_fill : Icons.play_arrow_rounded,
          color: kBlue,
          size: 30,
        ),
        onTap: () => _openItem(item),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final audioCount = _allItems
        .where((i) => (i['type']?.toString().toLowerCase() ?? 'audio') == 'audio')
        .length;
    final videoCount = _allItems
        .where((i) => (i['type']?.toString().toLowerCase() ?? 'audio') == 'video')
        .length;

    return Scaffold(
      backgroundColor: kBg,
      appBar: AppBar(
        backgroundColor: kBlue,
        foregroundColor: Colors.white,
        title: const Text('Sermons & Worship Media'),
        actions: [
          if (audioCount > 0)
            IconButton(
              tooltip: 'Play all audio',
              onPressed: _playAllAudio,
              icon: const Icon(Icons.playlist_play_rounded),
            ),
          IconButton(
            tooltip: 'Refresh',
            onPressed: _loading ? null : _load,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            // Header card
            Container(
              width: double.infinity,
              margin: const EdgeInsets.fromLTRB(14, 14, 14, 8),
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [kBlue, Color(0xFF244E9D)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(18),
                boxShadow: [
                  BoxShadow(
                    color: kBlue.withValues(alpha: 0.20),
                    blurRadius: 14,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.library_music_outlined, color: kGold, size: 28),
                      SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Graceway Media Library',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Worship songs, sermons and teachings — streamed securely from Cloudflare R2.',
                    style: TextStyle(color: Colors.white70, fontSize: 12, height: 1.4),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _badge(Icons.headphones, '$audioCount audio'),
                      if (videoCount > 0)
                        _badge(Icons.videocam, '$videoCount video'),
                      _badge(Icons.cloud_done_outlined, 'Low data • Background play'),
                    ],
                  ),
                ],
              ),
            ),

            // Search bar
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 6, 14, 6),
              child: TextField(
                controller: _searchController,
                onChanged: (_) {
                  setState(() => _applyFilter());
                },
                decoration: InputDecoration(
                  hintText: 'Search songs, speakers or albums…',
                  prefixIcon: const Icon(Icons.search, color: kBlue),
                  suffixIcon: _searchController.text.isEmpty
                      ? null
                      : IconButton(
                          icon: const Icon(Icons.clear, size: 20),
                          onPressed: () {
                            _searchController.clear();
                            setState(() => _applyFilter());
                          },
                        ),
                  filled: true,
                  fillColor: Colors.white,
                  contentPadding: const EdgeInsets.symmetric(vertical: 12),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ),

            // Filter chips
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 4, 14, 6),
              child: Row(
                children: [
                  _filterChip('all', 'All', Icons.apps),
                  const SizedBox(width: 8),
                  _filterChip('audio', 'Audio', Icons.headphones),
                  if (videoCount > 0) ...[
                    const SizedBox(width: 8),
                    _filterChip('video', 'Video', Icons.videocam),
                  ],
                ],
              ),
            ),

            // Error banner (only if fallback also failed)
            if (_error != null)
              Padding(
                padding: const EdgeInsets.all(14),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.red.shade50,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.red.shade200),
                  ),
                  child: Text(
                    _error!,
                    style: TextStyle(color: Colors.red.shade900, fontSize: 13),
                  ),
                ),
              ),

            // Content
            Expanded(
              child: _loading
                  ? const Center(
                      child: CircularProgressIndicator(color: kGold),
                    )
                  : _visibleItems.isEmpty
                      ? RefreshIndicator(
                          color: kBlue,
                          onRefresh: _load,
                          child: ListView(
                            physics: const AlwaysScrollableScrollPhysics(),
                            padding: const EdgeInsets.all(24),
                            children: const [
                              SizedBox(height: 60),
                              Icon(Icons.music_off_outlined,
                                  size: 64, color: kBlue),
                              SizedBox(height: 12),
                              Text(
                                'No media found',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.bold,
                                  color: kBlue,
                                ),
                              ),
                              SizedBox(height: 6),
                              Text(
                                'Pull down to refresh or try a different search.',
                                textAlign: TextAlign.center,
                                style: TextStyle(color: Colors.black54),
                              ),
                            ],
                          ),
                        )
                      : RefreshIndicator(
                          color: kBlue,
                          onRefresh: _load,
                          child: ListView.builder(
                            physics: const AlwaysScrollableScrollPhysics(),
                            padding: const EdgeInsets.fromLTRB(14, 6, 14, 24),
                            itemCount: _visibleItems.length,
                            itemBuilder: (context, i) => _mediaTile(_visibleItems[i]),
                          ),
                        ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _badge(IconData icon, String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: kGold),
          const SizedBox(width: 5),
          Text(
            text,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
