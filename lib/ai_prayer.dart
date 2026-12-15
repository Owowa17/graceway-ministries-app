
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

  bool _loading = false;
  bool _audioLoading = false;

  String? _error;
  String? _audioError;
  String? _audioUrl;
  String? _prayerText;

  bool _isSevere = false;

  @override
  void initState() {
    super.initState();

    _playbackSub = _audioPlayer.playbackEventStream.listen(
      (_) {},
      onError: (Object error, StackTrace stackTrace) {
        debugPrint('Graceway audio error: $error');

        if (!mounted) return;

        setState(() {
          _audioLoading = false;
          _audioError =
              'Your prayer is ready, but the voice could not play.';
        });
      },
    );
  }

  // Safely decode the server response.
  Map<String, dynamic> _decodeResponse(http.Response response) {
    final body = response.body.trim();

    debugPrint('AI Prayer HTTP status: ${response.statusCode}');
    debugPrint('AI Prayer response: $body');

    if (body.isEmpty) {
      throw Exception(
        'The AI server returned an empty response. '
        'Please check your backend URL and server logs.',
      );
    }

    dynamic decoded;

    try {
      decoded = jsonDecode(body);
    } catch (_) {
      final preview = body.length > 300
          ? body.substring(0, 300)
          : body;

      throw Exception(
        'The AI server returned an invalid response '
        '(HTTP ${response.statusCode}). '
        'Server response: $preview',
      );
    }

    if (decoded is! Map) {
      throw Exception(
        'Unexpected server response. The server must return a JSON object.',
      );
    }

    final data = Map<String, dynamic>.from(decoded);

    if (response.statusCode < 200 ||
        response.statusCode >= 300) {
      throw Exception(
        (data['message'] ??
                data['error'] ??
                'Server error: HTTP ${response.statusCode}')
            .toString(),
      );
    }

    return data;
  }

  Future<void> _submit() async {
    final text = _controller.text.trim();

    if (text.isEmpty) {
      setState(() {
        _error = 'Please tell us what is on your heart first.';
      });
      return;
    }

    if (_loading) return;

    try {
      await _audioPlayer.stop();
    } catch (e) {
      debugPrint('Audio stop error: $e');
    }

    if (!mounted) return;

    setState(() {
      _loading = true;
      _error = null;
      _audioError = null;
      _audioUrl = null;
      _prayerText = null;
      _isSevere = false;
    });

    try {
      final uri = Uri.parse(kScriptUrl);

      final response = await http
          .post(
            uri,
            headers: {
              'Accept': 'application/json',
            },
            body: {
              'type': 'generate_ai_prayer',
              'requestText': text,
            },
          )
          .timeout(const Duration(seconds: 90));

      final data = _decodeResponse(response);

      if (!mounted) return;

      if (data['status'] != 'success') {
        throw Exception(
          (data['message'] ??
                  data['error'] ??
                  'Failed to generate your prayer.')
              .toString(),
        );
      }

      final prayer = (data['prayerText'] ?? '').toString().trim();

      if (prayer.isEmpty) {
        throw Exception(
          'The AI server responded successfully, '
          'but no prayer text was returned.',
        );
      }

      final audioUrl = (data['audioUrl'] ?? '').toString().trim();

      debugPrint('AI Prayer audio URL: $audioUrl');

      setState(() {
        _prayerText = prayer;
        _isSevere = data['isSevere'] == true;
        _audioUrl = audioUrl.isNotEmpty ? audioUrl : null;
        _loading = false;
      });

      // Generate/show the prayer first.
      // Audio is handled separately so it cannot block the prayer.
      if (audioUrl.isNotEmpty) {
        await _playAudio(audioUrl);
      } else {
        setState(() {
          _audioError = 'Your prayer is ready. Voice audio is unavailable.';
        });
      }
    } catch (e) {
      debugPrint('AI Prayer generation error: $e');

      if (!mounted) return;

      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
        _loading = false;
      });
    }
  }

  Future<void> _playAudio(String url) async {
    if (!url.startsWith('https://')) {
      if (!mounted) return;

      setState(() {
        _audioError = 'The voice link is missing or invalid.';
      });
      return;
    }

    if (!mounted) return;

    setState(() {
      _audioLoading = true;
      _audioError = null;
    });

    try {
      await _audioPlayer
          .setUrl(url)
          .timeout(const Duration(seconds: 45));

      if (!mounted) return;

      setState(() {
        _audioLoading = false;
      });

      // Do not await play(): it completes when playback ends.
      unawaited(_audioPlayer.play());
    } catch (e) {
      debugPrint('Graceway audio playback error: $e');

      if (!mounted) return;

      setState(() {
        _audioLoading = false;
        _audioError =
            'Your prayer is ready, but the voice could not play. '
            'You can try again.';
      });
    }
  }

  Future<void> _openAudioLink() async {
    final url = _audioUrl;

    if (url == null || url.isEmpty) return;

    try {
      await launchUrl(
        Uri.parse(url),
        mode: LaunchMode.externalApplication,
      );
    } catch (e) {
      debugPrint('Could not open audio link: $e');

      if (!mounted) return;

      setState(() {
        _audioError = 'Unable to open the audio link.';
      });
    }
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
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: kBlue,
              ),
            ),

            const SizedBox(height: 8),

            const Text(
              'Type your situation below. Our AI will pray with you instantly.',
              style: TextStyle(
                color: Colors.black54,
                fontSize: 16,
                height: 1.5,
              ),
            ),

            const SizedBox(height: 20),

            TextField(
              controller: _controller,
              maxLines: 4,
              maxLength: 2000,
              enabled: !_loading,
              decoration: InputDecoration(
                hintText: 'I am feeling anxious about...',
                filled: true,
                fillColor: Colors.white,
                contentPadding: const EdgeInsets.all(20),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(15),
                  borderSide: const BorderSide(
                    color: kBlue,
                    width: 2,
                  ),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(15),
                  borderSide: const BorderSide(
                    color: kBlue,
                    width: 2,
                  ),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(15),
                  borderSide: const BorderSide(
                    color: kBlue,
                    width: 2,
                  ),
                ),
              ),
            ),

            const SizedBox(height: 20),

            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: kBlue,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(
                    vertical: 18,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(40),
                  ),
                ),
                onPressed: _loading ? null : _submit,
                icon: _loading
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          color: Colors.white,
                          strokeWidth: 2,
                        ),
                      )
                    : const Icon(Icons.mic),
                label: Text(
                  _loading ? 'Generating Prayer...' : 'Pray with Me',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),

            if (_error != null) ...[
              const SizedBox(height: 20),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.red.shade50,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: Colors.red.shade200,
                  ),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.error_outline,
                      color: Colors.red,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        _error!,
                        style: const TextStyle(
                          color: Colors.red,
                          height: 1.4,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],

            if (_prayerText != null) ...[
              const SizedBox(height: 30),

              // PASTORAL CARE ALERT
              if (_isSevere) ...[
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.red.shade50,
                    border: Border.all(
                      color: Colors.red,
                    ),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.warning_amber_rounded,
                            color: Colors.red,
                          ),
                          SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'We are here for you.',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                color: Colors.red,
                              ),
                            ),
                          ),
                        ],
                      ),
                      SizedBox(height: 8),
                      Text(
                        'Please reach out directly to our pastoral team. '
                        'This app is not monitored continuously. '
                        'If you are in immediate danger, contact local '
                        'emergency services or someone you trust. '
                        'You can also call our care line: 08120174348.',
                        style: TextStyle(
                          color: Colors.red,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
              ],

              // PRAYER DISPLAY
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: kGold.withValues(alpha: 0.5),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Row(
                      children: [
                        Icon(
                          Icons.volunteer_activism,
                          color: kGold,
                        ),
                        SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Your Prayer',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: kBlue,
                              fontSize: 17,
                            ),
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 16),

                    Text(
                      _prayerText!,
                      style: const TextStyle(
                        fontSize: 16,
                        height: 1.7,
                        fontStyle: FontStyle.italic,
                      ),
                    ),

                    const SizedBox(height: 20),

                    const Divider(),

                    const SizedBox(height: 12),

                    const Row(
                      children: [
                        Icon(
                          Icons.volume_up,
                          color: kGold,
                        ),
                        SizedBox(width: 8),
                        Text(
                          'Listen to your prayer',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            color: kBlue,
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 16),

                    if (_audioLoading)
                      const Row(
                        children: [
                          SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                            ),
                          ),
                          SizedBox(width: 10),
                          Text(
                            'Loading the voice...',
                            style: TextStyle(
                              color: Colors.black54,
                            ),
                          ),
                        ],
                      ),

                    if (_audioError != null) ...[
                      Text(
                        _audioError!,
                        style: const TextStyle(
                          color: Colors.deepOrange,
                        ),
                      ),
                      const SizedBox(height: 8),
                    ],

                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        OutlinedButton.icon(
                          onPressed: (
                            _audioLoading ||
                            _audioUrl == null ||
                            _audioUrl!.isEmpty
                          )
                              ? null
                              : () => _playAudio(_audioUrl!),
                          icon: const Icon(Icons.replay),
                          label: const Text('Play again'),
                        ),

                        if (_audioError != null &&
                            _audioUrl != null &&
                            _audioUrl!.isNotEmpty)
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
