
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:livekit_client/livekit_client.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

// ============================================================
// GRACEWAY & HEALING MINISTRIES
// PRIVATE ROOMS — LIVEKIT GROUP VIDEO MEETINGS
//
// Cloudflare Worker:
// https://graceway-live.gracewayandhealingministries.workers.dev
//
// FEATURES
// - Create private meetings
// - Join existing meetings
// - Host PIN authentication
// - Guest waiting room
// - Host admission and decline
// - Guest reconnects with fresh admitted token
// - Microphone and camera controls
// - Speaker control
// - Lock and unlock meetings
// - Remove participants
// - End meetings
// - Automatic status polling
// - Token renewal
// - Detailed network diagnostics
//
// IMPORTANT:
// This file expects the existing Cloudflare Worker routes:
// POST /private_token
// POST /private_status
// POST /private_admit
// POST /private_decline
// POST /private_lock
// POST /private_remove
// POST /private_end
// ============================================================

const String workerUrl =
    'https://graceway-live.gracewayandhealingministries.workers.dev';

const Color _blue = Color(0xFF14307A);
const Color _gold = Color(0xFFC9A24B);
const Color _background = Color(0xFFF7F8FC);

const Duration _requestTimeout = Duration(seconds: 30);
const Duration _statusInterval = Duration(seconds: 3);

class PrivateRoomsPage extends StatefulWidget {
  const PrivateRoomsPage({super.key});

  @override
  State<PrivateRoomsPage> createState() => _PrivateRoomsPageState();
}

class _PrivateRoomsPageState extends State<PrivateRoomsPage> {
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _roomCodeController = TextEditingController();
  final TextEditingController _pinController = TextEditingController();

  final Uuid _uuid = const Uuid();

  Room? _room;
  Timer? _refreshTimer;

  String _identity = '';
  String _participantSecret = '';
  String _displayName = '';
  String _roomName = '';
  String _role = '';
  String _status = '';
  String _message = '';
  String? _error;
  String _accessToken = '';

  // Host PIN is retained only in memory.
  String _hostPin = '';

  bool _busy = false;
  bool _connected = false;
  bool _locked = false;
  bool _micEnabled = false;
  bool _cameraEnabled = false;
  bool _speakerEnabled = true;
  bool _reconnecting = false;
  bool _refreshingStatus = false;
  bool _identityReady = false;

  List<Map<String, dynamic>> _participants = [];

  bool get _isHost => _role == 'host';
  bool get _isAdmitted => _isHost || _status == 'admitted';
  bool get _isWaiting => _status == 'waiting';

  // ==========================================================
  // INITIALISATION
  // ==========================================================

  @override
  void initState() {
    super.initState();
    _loadSavedIdentity();
  }

  Future<void> _loadSavedIdentity() async {
    try {
      final prefs = await SharedPreferences.getInstance();

      var identity =
          prefs.getString('graceway_private_identity') ?? '';

      var secret =
          prefs.getString('graceway_private_secret') ?? '';

      if (identity.isEmpty || secret.isEmpty) {
        identity = 'gw_${_uuid.v4().replaceAll('-', '')}';
        secret = _uuid.v4().replaceAll('-', '');

        await prefs.setString(
          'graceway_private_identity',
          identity,
        );

        await prefs.setString(
          'graceway_private_secret',
          secret,
        );
      }

      if (!mounted) return;

      setState(() {
        _identity = identity;
        _participantSecret = secret;
        _identityReady = true;
      });

      debugPrint('GRACEWAY PRIVATE IDENTITY INITIALISED');
    } catch (e, stack) {
      debugPrint('IDENTITY INITIALISATION ERROR: $e');
      debugPrint('$stack');

      if (!mounted) return;

      setState(() {
        _error =
            'Could not initialise your private meeting identity: $e';
      });
    }
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();

    _nameController.dispose();
    _roomCodeController.dispose();
    _pinController.dispose();

    _hostPin = '';

    final currentRoom = _room;

    if (currentRoom != null) {
      unawaited(currentRoom.disconnect());
    }

    super.dispose();
  }

  // ==========================================================
  // HTTP REQUESTS
  // ==========================================================

  Future<Map<String, dynamic>> _post(
    String endpoint,
    Map<String, dynamic> data, {
    String? token,
  }) async {
    final uri = Uri.parse('$workerUrl/$endpoint');

    final headers = <String, String>{
      'Content-Type': 'application/json',
      'Accept': 'application/json',
    };

    if (token != null && token.isNotEmpty) {
      headers['Authorization'] = 'Bearer $token';
    }

    debugPrint('');
    debugPrint('========== GRACEWAY API REQUEST ==========');
    debugPrint('METHOD: POST');
    debugPrint('URL: $uri');
    debugPrint('ENDPOINT: $endpoint');

    late http.Response response;

    try {
      response = await http
          .post(
            uri,
            headers: headers,
            body: jsonEncode(data),
          )
          .timeout(_requestTimeout);
    } on TimeoutException catch (e, stack) {
      debugPrint('API TIMEOUT: $e');
      debugPrint('$stack');

      throw ApiException(
        status: 0,
        message:
            'The Graceway server did not respond within 30 seconds. '
            'Please try again.',
      );
    } on SocketException catch (e, stack) {
      debugPrint('SOCKET ERROR: $e');
      debugPrint('$stack');

      throw ApiException(
        status: 0,
        message:
            'Network connection failed. Check your internet connection. '
            'Technical details: ${e.message}',
      );
    } on http.ClientException catch (e, stack) {
      debugPrint('HTTP CLIENT ERROR: $e');
      debugPrint('$stack');

      throw ApiException(
        status: 0,
        message: 'HTTP connection failed: ${e.message}',
      );
    } on HandshakeException catch (e, stack) {
      debugPrint('TLS HANDSHAKE ERROR: $e');
      debugPrint('$stack');

      throw ApiException(
        status: 0,
        message:
            'Secure connection to Graceway failed. '
            'Check your device date, time and network.',
      );
    } catch (e, stack) {
      debugPrint('NETWORK ERROR TYPE: ${e.runtimeType}');
      debugPrint('NETWORK ERROR: $e');
      debugPrint('$stack');

      throw ApiException(
        status: 0,
        message: 'Connection error (${e.runtimeType}): $e',
      );
    }

    debugPrint('HTTP STATUS: ${response.statusCode}');
    debugPrint('RESPONSE BODY: ${response.body}');
    debugPrint('=========================================');
    debugPrint('');

    Map<String, dynamic> result;

    try {
      final decoded = jsonDecode(response.body);

      if (decoded is Map) {
        result = Map<String, dynamic>.from(decoded);
      } else {
        throw const FormatException(
          'The server response is not a JSON object.',
        );
      }
    } catch (e) {
      throw ApiException(
        status: response.statusCode,
        message:
            'The server returned an invalid JSON response. '
            'HTTP ${response.statusCode}. Details: $e',
      );
    }

    if (response.statusCode < 200 ||
        response.statusCode >= 300) {
      final serverError =
          result['error']?.toString() ??
          result['message']?.toString() ??
          'Request failed.';

      throw ApiException(
        status: response.statusCode,
        message:
            'Graceway server error '
            '(${response.statusCode}): $serverError',
      );
    }

    if (result['ok'] == false) {
      throw ApiException(
        status: response.statusCode,
        message:
            result['error']?.toString() ??
            'The server rejected the request.',
      );
    }

    return result;
  }

  String _requiredString(
    Map<String, dynamic> result,
    String key,
  ) {
    final value = result[key]?.toString().trim() ?? '';

    if (value.isEmpty || value == 'null') {
      throw ApiException(
        status: 502,
        message:
            'The server did not return "$key". '
            'Check the Cloudflare Worker response.',
      );
    }

    return value;
  }

  // ==========================================================
  // CREATE PRIVATE ROOM
  // ==========================================================

  Future<void> _createRoom() async {
    if (_busy) return;

    if (!_identityReady || _identity.isEmpty) {
      _showError(
        'Please wait while your private meeting identity is initialised.',
      );
      return;
    }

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

    if (name.length > 60) {
      _showError('Your display name must be 60 characters or fewer.');
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
      _message = 'Creating your private meeting...';
    });

    try {
      final roomCode = 'private-${_uuid.v4()}';

      debugPrint('CREATING PRIVATE ROOM: $roomCode');

      final result = await _post(
        'private_token',
        {
          'roomName': roomCode,
          'participantName': _identity,
          'displayName': name,
          'role': 'host',
          'broadcasterPin': pin,
        },
      );

      final serverUrl = _requiredString(result, 'serverUrl');
      final token = _requiredString(result, 'token');

      _hostPin = pin;

      await _connectToRoom(
        serverUrl: serverUrl,
        token: token,
        roomName: roomCode,
        role: 'host',
        status: 'admitted',
        displayName: name,
      );

      _pinController.clear();

      _showMessage('Your private meeting has started.');
    } catch (e, stack) {
      debugPrint('CREATE ROOM ERROR: $e');
      debugPrint('$stack');

      _hostPin = '';

      _showError(_friendlyError(e));
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  // ==========================================================
  // JOIN PRIVATE ROOM
  // ==========================================================

  Future<void> _joinRoom() async {
    if (_busy) return;

    if (!_identityReady ||
        _identity.isEmpty ||
        _participantSecret.isEmpty) {
      _showError(
        'Please wait while your private meeting identity is initialised.',
      );
      return;
    }

    final name = _nameController.text.trim();
    final code = _roomCodeController.text.trim();

    if (name.isEmpty) {
      _showError('Enter your display name.');
      return;
    }

    if (name.length > 60) {
      _showError('Your display name must be 60 characters or fewer.');
      return;
    }

    if (!RegExp(r'^private-[a-zA-Z0-9_-]{1,64}$')
        .hasMatch(code)) {
      _showError('Enter a valid private room code.');
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
      _message = 'Joining private meeting...';
    });

    try {
      final result = await _post(
        'private_token',
        {
          'roomName': code,
          'participantName': _identity,
          'displayName': name,
          'participantSecret': _participantSecret,
          'role': 'guest',
        },
      );

      final serverUrl = _requiredString(result, 'serverUrl');
      final token = _requiredString(result, 'token');

      await _connectToRoom(
        serverUrl: serverUrl,
        token: token,
        roomName: code,
        role: result['role']?.toString() ?? 'guest',
        status: result['status']?.toString() ?? 'waiting',
        displayName: name,
      );
    } catch (e, stack) {
      debugPrint('JOIN ROOM ERROR: $e');
      debugPrint('$stack');

      _showError(_friendlyError(e));
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  // ==========================================================
  // LIVEKIT CONNECTION
  // ==========================================================

  Future<void> _connectToRoom({
    required String serverUrl,
    required String token,
    required String roomName,
    required String role,
    required String status,
    required String displayName,
  }) async {
    if (serverUrl.isEmpty || token.isEmpty) {
      throw Exception(
        'The meeting server address or access token is missing.',
      );
    }

    await _disconnectRoom(updateUI: false);

    final canPublish =
        role == 'host' || status == 'admitted';

    if (canPublish) {
      final permission =
          await Permission.microphone.request();

      if (!permission.isGranted) {
        throw Exception(
          'Microphone permission is required to participate. '
          'Please allow microphone access in Android settings.',
        );
      }
    }

    final newRoom = Room(
      roomOptions: const RoomOptions(
        adaptiveStream: true,
        dynacast: true,
      ),
    );

    try {
      debugPrint('CONNECTING TO LIVEKIT');
      debugPrint('ROOM: $roomName');
      debugPrint('ROLE: $role');
      debugPrint('STATUS: $status');

      await newRoom.connect(serverUrl, token);

      if (canPublish) {
        await newRoom.localParticipant
            ?.setMicrophoneEnabled(true);
      }

      if (!mounted) {
        await newRoom.disconnect();
        return;
      }

      setState(() {
        _room = newRoom;
        _roomName = roomName;
        _role = role;
        _status = status;
        _displayName = displayName;
        _accessToken = token;

        _connected = true;
        _micEnabled = canPublish;
        _cameraEnabled = false;

        _participants = [];

        _message = status == 'waiting'
            ? 'Your request has been sent. Please wait for the host.'
            : 'You are connected to the private meeting.';

        _error = null;
      });

      _startRefreshTimer();

      await _refreshRoomStatus();
    } catch (e) {
      await newRoom.disconnect();
      rethrow;
    }
  }

  Future<void> _disconnectRoom({
    bool updateUI = true,
  }) async {
    _refreshTimer?.cancel();

    final oldRoom = _room;
    _room = null;

    if (oldRoom != null) {
      try {
        await oldRoom.disconnect();
      } catch (e) {
        debugPrint('LIVEKIT DISCONNECT ERROR: $e');
      }
    }

    if (updateUI && mounted) {
      setState(() {
        _connected = false;
        _micEnabled = false;
        _cameraEnabled = false;
        _participants = [];
        _accessToken = '';
      });
    }
  }

  // ==========================================================
  // STATUS POLLING
  // ==========================================================

  void _startRefreshTimer() {
    _refreshTimer?.cancel();

    _refreshTimer = Timer.periodic(
      _statusInterval,
      (_) {
        if (mounted) {
          unawaited(_refreshRoomStatus());
        }
      },
    );
  }

  Future<void> _refreshRoomStatus() async {
    if (!_connected ||
        _room == null ||
        _roomName.isEmpty ||
        _accessToken.isEmpty ||
        _reconnecting ||
        _refreshingStatus) {
      return;
    }

    _refreshingStatus = true;

    try {
      final result = await _post(
        'private_status',
        {'roomName': _roomName},
        token: _accessToken,
      );

      if (!mounted) return;

      final newStatus =
          result['status']?.toString() ?? _status;

      if (newStatus == 'ended' ||
          newStatus == 'declined' ||
          newStatus == 'removed') {
        await _handleRoomClosed(newStatus);
        return;
      }

      final parsed = <Map<String, dynamic>>[];

      final list = result['participants'];

      if (list is List) {
        for (final item in list) {
          if (item is Map) {
            parsed.add(
              Map<String, dynamic>.from(item),
            );
          }
        }
      }

      final wasWaiting = _status == 'waiting';

      final becameAdmitted =
          wasWaiting && newStatus == 'admitted';

      setState(() {
        _status = newStatus;
        _locked = result['locked'] == true;
        _participants = parsed;

        if (newStatus == 'waiting') {
          _message = 'Waiting for the host to admit you.';
        } else if (becameAdmitted) {
          _message =
              'The host admitted you. Reconnecting to the meeting...';
        }
      });

      if (becameAdmitted) {
        // The guest MUST request a fresh token after admission.
        // The original waiting token cannot publish media.
        await _reconnectWithFreshToken(
          showAdmissionMessage: true,
        );
      }
    } on ApiException catch (e) {
      debugPrint('ROOM STATUS API ERROR: ${e.status} ${e.message}');

      if (!mounted) return;

      if (e.status == 401) {
        await _refreshAccessToken();
      } else if (e.status == 410) {
        await _handleRoomClosed('ended');
      } else if (e.status == 403) {
        await _handleRoomClosed('removed');
      } else {
        // Keep the call alive during temporary API failures.
        debugPrint('STATUS POLLING WILL RETRY.');
      }
    } catch (e, stack) {
      debugPrint('ROOM STATUS ERROR: $e');
      debugPrint('$stack');
    } finally {
      _refreshingStatus = false;
    }
  }

  // ==========================================================
  // TOKEN RENEWAL AND GUEST ADMISSION RECONNECTION
  // ==========================================================

  Future<void> _refreshAccessToken() async {
    await _reconnectWithFreshToken();
  }

  Future<void> _reconnectWithFreshToken({
    bool showAdmissionMessage = false,
  }) async {
    if (_reconnecting ||
        _identity.isEmpty ||
        _roomName.isEmpty) {
      return;
    }

    if (!_isHost && _participantSecret.isEmpty) {
      return;
    }

    _reconnecting = true;

    final roomName = _roomName;
    final displayName = _displayName;
    final wasHost = _isHost;

    try {
      if (wasHost && _hostPin.isEmpty) {
        throw Exception(
          'Your host session cannot be renewed because the host PIN '
          'is no longer available. Please leave and create a new meeting.',
        );
      }

      final request = <String, dynamic>{
        'roomName': roomName,
        'participantName': _identity,
        'displayName': displayName,
        'role': wasHost ? 'host' : 'guest',
        if (!wasHost)
          'participantSecret': _participantSecret,
        if (wasHost)
          'broadcasterPin': _hostPin,
      };

      debugPrint('REQUESTING FRESH PRIVATE TOKEN');

      final result = await _post(
        'private_token',
        request,
      );

      final serverUrl =
          _requiredString(result, 'serverUrl');

      final token =
          _requiredString(result, 'token');

      final newStatus =
          result['status']?.toString() ??
          (wasHost ? 'admitted' : _status);

      final canPublish =
          wasHost || newStatus == 'admitted';

      if (canPublish) {
        final permission =
            await Permission.microphone.request();

        if (!permission.isGranted) {
          throw Exception(
            'Microphone permission is required to rejoin.',
          );
        }
      }

      // Disconnect the old waiting/expired token session first.
      await _disconnectRoom(updateUI: false);

      final newRoom = Room(
        roomOptions: const RoomOptions(
          adaptiveStream: true,
          dynacast: true,
        ),
      );

      try {
        debugPrint('RECONNECTING TO LIVEKIT WITH FRESH TOKEN');

        await newRoom.connect(serverUrl, token);

        if (canPublish) {
          await newRoom.localParticipant
              ?.setMicrophoneEnabled(true);
        }

        if (!mounted) {
          await newRoom.disconnect();
          return;
        }

        setState(() {
          _room = newRoom;
          _accessToken = token;
          _status = newStatus;

          _connected = true;
          _micEnabled = canPublish;
          _cameraEnabled = false;

          _message = newStatus == 'waiting'
              ? 'Waiting for the host to admit you.'
              : 'You are connected to the private meeting.';

          _error = null;
        });
      } catch (_) {
        await newRoom.disconnect();
        rethrow;
      }

      _startRefreshTimer();

      if (showAdmissionMessage &&
          newStatus == 'admitted') {
        _showMessage(
          'You have been admitted to the meeting.',
        );
      }
    } on ApiException catch (e) {
      debugPrint('TOKEN RENEWAL API ERROR: ${e.message}');

      if (e.status == 410) {
        await _handleRoomClosed('ended');
      } else if (e.status == 403) {
        await _handleRoomClosed('removed');
      } else {
        _showError(e.message);
      }
    } catch (e, stack) {
      debugPrint('TOKEN RENEWAL ERROR: $e');
      debugPrint('$stack');

      if (mounted) {
        _showError(
          'Could not reconnect: ${_friendlyError(e)}',
        );
      }
    } finally {
      _reconnecting = false;
    }
  }

  // ==========================================================
  // ROOM CLOSED
  // ==========================================================

  Future<void> _handleRoomClosed(String reason) async {
    _refreshTimer?.cancel();

    final message = switch (reason) {
      'declined' => 'The host declined your request.',
      'removed' => 'The host removed you from this meeting.',
      _ => 'This private meeting has ended.',
    };

    await _disconnectRoom();

    _hostPin = '';

    if (!mounted) return;

    setState(() {
      _status = '';
      _role = '';
      _roomName = '';
      _accessToken = '';
      _participants = [];
      _locked = false;
      _message = message;
    });

    _showMessage(message);
  }

  // ==========================================================
  // MICROPHONE
  // ==========================================================

  Future<void> _toggleMicrophone() async {
    final room = _room;

    if (room == null || !_isAdmitted) return;

    try {
      final next = !_micEnabled;

      if (next) {
        final permission =
            await Permission.microphone.request();

        if (!permission.isGranted) {
          _showError(
            'Microphone permission was not granted.',
          );
          return;
        }
      }

      await room.localParticipant
          ?.setMicrophoneEnabled(next);

      if (mounted) {
        setState(() => _micEnabled = next);
      }
    } catch (e) {
      _showError('Could not change microphone: $e');
    }
  }

  // ==========================================================
  // CAMERA
  // ==========================================================

  Future<void> _toggleCamera() async {
    final room = _room;

    if (room == null || !_isAdmitted) return;

    try {
      final next = !_cameraEnabled;

      if (next) {
        final permission =
            await Permission.camera.request();

        if (!permission.isGranted) {
          _showError(
            'Camera permission was not granted.',
          );
          return;
        }
      }

      await room.localParticipant
          ?.setCameraEnabled(next);

      if (mounted) {
        setState(() => _cameraEnabled = next);
      }
    } catch (e) {
      _showError('Could not change camera: $e');
    }
  }

  // ==========================================================
  // SPEAKER
  // ==========================================================

  Future<void> _toggleSpeaker() async {
    try {
      final next = !_speakerEnabled;

      await Hardware.instance.setSpeakerphoneOn(next);

      if (mounted) {
        setState(() => _speakerEnabled = next);
      }
    } catch (e) {
      _showError('Could not change speaker output: $e');
    }
  }

  // ==========================================================
  // HOST ACTIONS
  // ==========================================================

  Future<bool> _hostAction(
    String endpoint,
    Map<String, dynamic> body,
  ) async {
    if (!_isHost || _accessToken.isEmpty) {
      _showError('Host authorization is not available.');
      return false;
    }

    try {
      await _post(
        endpoint,
        body,
        token: _accessToken,
      );

      // Refresh participant list after the host action.
      await _refreshRoomStatus();

      return true;
    } catch (e, stack) {
      debugPrint('HOST ACTION ERROR: $e');
      debugPrint('$stack');

      _showError(_friendlyError(e));
      return false;
    }
  }

  Future<void> _admitParticipant(String identity) async {
    final ok = await _hostAction(
      'private_admit',
      {'identity': identity},
    );

    if (ok) {
      _showMessage(
        'Participant admitted. They can now reconnect.',
      );
    }
  }

  Future<void> _declineParticipant(String identity) async {
    final ok = await _hostAction(
      'private_decline',
      {'identity': identity},
    );

    if (ok) {
      _showMessage('Participant declined.');
    }
  }

  Future<void> _removeParticipant(String identity) async {
    final confirmed = await _confirm(
      'Remove participant?',
      'This person will be removed from the meeting.',
    );

    if (!confirmed) return;

    final ok = await _hostAction(
      'private_remove',
      {'identity': identity},
    );

    if (ok) {
      _showMessage('Participant removed.');
    }
  }

  Future<void> _toggleRoomLock() async {
    final next = !_locked;

    final ok = await _hostAction(
      'private_lock',
      {'locked': next},
    );

    if (ok) {
      _showMessage(
        next ? 'Room locked.' : 'Room unlocked.',
      );
    }
  }

  // ==========================================================
  // END ROOM
  // ==========================================================

  Future<void> _endRoom() async {
    final confirmed = await _confirm(
      'End this meeting?',
      'All participants will be disconnected from this private room.',
    );

    if (!confirmed) return;

    try {
      await _post(
        'private_end',
        {},
        token: _accessToken,
      );

      await _disconnectRoom();

      _hostPin = '';

      if (!mounted) return;

      setState(() {
        _role = '';
        _status = '';
        _roomName = '';
        _accessToken = '';
        _participants = [];
        _locked = false;
        _message = 'Your meeting has ended.';
      });

      _showMessage('Meeting ended.');
    } catch (e, stack) {
      debugPrint('END ROOM ERROR: $e');
      debugPrint('$stack');

      _showError(_friendlyError(e));
    }
  }

  // ==========================================================
  // LEAVE ROOM
  // ==========================================================

  Future<void> _leaveRoom() async {
    final confirmed = await _confirm(
      'Leave meeting?',
      _isHost
          ? 'Leaving will disconnect you. The meeting may remain active until it expires.'
          : 'You will leave this private meeting.',
    );

    if (!confirmed) return;

    await _disconnectRoom();

    _hostPin = '';

    if (!mounted) return;

    setState(() {
      _role = '';
      _status = '';
      _roomName = '';
      _accessToken = '';
      _participants = [];
      _locked = false;
      _message = 'You have left the meeting.';
    });
  }

  // ==========================================================
  // HELPERS
  // ==========================================================

  Future<void> _copyRoomCode() async {
    await Clipboard.setData(
      ClipboardData(text: _roomName),
    );

    _showMessage('Room code copied.');
  }

  String _cleanError(Object error) {
    if (error is ApiException) {
      return error.message;
    }

    return error.toString().replaceFirst(
      'Exception: ',
      '',
    );
  }

  String _friendlyError(Object error) {
    final raw = _cleanError(error);

    if (raw.contains('Failed host lookup') ||
        raw.contains('SocketException') ||
        raw.contains('No address associated') ||
        raw.contains('Network is unreachable')) {
      return 'Network connection failed. Check your internet connection. '
          'Technical details: $raw';
    }

    if (raw.contains('TimeoutException')) {
      return 'The Graceway server timed out. Please try again.';
    }

    if (raw.contains('CERTIFICATE_VERIFY_FAILED') ||
        raw.contains('HandshakeException')) {
      return 'Secure connection failed. Check your device date, time and SSL connection.';
    }

    if (raw.contains('Connection refused')) {
      return 'The server refused the connection. Check the Worker service.';
    }

    return raw;
  }

  void _showError(String message) {
    if (!mounted) return;

    setState(() {
      _error = message;
      _message = '';
    });

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Colors.red.shade700,
        duration: const Duration(seconds: 7),
      ),
    );
  }

  void _showMessage(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        duration: const Duration(seconds: 3),
      ),
    );
  }

  Future<bool> _confirm(
    String title,
    String message,
  ) async {
    return await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: Text(title),
            content: Text(message),
            actions: [
              TextButton(
                onPressed: () {
                  Navigator.pop(dialogContext, false);
                },
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () {
                  Navigator.pop(dialogContext, true);
                },
                child: const Text('Continue'),
              ),
            ],
          ),
        ) ??
        false;
  }

  // ==========================================================
  // VIDEO TRACK LOOKUP
  // ==========================================================

  VideoTrack? _videoTrackFor(Participant participant) {
    try {
      for (final publication
          in participant.videoTrackPublications) {
        final track = publication.track;

        if (track is VideoTrack) {
          return track;
        }
      }
    } catch (e) {
      debugPrint('VIDEO TRACK LOOKUP ERROR: $e');
    }

    return null;
  }

  // ==========================================================
  // MAIN BUILD
  // ==========================================================

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_connected,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        await _leaveRoom();
      },
      child: Scaffold(
        backgroundColor: _background,
        appBar: AppBar(
          backgroundColor: _blue,
          foregroundColor: Colors.white,
          title: const Text(
            'Graceway Private Rooms',
            style: TextStyle(
              fontWeight: FontWeight.bold,
            ),
          ),
          actions: [
            if (_connected)
              IconButton(
                tooltip: 'Leave meeting',
                onPressed: _leaveRoom,
                icon: const Icon(Icons.logout),
              ),
          ],
        ),
        body: SafeArea(
          child: !_connected
              ? _buildEntryScreen()
              : _buildMeetingScreen(),
        ),
      ),
    );
  }

  // ==========================================================
  // ENTRY SCREEN
  // ==========================================================

  Widget _buildEntryScreen() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 12),

          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [
                  _blue,
                  Color(0xFF263F8C),
                ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(22),
            ),
            child: const Column(
              children: [
                Icon(
                  Icons.video_call_rounded,
                  size: 62,
                  color: _gold,
                ),
                SizedBox(height: 14),
                Text(
                  'Connect. Share. Grow Together.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 21,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                SizedBox(height: 8),
                Text(
                  'Private video meetings for Bible study, fellowship, '
                  'prayer and meaningful conversations.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.white70,
                    height: 1.5,
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 24),

          _sectionTitle('Your display name'),

          const SizedBox(height: 8),

          TextField(
            controller: _nameController,
            textCapitalization: TextCapitalization.words,
            enabled: !_busy,
            decoration: _inputDecoration(
              'Enter your name',
              Icons.person_outline,
            ),
          ),

          const SizedBox(height: 24),

          _sectionTitle('Start a private meeting'),

          const SizedBox(height: 8),

          TextField(
            controller: _pinController,
            obscureText: true,
            enabled: !_busy,
            decoration: _inputDecoration(
              'Host PIN',
              Icons.lock_outline,
            ),
          ),

          const SizedBox(height: 12),

          SizedBox(
            height: 52,
            child: FilledButton.icon(
              onPressed:
                  (_busy || !_identityReady) ? null : _createRoom,
              icon: _busy
                  ? const SizedBox(
                      width: 19,
                      height: 19,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.video_call),
              label: Text(
                _busy
                    ? 'Please wait...'
                    : 'Create Private Room',
              ),
              style: FilledButton.styleFrom(
                backgroundColor: _blue,
                foregroundColor: Colors.white,
              ),
            ),
          ),

          const SizedBox(height: 28),

          const Divider(),

          const SizedBox(height: 16),

          _sectionTitle('Join an existing meeting'),

          const SizedBox(height: 8),

          TextField(
            controller: _roomCodeController,
            enabled: !_busy,
            decoration: _inputDecoration(
              'Enter private room code',
              Icons.meeting_room_outlined,
            ),
          ),

          const SizedBox(height: 12),

          SizedBox(
            height: 52,
            child: OutlinedButton.icon(
              onPressed:
                  (_busy || !_identityReady) ? null : _joinRoom,
              icon: const Icon(Icons.login),
              label: const Text('Join Private Room'),
              style: OutlinedButton.styleFrom(
                foregroundColor: _blue,
                side: const BorderSide(color: _blue),
              ),
            ),
          ),

          if (!_identityReady && _error == null) ...[
            const SizedBox(height: 16),
            const Center(
              child: CircularProgressIndicator(
                color: _gold,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Preparing your secure meeting identity...',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.black54),
            ),
          ],

          if (_error != null) ...[
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.red.shade50,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                _error!,
                style: TextStyle(
                  color: Colors.red.shade800,
                ),
              ),
            ),
          ],

          if (_message.isNotEmpty) ...[
            const SizedBox(height: 16),
            Text(
              _message,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.black54,
              ),
            ),
          ],

          const SizedBox(height: 30),
        ],
      ),
    );
  }

  // ==========================================================
  // MEETING SCREEN
  // ==========================================================

  Widget _buildMeetingScreen() {
    if (_isWaiting) {
      return _buildWaitingScreen();
    }

    return Column(
      children: [
        _buildMeetingHeader(),
        Expanded(
          child: _buildVideoGrid(),
        ),
        if (_isHost) _buildHostPanel(),
        _buildMeetingControls(),
      ],
    );
  }

  // ==========================================================
  // MEETING HEADER
  // ==========================================================

  Widget _buildMeetingHeader() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      color: Colors.white,
      child: Column(
        children: [
          Row(
            children: [
              const Icon(
                Icons.circle,
                color: Colors.green,
                size: 11,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _isHost
                      ? 'You are hosting'
                      : 'Meeting in progress',
                  style: const TextStyle(
                    color: _blue,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              if (_isHost)
                IconButton(
                  tooltip:
                      _locked ? 'Unlock room' : 'Lock room',
                  onPressed: _toggleRoomLock,
                  icon: Icon(
                    _locked
                        ? Icons.lock
                        : Icons.lock_open,
                    color: _blue,
                  ),
                ),
            ],
          ),
          Row(
            children: [
              const Icon(
                Icons.meeting_room_outlined,
                color: _gold,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _roomName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12),
                ),
              ),
              IconButton(
                onPressed: _copyRoomCode,
                icon: const Icon(
                  Icons.copy,
                  color: _blue,
                ),
                tooltip: 'Copy room code',
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ==========================================================
  // VIDEO GRID
  // ==========================================================

  Widget _buildVideoGrid() {
    final room = _room;

    if (room == null) {
      return const Center(
        child: Text('Connecting to meeting...'),
      );
    }

    final tiles = <Widget>[];

    final local = room.localParticipant;

    if (local != null) {
      tiles.add(
        _buildVideoTile(
          participant: local,
          label: 'You ($_displayName)',
          isLocal: true,
        ),
      );
    }

    for (final participant
        in room.remoteParticipants.values) {
      tiles.add(
        _buildVideoTile(
          participant: participant,
          label: _displayNameFor(participant),
          isLocal: false,
        ),
      );
    }

    if (tiles.length == 1) {
      return Column(
        children: [
          const SizedBox(height: 18),
          const Text(
            'You are in the meeting',
            style: TextStyle(
              color: _blue,
              fontWeight: FontWeight.bold,
            ),
          ),
          Expanded(
            child: Center(
              child: tiles.first,
            ),
          ),
        ],
      );
    }

    return GridView.builder(
      padding: const EdgeInsets.all(10),
      gridDelegate:
          const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        crossAxisSpacing: 9,
        mainAxisSpacing: 9,
        childAspectRatio: 0.82,
      ),
      itemCount: tiles.length,
      itemBuilder: (context, index) => tiles[index],
    );
  }

  String _displayNameFor(Participant participant) {
    for (final p in _participants) {
      if (p['identity']?.toString() ==
          participant.identity) {
        final name = p['displayName']?.toString();

        if (name != null && name.isNotEmpty) {
          return name;
        }
      }
    }

    return participant.name.isNotEmpty
        ? participant.name
        : participant.identity;
  }

  // ==========================================================
  // VIDEO TILE
  // ==========================================================

  Widget _buildVideoTile({
    required Participant participant,
    required String label,
    required bool isLocal,
  }) {
    final videoTrack = _videoTrackFor(participant);

    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: const Color(0xFF18233F),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isLocal ? _gold : Colors.white24,
          width: isLocal ? 2 : 1,
        ),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (videoTrack != null)
            VideoTrackRenderer(
              videoTrack,
              fit: VideoViewFit.cover,
            )
          else
            Container(
              color: const Color(0xFF18233F),
              child: const Center(
                child: CircleAvatar(
                  radius: 32,
                  backgroundColor: _blue,
                  child: Icon(
                    Icons.person,
                    size: 38,
                    color: Colors.white,
                  ),
                ),
              ),
            ),

          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: Container(
              padding: const EdgeInsets.symmetric(
                horizontal: 9,
                vertical: 8,
              ),
              color: Colors.black.withValues(alpha: 0.65),
              child: Row(
                children: [
                  const Icon(
                    Icons.person,
                    size: 14,
                    color: Colors.white70,
                  ),
                  const SizedBox(width: 5),
                  Expanded(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  if (isLocal && _micEnabled)
                    const Icon(
                      Icons.mic,
                      size: 15,
                      color: Colors.greenAccent,
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ==========================================================
  // WAITING ROOM
  // ==========================================================

  Widget _buildWaitingScreen() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(
              Icons.hourglass_top_rounded,
              size: 76,
              color: _gold,
            ),
            const SizedBox(height: 20),
            const Text(
              'Waiting for approval',
              style: TextStyle(
                fontSize: 23,
                fontWeight: FontWeight.bold,
                color: _blue,
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              'You have entered the waiting room. The host will '
              'admit you before you can participate in the meeting.',
              textAlign: TextAlign.center,
              style: TextStyle(height: 1.5),
            ),
            const SizedBox(height: 22),
            const CircularProgressIndicator(
              color: _gold,
            ),
            const SizedBox(height: 26),
            OutlinedButton.icon(
              onPressed: _leaveRoom,
              icon: const Icon(Icons.logout),
              label: const Text('Leave waiting room'),
            ),
          ],
        ),
      ),
    );
  }

  // ==========================================================
  // HOST PARTICIPANT PANEL
  // ==========================================================

  Widget _buildHostPanel() {
    final waiting = _participants
        .where((p) => p['status'] == 'waiting')
        .toList();

    final admitted = _participants
        .where((p) => p['status'] == 'admitted')
        .toList();

    return Container(
      constraints: const BoxConstraints(
        maxHeight: 220,
      ),
      width: double.infinity,
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(
        12,
        10,
        12,
        8,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Meeting participants',
                  style: TextStyle(
                    color: _blue,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              Text(
                '${admitted.length} admitted',
                style: const TextStyle(fontSize: 12),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Expanded(
            child: ListView(
              children: [
                if (waiting.isEmpty && admitted.isEmpty)
                  const Text(
                    'No guests have joined yet.',
                    style: TextStyle(
                      color: Colors.black54,
                      fontSize: 12,
                    ),
                  ),

                for (final person in waiting)
                  _hostParticipantTile(
                    person,
                    waiting: true,
                  ),

                for (final person in admitted)
                  _hostParticipantTile(
                    person,
                    waiting: false,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _hostParticipantTile(
    Map<String, dynamic> person, {
    required bool waiting,
  }) {
    final identity =
        person['identity']?.toString() ?? '';

    final name =
        person['displayName']?.toString() ?? identity;

    return ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      leading: CircleAvatar(
        radius: 17,
        backgroundColor:
            waiting ? Colors.white : Colors.green.shade50,
        child: Icon(
          waiting
              ? Icons.person
              : Icons.check_circle,
          size: 18,
          color: waiting ? _blue : Colors.green,
        ),
      ),
      title: Text(
        name,
        style: const TextStyle(fontSize: 13),
      ),
      subtitle: Text(
        waiting
            ? 'Waiting for admission'
            : 'Admitted',
        style: const TextStyle(fontSize: 11),
      ),
      trailing: waiting
          ? Wrap(
              spacing: 2,
              children: [
                IconButton(
                  tooltip: 'Admit',
                  onPressed: identity.isEmpty
                      ? null
                      : () => _admitParticipant(identity),
                  icon: const Icon(
                    Icons.check_circle,
                    color: Colors.green,
                  ),
                ),
                IconButton(
                  tooltip: 'Decline',
                  onPressed: identity.isEmpty
                      ? null
                      : () => _declineParticipant(identity),
                  icon: const Icon(
                    Icons.cancel,
                    color: Colors.red,
                  ),
                ),
              ],
            )
          : IconButton(
              tooltip: 'Remove',
              onPressed: identity.isEmpty
                  ? null
                  : () => _removeParticipant(identity),
              icon: const Icon(
                Icons.person_remove,
                color: Colors.red,
              ),
            ),
    );
  }

  // ==========================================================
  // MEETING CONTROLS
  // ==========================================================

  Widget _buildMeetingControls() {
    final canUseMedia = _isAdmitted;

    return Container(
      padding: const EdgeInsets.fromLTRB(
        12,
        12,
        12,
        18,
      ),
      color: _blue,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          _controlButton(
            icon: _micEnabled
                ? Icons.mic
                : Icons.mic_off,
            label: _micEnabled ? 'Mute' : 'Unmute',
            enabled: canUseMedia,
            active: _micEnabled,
            onTap: _toggleMicrophone,
          ),
          _controlButton(
            icon: _cameraEnabled
                ? Icons.videocam
                : Icons.videocam_off,
            label: _cameraEnabled
                ? 'Camera off'
                : 'Camera on',
            enabled: canUseMedia,
            active: _cameraEnabled,
            onTap: _toggleCamera,
          ),
          _controlButton(
            icon: _speakerEnabled
                ? Icons.volume_up
                : Icons.volume_off,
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
            onTap: _isHost ? _endRoom : _leaveRoom,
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
                color: active && !danger
                    ? _blue
                    : Colors.white,
              ),
            ),
            const SizedBox(height: 5),
            Text(
              label,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 10,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ==========================================================
  // UI HELPERS
  // ==========================================================

  Widget _sectionTitle(String value) {
    return Text(
      value,
      style: const TextStyle(
        color: _blue,
        fontSize: 16,
        fontWeight: FontWeight.bold,
      ),
    );
  }

  InputDecoration _inputDecoration(
    String hint,
    IconData icon,
  ) {
    return InputDecoration(
      hintText: hint,
      prefixIcon: Icon(
        icon,
        color: _blue,
      ),
      filled: true,
      fillColor: Colors.white,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(13),
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(13),
        borderSide: const BorderSide(
          color: Color(0xFFE0E4ED),
        ),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(13),
        borderSide: const BorderSide(
          color: _gold,
          width: 1.5,
        ),
      ),
    );
  }
}

// ============================================================
// API EXCEPTION
// ============================================================

class ApiException implements Exception {
  final int status;
  final String message;

  ApiException({
    required this.status,
    required this.message,
  });

  @override
  String toString() {
    return 'ApiException($status): $message';
  }
}
