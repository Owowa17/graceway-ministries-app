
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';

import 'helpers.dart';

/* =====================================================
   CONFIG
   Uses kScriptUrl from helpers.dart
   ===================================================== */

String get kFindHelpWebAppUrl => kScriptUrl;

const List<String> kAllowedAreas = [
  'Ikorodu',
  'Ikoyi',
  'Apapa',
  'Lekki',
  'Ajah',
];

const List<String> kCategories = [
  'All',
  'Plumber',
  'Electrician',
  'Phone Repair',
  'Carpenter',
  'Painter',
  'Mechanic',
  'Cleaner',
  'AC Technician',
  'Generator Repair',
  'Tailor',
  'Welder',
  'Others',
];

const Color kFindHelpGreen = Color(0xFF0F7B3F);
const Color kFindHelpDarkGreen = Color(0xFF0A5C2E);

/* =====================================================
   MODEL
   ===================================================== */

class FindHelpProvider {
  final String providerId;
  final String name;
  final String category;
  final String area;
  final String address;
  final String description;
  final String whatsapp;
  final bool identityChecked;
  final int trustScore;
  final double averageRating;
  final int reviewsCount;
  final int verifiedJobsCount;
  final String whatsappLink;
  final String shareText;

  FindHelpProvider({
    required this.providerId,
    required this.name,
    required this.category,
    required this.area,
    required this.address,
    required this.description,
    required this.whatsapp,
    required this.identityChecked,
    required this.trustScore,
    required this.averageRating,
    required this.reviewsCount,
    required this.verifiedJobsCount,
    required this.whatsappLink,
    required this.shareText,
  });

  factory FindHelpProvider.fromJson(Map<String, dynamic> json) {
    return FindHelpProvider(
      providerId: (json['providerId'] ?? '').toString(),
      name: (json['name'] ?? '').toString(),
      category: (json['category'] ?? '').toString(),
      area: (json['area'] ?? '').toString(),
      address: (json['address'] ?? '').toString(),
      description: (json['description'] ?? '').toString(),
      whatsapp: (json['whatsapp'] ?? '').toString(),
      identityChecked: json['identityChecked'] == true,
      trustScore: int.tryParse('${json['trustScore'] ?? 0}') ?? 0,
      averageRating:
          double.tryParse('${json['averageRating'] ?? 0}') ?? 0,
      reviewsCount: int.tryParse('${json['reviewsCount'] ?? 0}') ?? 0,
      verifiedJobsCount:
          int.tryParse('${json['verifiedJobsCount'] ?? 0}') ?? 0,
      whatsappLink: (json['whatsappLink'] ?? '').toString(),
      shareText: (json['shareText'] ?? '').toString(),
    );
  }
}

/* =====================================================
   API SERVICE
   ===================================================== */

class FindHelpApi {
  final String baseUrl;

  FindHelpApi({String? baseUrl})
      : baseUrl = baseUrl ?? kFindHelpWebAppUrl;

  Future<List<FindHelpProvider>> getProviders({
    required String area,
    String category = 'All',
  }) async {
    final uri = Uri.parse(baseUrl).replace(queryParameters: {
      'area': area,
      'category': category,
    });

    final res = await http.get(uri).timeout(const Duration(seconds: 25));

    if (res.statusCode != 200) {
      throw Exception('Server error (${res.statusCode})');
    }

    final decoded = jsonDecode(res.body);
    if (decoded is! Map) {
      throw Exception('Invalid server response.');
    }

    final data = Map<String, dynamic>.from(decoded);

    if (data['status'] != 'success') {
      throw Exception(data['message'] ?? 'Unable to load providers.');
    }

    final items = data['items'] as List<dynamic>? ?? [];

    return items
        .map((e) => FindHelpProvider.fromJson(
              Map<String, dynamic>.from(e as Map),
            ))
        .toList();
  }

  Future<Map<String, dynamic>> postAction(
    Map<String, dynamic> body,
  ) async {
    final res = await http
        .post(
          Uri.parse(baseUrl),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode(body),
        )
        .timeout(const Duration(seconds: 30));

    if (res.statusCode < 200 || res.statusCode >= 400) {
      throw Exception('Server error (${res.statusCode})');
    }

    final decoded = jsonDecode(res.body);

    if (decoded is! Map) {
      throw Exception('Invalid server response.');
    }

    return Map<String, dynamic>.from(decoded);
  }

  Future<String> submitReview({
    required String providerId,
    required String customerName,
    required String customerArea,
    required int rating,
    required String comment,
    required String jobCategory,
    required bool verifiedJob,
  }) async {
    final data = await postAction({
      'action': 'submitReview',
      'providerId': providerId,
      'customerName': customerName,
      'customerArea': customerArea,
      'rating': rating,
      'comment': comment,
      'jobCategory': jobCategory,
      'verifiedJob': verifiedJob,
    });

    if (data['status'] != 'success') {
      throw Exception(data['message'] ?? 'Unable to submit review.');
    }

    return (data['message'] ?? 'Review submitted.').toString();
  }

  Future<String> createServiceRequest({
    required String customerName,
    required String whatsapp,
    required String area,
    required String category,
    required String description,
    required String urgency,
  }) async {
    final data = await postAction({
      'action': 'createRequest',
      'customerName': customerName,
      'whatsapp': whatsapp,
      'area': area,
      'category': category,
      'description': description,
      'urgency': urgency,
    });

    if (data['status'] != 'success') {
      throw Exception(data['message'] ?? 'Unable to submit request.');
    }

    return (data['message'] ?? 'Request submitted.').toString();
  }

  Future<String> submitProviderApplication({
    required String name,
    required String category,
    required String area,
    required String address,
    required String description,
    required String whatsapp,
    required String identityDetails,
    required String guarantorDetails,
  }) async {
    final data = await postAction({
      'action': 'submitApplication',
      'name': name,
      'category': category,
      'area': area,
      'address': address,
      'description': description,
      'whatsapp': whatsapp,
      'identityDetails': identityDetails,
      'guarantorDetails': guarantorDetails,
    });

    if (data['status'] != 'success') {
      throw Exception(data['message'] ?? 'Unable to submit application.');
    }

    return (data['message'] ?? 'Application submitted.').toString();
  }
}

/* =====================================================
   MAIN PAGE
   ===================================================== */

class FindHelpPage extends StatefulWidget {
  final String? webAppUrl;

  const FindHelpPage({super.key, this.webAppUrl});

  @override
  State<FindHelpPage> createState() => _FindHelpPageState();
}

class _FindHelpPageState extends State<FindHelpPage> {
  late final FindHelpApi _api;

  String _selectedArea = 'Ikorodu';
  String _selectedCategory = 'All';

  bool _loading = false;
  String? _error;
  List<FindHelpProvider> _providers = [];

  @override
  void initState() {
    super.initState();
    _api = FindHelpApi(baseUrl: widget.webAppUrl ?? kFindHelpWebAppUrl);
    _loadProviders();
  }

  Future<void> _loadProviders() async {
    if (mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }

    try {
      final items = await _api.getProviders(
        area: _selectedArea,
        category: _selectedCategory,
      );

      if (!mounted) return;

      setState(() {
        _providers = items;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  Future<void> _openWhatsApp(String url) async {
    final uri = Uri.tryParse(url);

    if (uri == null) {
      say(context, 'Invalid WhatsApp link.', error: true);
      return;
    }

    try {
      final ok = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );

      if (!ok) {
        await Clipboard.setData(ClipboardData(text: url));

        if (!mounted) return;

        say(context, 'Could not open WhatsApp. Link copied to clipboard.');
      }
    } catch (_) {
      await Clipboard.setData(ClipboardData(text: url));

      if (!mounted) return;

      say(context, 'WhatsApp link copied to clipboard.');
    }
  }

  Future<void> _copyShareText(String text) async {
    await Clipboard.setData(ClipboardData(text: text));

    if (!mounted) return;

    say(context, 'Trust card copied. Paste it in a WhatsApp group.');
  }

  Future<void> _openRequestHelpSheet() async {
    final result = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _RequestHelpSheet(
        api: _api,
        initialArea: _selectedArea,
      ),
    );

    if (result != null && mounted) {
      say(context, result);
    }
  }

  Future<void> _openProviderApplySheet() async {
    final result = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _ProviderApplySheet(
        api: _api,
        initialArea: _selectedArea,
      ),
    );

    if (result != null && mounted) {
      say(context, result);
    }
  }

  Future<void> _openReviewSheet(FindHelpProvider p) async {
    final result = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _ReviewSheet(
        api: _api,
        provider: p,
        defaultArea: p.area,
      ),
    );

    if (result != null && mounted) {
      say(context, result);
      _loadProviders();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kBg,
      appBar: AppBar(
        title: const Text('Graceway Find Help'),
        backgroundColor: kFindHelpGreen,
        foregroundColor: Colors.white,
        elevation: 0,
        actions: [
          IconButton(
            tooltip: 'Apply as Provider',
            icon: const Icon(Icons.person_add_alt_1),
            onPressed: _openProviderApplySheet,
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openRequestHelpSheet,
        backgroundColor: kFindHelpGreen,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.support_agent),
        label: const Text('I Need Help'),
      ),
      body: Column(
        children: [
          _buildFilterHeader(),
          Expanded(child: _buildBody()),
        ],
      ),
    );
  }

  Widget _buildFilterHeader() {
    return Container(
      color: kFindHelpGreen,
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(left: 4, bottom: 8),
            child: Text(
              'Select Area',
              style: TextStyle(
                color: Colors.white70,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: kAllowedAreas.map((area) {
              return _FilterPill(
                label: area,
                selected: _selectedArea == area,
                onTap: () {
                  if (_selectedArea == area) return;

                  setState(() => _selectedArea = area);
                  _loadProviders();
                },
              );
            }).toList(),
          ),
          const SizedBox(height: 12),
          const Padding(
            padding: EdgeInsets.only(left: 4, bottom: 8),
            child: Text(
              'Select Category',
              style: TextStyle(
                color: Colors.white70,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          SizedBox(
            height: 36,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: kCategories.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (_, i) {
                final cat = kCategories[i];

                return _FilterPill(
                  label: cat,
                  selected: _selectedCategory == cat,
                  compact: true,
                  onTap: () {
                    if (_selectedCategory == cat) return;

                    setState(() => _selectedCategory = cat);
                    _loadProviders();
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const Center(
        child: CircularProgressIndicator(color: kFindHelpGreen),
      );
    }

    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.wifi_off, size: 48, color: Colors.grey),
              const SizedBox(height: 12),
              Text(
                'Could not load providers.\n$_error',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.black54),
              ),
              const SizedBox(height: 16),
              ElevatedButton.icon(
                onPressed: _loadProviders,
                style: ElevatedButton.styleFrom(
                  backgroundColor: kFindHelpGreen,
                  foregroundColor: Colors.white,
                ),
                icon: const Icon(Icons.refresh),
                label: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }

    if (_providers.isEmpty) {
      return RefreshIndicator(
        onRefresh: _loadProviders,
        color: kFindHelpGreen,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: const [
            SizedBox(height: 120),
            Icon(Icons.search_off, size: 56, color: Colors.grey),
            SizedBox(height: 12),
            Center(
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: 32),
                child: Text(
                  'No approved providers listed here yet.\n'
                  'Try another category or tap "I Need Help".',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.black54),
                ),
              ),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _loadProviders,
      color: kFindHelpGreen,
      child: ListView.builder(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 96),
        itemCount: _providers.length,
        itemBuilder: (_, i) {
          final p = _providers[i];

          return _ProviderCard(
            provider: p,
            onWhatsApp: () => _openWhatsApp(p.whatsappLink),
            onShare: () => _copyShareText(p.shareText),
            onReview: () => _openReviewSheet(p),
          );
        },
      ),
    );
  }
}

/* =====================================================
   CUSTOM FILTER PILL
   ===================================================== */

class _FilterPill extends StatelessWidget {
  final String label;
  final bool selected;
  final bool compact;
  final VoidCallback onTap;

  const _FilterPill({
    required this.label,
    required this.selected,
    required this.onTap,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 12 : 14,
            vertical: compact ? 6 : 9,
          ),
          decoration: BoxDecoration(
            color: selected ? Colors.white : kFindHelpDarkGreen,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: selected ? Colors.white : Colors.white54,
              width: 1,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (selected) ...[
                const Icon(
                  Icons.check,
                  size: 15,
                  color: kFindHelpGreen,
                ),
                const SizedBox(width: 4),
              ],
              Text(
                label,
                style: TextStyle(
                  color: selected ? kFindHelpGreen : Colors.white,
                  fontWeight: FontWeight.w700,
                  fontSize: compact ? 12.5 : 13.5,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/* =====================================================
   PROVIDER CARD
   ===================================================== */

class _ProviderCard extends StatelessWidget {
  final FindHelpProvider provider;
  final VoidCallback onWhatsApp;
  final VoidCallback onShare;
  final VoidCallback onReview;

  const _ProviderCard({
    required this.provider,
    required this.onWhatsApp,
    required this.onShare,
    required this.onReview,
  });

  Color _trustColor() {
    if (provider.trustScore >= 80) return kFindHelpGreen;
    if (provider.trustScore >= 60) return const Color(0xFFF39C12);
    return const Color(0xFFE67E22);
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      elevation: 1,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    provider.name,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: kBlue,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: _trustColor().withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    'Trust ${provider.trustScore}/100',
                    style: TextStyle(
                      color: _trustColor(),
                      fontWeight: FontWeight.w700,
                      fontSize: 12,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              '${provider.category} · ${provider.area}',
              style: const TextStyle(
                color: Colors.black54,
                fontWeight: FontWeight.w600,
                fontSize: 13,
              ),
            ),
            if (provider.identityChecked)
              const Padding(
                padding: EdgeInsets.only(top: 6),
                child: Row(
                  children: [
                    Icon(
                      Icons.verified,
                      size: 16,
                      color: kFindHelpGreen,
                    ),
                    SizedBox(width: 4),
                    Text(
                      'Identity Checked',
                      style: TextStyle(
                        color: kFindHelpGreen,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            if (provider.description.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  provider.description,
                  style: const TextStyle(
                    fontSize: 13.5,
                    height: 1.35,
                  ),
                ),
              ),
            if (provider.address.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Row(
                  children: [
                    const Icon(
                      Icons.location_on_outlined,
                      size: 15,
                      color: Colors.grey,
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        provider.address,
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: Colors.black54,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 10),
            Row(
              children: [
                if (provider.reviewsCount > 0)
                  Text(
                    '⭐ ${provider.averageRating.toStringAsFixed(1)} '
                    '(${provider.reviewsCount} vouches)',
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  )
                else
                  const Text(
                    'No vouches yet',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: Colors.black45,
                    ),
                  ),
                if (provider.verifiedJobsCount > 0) ...[
                  const SizedBox(width: 10),
                  Text(
                    '· ${provider.verifiedJobsCount} verified jobs',
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: Colors.black54,
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ElevatedButton.icon(
                  onPressed: onWhatsApp,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF25D366),
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  icon: const Icon(Icons.chat, size: 18),
                  label: const Text('WhatsApp'),
                ),
                OutlinedButton.icon(
                  onPressed: onShare,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: kFindHelpGreen,
                    side: const BorderSide(color: kFindHelpGreen),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  icon: const Icon(Icons.share, size: 16),
                  label: const Text('Share'),
                ),
                OutlinedButton.icon(
                  onPressed: onReview,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: kBlue,
                    side: const BorderSide(
                      color: Color(0xFFB0BEC5),
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  icon: const Icon(
                    Icons.rate_review_outlined,
                    size: 16,
                  ),
                  label: const Text('Vouch'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/* =====================================================
   REQUEST HELP SHEET
   ===================================================== */

class _RequestHelpSheet extends StatefulWidget {
  final FindHelpApi api;
  final String initialArea;

  const _RequestHelpSheet({
    required this.api,
    required this.initialArea,
  });

  @override
  State<_RequestHelpSheet> createState() => _RequestHelpSheetState();
}

class _RequestHelpSheetState extends State<_RequestHelpSheet> {
  final _nameCtrl = TextEditingController();
  final _whatsappCtrl = TextEditingController();
  final _descCtrl = TextEditingController();

  String _area = 'Ikorodu';
  String _category = 'Plumber';
  String _urgency = 'Normal';
  bool _submitting = false;

  @override
  void initState() {
    super.initState();

    _area = kAllowedAreas.contains(widget.initialArea)
        ? widget.initialArea
        : 'Ikorodu';
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _whatsappCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final name = _nameCtrl.text.trim();
    final wa = _whatsappCtrl.text.trim();
    final desc = _descCtrl.text.trim();

    if (name.isEmpty || wa.isEmpty || desc.isEmpty) {
      say(context, 'Please fill all fields.', error: true);
      return;
    }

    setState(() => _submitting = true);

    try {
      final msg = await widget.api.createServiceRequest(
        customerName: name,
        whatsapp: wa,
        area: _area,
        category: _category,
        description: desc,
        urgency: _urgency,
      );

      if (!mounted) return;

      Navigator.of(context).pop(msg);
    } catch (e) {
      if (!mounted) return;

      setState(() => _submitting = false);
      say(context, '$e', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        16,
        16,
        16 + bottomInset,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'I Need Help',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: kBlue,
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'Tell us what you need. We will match you with a verified provider.',
              style: TextStyle(
                color: Colors.black54,
                fontSize: 13,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _nameCtrl,
              decoration: const InputDecoration(
                labelText: 'Your Name',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _whatsappCtrl,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(
                labelText: 'WhatsApp Number (e.g. 0803...)',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    value: _area,
                    decoration: const InputDecoration(
                      labelText: 'Area',
                      border: OutlineInputBorder(),
                    ),
                    items: kAllowedAreas
                        .map(
                          (a) => DropdownMenuItem(
                            value: a,
                            child: Text(a),
                          ),
                        )
                        .toList(),
                    onChanged: (v) {
                      if (v != null) {
                        setState(() => _area = v);
                      }
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: DropdownButtonFormField<String>(
                    value: _category,
                    decoration: const InputDecoration(
                      labelText: 'Category',
                      border: OutlineInputBorder(),
                    ),
                    items: kCategories
                        .where((c) => c != 'All')
                        .map(
                          (c) => DropdownMenuItem(
                            value: c,
                            child: Text(
                              c,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        )
                        .toList(),
                    onChanged: (v) {
                      if (v != null) {
                        setState(() => _category = v);
                      }
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _descCtrl,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Describe the job',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                const Text(
                  'Urgency: ',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: const Text('Normal'),
                  selected: _urgency == 'Normal',
                  onSelected: (_) {
                    setState(() => _urgency = 'Normal');
                  },
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: const Text('Emergency'),
                  selected: _urgency == 'Emergency',
                  onSelected: (_) {
                    setState(() => _urgency = 'Emergency');
                  },
                ),
              ],
            ),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _submitting ? null : _submit,
                style: ElevatedButton.styleFrom(
                  backgroundColor: kFindHelpGreen,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
                child: _submitting
                    ? const SizedBox(
                        height: 18,
                        width: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Text('Submit Request'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/* =====================================================
   REVIEW / VOUCH SHEET
   ===================================================== */

class _ReviewSheet extends StatefulWidget {
  final FindHelpApi api;
  final FindHelpProvider provider;
  final String defaultArea;

  const _ReviewSheet({
    required this.api,
    required this.provider,
    required this.defaultArea,
  });

  @override
  State<_ReviewSheet> createState() => _ReviewSheetState();
}

class _ReviewSheetState extends State<_ReviewSheet> {
  final _nameCtrl = TextEditingController();
  final _commentCtrl = TextEditingController();

  int _rating = 5;
  bool _verifiedJob = true;
  bool _submitting = false;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _commentCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final name = _nameCtrl.text.trim();

    if (name.isEmpty) {
      say(context, 'Please enter your name.', error: true);
      return;
    }

    setState(() => _submitting = true);

    try {
      final msg = await widget.api.submitReview(
        providerId: widget.provider.providerId,
        customerName: name,
        customerArea: widget.defaultArea,
        rating: _rating,
        comment: _commentCtrl.text.trim(),
        jobCategory: widget.provider.category,
        verifiedJob: _verifiedJob,
      );

      if (!mounted) return;

      Navigator.of(context).pop(msg);
    } catch (e) {
      if (!mounted) return;

      setState(() => _submitting = false);
      say(context, '$e', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        16,
        16,
        16 + bottomInset,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Vouch for ${widget.provider.name}',
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: kBlue,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _nameCtrl,
              decoration: const InputDecoration(
                labelText: 'Your Name',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 14),
            const Text(
              'Rating',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            Slider(
              value: _rating.toDouble(),
              min: 1,
              max: 5,
              divisions: 4,
              label: '$_rating / 5',
              activeColor: kFindHelpGreen,
              onChanged: (v) {
                setState(() => _rating = v.round());
              },
            ),
            Text(
              '$_rating star${_rating == 1 ? '' : 's'}',
              style: const TextStyle(color: Colors.black54),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _commentCtrl,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Short comment (optional)',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 6),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('I actually hired this provider'),
              value: _verifiedJob,
              activeColor: kFindHelpGreen,
              onChanged: (v) {
                setState(() => _verifiedJob = v);
              },
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _submitting ? null : _submit,
                style: ElevatedButton.styleFrom(
                  backgroundColor: kFindHelpGreen,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
                child: _submitting
                    ? const SizedBox(
                        height: 18,
                        width: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Text('Submit Vouch'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/* =====================================================
   PROVIDER APPLICATION SHEET
   ===================================================== */

class _ProviderApplySheet extends StatefulWidget {
  final FindHelpApi api;
  final String initialArea;

  const _ProviderApplySheet({
    required this.api,
    required this.initialArea,
  });

  @override
  State<_ProviderApplySheet> createState() =>
      _ProviderApplySheetState();
}

class _ProviderApplySheetState extends State<_ProviderApplySheet> {
  final _nameCtrl = TextEditingController();
  final _whatsappCtrl = TextEditingController();
  final _addressCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  final _identityCtrl = TextEditingController();
  final _guarantorCtrl = TextEditingController();

  String _area = 'Ikorodu';
  String _category = 'Plumber';
  bool _submitting = false;

  @override
  void initState() {
    super.initState();

    _area = kAllowedAreas.contains(widget.initialArea)
        ? widget.initialArea
        : 'Ikorodu';
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _whatsappCtrl.dispose();
    _addressCtrl.dispose();
    _descCtrl.dispose();
    _identityCtrl.dispose();
    _guarantorCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final name = _nameCtrl.text.trim();
    final wa = _whatsappCtrl.text.trim();
    final address = _addressCtrl.text.trim();
    final desc = _descCtrl.text.trim();
    final identity = _identityCtrl.text.trim();
    final guarantor = _guarantorCtrl.text.trim();

    if (name.isEmpty ||
        wa.isEmpty ||
        address.isEmpty ||
        desc.isEmpty ||
        identity.isEmpty) {
      say(context, 'Please fill all required fields.', error: true);
      return;
    }

    setState(() => _submitting = true);

    try {
      final msg = await widget.api.submitProviderApplication(
        name: name,
        category: _category,
        area: _area,
        address: address,
        description: desc,
        whatsapp: wa,
        identityDetails: identity,
        guarantorDetails: guarantor,
      );

      if (!mounted) return;

      Navigator.of(context).pop(msg);
    } catch (e) {
      if (!mounted) return;

      setState(() => _submitting = false);
      say(context, '$e', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        16,
        16,
        16 + bottomInset,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Apply as a Provider',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: kBlue,
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'Submit your details for verification. '
              'Approved providers appear in search.',
              style: TextStyle(
                color: Colors.black54,
                fontSize: 13,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _nameCtrl,
              decoration: const InputDecoration(
                labelText: 'Full Name / Business Name',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _whatsappCtrl,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(
                labelText: 'WhatsApp Number (e.g. 0803...)',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    value: _area,
                    decoration: const InputDecoration(
                      labelText: 'Area',
                      border: OutlineInputBorder(),
                    ),
                    items: kAllowedAreas
                        .map(
                          (a) => DropdownMenuItem(
                            value: a,
                            child: Text(a),
                          ),
                        )
                        .toList(),
                    onChanged: (v) {
                      if (v != null) {
                        setState(() => _area = v);
                      }
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: DropdownButtonFormField<String>(
                    value: _category,
                    decoration: const InputDecoration(
                      labelText: 'Category',
                      border: OutlineInputBorder(),
                    ),
                    items: kCategories
                        .where((c) => c != 'All')
                        .map(
                          (c) => DropdownMenuItem(
                            value: c,
                            child: Text(
                              c,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        )
                        .toList(),
                    onChanged: (v) {
                      if (v != null) {
                        setState(() => _category = v);
                      }
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _addressCtrl,
              decoration: const InputDecoration(
                labelText: 'Address / Service Area',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _descCtrl,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Services Offered',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _identityCtrl,
              decoration: const InputDecoration(
                labelText: 'Identity Details (NIN / ID type & number)',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _guarantorCtrl,
              decoration: const InputDecoration(
                labelText: 'Guarantor Details (Optional)',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _submitting ? null : _submit,
                style: ElevatedButton.styleFrom(
                  backgroundColor: kFindHelpGreen,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
                child: _submitting
                    ? const SizedBox(
                        height: 18,
                        width: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Text('Submit Application'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
