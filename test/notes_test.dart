import 'dart:convert';

import 'package:calm_tasks/core/models.dart';
import 'package:calm_tasks/core/notes.dart';
import 'package:calm_tasks/data/sqlite_task_repository.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  test('reads text, checklists and photos from rich content', () {
    final c = NoteContent.parse(
      jsonEncode([
        {'insert': 'Groceries\n'},
        {'insert': 'Milk'},
        {
          'insert': '\n',
          'attributes': {'list': 'checked'},
        },
        {'insert': 'Eggs'},
        {
          'insert': '\n',
          'attributes': {'list': 'unchecked'},
        },
        {
          'insert': {'image': '/x/a.jpg'},
        },
        {'insert': '\nBread #shop\n'},
      ]),
    );
    expect(c.plainText, 'Groceries\nMilk\nEggs\n\nBread #shop');
    expect(c.checklist, (1, 2));
    expect(c.images, ['/x/a.jpg']);
    expect(c.lines[1], ('Milk', 'checked'));
    // Old plain notes and broken JSON fall back to the text.
    expect(NoteContent.parse('', fallback: 'Hi').plainText, 'Hi');
    expect(NoteContent.parse('{oops', fallback: 'Hi').plainText, 'Hi');
    final n = ProjectNote(
      id: 1,
      listId: 0,
      title: '',
      body: '\n  First line\nmore',
      updatedAt: DateTime(2026),
    );
    expect(n.displayTitle, 'First line');
  });

  test('folder tree', () {
    final t = FolderTree(const [
      NoteFolder(id: 1, name: 'Work', color: 0),
      NoteFolder(id: 2, name: 'Meetings', color: 0, parentId: 1),
      NoteFolder(id: 3, name: '2026', color: 0, parentId: 2),
      NoteFolder(id: 4, name: 'Home', color: 0),
    ]);
    expect(t.withDescendants(1), {1, 2, 3});
    expect(t.pathTo(3).map((f) => f.name), ['Work', 'Meetings', '2026']);
    expect(t.flat().map((e) => '${e.$1.name}:${e.$2}'), [
      'Home:0',
      'Work:0',
      'Meetings:1',
      '2026:2',
    ]);
  });

  test('store: folders, notes, pinned order, deleting keeps notes', () async {
    var t = DateTime(2026, 12, 22, 9);
    final store = TaskStore(MemoryTaskRepository(), clock: () => t);
    await store.load(seed: false);
    final work = await store.addFolder('Work', color: 1);
    final meet = await store.addFolder('Meetings', color: 2, parentId: work.id);
    final a = await store.addNotebookNote(folderId: meet.id);
    t = t.add(const Duration(minutes: 1));
    final b = await store.addNotebookNote(folderId: work.id);
    await store.updateNote(b.copyWith(title: 'Plan'));
    t = t.add(const Duration(minutes: 1));
    await store.updateNote(store.note(a.id)!.copyWith(pinned: true));
    expect(store.notesIn(work.id).map((n) => n.id), [a.id, b.id]);
    expect(store.notesIn(meet.id).map((n) => n.id), [a.id]);
    // A folder can't move inside its own subfolder.
    await store.updateFolder(work.copyWith(parentId: meet.id));
    expect(store.folders.folder(work.id)!.parentId, isNull);

    expect(await store.deleteFolder(meet.id), 1);
    expect(store.note(a.id)!.folderId, work.id);
    expect(store.folders.folder(meet.id), isNull);

    final gone = await store.deleteNote(b.id);
    expect(store.note(b.id), isNull);
    await store.restoreNote(gone!);
    expect(store.note(b.id)!.title, 'Plan');
  });

  test('SQLite keeps folders and rich notes', () async {
    final repo = await SqliteTaskRepository.open(
      factory: databaseFactoryFfi,
      path: inMemoryDatabasePath,
    );
    final f = await repo.insertFolder(
      const NoteFolder(id: 0, name: 'Ideas', color: 7),
    );
    final sub = await repo.insertFolder(
      NoteFolder(id: 0, name: 'Apps', color: 8, parentId: f.id),
    );
    await repo.insertNote(
      ProjectNote(
        id: 0,
        listId: 0,
        title: 'T',
        body: 'b',
        updatedAt: DateTime(2026),
        folderId: sub.id,
        content: '[{"insert":"b\\n"}]',
        color: 0xFF112233,
        locked: true,
      ),
    );
    final [n] = await repo.loadNotes();
    expect(n.locked, isTrue);
    expect(n.folderId, sub.id);
    expect(n.color, 0xFF112233);
    expect(n.rich.plainText, 'b');
    expect((await repo.loadFolders()).map((x) => x.parentId), [null, f.id]);
    await repo.close();
  });

  test('locked notes: found by title only, no first-line title', () {
    final n = ProjectNote(
      id: 1,
      listId: 0,
      title: '',
      body: 'Bank PIN hint\nsecret words',
      updatedAt: DateTime(2026),
      locked: true,
    );
    expect(n.displayTitle, 'Locked note');
    expect(n.matches('secret'), isFalse);
    final open = n.copyWith(locked: false);
    expect(open.displayTitle, 'Bank PIN hint');
    expect(open.matches('secret'), isTrue);
    final titled = n.copyWith(title: 'Passwords');
    expect(titled.matches('pass'), isTrue);
  });
}
