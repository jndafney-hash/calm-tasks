import 'package:calm_tasks/core/models.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/ui/projects/gaming_look.dart';
import 'package:calm_tasks/ui/projects/gaming_widgets.dart';
import 'package:calm_tasks/ui/projects/page_theme_ui.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Gaming header follows the mode; only subtle tints', () async {
    final store = TaskStore(MemoryTaskRepository());
    await store.load(seed: false);
    final l = await store.addList('Gaming', kind: ListKind.project);
    expect(pageThemeOf(store, l.id)?.id, 'pixels-warm');
    await setModernMode(store, l.id, true);
    expect(pageThemeOf(store, l.id)?.id, 'pixels-cool');
    expect(retroPalettes.map((p) => p.id), ['plum', 'clay', 'berry']);
    expect(hudPalettes.map((p) => p.id), ['indigo', 'teal', 'midnight']);
    // An old loud pick falls back to the subtle default.
    await store.setPref('gaming.hud', 'rgb');
    expect(paletteOf(store, retro: false).id, 'indigo');
  });
}
