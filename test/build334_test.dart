import 'package:calm_tasks/data/notify_links.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/ui/app_nav.dart';
import 'package:calm_tasks/ui/bugs/bug_button.dart';
import 'package:calm_tasks/ui/bugs/markup_board.dart';
import 'package:calm_tasks/ui/projects/vibe_look.dart';
import 'package:calm_tasks/ui/store_scope.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Future<TaskStore> _store(WidgetTester t) async {
  final s = TaskStore(
    MemoryTaskRepository(),
    clock: () => DateTime(2026, 12, 25, 9),
  );
  await t.runAsync(() => s.load(seed: false));
  return s;
}

Widget _app(TaskStore s) => StoreScope(
  store: s,
  child: MaterialApp(
    navigatorKey: appNavigator,
    builder: (context, child) => Stack(children: [child!, const BugButton()]),
    home: const Scaffold(body: Text('page')),
  ),
);

void main() {
  testWidgets('+ bubble: hold blooms Today, bug and your shortcuts', (t) async {
    final s = await _store(t);
    await t.runAsync(() => s.setPref(bubbleShortcutsPref, 'shopping,vault'));
    await t.pumpWidget(_app(s));
    await t.pump();
    expect(find.byKey(const ValueKey('quick-bubble')), findsOneWidget);
    expect(find.byKey(const ValueKey('bug-button')), findsNothing);
    await t.longPress(find.byKey(const ValueKey('quick-bubble')));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('bubble-today')), findsOneWidget);
    expect(find.byKey(const ValueKey('bug-button')), findsOneWidget);
    expect(find.byKey(const ValueKey('bubble-tool-shopping')), findsOneWidget);
    expect(find.byKey(const ValueKey('bubble-tool-vault')), findsOneWidget);
    expect(find.text('Shortcuts'), findsOneWidget);
    // Tapping outside closes it.
    await t.tap(find.byKey(const ValueKey('bubble-scrim')));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('bubble-today')), findsNothing);
  });

  testWidgets('+ bubble: a single tap only closes the menu', (t) async {
    final s = await _store(t);
    await t.pumpWidget(_app(s));
    final bubble = find.byKey(const ValueKey('quick-bubble'));
    await t.tap(bubble);
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('bubble-today')), findsNothing);
    expect(find.byType(BottomSheet), findsNothing);
    expect(appNavigator.currentState!.canPop(), isFalse);
    // Open: a tap on the × still closes it.
    await t.longPress(bubble);
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('bubble-today')), findsOneWidget);
    await t.tap(bubble);
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('bubble-today')), findsNothing);
  });

  testWidgets('Shortcuts: at most two, and you can hide the bubble', (t) async {
    final s = await _store(t);
    await t.pumpWidget(_app(s));
    await t.longPress(find.byKey(const ValueKey('quick-bubble')));
    await t.pumpAndSettle();
    expect(find.text('Add a shortcut'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('bubble-edit')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('bubble-pick-notes')));
    await t.pump();
    await t.tap(find.byKey(const ValueKey('bubble-pick-calendar')));
    await t.pump();
    expect(bubbleShortcuts(s), ['notes', 'calendar']);
    // A third one can't be picked.
    final third = t.widget<CheckboxListTile>(
      find.byKey(const ValueKey('bubble-pick-tasks')),
    );
    expect(third.onChanged, isNull);
    await t.scrollUntilVisible(
      find.byKey(const ValueKey('bubble-hide')),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await t.tap(find.byKey(const ValueKey('bubble-hide')));
    await t.pumpAndSettle();
    expect(s.pref('bug.button'), 'off');
    expect(find.byKey(const ValueKey('quick-bubble')), findsNothing);
  });

  testWidgets('Unknown shortcut ids are dropped', (t) async {
    final s = await _store(t);
    await t.runAsync(
      () => s.setPref(bubbleShortcutsPref, 'nope,vault,shopping,notes'),
    );
    expect(bubbleShortcuts(s), ['vault', 'shopping']);
  });

  test('Notification links: built, read back, junk refused', () {
    final a = parseNotifyLink(vibeTestLink('owner/app-shortcuts', 41))!;
    expect((a.kind, a.repo, a.arg), ('vibe_test', 'owner/app-shortcuts', '41'));
    final r = parseNotifyLink(vibeRenderLink('owner/trailersaver', 'r-x.1'))!;
    expect((r.kind, r.arg), ('vibe_render', 'r-x.1'));
    expect(parseNotifyLink(vibeQuestionLink('o/r'))!.arg, '');
    for (final bad in [
      'open_task:5',
      'vibe_test:noslash|3',
      'vibe_test:o/r|a b',
      'vibe_render:../x|1',
      'vibe_evil:o/r|1',
    ]) {
      expect(parseNotifyLink(bad), isNull, reason: bad);
    }
  });

  test('Bug report look is light and readable', () {
    const p = MarkupPalette.bug;
    expect(p.bg.computeLuminance(), greaterThan(0.8));
    expect(p.text.computeLuminance(), lessThan(0.1));
    expect(p.hot, const Color(0xFF2F6BFF));
    expect(p.glow, isFalse);
  });

  test('Render page: Terminal keeps mono titles, readable body text', () {
    const l = VibeLook(VibeStyle.terminal);
    expect(l.headFont, VibeLook.mono);
    expect(l.readFont, 'Manrope');
  });
}
