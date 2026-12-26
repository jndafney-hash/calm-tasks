import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/testrun.dart';
import '../../data/test_run.dart';
import '../../data/vibe_sync.dart';
import '../../platform/file_vault.dart';
import '../../platform/secure_window.dart';
import '../app_nav.dart';
import '../settings/test_run_screen.dart';
import '../store_scope.dart';
import '../widgets/keep_place.dart' show Draft;
import '../voice.dart';
import 'bug_page.dart';
import 'markup.dart';

/// Build 306: a bug report is a screenshot with scribbles and a note.
/// Share a screenshot to Calm Tasks, or tap the floating bug, and this
/// sheet opens with the note box ready (type, or tap the mic and talk).
/// It's saved in that app's Test Run under Bug reports.

/// What the app was showing when you tapped the bug ("Today", "Gaming").
final bugScreenName = ValueNotifier<String>('');

/// Build 378: the project whose page is open (for the report's section).
final bugScreenList = ValueNotifier<int?>(null);

/// Wraps the whole app so the floating bug can take its picture.
final bugShotKey = GlobalKey();

/// The app as it looks right now, saved in Test Run files; null if it
/// couldn't be taken.
Future<String?> grabScreen() async {
  // Never a picture of the Vault or a locked note.
  if (SecureWindow.on) return null;
  final b = bugShotKey.currentContext?.findRenderObject();
  if (b is! RenderRepaintBoundary) return null;
  try {
    final img = await b.toImage(pixelRatio: 2);
    final png = await img.toByteData(format: ui.ImageByteFormat.png);
    if (png == null) return null;
    return await FileVault().storeBytes(
      'testrun_files',
      'screen.png',
      png.buffer.asUint8List(),
    );
  } catch (_) {
    return null;
  }
}

/// Opens the bug report sheet with [files] (screenshots). [projectId]:
/// which app it's about (null = Calm Tasks). [shared]: they came from
/// another app's share sheet (then it can become a feature idea instead).
Future<void> openBugReport(
  BuildContext context, {
  List<String> files = const [],
  int? projectId,
  String? screen,
  int? listId,
  VoidCallback? asFeature,
  VoidCallback? asHint,
}) {
  // Build 320: with a screenshot, the bug report page (mark up + note).
  if (files.isNotEmpty) {
    return Navigator.of(context).push<void>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => BugReportPage(
          files: files,
          projectId: projectId,
          screen: screen,
          listId: listId,
          asFeature: asFeature,
          asHint: asHint,
        ),
      ),
    );
  }
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    builder: (_) => BugReportSheet(
      files: files,
      projectId: projectId,
      screen: screen,
      asFeature: asFeature,
      asHint: asHint,
    ),
  );
}

class BugReportSheet extends StatefulWidget {
  const BugReportSheet({
    super.key,
    this.files = const [],
    this.projectId,
    this.screen,
    this.asFeature,
    this.asHint,
  });
  final List<String> files;
  final int? projectId;
  final String? screen;
  final VoidCallback? asFeature;

  /// Build 332: a shared screenshot can go to a game's hint chat.
  final VoidCallback? asHint;

  @override
  State<BugReportSheet> createState() => _BugReportSheetState();
}

class _BugReportSheetState extends State<BugReportSheet> {
  late final _files = [...widget.files];
  late int? _project = widget.projectId;
  final _note = TextEditingController();
  var _busy = false;

  late final _draft = Draft.of(context, 'bug.sheet', _note);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _draft;
  }

  @override
  void dispose() {
    _draft.dispose();
    _note.dispose();
    super.dispose();
  }

  TestRun _run() {
    final store = StoreScope.read(context);
    final p = _project;
    return p == null ? TestRun.of(store) : TestRun.forProject(store, p);
  }

  /// Calm Tasks, then your other vibe code projects.
  List<(int?, String)> _apps() {
    final store = StoreScope.read(context);
    final sync = VibeSync.of(store);
    return [
      (null, 'Calm Tasks'),
      for (final e in sync.links.entries)
        if (e.key != ownRepo)
          if (store.index.list(e.value) case final l? when !l.archived)
            (l.id, l.name),
    ];
  }

  Future<void> _markUp(int i) async {
    final out = await markUp(context, _files[i], note: _note);
    if (out != null && mounted) setState(() => _files[i] = out);
  }

  Future<void> _addPictures() async {
    final more = await FileVault().pickTestRunFiles(photos: true);
    if (more.isNotEmpty && mounted) setState(() => _files.addAll(more));
  }

  /// Saves it under Bug reports; its key.
  Future<String?> _save() async {
    final run = _run();
    final note = _note.text.trim();
    final screen = widget.screen?.trim() ?? '';
    final text = note.isEmpty
        ? (screen.isEmpty ? 'Bug report' : 'Bug on $screen')
        : note;
    return run.addIdea(
      text,
      bug: true,
      page: screen.isEmpty ? null : screen,
      brief: IdeaBrief(
        files: _files,
        now: note,
        areas: [if (screen.isNotEmpty) screen],
      ),
    );
  }

  Future<void> _finish({required bool send}) async {
    if (_busy) return;
    setState(() => _busy = true);
    final run = _run();
    final key = await _save();
    _draft.sent();
    if (!mounted) return;
    final nav = Navigator.of(context);
    final messenger = ScaffoldMessenger.maybeOf(context);
    final store = StoreScope.read(context);
    nav.pop();
    if (key == null) return;
    final idea = run.ideaByKey(key);
    if (send && idea != null) {
      final ctx = appNavigator.currentContext ?? nav.context;
      if (ctx.mounted) await sendIdeas(ctx, run, [idea]);
      return;
    }
    messenger?.showSnackBar(
      SnackBar(
        content: Text('Saved in ${run.appName} › Test Run › Bug reports'),
        action: SnackBarAction(
          label: 'View',
          onPressed: () async {
            await TestRun.setActive(store, run.projectId);
            await run.setKind('bugs');
            appNavigator.currentState?.push(TestRunScreen.route(tab: 1));
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final run = _run();
    final apps = _apps();
    final name = apps
        .firstWhere((a) => a.$1 == _project, orElse: () => apps.first)
        .$2;
    Widget chip(Widget child, {Key? key, VoidCallback? onTap, Color? bg}) =>
        Material(
          key: key,
          color: bg ?? scheme.secondaryContainer,
          shape: const StadiumBorder(),
          child: InkWell(
            customBorder: const StadiumBorder(),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              child: DefaultTextStyle.merge(
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 12.5,
                  color: scheme.onSecondaryContainer,
                ),
                child: child,
              ),
            ),
          ),
        );
    return Padding(
      padding: EdgeInsets.fromLTRB(
        18,
        0,
        18,
        14 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Text('🐞', style: TextStyle(fontSize: 22)),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    'Report a bug',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleLarge
                        ?.copyWith(fontWeight: FontWeight.w800),
                  ),
                ),
                const Spacer(),
                if (_files.isNotEmpty)
                  chip(
                    key: const ValueKey('bug-markup'),
                    onTap: () => _markUp(0),
                    const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.edit_rounded, size: 15),
                        SizedBox(width: 5),
                        Text('Mark up'),
                      ],
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                PopupMenuButton<int>(
                  key: const ValueKey('bug-app'),
                  tooltip: 'Which app',
                  onSelected: (i) => setState(() => _project = apps[i].$1),
                  itemBuilder: (_) => [
                    for (final (i, a) in apps.indexed)
                      PopupMenuItem(
                        key: ValueKey('bug-app-${a.$1 ?? 'calm'}'),
                        value: i,
                        child: Text(a.$2),
                      ),
                  ],
                  child: chip(
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(name),
                        const Icon(Icons.arrow_drop_down_rounded, size: 18),
                      ],
                    ),
                  ),
                ),
                if (run.currentBuild > 0)
                  chip(Text('Build ${run.currentBuild}')),
                if ((widget.screen ?? '').isNotEmpty)
                  chip(Text(widget.screen!)),
              ],
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 96,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  for (final (i, f) in _files.indexed)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: Stack(
                        children: [
                          GestureDetector(
                            key: ValueKey('bug-pic-$i'),
                            onTap: () => _markUp(i),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(14),
                              child: Image.file(
                                File(f),
                                width: 66,
                                height: 96,
                                fit: BoxFit.cover,
                                errorBuilder: (_, _, _) => Container(
                                  width: 66,
                                  color: scheme.surfaceContainerHighest,
                                  child: const Icon(Icons.image_outlined),
                                ),
                              ),
                            ),
                          ),
                          Positioned(
                            right: 2,
                            top: 2,
                            child: GestureDetector(
                              key: ValueKey('bug-pic-remove-$i'),
                              onTap: () => setState(() => _files.removeAt(i)),
                              child: const CircleAvatar(
                                radius: 11,
                                backgroundColor: Colors.black54,
                                child: Icon(
                                  Icons.close_rounded,
                                  size: 14,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  GestureDetector(
                    key: const ValueKey('bug-add-pic'),
                    onTap: _addPictures,
                    child: Container(
                      width: 66,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: scheme.outlineVariant),
                      ),
                      child: Icon(
                        Icons.add_photo_alternate_outlined,
                        color: scheme.primary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Stack(
              children: [
                TextField(
                  key: const ValueKey('bug-note'),
                  controller: _note,
                  autofocus: true,
                  minLines: 3,
                  maxLines: 8,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: InputDecoration(
                    hintText: 'What went wrong? Type it, or tap the mic.',
                    contentPadding: const EdgeInsets.fromLTRB(14, 14, 70, 14),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(18),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(18),
                      borderSide: BorderSide(color: scheme.primary, width: 2),
                    ),
                  ),
                ),
                if (voiceOn(StoreScope.of(context)))
                  Positioned(
                    right: 8,
                    bottom: 8,
                    child: MicButton(controller: _note, big: true),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: FilledButton.tonal(
                    key: const ValueKey('bug-save'),
                    onPressed: _busy ? null : () => _finish(send: false),
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                    child: const Text('Save to Test Run'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: FilledButton(
                    key: const ValueKey('bug-send'),
                    onPressed: _busy ? null : () => _finish(send: true),
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                    child: const Text('Send to Claude ›'),
                  ),
                ),
              ],
            ),
            if (widget.asFeature != null)
              TextButton(
                key: const ValueKey('bug-as-feature'),
                onPressed: () {
                  Navigator.pop(context);
                  widget.asFeature!();
                },
                child: const Text('It’s a feature idea instead'),
              ),
            if (widget.asHint != null)
              TextButton(
                key: const ValueKey('bug-as-hint'),
                onPressed: () {
                  Navigator.pop(context);
                  widget.asHint!();
                },
                child: const Text('✨ Ask for a game hint instead'),
              ),
          ],
        ),
      ),
    );
  }
}
