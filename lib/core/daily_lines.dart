/// Dad jokes and quotes for the Today card: built in, no network.
/// Ids are stable (ratings point at them): add new lines at the end.
library;

class DailyLine {
  const DailyLine(this.id, this.tag, this.text, [this.more = '']);
  final String id;

  /// What kind it is (puns, food… / calm, courage…): ratings teach
  /// which kinds you like.
  final String tag;

  /// The joke's setup, or the quote.
  final String text;

  /// The punchline, or who said it.
  final String more;
}

const jokeTags = {
  'puns': 'Puns',
  'food': 'Food',
  'animals': 'Animals',
  'science': 'Science',
  'tech': 'Tech',
  'work': 'Work',
  'home': 'Home',
  'music': 'Music',
  'sports': 'Sports',
};

const quoteTags = {
  'growth': 'Growth',
  'courage': 'Courage',
  'calm': 'Calm',
  'hope': 'Hope',
  'joy': 'Joy',
  'kind': 'Kindness',
  'create': 'Creating',
  'wonder': 'Wonder',
};

const dadJokes = [
  DailyLine(
    'j1',
    'food',
    "I'm reading a book about anti-gravity.",
    "It's impossible to put down.",
  ),
  DailyLine(
    'j2',
    'science',
    "Why don't skeletons fight each other?",
    "They don't have the guts.",
  ),
  DailyLine('j3', 'food', "What do you call a fake noodle?", "An impasta."),
  DailyLine(
    'j4',
    'puns',
    "Why did the scarecrow win an award?",
    "Because he was outstanding in his field.",
  ),
  DailyLine(
    'j5',
    'puns',
    "I only know 25 letters of the alphabet.",
    "I don't know y.",
  ),
  DailyLine(
    'j6',
    'food',
    "What did the grape do when it got stepped on?",
    "Nothing. It just let out a little wine.",
  ),
  DailyLine(
    'j7',
    'animals',
    "What do you call a fish wearing a bowtie?",
    "Sofishticated.",
  ),
  DailyLine(
    'j8',
    'puns',
    "I used to hate facial hair...",
    "but then it grew on me.",
  ),
  DailyLine(
    'j9',
    'animals',
    "Why do cows wear bells?",
    "Because their horns don't work.",
  ),
  DailyLine(
    'j10',
    'food',
    "I'm on a seafood diet.",
    "I see food and I eat it.",
  ),
  DailyLine(
    'j11',
    'science',
    "Why can't you trust an atom?",
    "Because they make up everything.",
  ),
  DailyLine(
    'j12',
    'food',
    "What do you call cheese that isn't yours?",
    "Nacho cheese.",
  ),
  DailyLine(
    'j13',
    'animals',
    "What do you call a bear with no teeth?",
    "A gummy bear.",
  ),
  DailyLine(
    'j14',
    'home',
    "Why did the coffee file a police report?",
    "It got mugged.",
  ),
  DailyLine('j15', 'puns', "How do you organize a space party?", "You planet."),
  DailyLine(
    'j16',
    'animals',
    "What do you call a sleeping bull?",
    "A bulldozer.",
  ),
  DailyLine(
    'j17',
    'tech',
    "Why did the computer go to the doctor?",
    "It had a virus.",
  ),
  DailyLine(
    'j18',
    'puns',
    "Why couldn't the bicycle stand up by itself?",
    "It was two tired.",
  ),
  DailyLine(
    'j19',
    'puns',
    "I would tell you a construction joke...",
    "but I'm still working on it.",
  ),
  DailyLine(
    'j20',
    'food',
    "Why did the cookie go to the hospital?",
    "Because it felt crummy.",
  ),
  DailyLine(
    'j21',
    'animals',
    "Why don't seagulls fly over the bay?",
    "Because then they'd be bagels.",
  ),
  DailyLine(
    'j22',
    'home',
    "Did you hear about the restaurant on the moon?",
    "Great food, no atmosphere.",
  ),
  DailyLine(
    'j23',
    'science',
    "What did the ocean say to the beach?",
    "Nothing, it just waved.",
  ),
  DailyLine('j24', 'work', "I used to be a banker...", "but I lost interest."),
  DailyLine(
    'j25',
    'music',
    "What's a skeleton's favorite instrument?",
    "The trom-bone.",
  ),
  DailyLine(
    'j26',
    'food',
    "What do you call a sad strawberry?",
    "A blueberry.",
  ),
  DailyLine(
    'j27',
    'puns',
    "I'm terrified of elevators...",
    "so I'm taking steps to avoid them.",
  ),
  DailyLine(
    'j28',
    'animals',
    "What do you call a pig that does karate?",
    "A pork chop.",
  ),
  DailyLine(
    'j29',
    'tech',
    "Why was the cell phone wearing glasses?",
    "It lost its contacts.",
  ),
  DailyLine(
    'j30',
    'food',
    "Why did the tomato blush?",
    "Because it saw the salad dressing.",
  ),
  DailyLine(
    'j31',
    'home',
    "I ordered a chicken and an egg online.",
    "I'll let you know which comes first.",
  ),
  DailyLine(
    'j32',
    'science',
    "Why is the math book so sad?",
    "It has too many problems.",
  ),
  DailyLine(
    'j33',
    'sports',
    "Why did the golfer bring two pairs of pants?",
    "In case he got a hole in one.",
  ),
  DailyLine(
    'j34',
    'animals',
    "How does a penguin build its house?",
    "Igloos it together.",
  ),
  DailyLine(
    'j35',
    'puns',
    "Did you hear about the guy who invented the knock-knock joke?",
    "He won the no-bell prize.",
  ),
  DailyLine(
    'j36',
    'food',
    "Why don't eggs tell jokes?",
    "They'd crack each other up.",
  ),
  DailyLine(
    'j37',
    'animals',
    "What do you call a dinosaur that is sleeping?",
    "A dino-snore.",
  ),
  DailyLine(
    'j38',
    'music',
    "How do you make a tissue dance?",
    "Put a little boogie in it.",
  ),
  DailyLine(
    'j39',
    'home',
    "Why did the picture go to jail?",
    "Because it was framed.",
  ),
  DailyLine(
    'j40',
    'tech',
    "I told my computer I needed a break.",
    "Now it won't stop sending me Kit-Kat ads.",
  ),
  DailyLine(
    'j41',
    'animals',
    "What do you call a dog that does magic tricks?",
    "A labracadabrador.",
  ),
  DailyLine(
    'j42',
    'animals',
    "Why are fish so smart?",
    "Because they live in schools.",
  ),
  DailyLine(
    'j43',
    'puns',
    "I gave all my dead batteries away today.",
    "Free of charge.",
  ),
  DailyLine(
    'j44',
    'animals',
    "What kind of shoes do frogs wear?",
    "Open toad.",
  ),
  DailyLine(
    'j45',
    'animals',
    "What do you call an alligator in a vest?",
    "An investigator.",
  ),
  DailyLine(
    'j46',
    'work',
    "I got fired from the calendar factory.",
    "All I did was take a day off.",
  ),
  DailyLine(
    'j47',
    'home',
    "Why do you never see elephants hiding in trees?",
    "Because they're really good at it.",
  ),
  DailyLine(
    'j48',
    'puns',
    "What time did the man go to the dentist?",
    "Tooth hurt-y.",
  ),
  DailyLine(
    'j49',
    'food',
    "Why do melons have weddings?",
    "Because they cantaloupe.",
  ),
  DailyLine(
    'j50',
    'animals',
    "What do you call a cow with no legs?",
    "Ground beef.",
  ),
  DailyLine('j51', 'science', "How does the moon cut his hair?", "Eclipse it."),
  DailyLine(
    'j52',
    'sports',
    "Why did the football coach go to the bank?",
    "To get his quarter back.",
  ),
  DailyLine(
    'j53',
    'animals',
    "What do you call a lazy kangaroo?",
    "A pouch potato.",
  ),
  DailyLine(
    'j54',
    'home',
    "I'm so good at sleeping...",
    "I can do it with my eyes closed.",
  ),
  DailyLine(
    'j55',
    'puns',
    "Why did the invisible man turn down the job offer?",
    "He couldn't see himself doing it.",
  ),
  DailyLine(
    'j56',
    'puns',
    "What do you get when you cross a snowman and a vampire?",
    "Frostbite.",
  ),
  DailyLine(
    'j57',
    'work',
    "What do you call a factory that makes okay products?",
    "A satisfactory.",
  ),
  DailyLine(
    'j58',
    'science',
    "What did the zero say to the eight?",
    "Nice belt.",
  ),
  DailyLine(
    'j59',
    'animals',
    "Why did the cow go to outer space?",
    "To see the moooon.",
  ),
  DailyLine(
    'j60',
    'food',
    "Why did the banana go to the doctor?",
    "It wasn't peeling well.",
  ),
  DailyLine(
    'j61',
    'puns',
    "Want to hear a joke about paper?",
    "Never mind, it's tearable.",
  ),
  DailyLine(
    'j62',
    'puns',
    "What do you call a man with a rubber toe?",
    "Roberto.",
  ),
  DailyLine(
    'j63',
    'music',
    "Why did the musician get locked out?",
    "He couldn't find the right key.",
  ),
  DailyLine(
    'j64',
    'tech',
    "Why do programmers prefer dark mode?",
    "Because light attracts bugs.",
  ),
  DailyLine(
    'j65',
    'sports',
    "Why are basketball players messy eaters?",
    "They're always dribbling.",
  ),
  DailyLine(
    'j66',
    'animals',
    "What do you call a fish with no eyes?",
    "A fsh.",
  ),
  DailyLine(
    'j67',
    'food',
    "What did the lettuce say to the celery?",
    "Quit stalking me.",
  ),
  DailyLine(
    'j68',
    'puns',
    "I'm reading a book on the history of glue.",
    "I just can't seem to put it down.",
  ),
  DailyLine(
    'j69',
    'home',
    "What did the buffalo say when his son left for college?",
    "Bison.",
  ),
  DailyLine(
    'j70',
    'work',
    "I asked my dog what two minus two is.",
    "He said nothing.",
  ),
  DailyLine(
    'j71',
    'puns',
    "What do you call a belt made of watches?",
    "A waist of time.",
  ),
  DailyLine(
    'j72',
    'animals',
    "Why do ducks have feathers?",
    "To cover their butt quacks.",
  ),
  DailyLine(
    'j73',
    'tech',
    "There are 10 kinds of people in this world.",
    "Those who understand binary and those who don't.",
  ),
  DailyLine('j74', 'home', "What does a house wear?", "Address."),
  DailyLine(
    'j75',
    'animals',
    "Why can't a leopard hide?",
    "Because he's always spotted.",
  ),
  DailyLine(
    'j76',
    'food',
    "Why don't oysters donate to charity?",
    "Because they're shellfish.",
  ),
  DailyLine(
    'j77',
    'science',
    "Why did the sun go to school?",
    "To get brighter.",
  ),
  DailyLine(
    'j78',
    'puns',
    "I don't trust stairs.",
    "They're always up to something.",
  ),
  DailyLine(
    'j79',
    'puns',
    "Dad, can you put my shoes on?",
    "No, I don't think they'll fit me.",
  ),
  DailyLine('j80', 'animals', "What's brown and sticky?", "A stick."),
  DailyLine(
    'j81',
    'food',
    "What do you call a potato wearing glasses?",
    "A spec-tater.",
  ),
  DailyLine(
    'j82',
    'work',
    "Did you hear about the claustrophobic astronaut?",
    "He just needed a little space.",
  ),
  DailyLine(
    'j83',
    'tech',
    "How does a computer get drunk?",
    "It takes screenshots.",
  ),
  DailyLine(
    'j84',
    'sports',
    "What's a ghost's favorite position in soccer?",
    "Ghoul keeper.",
  ),
  DailyLine(
    'j85',
    'puns',
    "What do you call a parade of rabbits hopping backwards?",
    "A receding hare-line.",
  ),
  DailyLine(
    'j86',
    'puns',
    "What do you call a fake stone in Ireland?",
    "A sham rock.",
  ),
  DailyLine(
    'j87',
    'home',
    "Why did the man put his money in the freezer?",
    "He wanted cold, hard cash.",
  ),
  DailyLine(
    'j88',
    'science',
    "What kind of tree fits in your hand?",
    "A palm tree.",
  ),
  DailyLine(
    'j89',
    'animals',
    "What do you call a deer with no eyes?",
    "No idea.",
  ),
  DailyLine(
    'j90',
    'music',
    "Why did the chicken join a band?",
    "Because it had the drumsticks.",
  ),
  DailyLine(
    'j91',
    'work',
    "I told my wife she was drawing her eyebrows too high.",
    "She looked surprised.",
  ),
  DailyLine('j92', 'food', "How do you make an egg roll?", "You push it."),
  DailyLine(
    'j93',
    'tech',
    "Why was the robot so tired after the road trip?",
    "It had a hard drive.",
  ),
  DailyLine(
    'j94',
    'puns',
    "I was going to tell a time-traveling joke...",
    "but you didn't like it.",
  ),
  DailyLine(
    'j95',
    'puns',
    "I used to play piano by ear...",
    "now I use my hands.",
  ),
  DailyLine('j96', 'home', "What do you call a man who can't stand?", "Neil."),
];

const dailyQuotes = [
  DailyLine(
    'q1',
    'growth',
    "A journey of a thousand miles begins with a single step.",
    "Lao Tzu",
  ),
  DailyLine(
    'q2',
    'courage',
    "The best way out is always through.",
    "Robert Frost",
  ),
  DailyLine(
    'q3',
    'wonder',
    "Not all those who wander are lost.",
    "J.R.R. Tolkien",
  ),
  DailyLine(
    'q4',
    'hope',
    "Hope is the thing with feathers that perches in the soul.",
    "Emily Dickinson",
  ),
  DailyLine(
    'q5',
    'courage',
    "Do what you can, with what you have, where you are.",
    "Theodore Roosevelt",
  ),
  DailyLine(
    'q6',
    'growth',
    "Act as if what you do makes a difference. It does.",
    "William James",
  ),
  DailyLine(
    'q7',
    'courage',
    "Nothing in life is to be feared, it is only to be understood.",
    "Marie Curie",
  ),
  DailyLine(
    'q8',
    'hope',
    "We may encounter many defeats but we must not be defeated.",
    "Maya Angelou",
  ),
  DailyLine(
    'q9',
    'joy',
    "If you have good thoughts they will shine out of your face like sunbeams and you will always look lovely.",
    "Roald Dahl",
  ),
  DailyLine(
    'q10',
    'courage',
    "You're braver than you believe, stronger than you seem, and smarter than you think.",
    "Christopher Robin",
  ),
  DailyLine(
    'q11',
    'growth',
    "The best preparation for tomorrow is doing your best today.",
    "H. Jackson Brown Jr.",
  ),
  DailyLine(
    'q12',
    'courage',
    "I am not afraid of storms, for I am learning how to sail my ship.",
    "Louisa May Alcott",
  ),
  DailyLine(
    'q13',
    'create',
    "You can't use up creativity. The more you use, the more you have.",
    "Maya Angelou",
  ),
  DailyLine(
    'q14',
    'create',
    "Imagination is more important than knowledge.",
    "Albert Einstein",
  ),
  DailyLine(
    'q15',
    'growth',
    "Life is like riding a bicycle. To keep your balance you must keep moving.",
    "Albert Einstein",
  ),
  DailyLine(
    'q16',
    'growth',
    "Well done is better than well said.",
    "Benjamin Franklin",
  ),
  DailyLine(
    'q17',
    'growth',
    "Energy and persistence conquer all things.",
    "Benjamin Franklin",
  ),
  DailyLine(
    'q18',
    'kind',
    "No act of kindness, no matter how small, is ever wasted.",
    "Aesop",
  ),
  DailyLine(
    'q19',
    'joy',
    "Happiness is not something ready made. It comes from your own actions.",
    "Dalai Lama",
  ),
  DailyLine(
    'q20',
    'courage',
    "Do one thing every day that scares you.",
    "Mary Schmich",
  ),
  DailyLine(
    'q21',
    'calm',
    "Almost everything will work again if you unplug it for a few minutes, including you.",
    "Anne Lamott",
  ),
  DailyLine(
    'q22',
    'calm',
    "Nature does not hurry, yet everything is accomplished.",
    "Lao Tzu",
  ),
  DailyLine(
    'q23',
    'calm',
    "Feelings come and go like clouds in a windy sky. Conscious breathing is my anchor.",
    "Thich Nhat Hanh",
  ),
  DailyLine(
    'q24',
    'courage',
    "You must do the thing you think you cannot do.",
    "Eleanor Roosevelt",
  ),
  DailyLine(
    'q25',
    'courage',
    "Courage is grace under pressure.",
    "Ernest Hemingway",
  ),
  DailyLine(
    'q26',
    'calm',
    "Have patience with all things, but first of all with yourself.",
    "Saint Francis de Sales",
  ),
  DailyLine(
    'q27',
    'courage',
    "A ship in harbor is safe, but that is not what ships are built for.",
    "John A. Shedd",
  ),
  DailyLine(
    'q28',
    'kind',
    "What you do makes a difference, and you have to decide what kind of difference you want to make.",
    "Jane Goodall",
  ),
  DailyLine(
    'q29',
    'kind',
    "If you want to lift yourself up, lift up someone else.",
    "Booker T. Washington",
  ),
  DailyLine('q30', 'kind', "We rise by lifting others.", "Robert G. Ingersoll"),
  DailyLine(
    'q31',
    'create',
    "The best way to predict the future is to invent it.",
    "Alan Kay",
  ),
  DailyLine(
    'q32',
    'create',
    "Make it work, make it right, make it fast.",
    "Kent Beck",
  ),
  DailyLine(
    'q33',
    'create',
    "Simplicity is prerequisite for reliability.",
    "Edsger W. Dijkstra",
  ),
  DailyLine(
    'q34',
    'create',
    "The scariest moment is always just before you start.",
    "Stephen King",
  ),
  DailyLine(
    'q35',
    'create',
    "You can't wait for inspiration. You have to go after it with a club.",
    "Jack London",
  ),
  DailyLine(
    'q36',
    'joy',
    "Joy is the simplest form of gratitude.",
    "Karl Barth",
  ),
  DailyLine(
    'q37',
    'joy',
    "Enjoy the little things, for one day you may look back and realize they were the big things.",
    "Robert Brault",
  ),
  DailyLine(
    'q38',
    'joy',
    "Laughter is the shortest distance between two people.",
    "Victor Borge",
  ),
  DailyLine(
    'q39',
    'growth',
    "Start where you are. Use what you have. Do what you can.",
    "Arthur Ashe",
  ),
  DailyLine(
    'q40',
    'hope',
    "Tough times never last, but tough people do.",
    "Robert H. Schuller",
  ),
  DailyLine(
    'q41',
    'growth',
    "Fall seven times, stand up eight.",
    "Japanese proverb",
  ),
  DailyLine(
    'q42',
    'growth',
    "The man who moves a mountain begins by carrying away small stones.",
    "Proverb",
  ),
  DailyLine(
    'q43',
    'calm',
    "It does not matter how slowly you go, as long as you do not stop.",
    "Proverb",
  ),
  DailyLine('q44', 'growth', "Progress, not perfection.", ""),
  DailyLine(
    'q45',
    'growth',
    "Small steps every day add up to big changes.",
    "",
  ),
  DailyLine('q46', 'joy', "Today is a good day to have a good day.", ""),
  DailyLine('q47', 'create', "Done is better than perfect.", ""),
  DailyLine('q48', 'growth', "One day or day one. You decide.", ""),
  DailyLine(
    'q49',
    'calm',
    "Rest is not idleness. It's how you get the strength to begin again.",
    "",
  ),
  DailyLine(
    'q50',
    'kind',
    "Be kind to yourself. You're doing better than you think.",
    "",
  ),
  DailyLine(
    'q51',
    'hope',
    "Every day may not be good, but there's something good in every day.",
    "",
  ),
  DailyLine(
    'q52',
    'calm',
    "You don't have to see the whole staircase. Just take the next step.",
    "",
  ),
  DailyLine(
    'q53',
    'create',
    "Anything worth doing is worth doing badly at first.",
    "",
  ),
  DailyLine('q54', 'joy', "Find joy in the ordinary.", ""),
  DailyLine('q55', 'hope', "The sun will rise and we will try again.", ""),
];

/// Today's line of a kind, picked from [all]: never one you rated down,
/// not one seen lately, and kinds you rate up come up more often
/// (kinds you rate down, less). The same all day for the same [seed].
DailyLine pickLine(
  List<DailyLine> all, {
  required Map<String, int> ratings,
  required List<String> recent,
  required int seed,
}) {
  // How you feel about each kind: +1 / -1 per rating.
  final byTag = <String, int>{};
  for (final l in all) {
    final r = ratings[l.id];
    if (r != null) byTag[l.tag] = (byTag[l.tag] ?? 0) + r.sign;
  }
  var pool = [
    for (final l in all)
      if ((ratings[l.id] ?? 0) >= 0 && !recent.contains(l.id)) l,
  ];
  if (pool.isEmpty) {
    pool = [
      for (final l in all)
        if ((ratings[l.id] ?? 0) >= 0) l,
    ];
  }
  if (pool.isEmpty) pool = all;
  double weight(DailyLine l) {
    final w = 1 + 0.5 * (byTag[l.tag] ?? 0);
    // Liked ones may come back now and then.
    final liked = (ratings[l.id] ?? 0) > 0 ? 0.6 : 1.0;
    return w.clamp(0.15, 4.0) * liked;
  }

  final total = pool.fold<double>(0, (a, l) => a + weight(l));
  // A small, steady random number from the seed (same all day).
  var x = (seed * 2654435761) & 0xFFFFFFFF;
  x ^= x >> 15;
  x = (x * 2246822519) & 0xFFFFFFFF;
  x ^= x >> 13;
  var at = (x / 0xFFFFFFFF) * total;
  for (final l in pool) {
    at -= weight(l);
    if (at <= 0) return l;
  }
  return pool.last;
}

/// Your taste so far, for the "You like" line: kinds by net rating.
List<(String, int)> tasteOf(List<DailyLine> all, Map<String, int> ratings) {
  final byTag = <String, int>{};
  for (final l in all) {
    final r = ratings[l.id];
    if (r != null) byTag[l.tag] = (byTag[l.tag] ?? 0) + r.sign;
  }
  return byTag.entries.map((e) => (e.key, e.value)).toList()
    ..sort((a, b) => b.$2.compareTo(a.$2));
}
