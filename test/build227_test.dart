import 'dart:convert';

import 'package:calm_tasks/core/models.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/data/vibe_sync.dart';
import 'package:calm_tasks/ui/projects/hold_refresh.dart';
import 'package:calm_tasks/ui/store_scope.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('hold the logo: checks GitHub for that project now', (
    tester,
  ) async {
    final store = TaskStore(MemoryTaskRepository());
    await store.load();
    final p = await store.addList('App', kind: ListKind.project);
    final asked = <String>[];
    final sync = VibeSync(
      store,
      get: (u) async {
        asked.add(u.toString());
        if (u.path == '/repos/me/app') {
          return (
            200,
            utf8.encode(
              jsonEncode({
                'full_name': 'me/app',
                'name': 'app',
                'default_branch': 'main',
                'pushed_at': '2026-12-24T05:00:00Z',
                'owner': {'login': 'me', 'avatar_url': ''},
              }),
            ),
          );
        }
        return (404, <int>[]);
      },
    );
    sync.saveLogo = (id, bytes) async => null;
    VibeSync.use(store, sync);
    await sync.link(p.id, 'me/app');
    await tester.pumpWidget(
      StoreScope(
        store: store,
        child: MaterialApp(
          home: Scaffold(
            body: HoldToRefresh(
              listId: p.id,
              child: const SizedBox(width: 56, height: 56),
            ),
          ),
        ),
      ),
    );
    await tester.longPress(find.byKey(ValueKey('hold-refresh-${p.id}')));
    await tester.pumpAndSettle();
    expect(asked.any((u) => u.endsWith('/repos/me/app')), isTrue);
    expect(find.text('Checked GitHub: all up to date'), findsOneWidget);
  });
}
