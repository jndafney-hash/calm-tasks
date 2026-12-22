import 'dart:convert';

import 'models.dart';

/// A Notes folder. Folders nest (`parentId`), like lists do.
class NoteFolder {
  const NoteFolder({
    required this.id,
    required this.name,
    required this.color,
    this.parentId,
    this.sortOrder = 0,
  });

  final int id;
  final String name;
  final int color;
  final int? parentId;
  final int sortOrder;

  NoteFolder copyWith({
    int? id,
    String? name,
    int? color,
    Object? parentId = _keep,
    int? sortOrder,
  }) => NoteFolder(
    id: id ?? this.id,
    name: name ?? this.name,
    color: color ?? this.color,
    parentId: identical(parentId, _keep) ? this.parentId : parentId as int?,
    sortOrder: sortOrder ?? this.sortOrder,
  );

  Map<String, Object?> toRow() => {
    if (id != 0) 'id': id,
    'name': name,
    'color': color,
    'parent_id': parentId,
    'sort_order': sortOrder,
  };

  static NoteFolder fromRow(Map<String, Object?> r) => NoteFolder(
    id: r['id']! as int,
    name: r['name']! as String,
    color: r['color']! as int,
    parentId: r['parent_id'] as int?,
    sortOrder: (r['sort_order'] as int?) ?? 0,
  );
}

const _keep = Object();

/// A notes folder tree, built once per change.
class FolderTree {
  FolderTree(this.folders) {
    for (final f in folders) {
      (_children[f.parentId] ??= []).add(f);
    }
    for (final l in _children.values) {
      l.sort(
        (a, b) => a.sortOrder != b.sortOrder
            ? a.sortOrder.compareTo(b.sortOrder)
            : a.name.toLowerCase().compareTo(b.name.toLowerCase()),
      );
    }
  }

  final List<NoteFolder> folders;
  final _children = <int?, List<NoteFolder>>{};

  NoteFolder? folder(int? id) {
    if (id == null) return null;
    for (final f in folders) {
      if (f.id == id) return f;
    }
    return null;
  }

  List<NoteFolder> childrenOf(int? id) => _children[id] ?? const [];

  /// [id] and every folder under it.
  Set<int> withDescendants(int id) {
    final out = {id};
    final todo = [id];
    while (todo.isNotEmpty) {
      for (final c in childrenOf(todo.removeLast())) {
        if (out.add(c.id)) todo.add(c.id);
      }
    }
    return out;
  }

  /// Top folder first, ending with [id].
  List<NoteFolder> pathTo(int? id) {
    final out = <NoteFolder>[];
    var f = folder(id);
    final seen = <int>{};
    while (f != null && seen.add(f.id)) {
      out.insert(0, f);
      f = folder(f.parentId);
    }
    return out;
  }

  /// Every folder in tree order, with its depth.
  List<(NoteFolder, int)> flat() {
    final out = <(NoteFolder, int)>[];
    void walk(int? parent, int depth) {
      for (final f in childrenOf(parent)) {
        out.add((f, depth));
        walk(f.id, depth + 1);
      }
    }

    walk(null, 0);
    return out;
  }
}

/// What a rich note holds, read from its Quill delta JSON (a list of
/// `{insert: ..., attributes: ...}`). Pure Dart so tests and search can
/// use it without the editor.
class NoteContent {
  NoteContent._(this.ops);

  /// [json] empty or broken: the plain [fallback] text becomes the note.
  factory NoteContent.parse(String json, {String fallback = ''}) {
    if (json.trim().isNotEmpty) {
      try {
        final v = jsonDecode(json);
        if (v is List) {
          return NoteContent._([
            for (final o in v)
              if (o is Map) Map<String, Object?>.from(o),
          ]);
        }
      } on FormatException {
        // fall through
      }
    }
    return NoteContent.fromText(fallback);
  }

  factory NoteContent.fromText(String text) => NoteContent._([
    {'insert': text.endsWith('\n') ? text : '$text\n'},
  ]);

  final List<Map<String, Object?>> ops;

  String toJson() => jsonEncode(ops);

  /// The words, one line per line (photos left out).
  String get plainText {
    final b = StringBuffer();
    for (final o in ops) {
      final ins = o['insert'];
      if (ins is String) b.write(ins);
    }
    return b.toString().replaceAll(RegExp(r'\n+$'), '');
  }

  /// Lines with their list style: (text, 'checked' | 'unchecked' |
  /// 'bullet' | 'ordered' | null).
  List<(String, String?)> get lines {
    final out = <(String, String?)>[];
    final cur = StringBuffer();
    for (final o in ops) {
      final ins = o['insert'];
      if (ins is! String) continue;
      final attrs = o['attributes'];
      final parts = ins.split('\n');
      for (var i = 0; i < parts.length; i++) {
        cur.write(parts[i]);
        if (i < parts.length - 1) {
          // A newline ends a line; its attributes are the line's style.
          final list = attrs is Map ? attrs['list'] as String? : null;
          out.add((cur.toString(), list));
          cur.clear();
        }
      }
    }
    if (cur.isNotEmpty) out.add((cur.toString(), null));
    return out;
  }

  /// (ticked, all) checklist items.
  (int, int) get checklist {
    var done = 0, all = 0;
    for (final (_, style) in lines) {
      if (style == 'checked') {
        done++;
        all++;
      } else if (style == 'unchecked') {
        all++;
      }
    }
    return (done, all);
  }

  /// Paths of the photos in the note, in order.
  List<String> get images => [
    for (final o in ops)
      if (o['insert'] case {'image': final String p}) p,
  ];
}

extension NoteText on ProjectNote {
  NoteContent get rich => NoteContent.parse(content, fallback: body);

  /// Title, else the first line of the text, else "Untitled".
  String get displayTitle {
    if (title.trim().isNotEmpty) return title.trim();
    final first = body
        .split('\n')
        .map((l) => l.trim())
        .firstWhere((l) => l.isNotEmpty, orElse: () => '');
    return first.isEmpty ? 'Untitled' : first;
  }

  bool matches(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return true;
    return title.toLowerCase().contains(q) || body.toLowerCase().contains(q);
  }
}

/// Notes in Notes order: pinned first, then most recently edited.
List<ProjectNote> sortNotes(Iterable<ProjectNote> notes) =>
    notes.toList()..sort((a, b) {
      if (a.pinned != b.pinned) return a.pinned ? -1 : 1;
      return b.updatedAt.compareTo(a.updatedAt);
    });
