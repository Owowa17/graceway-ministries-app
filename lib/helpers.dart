
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

// ============================================================
// GRACEWAY & HEALING MINISTRIES
// SHARED APP HELPERS
// ============================================================

// ============================================================
// APP COLOURS
// ============================================================

const Color kBlue = Color(0xFF14307A);
const Color kGold = Color(0xFFC9A24B);
const Color kBg = Color(0xFFF7F8FC);
const Color kRed = Color(0xFFB3261E);
const Color kGreen = Color(0xFF0F7B3F);

// ============================================================
// GOOGLE APPS SCRIPT CONFIGURATION
// ============================================================

// Original Apps Script deployment URL recovered from
// the repository's previous working commit.
//
// Used by Daily Grace, prayers, community and Find Help.
// This is NOT the Graceway Live API.

const String kScriptUrl =
    'https://script.google.com/macros/s/AKfycbzOG0G3IHhjpGTLX_-yj73Q70Kc2N-186yxVoo7nGpjWPUCcSFY3HqeLV7sBJZrLOkx/exec';

// ============================================================
// SHARED APPS SCRIPT POST REQUEST
// ============================================================

Future<Map<String, dynamic>> postToScript(
  Map<String, dynamic> body, {
  Duration timeout = const Duration(seconds: 20),
  int maxAttempts = 2,
}) async {
  if (maxAttempts < 1 || maxAttempts > 5) {
    throw ArgumentError('maxAttempts must be between 1 and 5.');
  }

  if (timeout <= Duration.zero) {
    throw ArgumentError('timeout must be greater than zero.');
  }

  Exception? lastError;

  for (var attempt = 1; attempt <= maxAttempts; attempt++) {
    try {
      final uri = Uri.parse(kScriptUrl);

      final stringBody = body.map(
        (key, value) => MapEntry(
          key,
          value?.toString() ?? '',
        ),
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
        throw Exception(
          'Server returned HTTP ${response.statusCode}.',
        );
      }

      final responseBody = response.body.trim();

      if (responseBody.isEmpty) {
        throw Exception('The server returned an empty response.');
      }

      try {
        final raw = jsonDecode(responseBody);

        if (raw is! Map) {
          throw const FormatException(
            'Server response is not a JSON object.',
          );
        }

        return Map<String, dynamic>.from(raw);
      } on FormatException catch (e) {
        final preview = responseBody.length > 200
            ? '${responseBody.substring(0, 200)}...'
            : responseBody;

        throw Exception(
          'Invalid server response: $e. Response: $preview',
        );
      }
    } catch (e) {
      lastError = e is Exception
          ? e
          : Exception(e.toString());

      if (attempt < maxAttempts) {
        await Future<void>.delayed(
          Duration(seconds: attempt),
        );
      }
    }
  }

  throw Exception(
    'Graceway server error: $lastError',
  );
}

// ============================================================
// USER-FACING MESSAGE HELPER
// ============================================================

void say(
  BuildContext context,
  String message, {
  bool error = false,
  bool success = false,
  Duration duration = const Duration(seconds: 3),
}) {
  if (!context.mounted) return;

  final messenger = ScaffoldMessenger.maybeOf(context);

  if (messenger == null) return;

  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(message),
        duration: duration,
        backgroundColor: error
            ? kRed
            : success
                ? kGreen
                : kBlue,
        behavior: SnackBarBehavior.floating,
      ),
    );
}

// ============================================================
// URGENT HELP NOTICE
// ============================================================

Future<void> showUrgentHelp(BuildContext context) async {
  if (!context.mounted) return;

  await showDialog<void>(
    context: context,
    builder: (dialogContext) {
      return AlertDialog(
        title: const Row(
          children: [
            Icon(
              Icons.health_and_safety_rounded,
              color: kRed,
            ),
            SizedBox(width: 10),
            Expanded(
              child: Text('Urgent Support'),
            ),
          ],
        ),
        content: const SingleChildScrollView(
          child: Text(
            'If you or someone else is in immediate danger, '
            'contact local emergency services or visit the '
            'nearest hospital.\n\n'
            'Graceway & Healing Ministries can provide prayer, '
            'pastoral support and guidance, but this app is not '
            'an emergency response service.\n\n'
            'Support messages are not monitored 24 hours a day, '
            '7 days a week. Please do not wait for an app response '
            'when urgent medical or safety assistance is needed.',
          ),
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

// ============================================================
// REUSABLE SECTION CARD
// ============================================================

class SectionCard extends StatelessWidget {
  final String title;
  final Widget child;
  final Widget? trailing;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry margin;
  final VoidCallback? onTap;

  const SectionCard({
    super.key,
    required this.title,
    required this.child,
    this.trailing,
    this.padding = const EdgeInsets.all(16),
    this.margin = const EdgeInsets.symmetric(vertical: 7),
    this.onTap,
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
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: padding,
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
                        color: kBlue,
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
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
      ),
    );
  }
}

// ============================================================
// END OF GRACEWAY SHARED HELPERS
// ============================================================
