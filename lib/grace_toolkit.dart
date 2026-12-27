import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'helpers.dart';

// WhatsApp number that receives orders and prayer requests.
// Use country code, no "+" or leading 0, e.g. 2348012345678.
// While this is empty, the buttons show "Coming soon".
const String _whatsApp = '';

class GraceToolkitPage extends StatelessWidget {
  const GraceToolkitPage({super.key});

  Future<void> _send(BuildContext context, String message) async {
    final uri = Uri.parse(
      'https://wa.me/$_whatsApp?text=${Uri.encodeComponent(message)}',
    );

    var opened = false;

    try {
      opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {}

    if (!opened && context.mounted) {
      say(context, 'Could not open WhatsApp.', error: true);
    }
  }

  Widget _product(
    BuildContext context, {
    required IconData icon,
    required Color accent,
    required String title,
    required String details,
    required String price,
  }) {
    final ready = _whatsApp.isNotEmpty;

    return Card(
      margin: const EdgeInsets.only(bottom: 14),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: kGold.withValues(alpha: 0.55)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [kBlue, accent],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: kGold, width: 1.5),
              ),
              child: Icon(icon, color: kGold, size: 32),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      color: kBlue,
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    details,
                    style: const TextStyle(
                      color: Colors.black54,
                      fontSize: 12,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Text(
                        price,
                        style: const TextStyle(
                          color: kBlue,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const Spacer(),
                      FilledButton(
                        onPressed: ready
                            ? () => _send(
                                  context,
                                  'Hello Graceway, I want the '
                                  '$title ($price).',
                                )
                            : null,
                        style: FilledButton.styleFrom(
                          backgroundColor: kBlue,
                          foregroundColor: Colors.white,
                          visualDensity: VisualDensity.compact,
                        ),
                        child: Text(ready ? 'Get It' : 'Coming soon'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kBg,
      appBar: AppBar(title: const Text('Grace Toolkit')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'Practical help for your next step.',
            style: TextStyle(
              color: kBlue,
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 14),
          _product(
            context,
            icon: Icons.work_outline,
            accent: const Color(0xFF008E96),
            title: 'Job-Ready Kit',
            details: 'CV and cover letter templates, with an '
                'interview guide.',
            price: '₦1,500',
          ),
          _product(
            context,
            icon: Icons.storefront_outlined,
            accent: const Color(0xFF7034BE),
            title: 'Small Business Kit',
            details: 'Sales and expense sheet, pricing guide and '
                'WhatsApp sales messages.',
            price: '₦2,000',
          ),
          _product(
            context,
            icon: Icons.favorite_outline,
            accent: const Color(0xFFA82468),
            title: 'Marriage Reset',
            details: 'A 7-day guide with talks and prayers for couples.',
            price: '₦1,000',
          ),
          const SizedBox(height: 4),
          OutlinedButton.icon(
            onPressed: _whatsApp.isEmpty
                ? null
                : () => _send(context, 'Hello Graceway, please pray for me: '),
            icon: const Icon(Icons.volunteer_activism),
            label: Text(
              _whatsApp.isEmpty
                  ? 'Prayer requests coming soon'
                  : 'Send a free prayer request',
            ),
          ),
          const SizedBox(height: 14),
          const Text(
            'Payments are for the product and support the ministry. '
            'Prayer is free. No job, profit or other result is guaranteed.',
            style: TextStyle(fontSize: 11, color: Colors.black54),
          ),
        ],
      ),
    );
  }
}
