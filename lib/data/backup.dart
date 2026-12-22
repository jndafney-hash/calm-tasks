import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// Calm Tasks backup file (`.calmtasks`): everything in one gzip stream:
///
///     "CALMTASKS-BACKUP\n"  magic
///     u32 big-endian        manifest length
///     manifest JSON         {format, created, build, filesRoot, counts,
///                            entries: [{p, size}]}
///     entry bytes, back to back, in manifest order
///
/// Entry `db` is the database; `files/<rel>` are files under the app's
/// files folder (note photos, drawings, voice, PDFs, attachments). Paths
/// in the database are absolute, so [BackupManifest.filesRoot] says where
/// they pointed: restore rewrites them if the new phone's folder differs.
const backupMagic = 'CALMTASKS-BACKUP\n';
const backupFormat = 1;
const backupExtension = 'calmtasks';

class BackupEntry {
  const BackupEntry(this.path, this.size);
  final String path;
  final int size;
}

class BackupManifest {
  const BackupManifest({
    required this.created,
    required this.filesRoot,
    required this.entries,
    this.build,
    this.counts = const {},
  });

  final DateTime created;
  final String filesRoot;
  final List<BackupEntry> entries;
  final int? build;

  /// What's inside, for the restore question ("12 lists, 85 tasks…").
  final Map<String, int> counts;

  int get bytes => entries.fold(0, (a, e) => a + e.size);

  Map<String, Object?> toJson() => {
    'format': backupFormat,
    'created': created.toIso8601String(),
    'build': build,
    'filesRoot': filesRoot,
    'counts': counts,
    'entries': [
      for (final e in entries) {'p': e.path, 'size': e.size},
    ],
  };

  static BackupManifest fromJson(Map<String, Object?> j) => BackupManifest(
    created: DateTime.parse(j['created']! as String),
    build: j['build'] as int?,
    filesRoot: j['filesRoot']! as String,
    counts: {
      for (final e in ((j['counts'] as Map?) ?? const {}).entries)
        '${e.key}': (e.value as num).toInt(),
    },
    entries: [
      for (final e in j['entries']! as List)
        BackupEntry((e as Map)['p']! as String, (e['size']! as num).toInt()),
    ],
  );
}

/// Something wrong with a backup file; [message] is for people.
class BackupException implements Exception {
  const BackupException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Writes a backup of [db] (a consistent copy, not the live file) and the
/// files under [filesRoot]/[folders] to [out].
Future<BackupManifest> writeBackup({
  required File db,
  required Directory filesRoot,
  required List<String> folders,
  required File out,
  int? build,
  Map<String, int> counts = const {},
  DateTime? now,
}) async {
  final files = <(String, File)>[];
  for (final f in folders) {
    final dir = Directory('${filesRoot.path}/$f');
    if (!await dir.exists()) continue;
    await for (final e in dir.list(recursive: true, followLinks: false)) {
      if (e is! File) continue;
      final rel = e.path.substring(filesRoot.path.length + 1);
      files.add(('files/$rel', e));
    }
  }
  files.sort((a, b) => a.$1.compareTo(b.$1));
  final manifest = BackupManifest(
    created: now ?? DateTime.now(),
    build: build,
    filesRoot: filesRoot.path,
    counts: counts,
    entries: [
      BackupEntry('db', await db.length()),
      for (final (p, f) in files) BackupEntry(p, await f.length()),
    ],
  );
  final head = utf8.encode(jsonEncode(manifest.toJson()));
  final ctl = StreamController<List<int>>();
  final done = ctl.stream.transform(gzip.encoder).pipe(out.openWrite());
  ctl
    ..add(utf8.encode(backupMagic))
    ..add((ByteData(4)..setUint32(0, head.length)).buffer.asUint8List())
    ..add(head);
  await ctl.addStream(db.openRead());
  for (final (_, f) in files) {
    await ctl.addStream(f.openRead());
  }
  await ctl.close();
  await done;
  return manifest;
}

/// Reads [n] bytes at a time from a byte stream.
class _Reader {
  _Reader(Stream<List<int>> s) : _it = StreamIterator(s);
  final StreamIterator<List<int>> _it;
  List<int> _buf = const [];
  int _at = 0;

  Future<bool> _fill() async {
    while (_at >= _buf.length) {
      if (!await _it.moveNext()) return false;
      _buf = _it.current;
      _at = 0;
    }
    return true;
  }

  Future<Uint8List> take(int n) async {
    final out = BytesBuilder(copy: false);
    var left = n;
    while (left > 0) {
      if (!await _fill()) {
        throw const BackupException('The backup file is cut short.');
      }
      final k = (_buf.length - _at).clamp(0, left);
      out.add(_buf.sublist(_at, _at + k));
      _at += k;
      left -= k;
    }
    return out.takeBytes();
  }

  Future<void> copy(int n, IOSink sink) async {
    var left = n;
    while (left > 0) {
      if (!await _fill()) {
        throw const BackupException('The backup file is cut short.');
      }
      final k = (_buf.length - _at).clamp(0, left);
      sink.add(_buf.sublist(_at, _at + k));
      _at += k;
      left -= k;
    }
  }

  Future<void> cancel() => _it.cancel();
}

Future<BackupManifest> _head(_Reader r) async {
  final magic = utf8.encode(backupMagic);
  final got = await r.take(magic.length);
  for (var i = 0; i < magic.length; i++) {
    if (got[i] != magic[i]) {
      throw const BackupException("That isn't a Calm Tasks backup.");
    }
  }
  final len = ByteData.sublistView(await r.take(4)).getUint32(0);
  if (len > 64 * 1024 * 1024) {
    throw const BackupException("That isn't a Calm Tasks backup.");
  }
  final Object? j;
  try {
    j = jsonDecode(utf8.decode(await r.take(len)));
  } on FormatException {
    throw const BackupException('The backup file is damaged.');
  }
  if (j is! Map<String, Object?>) {
    throw const BackupException('The backup file is damaged.');
  }
  if ((j['format'] as int? ?? 0) > backupFormat) {
    throw const BackupException(
      'This backup is from a newer Calm Tasks. Update the app first.',
    );
  }
  return BackupManifest.fromJson(j);
}

Stream<List<int>> _open(File f) => f.openRead().transform(gzip.decoder);

/// Just the manifest (to ask "restore this?").
Future<BackupManifest> readBackupManifest(File f) async {
  final r = _Reader(_open(f));
  try {
    return await _head(r);
  } on FileSystemException {
    throw const BackupException("Couldn't read the backup file.");
  } on FormatException {
    throw const BackupException("That isn't a Calm Tasks backup.");
  } finally {
    await r.cancel();
  }
}

/// Unpacks [f]: the database to [dbOut], files under [filesOut] (by their
/// path below the files folder). Nothing outside those is written.
/// Limits for restoring (far above any real backup).
const maxBackupEntries = 200000;
const maxBackupBytes = 16 * 1024 * 1024 * 1024;

Future<BackupManifest> unpackBackup(
  File f, {
  required File dbOut,
  required Directory filesOut,
}) async {
  final r = _Reader(_open(f));
  try {
    final m = await _head(r);
    // A real backup has one database and sane sizes; anything else could
    // be built to fill the phone.
    var total = 0;
    for (final e in m.entries) {
      if (e.size < 0) {
        throw const BackupException('The backup file is damaged.');
      }
      total += e.size;
    }
    if (m.entries.where((e) => e.path == 'db').length != 1 ||
        m.entries.length > maxBackupEntries ||
        total > maxBackupBytes) {
      throw const BackupException('The backup file is damaged.');
    }
    for (final e in m.entries) {
      final File target;
      if (e.path == 'db') {
        target = dbOut;
      } else if (e.path.startsWith('files/')) {
        final rel = e.path.substring(6);
        // Never write outside filesOut ("..", absolute paths).
        if (rel.isEmpty ||
            rel.startsWith('/') ||
            rel.split('/').any((p) => p == '..' || p.isEmpty)) {
          throw const BackupException('The backup file is damaged.');
        }
        target = File('${filesOut.path}/$rel');
      } else {
        throw const BackupException('The backup file is damaged.');
      }
      await target.parent.create(recursive: true);
      final sink = target.openWrite();
      try {
        await r.copy(e.size, sink);
      } finally {
        await sink.close();
      }
    }
    return m;
  } on FormatException {
    throw const BackupException('The backup file is damaged.');
  } finally {
    await r.cancel();
  }
}
