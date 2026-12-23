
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

// This endpoint is for devotional, prayer, community and other
// Apps Script features. It is NOT the Graceway Live API.

const String kScriptUrl =
    'https://script.google.com/macros/s/AKfycbwQx6a4y3x9p7v2k8mN1cR5tY0zFhJdLqP3sWnVbA2eK9uT6iO4pXgZcM1/exec';

// ============================================================
// SHARED POST REQUEST
// ============================================================

Future<Map<String, dynamic>> postToScript(
  Map<String, dynamic> body, {
  int maxAttempts = 2,
  Duration timeout = const Duration(seconds: 20),
}) async {
  if (maxAttempts < 1 || maxAttempts > 5) {
    throw ArgumentError('maxAttempts must be between 1 and 5.');
  }

  if (timeout <= Duration.zero) {
    throw ArgumentError('timeout must be greater than zero.');
  }

  final uri = Uri.parse(kScriptUrl);

  final encodedBody = body.map(
    (key, value) => MapEntry(key, value?.toString() ?? ''),
  );

  Object? lastError;

  for (int attempt = 1; attempt <= maxAttempts; attempt++) {
    try {
      final response = await http
          .post(
            uri,
            headers: const {
              'Content-Type': 'application/x-www-form-urlencoded',
              'Accept': 'application/json',
            },
            body: encodedBody,
          )
          .timeout(timeout);

      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw HttpException(
          'Apps Script returned HTTP ${response.statusCode}.',
        );
      }

      final dynamic decoded;

      try {
        decoded = jsonDecode(response.body);
      } catch (_) {
        throw const FormatException(
          'Apps Script returned an invalid JSON response.',
        );
      }

      if (decoded is! Map) {
        throw const FormatException(
          'Apps Script response must be a JSON object.',
        );
      }

      return Map<String, dynamic>.from(decoded);
    } catch (error) {
      lastError = error;

      if (attempt < maxAttempts) {
        await Future.delayed(Duration(seconds: attempt));
      }
    }
  }

  throw Exception(
    'Unable to complete the request after $maxAttempts attempts. '
    'Please check your internet connection and try again. '
    'Details: $lastError',
  );
}

// ============================================================
// SHARED SNACKBAR
// ============================================================

void say(
  BuildContext context,
  String message, {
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
        behavior: SnackBarBehavior.floating,
        backgroundColor: kBlue,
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
              child: Text('Urgent Help'),
            ),
          ],
        ),
        content: const SingleChildScrollView(
          child: Text(
            'If you or someone else is in immediate danger, '
            'contact local emergency services or go to the '
            'nearest hospital.\n\n'
            'Graceway & Healing Ministries can offer pastoral '
            'support, prayer and guidance, but this service is '
            'not an emergency response service.\n\n'
            'Messages and requests are not monitored 24 hours '
            'a day, 7 days a week. Please do not wait for an '
            'app response when urgent medical or safety help '
            'is needed.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Close'),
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
  final VoidCallback? onTap;

  const SectionCard({
    super.key,
    required this.title,
    required this.child,
    this.trailing,
    this.padding = const EdgeInsets.all(16),
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      color: Colors.white,
      elevation: 1,
      margin: const EdgeInsets.symmetric(vertical: 7),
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
// END OF SHARED HELPERS
// ============================================================
