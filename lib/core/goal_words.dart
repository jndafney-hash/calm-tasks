/// Quotes and tips that fit a goal, picked by what its name is about
/// ("Clear skin", "Lose 20 lb", "Run a 5K"). Built in, no network.
/// Pure Dart.
library;

class GoalQuote {
  const GoalQuote(this.text, [this.by = '']);
  final String text;
  final String by;
}

class GoalTopic {
  const GoalTopic(this.id, this.label, this.words, this.quotes, this.tips);
  final String id;
  final String label;

  /// Name fragments that mean this topic (lowercase).
  final List<String> words;
  final List<GoalQuote> quotes;
  final List<String> tips;
}

const _general = GoalTopic(
  'general',
  'Any goal',
  [],
  [
    GoalQuote(
      'A journey of a thousand miles begins with a single step.',
      'Lao Tzu',
    ),
    GoalQuote('Fall seven times, stand up eight.', 'Japanese proverb'),
    GoalQuote('Small steps every day add up to big changes.'),
    GoalQuote('Progress, not perfection.'),
    GoalQuote(
      'You don’t have to see the whole staircase. Just take the next step.',
    ),
    GoalQuote('The best time to start was yesterday. The next best is now.'),
    GoalQuote('Be patient with yourself. Growth takes time.'),
  ],
  [
    'Check in at the same time each week so it becomes a habit.',
    'Write one thing that went well before what didn’t.',
    'A photo now makes a great “before” later.',
    'Break the goal into one small thing you can do today.',
    'Tell a friend: saying it out loud helps you stick with it.',
    'Missed a day? Just do the next one. One miss doesn’t undo the work.',
  ],
);

const goalTopics = <GoalTopic>[
  GoalTopic(
    'skin',
    'Skin',
    ['acne', 'skin', 'pimple', 'breakout', 'complexion'],
    [
      GoalQuote('Healing isn’t linear. Every week of care counts.'),
      GoalQuote('Be as gentle with yourself as you are with your skin.'),
      GoalQuote('Consistency beats intensity: your skin rewards routine.'),
      GoalQuote('Clear skin is built a day at a time, not overnight.'),
      GoalQuote('You are more than your skin. Keep going anyway.'),
    ],
    [
      'Take check-in photos in the same spot and light so changes are easy to see.',
      'Most skin treatments need 6–8 weeks to show results: give each one time.',
      'Change your pillowcase once or twice a week.',
      'Try not to pick or pop: it can leave marks that last longer than the spot.',
      'Wash gently twice a day; scrubbing hard can make it worse.',
      'Look for “non-comedogenic” on moisturizers and sunscreen.',
      'Note what you ate, slept and stressed about: patterns show up over weeks.',
      'If it isn’t improving, a dermatologist can help a lot.',
    ],
  ),
  GoalTopic(
    'weight',
    'Weight',
    ['weight', 'lose', 'lb', 'lbs', 'kg', 'pound', 'fat', 'slim', 'bmi'],
    [
      GoalQuote('Slow progress is still progress.'),
      GoalQuote('You didn’t gain it in a week; you won’t lose it in one.'),
      GoalQuote('Eat for the body you want, not the mood you’re in.'),
      GoalQuote('The scale is one number. How you feel counts too.'),
      GoalQuote('Rome wasn’t built in a day.', 'Proverb'),
    ],
    [
      'Weigh in at the same time of day, ideally in the morning.',
      'Day-to-day weight swings are mostly water: watch the weekly trend.',
      'Add protein and vegetables first; it’s easier than cutting things out.',
      'A short walk after meals helps more than you’d think.',
      'Progress photos and how clothes fit tell the story the scale misses.',
      'Sleep matters: tired days make cravings louder.',
    ],
  ),
  GoalTopic(
    'fitness',
    'Fitness',
    [
      'run',
      '5k',
      '10k',
      'marathon',
      'gym',
      'strength',
      'muscle',
      'fit',
      'push-up',
      'pushup',
      'pull-up',
      'squat',
      'workout',
      'exercise',
      'bench',
      'yoga',
      'swim',
      'bike',
      'walk',
      'steps',
    ],
    [
      GoalQuote('The only bad workout is the one that didn’t happen.'),
      GoalQuote('Strong is built one rep at a time.'),
      GoalQuote('Show up. Even on the slow days.'),
      GoalQuote('Your body can do it. Convince your mind.'),
      GoalQuote('Rest is part of training, not a break from it.'),
    ],
    [
      'Add a little each week (about 10%) rather than a lot at once.',
      'Log your best set or time at each check-in to see the climb.',
      'Plan workouts like appointments: put them on the calendar.',
      'A video of your form now is great to compare in a month.',
      'Warm up for 5 minutes; it makes everything after feel better.',
      'Sore for days? Take a lighter day. Sharp pain? Stop and rest.',
    ],
  ),
  GoalTopic(
    'money',
    'Money',
    [
      'save',
      'saving',
      'debt',
      'money',
      'budget',
      '\$',
      'invest',
      'loan',
      'credit',
      'emergency fund',
      'pay off',
    ],
    [
      GoalQuote('Every dollar saved is a choice for future you.'),
      GoalQuote('Little by little, a little becomes a lot.', 'Proverb'),
      GoalQuote(
        'Don’t save what’s left after spending; spend what’s left after saving.',
      ),
      GoalQuote('Debt-free is built one payment at a time.'),
    ],
    [
      'Set up an automatic transfer on payday so saving happens first.',
      'Note your balance at each check-in: seeing it grow keeps you going.',
      'Pay off the highest-interest debt first, or the smallest for quick wins.',
      'Wait 48 hours before buying anything you didn’t plan for.',
      'Look over subscriptions once a month.',
    ],
  ),
  GoalTopic(
    'sleep',
    'Sleep',
    ['sleep', 'bed', 'wake', 'rest', 'insomnia', 'nap'],
    [
      GoalQuote('A good day starts the night before.'),
      GoalQuote('Rest is productive.'),
      GoalQuote('Sleep is the best meditation.', 'Dalai Lama'),
    ],
    [
      'Go to bed and wake up at the same times, even on weekends.',
      'Dim screens and lights an hour before bed.',
      'Keep the bedroom cool, dark and quiet.',
      'Caffeine can last 6+ hours: try none after lunch.',
    ],
  ),
  GoalTopic(
    'learn',
    'Learning',
    [
      'learn',
      'read',
      'book',
      'study',
      'course',
      'language',
      'spanish',
      'french',
      'japanese',
      'guitar',
      'piano',
      'practice',
      'exam',
      'code',
      'coding',
      'degree',
      'cert',
    ],
    [
      GoalQuote('Every expert was once a beginner.'),
      GoalQuote('A little every day beats a lot once a week.'),
      GoalQuote(
        'Live as if you were to die tomorrow. Learn as if you were to live forever.',
        'Gandhi',
      ),
      GoalQuote('Mistakes are proof you are trying.'),
    ],
    [
      'Short daily sessions stick better than long weekly ones.',
      'Explain what you learned this week in one sentence at check-in.',
      'Record a short video or audio now to hear how far you’ve come later.',
      'Test yourself rather than rereading: it’s how memory sticks.',
      'Keep your practice spot set up so starting takes no effort.',
    ],
  ),
  GoalTopic(
    'mind',
    'Mind',
    [
      'stress',
      'anxiety',
      'calm',
      'meditat',
      'mental',
      'happy',
      'journal',
      'gratitude',
      'mindful',
      'therapy',
      'mood',
    ],
    [
      GoalQuote('You can’t calm the storm, but you can calm yourself.'),
      GoalQuote('Breathe. It’s just a bad day, not a bad life.'),
      GoalQuote('Be kind to your mind.'),
      GoalQuote('Feelings are visitors. Let them come and go.'),
    ],
    [
      'Start with 2 minutes of quiet breathing; length comes later.',
      'Rate your week 1–10 at each check-in to spot patterns.',
      'Write three good things that happened, however small.',
      'Time outside, even 10 minutes, helps more than it seems.',
      'Talking to someone you trust (or a professional) is a strength.',
    ],
  ),
  GoalTopic(
    'quit',
    'Quitting',
    [
      'quit',
      'stop',
      'smok',
      'vape',
      'drink',
      'alcohol',
      'sober',
      'sugar',
      'soda',
      'caffeine',
      'less screen',
      'social media',
      'nail',
      'bite',
    ],
    [
      GoalQuote('One day at a time.'),
      GoalQuote('Every craving you ride out makes the next one weaker.'),
      GoalQuote(
        'You’re not giving something up. You’re getting yourself back.',
      ),
      GoalQuote('Fall seven times, stand up eight.', 'Japanese proverb'),
    ],
    [
      'Cravings usually pass in 10–15 minutes: have something to do meanwhile.',
      'Know your triggers (times, places, people) and plan for them.',
      'Count days and money saved at each check-in.',
      'Swap it for something, rather than just stopping.',
      'A slip isn’t the end. Note what led to it and keep going.',
    ],
  ),
];

/// The topic a goal's name is about (most matching words wins), else
/// the general one.
GoalTopic goalTopic(String name) {
  final n = ' ${name.toLowerCase()} ';
  GoalTopic best = _general;
  var bestHits = 0;
  for (final t in goalTopics) {
    final hits = t.words.where(n.contains).length;
    if (hits > bestHits) {
      best = t;
      bestHits = hits;
    }
  }
  return best;
}

int _dayNumber(DateTime d) =>
    DateTime.utc(d.year, d.month, d.day).millisecondsSinceEpoch ~/ 86400000;

int _seed(String s) => s.codeUnits.fold(7, (a, c) => (a * 31 + c) & 0x7fffffff);

/// Today's quote for a goal: changes daily, steady within a day.
GoalQuote quoteFor(String goalName, DateTime day) {
  final t = goalTopic(goalName);
  final all = [...t.quotes, if (t != _general) ..._general.quotes.take(3)];
  return all[(_dayNumber(day) + _seed(goalName)) % all.length];
}

/// A few tips for a goal, rotating by day (topic tips first).
List<String> tipsFor(String goalName, DateTime day, {int count = 2}) {
  final t = goalTopic(goalName);
  final all = [...t.tips, if (t != _general) ..._general.tips];
  final start = (_dayNumber(day) + _seed(goalName)) % all.length;
  return [
    for (var i = 0; i < count && i < all.length; i++)
      all[(start + i) % all.length],
  ];
}
