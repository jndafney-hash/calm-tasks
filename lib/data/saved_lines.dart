import 'dart:convert';

import '../core/daily_lines.dart';
import 'daily_picks.dart';
import 'task_store.dart';

/// Build 332: a joke or quote you saved (from Today) or added yourself.
class SavedLine {
  const SavedLine({
    required this.id,
    required this.kind,
    required this.text,
    this.more = '',
    this.source = '',
    this.tags = const [],
    required this.at,
    this.from = '',
    this.mine = false,
  });

  final String id;

  /// 'j' joke, 'q' quote.
  final String kind;

  /// The setup, or the quote.
  final String text;

  /// The punchline, or who said it.
  final String more;

  /// Where a quote is from (book, film…).
  final String source;
  final List<String> tags;
  final DateTime at;

  /// The built-in line's id when saved from Today ('' = your own).
  final String from;
  final bool mine;

  bool get isJoke => kind == 'j';

  SavedLine copyWith({
    String? text,
    String? more,
    String? source,
    List<String>? tags,
    String? kind,
  }) => SavedLine(
    id: id,
    kind: kind ?? this.kind,
    text: text ?? this.text,
    more: more ?? this.more,
    source: source ?? this.source,
    tags: tags ?? this.tags,
    at: at,
    from: from,
    mine: mine,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'k': kind,
    't': text,
    if (more.isNotEmpty) 'm': more,
    if (source.isNotEmpty) 's': source,
    if (tags.isNotEmpty) 'g': tags,
    'at': at.millisecondsSinceEpoch,
    if (from.isNotEmpty) 'f': from,
    if (mine) 'me': true,
  };

  static SavedLine? fromJson(Object? j) {
    if (j is! Map || j['t'] is! String || j['at'] is! num) return null;
    String s(String k) => j[k] is String ? j[k] as String : '';
    return SavedLine(
      id: '${j['id'] ?? j['at']}',
      kind: s('k') == 'q' ? 'q' : 'j',
      text: j['t'] as String,
      more: s('m'),
      source: s('s'),
      tags: [
        for (final t in (j['g'] as List?) ?? const [])
          if (t is String) t,
      ],
      at: DateTime.fromMillisecondsSinceEpoch((j['at'] as num).toInt()),
      from: s('f'),
      mine: j['me'] == true,
    );
  }

  /// For sharing and copying.
  String get plain => isJoke
      ? [text, if (more.isNotEmpty) more].join('\n')
      : [
          '“$text”',
          if (more.isNotEmpty || source.isNotEmpty)
            '— ${[more, source].where((x) => x.isNotEmpty).join(', ')}',
        ].join('\n');
}

/// Pref `lines.saved` (newest first). The first time it's read, the
/// jokes and quotes you thumbed up before move in.
class SavedLines {
  SavedLines(this.store);
  final TaskStore store;

  List<SavedLine> get all {
    final raw = store.pref('lines.saved');
    if (raw == null) return _fromLikes();
    try {
      final j = jsonDecode(raw);
      return [
        if (j is List)
          for (final x in j) ?SavedLine.fromJson(x),
      ];
    } catch (_) {
      return const [];
    }
  }

  List<SavedLine> _fromLikes() {
    final picks = DailyPicks(store);
    final t = store.now;
    return [
      for (final k in ['j', 'q'])
        for (final (i, l) in picks.liked(k).indexed)
          SavedLine(
            id: 'b-${l.id}',
            kind: k,
            text: l.text,
            more: l.more,
            tags: [l.tag],
            at: t.subtract(Duration(minutes: i)),
            from: l.id,
          ),
    ];
  }

  Future<void> _write(List<SavedLine> l) =>
      store.setPref('lines.saved', jsonEncode([for (final x in l) x.toJson()]));

  bool isSaved(DailyLine l) => all.any((x) => x.from == l.id);

  /// Saves or unsaves a Today line; true if it's saved now.
  Future<bool> toggle(String kind, DailyLine l) async {
    final cur = all;
    if (cur.any((x) => x.from == l.id)) {
      await _write([
        for (final x in cur)
          if (x.from != l.id) x,
      ]);
      return false;
    }
    await _write([
      SavedLine(
        id: 'b-${l.id}',
        kind: kind,
        text: l.text,
        more: l.more,
        tags: [l.tag],
        at: store.now,
        from: l.id,
      ),
      ...cur,
    ]);
    return true;
  }

  Future<void> add(SavedLine l) => _write([l, ...all]);

  Future<void> put(SavedLine l) =>
      _write([for (final x in all) x.id == l.id ? l : x]);

  Future<void> remove(String id) => _write([
    for (final x in all)
      if (x.id != id) x,
  ]);

  Future<void> putBack(SavedLine l) async {
    final cur = [...all, l]..sort((a, b) => b.at.compareTo(a.at));
    await _write(cur);
  }

  /// Search (Notes): text, punchline, who, source or a tag.
  List<SavedLine> find(String q) {
    final s = q.trim().toLowerCase().replaceFirst('#', '');
    if (s.isEmpty) return const [];
    return [
      for (final x in all)
        if ('${x.text} ${x.more} ${x.source} ${x.tags.join(' ')}'
            .toLowerCase()
            .contains(s))
          x,
    ];
  }
}
