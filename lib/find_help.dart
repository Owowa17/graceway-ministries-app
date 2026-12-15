import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';

/* =====================================================
   CONFIG
   Replace with your deployed Google Apps Script Web App /exec URL
   ===================================================== */
const String kFindHelpWebAppUrl =
    'https://script.google.com/macros/s/REPLACE_WITH_YOUR_DEPLOYMENT_ID/exec';

const List<String> kAllowedAreas = ['Ikorodu', 'Ikoyi', 'Apapa'];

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
];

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

    final res = await http.get(uri).timeout(const Duration(seconds: 20));

    if (res.statusCode != 200) {
      throw Exception('Server error (${res.statusCode})');
    }

    final data = jsonDecode(res.body) as Map<String, dynamic>;

    if (data['status'] != 'success') {
      throw Exception(data['message'] ?? 'Unable to load providers.');
    }

    final items = data['items'] as List<dynamic>? ?? [];
    return items
        .map((e) => FindHelpProvider.fromJson(e as Map<String, dynamic>))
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
        .timeout(const Duration(seconds: 20));

    if (res.statusCode != 200) {
      throw Exception('Server error (${res.statusCode})');
    }

    return jsonDecode(res.body) as Map<String, dynamic>;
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
    _api = FindHelpApi(baseUrl: widget.webAppUrl);
    _loadProviders();
  }

  Future<void> _loadProviders() async {
    setState(() {
      _loading = true;
      _error = null;
    });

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
      _showSnack('Invalid WhatsApp link.');
      return;
    }
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok) {
      _showSnack('Could not open WhatsApp.');
    }
  }

  Future<void> _copyShareText(String text) async {
    await Clipboard.setData(ClipboardData(text: text));
    _showSnack('Trust card copied. Paste it in a WhatsApp group.');
  }

  void _showSnack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(msg)));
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
    if (result != null) _showSnack(result);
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
    if (result != null) {
      _showSnack(result);
      _loadProviders();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F7FA),
      appBar: AppBar(
        title: const Text('Graceway Find Help'),
        backgroundColor: const Color(0xFF0F7B3F),
        foregroundColor: Colors.white,
        elevation: 0,
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openRequestHelpSheet,
        backgroundColor: const Color(0xFF0F7B3F),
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
      color: const Color(0xFF0F7B3F),
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(left: 4, bottom: 6),
            child: Text(
              'Select Area',
              style: TextStyle(
                color: Colors.white70,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Row(
            children: kAllowedAreas.map((area) {
              final selected = _selectedArea == area;
              return Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  label: Text(area),
                  selected: selected,
                  onSelected: (_) {
                    if (_selectedArea == area) return;
                    setState(() => _selectedArea = area);
                    _loadProviders();
                  },
                  selectedColor: Colors.white,
                  backgroundColor: Colors.white.withOpacity(0.18),
                  labelStyle: TextStyle(
                    color: selected ? const Color(0xFF0F7B3F) : Colors.white,
                    fontWeight: FontWeight.w600,
                  ),
                  side: BorderSide.none,
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 36,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: kCategories.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (_, i) {
                final cat = kCategories[i];
                final selected = _selectedCategory == cat;
                return ChoiceChip(
                  label: Text(cat),
                  selected: selected,
                  onSelected: (_) {
                    if (_selectedCategory == cat) return;
                    setState(() => _selectedCategory = cat);
                    _loadProviders();
                  },
                  selectedColor: Colors.white,
                  backgroundColor: Colors.white.withOpacity(0.14),
                  labelStyle: TextStyle(
                    color: selected ? const Color(0xFF0F7B3F) : Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                  side: BorderSide.none,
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
      return const Center(child: CircularProgressIndicator());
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
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: const [
            SizedBox(height: 120),
            Icon(Icons.search_off, size: 56, color: Colors.grey),
            SizedBox(height: 12),
            Center(
              child: Text(
                'No approved providers listed here yet.\nTry another category or tap "I Need Help".',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.black54),
              ),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _loadProviders,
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
    if (provider.trustScore >= 80) return const Color(0xFF0F7B3F);
    if (provider.trustScore >= 60) return const Color(0xFFF39C12);
    return const Color(0xFFE67E22);
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      elevation: 1,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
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
                    ),
                  ),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: _trustColor().withOpacity(0.12),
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
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Row(
                  children: const [
                    Icon(Icons.verified, size: 16, color: Color(0xFF0F7B3F)),
                    SizedBox(width: 4),
                    Text(
                      'Identity Checked',
                      style: TextStyle(
                        color: Color(0xFF0F7B3F),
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
                  style: const TextStyle(fontSize: 13.5, height: 1.35),
                ),
              ),
            if (provider.address.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Row(
                  children: [
                    const Icon(Icons.location_on_outlined,
                        size: 15, color: Colors.grey),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        provider.address,
                        style: const TextStyle(
                            fontSize: 12.5, color: Colors.black54),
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
                    style: TextStyle(fontSize: 12.5, color: Colors.black45),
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
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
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
                ),
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  onPressed: onShare,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFF0F7B3F),
                    side: const BorderSide(color: Color(0xFF0F7B3F)),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                  ),
                  icon: const Icon(Icons.share, size: 16),
                  label: const Text('Share'),
                ),
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  onPressed: onReview,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFF34495E),
                    side: const BorderSide(color: Color(0xFFB0BEC5)),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                  ),
                  icon: const Icon(Icons.rate_review_outlined, size: 16),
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
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please fill all fields.')),
      );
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
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + bottomInset),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'I Need Help',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 4),
            const Text(
              'Tell us what you need. We will match you with a verified provider.',
              style: TextStyle(color: Colors.black54, fontSize: 13),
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
                        .map((a) => DropdownMenuItem(
                              value: a,
                              child: Text(a),
                            ))
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setState(() => _area = v);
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
                        .map((c) => DropdownMenuItem(
                              value: c,
                              child: Text(c, overflow: TextOverflow.ellipsis),
                            ))
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setState(() => _category = v);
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
                const Text('Urgency: ',
                    style: TextStyle(fontWeight: FontWeight.w600)),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: const Text('Normal'),
                  selected: _urgency == 'Normal',
                  onSelected: (_) => setState(() => _urgency = 'Normal'),
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: const Text('Emergency'),
                  selected: _urgency == 'Emergency',
                  onSelected: (_) => setState(() => _urgency = 'Emergency'),
                ),
              ],
            ),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _submitting ? null : _submit,
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF0F7B3F),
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
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter your name.')),
      );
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
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + bottomInset),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Vouch for ${widget.provider.name}',
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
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
              activeColor: const Color(0xFF0F7B3F),
              onChanged: (v) => setState(() => _rating = v.round()),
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
              activeColor: const Color(0xFF0F7B3F),
              onChanged: (v) => setState(() => _verifiedJob = v),
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _submitting ? null : _submit,
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF0F7B3F),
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
