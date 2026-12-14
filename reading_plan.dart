
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

const Color planBlue = Color(0xFF14307A);
const Color planGold = Color(0xFFC9A24B);

class ReadingPlanPage extends StatefulWidget {
  const ReadingPlanPage({super.key});

  @override
  State<ReadingPlanPage> createState() =>
      _ReadingPlanPageState();
}

class _ReadingPlanPageState extends State<ReadingPlanPage> {
  static const String _storageKey =
      'graceway_7_day_reading_progress';

  bool _loading = true;

  final Set<int> _completed = {};

  final List<Map<String, String>> _readings = [
    {
      'day': 'Day 1',
      'title': 'A New Heart',
      'verse': 'Ezekiel 11:19',
      'description': 'Allow God to renew your heart and spirit.',
    },
    {
      'day': 'Day 2',
      'title': 'Healing for the Broken',
      'verse': 'Psalm 147:3',
      'description': 'God brings healing to wounded hearts.',
    },
    {
      'day': 'Day 3',
      'title': 'Strength for Today',
      'verse': 'Isaiah 40:31',
      'description': 'Find renewed strength in the Lord.',
    },
    {
      'day': 'Day 4',
      'title': 'Peace in the Storm',
      'verse': 'John 14:27',
      'description': 'Receive the peace that Jesus gives.',
    },
    {
      'day': 'Day 5',
      'title': 'Walking by Faith',
      'verse': '2 Corinthians 5:7',
      'description': 'Trust God even when you cannot see the way.',
    },
    {
      'day': 'Day 6',
      'title': 'Grace for the Journey',
      'verse': '2 Corinthians 12:9',
      'description': 'His grace is sufficient for you.',
    },
    {
      'day': 'Day 7',
      'title': 'A Life of Gratitude',
      'verse': 'Psalm 103:2-3',
      'description': 'Remember and give thanks for His goodness.',
    },
  ];

  @override
  void initState() {
    super.initState();
    _loadProgress();
  }

  Future<void> _loadProgress() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getStringList(_storageKey) ?? [];

      if (!mounted) return;

      setState(() {
        _completed
          ..clear()
          ..addAll(
            saved.map((value) => int.tryParse(value))
                .whereType<int>()
                .where((index) =>
                    index >= 0 && index < _readings.length),
          );

        _loading = false;
      });
    } catch (e) {
      debugPrint('Reading progress error: $e');

      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _toggleDay(int index, bool? value) async {
    final wasCompleted = _completed.contains(index);

    setState(() {
      if (value == true) {
        _completed.add(index);
      } else {
        _completed.remove(index);
      }
    });

    try {
      final prefs = await SharedPreferences.getInstance();

      await prefs.setStringList(
        _storageKey,
        _completed.map((index) => index.toString()).toList(),
      );
    } catch (e) {
      debugPrint('Could not save reading progress: $e');

      if (!mounted) return;

      setState(() {
        if (wasCompleted) {
          _completed.add(index);
        } else {
          _completed.remove(index);
        }
      });

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not save your reading progress.'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final progress = _completed.length / _readings.length;

    return Scaffold(
      backgroundColor: const Color(0xFFF7F8FC),
      appBar: AppBar(
        title: const Text('7-Day Reading Plan'),
        backgroundColor: planBlue,
        foregroundColor: Colors.white,
      ),
      body: _loading
          ? const Center(
              child: CircularProgressIndicator(color: planGold),
            )
          : Column(
              children: [
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(22),
                  decoration: const BoxDecoration(
                    color: planBlue,
                    borderRadius: BorderRadius.vertical(
                      bottom: Radius.circular(24),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Your Journey with God',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Seven days of Scripture, healing and grace.',
                        style: TextStyle(color: Colors.white70),
                      ),
                      const SizedBox(height: 20),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: LinearProgressIndicator(
                          value: progress,
                          minHeight: 10,
                          backgroundColor: Colors.white30,
                          valueColor:
                              const AlwaysStoppedAnimation(planGold),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        '${_completed.length} of 7 days completed',
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: ListView.builder(
                    padding: const EdgeInsets.all(16),
                    itemCount: _readings.length,
                    itemBuilder: (context, index) {
                      final reading = _readings[index];
                      final done = _completed.contains(index);

                      return Card(
                        color: Colors.white,
                        elevation: 1,
                        margin: const EdgeInsets.only(bottom: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                          side: BorderSide(
                            color: done ? planGold : Colors.black12,
                          ),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            vertical: 6,
                          ),
                          child: CheckboxListTile(
                            activeColor: planBlue,
                            value: done,
                            onChanged: (value) =>
                                _toggleDay(index, value),
                            title: Text(
                              '${reading['day']} - ${reading['title']}',
                              style: const TextStyle(
                                color: planBlue,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            subtitle: Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: Column(
                                crossAxisAlignment:
                                    CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    reading['verse']!,
                                    style: const TextStyle(
                                      color: planGold,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  const SizedBox(height: 5),
                                  Text(reading['description']!),
                                  if (done)
                                    const Padding(
                                      padding: EdgeInsets.only(top: 6),
                                      child: Text(
                                        'Reading completed',
                                        style: TextStyle(
                                          color: Colors.green,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
                if (_completed.length == 7)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(18),
                    color: Colors.white,
                    child: const Text(
                      'Congratulations! You completed your 7-day '
                      'reading journey. Keep growing in grace!',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: planBlue,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
              ],
            ),
    );
  }
}
