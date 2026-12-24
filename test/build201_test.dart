import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/ui/home/home_screen.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('areas: Hobbies, Home & Life, Ventures', () async {
    final store = TaskStore(MemoryTaskRepository());
    await store.load();
    final room = await store.addList('My room', color: 1);
    expect(areaKindOf(store, room.id), AreaKind.hobby);
    await setAreaKind(store, room.id, AreaKind.home);
    expect(areaKindOf(store, room.id), AreaKind.home);
    expect(AreaKind.home.label, 'Home & Life');
    await setAreaKind(store, room.id, AreaKind.venture);
    expect(areaKindOf(store, room.id), AreaKind.venture);
    await setAreaKind(store, room.id, AreaKind.hobby);
    expect(areaKindOf(store, room.id), AreaKind.hobby);
  });
}
