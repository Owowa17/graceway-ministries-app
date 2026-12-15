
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
  bool _isSevere = false;

  String? _error;
  String? _audioError;
  String? _audioUrl;
  String? _prayerText;

  @override
  void initState() {
    super.initState();

    _playbackSub = _audioPlayer.playbackEventStream.listen(
      (_) {},
      onError: (Object error, StackTrace stackTrace) {
        debugPrint('Graceway audio playback error: $error');

        if (!mounted) return;

        setState(() {
          _audioLoading = false;
          _audioError =
              'Your prayer is ready, but the voice could not play. '
              'Please try again.';
        });
      },
    );
  }

  // Safely decode the Apps Script response.
  // Never print the full response because it may contain private prayers.
  Map<String, dynamic> _decodeResponse(http.Response response) {
    final body = response.body.trim();

    if (body.isEmpty) {
      throw Exception(
        'The server returned an empty response. '
        'Please check your internet connection and try again.',
      );
    }

    dynamic decoded;

    try {
      decoded = jsonDecode(body);
    } catch (_) {
      throw Exception(
        'The server returned an invalid response '
        '(HTTP ${response.statusCode}). '
        'Please check your Apps Script deployment.',
      );
    }

    if (decoded is! Map) {
      throw Exception(
        'Unexpected server response. '
        'The server must return a JSON object.',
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

    if (text.length < 3) {
      setState(() {
        _error = 'Please enter a little more detail.';
      });
      return;
    }

    if (_loading) return;

    try {
      await _audioPlayer.stop();
    } catch (e) {
      debugPrint('Graceway audio stop error: $e');
    }

    if (!mounted) return;

    setState(() {
      _loading = true;
      _audioLoading = false;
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

      if (data['status'] != 'success') {
        throw Exception(
          (data['message'] ??
                  data['error'] ??
                  'Failed to generate your prayer.')
              .toString(),
        );
      }

      final prayer =
          (data['prayerText'] ?? '').toString().trim();

      if (prayer.isEmpty) {
        throw Exception(
          'The AI server responded successfully, '
          'but no prayer text was returned.',
        );
      }

      final audioUrl =
          (data['audioUrl'] ?? '').toString().trim();

      final audioMessage =
          (data['audioMessage'] ?? '').toString().trim();

      final severeValue = data['isSevere'];

      final isSevere = severeValue == true ||
          severeValue.toString().toLowerCase() == 'true';

      if (!mounted) return;

      setState(() {
        _prayerText = prayer;
        _isSevere = isSevere;
        _audioUrl = _isValidAudioUrl(audioUrl)
            ? audioUrl
            : null;
        _loading = false;

        if (audioUrl.isEmpty || !_isValidAudioUrl(audioUrl)) {
          _audioError = audioMessage.isNotEmpty
              ? audioMessage
              : 'Your prayer is ready. Voice audio is unavailable.';
        }
      });

      // Prayer text is displayed independently of audio.
      if (_audioUrl != null) {
        await _playAudio(_audioUrl!);
      }
    } on TimeoutException {
      if (!mounted) return;

      setState(() {
        _loading = false;
        _error =
            'The request took too long. Please check your internet '
            'connection and try again.';
      });
    } catch (e) {
      debugPrint('Graceway AI Prayer error: $e');

      if (!mounted) return;

      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
        _loading = false;
      });
    }
  }

  bool _isValidAudioUrl(String url) {
    final uri = Uri.tryParse(url);

    return uri != null &&
        uri.scheme == 'https' &&
        uri.host.isNotEmpty;
  }

  Future<void> _playAudio(String url) async {
    if (!_isValidAudioUrl(url)) {
      if (!mounted) return;

      setState(() {
        _audioError = 'The voice link is missing or invalid.';
        _audioLoading = false;
      });
      return;
    }

    if (!mounted) return;

    setState(() {
      _audioLoading = true;
      _audioError = null;
    });

    try {
      await _audioPlayer.stop();

      await _audioPlayer
          .setUrl(url)
          .timeout(const Duration(seconds: 45));

      if (!mounted) return;

      setState(() {
        _audioLoading = false;
      });

      // Playback is handled separately so the prayer remains visible.
      unawaited(_startPlayback());
    } on TimeoutException {
      if (!mounted) return;

      setState(() {
        _audioLoading = false;
        _audioError =
            'Loading the voice took too long. Please try again.';
      });
    } catch (e) {
      debugPrint('Graceway audio loading error: $e');

      if (!mounted) return;

      setState(() {
        _audioLoading = false;
        _audioError =
            'Your prayer is ready, but the voice could not load. '
            'Please try again.';
      });
    }
  }

  Future<void> _startPlayback() async {
    try {
      await _audioPlayer.play();
    } catch (e) {
      debugPrint('Graceway audio playback failed: $e');

      if (!mounted) return;

      setState(() {
        _audioLoading = false;
        _audioError =
            'Your prayer is ready, but the voice could not play. '
            'Please try again.';
      });
    }
  }

  Future<void> _openAudioLink() async {
    final url = _audioUrl;

    if (url == null || !_isValidAudioUrl(url)) return;

    try {
      final opened = await launchUrl(
        Uri.parse(url),
        mode: LaunchMode.externalApplication,
      );

      if (!opened) {
        throw Exception('Unable to open audio link.');
      }
    } catch (e) {
      debugPrint('Graceway audio link error: $e');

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
    unawaited(_audioPlayer.dispose());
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
                  padding: const EdgeInsets.symmetric(vertical: 18),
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
                    : const Icon(Icons.volunteer_activism),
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
                  border: Border.all(color: Colors.red.shade200),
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
                    border: Border.all(color: Colors.red),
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
                          height: 1.4,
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
                            _audioUrl == null
                          )
                              ? null
                              : () => _playAudio(_audioUrl!),
                          icon: const Icon(Icons.replay),
                          label: const Text('Play again'),
                        ),

                        if (_audioError != null &&
                            _audioUrl != null)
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
