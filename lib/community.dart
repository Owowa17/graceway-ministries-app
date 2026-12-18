import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import 'helpers.dart';

// ============================================================
// COMMUNITY: GRACE WALL + NEED HELP
// ============================================================

class CommunityPage extends StatelessWidget {
  const CommunityPage({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Column(
        children: [
          Container(
            color: Colors.white,
            child: const TabBar(
              labelColor: kBlue,
              unselectedLabelColor: Colors.black54,
              indicatorColor: kGold,
              tabs: [
                Tab(text: 'Grace Wall'),
                Tab(text: 'Need Help'),
              ],
            ),
          ),
          const Expanded(
            child: TabBarView(
              children: [
                GraceWallTab(),
                NeedHelpTab(),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================
// GRACE WALL
// ============================================================

class GraceWallTab extends StatefulWidget {
  const GraceWallTab({super.key});

  @override
  State<GraceWallTab> createState() => _GraceWallTabState();
}

class _GraceWallTabState extends State<GraceWallTab> {
  List<Map<String, dynamic>> items = [];

  bool loading = true;
  bool failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (!mounted) return;

    setState(() {
      loading = true;
    });

    bool bad = false;
    List<Map<String, dynamic>> next = [];

    try {
      final uri = Uri.parse(kScriptUrl).replace(
        queryParameters: {
          'action': 'testimonies',
        },
      );

      final response = await http
          .get(uri)
          .timeout(const Duration(seconds: 20));

      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);

        if (decoded is Map && decoded['items'] is List) {
          final list = decoded['items'] as List;

          next = list
              .whereType<Map>()
              .map(
                (item) => Map<String, dynamic>.from(item),
              )
              .toList();
        } else {
          bad = true;
        }
      } else {
        bad = true;
      }
    } catch (e) {
      debugPrint('Grace Wall load error: $e');
      bad = true;
    }

    if (!mounted) return;

    setState(() {
      if (!bad) {
        items = next;
      }

      failed = bad;
      loading = false;
    });
  }

  void _share() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(24),
        ),
      ),
      builder: (_) => const TestimonyForm(),
    );
  }

  Widget _card(Map<String, dynamic> testimony) {
    final name =
        (testimony['name'] ?? 'Anonymous').toString();

    final text =
        (testimony['text'] ?? '').toString();

    final date =
        (testimony['date'] ?? '').toString();

    return Card(
      color: Colors.white,
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: kGold.withValues(alpha: 0.4),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              text,
              style: const TextStyle(
                fontSize: 15,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                const Icon(
                  Icons.favorite,
                  size: 14,
                  color: kGold,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    date.isEmpty ? name : '$name  -  $date',
                    style: const TextStyle(
                      color: kBlue,
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      color: kBlue,
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          const SectionCard(
            title: 'Grace Wall',
            child: Text(
              'Read what God has done, and share your own story '
              'to encourage others.',
            ),
          ),
          const SizedBox(height: 8),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: kBlue,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 14),
            ),
            onPressed: _share,
            icon: const Icon(Icons.edit_outlined),
            label: const Text('Share your testimony'),
          ),
          const SizedBox(height: 14),
          if (loading && items.isEmpty)
            const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: CircularProgressIndicator(
                  color: kGold,
                ),
              ),
            ),
          if (failed && items.isEmpty)
            const SectionCard(
              title: 'Could not load',
              child: Text(
                'Check your internet and pull down to try again.',
              ),
            ),
          if (!loading && !failed && items.isEmpty)
            const SectionCard(
              title: 'Be the first',
              child: Text(
                'No testimonies yet. Share what God has done for you.',
              ),
            ),
          for (final testimony in items)
            _card(testimony),
        ],
      ),
    );
  }
}

// ============================================================
// TESTIMONY FORM
// ============================================================

class TestimonyForm extends StatefulWidget {
  const TestimonyForm({super.key});

  @override
  State<TestimonyForm> createState() => _TestimonyFormState();
}

class _TestimonyFormState extends State<TestimonyForm> {
  final _name = TextEditingController();
  final _text = TextEditingController();

  bool _showName = true;
  bool _sending = false;

  @override
  void dispose() {
    _name.dispose();
    _text.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_sending) return;

    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);

    final testimonyText = _text.text.trim();

    if (testimonyText.length < 15) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text(
            'Please write a little more of your testimony.',
          ),
        ),
      );
      return;
    }

    if (testimonyText.length > 600) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text(
            'Your testimony must not exceed 600 characters.',
          ),
        ),
      );
      return;
    }

    setState(() {
      _sending = true;
    });

    bool success = false;

    try {
      final response = await postToScript({
        'type': 'testimony',
        'name': _showName ? _name.text.trim() : '',
        'text': testimonyText,
        'showName': _showName.toString(),
      });

      success = response['status'] == 'success' ||
          response['ok'] == true;
    } catch (e) {
      debugPrint('Testimony submit error: $e');
      success = false;
    }

    if (!mounted) return;

    setState(() {
      _sending = false;
    });

    if (success) {
      navigator.pop();

      messenger.showSnackBar(
        const SnackBar(
          content: Text(
            'Thank you! Your testimony will appear after review.',
          ),
        ),
      );
    } else {
      messenger.showSnackBar(
        SnackBar(
          content: const Text(
            'Could not send. Check your internet and try again.',
          ),
          backgroundColor: kRed,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 24,
        bottom: MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Share your testimony',
              style: TextStyle(
                color: kBlue,
                fontSize: 20,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _name,
              enabled: _showName && !_sending,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'Your name (optional)',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _text,
              enabled: !_sending,
              maxLines: 6,
              maxLength: 600,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'What has God done for you?',
                alignLabelWithHint: true,
                border: OutlineInputBorder(),
              ),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _showName,
              activeColor: kBlue,
              title: const Text('Show my name'),
              onChanged: _sending
                  ? null
                  : (value) {
                      setState(() {
                        _showName = value;
                      });
                    },
            ),
            const Text(
              'Testimonies are reviewed before they appear. '
              'Please do not include phone numbers, addresses '
              'or other private details.',
              style: TextStyle(
                fontSize: 12,
                height: 1.4,
                color: Colors.black54,
              ),
            ),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: kBlue,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
                onPressed: _sending ? null : _submit,
                child: Text(
                  _sending ? 'Sending...' : 'Submit testimony',
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================
// NEED HELP TAB
// ============================================================

class NeedHelpTab extends StatefulWidget {
  const NeedHelpTab({super.key});

  @override
  State<NeedHelpTab> createState() => _NeedHelpTabState();
}

class _NeedHelpTabState extends State<NeedHelpTab> {
  static const List<String> _needs = [
    'Food',
    'Rent',
    'School fees',
    'Counselling',
    'Other',
  ];

  final _name = TextEditingController();
  final _contact = TextEditingController();
  final _details = TextEditingController();

  String? _need;

  bool _urgent = false;
  bool _sending = false;

  @override
  void dispose() {
    _name.dispose();
    _contact.dispose();
    _details.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_sending) return;

    final messenger = ScaffoldMessenger.of(context);

    if (_need == null) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Please choose what you need help with.'),
        ),
      );
      return;
    }

    if (_contact.text.trim().isEmpty) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text(
            'Please add a phone or WhatsApp number so we can reach you.',
          ),
        ),
      );
      return;
    }

    if (_details.text.trim().isEmpty) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Please tell us a little about your need.'),
        ),
      );
      return;
    }

    setState(() {
      _sending = true;
    });

    bool success = false;

    try {
      final response = await postToScript({
        'type': 'help',
        'name': _name.text.trim(),
        'contact': _contact.text.trim(),
        'need': _need!,
        'details': _details.text.trim(),
        'urgent': _urgent.toString(),
      });

      success = response['status'] == 'success' ||
          response['ok'] == true;
    } catch (e) {
      debugPrint('Need-help submit error: $e');
      success = false;
    }

    if (!mounted) return;

    setState(() {
      _sending = false;
    });

    if (success) {
      _name.clear();
      _contact.clear();
      _details.clear();

      setState(() {
        _need = null;
        _urgent = false;
      });

      messenger.showSnackBar(
        const SnackBar(
          content: Text(
            'Request received. Our care team will reach out to you.',
          ),
        ),
      );
    } else {
      messenger.showSnackBar(
        SnackBar(
          content: const Text(
            'Could not send. Check your internet and try again.',
          ),
          backgroundColor: kRed,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            foregroundColor: kRed,
            side: const BorderSide(
              color: kRed,
              width: 1.5,
            ),
            padding: const EdgeInsets.symmetric(vertical: 14),
          ),
          onPressed: () => showUrgentHelp(context),
          icon: const Icon(Icons.health_and_safety_outlined),
          label: const Text('Urgent help and emergency numbers'),
        ),
        const SizedBox(height: 14),
        const SectionCard(
          title: 'Ask for help',
          child: Text(
            'Tell us what you need. Only our care team sees this. '
            'Please do not share bank details or ID numbers.',
          ),
        ),
        const Text(
          'What do you need help with?',
          style: TextStyle(
            color: kBlue,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final need in _needs)
              ChoiceChip(
                label: Text(need),
                selected: _need == need,
                selectedColor: kGold.withValues(alpha: 0.35),
                onSelected: _sending
                    ? null
                    : (selected) {
                        setState(() {
                          _need = selected ? need : null;
                        });
                      },
              ),
          ],
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _name,
          enabled: !_sending,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(
            labelText: 'Your name (optional)',
            filled: true,
            fillColor: Colors.white,
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _contact,
          enabled: !_sending,
          keyboardType: TextInputType.phone,
          decoration: const InputDecoration(
            labelText: 'Phone or WhatsApp number',
            filled: true,
            fillColor: Colors.white,
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _details,
          enabled: !_sending,
          maxLines: 5,
          decoration: const InputDecoration(
            labelText: 'Tell us about your need',
            alignLabelWithHint: true,
            filled: true,
            fillColor: Colors.white,
            border: OutlineInputBorder(),
          ),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: _urgent,
          activeColor: kRed,
          title: const Text('This is urgent'),
          onChanged: _sending
              ? null
              : (value) {
                  setState(() {
                    _urgent = value;
                  });
                },
        ),
        const SizedBox(height: 6),
        SizedBox(
          width: double.infinity,
          child: FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: kBlue,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 14),
            ),
            onPressed: _sending ? null : _submit,
            child: Text(
              _sending ? 'Sending...' : 'Submit Request',
            ),
          ),
        ),
        const SizedBox(height: 20),
      ],
    );
  }
}
