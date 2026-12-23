
import 'dart:async';
import 'dart:convert';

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
  final TextEditingController _controller =
      TextEditingController();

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
            Navigator.pop(
              context,
              _controller.text.trim(),
            );
          },
          child: const Text('Go Live'),
        ),
      ],
    );
  }
}

// ============================================================
// GRACEWAY LIVE PAGE
// VIDEO + AUDIO + CHAT
// ============================================================

class GracewayLivePage extends StatefulWidget {
  final bool broadcaster;

  const GracewayLivePage({
    super.key,
    required this.broadcaster,
  });

  @override
  State<GracewayLivePage> createState() =>
      _GracewayLivePageState();
}

class _GracewayLivePageState extends State<GracewayLivePage>
    with WidgetsBindingObserver {
  lk.Room? _room;
  lk.EventsListener<lk.RoomEvent>? _roomListener;

  bool _connecting = true;
  bool _connected = false;
  bool _micOn = true;
  bool _camOn = true;
  bool _permissionBlocked = false;

  String _status = 'Preparing...';
  String _pin = '';

  final TextEditingController _chatController =
      TextEditingController();

  final List<Map<String, String>> _chatMessages = [];

  final ScrollController _scrollController =
      ScrollController();

  @override
  void initState() {
    super.initState();

    WidgetsBinding.instance.addObserver(this);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _start();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);

    _pin = '';

    _chatController.dispose();
    _scrollController.dispose();

    _roomListener?.dispose();

    final room = _room;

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
  // NEW GRACEWAY LIVE API
  // ----------------------------------------------------------

  Future<Map<String, dynamic>> _fetchToken() async {
    final identity =
        '${widget.broadcaster ? 'host' : 'viewer'}_${DateTime.now().millisecondsSinceEpoch}';

    final pin = widget.broadcaster ? _pin.trim() : '';

    final response = await http
        .post(
          Uri.parse(
            '${GracewayLiveConfig.workerUrl}/token',
          ),
          headers: {
            'Content-Type': 'application/json',
          },
          body: jsonEncode({
            'roomName': GracewayLiveConfig.roomName,
            'participantName': identity,
            'role': widget.broadcaster ? 'broadcaster' : 'viewer',
            if (widget.broadcaster) 'broadcasterPin': pin,
          }),
        )
        .timeout(
          const Duration(seconds: 15),
        );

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
      final error =
          data?['error']?.toString() ?? response.body;

      throw Exception('Token request failed: $error');
    }

    if (data['serverUrl'] == null || data['token'] == null) {
      throw Exception(
        'The server returned an incomplete LiveKit token.',
      );
    }

    return data;
  }

  // ----------------------------------------------------------
  // CHAT DATA LISTENER
  // ----------------------------------------------------------

  void _setupDataListener(lk.Room room) {
    _roomListener = room.createListener();

    _roomListener!.on<lk.DataReceivedEvent>((event) {
      try {
        final data = jsonDecode(
          utf8.decode(event.data),
        );

        if (data is Map && data['type'] == 'chat') {
          final sender =
              (data['sender'] ?? 'Anonymous').toString();

          final message =
              (data['message'] ?? '').toString();

          if (message.isEmpty) return;

          if (mounted) {
            setState(() {
              _chatMessages.add({
                'sender': sender,
                'message': message,
              });
            });

            _scrollToBottom();
          }
        }
      } catch (e) {
        debugPrint('Data parsing error: $e');
      }
    });
  }

  // ----------------------------------------------------------
  // START LIVEKIT CONNECTION
  // ----------------------------------------------------------

  Future<void> _start() async {
    try {
      // Broadcaster permissions are requested before the PIN.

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
        });
      }

      final data = await _fetchToken();

      // Clear the PIN from memory after token request.

      _pin = '';

      final serverUrl = data['serverUrl'] as String;
      final token = data['token'] as String;

      final room = lk.Room();

      room.addListener(_onRoomChanged);

      await room.connect(
        serverUrl,
        token,
      );

      if (widget.broadcaster) {
        await room.localParticipant?.setCameraEnabled(true);

        await room.localParticipant?.setMicrophoneEnabled(true);
      } else {
        await room.localParticipant?.setCameraEnabled(false);

        await room.localParticipant?.setMicrophoneEnabled(false);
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

        _micOn = widget.broadcaster;
        _camOn = widget.broadcaster;

        _permissionBlocked = false;

        _status = widget.broadcaster
            ? 'You are LIVE'
            : 'Connected. Waiting for the broadcaster...';
      });

      _setupDataListener(room);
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
  // RETRY CONNECTION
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
  // GET VIDEO TRACK
  // ----------------------------------------------------------

  lk.VideoTrack? _videoTrack() {
    final room = _room;

    if (room == null) return null;

    if (widget.broadcaster) {
      final local = room.localParticipant;

      if (local == null) return null;

      for (final pub in local.videoTrackPublications) {
        final track = pub.track;

        if (track != null) {
          return track;
        }
      }

      return null;
    }

    for (final participant in room.remoteParticipants.values) {
      for (final pub in participant.videoTrackPublications) {
        final track = pub.track;

        if (track != null && pub.subscribed) {
          return track;
        }
      }
    }

    return null;
  }

  // ----------------------------------------------------------
  // MICROPHONE CONTROL
  // ----------------------------------------------------------

  Future<void> _toggleMic() async {
    final next = !_micOn;

    try {
      await _room?.localParticipant?.setMicrophoneEnabled(next);

      if (mounted) {
        setState(() {
          _micOn = next;
        });
      }
    } catch (e) {
      debugPrint('Microphone error: $e');
    }
  }

  // ----------------------------------------------------------
  // CAMERA CONTROL
  // ----------------------------------------------------------

  Future<void> _toggleCam() async {
    final next = !_camOn;

    try {
      await _room?.localParticipant?.setCameraEnabled(next);

      if (mounted) {
        setState(() {
          _camOn = next;
        });
      }
    } catch (e) {
      debugPrint('Camera error: $e');
    }
  }

  // ----------------------------------------------------------
  // LEAVE LIVE ROOM
  // ----------------------------------------------------------

  Future<void> _leave() async {
    final room = _room;

    _room = null;

    _roomListener?.dispose();
    _roomListener = null;

    if (room != null) {
      room.removeListener(_onRoomChanged);

      await room.disconnect();
      await room.dispose();
    }

    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  // ----------------------------------------------------------
  // SCROLL CHAT
  // ----------------------------------------------------------

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  // ----------------------------------------------------------
  // SEND CHAT MESSAGE
  // ----------------------------------------------------------

  Future<void> _sendMessage() async {
    if (_chatController.text.trim().isEmpty) return;

    final messageText = _chatController.text.trim();

    final senderName = widget.broadcaster
        ? 'Pastor'
        : 'Viewer';

    if (mounted) {
      setState(() {
        _chatMessages.add({
          'sender': senderName,
          'message': messageText,
        });
      });

      _scrollToBottom();
    }

    _chatController.clear();

    final data = jsonEncode({
      'type': 'chat',
      'sender': senderName,
      'message': messageText,
    });

    try {
      await _room?.localParticipant?.publishData(
        utf8.encode(data),
        reliable: true,
      );
    } catch (e) {
      debugPrint('Failed to send message: $e');
    }
  }

  // ----------------------------------------------------------
  // GIFTS
  // ----------------------------------------------------------

  Future<void> _sendGift(Map<String, dynamic> gift) async {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Gifts are coming soon.'),
      ),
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
  // USER INTERFACE
  // ----------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final track = _videoTrack();

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        title: Text(
          widget.broadcaster ? 'Go Live' : 'Watch Live',
        ),
        backgroundColor: kBlue,
        foregroundColor: Colors.white,
      ),
      body: SafeArea(
        child: Column(
          children: [
            // ================================================
            // VIDEO STREAM / STATUS AREA
            // ================================================

            Expanded(
              flex: 3,
              child: Container(
                width: double.infinity,
                color: Colors.black87,
                child: track != null
                    ? lk.VideoTrackRenderer(track)
                    : Center(
                        child: _connecting
                            ? const CircularProgressIndicator(
                                color: kGold,
                              )
                            : Padding(
                                padding: const EdgeInsets.all(20),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      _status,
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        height: 1.5,
                                      ),
                                    ),

                                    if (_permissionBlocked) ...[
                                      const SizedBox(height: 18),

                                      FilledButton.icon(
                                        onPressed: _openSettings,
                                        icon: const Icon(
                                          Icons.settings,
                                        ),
                                        label: const Text(
                                          'Open Settings',
                                        ),
                                      ),

                                      const SizedBox(height: 10),

                                      OutlinedButton(
                                        style: OutlinedButton.styleFrom(
                                          foregroundColor: kGold,
                                          side: const BorderSide(
                                            color: kGold,
                                          ),
                                        ),
                                        onPressed: _retry,
                                        child: const Text(
                                          'Try again',
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                      ),
              ),
            ),

            // ================================================
            // CHAT AND CONTROLS
            // ================================================

            Expanded(
              flex: 2,
              child: Container(
                color: Colors.black,
                child: Column(
                  children: [
                    // CONNECTION STATUS

                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                      child: Row(
                        children: [
                          if (_connected && widget.broadcaster)
                            const Padding(
                              padding: EdgeInsets.only(right: 8),
                              child: Icon(
                                Icons.fiber_manual_record,
                                color: Colors.red,
                                size: 16,
                              ),
                            ),

                          Expanded(
                            child: Text(
                              _status,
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

                    // CHAT MESSAGES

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

                                return Padding(
                                  padding: const EdgeInsets.only(
                                    bottom: 6,
                                  ),
                                  child: RichText(
                                    text: TextSpan(
                                      children: [
                                        TextSpan(
                                          text: '${msg['sender']}: ',
                                          style: const TextStyle(
                                            color: kGold,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                        TextSpan(
                                          text: msg['message'],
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
                          : const Center(
                              child: Text(
                                'Connect to view chat',
                                style: TextStyle(
                                  color: Colors.white54,
                                ),
                              ),
                            ),
                    ),

                    // CHAT INPUT

                    if (_connected)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(
                          12,
                          8,
                          12,
                          16,
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _chatController,
                                style: const TextStyle(
                                  color: Colors.white,
                                ),
                                decoration: InputDecoration(
                                  hintText: 'Say something...',
                                  hintStyle: const TextStyle(
                                    color: Colors.white54,
                                  ),
                                  filled: true,
                                  fillColor: Colors.grey.shade900,
                                  contentPadding:
                                      const EdgeInsets.symmetric(
                                    horizontal: 16,
                                    vertical: 10,
                                  ),
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(30),
                                    borderSide: BorderSide.none,
                                  ),
                                ),
                                onSubmitted: (_) => _sendMessage(),
                              ),
                            ),

                            const SizedBox(width: 8),

                            IconButton(
                              icon: const Icon(
                                Icons.card_giftcard,
                                color: Colors.grey,
                                size: 28,
                              ),
                              onPressed: () => _sendGift({}),
                            ),

                            IconButton(
                              icon: const Icon(
                                Icons.send,
                                color: kBlue,
                              ),
                              onPressed: _sendMessage,
                            ),
                          ],
                        ),
                      ),

                    // BROADCASTER CONTROLS AND LEAVE BUTTON

                    Padding(
                      padding: const EdgeInsets.only(
                        bottom: 16,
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
                                    ? 'End Live'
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
}
