
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

// ==========================================
// GRACEWAY HEALTH TIPS
// ==========================================

const Color _tipBlue = Color(0xFF14307A);
const Color _tipGold = Color(0xFFC9A24B);

const String _appLink =
    'https://owowa17.github.io/graceway-ministries-app/';

class _Tip {
  final String category;
  final String text;
  final String? verse;

  const _Tip(this.category, this.text, [this.verse]);
}

// ==========================================
// DAILY HEALTH TIPS
// ==========================================

const List<_Tip> _tips = [
  _Tip(
    'Water',
    'Start your day with a glass of water and keep sipping throughout the day. Staying hydrated supports normal body functions.',
  ),
  _Tip(
    'Sleep',
    'Most adults need about 7 to 9 hours of sleep. Keep a regular bedtime and put your phone away before sleeping.',
  ),
  _Tip(
    'Movement',
    'Aim for about 30 minutes of walking or other moderate activity on most days. Three short 10-minute walks count too.',
  ),
  _Tip(
    'Hygiene',
    'Wash your hands with soap and clean water before eating and after using the toilet. This helps prevent common infections.',
  ),
  _Tip(
    'Food',
    'Include vegetables and fruits in your meals. Beans, fish, eggs and whole grains are useful sources of nutrients.',
  ),
  _Tip(
    'Food',
    'Cut back on sugary drinks. Water and fresh fruit are healthier everyday choices. If you enjoy zobo, try using less sugar.',
  ),
  _Tip(
    'Heart',
    'Go easy on salt, seasoning cubes and salty snacks. Too much salt can increase your risk of high blood pressure.',
  ),
  _Tip(
    'Check-ups',
    'Have your blood pressure checked regularly, even if you feel fine. High blood pressure often has no obvious warning signs.',
  ),
  _Tip(
    'Light',
    'Spend a few minutes outdoors in natural morning light. It may help support your mood and sleep rhythm.',
  ),
  _Tip(
    'Mind',
    'Name what you are feeling and talk to someone you trust. You do not have to carry every burden alone.',
  ),
  _Tip(
    'Joy',
    'Make room for laughter today. Joy is good for the heart and the spirit.',
    'Proverbs 17:22 - A merry heart doeth good like a medicine.',
  ),
  _Tip(
    'Calm',
    'When stress rises, breathe in slowly for four counts and out for six. Repeat gently five times.',
  ),
  _Tip(
    'Prevention',
    'Sleep under a treated mosquito net and clear stagnant water around your home to help reduce mosquito breeding.',
  ),
  _Tip(
    'Food safety',
    'Wash fruits and vegetables, cook meat and fish thoroughly, and keep food covered to reduce the risk of foodborne illness.',
  ),
  _Tip(
    'Movement',
    'If you sit for long periods, stand up and stretch regularly. A short walk can also help break up long periods of sitting.',
  ),
  _Tip(
    'Eyes',
    'Rest your eyes when using screens. Every 20 minutes, look at something about 20 feet away for at least 20 seconds.',
  ),
  _Tip(
    'Teeth',
    'Brush your teeth twice a day with fluoride toothpaste and arrange regular dental check-ups.',
  ),
  _Tip(
    'Fasting',
    'If you fast, plan your hydration and medication safely. If you are pregnant, unwell, have a long-term condition or take regular medication, speak with a healthcare professional before fasting.',
  ),
  _Tip(
    'Medicine',
    'Take prescribed medicines exactly as directed. If you experience side effects or have questions, contact your doctor or pharmacist. Never share your medication.',
  ),
  _Tip(
    'Food',
    'Enjoy a variety of fruits such as oranges, pawpaw, bananas, watermelon and mango as part of a balanced diet.',
  ),
  _Tip(
    'Habits',
    'Avoid smoking and consider reducing alcohol consumption. These changes can support better long-term health.',
  ),
  _Tip(
    'Rest',
    'Make time for proper rest. Your body and mind need time to recover from daily activities.',
  ),
  _Tip(
    'Gratitude',
    'Write down three things you are grateful for tonight. Taking time to reflect may help lift your mood.',
  ),
  _Tip(
    'Relationships',
    'Call a friend or family member today. Meaningful relationships and social support matter for wellbeing.',
  ),
  _Tip(
    'Food',
    'Eat slowly, enjoy your meals and pay attention to when you feel comfortably full.',
  ),
  _Tip(
    'Know your numbers',
    'Ask your clinic about checking your blood pressure, blood sugar and weight. Regular checks can help identify health concerns early.',
  ),
  _Tip(
    'Snacks',
    'Try groundnuts, fruit or boiled corn when you want a snack. Choose a variety of foods that fit your needs and budget.',
  ),
  _Tip(
    'Movement',
    'Try 10 minutes of simple activity at home today, such as stretching, gentle exercises or a brisk walk.',
  ),
  _Tip(
    'Sleep',
    'Rest is a gift. Do not feel guilty about making time for healthy sleep.',
    'Psalm 127:2 - For so he giveth his beloved sleep.',
  ),
  _Tip(
    'Whole person',
    'Care for your body, mind and spirit together. Your wellbeing deserves attention.',
    '3 John 1:2 - Beloved, I wish above all things that thou mayest prosper and be in health, even as thy soul prospereth.',
  ),
];

// ==========================================
// HEALTH TIP CARD
// ==========================================

class HealthTipCard extends StatefulWidget {
  const HealthTipCard({super.key});

  @override
  State<HealthTipCard> createState() => _HealthTipCardState();
}

class _HealthTipCardState extends State<HealthTipCard> {
  late int _index;
  bool _sharing = false;

  @override
  void initState() {
    super.initState();

    // Select a consistent tip for each calendar day.
    final now = DateTime.now();
    final dayOfYear =
        now.difference(DateTime(now.year, 1, 1)).inDays;

    _index = dayOfYear % _tips.length;
  }

  void _next() {
    setState(() {
      _index = (_index + 1) % _tips.length;
    });
  }

  // ==========================================
  // SHARE TIP ON WHATSAPP
  // ==========================================

  Future<void> _share(_Tip tip) async {
    if (_sharing) return;

    setState(() {
      _sharing = true;
    });

    final message = [
      'DAILY HEALTH TIP',
      '',
      tip.text,
      if (tip.verse != null) ...[
        '',
        tip.verse!,
      ],
      '',
      'Graceway & Healing Ministries',
      'Healing for the broken. Grace for the journey.',
      '',
      'Get the free app:',
      _appLink,
    ].join('\n');

    final uri = Uri.parse(
      'https://wa.me/?text=${Uri.encodeComponent(message)}',
    );

    try {
      final opened = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );

      if (!mounted) return;

      if (!opened) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'WhatsApp could not be opened. Please try again.',
            ),
          ),
        );
      }
    } catch (_) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Unable to share this tip. Please check your connection and try again.',
          ),
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _sharing = false;
        });
      }
    }
  }

  // ==========================================
  // BUILD USER INTERFACE
  // ==========================================

  @override
  Widget build(BuildContext context) {
    final tip = _tips[_index];

    return Card(
      color: Colors.white,
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 14),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: _tipGold.withValues(alpha: 0.4),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // HEADER
            Row(
              children: [
                const Icon(
                  Icons.favorite_outline,
                  color: _tipGold,
                  size: 22,
                ),
                const SizedBox(width: 8),

                const Expanded(
                  child: Text(
                    'Daily Health Tip',
                    style: TextStyle(
                      color: _tipBlue,
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),

                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: _tipGold.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    tip.category,
                    style: const TextStyle(
                      color: _tipBlue,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 12),

            // HEALTH TIP
            Text(
              tip.text,
              style: const TextStyle(
                fontSize: 16,
                height: 1.6,
                color: Color(0xFF252525),
              ),
            ),

            // BIBLE VERSE
            if (tip.verse != null) ...[
              const SizedBox(height: 12),

              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: _tipBlue.withValues(alpha: 0.05),
                  borderRadius: BorderRadius.circular(10),
                  border: Border(
                    left: BorderSide(
                      color: _tipGold,
                      width: 3,
                    ),
                  ),
                ),
                child: Text(
                  tip.verse!,
                  style: const TextStyle(
                    fontSize: 14,
                    height: 1.5,
                    fontStyle: FontStyle.italic,
                    color: _tipBlue,
                  ),
                ),
              ),
            ],

            const SizedBox(height: 12),

            // HEALTH DISCLAIMER
            const Text(
              'General wellness information, not medical advice. '
              'Speak with a qualified healthcare professional about '
              'your personal health concerns.',
              style: TextStyle(
                fontSize: 12,
                height: 1.5,
                color: Colors.black54,
              ),
            ),

            const SizedBox(height: 10),

            // ACTION BUTTONS
            Row(
              children: [
                TextButton.icon(
                  onPressed: _sharing ? null : () => _share(tip),
                  icon: _sharing
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                          ),
                        )
                      : const Icon(
                          Icons.share,
                          size: 18,
                        ),
                  label: Text(
                    _sharing ? 'Sharing...' : 'Share',
                  ),
                ),

                const Spacer(),

                TextButton.icon(
                  onPressed: _next,
                  icon: const Icon(
                    Icons.refresh,
                    size: 18,
                  ),
                  label: const Text('Next tip'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
