import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:just_audio/just_audio.dart';
import 'package:url_launcher/url_launcher.dart';
import 'helpers.dart';

class AiPrayerPage extends StatefulWidget {
  const AiPrayerPage({super.key});

  @override
  State<AiPrayerPage> createState() => _AiPrayerPageState();
}

class _AiPrayerPageState extends State<AiPrayerPage> {
  final TextEditingController _controller = TextEditingController();
  final AudioPlayer _audioPlayer = AudioPlayer();
  StreamSubscription<PlaybackEvent>? _playbackSub;

  bool _loading = false; // waiting for the prayer text from the server
  bool _audioLoading = false; // loading the voice
  String? _error;
  String? _audioError;
  String? _audioUrl;
  String? _prayerText;
  bool _isSevere = false;

  @override
  void initState() {
    super.initState();
    // just_audio reports playback problems on the error channel of this stream.
    _playbackSub = _audioPlayer.playbackEventStream.listen(
      (_) {},
      onError: (Object e, StackTrace st) {
        debugPrint('Audio player error: $e');
        if (!mounted) return;
        setState(() {
          _audioLoading = false;
          _audioError = 'Your prayer is ready, but the voice could not play.';
        });
      },
    );
  }

  Future<void> _submit() async {
    final text = _controller.text.trim();
    if (text.isEmpty) return;

    await _audioPlayer.stop();

    setState(() {
      _loading = true;
      _error = null;
      _audioError = null;
      _audioUrl = null;
      _prayerText = null;
      _isSevere = false;
    });

    Map<String, dynamic> data;
    try {
      final res = await http.post(
        Uri.parse(kScriptUrl),
        body: {
          'type': 'generate_ai_prayer',
          'requestText': text,
        },
      ).timeout(const Duration(seconds: 90));

      data = jsonDecode(res.body) as Map<String, dynamic>;
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Network error: $e';
        _loading = false;
      });
      return;
    }

    if (!mounted) return;

    if (data['status'] != 'success') {
      setState(() {
        _error = (data['message'] ?? 'Failed to generate prayer').toString();
        _loading = false;
      });
      return;
    }

    final audioUrl = (data['audioUrl'] ?? '').toString();
    debugPrint('AI Prayer audioUrl: $audioUrl');

    // The text is ready, so unlock the button now.
    // The voice loads separately and can no longer freeze the screen.
    setState(() {
      _prayerText = (data['prayerText'] ?? '').toString();
      _isSevere = data['isSevere'] == true;
      _audioUrl = audioUrl;
      _loading = false;
    });

    await _playAudio(audioUrl);
  }

  Future<void> _playAudio(String url) async {
    if (!url.startsWith('https://')) {
      setState(() => _audioError = 'The voice link is missing or invalid.');
      return;
    }

    setState(() {
      _audioLoading = true;
      _audioError = null;
    });

    try {
      await _audioPlayer.setUrl(url).timeout(const Duration(seconds: 45));
      if (!mounted) return;
      setState(() => _audioLoading = false);

      // Do not await play(): it only finishes when the audio ends.
      unawaited(_audioPlayer.play());
    } catch (e) {
      debugPrint('Audio error: $e');
      if (!mounted) return;
      setState(() {
        _audioLoading = false;
        _audioError = 'Your prayer is ready, but the voice could not play.';
      });
    }
  }

  Future<void> _openAudioLink() async {
    final url = _audioUrl;
    if (url == null || url.isEmpty) return;
    try {
      await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    } catch (_) {}
  }

  @override
  void dispose() {
    _playbackSub?.cancel();
    _controller.dispose();
    _audioPlayer.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kBg,
      appBar: AppBar(
        title: const Text('AI Prayer Companion'),
        backgroundColor: kBlue,
        foregroundColor: Colors.white,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'What is on your heart today?',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: kBlue),
            ),
            const SizedBox(height: 8),
            const Text(
              'Type your situation below. Our AI will pray with you instantly.',
              style: TextStyle(color: Colors.black54),
            ),
            const SizedBox(height: 20),

            TextField(
              controller: _controller,
              maxLines: 4,
              decoration: InputDecoration(
                hintText: 'I am feeling anxious about...',
                filled: true,
                fillColor: Colors.white,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(15)),
              ),
            ),
            const SizedBox(height: 20),

            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: kBlue,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                ),
                onPressed: _loading ? null : _submit,
                icon: _loading
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(color: Colors.white),
                      )
                    : const Icon(Icons.mic),
                label: Text(_loading ? 'Generating Prayer...' : 'Pray with Me'),
              ),
            ),

            if (_error != null) ...[
              const SizedBox(height: 20),
              Text(_error!, style: const TextStyle(color: Colors.red)),
            ],

            if (_prayerText != null) ...[
              const SizedBox(height: 30),

              // SEVERE ALERT BANNER
              if (_isSevere) ...[
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.red.shade50,
                    border: Border.all(color: Colors.red),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.warning_amber_rounded, color: Colors.red),
                          SizedBox(width: 8),
                          Text('We are here for you.', style: TextStyle(fontWeight: FontWeight.bold, color: Colors.red)),
                        ],
                      ),
                      SizedBox(height: 8),
                      Text(
                        'Our pastoral team has been notified and will reach out. If you are in immediate danger, please call our care line: 08120174348.',
                        style: TextStyle(color: Colors.red, height: 1.4),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
              ],

              // PRAYER DISPLAY
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: kGold.withValues(alpha: 0.5)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Row(
                      children: [
                        Icon(Icons.volume_up, color: kGold),
                        SizedBox(width: 8),
                        Text('Listen to your prayer', style: TextStyle(fontWeight: FontWeight.bold, color: kBlue)),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Text(
                      _prayerText!,
                      style: const TextStyle(fontSize: 16, height: 1.6, fontStyle: FontStyle.italic),
                    ),
                    const SizedBox(height: 16),

                    // VOICE STATUS AND CONTROLS
                    if (_audioLoading)
                      const Row(
                        children: [
                          SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                          SizedBox(width: 10),
                          Text('Loading the voice...', style: TextStyle(color: Colors.black54)),
                        ],
                      ),
                    if (_audioError != null) ...[
                      Text(_audioError!, style: const TextStyle(color: Colors.deepOrange)),
                      const SizedBox(height: 8),
                      if (_audioUrl != null && _audioUrl!.isNotEmpty)
                        SelectableText(
                          'Audio link: $_audioUrl',
                          style: const TextStyle(fontSize: 11, color: Colors.black45),
                        ),
                      const SizedBox(height: 8),
                    ],
                    Wrap(
                      spacing: 8,
                      children: [
                        OutlinedButton.icon(
                          onPressed: (_audioLoading || _audioUrl == null || _audioUrl!.isEmpty)
                              ? null
                              : () => _playAudio(_audioUrl!),
                          icon: const Icon(Icons.replay),
                          label: const Text('Play again'),
                        ),
                        if (_audioError != null && _audioUrl != null && _audioUrl!.isNotEmpty)
                          OutlinedButton.icon(
                            onPressed: _openAudioLink,
                            icon: const Icon(Icons.open_in_new),
                            label: const Text('Open audio link'),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
