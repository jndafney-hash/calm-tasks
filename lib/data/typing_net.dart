import 'dart:convert';

import 'task_store.dart';

/// Build 330: a safety net under every text box. Anything you type that
/// gets to [minChars] is kept here (pref `typing_net`) for [keepDays]
/// days, newest first, at most [limit], one entry per typing session
/// (it grows as you type). Drafts › Recently typed shows them, so words
/// are never lost by backing out, even where a box has no draft of its
/// own. Fields stay clean: nothing here fills a box by itself.
class TypedText {
  const TypedText({
    required this.id,
    required this.text,
    required this.page,
    required this.at,
  });
  final String id;
  final String text;
  final String page;
  final DateTime at;

  Map<String, Object?> toJson() => {
    'id': id,
    't': text,
    'p': page,
    'at': at.millisecondsSinceEpoch,
  };

  static TypedText? fromJson(Object? j) {
    if (j is! Map) return null;
    final t = j['t'];
    final at = j['at'];
    if (t is! String || at is! num) return null;
    return TypedText(
      id: '${j['id'] ?? at}',
      text: t,
      page: j['p'] is String ? j['p'] as String : '',
      at: DateTime.fromMillisecondsSinceEpoch(at.toInt()),
    );
  }
}

class TypingNet {
  TypingNet(this._store);
  final TaskStore _store;

  static const minChars = 20;
  static const keepDays = 7;
  static const limit = 30;

  List<TypedText> get all {
    final now = _store.now;
    try {
      final j = jsonDecode(_store.pref('typing_net') ?? '[]');
      return [
        if (j is List)
          for (final x in j)
            if (TypedText.fromJson(x) case final t?
                when now.difference(t.at).inDays < keepDays)
              t,
      ];
    } catch (_) {
      return const [];
    }
  }

  Future<void> _write(List<TypedText> l) => _store.setQuietPref(
    'typing_net',
    jsonEncode([for (final t in l.take(limit)) t.toJson()]),
  );

  /// Keeps [text] for typing session [id] (replacing what it had).
  /// Too short: nothing (and an earlier, longer copy stays).
  Future<void> keep(String id, String text, {String page = ''}) async {
    final t = text.trim();
    if (t.length < minChars) return;
    final rest = [
      for (final x in all)
        if (x.id != id && x.text != t) x,
    ];
    await _write([
      TypedText(id: id, text: t, page: page, at: _store.now),
      ...rest,
    ]);
  }

  Future<void> remove(String id) => _write([
    for (final x in all)
      if (x.id != id) x,
  ]);

  Future<void> clear() => _write(const []);
}
