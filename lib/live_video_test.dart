import 'package:flutter/material.dart';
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
  String _status = 'Connecting to LiveKit...';

  // ⚠️ PASTE YOUR VALUES FROM THE API RESPONSE HERE
  final String _serverUrl = 'wss://graceway-live-bztut10d.livekit.cloud'; 
  final String _token = 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJBUElRd3hzUlhFSFNZckMiLCJzdWIiOiJwYXN0b3JfbWljaGFlbCIsIm5iZiI6MTc5NjQ2Mjc4OCwiZXhwIjoxNzk2NDY5OTg4LCJ2aWRlbyI6eyJyb29tIjoiZ3JhY2V3YXktdGVzdCIsInJvb21Kb2luIjp0cnVlLCJjYW5QdWJsaXNoIjp0cnVlLCJjYW5QdWJsaXNoRGF0YSI6dHJ1ZSwiY2FuU3Vic2NyaWJlIjp0cnVlfX0.hzGi1DIwHYrDH-JYUXgTuB-smOL6mB_Mwx6kCP-xuS8'; // Paste the whole long token here

  @override
  void initState() {
    super.initState();
    _connectToRoom();
  }

  Future<void> _connectToRoom() async {
    try {
      final room = Room();
      await room.connect(_serverUrl, _token);
      
      setState(() {
        _room = room;
        _isConnecting = false;
        _status = 'Connected! Room: ${room.name}';
      });
    } catch (e) {
      setState(() {
        _isConnecting = false;
        _status = 'Connection Failed: $e';
      });
    }
  }

  @override
  void dispose() {
    _room?.disconnect();
    _room?.dispose();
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
                  _status.contains('Connected') ? Icons.check_circle : Icons.error,
                  size: 80,
                  color: _status.contains('Connected') ? Colors.green : Colors.red,
                ),
              const SizedBox(height: 20),
              Text(
                _status,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
