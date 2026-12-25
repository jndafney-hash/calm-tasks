import 'package:calm_tasks/app.dart';
import 'package:calm_tasks/core/models.dart';
import 'package:calm_tasks/core/vibe.dart';
import 'package:calm_tasks/core/wishlist.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/data/vibe_sync.dart';
import 'package:calm_tasks/data/wishlist_store.dart';
import 'package:calm_tasks/platform/app_updater.dart';
import 'package:calm_tasks/platform/home_widget_bridge.dart';
import 'package:calm_tasks/ui/projects/glow_icons.dart';
import 'package:calm_tasks/ui/projects/page_theme_ui.dart';
import 'package:calm_tasks/ui/projects/project_screen.dart';
import 'package:calm_tasks/ui/projects/vibe_look.dart';
import 'package:calm_tasks/ui/projects/wishlist_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Future<TaskStore> _store() async {
  final s = TaskStore(
    MemoryTaskRepository(),
    clock: () => DateTime(2026, 12, 25, 9),
  );
  await s.load(seed: false);
  return s;
}

void main() {
  test('Vibe looks: words for each look', () {
    const t = VibeLook(VibeStyle.terminal);
    const i = VibeLook(VibeStyle.ide);
    const c = VibeLook(VibeStyle.classic);
    expect(t.title('Vibe Coding'), '~/vibe-coding');
    expect(i.title('Vibe Coding'), 'const vibeCoding');
    expect(c.title('Vibe Coding'), 'Vibe Coding');
    expect(t.appName('Calm Tasks'), 'calm-tasks');
    const b = VibeState(
      VibeKind.building,
      build: 300,
      left: Duration(hours: 2),
    );
    expect(t.status(b), '▸ building #300 · ~2 h');
    expect(i.status(b), 'build(300) // ~2 h');
    expect(c.status(b), 'building 300');
    const q = VibeState(VibeKind.question, text: 'Which?');
    expect(t.status(q), '? waiting on you');
    expect(i.status(q), 'await you() // 1 question');
    const f = VibeState(VibeKind.failed, build: 14);
    expect(t.status(f), '× build 14 failed');
    expect(i.status(f), 'throw Failed(14)');
    expect(vibeGlyph(b), GlowGlyph.hammer);
    expect(vibeGlyph(q), GlowGlyph.question);
    expect(vibeGlyph(f), GlowGlyph.failed);
    expect(vibeGlyph(null), GlowGlyph.rocket);
    expect(vibeStyleNamed(null), VibeStyle.terminal);
    expect(vibeStyleNamed('ide'), VibeStyle.ide);
    expect(vibeStyleNamed('classic'), VibeStyle.classic);
  });

  test(
    'coding pages wear Terminal by default; the look picks the theme',
    () async {
      final s = await _store();
      final hobby = await s.addList('Vibe Coding', kind: ListKind.folder);
      final app = await s.addList(
        'Calm Tasks',
        kind: ListKind.project,
        parentId: hobby.id,
      );
      expect(pageThemeOf(s, app.id)?.id, 'terminal');
      await s.setPref('vibe.style.${hobby.id}', 'ide');
      expect(pageThemeOf(s, app.id)?.id, 'ide');
      await s.setPref('vibe.style.${hobby.id}', 'classic');
      expect(pageThemeOf(s, hobby.id)?.id, 'code');
    },
  );

  testWidgets('new glow icons draw', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Wrap(
          children: [
            for (final g in [
              GlowGlyph.hammer,
              GlowGlyph.flask,
              GlowGlyph.question,
              GlowGlyph.failed,
              GlowGlyph.rocket,
              GlowGlyph.branch,
              GlowGlyph.terminal,
              GlowGlyph.code,
            ])
              GlowIcon(g, size: 24, color: Colors.green, accent: Colors.cyan),
          ],
        ),
      ),
    );
    expect(find.byType(GlowIcon), findsNWidgets(8));
    expect(tester.takeException(), isNull);
  });

  testWidgets('Vibe page: pick Terminal, Neon IDE or Classic', (tester) async {
    final store = await _store();
    final area = await store.addList('Vibe code', kind: ListKind.folder);
    final a = await store.addList(
      'Alpha App',
      kind: ListKind.project,
      parentId: area.id,
    );
    await VibeSync.of(store).link(a.id, 'someone/alpha');
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    await store.setPref('hobby.starter.hide', '1');
    await tester.pumpWidget(
      CalmTasksApp(
        store: store,
        widgets: HomeWidgetBridge(),
        updater: AppUpdater(),
      ),
    );
    await tester.pumpAndSettle();
    final nav = tester.state<NavigatorState>(find.byType(Navigator).first);
    // ignore: unawaited_futures
    nav.push(ProjectScreen.route(area.id));
    await tester.pumpAndSettle();
    // Terminal: app names in kebab-case, every feature still there.
    expect(find.text('alpha-app'), findsWidgets);
    expect(find.byKey(ValueKey('vibe-hobby-${area.id}')), findsOneWidget);
    // Build 344: the layout picker lives in the 🎨 Themes sheet.
    await tester.tap(find.byKey(const ValueKey('vibe-themes')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('vibe-style-terminal')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('vibe-style-ide')));
    await tester.pumpAndSettle();
    expect(store.pref('vibe.style.${area.id}'), 'ide');
    await tester.tap(find.byKey(const ValueKey('vibe-style-classic')));
    await tester.pumpAndSettle();
    expect(store.pref('vibe.style.${area.id}'), 'classic');
    await tester.tap(find.byKey(const ValueKey('vibe-style-terminal')));
    await tester.pumpAndSettle();
    expect(store.pref('vibe.style.${area.id}'), '');
    expect(tester.takeException(), isNull);
  });

  test('a shared store link finds the Gaming page', () async {
    final s = await _store();
    expect(wishlistHome(s), isNull);
    final g = await s.addList('Gaming', kind: ListKind.folder);
    expect(wishlistHome(s), g.id);
    final l = parseStoreLink(
      'Check out Hades II on Steam! '
      'https://store.steampowered.com/app/1145350/Hades_II/',
    );
    expect(l?.steamAppId, '1145350');
    expect(l?.title, 'Hades II');
    // The page that already has a wishlist wins.
    final g2 = await s.addList('Video Games', kind: ListKind.project);
    await WishlistStore.put(
      s,
      g2.id,
      const WishItem(id: 'x', title: 'Celeste'),
    );
    expect(wishlistHome(s), g2.id);
  });

  testWidgets('price history draws in', (tester) async {
    final i = WishItem(
      id: 'h',
      title: 'Hades II',
      history: [
        (at: DateTime(2026, 12, 1), price: 29.99),
        (at: DateTime(2026, 12, 10), price: 19.99),
        (at: DateTime(2026, 12, 20), price: 5.99),
      ],
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: PriceHistory(item: i)),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('wish-history')), findsOneWidget);
    expect(find.text('19 days · low \$5.99'), findsOneWidget);
  });
}
