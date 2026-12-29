import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'helpers.dart';

// ============================================================
// GRACEWAY & HEALING MINISTRIES
// PREMIUM GRACE TOOLKIT
// ============================================================

const String _whatsApp = '2348120174348';

// Set to false ONLY after replacing all three links below with
// LIVE Paystack payment page links.
const bool _testLinks = true;

const String _jobLink = 'https://paystack.shop/pay/ix-9x0ajxu';
const String _businessLink = 'https://paystack.shop/pay/swrkl93pap';
const String _marriageLink = 'https://paystack.shop/pay/dxjc-7icxd';

class GraceToolkitPage extends StatelessWidget {
  const GraceToolkitPage({super.key});

  static const List<Map<String, dynamic>> _products = [
    {
      'title': 'Job-Ready Kit',
      'subtitle': 'Prepare confidently for your next opportunity.',
      'description': 'Professional CV templates, cover letter templates '
          'and a practical interview preparation guide.',
      'price': '₦1,500',
      'link': _jobLink,
      'icon': Icons.work_outline_rounded,
      'accent': Color(0xFF008E96),
      'tag': 'CAREER DEVELOPMENT',
    },
    {
      'title': 'Small Business Kit',
      'subtitle': 'Build smarter. Sell better. Grow stronger.',
      'description': 'Sales and expense tracker, pricing guide and '
          'ready-to-use WhatsApp sales messages.',
      'price': '₦2,000',
      'link': _businessLink,
      'icon': Icons.storefront_rounded,
      'accent': Color(0xFF7034BE),
      'tag': 'BUSINESS GROWTH',
    },
    {
      'title': 'Marriage Reset',
      'subtitle': 'Reconnect, communicate and grow together.',
      'description': 'A seven-day couples guide with meaningful '
          'conversations, relationship exercises and prayers.',
      'price': '₦1,000',
      'link': _marriageLink,
      'icon': Icons.favorite_rounded,
      'accent': Color(0xFFA82468),
      'tag': 'RELATIONSHIP & FAMILY',
    },
  ];

  Future<void> _open(BuildContext context, String url) async {
    var opened = false;

    try {
      opened = await launchUrl(
        Uri.parse(url),
        mode: LaunchMode.externalApplication,
      );
    } catch (_) {}

    if (!opened && context.mounted) {
      say(context, 'Could not open the link.', error: true);
    }
  }

  Future<void> _send(BuildContext context, String message) {
    return _open(
      context,
      'https://wa.me/$_whatsApp?text=${Uri.encodeComponent(message)}',
    );
  }

  Widget _buildHeader() {
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF0C2260), Color(0xFF214A96), Color(0xFF0C2260)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: kGold.withValues(alpha: 0.8), width: 1.2),
        boxShadow: [
          BoxShadow(
            color: kBlue.withValues(alpha: 0.16),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.auto_awesome, color: kGold, size: 25),
              SizedBox(width: 9),
              Text(
                'GRACEWAY EXCLUSIVE',
                style: TextStyle(
                  color: kGold,
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 2,
                ),
              ),
            ],
          ),
          const SizedBox(height: 17),
          const Text(
            'Grace Toolkit',
            style: TextStyle(
              color: Colors.white,
              fontSize: 27,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.5,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Practical resources. Meaningful growth. A better next step.',
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.9),
              fontSize: 13,
              height: 1.6,
            ),
          ),
          const SizedBox(height: 18),
          Container(
            padding:
                const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
            decoration: BoxDecoration(
              color: kGold,
              borderRadius: BorderRadius.circular(30),
            ),
            child: const Text(
              'EXPLORE OUR DIGITAL RESOURCES',
              style: TextStyle(
                color: Color(0xFF0C2260),
                fontSize: 10,
                fontWeight: FontWeight.w900,
                letterSpacing: 0.7,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildProduct(
    BuildContext context,
    Map<String, dynamic> product,
  ) {
    final accent = product['accent'] as Color;
    final title = product['title'] as String;
    final price = product['price'] as String;

    return Container(
      margin: const EdgeInsets.only(bottom: 17),
      padding: const EdgeInsets.all(17),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: kGold.withValues(alpha: 0.55)),
        boxShadow: [
          BoxShadow(
            color: kBlue.withValues(alpha: 0.07),
            blurRadius: 15,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 57,
                height: 57,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [kBlue, accent],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(17),
                  border: Border.all(color: kGold, width: 1.2),
                ),
                child: Icon(
                  product['icon'] as IconData,
                  color: kGold,
                  size: 29,
                ),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      product['tag'] as String,
                      style: TextStyle(
                        color: accent,
                        fontSize: 9,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 1.1,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      title,
                      style: const TextStyle(
                        color: kBlue,
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      product['subtitle'] as String,
                      style: const TextStyle(
                        color: Colors.black54,
                        fontSize: 11,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 15),
          Text(
            product['description'] as String,
            style: const TextStyle(
              color: Color(0xFF505565),
              fontSize: 12,
              height: 1.6,
            ),
          ),
          const SizedBox(height: 16),
          Divider(color: kGold.withValues(alpha: 0.35), height: 1),
          const SizedBox(height: 14),
          Row(
            children: [
              Text(
                price,
                style: const TextStyle(
                  color: kBlue,
                  fontSize: 19,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const Spacer(),
              FilledButton.icon(
                onPressed: () => _open(context, product['link'] as String),
                style: FilledButton.styleFrom(
                  backgroundColor: kBlue,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(13),
                  ),
                ),
                icon: const Icon(Icons.lock_outline, size: 17),
                label: Text(_testLinks ? 'Test Pay' : 'Pay Now'),
              ),
            ],
          ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: () => _send(
                context,
                'Hello Graceway & Healing Ministries. '
                'I have paid $price for the $title.\n'
                'Name used on Paystack: \n'
                'Email used on Paystack: ',
              ),
              child: const Text('Paid? Get your files on WhatsApp'),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kBg,
      appBar: AppBar(
        title: const Text(
          'Grace Toolkit',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        backgroundColor: kBlue,
        foregroundColor: Colors.white,
        elevation: 0,
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _buildHeader(),
          if (_testLinks) ...[
            const SizedBox(height: 14),
            const Text(
              'TEST MODE: payments here are for practice only.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Colors.red,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
          const SizedBox(height: 23),
          const Text(
            'Discover Your Next Step',
            style: TextStyle(
              color: kBlue,
              fontSize: 19,
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 5),
          const Text(
            'Choose a resource designed to help you move forward.',
            style: TextStyle(color: Colors.black54, fontSize: 12),
          ),
          const SizedBox(height: 17),
          ..._products.map((product) => _buildProduct(context, product)),
          const SizedBox(height: 4),
          Container(
            padding: const EdgeInsets.all(17),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: kGold.withValues(alpha: 0.45)),
            ),
            child: Column(
              children: [
                const Icon(
                  Icons.volunteer_activism_rounded,
                  color: kGold,
                  size: 31,
                ),
                const SizedBox(height: 9),
                const Text(
                  'Need Prayer?',
                  style: TextStyle(
                    color: kBlue,
                    fontSize: 17,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 5),
                const Text(
                  'Prayer is free. Share your request with our '
                  'ministry team.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.black54,
                    fontSize: 12,
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 13),
                OutlinedButton.icon(
                  onPressed: () => _send(
                    context,
                    'Hello Graceway & Healing Ministries. '
                    'I would like to share a prayer request:\n\n',
                  ),
                  icon: const Icon(Icons.favorite_outline),
                  label: const Text('Send a Free Prayer Request'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: kBlue,
                    side: const BorderSide(color: kGold),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          const Text(
            'Graceway & Healing Ministries\n'
            'Healing for the broken. Grace for the journey.\n\n'
            'Payments are for digital resources and support the '
            'ministry. No job, income or other result is guaranteed.',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Colors.black45,
              fontSize: 10,
              height: 1.6,
            ),
          ),
          const SizedBox(height: 25),
        ],
      ),
    );
  }
}
