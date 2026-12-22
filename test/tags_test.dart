import 'package:calm_tasks/core/tags.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('finds tags, case-insensitive, letters required', () {
    expect(tagsIn('Run 2 mi #Gym #gym #run-club'), ['gym', 'run-club']);
    expect(tagsIn('Order #123 and #1'), isEmpty);
    expect(tagsIn('mail me@x.com#nope a#b'), isEmpty);
    expect(tagsIn('#work, #home.'), ['work', 'home']);
    expect(tagsIn('#café'), ['café']);
    expect(tagsIn('trailing #go-'), ['go']);
    expect(tagsIn('no tags'), isEmpty);
  });

  test('split keeps the text and marks tags', () {
    const s = 'Call #Mom about #trip.';
    final parts = splitTags(s);
    expect(parts.map((p) => p.$1).join(), s);
    expect([for (final p in parts) ?p.$2], ['mom', 'trip']);
    expect(parts[1].$1, '#Mom');
  });

  test('typing and completing a tag', () {
    expect(tagBeingTyped('Buy milk #gr', 12), 'gr');
    expect(tagBeingTyped('Buy milk #', 10), '');
    expect(tagBeingTyped('Buy milk', 8), isNull);
    expect(tagBeingTyped('a#b', 3), isNull);
    final (text, cursor) = completeTag('Buy milk #gr', 12, 'groceries');
    expect(text, 'Buy milk #groceries ');
    expect(cursor, text.length);
    final (t2, c2) = completeTag('#wo and more', 3, 'work');
    expect(t2, '#work and more');
    expect(c2, 6);
  });

  test('store: tags across tasks, habits, logs and notes', () async {
    final store = TaskStore(MemoryTaskRepository());
    await store.load(seed: false);
    await store.addTask(title: 'Leg day #gym');
    await store.addTask(title: 'Buy shoes', note: 'for #gym and #run');
    final ranked = store.tags;
    expect(ranked.first, ('gym', 2));
    expect(store.tagged('GYM').tasks.length, 2);
    expect(store.tagged('run').tasks.single.title, 'Buy shoes');
    final c = store.tagColor('gym');
    await store.setTagColor('gym', 0xFF123456);
    expect(store.tagColor('gym'), 0xFF123456);
    expect(c, isNot(0));
  });
}
