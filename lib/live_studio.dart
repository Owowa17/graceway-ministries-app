import 'package:flutter/material.dart';
import 'helpers.dart';
import 'broadcast_room.dart';

class GracewayLiveStudioPage extends StatefulWidget {
  const GracewayLiveStudioPage({super.key});

  @override
  State<GracewayLiveStudioPage> createState() => _GracewayLiveStudioPageState();
}

class _GracewayLiveStudioPageState extends State<GracewayLiveStudioPage> {
  final TextEditingController _pinController = TextEditingController();
  bool _isLoading = false;

  Future<void> _startBroadcast() async {
    final pin = _pinController.text.trim();
    if (pin.isEmpty) {
      say(context, 'Please enter the Broadcaster PIN');
      return;
    }

    setState(() => _isLoading = true);

    try {
      // 1. Fetch a broadcaster token from your Cloudflare Worker
      final res = await http.post(
        Uri.parse('https://YOUR_WORKER_URL.workers.dev/token'),
        headers: {
          'Content-Type': 'application/json',
          'X-Graceway-Test-Secret': 'YOUR_TEST_SECRET', // From earlier
        },
        body: jsonEncode({
          'roomName': 'graceway-live',
          'participantName': 'pastor_michael', // Or user's name
          'role': 'broadcaster',
          'broadcasterPin': pin, // ✅ We send the PIN!
        }),
      );

      final data = jsonDecode(res.body);

      if (res.statusCode == 200) {
        // 2. If PIN is correct, open the camera room
        if (!mounted) return;
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => BroadcastRoom(
              token: data['token'],
              serverUrl: data['serverUrl'],
              roomName: data['roomName'],
            ),
          ),
        );
      } else {
        say(context, data['error'] ?? 'Incorrect PIN');
      }
    } catch (e) {
      say(context, 'Network error. Try again.');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kBg,
      appBar: AppBar(
        title: const Text('Graceway Live Studio'),
        backgroundColor: kBlue,
        foregroundColor: Colors.white,
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.lock_outline, size: 60, color: kGold),
              const SizedBox(height: 20),
              const Text(
                'Broadcaster Access Only',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: kBlue),
              ),
              const SizedBox(height: 10),
              const Text(
                'Enter the ministry PIN to start a live broadcast.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.black54),
              ),
              const SizedBox(height: 20),
              TextField(
                controller: _pinController,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'Broadcaster PIN',
                  filled: true,
                  fillColor: Colors.white,
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: kBlue,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                  ),
                  onPressed: _isLoading ? null : _startBroadcast,
                  child: _isLoading 
                      ? const CircularProgressIndicator(color: Colors.white)
                      : const Text('Verify & Go Live'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
