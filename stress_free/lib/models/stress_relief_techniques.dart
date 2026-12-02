import 'dart:math';

/// A short, original-language summary of guidance from an external source.
/// Source links are informational; the app does not scrape or call an API.
class StressReliefTechnique {
  const StressReliefTechnique({
    required this.id,
    required this.title,
    required this.instructions,
    required this.sourceName,
    required this.sourceUrl,
  });

  final String id;
  final String title;
  final String instructions;
  final String sourceName;
  final String sourceUrl;
}

/// Curated, attributed techniques. Add new options here, not in the UI.
const stressReliefTechniques = <StressReliefTechnique>[
  StressReliefTechnique(
    id: 'slow_breathing', // Keeps existing saved favorite IDs working.
    title: 'Gentle Breathing',
    instructions:
        'Sit comfortably and allow your shoulders to relax. Breathe in '
        'gently and breathe out slowly, without forcing your breathing. '
        'Focus on a steady, comfortable rhythm for a few minutes.',
    sourceName: 'NHS – Breathing exercises for stress',
    sourceUrl:
        'https://www.nhs.uk/mental-health/self-help/guides-tools-and-activities/breathing-exercises-for-stress/',
  ),
  StressReliefTechnique(
    id: 'grounding_54321',
    title: '5-4-3-2-1 Grounding',
    instructions:
        'Notice five things you can see, four you can feel, three you '
        'can hear, two you can smell, and one you can taste. Take your '
        'time and focus on your surroundings.',
    sourceName: 'NHS inform – Grounding exercises',
    sourceUrl:
        'https://www.nhsinform.scot/healthy-living/mental-wellbeing/breathing-and-relaxation-exercises/grounding-exercises',
  ),
  StressReliefTechnique(
    id: 'short_walk',
    title: 'Take a Short Walk',
    instructions:
        'Take a short walk outdoors or somewhere comfortable. Move at '
        'your own pace and pay attention to what you see around you. '
        'Even a small amount of activity can be a helpful break.',
    sourceName: 'CDC – Tips to Improve Your Emotional Well-Being',
    sourceUrl: 'https://www.cdc.gov/howrightnow/wellbeing/index.html',
  ),
  StressReliefTechnique(
    id: 'mindful_moment',
    title: 'Mindful Moment',
    instructions:
        'For two minutes, notice your breathing or the sensations in '
        'your body. When your attention drifts, gently bring it back '
        'to the present without judging yourself.',
    sourceName: 'NIH NCCIH – Meditation and Mindfulness',
    sourceUrl:
        'https://www.nccih.nih.gov/health/meditation-and-mindfulness-effectiveness-and-safety',
  ),
  StressReliefTechnique(
    id: 'muscle_relaxation',
    title: 'Release Muscle Tension',
    instructions:
        'Sit somewhere comfortable. Gently tighten one muscle group '
        'for a few seconds and then release it. Notice the difference '
        'between tension and relaxation. Skip any painful areas.',
    sourceName: 'NHS – Relaxation techniques',
    sourceUrl: 'https://selfhelp.cntw.nhs.uk/more-options/relaxation-techniques',
  ),
  StressReliefTechnique(
    id: 'connect_with_friend',
    title: 'Reach Out to Someone',
    instructions:
        'Text, call, or meet someone you trust. You can talk about '
        'what is on your mind, or simply enjoy a friendly conversation.',
    sourceName: 'CDC – Managing Stress',
    sourceUrl: 'https://www.cdc.gov/mental-health/living-with/index.html',
  ),
  StressReliefTechnique(
    id: 'intentional_break',
    title: 'Take a Short Break',
    instructions:
        'Set aside a few minutes to step away from stressful tasks or '
        'constant news updates. Stretch, listen to music, or do '
        'something calming before returning to your day.',
    sourceName: 'CDC – Managing Stress',
    sourceUrl: 'https://www.cdc.gov/mental-health/living-with/index.html',
  ),
];

/// The local Monday of this calendar week (time set to midnight).
DateTime startOfSuggestionWeek(DateTime localDate) {
  final day = DateTime(localDate.year, localDate.month, localDate.day);
  return day.subtract(Duration(days: day.weekday - DateTime.monday));
}

/// Weekly pseudo-random choice, stable across restarts and devices for a user.
/// Every technique appears once in each shuffled cycle of seven weeks.
/// Consecutive weeks never repeat the same technique (even at cycle edges).
StressReliefTechnique suggestionForWeek(DateTime localDate, String userId) {
  final start = startOfSuggestionWeek(localDate);
  final mondayUtc = DateTime.utc(start.year, start.month, start.day);
  final weekNumber =
      mondayUtc.difference(DateTime.utc(2024, 1, 1)).inDays ~/ 7;
  final count = stressReliefTechniques.length;
  final cycle = weekNumber ~/ count;
  final position = weekNumber % count;

  List<int> shuffled(int cycleNumber) {
    final indices = List<int>.generate(count, (i) => i);
    var seed = 0x811c9dc5;
    for (final unit in '$userId:$cycleNumber'.codeUnits) {
      seed ^= unit;
      seed = (seed * 0x01000193) & 0x7fffffff;
    }
    indices.shuffle(Random(seed));
    return indices;
  }

  final order = shuffled(cycle);
  if (count > 2 && cycle > 0) {
    final previousOrder = shuffled(cycle - 1);
    if (order.first == previousOrder.last) {
      final first = order[0];
      order[0] = order[1];
      order[1] = first;
    }
  }
  return stressReliefTechniques[order[position]];
}
