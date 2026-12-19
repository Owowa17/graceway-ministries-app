import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:livekit_client/livekit_client.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:uuid/uuid.dart';

// ============================================================
// GRACEWAY RADIO — LIVE "OPEN LINE" AUDIO ROOMS
// ============================================================

const String _workerUrl =
    'https://graceway-live.gracewayandhealingministries.workers.dev';

const Color _blue = Color(0xFF14307A);
const Color _gold = Color(0xFFC9A24B);
const Color _bg = Color(0xFFF7F8FC);

class RadioRoomsPage extends StatefulWidget {
  const RadioRoomsPage({super.key});

  @override
  State<RadioRoomsPage> createState() => _RadioRoomsPageState();
}

class _RadioRoomsPageState extends State<RadioRoomsPage> {
  final _nameController = TextEditingController();
  final _roomCodeController = TextEditingController();
  final _pinController = TextEditingController();
  final _uuid = const Uuid();

  Room? _room;
  EventsListener<RoomEvent>? _roomListener;
  Timer? _pollTimer;

  String _identity = '';
  String _roomName = '';
  String _hostControlToken = '';

  bool _busy = false;
  bool _connected = false;
  bool _isHost = false;
  bool _micEnabled = false;
  bool _speakerEnabled = true;
  bool _handRaised = false;
  bool _speaking = false;

  final Set<String> _raisedHands = {};

  List<Map<String, dynamic>> get _participants {
    final room = _room;
    if (room == null) return [];
    final result = <Map<String, dynamic>>[];
    for (final p in room.remoteParticipants.values) {
      result.add({
        'identity': p.identity,
        'displayName': p.name.isNotEmpty ? p.name : p.identity,
        'role': _roleFromMetadata(p.metadata),
        'handRaised': _raisedHands.contains(p.identity),
        'isSpeaking': p.isMicrophoneEnabled(),
      });
    }
    return result;
  }

  @override
  void initState() {
    super.initState();
    _loadIdentity();
  }

  Future<void> _loadIdentity() async {
    final prefs = await SharedPreferences.getInstance();
    var id = prefs.getString('graceway_radio_identity') ?? '';
    if (id.isEmpty) {
      id = 'gw_${_uuid.v4().replaceAll('-', '')}';
      await prefs.setString('graceway_radio_identity', id);
    }
    if (!mounted) return;
    setState(() => _identity = id);
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _nameController.dispose();
    _roomCodeController.dispose();
    _pinController.dispose();
    _roomListener?.dispose();
    final r = _room;
    if (r != null) {
      unawaited(r.disconnect());
    }
    super.dispose();
  }

  // ----------------------------------------------------------
  // HTTP
  // ----------------------------------------------------------

  Future<Map<String, dynamic>> _post(
    String endpoint,
    Map<String, dynamic> data,
  ) async {
    http.Response response;
    try {
      response = await http
          .post(
            Uri.parse('$_workerUrl/$endpoint'),
            headers: const {
              'Content-Type': 'application/json',
              'X-Graceway-Test-Secret': 'AmazingJesusgoodeveryday1',
            },
            body: jsonEncode(data),
          )
          .timeout(const Duration(seconds: 25));
    } catch (e) {
      throw _RadioApiException(0, _friendlyNetworkError(e));
    }

    Map<String, dynamic> result;
    try {
      final decoded = jsonDecode(response.body);
      result = decoded is Map<String, dynamic> ? decoded : {};
    } catch (_) {
      result = {};
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw _RadioApiException(
        response.statusCode,
        result['error']?.toString() ??
            'Request failed (${response.statusCode}).',
      );
    }
    return result;
  }

  String _friendlyNetworkError(Object e) {
    final s = e.toString();
    if (s.contains('SocketFailed') ||
        s.contains('Failed host lookup') ||
        s.contains('errno = 7') ||
        s.contains('No address associated')) {
      return 'Cannot reach Graceway server. Check your internet or disable VPN / Private DNS.';
    }
    if (s.contains('TimeoutException')) {
      return 'Connection timed out. Please check your network and try again.';
    }
    return s.replaceFirst('Exception: ', '');
  }

  // ----------------------------------------------------------
  // OPEN ROOM (HOST)
  // ----------------------------------------------------------

  Future<void> _openRoomAsHost() async {
    if (_busy) return;
    final name = _nameController.text.trim();
    final pin = _pinController.text.trim();
    if (name.isEmpty) {
      _showError('Enter your display name.');
      return;
    }
    if (pin.isEmpty) {
      _showError('Enter your host PIN.');
      return;
    }

    setState(() {
      _busy = true;
    });

    try {
      final roomCode =
          'prayer-${DateTime.now().millisecondsSinceEpoch.toRadixString(36)}';
      final result = await _post('prayer_token', {
        'userId': _identity,
        'roomName': roomCode,
        'role': 'broadcaster',
        'broadcasterPin': pin,
      });

      await _connectToRoom(
        serverUrl: result['serverUrl'].toString(),
        token: result['token'].toString(),
        roomName: roomCode,
        isHost: true,
        hostControlToken: result['hostControlToken']?.toString() ?? '',
      );

      _pinController.clear();
    } catch (e) {
      _showError(_cleanError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  // ----------------------------------------------------------
  // JOIN ROOM (LISTENER)
  // ----------------------------------------------------------

  Future<void> _joinAsListener() async {
    if (_busy) return;
    final name = _nameController.text.trim();
    final code = _roomCodeController.text.trim();
    if (name.isEmpty) {
      _showError('Enter your display name.');
      return;
    }
    if (!RegExp(r'^prayer-[a-zA-Z0-9_-]{1,58}$').hasMatch(code)) {
      _showError('Enter a valid room code (starts with prayer-).');
      return;
    }

    setState(() {
      _busy = true;
    });

    try {
      final result = await _post('prayer_token', {
        'userId': _identity,
        'roomName': code,
        'role': 'viewer',
      });

      await _connectToRoom(
        serverUrl: result['serverUrl'].toString(),
        token: result['token'].toString(),
        roomName: code,
        isHost: false,
        hostControlToken: '',
      );
    } catch (e) {
      _showError(_cleanError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  // ----------------------------------------------------------
  // CONNECT
  // ----------------------------------------------------------

  Future<void> _connectToRoom({
    required String serverUrl,
    required String token,
    required String roomName,
    required bool isHost,
    required String hostControlToken,
  }) async {
    if (serverUrl.isEmpty || token.isEmpty) {
      throw Exception('The meeting server address or access token is missing.');
    }

    final micPermission = await Permission.microphone.request();
    if (!micPermission.isGranted) {
      throw Exception(
        'Microphone permission is required to join an audio room.',
      );
    }

    final newRoom = Room(
      roomOptions: const RoomOptions(
        adaptiveStream: false,
        dynacast: true,
      ),
    );

    try {
      await newRoom.connect(serverUrl, token);

      if (isHost) {
        await newRoom.localParticipant?.setMicrophoneEnabled(true);
      } else {
        await newRoom.localParticipant?.setMicrophoneEnabled(false);
      }
      await newRoom.localParticipant?.setCameraEnabled(false);

      newRoom.addListener(_onRoomChanged);

      final listener = newRoom.createListener();
      listener.on<ParticipantPermissionsUpdatedEvent>((event) {
        if (_isHost) return;
        if (event.participant.identity != _identity) return;
        final perms = event.participant.permissions;
        final bool canPublish = perms.canPublish == true;
        final bool isPublished =
            _room?.localParticipant?.isMicrophoneEnabled() == true;

        if (canPublish && !isPublished) {
          _enableMicAfterGrant();
        } else if (!canPublish && isPublished) {
          _disableMicAfterRevoke();
        }
      });

      listener.on<DataReceivedEvent>((event) {
        try {
          final decoded = jsonDecode(utf8.decode(event.data));
          if (decoded is Map) {
            final type = decoded['type']?.toString();
            final id = decoded['identity']?.toString();
            if (id != null) {
              if (type == 'hand_raised') {
                _raisedHands.add(id);
                if (mounted) setState(() {});
              } else if (type == 'hand_lowered') {
                _raisedHands.remove(id);
                if (mounted) setState(() {});
              }
            }
          }
        } catch (_) {}
      });
      _roomListener = listener;

      if (!mounted) {
        await newRoom.disconnect();
        return;
      }

      setState(() {
        _room = newRoom;
        _roomName = roomName;
        _isHost = isHost;
        _hostControlToken = hostControlToken;
        _connected = true;
        _micEnabled = isHost;
        _speakerEnabled = true;
        _handRaised = false;
        _speaking = isHost;
      });

      _startPolling();
    } catch (_) {
      await newRoom.disconnect();
      rethrow;
    }
  }

  void _onRoomChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _enableMicAfterGrant() async {
    try {
      await _room?.localParticipant?.setMicrophoneEnabled(true);
      if (mounted) {
        setState(() {
          _micEnabled = true;
          _speaking = true;
          _handRaised = false;
        });
      }
      _showMessage('You are invited to speak.');
    } catch (_) {}
  }

  Future<void> _disableMicAfterRevoke() async {
    try {
      await _room?.localParticipant?.setMicrophoneEnabled(false);
      if (mounted) {
        setState(() {
          _micEnabled = false;
          _speaking = false;
        });
      }
      _showMessage('You were muted by the host.');
    } catch (_) {}
  }

  // ----------------------------------------------------------
  // POLLING
  // ----------------------------------------------------------

  void _startPolling() {
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(const Duration(seconds: 4), (_) {
      if (mounted && _connected) setState(() {});
    });
  }

  String _roleFromMetadata(String? metadata) {
    if (metadata == null || metadata.isEmpty) return 'listener';
    try {
      final m = jsonDecode(metadata);
      if (m is Map && m['role'] == 'broadcaster') return 'host';
    } catch (_) {}
    return 'listener';
  }

  // ----------------------------------------------------------
  // HAND RAISE (LISTENER)
  // ----------------------------------------------------------

  Future<void> _toggleHand() async {
    if (_isHost) return;
    setState(() {
      _handRaised = !_handRaised;
    });
    if (_handRaised) {
      _publishData({'type': 'hand_raised', 'identity': _identity});
      _showMessage('Hand raised. The host will see it.');
    } else {
      _publishData({'type': 'hand_lowered', 'identity': _identity});
    }
  }

  Future<void> _publishData(Map<String, dynamic> payload) async {
    try {
      await _room?.localParticipant?.publishData(
        utf8.encode(jsonEncode(payload)),
        reliable: true,
      );
    } catch (_) {}
  }

  // ----------------------------------------------------------
  // HOST CONTROLS
  // ----------------------------------------------------------

  Future<bool> _hostAction(String endpoint, String targetIdentity) async {
    if (!_isHost || _hostControlToken.isEmpty) return false;
    try {
      await _post(endpoint, {
        'roomName': _roomName,
        'hostControlToken': _hostControlToken,
        'targetIdentity': targetIdentity,
      });
      return true;
    } catch (e) {
      _showError(_cleanError(e));
      return false;
    }
  }

  Future<void> _grantSpeak(String identity) async {
    final ok = await _hostAction('prayer_grant_speak', identity);
    if (ok) {
      setState(() => _raisedHands.remove(identity));
      _showMessage('Invited to speak.');
    }
  }

  Future<void> _revokeSpeak(String identity) async {
    final ok = await _hostAction('prayer_revoke_speak', identity);
    if (ok) _showMessage('Muted.');
  }

  Future<void> _removeListener(String identity) async {
    final confirmed = await _confirm(
      'Remove listener?',
      'They will be disconnected from the room.',
    );
    if (!confirmed) return;
    final ok = await _hostAction('prayer_remove', identity);
    if (ok) _showMessage('Removed.');
  }

  Future<void> _endRoom() async {
    final confirmed = await _confirm(
      'End room?',
      'All listeners will be disconnected.',
    );
    if (!confirmed) return;
    try {
      if (_hostControlToken.isNotEmpty) {
        await _post('prayer_end', {
          'roomName': _roomName,
          'hostControlToken': _hostControlToken,
        });
      }
      await _disconnect();
      _showMessage('Room ended.');
    } catch (e) {
      _showError(_cleanError(e));
    }
  }

  // ----------------------------------------------------------
  // LOCAL MEDIA
  // ----------------------------------------------------------

  Future<void> _toggleMic() async {
    if (_room == null) return;
    if (!_isHost && !_speaking) {
      _showMessage('Tap "Raise hand" to ask the host to speak.');
      return;
    }
    try {
      final next = !_micEnabled;
      await _room!.localParticipant?.setMicrophoneEnabled(next);
      if (mounted) setState(() => _micEnabled = next);
    } catch (e) {
      _showError('Microphone error: $e');
    }
  }

  Future<void> _toggleSpeaker() async {
    try {
      final next = !_speakerEnabled;
      await Hardware.instance.setSpeakerphoneOn(next);
      if (mounted) setState(() => _speakerEnabled = next);
    } catch (e) {
      _showError('Speaker error: $e');
    }
  }

  // ----------------------------------------------------------
  // LEAVE
  // ----------------------------------------------------------

  Future<void> _leave() async {
    if (_isHost) return _endRoom();
    final confirmed = await _confirm(
      'Leave room?',
      'You will leave this audio room.',
    );
    if (!confirmed) return;
    await _disconnect();
    _showMessage('You left the room.');
  }

  Future<void> _disconnect() async {
    _pollTimer?.cancel();
    final old = _room;
    _room = null;
    if (old != null) {
      old.removeListener(_onRoomChanged);
      try {
        await old.disconnect();
      } catch (_) {}
    }
    _roomListener?.dispose();
    _roomListener = null;
    _raisedHands.clear();
    if (!mounted) return;
    setState(() {
      _connected = false;
      _isHost = false;
      _micEnabled = false;
      _speaking = false;
      _handRaised = false;
      _hostControlToken = '';
      _roomName = '';
    });
  }

  // ----------------------------------------------------------
  // HELPERS
  // ----------------------------------------------------------

  Future<void> _copyCode() async {
    await Clipboard.setData(ClipboardData(text: _roomName));
    _showMessage('Room code copied.');
  }

  Future<void> _shareRoom() async {
    if (_roomName.isEmpty) return;
    final message =
        'Join me on Graceway Radio — code $_roomName\n\n'
        'Open the Graceway app → tap the microphone icon → Join as Listener.\n\n'
        'Install: https://owowa17.github.io/graceway-ministries-app/';
    final uri = Uri.parse('https://wa.me/?text=${Uri.encodeComponent(message)}');
    try {
      final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!ok && mounted) {
        await Clipboard.setData(ClipboardData(text: message));
        _showMessage('Room invite copied (WhatsApp not available).');
      }
    } catch (_) {
      await Clipboard.setData(ClipboardData(text: message));
      if (mounted) _showMessage('Room invite copied.');
    }
  }

  String _cleanError(Object e) {
    if (e is _RadioApiException) return e.message;
    return e.toString().replaceFirst('Exception: ', '');
  }

  void _showError(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), backgroundColor: Colors.red.shade700),
    );
  }

  void _showMessage(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<bool> _confirm(String title, String msg) async {
    return await showDialog<bool>(
          context: context,
          builder: (c) => AlertDialog(
            title: Text(title),
            content: Text(msg),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(c, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(c, true),
                child: const Text('Continue'),
              ),
            ],
          ),
        ) ??
        false;
  }

  // ----------------------------------------------------------
  // BUILD
  // ----------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_connected,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        await _leave();
      },
      child: Scaffold(
        backgroundColor: _bg,
        appBar: AppBar(
          backgroundColor: _blue,
          foregroundColor: Colors.white,
          title: const Text('Graceway Radio — Open Line'),
          actions: [
            if (_connected)
              IconButton(
                tooltip: 'Leave',
                onPressed: _leave,
                icon: const Icon(Icons.logout),
              ),
          ],
        ),
        body: SafeArea(
          child: !_connected ? _buildEntry() : _buildRoom(),
        ),
      ),
    );
  }

  Widget _buildEntry() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [_blue, Color(0xFF263F8C)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(22),
            ),
            child: const Column(
              children: [
                Icon(Icons.radio, size: 54, color: _gold),
                SizedBox(height: 12),
                Text(
                  'Graceway Radio',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                SizedBox(height: 6),
                Text(
                  'Live audio prayer & fellowship. Host speaks. '
                  'Listeners raise a hand to ask to speak.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white70, height: 1.5),
                ),
              ],
            ),
          ),
          const SizedBox(height: 22),
          _label('Your display name'),
          const SizedBox(height: 6),
          _input(_nameController, 'e.g. Michael', Icons.person_outline),
          const SizedBox(height: 22),
          _label('Open a room (host)'),
          const SizedBox(height: 6),
          _input(_pinController, 'Host PIN', Icons.lock_outline, obscure: true),
          const SizedBox(height: 10),
          SizedBox(
            height: 52,
            child: FilledButton.icon(
              onPressed: _busy ? null : _openRoomAsHost,
              icon: const Icon(Icons.mic),
              label: Text(_busy ? 'Please wait...' : 'Start Audio Room'),
              style: FilledButton.styleFrom(
                backgroundColor: _blue,
                foregroundColor: Colors.white,
              ),
            ),
          ),
          const SizedBox(height: 26),
          const Divider(),
          const SizedBox(height: 12),
          _label('Join a room (listener)'),
          const SizedBox(height: 6),
          _input(
            _roomCodeController,
            'prayer-xxxxxxxx',
            Icons.headset_mic_outlined,
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 52,
            child: OutlinedButton.icon(
              onPressed: _busy ? null : _joinAsListener,
              icon: const Icon(Icons.login),
              label: const Text('Join as Listener'),
              style: OutlinedButton.styleFrom(
                foregroundColor: _blue,
                side: const BorderSide(color: _blue),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRoom() {
    final waiting = _participants
        .where((p) => p['handRaised'] == true)
        .toList();
    final others = _participants
        .where((p) => p['handRaised'] != true)
        .toList();

    return Column(
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          color: Colors.white,
          child: Column(
            children: [
              Row(
                children: [
                  const Icon(Icons.circle, color: Colors.green, size: 11),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _isHost ? 'Hosting' : 'Listener',
                      style: const TextStyle(
                        color: _blue,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Share room',
                    onPressed: _shareRoom,
                    icon: const Icon(Icons.share, color: _blue),
                  ),
                  IconButton(
                    tooltip: 'Copy code',
                    onPressed: _copyCode,
                    icon: const Icon(Icons.copy, color: _blue),
                  ),
                ],
              ),
              Row(
                children: [
                  const Icon(Icons.headset, color: _gold, size: 16),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      _roomName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 12, fontFamily: 'monospace'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(12),
            children: [
              if (waiting.isNotEmpty) ...[
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 6, horizontal: 4),
                  child: Text(
                    'Raised hands',
                    style: TextStyle(
                      color: _gold,
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                    ),
                  ),
                ),
                for (final p in waiting) _participantTile(p, handRaised: true),
                const SizedBox(height: 12),
              ],
              if (others.isNotEmpty) ...[
                Padding(
                  padding:
                      const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
                  child: Text(
                    'In the room (${others.length + 1})',
                    style: const TextStyle(
                      color: _blue,
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                    ),
                  ),
                ),
                for (final p in others) _participantTile(p, handRaised: false),
              ],
              if (_participants.isEmpty && !_isHost)
                const Padding(
                  padding: EdgeInsets.all(16),
                  child: Text(
                    'You are the only one here so far. The host will appear soon.',
                    style: TextStyle(color: Colors.black54),
                  ),
                ),
            ],
          ),
        ),
        _buildControls(),
      ],
    );
  }

  Widget _participantTile(Map<String, dynamic> p, {required bool handRaised}) {
    final identity = p['identity']?.toString() ?? '';
    final name = p['displayName']?.toString() ?? identity;
    final isSpeaking = p['isSpeaking'] == true;
    final isHost = p['role'] == 'host';

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: handRaised
              ? _gold
              : Colors.black.withValues(alpha: 0.05),
        ),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 18,
            backgroundColor: isHost ? _blue : const Color(0xFFEAF0FF),
            child: Text(
              name.isNotEmpty ? name[0].toUpperCase() : '?',
              style: TextStyle(
                color: isHost ? _gold : _blue,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        name,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (isHost) ...[
                      const SizedBox(width: 6),
                      const Icon(Icons.star, color: _gold, size: 14),
                    ],
                    if (handRaised) ...[
                      const SizedBox(width: 6),
                      const Icon(Icons.pan_tool, color: _gold, size: 14),
                    ],
                  ],
                ),
                Text(
                  isSpeaking
                      ? 'Speaking'
                      : (handRaised ? 'Raised hand' : identity),
                  style: const TextStyle(fontSize: 11, color: Colors.black54),
                ),
              ],
            ),
          ),
          if (_isHost && !isHost) ...[
            if (handRaised)
              IconButton(
                tooltip: 'Grant speak',
                onPressed: () => _grantSpeak(identity),
                icon: const Icon(Icons.check_circle, color: Colors.green),
              ),
            if (isSpeaking)
              IconButton(
                tooltip: 'Mute',
                onPressed: () => _revokeSpeak(identity),
                icon: const Icon(Icons.mic_off, color: Colors.red),
              ),
            IconButton(
              tooltip: 'Remove',
              onPressed: () => _removeListener(identity),
              icon: const Icon(Icons.person_remove, color: Colors.red),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildControls() {
    final canSpeak = _isHost || _speaking;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 18),
      color: _blue,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          if (!_isHost)
            _controlButton(
              icon: _handRaised ? Icons.pan_tool : Icons.pan_tool_outlined,
              label: _handRaised ? 'Lower hand' : 'Raise hand',
              enabled: true,
              active: _handRaised,
              onTap: _toggleHand,
            ),
          if (canSpeak)
            _controlButton(
              icon: _micEnabled ? Icons.mic : Icons.mic_off,
              label: _micEnabled ? 'Mute' : 'Unmute',
              enabled: true,
              active: _micEnabled,
              onTap: _toggleMic,
            ),
          _controlButton(
            icon: _speakerEnabled ? Icons.volume_up : Icons.volume_off,
            label: 'Speaker',
            enabled: true,
            active: _speakerEnabled,
            onTap: _toggleSpeaker,
          ),
          _controlButton(
            icon: Icons.call_end,
            label: _isHost ? 'End' : 'Leave',
            enabled: true,
            active: false,
            danger: true,
            onTap: _leave,
          ),
        ],
      ),
    );
  }

  Widget _controlButton({
    required IconData icon,
    required String label,
    required bool enabled,
    required bool active,
    required VoidCallback onTap,
    bool danger = false,
  }) {
    return InkWell(
      onTap: enabled ? onTap : null,
      borderRadius: BorderRadius.circular(14),
      child: Opacity(
        opacity: enabled ? 1 : 0.4,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircleAvatar(
              radius: 24,
              backgroundColor: danger
                  ? Colors.red
                  : active
                      ? _gold
                      : Colors.white24,
              child: Icon(
                icon,
                color: active && !danger ? _blue : Colors.white,
              ),
            ),
            const SizedBox(height: 5),
            Text(
              label,
              style: const TextStyle(color: Colors.white, fontSize: 10),
            ),
          ],
        ),
      ),
    );
  }

  Widget _label(String text) {
    return Text(
      text,
      style: const TextStyle(
        fontWeight: FontWeight.bold,
        fontSize: 14,
        color: _blue,
      ),
    );
  }

  Widget _input(
    TextEditingController controller,
    String hint,
    IconData icon, {
    bool obscure = false,
  }) {
    return TextField(
      controller: controller,
      obscureText: obscure,
      autocorrect: false,
      decoration: InputDecoration(
        hintText: hint,
        prefixIcon: Icon(icon, color: _blue),
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(13),
          borderSide: BorderSide.none,
        ),
      ),
    );
  }
}

class _RadioApiException implements Exception {
  final int status;
  final String message;

  _RadioApiException(this.status, this.message);

  @override
  String toString() => 'ApiException($status): $message';
}
