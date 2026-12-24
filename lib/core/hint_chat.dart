import 'gaming.dart';

/// ✨ Hint chat (build 265): the request sent to Claude's Messages API with
/// the user's own key, and what comes back. Pure Dart, no network here.

/// The model the chat uses.
const hintModel = 'claude-opus-5-6';

/// Quick asks on the ✨ Stuck? card and above the chat box.
const hintQuick = [
  ('Small hint', 'Give me one small hint only, no more.'),
  ('Where do I go?', 'Where do I go next?'),
  ('Boss strategy', 'How do I beat the boss I am on?'),
  ('Full guide', 'Walk me through this part step by step.'),
];

class HintTurn {
  const HintTurn({
    required this.user,
    required this.text,
    this.images = const [],
    this.raw,
    this.at,
  });

  /// true = you, false = Claude.
  final bool user;
  final String text;

  /// Your pictures: paths of the app's own small copies.
  final List<String> images;

  /// Claude's reply exactly as it came (content blocks), sent back
  /// unchanged on the next question as the API expects.
  final List<Object?>? raw;
  final DateTime? at;

  Map<String, Object?> toJson() => {
    'u': user,
    't': text,
    if (images.isNotEmpty) 'i': images,
    if (raw != null) 'r': raw,
    if (at != null) 'at': at!.toIso8601String(),
  };

  static HintTurn? fromJson(Object? j) {
    if (j is! Map || j['t'] is! String) return null;
    return HintTurn(
      user: j['u'] == true,
      text: j['t'] as String,
      images: [
        for (final x in (j['i'] as List?) ?? const [])
          if (x is String) x,
      ],
      raw: j['r'] is List ? j['r'] as List<Object?> : null,
      at: DateTime.tryParse('${j['at']}'),
    );
  }
}

/// The instructions Claude gets: who you are in the game and how to help.
String hintSystem(Game g, {bool spoilers = false, String device = ''}) {
  final b = StringBuffer()
    ..writeln(
      'You help someone who is stuck in a video game. Answer for the '
      'game named below. Be warm and brief: a few short sentences or a '
      'short numbered list, written for reading on a phone.',
    )
    ..writeln(
      spoilers
          ? 'Spoilers are fine if they help.'
          : 'No spoilers: never reveal story twists, endings, or anything '
                'past where they are. Give the smallest hint that gets them '
                'moving, and offer more if they want it.',
    )
    ..writeln(
      'If a picture is attached, it is a screenshot or a photo of their '
      'screen: use it to work out where they are. If you are not sure '
      'which part of the game they mean, ask one short question.',
    )
    ..writeln()
    ..writeln('Game: ${g.title}');
  if (g.system.isNotEmpty) {
    b.writeln(g.emulated ? 'Console: ${g.system}' : 'Store: ${g.system}');
  }
  if (device.isNotEmpty) b.writeln('Playing on: $device');
  if (g.progress > 0) b.writeln('Story progress: about ${g.progress}%');
  if (g.hours > 0) b.writeln('Hours played: ${g.hours}');
  if (g.leftOff.isNotEmpty) b.writeln('Where they left off: ${g.leftOff}');
  if (g.tips.isNotEmpty) {
    b.writeln('Tips they already saved: ${g.tips.join(' | ')}');
  }
  return b.toString().trim();
}

/// The Messages API request. [images] maps a picture path to its base64
/// JPEG (pictures whose bytes are missing are left out).
Map<String, Object?> hintRequest(
  Game g,
  List<HintTurn> turns, {
  Map<String, String> images = const {},
  bool spoilers = false,
  String device = '',
}) => {
  'model': hintModel,
  'max_tokens': 4000,
  'thinking': {'type': 'adaptive'},
  'output_config': {'effort': 'medium'},
  // A declined answer is retried on another model in the same call.
  'fallbacks': 'default',
  'system': hintSystem(g, spoilers: spoilers, device: device),
  'messages': [
    for (final t in turns)
      if (t.user)
        {
          'role': 'user',
          'content': [
            for (final p in t.images)
              if (images[p] != null)
                {
                  'type': 'image',
                  'source': {
                    'type': 'base64',
                    'media_type': 'image/jpeg',
                    'data': images[p],
                  },
                },
            {'type': 'text', 'text': t.text.isEmpty ? '(see picture)' : t.text},
          ],
        }
      else if (t.raw != null)
        {'role': 'assistant', 'content': t.raw}
      else
        {'role': 'assistant', 'content': t.text},
  ],
};

/// What came back: Claude's turn, or a problem to show.
sealed class HintReply {
  const HintReply();
}

class HintAnswer extends HintReply {
  const HintAnswer(this.turn);
  final HintTurn turn;
}

class HintProblem extends HintReply {
  const HintProblem(this.message, {this.badKey = false});
  final String message;
  final bool badKey;
}

/// Reads a Messages API answer (status code + JSON body).
HintReply parseHintReply(int status, Object? body, DateTime now) {
  if (status == 401 || status == 403) {
    return const HintProblem(
      'Your Anthropic key wasn\'t accepted. Check it in ✨ settings.',
      badKey: true,
    );
  }
  if (status == 429) {
    return const HintProblem(
      'Too many questions at once. Try again in a minute.',
    );
  }
  if (status == 529 || status >= 500) {
    return const HintProblem('Claude is busy right now. Try again soon.');
  }
  if (status == 400 && body is Map) {
    final e = body['error'];
    final m = e is Map ? '${e['message'] ?? ''}' : '';
    if (m.toLowerCase().contains('credit')) {
      return const HintProblem(
        'Your Anthropic account is out of credit. Add some in the '
        'Claude Console, then ask again.',
      );
    }
    return HintProblem('Claude couldn\'t read that question. $m'.trim());
  }
  if (status != 200 || body is! Map) {
    return HintProblem('Something went wrong ($status).');
  }
  final content = body['content'];
  final blocks = content is List ? content : const [];
  final text = [
    for (final b in blocks)
      if (b is Map && b['type'] == 'text' && b['text'] is String)
        b['text'] as String,
  ].join('\n\n').trim();
  final stop = body['stop_reason'];
  if (stop == 'refusal') {
    return const HintProblem(
      'Claude can\'t help with that one. Try asking another way.',
    );
  }
  if (text.isEmpty) {
    return const HintProblem('Claude didn\'t answer. Try again.');
  }
  return HintAnswer(
    HintTurn(
      user: false,
      text: stop == 'max_tokens' ? '$text…' : text,
      raw: List<Object?>.of(blocks),
      at: now,
    ),
  );
}

/// Keeps a chat to its newest [keep] turns, starting on one of yours.
List<HintTurn> trimHints(List<HintTurn> turns, {int keep = 30}) {
  if (turns.length <= keep) return turns;
  var t = turns.sublist(turns.length - keep);
  while (t.isNotEmpty && !t.first.user) {
    t = t.sublist(1);
  }
  return t;
}
