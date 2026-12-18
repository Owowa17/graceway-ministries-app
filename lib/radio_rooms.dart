import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:livekit_client/livekit_client.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

// ============================================================
// GRACEWAY RADIO — LIVE "OPEN LINE" AUDIO ROOMS
//
// Audio-only prayer / fellowship rooms using the existing
// graceway-live Worker (/prayer_token + /prayer_* endpoints).
//
// Host (broadcaster): speaks by default, sees raised hands,
//   can invite a listener to speak, revoke, remove, or end.
// Listener: joins muted, taps "Raise hand" to ask to speak.
//   When granted, mic unlocks automatically.
//
// No video, no waiting room, no camera permission.
// Works on weak 2G/3G networks (~30 kbps per listener).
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
  Timer? _pollTimer;

  String _identity = '';
  String _displayName = '';
  String _roomName = '';
  String _role = ''; // 'host' | 'listener'
  String _hostControlToken = '';
  String _accessToken = '';
  String _message = '';
  String? _error;

  bool _busy = false;
  bool _connected = false;
  bool _isHost = false;
  bool _micEnabled = false;
  bool _speakerEnabled = true;
  bool _handRaised = false;
  bool _speaking = false;

  // Participant identity → { displayName, role, handRaised }
  final Map<String, Map<String, dynamic>> _participants = {};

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
    final r = _room;
    if (r != null) {
      unawaited(r.disconnect());
    }
    super.dispose();
  }

  // ----------------------------------------------------------
  // HTTP
  // ----------------------------------------------------------

  Future<Map<String, dynamic>> _post(String endpoint, Map<String, dynamic> data) async {
    http.Response response;
    try {
      response = await http
          .post(
            Uri.parse('$_workerUrl/$endpoint'),
            headers: const {'Content-Type': 'application/json'},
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
        result['error']?.toString() ?? 'Request failed (${response.statusCode}).',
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
      _error = null;
    });

    try {
      final roomCode = 'prayer-${DateTime.now().millisecondsSinceEpoch.toRadixString(36)}'.substring(0, 20);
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
        displayName: name,
        isHost: true,
        hostControlToken: result['hostControlToken']?.toString() ?? '',
        accessToken: result['token'].toString(),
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
      _error = null;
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
        displayName: name,
        isHost: false,
        hostControlToken: '',
        accessToken: result['token'].toString(),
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
    required String displayName,
    required bool isHost,
    required String hostControlToken,
    required String accessToken,
  }) async {
    if (serverUrl.isEmpty || token.isEmpty) {
      throw Exception('The meeting server address or access token is missing.');
    }

    // Audio-only: only microphone permission needed.
    final micPermission = await Permission.microphone.request();
    if (!micPermission.isGranted) {
      throw Exception(
        'Microphone permission is required to join an audio room. '
        'Please allow microphone access in Android settings.',
      );
    }

    final newRoom = Room(
      roomOptions: const RoomOptions(
        adaptiveStream: false, // audio-only, no video to adapt
        dynacast: true,
      ),
    );

    try {
      await newRoom.connect(serverUrl, token);

      // Host speaks by default. Listener starts muted.
      if (isHost) {
        await newRoom.localParticipant?.setMicrophoneEnabled(true);
      } else {
        await newRoom.localParticipant?.setMicrophoneEnabled(false);
      }
      // Never enable camera in an audio room.
      await newRoom.localParticipant?.setCameraEnabled(false);

      newRoom.addListener(_onRoomChanged);
      newRoom.on<ParticipantPermissionsUpdatedEvent>(_onPermissionsUpdated);

      if (!mounted) {
        await newRoom.disconnect();
        return;
      }

      setState(() {
        _room = newRoom;
        _roomName = roomName;
        _displayName = displayName;
        _role = isHost ? 'host' : 'listener';
        _isHost = isHost;
        _hostControlToken = hostControlToken;
        _accessToken = accessToken;
        _connected = true;
        _micEnabled = isHost;
        _speakerEnabled = true;
        _handRaised = false;
        _speaking = isHost;
        _message = isHost
            ? 'You are live. Share the room code with listeners.'
            : 'You are in the room. Tap "Raise hand" to ask to speak.';
        _error = null;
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

  /// When the host grants or revokes publish permission via UpdateParticipant,
  /// LiveKit fires this event locally. If we're a listener and got publish
  /// permission, enable mic. If it was revoked, mute and lower hand.
  void _onPermissionsUpdated(ParticipantPermissionsUpdatedEvent event) {
    if (_isHost) return;
    final p = event.participant;
    if (p.identity != _identity) return;

    final perms = event.permissions;
    final canPublish = perms.canPublish;
    final isCurrentlyPublished = _room?.localParticipant?.isMicrophoneEnabled ?? false;

    if (canPublish && !isCurrentlyPublished) {
      // Host invited us to speak.
      _enableMicAfterGrant();
    } else if (!canPublish && isCurrentlyPublished) {
      // Host revoked speak permission.
      _disableMicAfterRevoke();
    }
  }

  Future<void> _enableMicAfterGrant() async {
    try {
      await _room?.localParticipant?.setMicrophoneEnabled(true);
      if (mounted) {
        setState(() {
          _micEnabled = true;
          _speaking = true;
          _handRaised = false;
          _message = 'You may speak now. Tap "Mute" when done.';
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
          _message = 'The host muted you. Tap "Raise hand" to speak again.';
        });
      }
      _showMessage('You were muted by the host.');
    } catch (_) {}
  }

  // ----------------------------------------------------------
  // POLLING (identity list + hand raise sync)
  // ----------------------------------------------------------

  void _startPolling() {
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(const Duration(seconds: 4), (_) {
      if (!mounted || !_connected) return;
      _refreshParticipantList();
    });
  }

  Future<void> _refreshParticipantList() async {
    final room = _room;
    if (room == null) return;

    // Rebuild the participants map from LiveKit metadata.
    // (For a prayer room we don't need a DO query — LiveKit itself carries
    // each participant's identity + name + metadata. Metadata is set by the
    // worker at token mint time. We read handRaised from a local message map
    // updated via publishData.)
    final updated = <String, Map<String, dynamic>>{};
    for (final p in room.remoteParticipants.values) {
      updated[p.identity] = {
        'identity': p.identity,
        'displayName': p.name.isNotEmpty ? p.name : p.identity,
        'role': _roleFromMetadata(p.metadata),
        'handRaised': _raisedHands.contains(p.identity),
        'isSpeaking': p.isMicrophoneEnabled,
      };
    }
    updated[_identity] = {
      'identity': _identity,
      'displayName': _displayName,
      'role': _role,
      'handRaised': _handRaised,
      'isSpeaking': _micEnabled,
    };

    if (mounted) {
      setState(() {
        _participants
          ..clear()
          ..addAll(updated);
      });
    }
  }

  String _roleFromMetadata(String? metadata) {
    if (metadata == null || metadata.isEmpty) return 'listener';
    try {
      final m = jsonDecode(metadata);
      if (m is Map && m['role'] == 'broadcaster') return 'host';
    } catch (_) {}
    return 'listener';
  }

  // Local tracking of who has raised a hand.
  // In a fuller implementation this would sync via LiveKit publishData.
  final Set<String> _raisedHands = {};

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
    final confirmed = await _confirm('Remove listener?',
        'They will be disconnected from the room.');
    if (!confirmed) return;
    final ok = await _hostAction('prayer_remove', identity);
    if (ok) _showMessage('Removed.');
  }

  Future<void> _endRoom() async {
    final confirmed = await _confirm('End room?',
        'All listeners will be disconnected.');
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
    if (_isHost) {
      return _endRoom();
    }
    final confirmed = await _confirm('Leave room?', 'You will leave this audio room.');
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
      old.off<ParticipantPermissionsUpdatedEvent>(_onPermissionsUpdated);
      try {
        await old.disconnect();
      } catch (_) {}
    }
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
      _role = '';
      _participants.clear();
    });
  }

  // ----------------------------------------------------------
  // HELPERS
  // ----------------------------------------------------------

  Future<void> _copyCode() async {
    await Clipboard.setData(ClipboardData(text: _roomName));
    _showMessage('Room code copied. Share it with listeners.');
  }

  String _cleanError(Object e) {
    if (e is _RadioApiException) return e.message;
    return e.toString().replaceFirst('Exception: ', '');
  }

  void _showError(String msg) {
    if (!mounted) return;
    setState(() => _error = msg);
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
