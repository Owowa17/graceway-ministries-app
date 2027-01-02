
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import 'audio_player_page.dart';
import 'audio_player_service.dart';
import 'helpers.dart';

// ============================================================
// GRACEWAY & HEALING MINISTRIES
// PREMIUM RELATIONSHIP SERIES
//
// Premium navy and gold presentation.
// Reads nested Apps Script playlist response.
// Published episodes only.
// Uses existing shared AudioPlayerService.
// ============================================================

class RelationshipSeriesPage extends StatefulWidget {
  const RelationshipSeriesPage({super.key});

  @override
  State<RelationshipSeriesPage> createState() =>
      _RelationshipSeriesPageState();
}

class _RelationshipSeriesPageState
    extends State<RelationshipSeriesPage> {
  static const String _seriesId = 'REL001';
  static const Duration _timeout = Duration(seconds: 25);

  bool _loading = true;
  String? _error;

  List<Map<String, dynamic>> _series = [];
  List<Map<String, dynamic>> _episodes = [];

  Map<String, dynamic>? _selectedSeries;

  @override
  void initState() {
    super.initState();
    _loadSeries();
  }

  // ============================================================
  // HELPERS
  // ============================================================

  String _value(dynamic value, [String fallback = '']) {
    final result = value?.toString().trim() ?? '';
    return result.isEmpty ? fallback : result;
  }

  bool _validUrl(dynamic value) {
    final uri = Uri.tryParse(
      value?.toString().trim() ?? '',
    );

    return uri != null &&
        (uri.scheme == 'https' || uri.scheme == 'http') &&
        uri.host.isNotEmpty;
  }

  String _imageUrl(dynamic value) {
    final original = _value(value);

    if (original.isEmpty) return '';

    final match = RegExp(
      r'(?:/file/d/|[?&]id=)([a-zA-Z0-9_-]+)',
    ).firstMatch(original);

    if (match != null) {
      return 'https://drive.google.com/uc?export=view&id=${match.group(1)}';
    }

    return original;
  }

  int _episodeNumber(Map<String, dynamic> episode) {
    return int.tryParse(
          _value(episode['episodeNumber'], '0'),
        ) ??
        0;
  }

  // ============================================================
  // LOAD SERIES
  // ============================================================

  Future<void> _loadSeries() async {
    if (!mounted) return;

    setState(() {
      _loading = true;
      _error = null;
    });

    final client = http.Client();

    try {
      final uri = Uri.parse(kScriptUrl).replace(
        queryParameters: {
          'action': 'get_relationship_series',
          'seriesId': _seriesId,
        },
      );

      final request = http.Request('GET', uri)
        ..followRedirects = false
        ..headers['Accept'] = 'application/json';

      final response = await _sendRequest(client, request);

      if (response.statusCode != 200) {
        throw Exception(
          'Server returned HTTP ${response.statusCode}.',
        );
      }

      final decoded = jsonDecode(response.body);

      if (decoded is! Map) {
        throw Exception('Invalid server response.');
      }

      if (decoded['success'] == false) {
        throw Exception(
          _value(decoded['message'], 'Unable to load series.'),
        );
      }

      final rawSeries = decoded['series'];

      final series = <Map<String, dynamic>>[];
      final episodes = <Map<String, dynamic>>[];

      // Apps Script returns episodes inside each series object.
      if (rawSeries is List) {
        for (final item in rawSeries) {
          if (item is! Map) continue;

          final seriesItem = Map<String, dynamic>.from(item);
          series.add(seriesItem);

          final rawEpisodes = seriesItem['episodes'];

          if (rawEpisodes is List) {
            for (final episodeItem in rawEpisodes) {
              if (episodeItem is! Map) continue;

              final episode =
                  Map<String, dynamic>.from(episodeItem);

              episode['seriesId'] ??= seriesItem['seriesId'];

              // Public users only see Published episodes.
              if (_value(episode['status']).toLowerCase() ==
                  'published') {
                episodes.add(episode);
              }
            }
          }
        }
      }

      episodes.sort(
        (a, b) => _episodeNumber(a).compareTo(
          _episodeNumber(b),
        ),
      );

      if (!mounted) return;

      setState(() {
        _series = series;
        _episodes = episodes;

        if (series.isNotEmpty) {
          final previousId = _value(
            _selectedSeries?['seriesId'],
          );

          final matching = series.where(
            (item) =>
                _value(item['seriesId']) == previousId,
          );

          _selectedSeries =
              matching.isNotEmpty ? matching.first : series.first;
        } else {
          _selectedSeries = null;
        }

        _loading = false;
      });
    } on TimeoutException {
      _showError('The server took too long to respond.');
    } catch (e) {
      debugPrint('Relationship Series error: $e');
      _showError(e.toString());
    } finally {
      client.close();
    }
  }

  // ============================================================
  // HTTP AND REDIRECT HANDLING
  // ============================================================

  Future<http.Response> _sendRequest(
    http.Client client,
    http.Request request,
  ) async {
    final streamed = await client.send(request).timeout(_timeout);

    if ([301, 302, 303, 307, 308]
        .contains(streamed.statusCode)) {
      final location = streamed.headers['location'];

      await streamed.stream.drain<void>();

      if (location == null || location.isEmpty) {
        throw Exception('Invalid server redirect.');
      }

      final redirected = http.Request(
        'GET',
        request.url.resolve(location),
      );

      redirected.headers['Accept'] = 'application/json';

      final result = await client.send(redirected).timeout(_timeout);

      return http.Response.fromStream(result).timeout(_timeout);
    }

    return http.Response.fromStream(streamed).timeout(_timeout);
  }

  void _showError(String message) {
    if (!mounted) return;

    setState(() {
      _error = message;
      _loading = false;
    });
  }

  // ============================================================
  // SELECTED EPISODES
  // ============================================================

  List<Map<String, dynamic>> get _selectedEpisodes {
    final selectedId = _value(
      _selectedSeries?['seriesId'],
    );

    return _episodes.where((episode) {
      return _value(episode['seriesId']) == selectedId;
    }).toList();
  }

  // ============================================================
  // AUDIO PLAYBACK
  // ============================================================

  List<AudioItem> _buildPlaylist() {
    return _selectedEpisodes
        .where((episode) => _validUrl(episode['audioUrl']))
        .map((episode) {
      return AudioItem(
        id: _value(episode['episodeId']),
        title: _value(
          episode['title'],
          'Relationship Episode',
        ),
        artist: 'Graceway & Healing Ministries',
        audioUrl: _value(episode['audioUrl']),
        album: _value(
          _selectedSeries?['title'],
          'Relationship Series',
        ),
      );
    }).toList();
  }

  Future<void> _playEpisode(
    Map<String, dynamic> episode,
  ) async {
    final url = _value(episode['audioUrl']);

    if (!_validUrl(url)) {
      _message('Audio for this episode is not available yet.');
      return;
    }

    final playlist = _buildPlaylist();

    if (playlist.isEmpty) {
      _message('No playable episodes are available.');
      return;
    }

    final episodeId = _value(episode['episodeId']);

    final index = playlist.indexWhere(
      (item) => item.id == episodeId,
    );

    final safeIndex = index < 0 ? 0 : index;

    unawaited(
      AudioPlayerService.instance
          .playList(
            playlist,
            startIndex: safeIndex,
          )
          .catchError((Object error) {
        if (mounted) {
          _message('Could not play episode: $error');
        }
      }),
    );

    if (!mounted) return;

    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => AudioPlayerPage(
          item: playlist[safeIndex],
        ),
      ),
    );
  }

  void _message(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  // ============================================================
  // DISPLAY HELPERS
  // ============================================================

  String _duration(dynamic value) {
    final seconds = int.tryParse(value?.toString() ?? '');

    if (seconds == null || seconds <= 0) return '';

    final minutes = seconds ~/ 60;
    final remaining = seconds % 60;

    if (minutes == 0) return '${remaining}s';

    return '${minutes}m ${remaining}s';
  }

  Widget _imagePlaceholder({
    required double width,
    required double height,
    required IconData icon,
  }) {
    return Container(
      width: width,
      height: height,
      color: Colors.white.withValues(alpha: 0.12),
      alignment: Alignment.center,
      child: Icon(
        icon,
        color: kGold,
        size: 32,
      ),
    );
  }

  Widget _networkImage({
    required String url,
    required double width,
    required double height,
    required Widget fallback,
    double radius = 12,
  }) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: url.isNotEmpty && _validUrl(url)
          ? Image.network(
              url,
              width: width,
              height: height,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => fallback,
            )
          : fallback,
    );
  }

  // ============================================================
  // PREMIUM SERIES HEADER
  // ============================================================

  Widget _seriesHeader() {
    final title = _value(
      _selectedSeries?['title'],
      'Relationship Series',
    );

    final description = _value(
      _selectedSeries?['description'],
      'Biblical wisdom for healthy and lasting relationships.',
    );

    final thumbnail = _imageUrl(
      _selectedSeries?['thumbnailUrl'],
    );

    final season = _value(
      _selectedSeries?['season'],
      '1',
    );

    final count = _selectedEpisodes.length;

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(14, 14, 14, 18),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [
            Color(0xFF10265F),
            Color(0xFF244E9D),
            Color(0xFF183B83),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(
            color: kBlue.withValues(alpha: 0.18),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.all(2),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(15),
                  border: Border.all(
                    color: kGold.withValues(alpha: 0.85),
                    width: 1.2,
                  ),
                ),
                child: _networkImage(
                  url: thumbnail,
                  width: 88,
                  height: 100,
                  radius: 12,
                  fallback: _imagePlaceholder(
                    width: 88,
                    height: 100,
                    icon: Icons.favorite_rounded,
                  ),
                ),
              ),
              const SizedBox(width: 15),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: kGold.withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: kGold.withValues(alpha: 0.55),
                        ),
                      ),
                      child: Text(
                        'SEASON $season',
                        style: const TextStyle(
                          color: kGold,
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 1.4,
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      title,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 20,
                        height: 1.2,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Container(
            height: 1,
            color: Colors.white.withValues(alpha: 0.17),
          ),
          const SizedBox(height: 14),
          Text(
            description,
            style: const TextStyle(
              color: Colors.white70,
              fontSize: 14,
              height: 1.55,
            ),
          ),
          const SizedBox(height: 17),
          Row(
            children: [
              const Icon(
                Icons.headphones_rounded,
                color: kGold,
                size: 19,
              ),
              const SizedBox(width: 8),
              Text(
                '$count published ${count == 1 ? 'episode' : 'episodes'}',
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                  fontSize: 13,
                ),
              ),
              const Spacer(),
              const Icon(
                Icons.auto_awesome,
                color: kGold,
                size: 16,
              ),
              const SizedBox(width: 5),
              const Text(
                'GRACEWAY ORIGINAL',
                style: TextStyle(
                  color: kGold,
                  fontSize: 9,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 1,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ============================================================
  // EPISODE IMAGE FALLBACK
  // ============================================================

  Widget _episodePlaceholder(int number) {
    return Container(
      width: 78,
      height: 88,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [
            Color(0xFF10265F),
            Color(0xFF244E9D),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(13),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(
            Icons.headphones_rounded,
            color: kGold,
            size: 25,
          ),
          const SizedBox(height: 5),
          Text(
            'EP $number',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 10,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // PREMIUM EPISODE CARD
  // ============================================================

  Widget _episodeTile(
    Map<String, dynamic> episode,
    int index,
  ) {
    final number = _episodeNumber(episode) > 0
        ? _episodeNumber(episode)
        : index + 1;

    final title = _value(
      episode['title'],
      'Episode $number',
    );

    final description = _value(
      episode['description'],
    );

    final scripture = _value(
      episode['scripture'],
    );

    final duration = _duration(
      episode['duration'],
    );

    final thumbnail = _imageUrl(
      episode['thumbnailUrl'],
    );

    final playable = _validUrl(
      episode['audioUrl'],
    );

    return Container(
      margin: const EdgeInsets.fromLTRB(14, 0, 14, 13),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: kBlue.withValues(alpha: 0.07),
        ),
        boxShadow: [
          BoxShadow(
            color: kBlue.withValues(alpha: 0.07),
            blurRadius: 13,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: playable
              ? () => _playEpisode(episode)
              : null,
          child: Padding(
            padding: const EdgeInsets.all(13),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    _networkImage(
                      url: thumbnail,
                      width: 78,
                      height: 88,
                      radius: 13,
                      fallback: _episodePlaceholder(number),
                    ),
                    Positioned(
                      left: -5,
                      top: -5,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: kGold,
                          borderRadius: BorderRadius.circular(7),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(
                                alpha: 0.12,
                              ),
                              blurRadius: 4,
                            ),
                          ],
                        ),
                        child: Text(
                          'EP $number',
                          style: const TextStyle(
                            color: Color(0xFF172B5F),
                            fontSize: 9,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Color(0xFF142B65),
                          fontSize: 15,
                          height: 1.3,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      if (description.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text(
                          description,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Color(0xFF666B78),
                            fontSize: 12,
                            height: 1.4,
                          ),
                        ),
                      ],
                      if (scripture.isNotEmpty ||
                          duration.isNotEmpty) ...[
                        const SizedBox(height: 9),
                        Wrap(
                          spacing: 9,
                          runSpacing: 5,
                          crossAxisAlignment:
                              WrapCrossAlignment.center,
                          children: [
                            if (scripture.isNotEmpty)
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.menu_book_rounded,
                                    color: kGold,
                                    size: 13,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    scripture,
                                    style: const TextStyle(
                                      color: Color(0xFF777B85),
                                      fontSize: 10,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            if (duration.isNotEmpty)
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.access_time_rounded,
                                    color: kGold,
                                    size: 13,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    duration,
                                    style: const TextStyle(
                                      color: Color(0xFF777B85),
                                      fontSize: 10,
                                    ),
                                  ),
                                ],
                              ),
                          ],
                        ),
                      ],
                      if (!playable) ...[
                        const SizedBox(height: 7),
                        const Text(
                          'Audio not available yet',
                          style: TextStyle(
                            color: Colors.orange,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  width: 39,
                  height: 39,
                  decoration: BoxDecoration(
                    color: playable
                        ? kBlue
                        : Colors.grey.shade300,
                    shape: BoxShape.circle,
                    boxShadow: playable
                        ? [
                            BoxShadow(
                              color: kBlue.withValues(alpha: 0.2),
                              blurRadius: 8,
                              offset: const Offset(0, 3),
                            ),
                          ]
                        : null,
                  ),
                  child: Icon(
                    playable
                        ? Icons.play_arrow_rounded
                        : Icons.lock_clock_outlined,
                    color: playable ? Colors.white : Colors.grey,
                    size: 25,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ============================================================
  // SECTION HEADING
  // ============================================================

  Widget _sectionHeading() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 5, 18, 14),
      child: Row(
        children: [
          Container(
            width: 4,
            height: 21,
            decoration: BoxDecoration(
              color: kGold,
              borderRadius: BorderRadius.circular(5),
            ),
          ),
          const SizedBox(width: 9),
          const Text(
            'EPISODE COLLECTION',
            style: TextStyle(
              color: Color(0xFF17316F),
              fontSize: 13,
              fontWeight: FontWeight.w900,
              letterSpacing: 1.5,
            ),
          ),
          const Spacer(),
          Text(
            '${_selectedEpisodes.length} AVAILABLE',
            style: TextStyle(
              color: kBlue.withValues(alpha: 0.55),
              fontSize: 9,
              fontWeight: FontWeight.bold,
              letterSpacing: 0.8,
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // EMPTY STATE
  // ============================================================

  Widget _emptyState() {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(28),
      children: const [
        SizedBox(height: 55),
        Icon(
          Icons.library_music_outlined,
          size: 64,
          color: kBlue,
        ),
        SizedBox(height: 14),
        Text(
          'No published episodes yet',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: kBlue,
            fontWeight: FontWeight.bold,
            fontSize: 18,
          ),
        ),
        SizedBox(height: 8),
        Text(
          'New Relationship Series episodes will appear here '
          'when they are published.',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: Colors.black54,
            height: 1.5,
          ),
        ),
      ],
    );
  }

  // ============================================================
  // MAIN SCREEN
  // ============================================================

  @override
  Widget build(BuildContext context) {
    final episodes = _selectedEpisodes;

    return Scaffold(
      backgroundColor: kBg,
      appBar: AppBar(
        title: const Text('Relationship Series'),
        actions: [
          IconButton(
            tooltip: 'Refresh episodes',
            onPressed: _loading ? null : _loadSeries,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: _loading
          ? const Center(
              child: CircularProgressIndicator(
                color: kGold,
              ),
            )
          : _error != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.cloud_off_outlined,
                          color: kBlue,
                          size: 52,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          _error!,
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 16),
                        FilledButton.icon(
                          onPressed: _loadSeries,
                          icon: const Icon(Icons.refresh),
                          label: const Text('Try again'),
                        ),
                      ],
                    ),
                  ),
                )
              : RefreshIndicator(
                  color: kBlue,
                  onRefresh: _loadSeries,
                  child: _series.isEmpty
                      ? _emptyState()
                      : ListView(
                          physics:
                              const AlwaysScrollableScrollPhysics(),
                          padding: const EdgeInsets.only(
                            bottom: 35,
                          ),
                          children: [
                            _seriesHeader(),

                            if (_series.length > 1)
                              Padding(
                                padding:
                                    const EdgeInsets.symmetric(
                                  horizontal: 14,
                                ),
                                child:
                                    DropdownButtonFormField<String>(
                                  value: _value(
                                    _selectedSeries?['seriesId'],
                                  ),
                                  decoration:
                                      const InputDecoration(
                                    labelText: 'Choose a series',
                                    filled: true,
                                    fillColor: Colors.white,
                                  ),
                                  items: _series.map((series) {
                                    return DropdownMenuItem<String>(
                                      value: _value(
                                        series['seriesId'],
                                      ),
                                      child: Text(
                                        _value(
                                          series['title'],
                                          'Untitled series',
                                        ),
                                        overflow:
                                            TextOverflow.ellipsis,
                                      ),
                                    );
                                  }).toList(),
                                  onChanged: (value) {
                                    if (value == null) return;

                                    setState(() {
                                      _selectedSeries =
                                          _series.firstWhere(
                                        (item) =>
                                            _value(
                                              item['seriesId'],
                                            ) ==
                                            value,
                                      );
                                    });
                                  },
                                ),
                              ),

                            _sectionHeading(),

                            if (episodes.isEmpty)
                              SizedBox(
                                height: 250,
                                child: _emptyState(),
                              )
                            else
                              ...episodes.asMap().entries.map(
                                (entry) => _episodeTile(
                                  entry.value,
                                  entry.key,
                                ),
                              ),
                          ],
                        ),
                ),
    );
  }
}
