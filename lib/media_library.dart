import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import 'audio_player_page.dart';
import 'audio_player_service.dart';
import 'helpers.dart';
import 'video_media_page.dart';

// ============================================================
// GRACEWAY & HEALING MINISTRIES
// RELATIONSHIP SERIES (media library)
//
// API: graceway-live-api  |  Storage: Cloudflare R2
// ============================================================

class MediaLibraryPage extends StatefulWidget {
  const MediaLibraryPage({super.key});

  @override
  State<MediaLibraryPage> createState() => _MediaLibraryPageState();
}

class _MediaLibraryPageState extends State<MediaLibraryPage> {
  static const String _worker =
      'https://graceway-live-api.gracewayandhealingministries.workers.dev';

  static const String _mediaEndpoint = '/media_list';

  static const String _r2Base =
      'https://pub-6be9867e6e68411d958a61977aa15f40.r2.dev/music';

  static const Duration _requestTimeout = Duration(seconds: 20);

  final TextEditingController _searchController = TextEditingController();

  bool _loading = true;
  bool _usingFallback = false;
  String? _error;
  String _filter = 'all';

  List<Map<String, dynamic>> _allItems = [];
  List<Map<String, dynamic>> _visibleItems = [];

  // ==========================================================
  // BUILT-IN R2 FALLBACK CATALOG
  // Replace these with your relationship messages when ready.
  // ==========================================================

  static Map<String, dynamic> _track(String file, String title) => {
        'id': file,
        'type': 'audio',
        'title': title,
        'speaker': 'Graceway Worship',
        'date': '2026-12-20',
        'album': 'Worship',
        'url': '$_r2Base/$file.mp3',
      };

  static final List<Map<String, dynamic>> _fallbackCatalog = [
    _track('gracewayradio', 'Graceway Radio Theme'),
    _track('breathagain', 'Breathe Again'),
    _track('findinthedark', 'Find in the Dark'),
    _track('jehovahrapha', 'Jehovah Rapha'),
    _track('mainmasterhealer', 'Main Master Healer'),
    _track('thereisstillhopeforyou', 'There Is Still Hope For You'),
    _track('thetearsgodneverignored', 'The Tears God Never Ignored'),
    _track('unreservedpraise', 'Unreserved Praise'),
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

  // ==========================================================
  // MEDIA VALIDATION
  // ==========================================================

  bool _validUrl(dynamic value) {
    final raw = value?.toString().trim() ?? '';
    final uri = Uri.tryParse(raw);

    return uri != null &&
        (uri.scheme == 'https' || uri.scheme == 'http') &&
        uri.host.isNotEmpty;
  }

  String _stringValue(dynamic value, String fallback) {
    final result = value?.toString().trim() ?? '';
    return result.isEmpty ? fallback : result;
  }

  List<Map<String, dynamic>> _parseMedia(dynamic decoded) {
    dynamic rawItems;

    if (decoded is List) {
      rawItems = decoded;
    } else if (decoded is Map) {
      rawItems = decoded['items'] ?? decoded['media'] ?? decoded['data'];

      if (rawItems is Map) {
        rawItems = rawItems['items'];
      }
    }

    if (rawItems is! List) return [];

    final result = <Map<String, dynamic>>[];

    for (final entry in rawItems) {
      if (entry is! Map) continue;

      final item = Map<String, dynamic>.from(entry);

      final url = item['url'] ??
          item['audioUrl'] ??
          item['videoUrl'] ??
          item['mediaUrl'];

      if (!_validUrl(url)) continue;

      final type = _stringValue(item['type'], 'audio').toLowerCase();

      if (type != 'audio' && type != 'video') continue;

      item['url'] = url.toString().trim();
      item['type'] = type;
      item['id'] = _stringValue(item['id'], item['url']);
      item['title'] = _stringValue(item['title'], 'Untitled');
      item['speaker'] = _stringValue(
        item['speaker'] ?? item['artist'],
        'Graceway Ministries',
      );
      item['album'] = _stringValue(item['album'], 'Graceway Media');

      result.add(item);
    }

    return result;
  }

  // ==========================================================
  // LOAD MEDIA
  // ==========================================================

  Future<void> _load() async {
    if (!mounted) return;

    setState(() {
      _loading = true;
      _error = null;
    });

    List<Map<String, dynamic>> fetched = [];

    try {
      final response = await http.get(
        Uri.parse('$_worker$_mediaEndpoint'),
        headers: const {
          'Accept': 'application/json',
          'Cache-Control': 'no-cache',
        },
      ).timeout(_requestTimeout);

      if (response.statusCode == 200) {
        // An empty list is not an error: the built-in list is shown.
        fetched = _parseMedia(jsonDecode(response.body));
      } else {
        _error = 'Media server returned HTTP ${response.statusCode}.';
      }
    } on TimeoutException {
      _error = 'Media server timed out. Showing the built-in list.';
    } on FormatException {
      _error = 'Invalid media server response. Showing the built-in list.';
    } catch (e) {
      debugPrint('Graceway media API error: $e');
      _error = 'Unable to reach media server. Showing the built-in list.';
    }

    if (!mounted) return;

    setState(() {
      _usingFallback = fetched.isEmpty;
      _allItems = fetched.isNotEmpty ? fetched : [..._fallbackCatalog];
      _applyFilter();
      _loading = false;
    });
  }

  // ==========================================================
  // FILTER AND SEARCH
  // ==========================================================

  void _applyFilter() {
    final query = _searchController.text.trim().toLowerCase();

    _visibleItems = _allItems.where((item) {
      final type = _stringValue(item['type'], 'audio').toLowerCase();

      if (_filter != 'all' && type != _filter) return false;

      if (query.isEmpty) return true;

      return ['title', 'speaker', 'album'].any(
        (key) => _stringValue(item[key], '').toLowerCase().contains(query),
      );
    }).toList();
  }

  // ==========================================================
  // PLAYBACK
  // ==========================================================

  List<AudioItem> _buildAudioItems() {
    return _allItems
        .where((item) => item['type'] == 'audio' && _validUrl(item['url']))
        .map((item) {
      final url = item['url'].toString();

      return AudioItem(
        id: _stringValue(item['id'], url),
        title: _stringValue(item['title'], 'Untitled'),
        artist: _stringValue(
          item['speaker'] ?? item['artist'],
          'Graceway Ministries',
        ),
        audioUrl: url,
        artworkUrl: _validUrl(item['artwork'])
            ? item['artwork'].toString()
            : null,
        album: _stringValue(item['album'], 'Graceway Media'),
      );
    }).toList();
  }

  // playList() only finishes when playback pauses or ends, so do not
  // wait for it before opening the player screen.
  Future<void> _playAndOpen(List<AudioItem> items, int index) async {
    unawaited(
      AudioPlayerService.instance
          .playList(items, startIndex: index)
          .catchError((Object e) {
        if (mounted) say(context, 'Could not play audio: $e', error: true);
      }),
    );

    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => AudioPlayerPage(item: items[index]),
      ),
    );
  }

  Future<void> _openItem(Map<String, dynamic> item) async {
    final url = item['url']?.toString() ?? '';

    if (!_validUrl(url)) {
      say(context, 'Media link is missing or invalid.', error: true);
      return;
    }

    if (_stringValue(item['type'], 'audio').toLowerCase() == 'video') {
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => VideoMediaPage(
            title: _stringValue(item['title'], 'Graceway Video'),
            videoUrl: url,
          ),
        ),
      );
      return;
    }

    final items = _buildAudioItems();

    if (items.isEmpty) {
      say(context, 'No audio tracks available.', error: true);
      return;
    }

    final targetId = _stringValue(item['id'], url);
    final index = items.indexWhere((audio) => audio.id == targetId);

    await _playAndOpen(items, index < 0 ? 0 : index);
  }

  Future<void> _playAllAudio() async {
    final items = _buildAudioItems();

    if (items.isEmpty) {
      say(context, 'No audio tracks available.', error: true);
      return;
    }

    await _playAndOpen(items, 0);
  }

  // ==========================================================
  // WIDGETS
  // ==========================================================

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
    final isVideo = item['type'] == 'video';

    final subtitle = ['speaker', 'album', 'date']
        .map((key) => _stringValue(item[key], ''))
        .where((text) => text.isNotEmpty)
        .join(' • ');

    return Card(
      elevation: 1.5,
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 6,
        ),
        leading: CircleAvatar(
          backgroundColor: isVideo ? Colors.red.shade700 : kBlue,
          foregroundColor: kGold,
          child: Icon(
            isVideo ? Icons.videocam_rounded : Icons.headphones_rounded,
          ),
        ),
        title: Text(
          _stringValue(item['title'], 'Untitled'),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontWeight: FontWeight.bold,
            color: kBlue,
          ),
        ),
        subtitle: Text(
          subtitle,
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

  Widget _headerCard(int audioCount, int videoCount) {
    return Container(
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
              Image(
                image: AssetImage('assets/relationship_series.png'),
                width: 72,
                height: 72,
              ),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Relationship Series',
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
            'Messages on love, marriage and family.',
            style: TextStyle(
              color: Colors.white70,
              fontSize: 12,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _badge(Icons.headphones, '$audioCount audio'),
              if (videoCount > 0)
                _badge(Icons.videocam, '$videoCount video'),
              _badge(
                Icons.cloud_done_outlined,
                _usingFallback ? 'Built-in list' : 'Cloud library',
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _emptyState() {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(24),
      children: const [
        SizedBox(height: 60),
        Icon(Icons.music_off_outlined, size: 64, color: kBlue),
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
    );
  }

  @override
  Widget build(BuildContext context) {
    final audioCount =
        _allItems.where((item) => item['type'] == 'audio').length;
    final videoCount =
        _allItems.where((item) => item['type'] == 'video').length;

    return Scaffold(
      backgroundColor: kBg,
      appBar: AppBar(
        backgroundColor: kBlue,
        foregroundColor: Colors.white,
        title: const Text('Relationship Series'),
        actions: [
          if (audioCount > 0)
            IconButton(
              tooltip: 'Play all audio',
              onPressed: _loading ? null : _playAllAudio,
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
            _headerCard(audioCount, videoCount),

            // Shown only when the server request actually failed.
            if (_error != null && !_loading)
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 3,
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.info_outline,
                      size: 15,
                      color: Colors.orange,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        _error!,
                        style: const TextStyle(
                          fontSize: 11,
                          color: Colors.black54,
                        ),
                      ),
                    ),
                  ],
                ),
              ),

            Padding(
              padding: const EdgeInsets.fromLTRB(14, 6, 14, 6),
              child: TextField(
                controller: _searchController,
                onChanged: (_) => setState(_applyFilter),
                decoration: InputDecoration(
                  hintText: 'Search messages or speakers…',
                  prefixIcon: const Icon(Icons.search, color: kBlue),
                  suffixIcon: _searchController.text.isEmpty
                      ? null
                      : IconButton(
                          icon: const Icon(Icons.clear, size: 20),
                          onPressed: () {
                            _searchController.clear();
                            setState(_applyFilter);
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

            Expanded(
              child: _loading
                  ? const Center(
                      child: CircularProgressIndicator(color: kGold),
                    )
                  : RefreshIndicator(
                      color: kBlue,
                      onRefresh: _load,
                      child: _visibleItems.isEmpty
                          ? _emptyState()
                          : ListView.builder(
                              physics:
                                  const AlwaysScrollableScrollPhysics(),
                              padding:
                                  const EdgeInsets.fromLTRB(14, 6, 14, 24),
                              itemCount: _visibleItems.length,
                              itemBuilder: (context, index) =>
                                  _mediaTile(_visibleItems[index]),
                            ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
