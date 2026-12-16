
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:livekit_client/livekit_client.dart';

// ============================================================
// GRACEWAY & HEALING MINISTRIES
// GRACEWAY PRIVATE ROOMS
//
// Uses the existing Cloudflare Worker:
// POST /token
//
// Expected request:
// {
//   "roomName": "...",
//   "participantName": "...",
//   "role": "viewer" or "broadcaster",
//   "broadcasterPin": "..." // broadcaster only
// }
//
// Expected response:
// {
//   "serverUrl": "...",
//   "token": "...",
//   "roomName": "...",
//   "identity": "...",
//   "role": "...",
//   "expiresIn": 3600
// }
// ============================================================

class PrivateRoomsPage extends StatefulWidget {
  const PrivateRoomsPage({super.key});

  @override
  State<PrivateRoomsPage> createState() => _PrivateRoomsPageState();
}

class _PrivateRoomsPageState extends State<PrivateRoomsPage> {
  static const String workerUrl =
      'https://graceway-live.gracewayandhealingministries.workers.dev';

  static const Color kBlue = Color(0xFF14307A);
  static const Color kGold = Color(0xFFC9A24B);
  static const Color kBackground = Color(0xFFF7F8FC);

  final _roomController = TextEditingController();
  final _nameController = TextEditingController();
  final _pinController = TextEditingController();

  Room? _room;
  Timer? _refreshTimer;

  bool _connecting = false;
  bool _connected = false;
  bool _microphoneEnabled = false;
  bool _showPin = false;

  String _status = 'Create or join a private room';
  String _currentRoom = '';
  String _currentName = '';
  String _currentRole = '';

  String? _errorMessage;

  int get _participantCount {
    if (_room == null) return 0;
    return _room!.remoteParticipants.length + 1;
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();

    _room?.disconnect();

    _roomController.dispose();
    _nameController.dispose();
    _pinController.dispose();

    super.dispose();
  }

  String _cleanRoomName(String value) {
    return value.trim().replaceAll(
          RegExp(r'[^a-zA-Z0-9_-]'),
          '-',
        );
  }

  String _cleanIdentity(String value) {
    return value.trim().replaceAll(
          RegExp(r'[^a-zA-Z0-9_-]'),
          '-',
        );
  }

  bool _isValidValue(String value) {
    return RegExp(r'^[a-zA-Z0-9_-]{1,64}$').hasMatch(value);
  }

  Future<void> _joinRoom({required bool asHost}) async {
    if (_connecting || _connected) return;

    final roomName = _cleanRoomName(_roomController.text);
    final participantName = _cleanIdentity(_nameController.text);
    final pin = _pinController.text.trim();

    if (!_isValidValue(roomName)) {
      _showMessage(
        'Enter a valid room name using letters, numbers, hyphens or underscores.',
      );
      return;
    }

    if (!_isValidValue(participantName)) {
      _showMessage(
        'Enter a name using letters, numbers, hyphens or underscores.',
      );
      return;
    }

    if (asHost && pin.isEmpty) {
      _showMessage('Enter your broadcaster PIN.');
      return;
    }

    setState(() {
      _connecting = true;
      _errorMessage = null;
      _status = 'Requesting secure room access...';
    });

    Room? newRoom;

    try {
      final body = <String, dynamic>{
        'roomName': roomName,
        'participantName': participantName,
        'role': asHost ? 'broadcaster' : 'viewer',
      };

      if (asHost) {
        body['broadcasterPin'] = pin;
      }

      final response = await http
          .post(
            Uri.parse('$workerUrl/token'),
            headers: {
              'Content-Type': 'application/json',
              'Accept': 'application/json',
            },
            body: jsonEncode(body),
          )
          .timeout(const Duration(seconds: 25));

      Map<String, dynamic> data;

      try {
        final decoded = jsonDecode(response.body);
        if (decoded is! Map<String, dynamic>) {
          throw const FormatException('Invalid server response.');
        }
        data = decoded;
      } catch (_) {
        throw Exception('The server returned an invalid response.');
      }

      if (response.statusCode != 200) {
        throw Exception(
          data['error']?.toString() ??
              'Unable to obtain room access. HTTP ${response.statusCode}',
        );
      }

      final serverUrl = data['serverUrl']?.toString() ?? '';
      final token = data['token']?.toString() ?? '';

      if (serverUrl.isEmpty || token.isEmpty) {
        throw Exception('The server did not return a valid LiveKit token.');
      }

      if (mounted) {
        setState(() {
          _status = 'Connecting to Graceway Private Rooms...';
        });
      }

      newRoom = Room();

      await newRoom.connect(
        serverUrl,
        token,
      );

      if (asHost) {
        await newRoom.localParticipant?.setMicrophoneEnabled(true);
      }

      if (!mounted) {
        await newRoom.disconnect();
        return;
      }

      _room = newRoom;

      setState(() {
        _connected = true;
        _connecting = false;
        _microphoneEnabled = asHost;
        _currentRoom = roomName;
        _currentName = participantName;
        _currentRole = asHost ? 'HOST' : 'LISTENER';
        _status = 'Connected successfully';
      });

      _refreshTimer = Timer.periodic(
        const Duration(seconds: 2),
        (_) {
          if (mounted && _connected) {
            setState(() {});
          }
        },
      );
    } catch (e) {
      if (newRoom != null) {
        try {
          await newRoom.disconnect();
        } catch (_) {}
      }

      if (!mounted) return;

      setState(() {
        _connecting = false;
        _connected = false;
        _microphoneEnabled = false;
        _status = 'Connection failed';
        _errorMessage = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Future<void> _toggleMicrophone() async {
    if (_room == null || !_connected) return;

    try {
      final enable = !_microphoneEnabled;

      await _room!.localParticipant?.setMicrophoneEnabled(enable);

      if (!mounted) return;

      setState(() {
        _microphoneEnabled = enable;
      });

      _showMessage(
        enable ? 'Microphone enabled' : 'Microphone muted',
      );
    } catch (e) {
      _showMessage('Microphone error: $e');
    }
  }

  Future<void> _leaveRoom() async {
    _refreshTimer?.cancel();

    final oldRoom = _room;

    setState(() {
      _status = 'Leaving room...';
      _connected = false;
      _connecting = false;
      _microphoneEnabled = false;
    });

    try {
      await oldRoom?.disconnect();
    } catch (_) {}

    if (!mounted) return;

    setState(() {
      _room = null;
      _currentRoom = '';
      _currentName = '';
      _currentRole = '';
      _status = 'You have left the room';
    });
  }

  void _showMessage(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  void _showRoomInfo() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Graceway Private Rooms'),
        content: const Text(
          'Create a room by choosing a unique room name and '
          'joining as host with your broadcaster PIN.\n\n'
          'Share the room name with invited participants. '
          'They can enter the same room name and join as listeners.\n\n'
          'Only share room details with people you trust.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('CLOSE'),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(22),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [
            Color(0xFF0C2260),
            Color(0xFF244B9B),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.only(
          bottomLeft: Radius.circular(28),
          bottomRight: Radius.circular(28),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.13),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(
                  Icons.lock_person_rounded,
                  color: kGold,
                  size: 30,
                ),
              ),
              const SizedBox(width: 13),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'GRACEWAY',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 19,
                        letterSpacing: 1.5,
                      ),
                    ),
                    Text(
                      'PRIVATE ROOMS',
                      style: TextStyle(
                        color: kGold,
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                        letterSpacing: 2,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: _showRoomInfo,
                icon: const Icon(
                  Icons.info_outline,
                  color: Colors.white,
                ),
              ),
            ],
          ),
          const SizedBox(height: 22),
          const Text(
            'Connect privately.\nGrow together in grace.',
            style: TextStyle(
              color: Colors.white,
              fontSize: 23,
              height: 1.3,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 9),
          Text(
            'A dedicated space for fellowship, prayer, '
            'Bible study and meaningful conversations.',
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.85),
              height: 1.5,
              fontSize: 13,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInput({
    required TextEditingController controller,
    required String label,
    required String hint,
    required IconData icon,
    bool obscure = false,
    TextInputType keyboardType = TextInputType.text,
  }) {
    return TextField(
      controller: controller,
      obscureText: obscure && !_showPin,
      keyboardType: keyboardType,
      autocorrect: false,
      enableSuggestions: false,
      textCapitalization: TextCapitalization.none,
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        prefixIcon: Icon(icon, color: kBlue),
        suffixIcon: obscure
            ? IconButton(
                onPressed: () {
                  setState(() {
                    _showPin = !_showPin;
                  });
                },
                icon: Icon(
                  _showPin ? Icons.visibility_off : Icons.visibility,
                ),
              )
            : null,
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
      ),
    );
  }

  Widget _buildRoleButton({
    required String title,
    required String subtitle,
    required IconData icon,
    required bool host,
  }) {
    return Expanded(
      child: InkWell(
        onTap: _connecting || _connected
            ? null
            : () => _joinRoom(asHost: host),
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: 9,
            vertical: 18,
          ),
          decoration: BoxDecoration(
            color: host
                ? kBlue
                : const Color(0xFFEAF0FF),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            children: [
              Icon(
                icon,
                color: host ? kGold : kBlue,
                size: 29,
              ),
              const SizedBox(height: 9),
              Text(
                title,
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: host ? Colors.white : kBlue,
                ),
              ),
              const SizedBox(height: 5),
              Text(
                subtitle,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: host
                      ? Colors.white70
                      : Colors.black54,
                  fontSize: 11,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildJoinForm() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Enter your room details',
          style: TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 18,
            color: kBlue,
          ),
        ),
        const SizedBox(height: 15),
        _buildInput(
          controller: _roomController,
          label: 'Room name / invitation code',
          hint: 'e.g. graceway-fellowship',
          icon: Icons.meeting_room_outlined,
        ),
        const SizedBox(height: 13),
        _buildInput(
          controller: _nameController,
          label: 'Your participant name',
          hint: 'e.g. GracewayMember01',
          icon: Icons.person_outline,
        ),
        const SizedBox(height: 13),
        _buildInput(
          controller: _pinController,
          label: 'Broadcaster PIN',
          hint: 'Host only',
          icon: Icons.key_rounded,
          obscure: true,
          keyboardType: TextInputType.visiblePassword,
        ),
        const SizedBox(height: 19),
        const Text(
          'How would you like to join?',
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            _buildRoleButton(
              title: 'Create / Host',
              subtitle: 'Start a room',
              icon: Icons.add_circle_outline,
              host: true,
            ),
            const SizedBox(width: 12),
            _buildRoleButton(
              title: 'Join Room',
              subtitle: 'Listen to a room',
              icon: Icons.headphones_rounded,
              host: false,
            ),
          ],
        ),
        const SizedBox(height: 12),
        const Text(
          'Hosts need the broadcaster PIN. Participants can join '
          'as listeners using the same room name.',
          style: TextStyle(
            color: Colors.black54,
            fontSize: 12,
            height: 1.5,
          ),
        ),
      ],
    );
  }

  Widget _buildConnectedRoom() {
    final participants = _room?.remoteParticipants.values.toList() ??
        [];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(19),
          decoration: BoxDecoration(
            color: const Color(0xFFEAF5EE),
            borderRadius: BorderRadius.circular(17),
          ),
          child: Column(
            children: [
              const Icon(
                Icons.check_circle,
                color: Colors.green,
                size: 42,
              ),
              const SizedBox(height: 8),
              const Text(
                'YOU ARE CONNECTED',
                style: TextStyle(
                  color: Colors.green,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 1,
                ),
              ),
              const SizedBox(height: 5),
              Text(
                _currentRoom,
                style: const TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.bold,
                  color: kBlue,
                ),
              ),
              const SizedBox(height: 5),
              Text(
                '$_currentRole • $_currentName',
                style: const TextStyle(
                  color: Colors.black54,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        Row(
          children: [
            const Icon(
              Icons.people_alt_outlined,
              color: kBlue,
            ),
            const SizedBox(width: 8),
            const Text(
              'People in this room',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 16,
              ),
            ),
            const Spacer(),
            Text(
              '$_participantCount',
              style: const TextStyle(
                color: kBlue,
                fontWeight: FontWeight.bold,
                fontSize: 18,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        _participantTile(
          name: _currentName,
          subtitle: 'You • $_currentRole',
          icon: Icons.person,
        ),
        ...participants.map(
          (participant) => _participantTile(
            name: participant.identity,
            subtitle: 'Connected participant',
            icon: Icons.person_outline,
          ),
        ),
        const SizedBox(height: 20),
        if (_currentRole == 'HOST')
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: _toggleMicrophone,
              icon: Icon(
                _microphoneEnabled ? Icons.mic : Icons.mic_off,
              ),
              label: Text(
                _microphoneEnabled
                    ? 'Mute microphone'
                    : 'Unmute microphone',
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor:
                    _microphoneEnabled ? kBlue : Colors.red.shade700,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 15),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(13),
                ),
              ),
            ),
          )
        else
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFFEAF0FF),
              borderRadius: BorderRadius.circular(13),
            ),
            child: const Row(
              children: [
                Icon(Icons.headphones, color: kBlue),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'You joined as a listener.',
                    style: TextStyle(color: kBlue),
                  ),
                ),
              ],
            ),
          ),
        const SizedBox(height: 13),
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            onPressed: _leaveRoom,
            icon: const Icon(Icons.call_end, color: Colors.red),
            label: const Text(
              'Leave Private Room',
              style: TextStyle(color: Colors.red),
            ),
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 15),
              side: const BorderSide(color: Colors.red),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(13),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _participantTile({
    required String name,
    required String subtitle,
    required IconData icon,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 9),
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(13),
      ),
      child: Row(
        children: [
          CircleAvatar(
            backgroundColor: const Color(0xFFEAF0FF),
            child: Icon(icon, color: kBlue),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  subtitle,
                  style: const TextStyle(
                    color: Colors.black54,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          const Icon(
            Icons.circle,
            color: Colors.green,
            size: 10,
          ),
        ],
      ),
    );
  }

  Widget _buildStatus() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(13),
      ),
      child: Row(
        children: [
          if (_connecting)
            const SizedBox(
              height: 19,
              width: 19,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: kBlue,
              ),
            )
          else
            Icon(
              _connected ? Icons.check_circle : Icons.info_outline,
              color: _connected ? Colors.green : kBlue,
            ),
          const SizedBox(width: 11),
          Expanded(
            child: Text(
              _status,
              style: const TextStyle(
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kBackground,
      appBar: AppBar(
        backgroundColor: kBlue,
        foregroundColor: Colors.white,
        elevation: 0,
        title: const Text(
          'Graceway Private Rooms',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          child: Column(
            children: [
              _buildHeader(),
              Padding(
                padding: const EdgeInsets.all(17),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildStatus(),
                    if (_errorMessage != null) ...[
                      const SizedBox(height: 12),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(13),
                        decoration: BoxDecoration(
                          color: Colors.red.shade50,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          _errorMessage!,
                          style: TextStyle(
                            color: Colors.red.shade800,
                            height: 1.4,
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 22),
                    if (_connected)
                      _buildConnectedRoom()
                    else
                      _buildJoinForm(),
                    const SizedBox(height: 25),
                    const Divider(),
                    const SizedBox(height: 12),
                    const Text(
                      'A place for meaningful connection',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: kBlue,
                      ),
                    ),
                    const SizedBox(height: 12),
                    const _FeatureRow(
                      icon: Icons.favorite_outline,
                      title: 'Prayer and encouragement',
                    ),
                    const _FeatureRow(
                      icon: Icons.menu_book_outlined,
                      title: 'Bible study and fellowship',
                    ),
                    const _FeatureRow(
                      icon: Icons.groups_outlined,
                      title: 'Small group conversations',
                    ),
                    const _FeatureRow(
                      icon: Icons.support_agent,
                      title: 'Pastoral care and support',
                    ),
                    const SizedBox(height: 25),
                    const Center(
                      child: Text(
                        'Graceway & Healing Ministries',
                        style: TextStyle(
                          color: Colors.black45,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(height: 5),
                    const Center(
                      child: Text(
                        'Healing for the broken. Grace for the journey.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Colors.black45,
                          fontSize: 11,
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FeatureRow extends StatelessWidget {
  final IconData icon;
  final String title;

  const _FeatureRow({
    required this.icon,
    required this.title,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          Icon(icon, color: const Color(0xFFC9A24B), size: 21),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              title,
              style: const TextStyle(
                color: Colors.black87,
                fontSize: 13,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
