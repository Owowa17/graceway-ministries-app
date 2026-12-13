import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:just_audio/just_audio.dart';
import 'helpers.dart';

class AiPrayerPage extends StatefulWidget {
  const AiPrayerPage({super.key});

  @override
  State<AiPrayerPage> createState() => _AiPrayerPageState();
}

class _AiPrayerPageState extends State<AiPrayerPage> {
  final TextEditingController _controller = TextEditingController();
  final AudioPlayer _audioPlayer = AudioPlayer();
  
  bool _loading = false;
  String? _error;
  String? _prayerText;
  bool _isSevere = false;

  Future<void> _submit() async {
    final text = _controller.text.trim();
    if (text.isEmpty) return;

    setState(() {
      _loading = true;
      _error = null;
      _prayerText = null;
      _isSevere = false;
    });

    final client = http.Client();
    try {
      final request = http.Request('POST', Uri.parse(kScriptUrl));
      
      // ✅ FIXED: Stop automatic redirects so we can handle them manually
      request.followRedirects = false; 
      
      request.bodyFields = {
        'type': 'generate_ai_prayer',
        'requestText': text,
      };

      // ✅ Increased timeout to 60 seconds because AI + TTS takes time
      final streamedResponse = await client.send(request).timeout(const Duration(seconds: 60));

      dynamic data;

      // ✅ Handle the 302 Redirect (Google Apps Script standard)
      if (streamedResponse.statusCode == 302) {
        final redirectUrl = streamedResponse.headers['location'];
        if (redirectUrl != null) {
          final finalResponse = await http.get(Uri.parse(redirectUrl)).timeout(const Duration(seconds: 60));
          data = jsonDecode(finalResponse.body);
        } else {
          throw Exception('Redirect URL missing from Google Apps Script.');
        }
      } 
      // ✅ Handle direct 200 (if redirects are disabled by Google in the future)
      else if (streamedResponse.statusCode == 200) {
        final response = await http.Response.fromStream(streamedResponse);
        data = jsonDecode(response.body);
      } else {
        throw Exception('Server returned HTTP ${streamedResponse.statusCode}');
      }

      if (data['status'] == 'success') {
        setState(() {
          _prayerText = data['prayerText'];
          _isSevere = data['isSevere'] == true;
        });
        // Play the audio
        await _audioPlayer.setUrl(data['audioUrl']);
        _audioPlayer.play();
      } else {
        setState(() => _error = data['message'] ?? 'Failed to generate prayer');
      }
    } catch (e) {
      // ✅ Show the EXACT error in the UI so we can debug if it fails again
      setState(() => _error = 'Error: $e'); 
    } finally {
      client.close();
      setState(() => _loading = false);
    }
  }

  @override
  void dispose() {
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
                icon: _loading ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.white)) : const Icon(Icons.mic),
                label: Text(_loading ? 'Generating Prayer...' : 'Pray with Me'),
              ),
            ),

            if (_error != null) ...[
              const SizedBox(height: 20),
              Text(_error!, style: const TextStyle(color: Colors.red)),
            ],

            if (_prayerText != null) ...[
              const SizedBox(height: 30),
              
              // ✅ SEVERE ALERT BANNER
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
