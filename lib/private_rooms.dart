import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:livekit_client/livekit_client.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:uuid/uuid.dart';

// ============================================================
// GRACEWAY & HEALING MINISTRIES
// PRIVATE ROOMS
//
// Backend: Cloudflare Worker with Durable Object room state.
//   POST /private_token     host=create, guest=join+wait
//   POST /private_status    guest poll or host waiting list
//   POST /private_admit     host admits a waiting guest
//   POST /private_decline   host declines a guest
//   POST /private_lock      host locks/unlocks the room
//   POST /private_remove    host removes a participant
//   POST /private_end       host ends the room for everyone
//
// Host must keep the hostControlToken returned by /private_token
// and include it in all /private_* admin requests.
//
// Guest flow:
//   1. POST /private_token -> status "waiting" + token (canPublish/canSubscribe true)
//   2. connect() with cam/mic OFF, show waiting overlay
//   3. poll /private_status every 3s -> admitted | declined | ended
//   4. on admitted: enable local audio (listener) or optional cam
//
// Host flow:
//   1. POST /private_token (host) -> status "host" + hostControlToken + room code
//   2. show room code to share, connect with cam/mic ON
//   3. poll /private_status (host) -> waiting guests, admitted list
//   4. admit / decline / lock / remove / end via /private_*
// ============================================================

class PrivateRoomsPage extends StatefulWidget {
  const PrivateRoomsPage({super.key});

  @override
  State<PrivateRoomsPage> createState() => _PrivateRoomsPageState();
}

class _PrivateRoomsPageState extends State<PrivateRoomsPage> {
  // Change this if you ever move the Worker.
  static const String _workerUrl =
      'https://graceway-live.gracewayandhealingministries.workers.dev';

  static const Color kBlue = Color(0xFF14307A);
  static const Color kGold = Color(0xFFC9A24B);
  static const Color kBackground = Color(0xFFF7F8FC);

  static const Duration _pollInterval = Duration(seconds: 3);
  static const int _maxParticipantsDefault = 12;

  // ---- Lobby form ----
  final _nameController = TextEditingController();
  final _codeController = TextEditingController();
  final _pinController = TextEditingController();
  bool _showPin = false;

  // ---- Session state ----
  bool _connecting = false;
  String? _errorMessage;

  Room? _room;
  bool _isHost = false;
  String _hostControlToken = '';
  String _currentRoom = '';
  String _currentName = '';
  String _currentIdentity = '';
  int _maxParticipants = _maxParticipantsDefault;
  DateTime? _expiresAt;

  bool _connected = false;
  bool _microphoneEnabled = false;
  bool _cameraEnabled = false;
  bool _locked = false;
  bool _waitingForHost = false;
  bool _admitted = false;
  bool _ending = false;

  Timer? _pollTimer;
  Timer? _countdownTimer;
  String _countdown = '';

  // Host-side waiting room + admitted list
  final List<Map<String, dynamic>> _waitingGuests = [];
  int _admittedCount = 0;

  final _uuid = const Uuid();

  @override
  void dispose() {
    _pollTimer?.cancel();
    _countdownTimer?.cancel();
    _room?.disconnect();
    _nameController.dispose();
    _codeController.dispose();
    _pinController.dispose();
    super.dispose();
  }

  // ----------------------------------------------------------
  // VALIDATION / SANITIZATION
  // ----------------------------------------------------------

  static final _uuidRoomRe = RegExp(
    r'^private-[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
  );

  String _generateRoomCode() => 'private-${_uuid.v4().toLowerCase()}';

  String _normalizeRoomCodeInput(String raw) {
    var v = raw.trim().toLowerCase().replaceAll(RegExp(r'\s+'), '');
    if (v.isEmpty) return '';
    if (!v.startsWith('private-')) v = 'private-$v';
    return _uuidRoomRe.hasMatch(v) ? v : '';
  }

  String _generateIdentity() {
    final ts = DateTime.now().millisecondsSinceEpoch;
    final rand = _uuid.v4().substring(0, 8);
    return 'p_${ts}_$rand';
  }

  bool _validName(String v) {
    final t = v.trim();
    return t.isNotEmpty && t.length <= 50;
  }

  // ----------------------------------------------------------
  // ERROR / MESSAGE HELPERS
  // ----------------------------------------------------------

  String _friendlyError(Object e) {
    final s = e.toString().replaceFirst(RegExp(r'^Exception:\s*'), '').trim();
    final map = {
      'invalid_room': 'Invalid room code.',
      'invalid_name': 'Your name is not valid.',
      'invalid_pin': 'Incorrect broadcaster PIN.',
      'Unauthorized: incorrect PIN.': 'Incorrect broadcaster PIN.',
      'You were declined by the host.': 'The host declined your request.',
      'This room is locked.': 'This room is locked. Ask the host to unlock.',
      'This room is full.': 'This room is full.',
      'This room has expired.': 'This room has expired.',
      'Room does not exist or has ended.': 'The room has ended.',
      'Waiting room is full. Try again later.':
          'The waiting room is full. Try again shortly.',
      'Too many requests. Please try again shortly.':
          'Too many requests. Please try again shortly.',
      'Too many host actions. Slow down.':
          'Too many host actions. Please slow down.',
      'You are not registered in this room.':
          'The host ended the room or you are no longer in it.',
    };
    return map[s] ?? s;
  }

  void _showMessage(String msg, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        behavior: SnackBarBehavior.floating,
        backgroundColor: error ? Colors.red.shade700 : null,
      ),
    );
  }

  // ----------------------------------------------------------
  // HTTP HELPERS
  // ----------------------------------------------------------

  Future<Map<String, dynamic>> _postJson(
    String path,
    Map<String, dynamic> body, {
    Duration timeout = const Duration(seconds: 25),
  }) async {
    final resp = await http
        .post(
          Uri.parse('$_workerUrl$path'),
          headers: const {
            'Content-Type': 'application/json',
            'Accept': 'application/json',
          },
          body: jsonEncode(body),
        )
        .timeout(timeout);

    Map<String, dynamic> data;
    try {
      final decoded = jsonDecode(resp.body);
      if (decoded is! Map) throw const FormatException('Invalid server response.');
      data = Map<String, dynamic>.from(decoded);
    } catch (_) {
      throw Exception(
        'The server returned an invalid response (HTTP ${resp.statusCode}).',
      );
    }

    if (resp.statusCode < 200 || resp.statusCode >= 300) {
      final err = data['error']?.toString() ??
          data['message']?.toString() ??
          'HTTP ${resp.statusCode}';
      throw Exception(err);
    }
    return data;
  }

  Future<Map<String, dynamic>> _hostAdmin(
    String path,
    Map<String, dynamic> body,
  ) {
    if (_hostControlToken.isEmpty) {
      return Future.error(Exception('Host authorization missing.'));
    }
    return _postJson(path, {
      ...body,
      'roomName': _currentRoom,
      'hostControlToken': _hostControlToken,
    });
  }

  // ----------------------------------------------------------
  // PERMISSIONS
  // ----------------------------------------------------------

  Future<bool> _requestMediaPermissions() async {
    final mic = await Permission.microphone.request();
    if (!mic.isGranted) {
      if (!mounted) return false;
      final open = await showDialog<bool>(
        context: context,
        builder: (_) => AlertDialog(
          title: const Text('Microphone required'),
          content: const Text(
            'Private rooms need microphone access so you can be heard.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Not now'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Open settings'),
            ),
          ],
        ),
      );
      if (open == true) await openAppSettings();
      return false;
    }
    // Camera optional (listeners may never use it). Request quietly.
    await Permission.camera.request();
    return true;
  }

  // ----------------------------------------------------------
  // LOBBY ACTIONS
  // ----------------------------------------------------------

  Future<void> _createRoom() async {
    final name = _nameController.text.trim();
    final pin = _pinController.text.trim();
    if (!_validName(name)) {
      _showMessage('Enter your name.', error: true);
      return;
    }
    if (pin.isEmpty) {
      _showMessage('Enter your host PIN.', error: true);
      return;
    }

    final roomCode = _generateRoomCode();
    await _connect(
      roomCode: roomCode,
      name: name,
      role: 'host',
      pin: pin,
    );
  }

  Future<void> _joinRoom() async {
    final name = _nameController.text.trim();
    final code = _normalizeRoomCodeInput(_codeController.text);
    if (!_validName(name)) {
      _showMessage('Enter your name.', error: true);
      return;
    }
    if (code.isEmpty) {
      _showMessage('Enter a valid private room code.', error: true);
      return;
    }
    await _connect(
      roomCode: code,
      name: name,
      role: 'guest',
      pin: '',
    );
  }

  // ----------------------------------------------------------
  // CONNECT (shared host/guest path)
  // ----------------------------------------------------------

  Future<void> _connect({
    required String roomCode,
    required String name,
    required String role,
    required String pin,
  }) async {
    if (_connecting || _connected) return;

    setState(() {
      _connecting = true;
      _errorMessage = null;
    });

    Room? newRoom;

    try {
      final granted = await _requestMediaPermissions();
      if (!granted) throw Exception('Microphone permission is required.');

      final identity = _generateIdentity();

      final tokenData = await _postJson('/private_token', {
        'roomName': roomCode,
        'participantName': identity,
        'displayName': name,
        'role': role,
        if (role == 'host') 'broadcasterPin': pin,
      });

      final serverUrl = tokenData['serverUrl']?.toString() ?? '';
      final token = tokenData['token']?.toString() ?? '';
      if (serverUrl.isEmpty || token.isEmpty) {
        throw Exception('The server did not return a valid LiveKit token.');
      }

      newRoom = Room(
        roomOptions: const RoomOptions(adaptiveStream: true, dynacast: true),
      );
      newRoom.addListener(_onRoomChanged);
      newRoom.on<RoomDisconnectedEvent>(_onRoomDisconnected);

      await newRoom.connect(serverUrl, token);

      final isHost = role == 'host';

      // Host: enable local media immediately.
      // Guest: keep media OFF until admitted.
      if (isHost) {
        try {
          await newRoom.localParticipant?.setMicrophoneEnabled(true);
          _microphoneEnabled = true;
        } catch (_) {
          _microphoneEnabled = false;
        }
        try {
          await newRoom.localParticipant?.setCameraEnabled(false);
          _cameraEnabled = false;
        } catch (_) {}
      } else {
        try {
          await newRoom.localParticipant?.setMicrophoneEnabled(false);
          await newRoom.localParticipant?.setCameraEnabled(false);
        } catch (_) {}
        _microphoneEnabled = false;
        _cameraEnabled = false;
      }

      if (!mounted) {
        await newRoom.disconnect();
        return;
      }

      _room = newRoom;
      _isHost = isHost;
      _currentRoom = roomCode;
      _currentName = name;
      _currentIdentity = identity;
      _hostControlToken =
          isHost ? (tokenData['hostControlToken']?.toString() ?? '') : '';
      _maxParticipants =
          (tokenData['maxParticipants'] as num?)?.toInt() ??
              _maxParticipantsDefault;
      final expMs = (tokenData['expiresAt'] as num?)?.toInt();
      _expiresAt =
          expMs != null ? DateTime.fromMillisecondsSinceEpoch(expMs) : null;
      _locked = (tokenData['locked'] as bool?) ?? false;

      final initialStatus =
          (tokenData['status']?.toString() ?? (isHost ? 'host' : 'waiting'))
              .toLowerCase();

      _admitted = isHost || initialStatus == 'admitted';
      _waitingForHost = !isHost && !_admitted;

      setState(() {
        _connected = true;
        _connecting = false;
        _errorMessage = null;
      });

      _startPolling();
      _startCountdown();

      if (isHost) {
        await _refreshHostStatus(); // prime waiting list
      } else if (_admitted) {
        await _enableGuestMedia();
      }
    } catch (e) {
      if (newRoom != null) {
        try {
          newRoom.removeListener(_onRoomChanged);
          newRoom.off<RoomDisconnectedEvent>(_onRoomDisconnected);
          await newRoom.disconnect();
        } catch (_) {}
      }
      if (!mounted) return;
      setState(() {
        _connecting = false;
        _connected = false;
        _errorMessage = _friendlyError(e);
      });
    }
  }

  void _onRoomChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _onRoomDisconnected(RoomDisconnectedEvent event) async {
    if (_ending) return;
    if (!mounted) return;
    final reason = event.reason?.toString() ?? '';
    await _teardownRoom(showMessage: 'Disconnected: $reason');
  }

  // ----------------------------------------------------------
  // POLLING + COUNTDOWN
  // ----------------------------------------------------------

  void _startPolling() {
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(_pollInterval, (_) async {
      if (!mounted || !_connected) return;
      if (_isHost) {
        await _refreshHostStatus();
      } else if (!_admitted) {
        await _pollGuestStatus();
      }
    });
  }

  void _startCountdown() {
    _countdownTimer?.cancel();
    if (_expiresAt == null) return;
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted || _expiresAt == null) return;
      final d = _expiresAt!.difference(DateTime.now());
      if (d.isNegative) {
        _countdownTimer?.cancel();
        _handleExpiry();
        return;
      }
      final label = d.inHours > 0
          ? '${d.inHours}h ${d.inMinutes % 60}m'
          : '${d.inMinutes}m ${d.inSeconds % 60}s';
      if (label != _countdown) {
        setState(() => _countdown = label);
      }
    });
  }

  Future<void> _handleExpiry() async {
    if (_ending) return;
    _ending = true;
    await _teardownRoom(showMessage: 'This room has expired.');
  }

  // ----------------------------------------------------------
  // HOST: refresh waiting + admitted list
  // ----------------------------------------------------------

  Future<void> _refreshHostStatus() async {
    try {
      final data = await _hostAdmin('/private_status', const {});
      final participants =
          (data['participants'] as List?)?.cast<Map<String, dynamic>>() ?? [];
      final waiting = <Map<String, dynamic>>[];
      int admitted = 0;
      for (final p in participants) {
        final st = (p['status']?.toString() ?? '').toLowerCase();
        if (st == 'waiting') waiting.add(p);
        else if (st == 'admitted') admitted++;
      }
      if (!mounted) return;
      setState(() {
        _locked = (data['locked'] as bool?) ?? _locked;
        _waitingGuests
          ..clear()
          ..addAll(waiting);
        _admittedCount = admitted;
      });
    } catch (e) {
      // Non-fatal: network hiccup while polling should not blow up the UI.
      // Only surface if room truly ended.
      final msg = _friendlyError(e);
      if (msg.toLowerCase().contains('ended') ||
          msg.toLowerCase().contains('does not exist') ||
          msg.toLowerCase().contains('not registered')) {
        await _teardownRoom(showMessage: msg);
      }
    }
  }

  // ----------------------------------------------------------
  // GUEST: poll for admit / decline / end
  // ----------------------------------------------------------

  Future<void> _pollGuestStatus() async {
    try {
      final data = await _postJson('/private_status', {
        'roomName': _currentRoom,
        'participantName': _currentIdentity,
      });
      if ((data['ended'] as bool?) == true) {
        await _teardownRoom(showMessage: 'The host ended the room.');
        return;
      }
      final st = (data['status']?.toString() ?? '').toLowerCase();
      if (st == 'admitted' && !_admitted) {
        _admitted = true;
        _waitingForHost = false;
        if (mounted) setState(() {});
        await _enableGuestMedia();
      } else if (st == 'declined') {
        await _teardownRoom(
          showMessage: 'The host declined your request.',
        );
      }
    } catch (e) {
      final msg = _friendlyError(e);
      if (msg.toLowerCase().contains('ended') ||
          msg.toLowerCase().contains('does not exist') ||
          msg.toLowerCase().contains('not registered')) {
        await _teardownRoom(showMessage: msg);
      }
      // Otherwise keep polling — transient network error.
    }
  }

  Future<void> _enableGuestMedia() async {
    try {
      await _room?.localParticipant?.setMicrophoneEnabled(true);
      if (mounted) setState(() => _microphoneEnabled = true);
    } catch (_) {
      if (mounted) setState(() => _microphoneEnabled = false);
    }
    try {
      await _room?.localParticipant?.setCameraEnabled(false);
      if (mounted) setState(() => _cameraEnabled = false);
    } catch (_) {}
  }

  // ----------------------------------------------------------
  // HOST: admit / decline / lock / remove / end
  // ----------------------------------------------------------

  Future<void> _admitGuest(String identity) async {
    try {
      await _hostAdmin('/private_admit', {'guestIdentity': identity});
      _showMessage('Guest admitted.');
      await _refreshHostStatus();
    } catch (e) {
      _showMessage(_friendlyError(e), error: true);
    }
  }

  Future<void> _declineGuest(String identity) async {
    try {
      await _hostAdmin('/private_decline', {'guestIdentity': identity});
      _showMessage('Guest declined.');
      await _refreshHostStatus();
    } catch (e) {
      _showMessage(_friendlyError(e), error: true);
    }
  }

  Future<void> _toggleLock() async {
    final newState = !_locked;
    try {
      await _hostAdmin('/private_lock', {'locked': newState});
      if (!mounted) return;
      setState(() => _locked = newState);
      _showMessage(newState ? 'Room locked.' : 'Room unlocked.');
    } catch (e) {
      _showMessage(_friendlyError(e), error: true);
    }
  }

  Future<void> _removeParticipant(String identity) async {
    try {
      await _hostAdmin('/private_remove', {'participantIdentity': identity});
      _showMessage('Participant removed.');
      await _refreshHostStatus();
    } catch (e) {
      _showMessage(_friendlyError(e), error: true);
    }
  }

  Future<void> _endRoomForEveryone() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('End room for everyone?'),
        content: const Text('All guests will be disconnected.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('End room'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await _hostAdmin('/private_end', const {});
    } catch (_) {}
    await _teardownRoom(showMessage: 'Room ended.');
  }

  // ----------------------------------------------------------
  // LOCAL MEDIA CONTROLS
  // ----------------------------------------------------------

  Future<void> _toggleMicrophone() async {
    if (_room == null || !_connected || !_admitted) return;
    try {
      final next = !_microphoneEnabled;
      await _room!.localParticipant?.setMicrophoneEnabled(next);
      if (mounted) setState(() => _microphoneEnabled = next);
    } catch (e) {
      _showMessage('Microphone error: $e', error: true);
    }
  }

  Future<void> _toggleCamera() async {
    if (_room == null || !_connected || !_admitted) return;
    try {
      final next = !_cameraEnabled;
      await _room!.localParticipant?.setCameraEnabled(next);
      if (mounted) setState(() => _cameraEnabled = next);
    } catch (e) {
      _showMessage('Camera error: $e', error: true);
    }
  }

  Future<void> _toggleSpeaker() async {
    try {
      // Correct API for livekit_client 2.x.
      await Hardware.instance.setSpeakerphoneOn(!_speakerOn);
      if (mounted) setState(() => _speakerOn = !_speakerOn);
    } catch (e) {
      _showMessage('Speaker error: $e', error: true);
    }
  }

  bool _speakerOn = true;

  // ----------------------------------------------------------
  // LEAVE / TEARDOWN
  // ----------------------------------------------------------

  Future<void> _confirmLeave() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Leave room?'),
        content: Text(_isHost
            ? 'Guests will be disconnected if you end the room.'
            : 'You can rejoin with the same code while the room is active.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Stay'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Leave'),
          ),
        ],
      ),
    );
    if (ok == true) {
      if (_isHost) {
        try {
          await _hostAdmin('/private_end', const {});
        } catch (_) {}
      }
      await _teardownRoom(showMessage: 'You left the room.');
    }
  }

  Future<void> _teardownRoom({String? showMessage}) async {
    _ending = true;
    _pollTimer?.cancel();
    _pollTimer = null;
    _countdownTimer?.cancel();
    _countdownTimer = null;

    final oldRoom = _room;
    _room = null;

    if (oldRoom != null) {
      oldRoom.removeListener(_onRoomChanged);
      oldRoom.off<RoomDisconnectedEvent>(_onRoomDisconnected);
      try {
        await oldRoom.disconnect();
      } catch (_) {}
      try {
        await oldRoom.dispose();
      } catch (_) {}
    }

    if (!mounted) return;

    setState(() {
      _connected = false;
      _connecting = false;
      _isHost = false;
      _admitted = false;
      _waitingForHost = false;
      _microphoneEnabled = false;
      _cameraEnabled = false;
      _hostControlToken = '';
      _currentRoom = '';
      _currentName = '';
      _currentIdentity = '';
      _waitingGuests.clear();
      _admittedCount = 0;
      _locked = false;
      _expiresAt = null;
      _countdown = '';
      _errorMessage = null;
    });

    _ending = false;
    if (showMessage != null) _showMessage(showMessage);
  }

  // ----------------------------------------------------------
  // CLIPBOARD / SHARE
  // ----------------------------------------------------------

  Future<void> _copyCode() async {
    if (_currentRoom.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: _currentRoom));
    _showMessage('Room code copied.');
  }

  Future<void> _copyShareText() async {
    if (_currentRoom.isEmpty) return;
    final text =
        'Join my Graceway Private Room.\n\n'
        'Room code: $_currentRoom\n\n'
        'Open Graceway → Private Rooms → Join, and paste the code.';
    await Clipboard.setData(ClipboardData(text: text));
    _showMessage('Invitation copied. Paste it into WhatsApp.');
  }

  // ----------------------------------------------------------
  // UI: LOBBY
  // ----------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_connected,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        await _confirmLeave();
      },
      child: Scaffold(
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
          child: _connected ? _buildInRoom() : _buildLobby(),
        ),
      ),
    );
  }

  Widget _buildLobby() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(17),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildHeroCard(),
          const SizedBox(height: 20),
          if (_errorMessage != null) ...[
            Container(
              padding: const EdgeInsets.all(13),
              decoration: BoxDecoration(
                color: Colors.red.shade50,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.red.shade200),
              ),
              child: Row(
                children: [
                  Icon(Icons.error_outline, color: Colors.red.shade800),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      _errorMessage!,
                      style: TextStyle(
                        color: Colors.red.shade900,
                        height: 1.4,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
          ],
          _buildField(
            controller: _nameController,
            label: 'Your name',
            hint: 'e.g. Michael',
            icon: Icons.person_outline,
          ),
          const SizedBox(height: 22),
          _sectionTitle('Host a new room'),
          const SizedBox(height: 10),
          _buildField(
            controller: _pinController,
            label: 'Broadcaster PIN',
            hint: 'Host PIN',
            icon: Icons.key_rounded,
            obscure: true,
            suffix: IconButton(
              onPressed: () => setState(() => _showPin = !_showPin),
              icon: Icon(_showPin ? Icons.visibility_off : Icons.visibility),
            ),
          ),
          const SizedBox(height: 12),
          _primaryActionButton(
            label: 'Create private room',
            icon: Icons.add_call,
            onPressed: _connecting ? null : _createRoom,
          ),
          const SizedBox(height: 24),
          _sectionTitle('Join a room'),
          const SizedBox(height: 10),
          _buildField(
            controller: _codeController,
            label: 'Room code',
            hint: 'Paste the private-xxxx code',
            icon: Icons.meeting_room_outlined,
            autocorrect: false,
          ),
          const SizedBox(height: 12),
          _secondaryActionButton(
            label: 'Request to join',
            icon: Icons.login,
            onPressed: _connecting ? null : _joinRoom,
          ),
          if (_connecting) ...[
            const SizedBox(height: 20),
            const Center(
              child: CircularProgressIndicator(color: kBlue),
            ),
          ],
          const SizedBox(height: 24),
          _trustDisclosureCard(),
        ],
      ),
    );
  }

  Widget _buildHeroCard() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [kBlue, Color(0xFF274A9A)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(22),
      ),
      child: const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.video_call_rounded, color: kGold, size: 42),
          SizedBox(height: 12),
          Text(
            'Private video rooms',
            style: TextStyle(
              color: Colors.white,
              fontSize: 21,
              fontWeight: FontWeight.bold,
            ),
          ),
          SizedBox(height: 6),
          Text(
            'For prayer, counselling, or small group fellowship. '
            'Only people you invite can join — and the host approves '
            'every guest before they enter.',
            style: TextStyle(color: Colors.white70, height: 1.5, fontSize: 13),
          ),
        ],
      ),
    );
  }

  Widget _trustDisclosureCard() {
    final relayHost = Uri.tryParse(_workerUrl)?.host ?? 'relay';
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFF0F2F7),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: kBlue.withValues(alpha: 0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.lock_outline, color: kBlue, size: 18),
              SizedBox(width: 8),
              Text(
                'How private rooms work',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            '• Invite-only: only people with your room code can join.\n'
            '• The host approves each guest before they enter.\n'
            '• Media is relayed through $relayHost.\n'
            '• Not end-to-end encrypted. Do not use for emergencies.',
            style: const TextStyle(fontSize: 12, height: 1.5),
          ),
        ],
      ),
    );
  }

  Widget _sectionTitle(String text) {
    return Text(
      text,
      style: const TextStyle(
        fontWeight: FontWeight.bold,
        fontSize: 16,
        color: kBlue,
      ),
    );
  }

  Widget _buildField({
    required TextEditingController controller,
    required String label,
    required String hint,
    required IconData icon,
    bool obscure = false,
    bool autocorrect = true,
    Widget? suffix,
  }) {
    return TextField(
      controller: controller,
      obscureText: obscure && !_showPin,
      autocorrect: autocorrect,
      enableSuggestions: autocorrect,
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        prefixIcon: Icon(icon, color: kBlue),
        suffixIcon: suffix,
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
      ),
    );
  }

  Widget _primaryActionButton({
    required String label,
    required IconData icon,
    required VoidCallback? onPressed,
  }) {
    return SizedBox(
      height: 52,
      child: ElevatedButton.icon(
        onPressed: onPressed,
        icon: Icon(icon),
        label: Text(
          label,
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
        ),
        style: ElevatedButton.styleFrom(
          backgroundColor: kBlue,
          foregroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(13),
          ),
        ),
      ),
    );
  }

  Widget _secondaryActionButton({
    required String label,
    required IconData icon,
    required VoidCallback? onPressed,
  }) {
    return SizedBox(
      height: 52,
      child: OutlinedButton.icon(
        onPressed: onPressed,
        icon: Icon(icon),
        label: Text(
          label,
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
        ),
        style: OutlinedButton.styleFrom(
          foregroundColor: kBlue,
          side: const BorderSide(color: kBlue, width: 1.5),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(13),
          ),
        ),
      ),
    );
  }

  // ----------------------------------------------------------
  // UI: IN-ROOM
  // ----------------------------------------------------------

  Widget _buildInRoom() {
    return Column(
      children: [
        Expanded(child: _buildRoomBody()),
        _buildBottomBar(),
      ],
    );
  }

  Widget _buildRoomBody() {
    if (!_connected) {
      return const Center(child: CircularProgressIndicator(color: kBlue));
    }

    if (_isHost) return _buildHostRoom();
    return _buildGuestRoom();
  }

  Widget _buildHostRoom() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(17),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _roomHeader(isHost: true),
          const SizedBox(height: 16),
          _codeCard(),
          const SizedBox(height: 16),
          _hostWaitingCard(),
          const SizedBox(height: 16),
          _hostParticipantsCard(),
          const SizedBox(height: 16),
          _hostActionsCard(),
        ],
      ),
    );
  }

  Widget _buildGuestRoom() {
    return Stack(
      children: [
        SingleChildScrollView(
          padding: const EdgeInsets.all(17),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _roomHeader(isHost: false),
              const SizedBox(height: 16),
              if (_admitted)
                _guestAdmittedCard()
              else
                _guestWaitingCard(),
              const SizedBox(height: 16),
              _guestParticipantsCard(),
            ],
          ),
        ),
      ],
    );
  }

  Widget _roomHeader({required bool isHost}) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isHost ? kBlue : const Color(0xFFEAF5EE),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Icon(
            isHost ? Icons.shield : Icons.headphones,
            color: isHost ? kGold : Colors.green.shade700,
            size: 28,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isHost ? 'Hosting' : (_admitted ? 'In room' : 'Waiting'),
                  style: TextStyle(
                    color: isHost ? Colors.white : Colors.green.shade900,
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                  ),
                ),
                Text(
                  _currentRoom,
                  style: TextStyle(
                    color: isHost ? Colors.white70 : Colors.green.shade900,
                    fontSize: 11,
                    fontFamily: 'monospace',
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          if (_locked)
            const Padding(
              padding: EdgeInsets.only(left: 6),
              child: Icon(Icons.lock, color: kGold, size: 20),
            ),
          if (_countdown.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(left: 6),
              child: Text(
                _countdown,
                style: TextStyle(
                  color: isHost ? Colors.white : Colors.green.shade900,
                  fontWeight: FontWeight.bold,
                  fontSize: 12,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _codeCard() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: kBlue.withValues(alpha: 0.15)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Share this code only with people you trust',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
          ),
          const SizedBox(height: 8),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: const Color(0xFFF0F2F7),
              borderRadius: BorderRadius.circular(8),
            ),
            child: SelectableText(
              _currentRoom,
              style: const TextStyle(
                fontFamily: 'monospace',
                fontSize: 12,
                color: kBlue,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _copyCode,
                  icon: const Icon(Icons.copy, size: 18),
                  label: const Text('Copy code'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _copyShareText,
                  icon: const Icon(Icons.share_outlined, size: 18),
                  label: const Text('Copy invite'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _hostWaitingCard() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.person_add, color: kBlue),
              const SizedBox(width: 8),
              const Text(
                'Waiting to join',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
              ),
              const Spacer(),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: _waitingGuests.isEmpty
                      ? Colors.grey.shade200
                      : kGold,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  '${_waitingGuests.length}',
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 12,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (_waitingGuests.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Text(
                'No one is waiting right now.',
                style: TextStyle(color: Colors.black54, fontSize: 12),
              ),
            )
          else
            ..._waitingGuests.map((g) {
              final id = g['identity']?.toString() ?? '';
              final name = g['displayName']?.toString() ?? id;
              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 16,
                      backgroundColor: const Color(0xFFEAF0FF),
                      child: Text(
                        name.isNotEmpty ? name[0].toUpperCase() : '?',
                        style: const TextStyle(
                          color: kBlue,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            name,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          Text(
                            id,
                            style: const TextStyle(
                              fontSize: 10,
                              color: Colors.black54,
                              fontFamily: 'monospace',
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    TextButton(
                      onPressed: () => _declineGuest(id),
                      child: const Text('Decline'),
                    ),
                    FilledButton(
                      onPressed: () => _admitGuest(id),
                      child: const Text('Admit'),
                    ),
                  ],
                ),
              );
            }),
        ],
      ),
    );
  }

  Widget _hostParticipantsCard() {
    final remotes = _room?.remoteParticipants.values.toList() ?? [];
    final local = _room?.localParticipant;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.people_alt_outlined, color: kBlue),
              const SizedBox(width: 8),
              const Text(
                'In this room',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
              ),
              const Spacer(),
              Text(
                '${(_admittedCount + 1).clamp(0, _maxParticipants)} / $_maxParticipants',
                style: const TextStyle(
                  color: kBlue,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          _participantRow(
            name: _currentName,
            subtitle: 'You • HOST',
            isHost: true,
            isLocal: true,
            mic: local?.isMicrophoneEnabled ?? _microphoneEnabled,
          ),
          ...remotes.map((p) {
            final isHostP = _isHostMetadata(p.metadata);
            return Padding(
              padding: const EdgeInsets.only(top: 8),
              child: _participantRow(
                name: p.name.isNotEmpty ? p.name : p.identity,
                subtitle: p.identity,
                isHost: isHostP,
                mic: p.isMicrophoneEnabled,
                onRemove: isHostP
                    ? null
                    : () => _removeParticipant(p.identity),
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _hostActionsCard() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _toggleLock,
                  icon: Icon(_locked ? Icons.lock_open : Icons.lock),
                  label: Text(_locked ? 'Unlock' : 'Lock'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _endRoomForEveryone,
                  icon: const Icon(Icons.call_end, color: Colors.red),
                  label: const Text(
                    'End room',
                    style: TextStyle(color: Colors.red),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _guestWaitingCard() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: kBlue.withValues(alpha: 0.15)),
      ),
      child: Column(
        children: [
          const SizedBox(
            height: 24,
            width: 24,
            child: CircularProgressIndicator(strokeWidth: 2, color: kBlue),
          ),
          const SizedBox(height: 14),
          const Text(
            'Waiting for the host to admit you',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 6),
          const Text(
            'Your camera and microphone stay off until the host approves '
            'your request.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.black54, fontSize: 12, height: 1.4),
          ),
        ],
      ),
    );
  }

  Widget _guestAdmittedCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFEAF5EE),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        children: [
          const Icon(Icons.check_circle, color: Colors.green, size: 34),
          const SizedBox(height: 6),
          const Text(
            'You are in the room',
            style: TextStyle(
              fontWeight: FontWeight.bold,
              color: Colors.green,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'You joined as a listener. The host controls the microphone.',
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.black54, fontSize: 12),
          ),
        ],
      ),
    );
  }

  Widget _guestParticipantsCard() {
    final remotes = _room?.remoteParticipants.values.toList() ?? [];
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.people_alt_outlined, color: kBlue),
              const SizedBox(width: 8),
              const Text(
                'People here',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
              ),
              const Spacer(),
              Text(
                '${(_admitted ? 1 : 0) + remotes.length}',
                style: const TextStyle(
                  color: kBlue,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          _participantRow(
            name: _currentName,
            subtitle: 'You • ${_admitted ? "LISTENER" : "WAITING"}',
            mic: _microphoneEnabled,
            isLocal: true,
          ),
          ...remotes.map((p) {
            final isHostP = _isHostMetadata(p.metadata);
            return Padding(
              padding: const EdgeInsets.only(top: 8),
              child: _participantRow(
                name: p.name.isNotEmpty ? p.name : p.identity,
                subtitle: isHostP ? 'Host' : p.identity,
                isHost: isHostP,
                mic: p.isMicrophoneEnabled,
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _participantRow({
    required String name,
    required String subtitle,
    required bool mic,
    bool isHost = false,
    bool isLocal = false,
    VoidCallback? onRemove,
  }) {
    return Row(
      children: [
        CircleAvatar(
          radius: 16,
          backgroundColor: isHost ? kBlue : const Color(0xFFEAF0FF),
          child: Text(
            name.isNotEmpty ? name[0].toUpperCase() : '?',
            style: TextStyle(
              color: isHost ? kGold : kBlue,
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
                    const Icon(Icons.star, color: kGold, size: 14),
                  ],
                  if (isLocal) ...[
                    const SizedBox(width: 6),
                    const Text(
                      '(you)',
                      style: TextStyle(fontSize: 11, color: Colors.black54),
                    ),
                  ],
                ],
              ),
              Text(
                subtitle,
                style: const TextStyle(
                  fontSize: 11,
                  color: Colors.black54,
                  fontFamily: 'monospace',
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
        Icon(
          mic ? Icons.mic : Icons.mic_off,
          color: mic ? Colors.green : Colors.red,
          size: 18,
        ),
        if (onRemove != null) ...[
          const SizedBox(width: 6),
          IconButton(
            onPressed: onRemove,
            icon: const Icon(Icons.person_remove, color: Colors.red),
            tooltip: 'Remove',
          ),
        ],
      ],
    );
  }

  bool _isHostMetadata(String? metadata) {
    if (metadata == null || metadata.isEmpty) return false;
    try {
      final m = jsonDecode(metadata);
      return m is Map && m['role'] == 'host';
    } catch (_) {
      return false;
    }
  }

  // ----------------------------------------------------------
  // UI: BOTTOM BAR
  // ----------------------------------------------------------

  Widget _buildBottomBar() {
    final canUseMedia = _connected && _admitted;
    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
        color: Colors.black87,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            _controlButton(
              icon: _microphoneEnabled ? Icons.mic : Icons.mic_off,
              label: _microphoneEnabled ? 'Mute' : 'Unmute',
              onPressed: canUseMedia ? _toggleMicrophone : null,
            ),
            if (_isHost)
              _controlButton(
                icon: _cameraEnabled ? Icons.videocam : Icons.videocam_off,
                label: _cameraEnabled ? 'Cam off' : 'Cam on',
                onPressed: canUseMedia ? _toggleCamera : null,
              ),
            _controlButton(
              icon: _speakerOn ? Icons.volume_up : Icons.volume_off,
              label: 'Speaker',
              onPressed: canUseMedia ? _toggleSpeaker : null,
            ),
            _controlButton(
              icon: Icons.call_end,
              label: 'Leave',
              color: Colors.red,
              onPressed: _confirmLeave,
            ),
          ],
        ),
      ),
    );
  }

  Widget _controlButton({
    required IconData icon,
    required String label,
    required VoidCallback? onPressed,
    Color? color,
  }) {
    final enabled = onPressed != null;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        InkWell(
          onTap: onPressed,
          borderRadius: BorderRadius.circular(28),
          child: Container(
            width: 50,
            height: 50,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: enabled
                  ? (color ?? Colors.white24)
                  : Colors.white10,
            ),
            child: Icon(
              icon,
              color: enabled ? Colors.white : Colors.white38,
              size: 22,
            ),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          label,
          style: TextStyle(
            color: enabled ? Colors.white : Colors.white38,
            fontSize: 10,
          ),
        ),
      ],
    );
  }
}
