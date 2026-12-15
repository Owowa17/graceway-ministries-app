import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';

import 'helpers.dart';

// ============================================================
// GRACEWAY LIFE CONNECT - FIND HELP PAGE
// ============================================================

class FindHelpPage extends StatefulWidget {
  const FindHelpPage({super.key});

  @override
  State<FindHelpPage> createState() => _FindHelpPageState();
}

class _FindHelpPageState extends State<FindHelpPage> {
  final _formKey = GlobalKey<FormState>();

  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _contactController = TextEditingController();
  final TextEditingController _detailsController = TextEditingController();

  static const Color _blue = Color(0xFF14307A);
  static const Color _gold = Color(0xFFC9A24B);
  static const Color _background = Color(0xFFF7F8FC);

  static const String _emergencyNumber = '112';
  static const String _pastoralPhone = '08120174348';

  final List<Map<String, dynamic>> _categories = const [
    {
      'name': 'Jobs & Employment',
      'icon': Icons.work_outline,
      'description': 'Find jobs and career opportunities.',
    },
    {
      'name': 'Education & Scholarships',
      'icon': Icons.school_outlined,
      'description': 'Find educational support and scholarships.',
    },
    {
      'name': 'Business & Funding',
      'icon': Icons.business_center_outlined,
      'description': 'Business opportunities and funding support.',
    },
    {
      'name': 'Professional Services',
      'icon': Icons.handyman_outlined,
      'description': 'Find trusted professionals and service providers.',
    },
    {
      'name': 'Financial & Community Support',
      'icon': Icons.volunteer_activism_outlined,
      'description': 'Request community assistance.',
    },
    {
      'name': 'Mentorship & Skills',
      'icon': Icons.lightbulb_outline,
      'description': 'Find mentors and learn useful skills.',
    },
    {
      'name': 'Other',
      'icon': Icons.more_horiz,
      'description': 'Tell us what you need.',
    },
  ];

  String _selectedCategory = 'Jobs & Employment';
  bool _urgent = false;
  bool _submitting = false;

  @override
  void dispose() {
    _nameController.dispose();
    _contactController.dispose();
    _detailsController.dispose();
    super.dispose();
  }

  // ============================================================
  // 302-REDIRECT-SAFE POST TO GOOGLE APPS SCRIPT
  // ============================================================

  Future<Map<String, dynamic>> _postHelpToScript(
    Map<String, String> body,
  ) async {
    final client = http.Client();

    try {
      final request = http.Request('POST', Uri.parse(kScriptUrl));
      request.followRedirects = false;
      request.bodyFields = body;

      final streamedResponse = await client
          .send(request)
          .timeout(const Duration(seconds: 45));

      http.Response finalResponse;

      if (streamedResponse.statusCode == 302) {
        final redirectUrl = streamedResponse.headers['location'];

        if (redirectUrl == null || redirectUrl.isEmpty) {
          return {
            'status': 'error',
            'message': 'Server redirect missing. Please try again.',
          };
        }

        finalResponse = await http
            .get(Uri.parse(redirectUrl))
            .timeout(const Duration(seconds: 45));
      } else if (streamedResponse.statusCode == 200) {
        finalResponse = await http.Response.fromStream(streamedResponse);
      } else {
        return {
          'status': 'error',
          'message': 'Server error (${streamedResponse.statusCode}).',
        };
      }

      final text = finalResponse.body.trim();

      if (text.isEmpty) {
        return {
          'status': 'error',
          'message': 'Empty response from server. Please try again.',
        };
      }

      final decoded = jsonDecode(text);

      if (decoded is Map) {
        return Map<String, dynamic>.from(decoded);
      }

      return {
        'status': 'error',
        'message': 'Unexpected response from server.',
      };
    } catch (e) {
      return {
        'status': 'error',
        'message':
            'Unable to submit your request. Check your internet connection and try again.',
      };
    } finally {
      client.close();
    }
  }

  // ============================================================
  // MESSAGES & DIALOGS
  // ============================================================

  void _showMessage(String message, {bool error = false}) {
    if (!mounted) return;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: error ? Colors.red.shade700 : _blue,
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  Future<void> _submitRequest() async {
    if (_submitting) return;

    final form = _formKey.currentState;
    if (form == null || !form.validate()) return;

    FocusScope.of(context).unfocus();
    setState(() => _submitting = true);

    try {
      final response = await _postHelpToScript({
        'type': 'help',
        'name': _nameController.text.trim(),
        'contact': _contactController.text.trim(),
        'need': _selectedCategory,
        'details': _detailsController.text.trim(),
        'urgent': _urgent.toString(),
      });

      if (!mounted) return;

      final status = response['status']?.toString().toLowerCase();
      final success = status == 'success' || response['ok'] == true;

      if (success) {
        _nameController.clear();
        _contactController.clear();
        _detailsController.clear();

        setState(() {
          _selectedCategory = 'Jobs & Employment';
          _urgent = false;
        });

        _showSuccessDialog();
      } else {
        final message = response['message']?.toString() ??
            response['error']?.toString() ??
            'Your request could not be submitted. Please try again.';

        _showMessage(message, error: true);
      }
    } finally {
      if (mounted) {
        setState(() => _submitting = false);
      }
    }
  }

  void _showSuccessDialog() {
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const CircleAvatar(
                radius: 35,
                backgroundColor: Color(0xFFE7F5EC),
                child: Icon(
                  Icons.check_circle,
                  color: Colors.green,
                  size: 45,
                ),
              ),
              const SizedBox(height: 18),
              const Text(
                'Request Submitted!',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 21,
                  fontWeight: FontWeight.bold,
                  color: _blue,
                ),
              ),
              const SizedBox(height: 10),
              const Text(
                'Your request has been received. Our team can review it and follow up using the contact details you provided.',
                textAlign: TextAlign.center,
                style: TextStyle(height: 1.5),
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _blue,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 13),
                  ),
                  onPressed: () => Navigator.pop(dialogContext),
                  child: const Text('Continue'),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  // ============================================================
  // EMERGENCY / PASTORAL HELP ACTIONS
  // ============================================================

  Future<void> _callNumber(String number) async {
    final uri = Uri(scheme: 'tel', path: number);

    try {
      final opened = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );

      if (!opened && mounted) {
        await Clipboard.setData(ClipboardData(text: number));
        _showMessage('Could not open dialer. Number copied: $number');
      }
    } catch (_) {
      await Clipboard.setData(ClipboardData(text: number));
      if (mounted) {
        _showMessage('Could not open dialer. Number copied: $number');
      }
    }
  }

  Future<void> _openWhatsApp() async {
    final digits = _pastoralPhone.replaceAll(RegExp(r'\D'), '');
    final waNumber = digits.startsWith('0')
        ? '234${digits.substring(1)}'
        : digits;

    final uri = Uri.parse(
      'https://wa.me/$waNumber?text=${Uri.encodeComponent("Hello, I need pastoral care and support.")}',
    );

    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      if (mounted) {
        _showMessage('Could not open WhatsApp. Please try calling instead.');
      }
    }
  }

  // ============================================================
  // UI BUILD
  // ============================================================

  InputDecoration _inputDecoration({
    required String label,
    required String hint,
    required IconData icon,
  }) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      prefixIcon: Icon(icon, color: _blue),
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(
        horizontal: 15,
        vertical: 16,
      ),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(13),
        borderSide: const BorderSide(color: Color(0xFFE2E6EF)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(13),
        borderSide: const BorderSide(color: Color(0xFFE2E6EF)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(13),
        borderSide: const BorderSide(color: _blue, width: 1.5),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _background,
      appBar: AppBar(
        backgroundColor: _blue,
        foregroundColor: Colors.white,
        elevation: 0,
        title: const Text(
          'Find Help',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildHero(),
              const SizedBox(height: 18),
              _buildUrgentHelpCard(),
              const SizedBox(height: 22),
              _buildCategories(),
              const SizedBox(height: 24),
              _buildRequestForm(),
              const SizedBox(height: 20),
              _buildPrivacyNotice(),
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHero() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [_blue, Color(0xFF274A9A)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.volunteer_activism_outlined,
            color: _gold,
            size: 38,
          ),
          const SizedBox(height: 14),
          const Text(
            'You don’t have to face everything alone.',
            style: TextStyle(
              color: Colors.white,
              fontSize: 22,
              fontWeight: FontWeight.bold,
              height: 1.3,
            ),
          ),
          const SizedBox(height: 9),
          Text(
            'Tell us what you need. Graceway Life Connect helps you submit your request so it can be reviewed and directed towards appropriate support.',
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.9),
              height: 1.5,
              fontSize: 13,
            ),
          ),
          const SizedBox(height: 13),
          const Text(
            'Healing for the broken. Grace for the journey.',
            style: TextStyle(
              color: _gold,
              fontWeight: FontWeight.w600,
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildUrgentHelpCard() {
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF1F1),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFF3C6C6)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.health_and_safety_outlined, color: Color(0xFFB3261E)),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Need urgent help or prayer right now?',
                  style: TextStyle(
                    color: Color(0xFFB3261E),
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          const Text(
            'If you or someone near you is in immediate danger, call emergency services. For urgent pastoral care, reach out directly below.',
            style: TextStyle(fontSize: 12, height: 1.4, color: Colors.black87),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFB3261E),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 11),
                  ),
                  onPressed: () => _callNumber(_emergencyNumber),
                  icon: const Icon(Icons.call, size: 18),
                  label: const Text(
                    'Call $_emergencyNumber',
                    style: TextStyle(fontSize: 13),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: _blue,
                    side: const BorderSide(color: _blue),
                    padding: const EdgeInsets.symmetric(vertical: 11),
                  ),
                  onPressed: () => _callNumber(_pastoralPhone),
                  icon: const Icon(Icons.support_agent, size: 18),
                  label: const Text('Pastoral', style: TextStyle(fontSize: 13)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: const Color(0xFF1E7E34),
                side: const BorderSide(color: Color(0xFF1E7E34)),
                padding: const EdgeInsets.symmetric(vertical: 11),
              ),
              onPressed: _openWhatsApp,
              icon: const Icon(Icons.chat_outlined, size: 18),
              label: const Text(
                'Message pastoral care on WhatsApp',
                style: TextStyle(fontSize: 13),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCategories() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'What kind of help do you need?',
          style: TextStyle(
            color: _blue,
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 5),
        const Text(
          'Choose the category that best describes your request.',
          style: TextStyle(color: Colors.black54, fontSize: 13),
        ),
        const SizedBox(height: 14),
        ..._categories.map((category) {
          final name = category['name'] as String;
          final selected = _selectedCategory == name;

          return Padding(
            padding: const EdgeInsets.only(bottom: 9),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: _submitting
                    ? null
                    : () {
                        setState(() => _selectedCategory = name);
                      },
                child: Container(
                  padding: const EdgeInsets.all(13),
                  decoration: BoxDecoration(
                    color: selected ? const Color(0xFFEAF0FF) : Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: selected ? _blue : const Color(0xFFE5E8EF),
                      width: selected ? 1.5 : 1,
                    ),
                  ),
                  child: Row(
                    children: [
                      CircleAvatar(
                        backgroundColor:
                            selected ? _blue : const Color(0xFFF0F2F7),
                        child: Icon(
                          category['icon'] as IconData,
                          color: selected ? Colors.white : _blue,
                          size: 21,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              name,
                              style: TextStyle(
                                color: _blue,
                                fontWeight: selected
                                    ? FontWeight.bold
                                    : FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              category['description'] as String,
                              style: const TextStyle(
                                fontSize: 11,
                                color: Colors.black54,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Icon(
                        selected
                            ? Icons.radio_button_checked
                            : Icons.radio_button_off,
                        color: selected ? _blue : Colors.grey,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        }),
      ],
    );
  }

  Widget _buildRequestForm() {
    return Container(
      padding: const EdgeInsets.all(17),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE7EAF1)),
      ),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Tell us what you need',
              style: TextStyle(
                color: _blue,
                fontSize: 19,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'Provide accurate information so your request can be understood.',
              style: TextStyle(color: Colors.black54, fontSize: 12),
            ),
            const SizedBox(height: 20),

            TextFormField(
              controller: _nameController,
              textCapitalization: TextCapitalization.words,
              decoration: _inputDecoration(
                label: 'Your name',
                hint: 'Enter your full name',
                icon: Icons.person_outline,
              ),
              validator: (value) {
                if (value == null || value.trim().isEmpty) {
                  return 'Please enter your name.';
                }
                return null;
              },
            ),

            const SizedBox(height: 15),

            TextFormField(
              controller: _contactController,
              keyboardType: TextInputType.text,
              decoration: _inputDecoration(
                label: 'Phone number or email',
                hint: 'How can we contact you?',
                icon: Icons.contact_phone_outlined,
              ),
              validator: (value) {
                if (value == null || value.trim().isEmpty) {
                  return 'Please provide a contact detail.';
                }
                if (value.trim().length < 5) {
                  return 'Please enter a valid contact detail.';
                }
                return null;
              },
            ),

            const SizedBox(height: 15),

            TextFormField(
              controller: _detailsController,
              maxLines: 5,
              minLines: 4,
              maxLength: 1500,
              textCapitalization: TextCapitalization.sentences,
              decoration: _inputDecoration(
                label: 'Describe your request',
                hint:
                    'Explain what you need, your location if relevant, and how someone could help...',
                icon: Icons.edit_note,
              ),
              validator: (value) {
                if (value == null || value.trim().length < 15) {
                  return 'Please provide at least 15 characters.';
                }
                return null;
              },
            ),

            const SizedBox(height: 8),

            Container(
              decoration: BoxDecoration(
                color: const Color(0xFFFFF8E9),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFEAD8A9)),
              ),
              child: CheckboxListTile(
                value: _urgent,
                activeColor: _blue,
                onChanged: _submitting
                    ? null
                    : (value) {
                        setState(() => _urgent = value ?? false);
                      },
                controlAffinity: ListTileControlAffinity.leading,
                title: const Text(
                  'This request is urgent',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                    color: _blue,
                  ),
                ),
                subtitle: const Text(
                  'Select this only when the matter requires prompt attention.',
                  style: TextStyle(fontSize: 11),
                ),
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              ),
            ),

            const SizedBox(height: 20),

            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _submitting ? null : _submitRequest,
                icon: _submitting
                    ? const SizedBox(
                        height: 19,
                        width: 19,
                        child: CircularProgressIndicator(
                          color: Colors.white,
                          strokeWidth: 2,
                        ),
                      )
                    : const Icon(Icons.send_rounded),
                label: Text(
                  _submitting ? 'Submitting request...' : 'Submit My Request',
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: _blue,
                  foregroundColor: Colors.white,
                  disabledBackgroundColor: Colors.blueGrey,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(13),
                  ),
                  textStyle: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPrivacyNotice() {
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: const Color(0xFFEAF0FF),
        borderRadius: BorderRadius.circular(14),
      ),
      child: const Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.shield_outlined, color: _blue, size: 25),
          SizedBox(width: 11),
          Expanded(
            child: Text(
              'Your contact details should only be accessible to authorised team members handling your request. Do not include passwords, bank PINs or other sensitive information. Graceway is not an emergency response service.',
              style: TextStyle(
                color: _blue,
                fontSize: 11,
                height: 1.5,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
