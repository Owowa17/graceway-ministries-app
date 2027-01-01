
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import 'audio_player_page.dart';
import 'audio_player_service.dart';
import 'helpers.dart';

// ============================================================
// GRACEWAY & HEALING MINISTRIES
// RELATIONSHIP SERIES
// Uses Apps Script get_relationship_series endpoint.
// Uses the existing shared AudioPlayerService.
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

  bool _validUrl(dynamic value) {
    final uri = Uri.tryParse(value?.toString().trim() ?? '');

    return uri != null &&
        (uri.scheme == 'https' || uri.scheme == 'http') &&
        uri.host.isNotEmpty;
  }

  String _value(dynamic value, [String fallback = '']) {
    final result = value?.toString().trim() ?? '';
    return result.isEmpty ? fallback : result;
  }

  int _episodeNumber(Map<String, dynamic> episode) {
    return int.tryParse(
          _value(episode['episodeNumber'], '0'),
        ) ??
        0;
  }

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

      final response = await _sendRequest(
        client,
        request,
      );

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
      final rawEpisodes = decoded['episodes'];

      final series = <Map<String, dynamic>>[];
      final episodes = <Map<String, dynamic>>[];

      if (rawSeries is List) {
        for (final item in rawSeries) {
          if (item is Map) {
            series.add(Map<String, dynamic>.from(item));
          }
        }
      }

      if (rawEpisodes is List) {
        for (final item in rawEpisodes) {
          if (item is Map) {
            final episode = Map<String, dynamic>.from(item);

            final status = _value(
              episode['status'],
            ).toLowerCase();

            if (status == 'published') {
              episodes.add(episode);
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
          _selectedSeries = series.first;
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

  Future<http.Response> _sendRequest(
    http.Client client,
    http.Request request,
  ) async {
    final streamed = await client.send(request).timeout(_timeout);

    if (streamed.statusCode == 301 ||
        streamed.statusCode == 302 ||
        streamed.statusCode == 303) {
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

      return http.Response.fromStream(
        await client.send(redirected).timeout(_timeout),
      ).timeout(_timeout);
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

  List<Map<String, dynamic>> get _selectedEpisodes {
    final selectedId = _value(_selectedSeries?['seriesId']);

    return _episodes.where((episode) {
      return _value(episode['seriesId']) == selectedId;
    }).toList();
  }

  List<AudioItem> _buildPlaylist() {
    return _selectedEpisodes
        .where((episode) => _validUrl(episode['audioUrl']))
        .map((episode) {
      return AudioItem(
        id: _value(episode['episodeId']),
        title: _value(episode['title'], 'Relationship Episode'),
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

  String _duration(dynamic value) {
    final seconds = int.tryParse(value?.toString() ?? '');

    if (seconds == null || seconds <= 0) {
      return '';
    }

    final minutes = seconds ~/ 60;
    final remaining = seconds % 60;

    if (minutes == 0) return '${remaining}s';

    return '${minutes}m ${remaining}s';
  }

  Widget _seriesHeader() {
    final title = _value(
      _selectedSeries?['title'],
      'Relationship Series',
    );

    final description = _value(
      _selectedSeries?['description'],
      'Biblical wisdom for healthy and lasting relationships.',
    );

    final thumbnail = _value(
      _selectedSeries?['thumbnailUrl'],
    );

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.all(14),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [kBlue, Color(0xFF244E9D)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: thumbnail.isNotEmpty && _validUrl(thumbnail)
                    ? Image.network(
                        thumbnail,
                        width: 68,
                        height: 68,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) =>
                            _seriesIcon(),
                      )
                    : _seriesIcon(),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 19,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            description,
            style: const TextStyle(
              color: Colors.white70,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              const Icon(
                Icons.headphones,
                color: kGold,
                size: 17,
              ),
              const SizedBox(width: 6),
              Text(
                '${_selectedEpisodes.length} published episodes',
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _seriesIcon() {
    return Container(
      width: 68,
      height: 68,
      color: Colors.white.withValues(alpha: 0.15),
      child: const Icon(
        Icons.favorite_rounded,
        color: kGold,
        size: 38,
      ),
    );
  }

  Widget _episodeTile(
    Map<String, dynamic> episode,
    int index,
  ) {
    final title = _value(
      episode['title'],
      'Episode ${index + 1}',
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

    final playable = _validUrl(episode['audioUrl']);

    final details = <String>[
      if (scripture.isNotEmpty) scripture,
      if (duration.isNotEmpty) duration,
    ].join(' • ');

    return Card(
      margin: const EdgeInsets.only(
        left: 14,
        right: 14,
        bottom: 10,
      ),
      elevation: 1.5,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 7,
        ),
        leading: CircleAvatar(
          backgroundColor: kBlue,
          foregroundColor: kGold,
          child: Text(
            '${_episodeNumber(episode) > 0 ? _episodeNumber(episode) : index + 1}',
            style: const TextStyle(
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        title: Text(
          title,
          style: const TextStyle(
            color: kBlue,
            fontWeight: FontWeight.bold,
          ),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (description.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(description),
            ],
            if (details.isNotEmpty) ...[
              const SizedBox(height: 5),
              Text(
                details,
                style: const TextStyle(
                  fontSize: 11,
                  color: Colors.black54,
                ),
              ),
            ],
            if (!playable) ...[
              const SizedBox(height: 5),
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
        trailing: Icon(
          playable
              ? Icons.play_circle_fill_rounded
              : Icons.lock_clock_outlined,
          color: playable ? kBlue : Colors.grey,
          size: 30,
        ),
        onTap: playable ? () => _playEpisode(episode) : null,
      ),
    );
  }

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
              child: CircularProgressIndicator(color: kGold),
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
                          padding: const EdgeInsets.only(bottom: 30),
                          children: [
                            _seriesHeader(),
                            if (_series.length > 1)
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                ),
                                child: DropdownButtonFormField<String>(
                                  value: _value(
                                    _selectedSeries?['seriesId'],
                                  ),
                                  decoration: const InputDecoration(
                                    labelText: 'Choose a series',
                                    filled: true,
                                    fillColor: Colors.white,
                                  ),
                                  items: _series.map((series) {
                                    return DropdownMenuItem<String>(
                                      value: _value(series['seriesId']),
                                      child: Text(
                                        _value(
                                          series['title'],
                                          'Untitled series',
                                        ),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    );
                                  }).toList(),
                                  onChanged: (value) {
                                    if (value == null) return;

                                    setState(() {
                                      _selectedSeries =
                                          _series.firstWhere(
                                        (item) =>
                                            _value(item['seriesId']) ==
                                            value,
                                      );
                                    });
                                  },
                                ),
                              ),
                            Padding(
                              padding: const EdgeInsets.fromLTRB(
                                16,
                                12,
                                16,
                                10,
                              ),
                              child: Text(
                                'EPISODES',
                                style: TextStyle(
                                  color: kBlue.withValues(alpha: 0.75),
                                  fontWeight: FontWeight.bold,
                                  letterSpacing: 1.2,
                                ),
                              ),
                            ),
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
