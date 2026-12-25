import 'dart:convert';

/// Build 318: a picture Claude made for you to look at (a mockup, a
/// choice of colors…), listed in the repo's `.calm/status.json`:
///
/// "renders": [{"id": "r-release-sheet", "title": "Release day sheet",
///   "image": ".calm/renders/r-release-sheet.webp",
///   "options": ["Page indigo", "Neon edge"], "about": "Release calendar
///   bug", "build": 314, "added": "2026-12-25T10:00:00Z"}]
///
/// Options get the letters A, B, C… in order. The picture comes from the
/// same branch the note was read from, on GitHub's public file host.
class VibeRender {
  const VibeRender({
    required this.id,
    required this.title,
    required this.image,
    this.options = const [],
    this.about = '',
    this.build = 0,
    this.added,
    this.branch = '',
    this.closed = false,
    this.pick = -1,
    this.notes = '',
    this.answered,
    this.file = '',
    this.reopened = false,
    this.good = '',
    this.bad = '',
    this.idea = '',
    this.mix = const [],
    this.none = false,
  });

  /// Build 351: options you mixed (two or more), or "none of these".
  final List<int> mix;
  final bool none;

  /// Build 349: your 👍 what's good and 👎 what to change.
  final String good;
  final String bad;

  /// Build 349: the idea it's for (Claude's `idea`: the idea's title or
  /// its id), so it shows in that idea's Discussion log.
  final String idea;

  /// Build 328: you put it back under Waiting ("Republish"); it stays
  /// there even after Claude takes it off the status note.
  final bool reopened;

  /// The picture saved on this phone ('' = not yet).
  final String file;

  final String id;
  final String title;

  /// Path in the repo, always under `.calm/renders/`.
  final String image;
  final List<String> options;

  /// The bug or idea it's for.
  final String about;
  final int build;
  final DateTime? added;

  /// The branch it was read from (where its picture is).
  final String branch;

  /// Claude took it off the list (e.g. you answered in the chat).
  final bool closed;

  /// Your answer: the option picked (-1 none) and notes.
  final int pick;
  final String notes;
  final DateTime? answered;

  bool get waiting => answered == null && !closed;

  /// Back under Waiting, your last pick and notes kept to start from.
  VibeRender reopen() => VibeRender(
    id: id,
    title: title,
    image: image,
    options: options,
    about: about,
    build: build,
    added: added,
    branch: branch,
    pick: pick,
    notes: notes,
    file: file,
    reopened: true,
    good: good,
    bad: bad,
    idea: idea,
    mix: mix,
    none: none,
  );

  static const _letters = 'ABCDEFGHIJ';
  static String letter(int i) => i >= 0 && i < 10 ? _letters[i] : '${i + 1}';

  /// Safe ids and paths only: no leaving `.calm/renders/`.
  static final _idOk = RegExp(r'^[A-Za-z0-9._-]{1,80}$');
  static final _pathOk = RegExp(
    r'^\.calm/renders/[A-Za-z0-9._-]{1,100}\.(png|jpe?g|webp)$',
  );

  /// The picture's address for [repo].
  Uri? imageUri(String repo) {
    if (branch.isEmpty || !_pathOk.hasMatch(image) || image.contains('..')) {
      return null;
    }
    return Uri.parse(
      'https://raw.githubusercontent.com/$repo/'
      '${Uri.encodeComponent(branch).replaceAll('%2F', '/')}/$image',
    );
  }

  /// The text sent back to Claude.
  /// [extra]: build 323's marks and #tag meanings, one per line.
  String answerText({
    int? pick,
    String? notes,
    String? good,
    String? bad,
    List<int>? mix,
    bool? none,
    List<String> extra = const [],
  }) {
    final p = pick ?? this.pick;
    final mx = [
      for (final i in mix ?? this.mix)
        if (i >= 0 && i < options.length) i,
    ];
    final no = none ?? this.none;
    final n = (notes ?? this.notes).trim();
    final g = (good ?? this.good).trim();
    final b = (bad ?? this.bad).trim();
    return [
      '🖼️ Render answer: $title ($id)',
      if (no)
        'None of these: please try other ideas.'
      else if (mx.length > 1)
        'Mix: ${[for (final i in mx) '${letter(i)} · ${options[i]}'].join(' + ')}'
      else if (p >= 0 && p < options.length)
        'Pick: ${letter(p)} · ${options[p]}',
      if (g.isNotEmpty) '👍 Good: $g',
      if (b.isNotEmpty) '👎 Change: $b',
      if (n.isNotEmpty) 'Notes: $n',
      if ((p < 0 || p >= options.length) &&
          !no &&
          mx.length < 2 &&
          n.isEmpty &&
          g.isEmpty &&
          b.isEmpty &&
          extra.isEmpty)
        'Looks good.',
      if (extra.isNotEmpty) ...['', ...extra],
    ].join('\n');
  }

  static VibeRender? parse(Object? j, {String branch = ''}) {
    if (j is! Map) return null;
    final id = '${j['id'] ?? ''}'.trim();
    final image = '${j['image'] ?? ''}'.trim();
    if (!_idOk.hasMatch(id) || !_pathOk.hasMatch(image)) return null;
    String s(String k) => j[k] is String ? (j[k] as String).trim() : '';
    final title = s('title');
    return VibeRender(
      id: id,
      title: title.isEmpty ? id : title,
      image: image,
      options: [
        if (j['options'] case final List l)
          for (final o in l.take(10))
            if ('$o'.trim().isNotEmpty) '$o'.trim(),
      ],
      about: s('about'),
      build: (j['build'] as num?)?.toInt() ?? 0,
      added: DateTime.tryParse(s('added')),
      branch: j['br'] is String ? j['br'] as String : branch,
      closed: j['x'] == true,
      pick: (j['pk'] as num?)?.toInt() ?? -1,
      notes: s('nt'),
      answered: DateTime.tryParse(s('at')),
      file: s('f'),
      reopened: j['ro'] == true,
      good: s('gd'),
      bad: s('bd'),
      idea: s('idea').length > 160 ? s('idea').substring(0, 160) : s('idea'),
      mix: [
        if (j['mx'] case final List l)
          for (final x in l.take(10))
            if (x is num) x.toInt(),
      ],
      none: j['no'] == true,
    );
  }

  /// Saved form (Claude's fields plus what's yours).
  Map<String, Object?> toJson() => {
    'id': id,
    'title': title,
    'image': image,
    if (options.isNotEmpty) 'options': options,
    if (about.isNotEmpty) 'about': about,
    if (build > 0) 'build': build,
    if (added != null) 'added': added!.toUtc().toIso8601String(),
    if (branch.isNotEmpty) 'br': branch,
    if (closed) 'x': true,
    if (pick >= 0) 'pk': pick,
    if (notes.isNotEmpty) 'nt': notes,
    if (answered != null) 'at': answered!.toUtc().toIso8601String(),
    if (file.isNotEmpty) 'f': file,
    if (reopened) 'ro': true,
    if (good.isNotEmpty) 'gd': good,
    if (bad.isNotEmpty) 'bd': bad,
    if (idea.isNotEmpty) 'idea': idea,
    if (mix.isNotEmpty) 'mx': mix,
    if (none) 'no': true,
  };

  /// The options you chose: the mix, else the pick (none: empty).
  List<int> get chosen => none
      ? const []
      : mix.length > 1
      ? [
          for (final i in mix)
            if (i >= 0 && i < options.length) i,
        ]
      : [if (pick >= 0 && pick < options.length) pick];

  /// The decision you made, in a line ('' = not answered).
  String get decision {
    if (answered == null) return '';
    final c = chosen;
    final p = none
        ? 'None of these'
        : c.length > 1
        ? 'Mixed ${[for (final i in c) letter(i)].join(' + ')}'
        : c.length == 1
        ? 'Picked ${letter(c.single)} · ${options[c.single]}'
        : '';
    return [
      if (p.isNotEmpty) p,
      if (good.isNotEmpty) '👍 $good',
      if (bad.isNotEmpty) '👎 $bad',
      if (notes.isNotEmpty) '“$notes”',
      if (p.isEmpty && good.isEmpty && bad.isEmpty && notes.isEmpty)
        'Looks good',
    ].join(' · ');
  }

  VibeRender copyWith({
    String? title,
    String? image,
    List<String>? options,
    String? about,
    int? build,
    DateTime? added,
    String? branch,
    bool? closed,
    int? pick,
    String? notes,
    DateTime? answered,
    String? file,
    bool? reopened,
    String? good,
    String? bad,
    String? idea,
    List<int>? mix,
    bool? none,
  }) => VibeRender(
    id: id,
    title: title ?? this.title,
    image: image ?? this.image,
    options: options ?? this.options,
    about: about ?? this.about,
    build: build ?? this.build,
    added: added ?? this.added,
    branch: branch ?? this.branch,
    closed: closed ?? this.closed,
    pick: pick ?? this.pick,
    notes: notes ?? this.notes,
    answered: answered ?? this.answered,
    file: file ?? this.file,
    reopened: reopened ?? this.reopened,
    good: good ?? this.good,
    bad: bad ?? this.bad,
    idea: idea ?? this.idea,
    mix: mix ?? this.mix,
    none: none ?? this.none,
  );
}

/// The renders listed in a status note (read from [branch]).
List<VibeRender> parseRenders(Object? list, {String branch = ''}) => [
  if (list is List)
    for (final r in list.take(30)) ?VibeRender.parse(r, branch: branch),
];

/// Merges what the notes list now ([fresh], from every branch read) into
/// what you've seen ([had]). New ones come first; ones no longer listed
/// close (they reopen if they come back); your answers are kept. At most
/// [keep] are kept, waiting ones first. Returns (all, the new ones).
(List<VibeRender>, List<VibeRender>) mergeRenders(
  List<VibeRender> had,
  List<VibeRender> fresh, {
  int keep = 60,
}) {
  final byId = {for (final r in fresh) r.id: r};
  final added = <VibeRender>[];
  final out = <VibeRender>[];
  for (final r in fresh) {
    if (!had.any((h) => h.id == r.id) && !added.any((a) => a.id == r.id)) {
      added.add(r);
    }
  }
  out.addAll(added);
  for (final h in had) {
    final f = byId[h.id];
    out.add(
      f == null
          ? (h.closed || (h.reopened && h.answered == null)
                ? h
                : h.copyWith(closed: true))
          : h.copyWith(
              title: f.title,
              image: f.image,
              file: f.image == h.image && f.branch == h.branch ? null : '',
              options: f.options,
              about: f.about,
              build: f.build,
              added: f.added,
              branch: f.branch,
              closed: false,
              idea: f.idea,
            ),
    );
  }
  if (out.length > keep) {
    final waiting = out.where((r) => r.waiting).toList();
    final rest = out.where((r) => !r.waiting).toList();
    return ([...waiting, ...rest].take(keep).toList(), added);
  }
  return (out, added);
}

List<VibeRender> decodeRenders(String? raw) {
  if (raw == null || raw.isEmpty) return const [];
  try {
    return parseRenders(jsonDecode(raw));
  } catch (_) {
    return const [];
  }
}

String encodeRenders(List<VibeRender> rs) =>
    jsonEncode([for (final r in rs) r.toJson()]);

/// "1 render to review", "3 renders to review".
String renderCountText(int n) =>
    n <= 1 ? '1 render to review' : '$n renders to review';
