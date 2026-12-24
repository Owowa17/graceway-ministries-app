import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:livekit_client/livekit_client.dart' as lk;
import 'package:permission_handler/permission_handler.dart';
import 'package:url_launcher/url_launcher.dart';

import 'helpers.dart';

// ============================================================
// GRACEWAY LIVE API CONFIGURATION
// ============================================================

class GracewayLiveConfig {
  // IMPORTANT:
  // The rest of the app (radio_rooms.dart / media_library.dart) uses
  // `graceway-live.gracewayandhealingministries.workers.dev`.
  //
  // If your deployed Worker is actually at `graceway-live-api`, change
  // this constant to that URL instead.
  static const String workerUrl =
      'https://graceway-live-api.gracewayandhealingministries.workers.dev';

  static const String roomName = 'graceway-live';
}

// ============================================================
// GRACEWAY SOCIAL LINKS
// ============================================================

class GracewaySocialLinks {
  static const String facebook =
      'https://www.facebook.com/share/19MvaaSmAU/';

  static const String instagram =
      'https://www.instagram.com/gracewayapp';

  static const String tiktok =
      'https://www.tiktok.com/@gracewayhealingministry';

  static const String youtube =
      'https://www.youtube.com/@gracewayhealingministrirs';

  static const String install =
      'https://owowa17.github.io/graceway-ministries-app/';
}

// ============================================================
// GRACEWAY LIVE STUDIO LANDING PAGE
// ============================================================

class GracewayLiveStudioPage extends StatelessWidget {
  const GracewayLiveStudioPage({super.key});

  void _open(BuildContext context, bool broadcaster) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => GracewayLivePage(
          broadcaster: broadcaster,
        ),
      ),
    );
  }

  void _snack(BuildContext context, String message) {
    if (!context.mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  Future<void> _openLink(BuildContext context, String url) async {
    if (url.trim().isEmpty) {
      _snack(context, 'Link coming soon.');
      return;
    }

    try {
      final ok = await launchUrl(
        Uri.parse(url),
        mode: LaunchMode.externalApplication,
      );

      if (!context.mounted) return;

      if (!ok) {
        _snack(context, 'Could not open the link.');
      }
    } catch (_) {
      if (!context.mounted) return;
      _snack(context, 'Could not open the link.');
    }
  }

  Future<void> _copyLink(BuildContext context, String url) async {
    try {
      await Clipboard.setData(
        ClipboardData(text: url),
      );

      if (!context.mounted) return;

      _snack(context, 'Link copied');
    } catch (_) {
      if (!context.mounted) return;
      _snack(context, 'Unable to copy link.');
    }
  }

  Widget _platformTile(
    BuildContext context,
    String name,
    IconData icon,
    String url,
  ) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(
          color: kGold.withValues(alpha: 0.35),
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(15),
        onTap: () => _openLink(context, url),
        child: Padding(
          padding: const EdgeInsets.all(15),
          child: Row(
            children: [
              Icon(icon, color: kBlue, size: 28),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  name,
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    color: kBlue,
                  ),
                ),
              ),
              const Icon(
                Icons.open_in_new,
                color: kGold,
                size: 20,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _installTile(BuildContext context) {
    const url = GracewaySocialLinks.install;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(
          color: kGold.withValues(alpha: 0.35),
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(15),
        onTap: () => _openLink(context, url),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(15, 8, 8, 8),
          child: Row(
            children: [
              const Icon(
                Icons.download_rounded,
                color: kBlue,
                size: 28,
              ),
              const SizedBox(width: 14),
              const Expanded(
                child: Text(
                  'Install Graceway App',
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: kBlue,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Copy link',
                onPressed: () => _copyLink(context, url),
                icon: const Icon(
                  Icons.copy,
                  color: kGold,
                  size: 20,
                ),
              ),
              const Icon(
                Icons.open_in_new,
                color: kGold,
                size: 20,
              ),
              const SizedBox(width: 8),
            ],
          ),
        ),
      ),
    );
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
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Container(
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [
                  kBlue,
                  Color(0xFF244E9D),
                ],
              ),
              borderRadius: BorderRadius.circular(22),
            ),
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.video_camera_front,
                  color: kGold,
                  size: 42,
                ),
                SizedBox(height: 14),
                Text(
                  'Broadcast your ministry',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 23,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                SizedBox(height: 8),
                Text(
                  'One ministry. Multiple platforms. A wider community.',
                  style: TextStyle(
                    color: Colors.white70,
                    height: 1.5,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: Colors.red.shade700,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
              onPressed: () => _open(context, true),
              icon: const Icon(Icons.sensors),
              label: const Text('Go Live (PIN required)'),
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: kBlue,
                side: const BorderSide(color: kBlue),
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
              onPressed: () => _open(context, false),
              icon: const Icon(Icons.play_circle_outline),
              label: const Text('Watch Live'),
            ),
          ),
          const SizedBox(height: 24),
          const Text(
            'Follow Graceway',
            style: TextStyle(
              color: kBlue,
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 12),
          _platformTile(
            context,
            'Facebook',
            Icons.public,
            GracewaySocialLinks.facebook,
          ),
          _platformTile(
            context,
            'Instagram',
            Icons.camera_alt,
            GracewaySocialLinks.instagram,
          ),
          _platformTile(
            context,
            'TikTok',
            Icons.music_note,
            GracewaySocialLinks.tiktok,
          ),
          _platformTile(
            context,
            'YouTube',
            Icons.smart_display,
            GracewaySocialLinks.youtube,
          ),
          const SizedBox(height: 10),
          _installTile(context),
        ],
      ),
    );
  }
}

// ============================================================
// BROADCASTER PIN DIALOG
// ============================================================

class _PinDialog extends StatefulWidget {
  const _PinDialog();

  @override
  State<_PinDialog> createState() => _PinDialogState();
}

class _PinDialogState extends State<_PinDialog> {
  final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Broadcaster PIN'),
      content: TextField(
        controller: _controller,
        obscureText: true,
        autofocus: true,
        decoration: const InputDecoration(
          hintText: 'Enter your PIN',
        ),
        onSubmitted: (value) {
          Navigator.pop(context, value.trim());
        },
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            Navigator.pop(context, _controller.text.trim());
          },
          child: const Text('Go Live'),
        ),
      ],
    );
  }
}

// ============================================================
// CHAT MESSAGE MODEL
// ============================================================

class _ChatMessage {
  final String id;
  final String sender;
  final String message;
  final bool isSystem;

  const _ChatMessage({
    required this.id,
    required this.sender,
    required this.message,
    this.isSystem = false,
  });
}

// ============================================================
// GRACEWAY LIVE PAGE
// VIDEO + AUDIO + CHAT + HOST/VIEWER PRESENCE + TYPING
// ============================================================

class GracewayLivePage extends StatefulWidget {
  final bool broadcaster;

  const GracewayLivePage({
    super.key,
    required this.broadcaster,
  });

  @override
  State<GracewayLivePage> createState() => _GracewayLivePageState();
}

class _GracewayLivePageState extends State<GracewayLivePage>
    with WidgetsBindingObserver {
  static const String _hostDisplayName = 'Pastor Michael';

  lk.Room? _room;
  lk.EventsListener<lk.RoomEvent>? _roomListener;

  bool _connecting = true;
  bool _connected = false;
  bool _micOn = false;
  bool _camOn = false;
  bool _permissionBlocked = false;

  String _status = 'Preparing...';
  String _pin = '';
  String _myName = '';
  String _myIdentity = '';

  final TextEditingController _chatController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  final List<_ChatMessage> _chatMessages = [];
  final Set<String> _seenMessageIds = {};

  // Typing state: display name -> expiry timer
  final Map<String, Timer> _typingExpiry = {};
  Timer? _myTypingTimer;
  bool _myTypingSent = false;

  @override
  void initState() {
    super.initState();

    WidgetsBinding.instance.addObserver(this);

    _myName = widget.broadcaster
        ? _hostDisplayName
        : 'Guest ${1000 + Random().nextInt(9000)}';

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _start();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);

    _pin = '';

    _myTypingTimer?.cancel();
    for (final t in _typingExpiry.values) {
      t.cancel();
    }
    _typingExpiry.clear();

    _chatController.dispose();
    _scrollController.dispose();

    _roomListener?.dispose();
    _roomListener = null;

    final room = _room;
    _room = null;

    if (room != null) {
      room.removeListener(_onRoomChanged);
      unawaited(
        room.disconnect().then((_) => room.dispose()),
      );
    }

    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed &&
        _permissionBlocked &&
        !_connected &&
        !_connecting) {
      _retry();
    }
  }

  // ----------------------------------------------------------
  // HELPERS
  // ----------------------------------------------------------

  String _normalizeWsUrl(String raw) {
    var url = raw.trim();
    if (url.startsWith('https://')) {
      url = 'wss://${url.substring('https://'.length)}';
    } else if (url.startsWith('http://')) {
      url = 'ws://${url.substring('http://'.length)}';
    }
    return url;
  }

  bool _isHostParticipant(lk.Participant p) {
    final name = (p.name.isNotEmpty ? p.name : p.identity).toLowerCase();
    final id = p.identity.toLowerCase();
    return name == _hostDisplayName.toLowerCase() ||
        name.startsWith('pastor') ||
        id == _hostDisplayName.toLowerCase() ||
        id.startsWith('host');
  }

  String _displayNameOf(lk.Participant p) {
    if (p.name.isNotEmpty) return p.name;
    if (p.identity.isNotEmpty) return p.identity;
    return 'Participant';
  }

  // ----------------------------------------------------------
  // PERMISSIONS
  // ----------------------------------------------------------

  Future<bool> _requestPermissions() async {
    final List<Permission> toRequest = [];

    if (!(await Permission.camera.isGranted)) {
      toRequest.add(Permission.camera);
    }

    if (!(await Permission.microphone.isGranted)) {
      toRequest.add(Permission.microphone);
    }

    if (toRequest.isNotEmpty) {
      await toRequest.request();
    }

    final camOk = await Permission.camera.isGranted;
    final micOk = await Permission.microphone.isGranted;

    if (camOk && micOk) {
      return true;
    }

    if (!mounted) return false;

    setState(() {
      _connecting = false;
      _permissionBlocked = true;
      _status =
          'Camera and microphone permissions are required to broadcast.\n'
          'Tap Open Settings, then allow Camera and Microphone for Graceway.';
    });

    return false;
  }

  // ----------------------------------------------------------
  // TOKEN REQUEST
  // ----------------------------------------------------------

  Future<Map<String, dynamic>> _fetchToken() async {
    final pin = widget.broadcaster ? _pin.trim() : '';

    final response = await http
        .post(
          Uri.parse('${GracewayLiveConfig.workerUrl}/token'),
          headers: const {
            'Content-Type': 'application/json',
            'Accept': 'application/json',
          },
          body: jsonEncode({
            'roomName': GracewayLiveConfig.roomName,
            'participantName': _myName,
            'role': widget.broadcaster ? 'broadcaster' : 'viewer',
            if (widget.broadcaster) 'broadcasterPin': pin,
          }),
        )
        .timeout(const Duration(seconds: 15));

    Map<String, dynamic>? data;

    try {
      final decoded = jsonDecode(response.body);
      if (decoded is Map<String, dynamic>) {
        data = decoded;
      }
    } catch (_) {
      data = null;
    }

    if (response.statusCode != 200 || data == null) {
      final error = data?['error']?.toString() ?? response.body;
      throw Exception('Token request failed: $error');
    }

    if (data['serverUrl'] == null || data['token'] == null) {
      throw Exception('The server returned an incomplete LiveKit token.');
    }

    return data;
  }

  // ----------------------------------------------------------
  // ROOM LISTENER
  // ----------------------------------------------------------

  void _setupRoomListener(lk.Room room) {
    _roomListener = room.createListener();

    _roomListener!.on<lk.DataReceivedEvent>((event) {
      _handleDataEvent(event);
    });

    _roomListener!.on<lk.ParticipantConnectedEvent>((event) {
      final name = _displayNameOf(event.participant);
      if (name != _myName) {
        _addSystemMessage('$name joined');
      }
      if (mounted) setState(() {});
    });

    _roomListener!.on<lk.ParticipantDisconnectedEvent>((event) {
      final name = _displayNameOf(event.participant);
      _removeTypingUser(name);
      if (name != _myName) {
        _addSystemMessage('$name left');
      }
      if (mounted) setState(() {});
    });

    _roomListener!.on<lk.RoomDisconnectedEvent>((event) {
      if (!mounted) return;
      if (_room == null) return; // intentional leave
      setState(() {
        _connected = false;
        _connecting = false;
        _status = 'Disconnected from the live room.';
      });
    });

    _roomListener!.on<lk.TrackSubscribedEvent>((_) {
      if (mounted) setState(() {});
    });

    _roomListener!.on<lk.TrackUnsubscribedEvent>((_) {
      if (mounted) setState(() {});
    });

    _roomListener!.on<lk.TrackMutedEvent>((_) {
      if (mounted) setState(() {});
    });

    _roomListener!.on<lk.TrackUnmutedEvent>((_) {
      if (mounted) setState(() {});
    });
  }

  void _handleDataEvent(lk.DataReceivedEvent event) {
    try {
      final decoded = jsonDecode(utf8.decode(event.data));
      if (decoded is! Map) return;

      final type = decoded['type']?.toString() ?? '';
      final fallbackSender = event.sender != null
          ? _displayNameOf(event.sender!)
          : 'Participant';

      final sender = (decoded['sender'] ?? fallbackSender).toString();

      if (type == 'chat') {
        final message = (decoded['message'] ?? '').toString().trim();
        if (message.isEmpty) return;

        final id = (decoded['id'] ??
                '${sender}_${DateTime.now().microsecondsSinceEpoch}')
            .toString();

        if (_seenMessageIds.contains(id)) return;
        _seenMessageIds.add(id);

        _removeTypingUser(sender);

        if (!mounted) return;
        setState(() {
          _chatMessages.add(
            _ChatMessage(
              id: id,
              sender: sender,
              message: message,
            ),
          );
        });
        _scrollToBottom();
        return;
      }

      if (type == 'typing') {
        final isTyping = decoded['isTyping'] == true;
        if (sender == _myName) return;

        if (isTyping) {
          _markTyping(sender);
        } else {
          _removeTypingUser(sender);
        }
        return;
      }

      if (type == 'live_ended') {
        _addSystemMessage('${sender} ended the live stream.');
        return;
      }
    } catch (e) {
      debugPrint('Data parsing error: $e');
    }
  }

  // ----------------------------------------------------------
  // TYPING STATE
  // ----------------------------------------------------------

  void _markTyping(String name) {
    _typingExpiry[name]?.cancel();
    _typingExpiry[name] = Timer(const Duration(seconds: 4), () {
      if (!mounted) return;
      setState(() {
        _typingExpiry.remove(name);
      });
    });

    if (mounted) setState(() {});
  }

  void _removeTypingUser(String name) {
    final timer = _typingExpiry.remove(name);
    timer?.cancel();
    if (mounted) setState(() {});
  }

  List<String> get _typingNames => _typingExpiry.keys.toList();

  String? _typingLabel() {
    final names = _typingNames;
    if (names.isEmpty) return null;
    if (names.length == 1) {
      return '${names.first} is typing…';
    }
    if (names.length == 2) {
      return '${names[0]} and ${names[1]} are typing…';
    }
    return '${names.length} people are typing…';
  }

  void _onChatChanged(String value) {
    if (!_connected) return;

    final trimmed = value.trim();

    if (trimmed.isEmpty) {
      if (_myTypingSent) {
        _publishTyping(false);
      }
      _myTypingTimer?.cancel();
      return;
    }

    if (!_myTypingSent) {
      _publishTyping(true);
    }

    _myTypingTimer?.cancel();
    _myTypingTimer = Timer(const Duration(seconds: 2), () {
      if (_myTypingSent) {
        _publishTyping(false);
      }
    });
  }

  Future<void> _publishTyping(bool isTyping) async {
    _myTypingSent = isTyping;

    await _publishJson({
      'type': 'typing',
      'sender': _myName,
      'isTyping': isTyping,
    });
  }

  Future<void> _publishJson(Map<String, dynamic> payload) async {
    try {
      final bytes = Uint8List.fromList(
        utf8.encode(jsonEncode(payload)),
      );
      await _room?.localParticipant?.publishData(
        bytes,
        reliable: true,
      );
    } catch (e) {
      debugPrint('publishData failed: $e');
    }
  }

  // ----------------------------------------------------------
  // START LIVEKIT CONNECTION
  // ----------------------------------------------------------

  Future<void> _start() async {
    try {
      if (widget.broadcaster) {
        final granted = await _requestPermissions();
        if (!granted || !mounted) return;

        if (_pin.isEmpty) {
          final pin = await showDialog<String>(
            context: context,
            barrierDismissible: false,
            builder: (_) => const _PinDialog(),
          );

          if (!mounted) return;

          if (pin == null || pin.isEmpty) {
            setState(() {
              _connecting = false;
              _status = 'Go Live cancelled.';
            });
            return;
          }

          _pin = pin;
        }
      }

      if (mounted) {
        setState(() {
          _status = 'Connecting...';
          _connecting = true;
          _permissionBlocked = false;
        });
      }

      final data = await _fetchToken();

      _pin = '';

      final serverUrl = _normalizeWsUrl(
        data['serverUrl'].toString(),
      );
      final token = data['token'].toString();

      if (!serverUrl.startsWith('wss://') &&
          !serverUrl.startsWith('ws://')) {
        throw Exception('Invalid LIVEKIT_URL from server: $serverUrl');
      }

      final room = lk.Room(
        roomOptions: const lk.RoomOptions(
          adaptiveStream: false,
          dynacast: true,
        ),
      );

      room.addListener(_onRoomChanged);

      await room.connect(serverUrl, token).timeout(
            const Duration(seconds: 20),
          );

      _setupRoomListener(room);

      _myIdentity = room.localParticipant?.identity ?? _myName;

      if (widget.broadcaster) {
        // Camera and mic are optional after permission was granted;
        // catch individually so audio can still work if camera fails.
        try {
          await room.localParticipant?.setCameraEnabled(true);
        } catch (e) {
          debugPrint('Camera enable failed: $e');
        }

        try {
          await room.localParticipant?.setMicrophoneEnabled(true);
        } catch (e) {
          debugPrint('Microphone enable failed: $e');
        }
      }

      if (!mounted) {
        room.removeListener(_onRoomChanged);
        await room.disconnect();
        await room.dispose();
        return;
      }

      setState(() {
        _room = room;
        _connecting = false;
        _connected = true;
        _permissionBlocked = false;

        _micOn = widget.broadcaster &&
            (room.localParticipant?.isMicrophoneEnabled() ?? false);
        _camOn = widget.broadcaster &&
            (room.localParticipant?.isCameraEnabled() ?? false);

        _status = widget.broadcaster
            ? 'You are LIVE'
            : 'Connected. Waiting for $_hostDisplayName to go live...';
      });

      _addSystemMessage(
        widget.broadcaster
            ? 'You started the live stream.'
            : 'You joined the live stream.',
      );
    } catch (e) {
      _pin = '';

      if (!mounted) return;

      setState(() {
        _connecting = false;
        _connected = false;
        _status =
            'Connection failed: ${e.toString().replaceFirst('Exception: ', '')}';
      });
    }
  }

  // ----------------------------------------------------------
  // RETRY
  // ----------------------------------------------------------

  void _retry() {
    setState(() {
      _connecting = true;
      _connected = false;
      _permissionBlocked = false;
      _status = 'Preparing...';
    });

    _start();
  }

  // ----------------------------------------------------------
  // ROOM STATE LISTENER
  // ----------------------------------------------------------

  void _onRoomChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  // ----------------------------------------------------------
  // VIDEO TRACK SELECTION
  // ----------------------------------------------------------

  lk.VideoTrack? _videoTrack() {
    final room = _room;
    if (room == null) return null;

    if (widget.broadcaster) {
      if (!_camOn) return null;

      final local = room.localParticipant;
      if (local == null) return null;

      for (final pub in local.videoTrackPublications) {
        final track = pub.track;
        if (track != null && !pub.muted) {
          return track;
        }
      }
      return null;
    }

    // Viewer: prefer host video, then any remote video.
    lk.RemoteParticipant? host;
    for (final p in room.remoteParticipants.values) {
      if (_isHostParticipant(p)) {
        host = p;
        break;
      }
    }

    if (host != null) {
      final hostTrack = _firstVideoTrackOf(host);
      if (hostTrack != null) return hostTrack;
    }

    for (final p in room.remoteParticipants.values) {
      final t = _firstVideoTrackOf(p);
      if (t != null) return t;
    }

    return null;
  }

  lk.VideoTrack? _firstVideoTrackOf(lk.Participant p) {
    for (final pub in p.videoTrackPublications) {
      if (!pub.subscribed) continue;
      final track = pub.track;
      if (track != null) return track;
    }
    return null;
  }

  // ----------------------------------------------------------
  // PARTICIPANTS
  // ----------------------------------------------------------

  List<lk.Participant> _allParticipants() {
    final room = _room;
    if (room == null) return [];

    final list = <lk.Participant>[];

    final local = room.localParticipant;
    if (local != null) list.add(local);

    list.addAll(room.remoteParticipants.values);

    list.sort((a, b) {
      final aHost = _isHostParticipant(a) ? 0 : 1;
      final bHost = _isHostParticipant(b) ? 0 : 1;
      if (aHost != bHost) return aHost - bHost;

      final aLocal = (a is lk.LocalParticipant) ? 0 : 1;
      final bLocal = (b is lk.LocalParticipant) ? 0 : 1;
      if (aLocal != bLocal) return aLocal - bLocal;

      return _displayNameOf(a)
          .toLowerCase()
          .compareTo(_displayNameOf(b).toLowerCase());
    });

    return list;
  }

  int _viewerCount() {
    final room = _room;
    if (room == null) return 0;

    var count = 0;

    if (room.localParticipant != null &&
        !_isHostParticipant(room.localParticipant!)) {
      count++;
    }

    for (final p in room.remoteParticipants.values) {
      if (!_isHostParticipant(p)) count++;
    }

    return count;
  }

  bool _hostIsPresent() {
    final room = _room;
    if (room == null) return false;
    if (widget.broadcaster && _connected) return true;

    for (final p in room.remoteParticipants.values) {
      if (_isHostParticipant(p)) return true;
    }
    return false;
  }

  // ----------------------------------------------------------
  // MIC / CAM CONTROLS
  // ----------------------------------------------------------

  Future<void> _toggleMic() async {
    final next = !_micOn;
    try {
      await _room?.localParticipant?.setMicrophoneEnabled(next);
      if (mounted) setState(() => _micOn = next);
    } catch (e) {
      debugPrint('Microphone error: $e');
    }
  }

  Future<void> _toggleCam() async {
    final next = !_camOn;
    try {
      await _room?.localParticipant?.setCameraEnabled(next);
      if (mounted) setState(() => _camOn = next);
    } catch (e) {
      debugPrint('Camera error: $e');
    }
  }

  // ----------------------------------------------------------
  // LEAVE / END LIVE
  // ----------------------------------------------------------

  Future<void> _leave() async {
    _myTypingTimer?.cancel();
    if (_myTypingSent) {
      await _publishTyping(false);
    }

    if (widget.broadcaster && _connected) {
      try {
        await _publishJson({
          'type': 'live_ended',
          'sender': _myName,
        }).timeout(const Duration(milliseconds: 700));
      } catch (_) {}
    }

    final room = _room;
    _room = null;

    _roomListener?.dispose();
    _roomListener = null;

    if (room != null) {
      room.removeListener(_onRoomChanged);
      try {
        await room.disconnect();
        await room.dispose();
      } catch (_) {}
    }

    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  // ----------------------------------------------------------
  // CHAT
  // ----------------------------------------------------------

  void _addSystemMessage(String text) {
    if (!mounted) return;
    setState(() {
      _chatMessages.add(
        _ChatMessage(
          id: 'sys_${DateTime.now().microsecondsSinceEpoch}',
          sender: '',
          message: text,
          isSystem: true,
        ),
      );
    });
    _scrollToBottom();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _sendMessage() async {
    if (!_connected) return;

    final messageText = _chatController.text.trim();
    if (messageText.isEmpty) return;

    _myTypingTimer?.cancel();
    if (_myTypingSent) {
      await _publishTyping(false);
    }

    final id = '${_myIdentity}_${DateTime.now().microsecondsSinceEpoch}';

    _seenMessageIds.add(id);

    if (mounted) {
      setState(() {
        _chatMessages.add(
          _ChatMessage(
            id: id,
            sender: _myName,
            message: messageText,
          ),
        );
      });
      _scrollToBottom();
    }

    _chatController.clear();

    await _publishJson({
      'type': 'chat',
      'id': id,
      'sender': _myName,
      'message': messageText,
    });
  }

  // ----------------------------------------------------------
  // GIFTS
  // ----------------------------------------------------------

  Future<void> _sendGift() async {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Gifts are coming soon.')),
    );
  }

  // ----------------------------------------------------------
  // OPEN ANDROID SETTINGS
  // ----------------------------------------------------------

  Future<void> _openSettings() async {
    try {
      await openAppSettings();
    } catch (_) {}
  }

  // ----------------------------------------------------------
  // UI
  // ----------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final track = _videoTrack();
    final typing = _typingLabel();
    final participants = _allParticipants();
    final viewers = _viewerCount();
    final hostPresent = _hostIsPresent();

    final effectiveStatus = widget.broadcaster
        ? _status
        : (_connected
            ? (hostPresent
                ? 'LIVE with $_hostDisplayName'
                : 'Waiting for $_hostDisplayName to go live...')
            : _status);

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        title: Text(widget.broadcaster ? 'Go Live' : 'Watch Live'),
        backgroundColor: kBlue,
        foregroundColor: Colors.white,
      ),
      body: SafeArea(
        child: Column(
          children: [
            // ================================================
            // VIDEO / STATUS AREA
            // ================================================
            Expanded(
              flex: 3,
              child: Container(
                width: double.infinity,
                color: Colors.black87,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (track != null)
                      lk.VideoTrackRenderer(track)
                    else
                      _buildVideoPlaceholder(),

                    // Top-left live/host badge
                    if (_connected)
                      Positioned(
                        top: 12,
                        left: 12,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.55),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (hostPresent) ...[
                                const Icon(
                                  Icons.fiber_manual_record,
                                  color: Colors.red,
                                  size: 12,
                                ),
                                const SizedBox(width: 6),
                              ],
                              Text(
                                hostPresent
                                    ? (widget.broadcaster
                                        ? 'LIVE • $_myName'
                                        : 'LIVE • $_hostDisplayName')
                                    : 'Waiting for host',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),

                    // Top-right viewer count
                    if (_connected)
                      Positioned(
                        top: 12,
                        right: 12,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.55),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.visibility,
                                color: kGold,
                                size: 14,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                '$viewers watching',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),

            // ================================================
            // PARTICIPANT STRIP
            // ================================================
            if (_connected && participants.isNotEmpty)
              Container(
                height: 68,
                color: const Color(0xFF0B1B3D),
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: participants.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 8),
                  itemBuilder: (context, i) {
                    final p = participants[i];
                    final name = _displayNameOf(p);
                    final isHost = _isHostParticipant(p);
                    final isLocal = p is lk.LocalParticipant;
                    final isTyping = _typingExpiry.containsKey(name);
                    final speaking = p.isSpeaking;

                    return Center(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: isHost
                              ? kGold.withValues(alpha: 0.18)
                              : Colors.white.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: speaking
                                ? kGold
                                : (isHost
                                    ? kGold.withValues(alpha: 0.6)
                                    : Colors.white24),
                            width: speaking ? 2 : 1,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            CircleAvatar(
                              radius: 14,
                              backgroundColor: isHost ? kGold : kBlue,
                              child: Text(
                                name.isNotEmpty
                                    ? name[0].toUpperCase()
                                    : '?',
                                style: TextStyle(
                                  color: isHost ? kBlue : Colors.white,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      isLocal ? '$name (You)' : name,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    if (isHost) ...[
                                      const SizedBox(width: 5),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 5,
                                          vertical: 1,
                                        ),
                                        decoration: BoxDecoration(
                                          color: kGold,
                                          borderRadius:
                                              BorderRadius.circular(6),
                                        ),
                                        child: const Text(
                                          'HOST',
                                          style: TextStyle(
                                            color: kBlue,
                                            fontSize: 8,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                                Text(
                                  isTyping
                                      ? 'typing…'
                                      : (speaking
                                          ? 'speaking'
                                          : (isHost ? 'Host' : 'Viewer')),
                                  style: TextStyle(
                                    color: isTyping || speaking
                                        ? kGold
                                        : Colors.white60,
                                    fontSize: 9,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),

            // ================================================
            // CHAT + CONTROLS
            // ================================================
            Expanded(
              flex: 2,
              child: Container(
                color: Colors.black,
                child: Column(
                  children: [
                    // Status row
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                      child: Row(
                        children: [
                          if (_connected && hostPresent)
                            const Padding(
                              padding: EdgeInsets.only(right: 8),
                              child: Icon(
                                Icons.fiber_manual_record,
                                color: Colors.red,
                                size: 14,
                              ),
                            ),
                          Expanded(
                            child: Text(
                              effectiveStatus,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white70,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          if (!_connecting && !_connected)
                            TextButton(
                              onPressed: _retry,
                              child: const Text(
                                'Try again',
                                style: TextStyle(color: kGold),
                              ),
                            ),
                        ],
                      ),
                    ),

                    // Chat messages
                    Expanded(
                      child: _connected
                          ? ListView.builder(
                              controller: _scrollController,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                              ),
                              itemCount: _chatMessages.length,
                              itemBuilder: (context, index) {
                                final msg = _chatMessages[index];

                                if (msg.isSystem) {
                                  return Padding(
                                    padding: const EdgeInsets.only(bottom: 8),
                                    child: Center(
                                      child: Text(
                                        msg.message,
                                        style: const TextStyle(
                                          color: Colors.white38,
                                          fontSize: 11,
                                          fontStyle: FontStyle.italic,
                                        ),
                                      ),
                                    ),
                                  );
                                }

                                return Padding(
                                  padding: const EdgeInsets.only(bottom: 6),
                                  child: RichText(
                                    text: TextSpan(
                                      children: [
                                        TextSpan(
                                          text: '${msg.sender}: ',
                                          style: const TextStyle(
                                            color: kGold,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                        TextSpan(
                                          text: msg.message,
                                          style: const TextStyle(
                                            color: Colors.white,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            )
                          : Center(
                              child: Padding(
                                padding: const EdgeInsets.all(16),
                                child: Text(
                                  _connecting
                                      ? 'Connecting...'
                                      : 'Connect to view chat',
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    color: Colors.white54,
                                  ),
                                ),
                              ),
                            ),
                    ),

                    // Typing indicator
                    if (_connected && typing != null)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
                        child: Row(
                          children: [
                            const SizedBox(
                              width: 12,
                              height: 12,
                              child: CircularProgressIndicator(
                                strokeWidth: 1.5,
                                color: kGold,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                typing,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: kGold,
                                  fontSize: 11,
                                  fontStyle: FontStyle.italic,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),

                    // Chat input
                    if (_connected)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
                        child: Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _chatController,
                                style: const TextStyle(color: Colors.white),
                                textInputAction: TextInputAction.send,
                                onChanged: _onChatChanged,
                                onSubmitted: (_) => _sendMessage(),
                                decoration: InputDecoration(
                                  hintText: 'Comment as $_myName...',
                                  hintStyle: const TextStyle(
                                    color: Colors.white54,
                                  ),
                                  filled: true,
                                  fillColor: Colors.grey.shade900,
                                  contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 16,
                                    vertical: 10,
                                  ),
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(30),
                                    borderSide: BorderSide.none,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            IconButton(
                              icon: const Icon(
                                Icons.card_giftcard,
                                color: Colors.grey,
                                size: 26,
                              ),
                              onPressed: _sendGift,
                            ),
                            IconButton(
                              icon: const Icon(
                                Icons.send,
                                color: kGold,
                              ),
                              onPressed: _sendMessage,
                            ),
                          ],
                        ),
                      ),

                    // Broadcaster controls + leave/end
                    Padding(
                      padding: const EdgeInsets.only(
                        bottom: 12,
                        left: 16,
                        right: 16,
                      ),
                      child: Row(
                        children: [
                          if (widget.broadcaster && _connected) ...[
                            IconButton.filledTonal(
                              onPressed: _toggleMic,
                              icon: Icon(
                                _micOn ? Icons.mic : Icons.mic_off,
                              ),
                            ),
                            const SizedBox(width: 8),
                            IconButton.filledTonal(
                              onPressed: _toggleCam,
                              icon: Icon(
                                _camOn
                                    ? Icons.videocam
                                    : Icons.videocam_off,
                              ),
                            ),
                            const SizedBox(width: 12),
                          ],
                          Expanded(
                            child: FilledButton(
                              style: FilledButton.styleFrom(
                                backgroundColor: Colors.red.shade700,
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(
                                  vertical: 12,
                                ),
                              ),
                              onPressed: _leave,
                              child: Text(
                                widget.broadcaster
                                    ? (_connected ? 'End Live' : 'Close')
                                    : 'Leave Room',
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ----------------------------------------------------------
  // VIDEO PLACEHOLDER STATES
  // ----------------------------------------------------------

  Widget _buildVideoPlaceholder() {
    if (_connecting) {
      return const Center(
        child: CircularProgressIndicator(color: kGold),
      );
    }

    if (_permissionBlocked) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                _status,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white, height: 1.5),
              ),
              const SizedBox(height: 18),
              FilledButton.icon(
                onPressed: _openSettings,
                icon: const Icon(Icons.settings),
                label: const Text('Open Settings'),
              ),
              const SizedBox(height: 10),
              OutlinedButton(
                style: OutlinedButton.styleFrom(
                  foregroundColor: kGold,
                  side: const BorderSide(color: kGold),
                ),
                onPressed: _retry,
                child: const Text('Try again'),
              ),
            ],
          ),
        ),
      );
    }

    if (_connected) {
      if (widget.broadcaster) {
        return Center(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: const [
                Icon(
                  Icons.videocam_off_outlined,
                  color: Colors.white70,
                  size: 54,
                ),
                SizedBox(height: 12),
                Text(
                  'You are LIVE (Camera off)',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                SizedBox(height: 6),
                Text(
                  'Viewers can still hear you. Tap the camera button to turn video on.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white70, height: 1.4),
                ),
              ],
            ),
          ),
        );
      }

      // Viewer waiting for host video
      final hostPresent = _hostIsPresent();

      return Center(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircleAvatar(
                radius: 38,
                backgroundColor: kBlue,
                child: Text(
                  _hostDisplayName.isNotEmpty
                      ? _hostDisplayName[0].toUpperCase()
                      : 'P',
                  style: const TextStyle(
                    color: kGold,
                    fontSize: 30,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                hostPresent
                    ? '$_hostDisplayName is live'
                    : 'Waiting for $_hostDisplayName to go live...',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                hostPresent
                    ? 'Video will appear here when available. You can already comment below.'
                    : 'You will see the live stream as soon as the host starts broadcasting.',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.white70,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              _status,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white, height: 1.5),
            ),
            const SizedBox(height: 14),
            OutlinedButton(
              style: OutlinedButton.styleFrom(
                foregroundColor: kGold,
                side: const BorderSide(color: kGold),
              ),
              onPressed: _retry,
              child: const Text('Try again'),
            ),
          ],
        ),
      ),
    );
  }
}
