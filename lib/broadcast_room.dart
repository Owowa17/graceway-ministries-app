
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:livekit_client/livekit_client.dart';

import 'helpers.dart';

class BroadcastRoom extends StatefulWidget {
  final String token;
  final String serverUrl;
  final String roomName;

  const BroadcastRoom({
    super.key,
    required this.token,
    required this.serverUrl,
    required this.roomName,
  });

  @override
  State<BroadcastRoom> createState() => _BroadcastRoomState();
}

class _BroadcastRoomState extends State<BroadcastRoom> {
  Room? _room;

  bool _isConnecting = true;
  bool _isCameraOn = true;
  bool _isMicOn = true;
  bool _isEnding = false;

  String _status = 'Connecting to Graceway Live...';

  @override
  void initState() {
    super.initState();
    _connectToRoom();
  }

  Future<void> _connectToRoom() async {
    final room = Room();

    try {
      await room.connect(widget.serverUrl, widget.token);

      final local = room.localParticipant;

      if (local == null) {
        throw Exception('Could not access the local participant.');
      }

      await local.setCameraEnabled(true);
      await local.setMicrophoneEnabled(true);

      if (!mounted) {
        await _closeRoom(room);
        return;
      }

      setState(() {
        _room = room;
        _isConnecting = false;
        _isCameraOn = true;
        _isMicOn = true;
        _status = 'Connected to ${widget.roomName}';
      });
    } catch (e) {
      await _closeRoom(room);

      if (!mounted) return;

      setState(() {
        _isConnecting = false;
        _status = 'Connection failed: $e';
      });
    }
  }

  Future<void> _toggleCamera() async {
    final local = _room?.localParticipant;
    if (local == null || _isEnding) return;

    final nextState = !_isCameraOn;

    try {
      await local.setCameraEnabled(nextState);

      if (!mounted) return;

      setState(() {
        _isCameraOn = nextState;
      });
    } catch (e) {
      _showMessage('Camera error: $e');
    }
  }

  Future<void> _toggleMicrophone() async {
    final local = _room?.localParticipant;
    if (local == null || _isEnding) return;

    final nextState = !_isMicOn;

    try {
      await local.setMicrophoneEnabled(nextState);

      if (!mounted) return;

      setState(() {
        _isMicOn = nextState;
      });
    } catch (e) {
      _showMessage('Microphone error: $e');
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  Future<void> _endBroadcast() async {
    if (_isEnding) return;

    setState(() {
      _isEnding = true;
      _status = 'Ending broadcast...';
    });

    final room = _room;
    _room = null;

    if (room != null) {
      await _closeRoom(room);
    }

    if (!mounted) return;

    Navigator.pop(context);
  }

  Future<void> _closeRoom(Room room) async {
    try {
      await room.disconnect();
    } catch (_) {
      // Continue cleanup even if disconnect fails.
    }

    try {
      await room.dispose();
    } catch (_) {
      // Room cleanup attempted.
    }
  }

  @override
  void dispose() {
    final room = _room;
    _room = null;

    if (room != null) {
      unawaited(_closeRoom(room));
    }

    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final publications =
        _room?.localParticipant?.videoTrackPublications ?? [];

    final videoTrack =
        publications.isNotEmpty ? publications.first.track : null;

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        title: Text(widget.roomName),
        backgroundColor: kBlue,
        foregroundColor: Colors.white,
        automaticallyImplyLeading: false,
        actions: [
          IconButton(
            tooltip: 'End broadcast',
            icon: const Icon(Icons.close, color: Colors.white),
            onPressed: _isEnding ? null : _endBroadcast,
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: Center(
              child: _isConnecting
                  ? const CircularProgressIndicator(color: kGold)
                  : videoTrack != null
                      ? SizedBox.expand(
                          child: VideoTrackRenderer(
                            videoTrack,
                            fit: VideoViewFit.cover,
                          ),
                        )
                      : Text(
                          _status,
                          style: const TextStyle(color: Colors.white),
                          textAlign: TextAlign.center,
                        ),
            ),
          ),

          Container(
            width: double.infinity,
            color: kBlue,
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                Text(
                  _status,
                  style: const TextStyle(color: Colors.white),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    IconButton(
                      tooltip: _isCameraOn
                          ? 'Turn camera off'
                          : 'Turn camera on',
                      icon: Icon(
                        _isCameraOn
                            ? Icons.videocam
                            : Icons.videocam_off,
                        color: Colors.white,
                        size: 30,
                      ),
                      onPressed:
                          _isConnecting || _isEnding ? null : _toggleCamera,
                    ),
                    IconButton(
                      tooltip: _isMicOn
                          ? 'Mute microphone'
                          : 'Unmute microphone',
                      icon: Icon(
                        _isMicOn ? Icons.mic : Icons.mic_off,
                        color: Colors.white,
                        size: 30,
                      ),
                      onPressed:
                          _isConnecting || _isEnding ? null : _toggleMicrophone,
                    ),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: kGold,
                        foregroundColor: Colors.white,
                      ),
                      onPressed: _isConnecting || _isEnding
                          ? null
                          : _endBroadcast,
                      child: Text(
                        _isEnding ? 'Ending...' : 'End Broadcast',
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
