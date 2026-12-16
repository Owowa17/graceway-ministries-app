import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

// =====================================================
// GRACEWAY & HEALING MINISTRIES - SHARED CONFIGURATION
// =====================================================

const String kScriptUrl =
    'https://script.google.com/macros/s/AKfycbzOG0G3IHhjpGTLX_-yj73Q70Kc2N-186yxVoo7nGpjWPUCcSFY3HqeLV7sBJZrLOkx/exec';

const Color kBlue = Color(0xFF14307A);
const Color kGold = Color(0xFFC9A24B);
const Color kBg = Color(0xFFF7F8FC);
const Color kRed = Color(0xFFB3261E);

// =====================================================
// GOOGLE APPS SCRIPT POST HELPER
// =====================================================

Future<Map<String, dynamic>> postToScript(
  Map<String, dynamic> body,
) async {
  try {
    final uri = Uri.parse(kScriptUrl);

    final stringBody = body.map(
      (key, value) => MapEntry(key, value?.toString() ?? ''),
    );

    final response = await http
        .post(
          uri,
          headers: {
            'Content-Type': 'application/x-www-form-urlencoded',
          },
          body: stringBody,
        )
        .timeout(const Duration(seconds: 45));

    if (response.statusCode < 200 || response.statusCode >= 400) {
      throw Exception(
        'Server returned HTTP ${response.statusCode}',
      );
    }

    final responseBody = response.body.trim();

    if (responseBody.isEmpty) {
      throw Exception('The server returned an empty response.');
    }

    final decoded = jsonDecode(responseBody);

    if (decoded is! Map) {
      throw Exception('Invalid server response format.');
    }

    return Map<String, dynamic>.from(decoded);
  } catch (e) {
    throw Exception('Graceway server error: $e');
  }
}

// =====================================================
// USER-FACING MESSAGE HELPER
// =====================================================

void say(
  BuildContext context,
  String message, {
  bool error = false,
}) {
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(message),
      backgroundColor: error ? kRed : kBlue,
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

  const SectionCard({
    super.key,
    required this.title,
    required this.child,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      color: Colors.white,
      elevation: 1,
      margin: const EdgeInsets.symmetric(vertical: 8),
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
