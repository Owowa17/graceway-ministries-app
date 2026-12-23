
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
// MEDIA LIBRARY
//
// API: graceway-live-api
// Storage: Cloudflare R2
//
// Features:
// - Remote media catalog
// - Audio playback
// - Video playback
// - Background audio through AudioPlayerService
// - Search and media filters
// - Play all audio
// - Pull-to-refresh
// - Automatic R2 fallback catalog
// - No hardcoded Test Secret
// ============================================================

class MediaLibraryPage extends StatefulWidget {
  const MediaLibraryPage({super.key});

  @override
  State<MediaLibraryPage> createState() => _MediaLibraryPageState();
}

class _MediaLibraryPageState extends State<MediaLibraryPage> {
  // ==========================================================
  // API CONFIGURATION
  // ==========================================================

  static const String _worker =
      'https://graceway-live-api.gracewayandhealingministries.workers.dev';

  static const String _mediaEndpoint = '/media_list';

  static const String _r2Base =
      'https://pub-6be9867e6e68411d958a61977aa15f40.r2.dev/music';

  static const Duration _requestTimeout = Duration(seconds: 20);

  // ==========================================================
  // STATE
  // ==========================================================

  final TextEditingController _searchController =
      TextEditingController();

  bool _loading = true;
  bool _usingFallback = false;

  String? _error;

  String _filter = 'all';

  List<Map<String, dynamic>> _allItems = [];

  List<Map<String, dynamic>> _visibleItems = [];

  // ==========================================================
  // BUILT-IN R2 FALLBACK CATALOG
  // ==========================================================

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

  // ==========================================================
  // INITIALIZATION
  // ==========================================================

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
    if (value == null) return false;

    final raw = value.toString().trim();

    if (raw.isEmpty) return false;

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
      rawItems = decoded['items'] ??
          decoded['media'] ??
          decoded['data'];

      if (rawItems is Map) {
        rawItems = rawItems['items'];
      }
    }

    if (rawItems is! List) {
      return [];
    }

    final result = <Map<String, dynamic>>[];

    for (final entry in rawItems) {
      if (entry is! Map) continue;

      final item = Map<String, dynamic>.from(entry);

      final url = item['url'] ??
          item['audioUrl'] ??
          item['videoUrl'] ??
          item['mediaUrl'];

      if (!_validUrl(url)) continue;

      final type = _stringValue(
        item['type'],
        'audio',
      ).toLowerCase();

      if (type != 'audio' && type != 'video') {
        continue;
      }

      item['url'] = url.toString().trim();
      item['type'] = type;

      item['id'] = _stringValue(
        item['id'],
        item['url'],
      );

      item['title'] = _stringValue(
        item['title'],
        'Untitled',
      );

      item['speaker'] = _stringValue(
        item['speaker'] ?? item['artist'],
        'Graceway Worship',
      );

      item['album'] = _stringValue(
        item['album'],
        'Graceway Media',
      );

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
      final uri = Uri.parse(
        '$_worker$_mediaEndpoint',
      );

      final response = await http
          .get(
            uri,
            headers: const {
              'Accept': 'application/json',
              'Cache-Control': 'no-cache',
            },
          )
          .timeout(_requestTimeout);

      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        fetched = _parseMedia(decoded);

        if (fetched.isEmpty) {
          _error = 'The media API returned no valid media items.';
        }
      } else {
        _error =
            'Media server returned HTTP ${response.statusCode}.';
      }
    } on TimeoutException {
      _error = 'Media server timed out. Using offline catalog.';
    } on FormatException {
      _error = 'Invalid media server response. Using offline catalog.';
    } catch (e) {
      debugPrint('Graceway media API error: $e');
      _error = 'Unable to reach media server. Using offline catalog.';
    }

    if (!mounted) return;

    _usingFallback = fetched.isEmpty;

    _allItems = fetched.isNotEmpty
        ? fetched
        : List<Map<String, dynamic>>.from(
            _fallbackCatalog,
          );

    _applyFilter();

    setState(() {
      _loading = false;
    });
  }

  // ==========================================================
  // FILTER AND SEARCH
  // ==========================================================

  void _applyFilter() {
    final query = _searchController.text.trim().toLowerCase();

    _visibleItems = _allItems.where((item) {
      final type = _stringValue(
        item['type'],
        'audio',
      ).toLowerCase();

      if (_filter != 'all' && type != _filter) {
        return false;
      }

      if (query.isEmpty) return true;

      final title = _stringValue(
        item['title'],
        '',
      ).toLowerCase();

      final speaker = _stringValue(
        item['speaker'],
        '',
      ).toLowerCase();

      final album = _stringValue(
        item['album'],
        '',
      ).toLowerCase();

      return title.contains(query) ||
          speaker.contains(query) ||
          album.contains(query);
    }).toList();
  }

  // ==========================================================
  // AUDIO ITEM CONVERSION
  // ==========================================================

  List<AudioItem> _buildAudioItems() {
    return _allItems
        .where((item) {
          return item['type'] == 'audio' &&
              _validUrl(item['url']);
        })
        .map((item) {
          final url = item['url'].toString();

          return AudioItem(
            id: _stringValue(item['id'], url),
            title: _stringValue(
              item['title'],
              'Untitled',
            ),
            artist: _stringValue(
              item['speaker'] ?? item['artist'],
              'Graceway Worship',
            ),
            audioUrl: url,
            artworkUrl: _validUrl(item['artwork'])
                ? item['artwork'].toString()
                : null,
            album: _stringValue(
              item['album'],
              'Graceway Media',
            ),
          );
        })
        .toList();
  }

  // ==========================================================
  // OPEN SELECTED MEDIA
  // ==========================================================

  Future<void> _openItem(
    Map<String, dynamic> item,
  ) async {
    final type = _stringValue(
      item['type'],
      'audio',
    ).toLowerCase();

    final url = item['url']?.toString() ?? '';

    if (!_validUrl(url)) {
      if (mounted) {
        say(
          context,
          'Media link is missing or invalid.',
          error: true,
        );
      }
      return;
    }

    // VIDEO
    if (type == 'video') {
      if (!mounted) return;

      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => VideoMediaPage(
            title: _stringValue(
              item['title'],
              'Graceway Video',
            ),
            videoUrl: url,
          ),
        ),
      );

      return;
    }

    // AUDIO
    final audioItems = _buildAudioItems();

    if (audioItems.isEmpty) {
      if (mounted) {
        say(
          context,
          'No audio tracks available.',
          error: true,
        );
      }
      return;
    }

    final targetId = _stringValue(
      item['id'],
      url,
    );

    final index = audioItems.indexWhere(
      (audio) => audio.id == targetId,
    );

    try {
      await AudioPlayerService.instance.playList(
        audioItems,
        startIndex: index < 0 ? 0 : index,
      );

      if (!mounted) return;

      final current = AudioPlayerService.instance.current;

      if (current == null) return;

      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => AudioPlayerPage(
            item: current,
          ),
        ),
      );
    } catch (e) {
      if (mounted) {
        say(
          context,
          'Could not play audio: $e',
          error: true,
        );
      }
    }
  }

  // ==========================================================
  // PLAY ALL AUDIO
  // ==========================================================

  Future<void> _playAllAudio() async {
    final audioItems = _buildAudioItems();

    if (audioItems.isEmpty) {
      say(
        context,
        'No audio tracks available.',
        error: true,
      );
      return;
    }

    try {
      await AudioPlayerService.instance.playList(
        audioItems,
        startIndex: 0,
      );

      if (!mounted) return;

      final current = AudioPlayerService.instance.current;

      if (current == null) return;

      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => AudioPlayerPage(
            item: current,
          ),
        ),
      );
    } catch (e) {
      if (mounted) {
        say(
          context,
          'Could not start playlist: $e',
          error: true,
        );
      }
    }
  }

  // ==========================================================
  // FILTER CHIP
  // ==========================================================

  Widget _filterChip(
    String value,
    String label,
    IconData icon,
  ) {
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
      side: BorderSide(
        color: kBlue.withValues(alpha: 0.25),
      ),
      onSelected: (_) {
        setState(() {
          _filter = value;
          _applyFilter();
        });
      },
    );
  }

  // ==========================================================
  // MEDIA TILE
  // ==========================================================

  Widget _mediaTile(
    Map<String, dynamic> item,
  ) {
    final isVideo = item['type'] == 'video';

    final title = _stringValue(
      item['title'],
      'Untitled',
    );

    final speaker = _stringValue(
      item['speaker'] ?? item['artist'],
      'Graceway Worship',
    );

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
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 6,
        ),
        leading: CircleAvatar(
          backgroundColor: isVideo
              ? Colors.red.shade700
              : kBlue,
          foregroundColor: kGold,
          child: Icon(
            isVideo
                ? Icons.videocam_rounded
                : Icons.headphones_rounded,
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
          style: const TextStyle(
            fontSize: 12,
            color: Colors.black54,
          ),
        ),
        trailing: Icon(
          isVideo
              ? Icons.play_circle_fill
              : Icons.play_arrow_rounded,
          color: kBlue,
          size: 30,
        ),
        onTap: () => _openItem(item),
      ),
    );
  }

  // ==========================================================
  // BADGE
  // ==========================================================

  Widget _badge(
    IconData icon,
    String text,
  ) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 9,
        vertical: 5,
      ),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            size: 13,
            color: kGold,
          ),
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

  // ==========================================================
  // HEADER
  // ==========================================================

  Widget _headerCard(
    int audioCount,
    int videoCount,
  ) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(
        14,
        14,
        14,
        8,
      ),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [
            kBlue,
            Color(0xFF244E9D),
          ],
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
              Icon(
                Icons.library_music_outlined,
                color: kGold,
                size: 28,
              ),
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
              _badge(
                Icons.headphones,
                '$audioCount audio',
              ),
              if (videoCount > 0)
                _badge(
                  Icons.videocam,
                  '$videoCount video',
                ),
              _badge(
                Icons.cloud_done_outlined,
                _usingFallback ? 'R2 fallback' : 'Cloud library',
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ==========================================================
  // EMPTY STATE
  // ==========================================================

  Widget _emptyState() {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(24),
      children: const [
        SizedBox(height: 60),
        Icon(
          Icons.music_off_outlined,
          size: 64,
          color: kBlue,
        ),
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
          style: TextStyle(
            color: Colors.black54,
          ),
        ),
      ],
    );
  }

  // ==========================================================
  // MAIN BUILD
  // ==========================================================

  @override
  Widget build(BuildContext context) {
    final audioCount = _allItems
        .where((item) => item['type'] == 'audio')
        .length;

    final videoCount = _allItems
        .where((item) => item['type'] == 'video')
        .length;

    return Scaffold(
      backgroundColor: kBg,

      appBar: AppBar(
        backgroundColor: kBlue,
        foregroundColor: Colors.white,
        title: const Text(
          'Sermons & Worship Media',
        ),
        actions: [
          if (audioCount > 0)
            IconButton(
              tooltip: 'Play all audio',
              onPressed: _loading ? null : _playAllAudio,
              icon: const Icon(
                Icons.playlist_play_rounded,
              ),
            ),
          IconButton(
            tooltip: 'Refresh',
            onPressed: _loading ? null : _load,
            icon: const Icon(
              Icons.refresh,
            ),
          ),
        ],
      ),

      body: SafeArea(
        child: Column(
          children: [
            // HEADER
            _headerCard(
              audioCount,
              videoCount,
            ),

            // API FALLBACK NOTICE
            if (_usingFallback && !_loading)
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
                        _error ??
                            'Showing the built-in media catalog.',
                        style: const TextStyle(
                          fontSize: 11,
                          color: Colors.black54,
                        ),
                      ),
                    ),
                  ],
                ),
              ),

            // SEARCH
            Padding(
              padding: const EdgeInsets.fromLTRB(
                14,
                6,
                14,
                6,
              ),
              child: TextField(
                controller: _searchController,
                onChanged: (_) {
                  setState(_applyFilter);
                },
                decoration: InputDecoration(
                  hintText:
                      'Search songs, speakers or albums…',
                  prefixIcon: const Icon(
                    Icons.search,
                    color: kBlue,
                  ),
                  suffixIcon: _searchController.text.isEmpty
                      ? null
                      : IconButton(
                          icon: const Icon(
                            Icons.clear,
                            size: 20,
                          ),
                          onPressed: () {
                            _searchController.clear();
                            setState(_applyFilter);
                          },
                        ),
                  filled: true,
                  fillColor: Colors.white,
                  contentPadding: const EdgeInsets.symmetric(
                    vertical: 12,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ),

            // FILTERS
            Padding(
              padding: const EdgeInsets.fromLTRB(
                14,
                4,
                14,
                6,
              ),
              child: Row(
                children: [
                  _filterChip(
                    'all',
                    'All',
                    Icons.apps,
                  ),
                  const SizedBox(width: 8),
                  _filterChip(
                    'audio',
                    'Audio',
                    Icons.headphones,
                  ),
                  if (videoCount > 0) ...[
                    const SizedBox(width: 8),
                    _filterChip(
                      'video',
                      'Video',
                      Icons.videocam,
                    ),
                  ],
                ],
              ),
            ),

            // CONTENT
            Expanded(
              child: _loading
                  ? const Center(
                      child: CircularProgressIndicator(
                        color: kGold,
                      ),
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
                                  const EdgeInsets.fromLTRB(
                                14,
                                6,
                                14,
                                24,
                              ),
                              itemCount: _visibleItems.length,
                              itemBuilder: (context, index) {
                                return _mediaTile(
                                  _visibleItems[index],
                                );
                              },
                            ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
