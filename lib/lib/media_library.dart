import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'helpers.dart';
import 'audio_player_service.dart';
import 'audio_player_page.dart';
import 'video_media_page.dart';

class MediaLibraryPage extends StatefulWidget {
  const MediaLibraryPage({super.key});
  @override
  State<MediaLibraryPage> createState() => _MediaLibraryPageState();
}

class _MediaLibraryPageState extends State<MediaLibraryPage> {
  static const String _worker = 
      'https://graceway-live.gracewayandhealingministries.workers.dev';

  bool _loading = true;
  List<Map<String, dynamic>> _items = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final r = await http.get(Uri.parse('$_worker/media_list'))
          .timeout(const Duration(seconds: 15));
      final decoded = jsonDecode(r.body);
      if (decoded is Map && decoded['items'] is List) {
        _items = (decoded['items'] as List)
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
      }
    } catch (e) {
      debugPrint('Media load error: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _open(Map<String, dynamic> item) async {
    final type = item['type']?.toString() ?? 'audio';
    if (type == 'video') {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => VideoMediaPage(
            title: item['title']?.toString() ?? 'Video',
            videoUrl: item['url']?.toString() ?? '',
          ),
        ),
      );
    } else {
      final audioItems = _items
          .where((i) => (i['type']?.toString() ?? 'audio') == 'audio')
          .map((i) => AudioItem(
                id: i['id'].toString(),
                title: i['title']?.toString() ?? 'Untitled',
                artist: i['speaker']?.toString() ?? 'Graceway',
                audioUrl: i['url'].toString(),
                artworkUrl: i['artwork']?.toString(),
                album: i['album']?.toString() ?? 'Sermons',
              ))
          .toList();
      final idx = audioItems.indexWhere((a) => a.id == item['id'].toString());
      await AudioPlayerService.instance
          .playList(audioItems, startIndex: idx < 0 ? 0 : idx);
      if (!mounted) return;
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => AudioPlayerPage(item: AudioPlayerService.instance.current!),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kBg,
      appBar: AppBar(title: const Text('Sermons & Media')),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: kGold))
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView.builder(
                padding: const EdgeInsets.all(12),
                itemCount: _items.length,
                itemBuilder: (context, i) {
                  final item = _items[i];
                  final isVideo = item['type'] == 'video';
                  return Card(
                    margin: const EdgeInsets.only(bottom: 10),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: ListTile(
                      leading: CircleAvatar(
                        backgroundColor: kBlue,
                        foregroundColor: kGold,
                        child: Icon(isVideo ? Icons.videocam : Icons.headphones),
                      ),
                      title: Text(
                        item['title']?.toString() ?? 'Untitled',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      subtitle: Text(
                        '${item['speaker'] ?? ''} • ${item['date'] ?? ''}',
                      ),
                      trailing: const Icon(Icons.play_circle_fill, color: kBlue),
                      onTap: () => _open(item),
                    ),
                  );
                },
              ),
            ),
    );
  }
}
