import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:just_audio/just_audio.dart';
import 'package:just_audio_background/just_audio_background.dart';
import 'package:livekit_client/livekit_client.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:url_launcher/url_launcher.dart';

import 'audio_player_service.dart';

// ============================================================
// GRACEWAY RADIO — OPEN LINE AUDIO ROOM
// Worker: graceway-live-api
// ============================================================

const String _workerUrl =
    'https://graceway-live-api.gracewayandhealingministries.workers.dev';

const String _fixedRoom = 'graceway-live';

// Music a listener hears while waiting for the host.
const String _waitingAsset = 'assets/audio/offline_worship.mp3';
const double _waitingVolume = 0.25;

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

  Room? _room;
  EventsListener<RoomEvent>? _roomListener;
  Timer? _pollTimer;

  String _liveIdentity = '';
  String _roomName = '';

  // Only the host receives and uses this moderation token.
  String _sessionToken = '';

  bool _busy = false;
  bool _connected = false;
  bool _isHost = false;
  bool _micEnabled = false;
  bool _speakerEnabled = true;
  bool _handRaised = false;
  bool _speaking = false;

  bool _waitingMusicOn = false;
  bool _musicBusy = false;
  bool _closed = false;

  final Set<String> _raisedHands = {};
  final Set<String> _hostIdentities = {};

  List<Map<String, dynamic>> get _participants {
    final room = _room;
    if (room == null) return [];

    final result = <Map<String, dynamic>>[];

    for (final p in room.remoteParticipants.values) {
      final identity = p.identity;
      final isHost = _hostIdentities.contains(identity);

      result.add({
        'identity': identity,
        'displayName': p.name.isNotEmpty ? p.name : identity,
        'role': isHost ? 'host' : 'listener',
        'handRaised': _raisedHands.contains(identity),
        'isSpeaking': p.isMicrophoneEnabled() == true,
      });
    }

    return result;
  }

  // Someone who is allowed to talk (the host) is in the room.
  bool get _hostPresent =>
      _room?.remoteParticipants.values
          .any((p) => p.permissions.canPublish == true) ??
      false;

  @override
  void initState() {
    super.initState();
    _roomCodeController.text = _fixedRoom;
  }

  @override
  void dispose() {
    _closed = true;
    unawaited(_updateWaitingMusic());

    _pollTimer?.cancel();
    _nameController.dispose();
    _roomCodeController.dispose();
    _pinController.dispose();
    _roomListener?.dispose();

    final room = _room;
    if (room != null) {
      unawaited(room.disconnect());
    }

    super.dispose();
  }

  // ----------------------------------------------------------
  // WAITING-ROOM MUSIC (listeners only)
  // Uses the app's single shared player.
  // ----------------------------------------------------------

  bool get _wantsWaitingMusic =>
      !_closed && _connected && !_isHost && !_speaking && !_hostPresent;

  Future<void> _updateWaitingMusic() async {
    if (_musicBusy) return;
    _musicBusy = true;

    final player = audioPlayerService.player;

    try {
      // Loop, because the room can change while audio is loading.
      while (_wantsWaitingMusic != _waitingMusicOn) {
        if (_wantsWaitingMusic) {
          _waitingMusicOn = true;

          await player.pause();
          await player.setAudioSource(
            AudioSource.asset(
              _waitingAsset,
              tag: const MediaItem(
                id: 'graceway-waiting-room',
                title: 'Waiting for the host',
                artist: 'Graceway Worship',
                album: 'Graceway Waiting Room',
              ),
            ),
          );
          await player.setLoopMode(LoopMode.one);
          await player.setVolume(_waitingVolume);

          if (_wantsWaitingMusic) unawaited(player.play());
        } else {
          _waitingMusicOn = false;

          await player.pause();
          await player.setVolume(1.0);
          await player.setLoopMode(LoopMode.off);
        }
      }
    } catch (e) {
      debugPrint('Waiting room music error: $e');
    } finally {
      _musicBusy = false;
    }
  }

  // ----------------------------------------------------------
  // HTTP API
  // ----------------------------------------------------------

  Future<Map<String, dynamic>> _post(
    String endpoint,
    Map<String, dynamic> data, {
    String? sessionToken,
  }) async {
    final url = '${_workerUrl.replaceAll(RegExp(r'/+$'), '')}/$endpoint';

    final headers = <String, String>{
      'Content-Type': 'application/json',
      'Accept': 'application/json',
    };

    if (sessionToken != null && sessionToken.isNotEmpty) {
      headers['Authorization'] = 'Bearer $sessionToken';
    }

    http.Response response;

    try {
      response = await http
          .post(Uri.parse(url), headers: headers, body: jsonEncode(data))
          .timeout(const Duration(seconds: 20));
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
      return 'Cannot reach Graceway server. Check your internet connection.';
    }

    if (s.contains('TimeoutException')) {
      return 'Connection timed out. Please try again.';
    }

    return s.replaceFirst('Exception: ', '');
  }

  String _normalizeWsUrl(String raw) {
    var url = raw.trim();

    if (url.startsWith('https://')) {
      url = 'wss://${url.substring('https://'.length)}';
    } else if (url.startsWith('http://')) {
      url = 'ws://${url.substring('http://'.length)}';
    }

    return url;
  }

  // ----------------------------------------------------------
  // HOST: OPEN ROOM
  // ----------------------------------------------------------

  Future<void> _openRoomAsHost() async {
    if (_busy || _connected) return;

    final name = _nameController.text.trim();
    final pin = _pinController.text.trim();

    if (name.isEmpty) {
      _showError('Enter your display name.');
      return;
    }

    if (name.length > 80) {
      _showError('Display name is too long.');
      return;
    }

    if (pin.isEmpty) {
      _showError('Enter your host PIN.');
      return;
    }

    setState(() => _busy = true);

    try {
      final result = await _post('token', {
        'roomName': _fixedRoom,
        'participantName': name,
        'role': 'broadcaster',
        'broadcasterPin': pin,
      });

      final serverUrl = result['serverUrl']?.toString() ?? '';
      final token = result['token']?.toString() ?? '';
      final identity = result['identity']?.toString() ?? name;
      final sessionToken = result['sessionToken']?.toString() ?? '';

      if (serverUrl.isEmpty || token.isEmpty) {
        throw Exception('Server did not return a LiveKit token.');
      }

      if (sessionToken.isEmpty) {
        throw Exception(
          'Server did not return a host session token. '
          'Check that the deployed Worker is version 3.0.0.',
        );
      }

      await _connectToRoom(
        serverUrl: serverUrl,
        token: token,
        liveIdentity: identity,
        isHost: true,
        sessionToken: sessionToken,
      );

      _pinController.clear();
    } catch (e) {
      _showError(_cleanError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  // ----------------------------------------------------------
  // LISTENER: JOIN ROOM
  // ----------------------------------------------------------

  Future<void> _joinAsListener() async {
    if (_busy || _connected) return;

    final name = _nameController.text.trim();
    final code = _roomCodeController.text.trim();

    if (name.isEmpty) {
      _showError('Enter your display name.');
      return;
    }

    if (name.length > 80) {
      _showError('Display name is too long.');
      return;
    }

    if (code != _fixedRoom) {
      _showError('Use room code: $_fixedRoom');
      return;
    }

    setState(() => _busy = true);

    try {
      final result = await _post('token', {
        'roomName': _fixedRoom,
        'participantName': name,
        'role': 'viewer',
      });

      final serverUrl = result['serverUrl']?.toString() ?? '';
      final token = result['token']?.toString() ?? '';
      final identity = result['identity']?.toString() ?? name;

      if (serverUrl.isEmpty || token.isEmpty) {
        throw Exception('Server did not return a LiveKit token.');
      }

      await _connectToRoom(
        serverUrl: serverUrl,
        token: token,
        liveIdentity: identity,
        isHost: false,
      );
    } catch (e) {
      _showError(_cleanError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  // ----------------------------------------------------------
  // CONNECT TO LIVEKIT
  // ----------------------------------------------------------

  Future<void> _connectToRoom({
    required String serverUrl,
    required String token,
    required String liveIdentity,
    required bool isHost,
    String sessionToken = '',
  }) async {
    final wsUrl = _normalizeWsUrl(serverUrl);

    if (!wsUrl.startsWith('wss://') && !wsUrl.startsWith('ws://')) {
      throw Exception('Invalid LIVEKIT_URL returned by server.');
    }

    if (isHost) {
      final permission = await Permission.microphone.request();

      if (!permission.isGranted) {
        throw Exception(
          'Microphone permission is required to host an audio room.',
        );
      }
    }

    // Stop radio or library audio so it does not cover the room.
    try {
      await audioPlayerService.pause();
    } catch (_) {}

    final newRoom = Room(
      roomOptions: const RoomOptions(adaptiveStream: false, dynacast: true),
    );

    try {
      await newRoom.connect(wsUrl, token).timeout(
            const Duration(seconds: 20),
          );

      await newRoom.localParticipant?.setMicrophoneEnabled(isHost);
      await newRoom.localParticipant?.setCameraEnabled(false);

      newRoom.addListener(_onRoomChanged);

      final listener = newRoom.createListener();

      // The server changes the participant's actual LiveKit permission.
      // This event is the source of truth for speaking access.
      listener.on<ParticipantPermissionsUpdatedEvent>((event) {
        unawaited(_updateWaitingMusic());

        if (isHost) return;
        if (event.participant.identity != liveIdentity) return;

        final canPublish = event.participant.permissions.canPublish == true;

        if (canPublish) {
          _enableMicAfterGrant();
        } else {
          _disableMicAfterRevoke();
        }
      });

      // Data messages are used only for hand-raise and display signals.
      // They do NOT grant or revoke microphone permissions.
      listener.on<DataReceivedEvent>((event) {
        try {
          final decoded = jsonDecode(utf8.decode(event.data));

          if (decoded is! Map) return;

          final type = decoded['type']?.toString() ?? '';
          final identity = decoded['identity']?.toString() ?? '';

          if (type == 'hand_raised' && identity.isNotEmpty) {
            _raisedHands.add(identity);
            if (mounted) setState(() {});
          } else if (type == 'hand_lowered' && identity.isNotEmpty) {
            _raisedHands.remove(identity);
            if (mounted) setState(() {});
          } else if (type == 'host_hello' && identity.isNotEmpty) {
            _hostIdentities.add(identity);
            if (mounted) setState(() {});
          }
        } catch (_) {}
      });

      // Tell people who join later who the host is.
      listener.on<ParticipantConnectedEvent>((event) {
        unawaited(_updateWaitingMusic());

        if (!isHost) return;

        Future<void>.delayed(const Duration(seconds: 1), () {
          return _publishData({
            'type': 'host_hello',
            'identity': liveIdentity,
          });
        });
      });

      listener.on<ParticipantDisconnectedEvent>((event) {
        final identity = event.participant.identity;
        _raisedHands.remove(identity);
        _hostIdentities.remove(identity);

        unawaited(_updateWaitingMusic());

        if (mounted) setState(() {});
      });

      _roomListener = listener;

      if (!mounted) {
        await newRoom.disconnect();
        return;
      }

      setState(() {
        _room = newRoom;
        _roomName = _fixedRoom;
        _liveIdentity = liveIdentity;
        _isHost = isHost;
        _sessionToken = isHost ? sessionToken : '';
        _connected = true;
        _micEnabled = isHost;
        _speakerEnabled = true;
        _handRaised = false;
        _speaking = isHost;
      });

      if (isHost) {
        _hostIdentities.add(liveIdentity);

        await _publishData({
          'type': 'host_hello',
          'identity': liveIdentity,
        });

        if (mounted) setState(() {});
      }

      unawaited(_updateWaitingMusic());
      _startPolling();
    } catch (e) {
      await newRoom.disconnect();
      rethrow;
    }
  }

  void _onRoomChanged() {
    if (mounted) setState(() {});
  }

  // ----------------------------------------------------------
  // SERVER-GRANTED MICROPHONE
  // ----------------------------------------------------------

  Future<void> _enableMicAfterGrant() async {
    try {
      final permission = await Permission.microphone.request();

      if (!permission.isGranted) {
        _showError('Allow microphone permission to speak.');
        return;
      }

      await _room?.localParticipant?.setMicrophoneEnabled(true);

      if (mounted) {
        setState(() {
          _micEnabled = true;
          _speaking = true;
          _handRaised = false;
        });
      }

      unawaited(_updateWaitingMusic());
      _showMessage('You are invited to speak.');
    } catch (e) {
      _showError('Could not enable microphone: $e');
    }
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

      unawaited(_updateWaitingMusic());
      _showMessage('Your speaking permission was revoked.');
    } catch (_) {}
  }

  // ----------------------------------------------------------
  // ROOM REFRESH
  // ----------------------------------------------------------

  void _startPolling() {
    _pollTimer?.cancel();

    _pollTimer = Timer.periodic(const Duration(seconds: 3), (_) {
      if (mounted && _connected) {
        unawaited(_updateWaitingMusic());
        setState(() {});
      }
    });
  }

  // ----------------------------------------------------------
  // HAND RAISE
  // ----------------------------------------------------------

  Future<void> _toggleHand() async {
    if (_isHost) return;

    if (_speaking) {
      _showMessage('You are already allowed to speak.');
      return;
    }

    final next = !_handRaised;

    setState(() => _handRaised = next);

    await _publishData({
      'type': next ? 'hand_raised' : 'hand_lowered',
      'identity': _liveIdentity,
    });

    if (next) _showMessage('Hand raised. The host will see it.');
  }

  Future<void> _publishData(Map<String, dynamic> payload) async {
    try {
      final bytes = Uint8List.fromList(utf8.encode(jsonEncode(payload)));

      await _room?.localParticipant?.publishData(bytes, reliable: true);
    } catch (_) {}
  }

  // ----------------------------------------------------------
  // HOST MODERATION — SERVER AUTHENTICATED
  // ----------------------------------------------------------

  Future<void> _grantSpeak(String identity) async {
    if (!_isHost || _sessionToken.isEmpty) return;

    try {
      await _post(
        'grant',
        {'identity': identity},
        sessionToken: _sessionToken,
      );

      if (mounted) {
        setState(() => _raisedHands.remove(identity));
      }

      _showMessage('Speaking permission granted.');
    } catch (e) {
      _showError('Could not grant permission: ${_cleanError(e)}');
    }
  }

  Future<void> _revokeSpeak(String identity) async {
    if (!_isHost || _sessionToken.isEmpty) return;

    try {
      await _post(
        'revoke',
        {'identity': identity},
        sessionToken: _sessionToken,
      );

      _showMessage('Speaking permission revoked.');
    } catch (e) {
      _showError('Could not mute listener: ${_cleanError(e)}');
    }
  }

  Future<void> _removeListener(String identity) async {
    if (!_isHost || _sessionToken.isEmpty) return;

    final confirmed = await _confirm(
      'Remove listener?',
      'They will be disconnected from the room.',
    );

    if (!confirmed) return;

    try {
      await _post(
        'remove',
        {'identity': identity},
        sessionToken: _sessionToken,
      );

      _raisedHands.remove(identity);
      _showMessage('Listener removed.');
    } catch (e) {
      _showError('Could not remove listener: ${_cleanError(e)}');
    }
  }

  Future<void> _endRoom() async {
    if (!_isHost || _sessionToken.isEmpty) return;

    final confirmed = await _confirm(
      'End room?',
      'All listeners will be disconnected.',
    );

    if (!confirmed) return;

    try {
      await _post('end', {}, sessionToken: _sessionToken);

      await _disconnect();
      _showMessage('Room ended successfully.');
    } catch (e) {
      _showError('Could not end room: ${_cleanError(e)}');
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

      if (mounted) {
        setState(() => _micEnabled = next);
      }
    } catch (e) {
      _showError('Microphone error: $e');
    }
  }

  Future<void> _toggleSpeaker() async {
    final next = !_speakerEnabled;

    try {
      await Hardware.instance.setSpeakerphoneOn(next);
    } catch (_) {}

    if (mounted) {
      setState(() => _speakerEnabled = next);
    }
  }

  // ----------------------------------------------------------
  // LEAVE / DISCONNECT
  // ----------------------------------------------------------

  Future<void> _leave() async {
    if (_isHost) {
      await _endRoom();
      return;
    }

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

    // Stop the waiting music first.
    _connected = false;
    await _updateWaitingMusic();

    final oldRoom = _room;
    _room = null;

    if (oldRoom != null) {
      oldRoom.removeListener(_onRoomChanged);

      try {
        await oldRoom.disconnect();
      } catch (_) {}
    }

    _roomListener?.dispose();
    _roomListener = null;

    _raisedHands.clear();
    _hostIdentities.clear();

    if (!mounted) return;

    setState(() {
      _connected = false;
      _isHost = false;
      _micEnabled = false;
      _speaking = false;
      _handRaised = false;
      _roomName = '';
      _liveIdentity = '';
      _sessionToken = '';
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

    final message = 'Join me on Graceway Radio — room: $_roomName\n\n'
        'Open the Graceway app → tap the microphone icon → '
        'Join as Listener.\n\n'
        'Install: https://owowa17.github.io/graceway-ministries-app/';

    final uri = Uri.parse(
      'https://wa.me/?text=${Uri.encodeComponent(message)}',
    );

    try {
      final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);

      if (!ok && mounted) {
        await Clipboard.setData(ClipboardData(text: message));
        _showMessage('Room invite copied (WhatsApp not available).');
      }
    } catch (_) {
      await Clipboard.setData(ClipboardData(text: message));

      if (mounted) {
        _showMessage('Room invite copied.');
      }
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

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg)),
    );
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
          _input(
            _pinController,
            'Host PIN',
            Icons.lock_outline,
            obscure: true,
          ),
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
            _fixedRoom,
            Icons.headset_mic_outlined,
          ),
          const SizedBox(height: 6),
          const Text(
            'Server room code: $_fixedRoom',
            style: TextStyle(fontSize: 11, color: Colors.black54),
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
    final waiting =
        _participants.where((p) => p['handRaised'] == true).toList();

    final others =
        _participants.where((p) => p['handRaised'] != true).toList();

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
                        fontSize: 12,
                        fontFamily: 'monospace',
                      ),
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
              if (!_isHost && !_hostPresent)
                const Padding(
                  padding: EdgeInsets.all(16),
                  child: Text(
                    'Waiting for the host. Enjoy the worship music.',
                    style: TextStyle(color: Colors.black54),
                  ),
                ),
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
                for (final p in waiting)
                  _participantTile(p, handRaised: true),
                const SizedBox(height: 12),
              ],
              if (others.isNotEmpty) ...[
                Padding(
                  padding: const EdgeInsets.symmetric(
                    vertical: 6,
                    horizontal: 4,
                  ),
                  child: Text(
                    'In the room (${_participants.length + 1})',
                    style: const TextStyle(
                      color: _blue,
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                    ),
                  ),
                ),
                for (final p in others)
                  _participantTile(p, handRaised: false),
              ],
            ],
          ),
        ),
        _buildControls(),
      ],
    );
  }

  Widget _participantTile(
    Map<String, dynamic> p, {
    required bool handRaised,
  }) {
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
          color: handRaised ? _gold : Colors.black.withValues(alpha: 0.05),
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
                  style: const TextStyle(
                    fontSize: 11,
                    color: Colors.black54,
                  ),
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
