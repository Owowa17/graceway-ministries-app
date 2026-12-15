import 'dart:convert'; // ✅ ADDED: Required for jsonDecode
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';

// ============================================================
// CONSTANTS
// ============================================================

const Color kBlue = Color(0xFF14307A);
const Color kGold = Color(0xFFC9A24B);
const Color kBg = Color(0xFFF7F8FC);
const Color kRed = Color(0xFFB3261E);

const String kScriptUrl =
    'const String kScriptUrl =
    'https://script.google.com/macros/s/AKfycbzOG0G3IHhjpGTLX_-yj73Q70Kc2N-186yxVoo7nGpjWPUCcSFY3HqeLV7sBJZrLOkx/exec';';

const String kEmergencyNumber = '112';
const String kPastoralPhone = '08120174348';

final String pastoralDial =
    kPastoralPhone.replaceAll(RegExp(r'[^0-9+]'), '');

final String pastoralWhatsApp = _toWhatsApp(pastoralDial);

String _toWhatsApp(String number) {
  final digits = number.replaceAll(RegExp(r'\D'), '');

  if (digits.isEmpty) return '';
  if (digits.startsWith('234')) return digits;
  if (digits.startsWith('0')) {
    return '234${digits.substring(1)}';
  }

  return digits;
}

// ============================================================
// GENERAL HELPERS
// ============================================================

void say(BuildContext context, String message) {
  if (!context.mounted) return;

  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text(message)),
  );
}

// ✅ FIXED: Now checks the JSON response from Google Apps Script
Future<bool> postToScript(Map<String, String> body) async {
  try {
    final response = await http
        .post(
          Uri.parse(kScriptUrl),
          body: body,
        )
        .timeout(const Duration(seconds: 20));

    // 1. Check HTTP status first
    if (response.statusCode < 200 || response.statusCode >= 400) {
      return false;
    }

    // 2. Parse the JSON response from Apps Script
    try {
      final data = jsonDecode(response.body);
      // Return true ONLY if the script explicitly says "success"
      return data['status'] == 'success';
    } catch (_) {
      // If it's not valid JSON (e.g., an HTML error page from Google), it's a failure
      return false;
    }
  } catch (_) {
    return false;
  }
}

Future<bool> openUri(Uri uri) async {
  try {
    return await launchUrl(
      uri,
      mode: LaunchMode.externalApplication,
    );
  } catch (_) {
    return false;
  }
}

Future<void> callNumber(
  BuildContext context,
  String number,
) async {
  final opened = await openUri(
    Uri(scheme: 'tel', path: number),
  );

  if (opened) return;

  await Clipboard.setData(
    ClipboardData(text: number),
  );

  if (context.mounted) {
    say(context, 'Could not open the dialer. Number copied: $number');
  }
}

// ============================================================
// URGENT HELP SHEET
// ============================================================

void showUrgentHelp(BuildContext context) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    builder: (sheetContext) {
      return SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Urgent help',
                style: TextStyle(
                  color: kRed,
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'If you or someone near you is in immediate danger, '
                'call the emergency line now.',
                style: TextStyle(
                  fontSize: 15,
                  height: 1.45,
                ),
              ),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: kRed,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  onPressed: () =>
                      callNumber(sheetContext, kEmergencyNumber),
                  icon: const Icon(Icons.call),
                  label: const Text(
                    'Call emergency: $kEmergencyNumber',
                  ),
                ),
              ),
              if (pastoralDial.isNotEmpty) ...[
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: () =>
                        callNumber(sheetContext, pastoralDial),
                    icon: const Icon(Icons.support_agent),
                    label: const Text('Call pastoral care'),
                  ),
                ),
              ],
              if (pastoralWhatsApp.isNotEmpty) ...[
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: () => openUri(
                      Uri.parse(
                        'https://wa.me/$pastoralWhatsApp'
                        '?text=Hello%2C%20I%20need%20pastoral%20care.',
                      ),
                    ),
                    icon: const Icon(Icons.chat_outlined),
                    label: const Text('Message us on WhatsApp'),
                  ),
                ),
              ],
              const SizedBox(height: 8),
              const Text(
                'This app is not monitored around the clock. '
                'For immediate danger, contact emergency services.',
                style: TextStyle(
                  fontSize: 12,
                  color: Colors.black54,
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}

// ============================================================
// REUSABLE SECTION CARD
// ============================================================

class SectionCard extends StatelessWidget {
  final String title;
  final Widget child;

  const SectionCard({
    super.key,
    required this.title,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      color: Colors.white,
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 14),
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
              title,
              style: const TextStyle(
                color: kBlue,
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            child,
          ],
        ),
      ),
    );
  }
}
