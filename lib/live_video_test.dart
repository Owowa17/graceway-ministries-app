import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:livekit_client/livekit_client.dart';
import 'helpers.dart';

class LiveVideoTestPage extends StatefulWidget {
  const LiveVideoTestPage({super.key});

  @override
  State<LiveVideoTestPage> createState() => _LiveVideoTestPageState();
}

class _LiveVideoTestPageState extends State<LiveVideoTestPage> {
  Room? _room;
  bool _isConnecting = true;
  bool _connected = false;
  String _status = 'Connecting to LiveKit...';

  // Replace with your real Worker URL (shown on the Worker's page in Cloudflare)
  static const String _workerUrl =
      'https://graceway-live-api.YOUR-SUBDOMAIN.workers.dev';

  // Same value as GRACEWAY_TEST_SECRET in Cloudflare.
  // Test only: anyone can extract this from the APK. Remove after testing.
  static const String _testSecret = 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJBUElRd3hzUlhFSFNZckMiLCJzdWIiOiJncmFjZXdheS1ob3N0IiwibmJmIjoxNzk2NDg1ODMxLCJleHAiOjE3OTY0OTMwMzEsInZpZGVvIjp7InJvb20iOiJncmFjZXdheS10ZXN0Iiwicm9vbUpvaW4iOnRydWUsImNhblB1Ymxpc2giOnRydWUsImNhblB1Ymxpc2hEYXRhIjp0cnVlLCJjYW5TdWJzY3JpYmUiOnRydWV9fQ.brKlHS3NKNZ8Z-Z5V7g22Trd2Yb3K2mD9lH6AZdmQLc';

  @override
  void initState() {
    super.initState();
    _connectToRoom();
  }

  Future<Map<String, dynamic>> _fetchToken() async {
    final response = await http
        .post(
          Uri.parse('$_workerUrl/token'),
          headers: {
            'Content-Type': 'application/json',
            'X-Graceway-Test-Secret': _testSecret,
          },
          body: jsonEncode({
            'roomName': 'test',
            'participantName': 'app_user',
            'role': 'viewer',
          }),
        )
        .timeout(const Duration(seconds: 15));

    final data = jsonDecode(response.body);
    if (response.statusCode != 200 || data is! Map<String, dynamic>) {
      final msg = data is Map ? data['error'] : response.body;
      throw Exception('Token request failed (${response.statusCode}): $msg');
    }
    return data;
  }

  Future<void> _connectToRoom() async {
    try {
      final data = await _fetchToken();
      final room = Room();

      await room.connect(
        data['serverUrl'] as String,
        data['token'] as String,
      );

      if (!mounted) {
        await room.disconnect();
        await room.dispose();
        return;
      }

      setState(() {
        _room = room;
        _isConnecting = false;
        _connected = true;
        _status = 'Connected! Room: ${room.name ?? data['roomName']}';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isConnecting = false;
        _connected = false;
        _status = 'Connection Failed: $e';
      });
    }
  }

  @override
  void dispose() {
    final room = _room;
    if (room != null) {
      room.disconnect();
      room.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kBg,
      appBar: AppBar(title: const Text('LiveKit Connection Test')),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (_isConnecting)
                const CircularProgressIndicator(color: kBlue)
              else
                Icon(
                  _connected ? Icons.check_circle : Icons.error,
                  size: 80,
                  color: _connected ? Colors.green : Colors.red,
                ),
              const SizedBox(height: 20),
              Text(
                _status,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
