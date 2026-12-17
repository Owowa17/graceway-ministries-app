import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

// =====================================================
// GRACEWAY & HEALING MINISTRIES - SHARED CONFIGURATION
//
// SECURITY NOTE:
// kScriptUrl is compiled into every APK and is publicly
// extractable. All abuse protection (rate limiting, auth,
// schema validation) MUST live server-side. See
// worker/README.md and the Apps Script doPost() handler.
//
// The Apps Script deployment MUST verify a shared secret on
// every request. Do NOT add an unauthenticated read path
// (e.g. action=list) — anyone with the URL can dump your sheet.
// =====================================================

const String kScriptUrl =
    'https://script.google.com/macros/s/AKfycbzOG0G3IHhjpGTLX_-yj73Q70Kc2N-186yxVoo7nGpjWPUCcSFY3HqeLV7sBJZrLOkx/exec';

const Color kBlue = Color(0xFF14307A);
const Color kGold = Color(0xFFC9A24B);
const Color kBg = Color(0xFFF7F8FC);
const Color kRed = Color(0xFFB3261E);
const Color kGreen = Color(0xFF1B7F3B);

// =====================================================
// GOOGLE APPS SCRIPT POST HELPER
//
// Sends form-urlencoded. The Apps Script doPost(e) MUST read
// values from e.parameter (not e.postData.contents JSON).
// If you switch to JSON encoding, change Content-Type to
// application/json and update the Apps Script parser.
// =====================================================

Future<Map<String, dynamic>> postToScript(
  Map<String, dynamic> body, {
  Duration timeout = const Duration(seconds: 20),
  int maxAttempts = 2,
}) async {
  Exception? lastError;

  for (var attempt = 1; attempt <= maxAttempts; attempt++) {
    try {
      final uri = Uri.parse(kScriptUrl);

      final stringBody = body.map(
        (key, value) => MapEntry(key, value?.toString() ?? ''),
      );

      final response = await http
          .post(
            uri,
            headers: const {
              'Content-Type': 'application/x-www-form-urlencoded',
              'Accept': 'application/json',
            },
            body: stringBody,
          )
          .timeout(timeout);

      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw Exception('Server returned HTTP ${response.statusCode}');
      }

      final responseBody = response.body.trim();

      if (responseBody.isEmpty) {
        throw Exception('The server returned an empty response.');
      }

      Map<String, dynamic> decoded;
      try {
        final raw = jsonDecode(responseBody);
        if (raw is! Map) {
          throw const FormatException('not a JSON object');
        }
        decoded = Map<String, dynamic>.from(raw);
      } on FormatException catch (e) {
        final preview = responseBody.length > 200
            ? '${responseBody.substring(0, 200)}…'
            : responseBody;
        throw Exception('Invalid server response: $e — $preview');
      }

      return decoded;
    } catch (e) {
      lastError = e is Exception ? e : Exception(e.toString());
      if (attempt < maxAttempts) {
        await Future<void>.delayed(const Duration(seconds: 1));
      }
    }
  }

  throw Exception('Graceway server error: $lastError');
}

// =====================================================
// USER-FACING MESSAGE HELPER
// =====================================================

void say(
  BuildContext context,
  String message, {
  bool error = false,
  bool success = false,
}) {
  final messenger = ScaffoldMessenger.of(context);
  messenger.clearSnackBars();
  messenger.showSnackBar(
    SnackBar(
      content: Text(message),
      backgroundColor: error ? kRed : (success ? kGreen : kBlue),
      behavior: SnackBarBehavior.floating,
    ),
  );
}

// =====================================================
// URGENT HELP NOTICE
// =====================================================

void showUrgentHelp(BuildContext context) {
  showDialog<void>(
    context: context,
    builder: (dialogContext) {
      return AlertDialog(
        title: const Text('Urgent Support'),
        content: const Text(
          'If you are in immediate danger or facing a medical '
          'or mental health emergency, contact your local '
          'emergency services or visit the nearest hospital. '
          'Graceway support messages are not monitored 24/7.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('I Understand'),
          ),
        ],
      );
    },
  );
}

// =====================================================
// REUSABLE SECTION CARD
// =====================================================

class SectionCard extends StatelessWidget {
  final String title;
  final Widget child;
  final Widget? trailing;
  final EdgeInsetsGeometry margin;

  const SectionCard({
    super.key,
    required this.title,
    required this.child,
    this.trailing,
    this.margin = const EdgeInsets.symmetric(vertical: 8),
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      color: Colors.white,
      elevation: 1,
      margin: margin,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                      color: kBlue,
                    ),
                  ),
                ),
                if (trailing != null) trailing!,
              ],
            ),
            const SizedBox(height: 12),
            child,
          ],
        ),
      ),
    );
  }
}
