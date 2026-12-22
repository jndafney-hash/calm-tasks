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

  /// Photos, drawings, voice recordings and PDFs, in order.
  List<NoteAttachment> get attachments => [
    for (final o in ops)
      if (o['insert'] case final Map m when m.length == 1)
        ?NoteAttachment.fromEmbed(m.keys.first as String, m.values.first),
  ];

  /// Every file the note needs kept.
  Set<String> get files => {for (final a in attachments) ...a.files};
}

/// Something other than text in a note. In the Quill delta it is an
/// embed `{type: data}`: a photo's data is its path, a drawing's the path
/// of its strokes JSON, a recording's and a PDF's a small JSON object.
class NoteAttachment {
  const NoteAttachment({
    required this.type,
    required this.path,
    this.name = '',
    this.ms = 0,
    this.pages = 0,
  });

  static const image = 'image';
  static const ink = 'ink';
  static const audio = 'audio';
  static const pdf = 'pdf';

  final String type;
  final String path;

  /// A PDF's file name.
  final String name;

  /// A recording's length.
  final int ms;

  /// A PDF's page count (0 if not known yet).
  final int pages;

  /// Where the handwriting on a PDF's page [page] (from 1) is kept, next
  /// to the PDF. Files beginning with a kept path and a dot are kept.
  static String pdfPageInk(String pdfPath, int page) =>
      '$pdfPath.p$page.ink.json';

  Set<String> get files => {path};

  /// The embed's data string, as the editor stores it.
  String get data => switch (type) {
    audio => jsonEncode({'path': path, 'ms': ms}),
    pdf => jsonEncode({'path': path, 'name': name, 'pages': pages}),
    _ => path,
  };

  static NoteAttachment? fromEmbed(String type, Object? data) {
    if (data is! String || data.isEmpty) return null;
    switch (type) {
      case image:
      case ink:
        return NoteAttachment(type: type, path: data);
      case audio:
      case pdf:
        try {
          final j = jsonDecode(data);
          if (j is! Map || j['path'] is! String) return null;
          return NoteAttachment(
            type: type,
            path: j['path'] as String,
            name: (j['name'] as String?) ?? '',
            ms: (j['ms'] as num?)?.toInt() ?? 0,
            pages: (j['pages'] as num?)?.toInt() ?? 0,
          );
        } on FormatException {
          return null;
        }
    }
    return null;
  }
}

/// 0:42, 12:05, 1:02:03.
String formatClock(Duration d) {
  final s = d.inSeconds;
  final h = s ~/ 3600, m = (s % 3600) ~/ 60, sec = s % 60;
  final ss = sec.toString().padLeft(2, '0');
  return h > 0 ? '$h:${m.toString().padLeft(2, '0')}:$ss' : '$m:$ss';
}

extension NoteText on ProjectNote {
  NoteContent get rich => NoteContent.parse(content, fallback: body);

  /// Title, else the first line of the text, else "Untitled".
  String get displayTitle {
    if (title.trim().isNotEmpty) return title.trim();
    if (locked) return 'Locked note';
    final first = body
        .split('\n')
        .map((l) => l.trim())
        .firstWhere((l) => l.isNotEmpty, orElse: () => '');
    return first.isEmpty ? 'Untitled' : first;
  }

  bool matches(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return true;
    // A locked note is found by its title only.
    return title.toLowerCase().contains(q) ||
        (!locked && body.toLowerCase().contains(q));
  }
}

/// Notes in Notes order: pinned first, then most recently edited.
List<ProjectNote> sortNotes(Iterable<ProjectNote> notes) =>
    notes.toList()..sort((a, b) {
      if (a.pinned != b.pinned) return a.pinned ? -1 : 1;
      return b.updatedAt.compareTo(a.updatedAt);
    });
