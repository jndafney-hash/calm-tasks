import 'dart:convert';

import 'package:calm_tasks/core/build_history.dart';
import 'package:calm_tasks/core/build_progress.dart';
import 'package:calm_tasks/core/models.dart';
import 'package:calm_tasks/core/related.dart';
import 'package:calm_tasks/core/vibe.dart';
import 'package:calm_tasks/core/vibe_palette.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/data/vibe_sync.dart';
import 'package:calm_tasks/platform/ai_key.dart';
import 'package:calm_tasks/ui/projects/page_theme_ui.dart';
import 'package:calm_tasks/ui/projects/vibe_hobby.dart';
import 'package:calm_tasks/ui/projects/vibe_look.dart';
import 'package:calm_tasks/ui/projects/vibe_themes.dart';
import 'package:calm_tasks/ui/related/related_card.dart';
import 'package:calm_tasks/ui/store_scope.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

final _now = DateTime(2026, 12, 25, 15);
var _tick = 0;

Map<String, Object?> _run(
  int n,
  String status,
  Duration ago, {
  String? end,
  String title = '',
}) {
  String t(Duration d) => _now.subtract(d).toUtc().toIso8601String();
  return {
    'id': 9000 + n,
    'run_number': n,
    'head_branch': 'main',
    'status': status,
    'conclusion': end,
    'run_started_at': t(ago),
    'updated_at': t(ago - const Duration(minutes: 20)),
    'display_title': title,
  };
}

/// A "Vibe code" area with two linked apps; Alpha has build 72 running
/// and 70 out.
Future<(TaskStore, TaskList, int, int)> _area() async {
  final store = TaskStore(
    MemoryTaskRepository(),
    clock: () => _now.add(Duration(microseconds: _tick++)),
  );
  await store.load(seed: false);
  final area = await store.addList('Vibe code', kind: ListKind.folder);
  final a = await store.addList(
    'Alpha App',
    kind: ListKind.project,
    parentId: area.id,
  );
  final b = await store.addList(
    'Beta App',
    kind: ListKind.project,
    parentId: area.id,
  );
  await VibeSync.of(store).link(a.id, 'me/alpha');
  await VibeSync.of(store).link(b.id, 'me/beta');
  final runs = parseRuns(
    jsonEncode({
      'workflow_runs': [
        _run(72, 'in_progress', const Duration(minutes: 4)),
        _run(
          70,
          'completed',
          const Duration(hours: 1),
          end: 'success',
          title: 'Launch bar learns times',
        ),
      ],
    }),
  );
  await store.setPref(
    'vibe.snap.${a.id}',
    jsonEncode(
      VibeSnapshot(repo: 'me/alpha', runs: runs, release: 70).toJson(),
    ),
  );
  await store.setPref(
    'vibe.history.${a.id}',
    jsonEncode([for (final r in mergeBuildRecords(const [], runs)) r.toJson()]),
  );
  return (store, area, a.id, b.id);
}

Future<void> _pump(WidgetTester tester, TaskStore store, Widget child) async {
  tester.view.physicalSize = const Size(1080, 2340);
  tester.view.devicePixelRatio = 2.75;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    StoreScope(
      store: store,
      child: MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: Padding(padding: const EdgeInsets.all(12), child: child),
          ),
        ),
      ),
    ),
  );
  await tester.pump(const Duration(milliseconds: 600));
}

void main() {
  test('themes: JSON, presets, contrast fix, AI request and reply', () {
    final p = vibePresets[1];
    expect(VibePalette.fromJson(jsonDecode(jsonEncode(p))), p);
    expect(parseHexColor('#1a2B3c'), 0xFF1A2B3C);
    expect(parseHexColor('red'), isNull);
    for (final pre in vibePresets) {
      expect(contrast(pre.text, pre.top), greaterThanOrEqualTo(4.5));
    }
    // A light page with dark-gray text is made dark and readable.
    final bad = readable(
      const VibePalette(
        name: 'Bad',
        top: 0xFFF0F0F0,
        bottom: 0xFFE0E0E0,
        ink: 0xFF222222,
        ink2: 0xFF333333,
        text: 0xFF444444,
        sub: 0xFF555555,
      ),
    );
    for (final bg in [bad.top, bad.bottom]) {
      expect(contrast(bad.text, bg), greaterThanOrEqualTo(4.5));
      expect(contrast(bad.ink, bg), greaterThanOrEqualTo(3));
    }
    // Only the words go out.
    final req = paletteRequest('cyberpunk  ');
    expect(req['model'], paletteModel);
    expect(jsonEncode(req['messages']), contains('cyberpunk'));
    final reply = {
      'stop_reason': 'end_turn',
      'content': [
        {
          'type': 'text',
          'text': jsonEncode({
            'options': [for (final pre in vibePresets.take(3)) pre.toJson()],
          }),
        },
      ],
    };
    expect(parsePaletteReply(reply).map((p) => p.name), [
      'Matrix',
      'Cyberpunk',
      'Retro tech',
    ]);
    expect(parsePaletteReply({...reply, 'stop_reason': 'refusal'}), isEmpty);
    expect(parsePaletteReply({'stop_reason': 'end_turn'}), isEmpty);
  });

  test('describe a vibe: needs the key, asks Anthropic only', () async {
    final (store, _, _, _) = await _area();
    AiKey.seal = (t) async => 'sealed:${base64Encode(utf8.encode(t))}';
    AiKey.unseal = (t) async => t.startsWith('sealed:')
        ? utf8.decode(base64Decode(t.substring(7)))
        : null;
    final hosts = <String>[];
    String sent = '';
    PaletteMaker.http =
        (m, uri, {headers = const {}, body, timeout = Duration.zero}) async {
          hosts.add(uri.host);
          sent = body ?? '';
          return (
            200,
            {
              'stop_reason': 'end_turn',
              'content': [
                {
                  'type': 'text',
                  'text': jsonEncode({
                    'options': [
                      for (final p in vibePresets.take(3)) p.toJson(),
                    ],
                  }),
                },
              ],
            },
          );
        };
    final (none, why) = await PaletteMaker.make(store, 'retro tech');
    expect(none, isEmpty);
    expect(why, contains('key'));
    expect(hosts, isEmpty);
    expect(await AiKey.save(store, 'sk-ant-test-0123456789abcdef'), isTrue);
    final (got, problem) = await PaletteMaker.make(store, 'retro tech');
    expect(problem, isNull);
    expect(got, hasLength(3));
    expect(hosts, ['api.anthropic.com']);
    expect(sent, contains('retro tech'));
    expect(sent, isNot(contains('sk-ant-test')));
  });

  testWidgets('Today card: rings, key, one pop-out per picked app', (
    tester,
  ) async {
    final (store, area, a, b) = await _area();
    await _pump(tester, store, VibeTodayCard(area: area));
    expect(find.byKey(ValueKey('vibe-ring-$a')), findsOneWidget);
    expect(find.byKey(ValueKey('vibe-ring-$b')), findsOneWidget);
    expect(find.byKey(const ValueKey('vibe-ring-key')), findsOneWidget);
    // The ring and its icon share one center.
    final ring = tester.getCenter(find.byKey(ValueKey('vibe-ring-$a')));
    final face = tester.getCenter(
      find
          .descendant(
            of: find.byKey(ValueKey('vibe-ring-$a')),
            matching: find.byType(ClipOval),
          )
          .first,
    );
    expect((ring - face).distance, lessThan(0.5));
    // One app is always picked; its builds from Current show.
    expect(find.byKey(ValueKey('vibe-details-$a')), findsOneWidget);
    // Build 357: the build view (focus ring + small rings).
    // Build 370: only builds on the way (72); 70 is out.
    expect(find.byKey(ValueKey('build-focus-$a')), findsOneWidget);
    expect(find.byKey(ValueKey('build-ring-$a-70')), findsNothing);
    // At a glance: no CI steps or update row on the Today card.
    expect(find.byKey(ValueKey('build-steps-$a')), findsNothing);
    expect(find.textContaining('on the way'), findsWidgets);
    expect(find.text('Open Alpha App ›'), findsOneWidget);
    await tester.tap(find.byKey(ValueKey('vibe-app-$b')));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.byKey(ValueKey('vibe-details-$a')), findsNothing);
    expect(find.byKey(ValueKey('vibe-details-$b')), findsOneWidget);
    expect(find.text('Open Beta App ›'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Vibe Code page: Just shipped, 🎨 Themes repaints pages', (
    tester,
  ) async {
    final (store, area, a, _) = await _area();
    await _pump(tester, store, VibeHobbyPanel(listId: area.id));
    expect(find.byKey(const ValueKey('vibe-ring-key')), findsOneWidget);
    expect(find.byKey(const ValueKey('vibe-just-shipped')), findsOneWidget);
    expect(find.byKey(ValueKey('vibe-shipped-$a-70')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('vibe-themes')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.byKey(const ValueKey('vibe-themes-sheet')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('vibe-theme-cyberpunk')));
    await tester.pump(const Duration(milliseconds: 600));
    final cyber = vibePresets.firstWhere((p) => p.name == 'Cyberpunk');
    expect(vibePaletteOf(store, area.id), cyber);
    expect(vibeLookOf(store, area.id).ink, Color(cyber.ink));
    // The page theme (app pages too) wears it.
    expect(pageThemeOf(store, a)?.top, cyber.top);
    await tester.tap(find.byKey(const ValueKey('vibe-theme-none')));
    await tester.pump(const Duration(milliseconds: 600));
    expect(vibePaletteOf(store, area.id), isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Related: counts, tap opens just that kind', (tester) async {
    final (store, _, a, _) = await _area();
    final note = await store.addNote(a, title: 'Ring colors');
    await store.link(listRef(a), noteRef(note.id));
    await _pump(tester, store, RelatedCard(ref: listRef(a), counts: true));
    expect(find.text('Notes 1'), findsOneWidget);
    expect(find.text('Tasks 0'), findsOneWidget);
    expect(find.text('Ring colors'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('related-chip-note')));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const ValueKey('related-open-note')), findsOneWidget);
    expect(find.text('Ring colors'), findsOneWidget);
    expect(find.text('Open all Notes ›'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('related-chip-note')));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Ring colors'), findsNothing);
  });
}
