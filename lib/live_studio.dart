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
// GRACEWAY LIVE (LIVEKIT) CONFIGURATION
// ============================================================

class GracewayLiveConfig {
  static const String workerUrl =
      'https://graceway-live.gracewayandhealingministries.workers.dev';
  static const String testSecret = 'AmazingJesusgoodeveryday1';
  static const String roomName = 'graceway-live';
}

// ============================================================
// GRACEWAY SOCIAL LINKS
// ============================================================

class GracewaySocialLinks {
  static const String facebook = 'https://www.facebook.com/share/19MvaaSmAU/';
  static const String instagram = 'https://www.instagram.com/gracewayapp';
  static const String tiktok = 'https://www.tiktok.com/@gracewayhealingministry';
  static const String youtube = 'https://www.youtube.com/@gracewayhealingministrirs';
  static const String install = 'https://owowa17.github.io/graceway-ministries-app/';
}

String _printableAscii(String value) =>
    value.replaceAll(RegExp(r'[^\x21-\x7E]'), '');

// ============================================================
// VIRTUAL GIFT CATALOG
// ============================================================
final List<Map<String, dynamic>> giftCatalog = [
  {'name': 'Rose', 'cost': 10, 'icon': Icons.local_florist, 'color': Colors.red},
  {'name': 'Prayer Hands', 'cost': 20, 'icon': Icons.volunteer_activism, 'color': Colors.amber},
  {'name': 'Crown', 'cost': 50, 'icon': Icons.workspace_premium, 'color': Colors.purple},
  {'name': 'Anointing Oil', 'cost': 100, 'icon': Icons.water_drop, 'color': Colors.green},
];

// ============================================================
// GRACEWAY LIVE STUDIO (LANDING PAGE)
// ============================================================

class GracewayLiveStudioPage extends StatelessWidget {
  const GracewayLiveStudioPage({super.key});

  void _open(BuildContext context, bool broadcaster) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => GracewayLivePage(broadcaster: broadcaster),
      ),
    );
  }

  void _snack(BuildContext context, String message) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _openLink(BuildContext context, String url) async {
    if (url.trim().isEmpty) {
      _snack(context, 'Link coming soon.');
      return;
    }
    try {
      final ok = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
      if (!ok) _snack(context, 'Could not open the link.');
    } catch (_) {
      _snack(context, 'Could not open the link.');
    }
  }

  Future<void> _copyLink(BuildContext context, String url) async {
    try {
      await Clipboard.setData(ClipboardData(text: url));
      _snack(context, 'Link copied');
    } catch (_) {
      _snack(context, 'Unable to copy link.');
    }
  }

  Widget _platformTile(BuildContext context, String name, IconData icon, String url) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: kGold.withValues(alpha: 0.35)),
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
                child: Text(name, style: const TextStyle(fontWeight: FontWeight.w600, color: kBlue)),
              ),
              const Icon(Icons.open_in_new, color: kGold, size: 20),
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
        border: Border.all(color: kGold.withValues(alpha: 0.35)),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(15),
        onTap: () => _openLink(context, url),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(15, 8, 8, 8),
          child: Row(
            children: [
              const Icon(Icons.download_rounded, color: kBlue, size: 28),
              const SizedBox(width: 14),
              const Expanded(
                child: Text('Install Graceway App', style: TextStyle(fontWeight: FontWeight.w600, color: kBlue)),
              ),
              IconButton(
                tooltip: 'Copy link',
                onPressed: () => _copyLink(context, url),
                icon: const Icon(Icons.copy, color: kGold, size: 20),
              ),
              const Icon(Icons.open_in_new, color: kGold, size: 20),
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
              gradient: const LinearGradient(colors: [kBlue, Color(0xFF244E9D)]),
              borderRadius: BorderRadius.circular(22),
            ),
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.video_camera_front, color: kGold, size: 42),
                SizedBox(height: 14),
                Text('Broadcast your ministry', style: TextStyle(color: Colors.white, fontSize: 23, fontWeight: FontWeight.bold)),
                SizedBox(height: 8),
                Text('One ministry. Multiple platforms. A wider community.', style: TextStyle(color: Colors.white70, height: 1.5)),
              ],
            ),
          ),
          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: Colors.red.shade700, foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(vertical: 14)),
              onPressed: () => _open(context, true),
              icon: const Icon(Icons.sensors),
              label: const Text('Go Live (PIN required)'),
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(foregroundColor: kBlue, side: const BorderSide(color: kBlue), padding: const EdgeInsets.symmetric(vertical: 14)),
              onPressed: () => _open(context, false),
              icon: const Icon(Icons.play_circle_outline),
              label: const Text('Watch Live'),
            ),
          ),
          const SizedBox(height: 24),
          const Text('Follow Graceway', style: TextStyle(color: kBlue, fontSize: 18, fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          _platformTile(context, 'Facebook', Icons.public, GracewaySocialLinks.facebook),
          _platformTile(context, 'Instagram', Icons.camera_alt, GracewaySocialLinks.instagram),
          _platformTile(context, 'TikTok', Icons.music_note, GracewaySocialLinks.tiktok),
          _platformTile(context, 'YouTube', Icons.smart_display, GracewaySocialLinks.youtube),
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
        decoration: const InputDecoration(hintText: 'Enter your PIN'),
        onSubmitted: (v) => Navigator.pop(context, v.trim()),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(context, _controller.text.trim()), child: const Text('Go Live')),
      ],
    );
  }
}

// ============================================================
// GRACEWAY LIVE PAGE (VIDEO + CHAT + GIFTS)
// ============================================================

class GracewayLivePage extends StatefulWidget {
  final bool broadcaster;
  const GracewayLivePage({super.key, required this.broadcaster});

  @override
  State<GracewayLivePage> createState() => _GracewayLivePageState();
}

class _GracewayLivePageState extends State<GracewayLivePage> {
  lk.Room? _room;
  bool _connecting = true;
  bool _connected = false;
  bool _micOn = true;
  bool _camOn = true;
  String _status = 'Preparing...';
  String _pin = '';

  // Chat & Gift State
  final TextEditingController _chatController = TextEditingController();
  final List<Map<String, String>> _chatMessages = [];
  final ScrollController _scrollController = ScrollController();
  int _userCoins = 100; // Default, fetched from backend later

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _start());
  }

  Future<bool> _requestPermissions() async {
    final statuses = await [Permission.camera, Permission.microphone].request();
    final ok = (statuses[Permission.camera]?.isGranted ?? false) &&
        (statuses[Permission.microphone]?.isGranted ?? false);
    if (ok) return true;

    if (!mounted) return false;

    final permanent = statuses[Permission.camera]?.isPermanentlyDenied == true ||
        statuses[Permission.microphone]?.isPermanentlyDenied == true;

    setState(() {
      _connecting = false;
      _status = permanent
          ? 'Camera or microphone permission is disabled. Open app settings to allow access.'
          : 'Camera and microphone permissions are required to broadcast.';
    });

    if (permanent) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Please enable camera and microphone access in Settings.'),
          action: SnackBarAction(label: 'Settings', onPressed: () => openAppSettings()),
        ),
      );
    }
    return false;
  }

  Future<Map<String, dynamic>> _fetchToken() async {
    final identity = '${widget.broadcaster ? 'host' : 'viewer'}_${DateTime.now().millisecondsSinceEpoch}';
    final secret = _printableAscii(GracewayLiveConfig.testSecret);
    final pin = widget.broadcaster ? _pin.trim() : '';

    final response = await http.post(
      Uri.parse('${GracewayLiveConfig.workerUrl}/token'),
      headers: {'Content-Type': 'application/json', 'X-Graceway-Test-Secret': secret},
      body: jsonEncode({
        'roomName': GracewayLiveConfig.roomName,
        'participantName': identity,
        'role': widget.broadcaster ? 'broadcaster' : 'viewer',
        if (widget.broadcaster) 'broadcasterPin': pin,
      }),
    ).timeout(const Duration(seconds: 15));

    dynamic data = jsonDecode(response.body);
    if (response.statusCode != 200 || data is! Map<String, dynamic>) {
      throw Exception('Token request failed: ${data['error'] ?? response.body}');
    }
    return data;
  }

  void _setupDataListener(lk.Room room) {
    room.on<lk.DataReceivedEvent>((event) {
      try {
        final data = jsonDecode(utf8.decode(event.data));
        if (data['type'] == 'chat') {
          setState(() {
            _chatMessages.add({'sender': data['sender'], 'message': data['message']});
          });
          _scrollToBottom();
        } else if (data['type'] == 'gift') {
          say(context, '🎁 ${data['sender']} sent a ${data['gift']}!');
        }
      } catch (e) {
        print("Data error: $e");
      }
    });
  }

  Future<void> _start() async {
    try {
      if (widget.broadcaster) {
        final pin = await showDialog<String>(context: context, barrierDismissible: false, builder: (_) => const _PinDialog());
        if (!mounted) return;
        if (pin == null || pin.isEmpty) {
          setState(() { _connecting = false; _status = 'Go Live cancelled.'; });
          return;
        }
        _pin = pin;

        final granted = await _requestPermissions();
        if (!granted || !mounted) { _pin = ''; return; }
      }

      if (mounted) setState(() => _status = 'Connecting...');

      final data = await _fetchToken();
      _pin = '';

      final room = lk.Room();
      room.addListener(_onRoomChanged);
      await room.connect(data['serverUrl'] as String, data['token'] as String);

      if (widget.broadcaster) {
        await room.localParticipant?.setCameraEnabled(true);
        await room.localParticipant?.setMicrophoneEnabled(true);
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
        _status = widget.broadcaster ? 'You are LIVE' : 'Connected. Waiting for the broadcaster...';
      });

      _setupDataListener(room);

    } catch (e) {
      _pin = '';
      if (!mounted) return;
      setState(() {
        _connecting = false;
        _connected = false;
        _status = 'Connection failed: $e';
      });
    }
  }

  void _retry() {
    setState(() { _connecting = true; _connected = false; _status = 'Preparing...'; });
    _start();
  }

  void _onRoomChanged() {
    if (mounted) setState(() {});
  }

  lk.VideoTrack? _videoTrack() {
    final room = _room;
    if (room == null) return null;

    if (widget.broadcaster) {
      final local = room.localParticipant;
      if (local == null) return null;
      for (final pub in local.videoTrackPublications) {
        final t = pub.track;
        if (t != null) return t;
      }
      return null;
    }

    for (final p in room.remoteParticipants.values) {
      for (final pub in p.videoTrackPublications) {
        final t = pub.track;
        if (t != null && pub.subscribed) return t;
      }
    }
    return null;
  }

  Future<void> _toggleMic() async {
    final next = !_micOn;
    await _room?.localParticipant?.setMicrophoneEnabled(next);
    if (mounted) setState(() => _micOn = next);
  }

  Future<void> _toggleCam() async {
    final next = !_camOn;
    await _room?.localParticipant?.setCameraEnabled(next);
    if (mounted) setState(() => _camOn = next);
  }

  Future<void> _leave() async {
    final room = _room;
    _room = null;
    if (room != null) {
      room.removeListener(_onRoomChanged);
      await room.disconnect();
      await room.dispose();
    }
    if (mounted) Navigator.of(context).pop();
  }

  // ==========================================
  // CHAT & GIFT LOGIC
  // ==========================================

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

  Future<void> _sendMessage() async {
    if (_chatController.text.trim().isEmpty) return;
    final data = jsonEncode({
      'type': 'chat',
      'sender': widget.broadcaster ? 'Pastor' : 'Viewer',
      'message': _chatController.text.trim(),
    });
    await _room?.localParticipant?.publishData(utf8.encode(data), reliable: true);
    _chatController.clear();
  }

  Future<void> _sendGift(Map<String, dynamic> gift) async {
    if (_userCoins < gift['cost']) {
      say(context, 'Not enough coins! Follow our socials to earn more.');
      return;
    }

    // 1. Deduct from Wallet via Apps Script
    try {
      final res = await http.post(Uri.parse(kScriptUrl), body: {
        'type': 'wallet_action',
        'action': 'deduct',
        'email': 'viewer@graceway.com', // Note: Replace with real user email in production
        'amount': gift['cost'].toString(),
      });

      final result = jsonDecode(res.body);
      if (result['status'] == 'success') {
        setState(() => _userCoins = result['balance']);
        
        // 2. Broadcast Gift to everyone in the room
        final giftData = jsonEncode({
          'type': 'gift',
          'sender': 'A Viewer',
          'gift': gift['name'],
        });
        await _room?.localParticipant?.publishData(utf8.encode(giftData), reliable: true);
      } else {
        say(context, 'Transaction failed: ${result['message']}');
      }
    } catch (e) {
      say(context, 'Network error sending gift.');
    }
  }

  void _showGiftMenu() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.grey.shade900,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (context) {
        return Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('Send a Gift', style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
                  Text('🪙 $_userCoins Coins', style: const TextStyle(color: kGold, fontWeight: FontWeight.bold)),
                ],
              ),
              const SizedBox(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: giftCatalog.map((gift) {
                  return GestureDetector(
                    onTap: () {
                      Navigator.pop(context);
                      _sendGift(gift);
                    },
                    child: Column(
                      children: [
                        Icon(gift['icon'], color: gift['color'], size: 40),
                        const SizedBox(height: 8),
                        Text(gift['name'], style: const TextStyle(color: Colors.white)),
                        Text('${gift['cost']} Coins', style: const TextStyle(color: kGold, fontSize: 12)),
                      ],
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 20),
            ],
          ),
        );
      },
    );
  }

  @override
  void dispose() {
    _pin = '';
    _chatController.dispose();
    _scrollController.dispose();
    final room = _room;
    if (room != null) {
      room.removeListener(_onRoomChanged);
      unawaited(room.disconnect().then((_) => room.dispose()));
    }
    super.dispose();
  }

  // ==========================================
  // UI BUILD
  // ==========================================

  @override
  Widget build(BuildContext context) {
    final track = _videoTrack();

    return Scaffold(
      backgroundColor: Colors.black, // Dark theme for the live room
      appBar: AppBar(
        title: Text(widget.broadcaster ? 'Go Live' : 'Watch Live'),
        backgroundColor: kBlue,
        foregroundColor: Colors.white,
      ),
      body: SafeArea(
        child: Column(
          children: [
            // 1. VIDEO STREAM (Top Half)
            Expanded(
              flex: 3,
              child: Container(
                width: double.infinity,
                color: Colors.black87,
                child: track != null
                    ? lk.VideoTrackRenderer(track)
                    : Center(
                        child: _connecting
                            ? const CircularProgressIndicator(color: kGold)
                            : Padding(
                                padding: const EdgeInsets.all(20),
                                child: Text(
                                  _status,
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(color: Colors.white, height: 1.5),
                                ),
                              ),
                      ),
              ),
            ),
            
            // 2. BOTTOM CONTROLS & CHAT (Bottom Half)
            Expanded(
              flex: 2,
              child: Container(
                color: Colors.black,
                child: Column(
                  children: [
                    // Status Bar
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      child: Row(
                        children: [
                          if (_connected && widget.broadcaster)
                            const Padding(
                              padding: EdgeInsets.only(right: 8),
                              child: Icon(Icons.fiber_manual_record, color: Colors.red, size: 16),
                            ),
                          Expanded(
                            child: Text(
                              _status,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.w600),
                            ),
                          ),
                          if (!_connecting && !_connected)
                            TextButton(
                              onPressed: _retry,
                              child: const Text('Try again', style: TextStyle(color: kGold)),
                            ),
                        ],
                      ),
                    ),

                    // Chat Messages
                    Expanded(
                      child: _connected 
                          ? ListView.builder(
                              controller: _scrollController,
                              padding: const EdgeInsets.symmetric(horizontal: 16),
                              itemCount: _chatMessages.length,
                              itemBuilder: (context, index) {
                                final msg = _chatMessages[index];
                                return Padding(
                                  padding: const EdgeInsets.only(bottom: 6),
                                  child: RichText(
                                    text: TextSpan(
                                      children: [
                                        TextSpan(text: '${msg['sender']}: ', style: const TextStyle(color: kGold, fontWeight: FontWeight.bold)),
                                        TextSpan(text: msg['message'], style: const TextStyle(color: Colors.white)),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            )
                          : const Center(child: Text('Connect to view chat', style: TextStyle(color: Colors.white54))),
                    ),

                    // Input Area
                    if (_connected)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
                        child: Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _chatController,
                                style: const TextStyle(color: Colors.white),
                                decoration: InputDecoration(
                                  hintText: 'Say something...',
                                  hintStyle: const TextStyle(color: Colors.white54),
                                  filled: true,
                                  fillColor: Colors.grey.shade900,
                                  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(30), borderSide: BorderSide.none),
                                ),
                                onSubmitted: (_) => _sendMessage(),
                              ),
                            ),
                            const SizedBox(width: 8),
                            IconButton(
                              icon: const Icon(Icons.card_giftcard, color: kGold, size: 28),
                              onPressed: _showGiftMenu,
                            ),
                            IconButton(
                              icon: const Icon(Icons.send, color: kBlue),
                              onPressed: _sendMessage,
                            ),
                          ],
                        ),
                      ),

                    // Broadcaster / Leave Controls
                    Padding(
                      padding: const EdgeInsets.only(bottom: 16, left: 16, right: 16),
                      child: Row(
                        children: [
                          if (widget.broadcaster && _connected) ...[
                            IconButton.filledTonal(
                              onPressed: _toggleMic,
                              icon: Icon(_micOn ? Icons.mic : Icons.mic_off),
                            ),
                            const SizedBox(width: 8),
                            IconButton.filledTonal(
                              onPressed: _toggleCam,
                              icon: Icon(_camOn ? Icons.videocam : Icons.videocam_off),
                            ),
                            const SizedBox(width: 12),
                          ],
                          Expanded(
                            child: FilledButton(
                              style: FilledButton.styleFrom(
                                backgroundColor: Colors.red.shade700,
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(vertical: 12),
                              ),
                              onPressed: _leave,
                              child: Text(widget.broadcaster ? 'End Live' : 'Leave Room'),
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
