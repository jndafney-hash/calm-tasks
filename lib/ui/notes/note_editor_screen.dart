import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_quill/flutter_quill.dart';
// Quill still themes itself from Flutter's built-in material library.
// ignore: deprecated_member_use
import 'package:flutter/material.dart' as fm;
import 'package:material_ui/material_ui.dart';

import '../../core/dates.dart';
import '../../core/models.dart';
import '../../core/notes.dart';
import '../../core/tags.dart';
import '../../data/task_store.dart';
import '../../platform/file_vault.dart';
import '../../platform/note_lock.dart';
import '../../core/related.dart';
import '../related/related_card.dart';
import '../store_scope.dart';
import '../tags/tag_text.dart';
import '../tags/tags_section.dart';
import '../ink/drawing_screen.dart';
import '../ink/ink_painter.dart';
import 'folder_widgets.dart';
import 'note_style.dart';
import 'pdf_note.dart';
import 'voice.dart';
import '../../platform/secure_window.dart';
import '../voice.dart';

/// A note, full screen: title, then rich text (headings, bold, colors,
/// bullet / numbered lists, checklists, photos). Saves as you type. Pin,
/// color, move to a folder or delete (with Undo) from the top bar. An
/// untouched new note is removed when you leave.
class NoteEditorScreen extends StatefulWidget {
  const NoteEditorScreen({
    super.key,
    required this.noteId,
    this.isNew = false,
    this.vault,
  });

  final int noteId;
  final bool isNew;
  final FileVault? vault;

  static Route<void> route(int noteId, {bool isNew = false}) =>
      MaterialPageRoute(
        builder: (_) => NoteEditorScreen(noteId: noteId, isNew: isNew),
      );

  @override
  State<NoteEditorScreen> createState() => _NoteEditorScreenState();
}

class _NoteEditorScreenState extends State<NoteEditorScreen> {
  final _title = TagTextController();
  late final QuillController _quill;
  final _focus = FocusNode();
  final _scroll = ScrollController();
  late TaskStore _store;
  late final FileVault _vault = widget.vault ?? FileVault();
  Timer? _debounce;
  var _ready = false;
  var _deleted = false;

  /// A locked note shows nothing until the phone's lock says yes.
  var _unlocked = false;
  var _asked = false;

  /// Whether this screen holds [SecureWindow] (while the note is locked).
  var _secure = false;

  void _syncSecure(bool locked) {
    if (locked == _secure) return;
    _secure = locked;
    locked ? SecureWindow.hold() : SecureWindow.release();
  }

  Future<void> _unlock() async {
    final ok = await NoteLock.instance.unlock(
      context,
      reason: 'Open your locked note',
    );
    if (ok && mounted) setState(() => _unlocked = true);
  }

  Widget _lockedView(ProjectNote n) {
    if (!_asked) {
      _asked = true;
      if (NoteLock.instance.isOpen) {
        _unlocked = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) setState(() {});
        });
      } else {
        WidgetsBinding.instance.addPostFrameCallback((_) => _unlock());
      }
    }
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.lock_rounded, size: 56, color: scheme.primary),
              const SizedBox(height: 16),
              Text(
                n.displayTitle,
                style: text.titleLarge,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                'This note is locked.',
                style: text.bodyMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 24),
              FilledButton.icon(
                onPressed: _unlock,
                icon: const Icon(Icons.fingerprint_rounded),
                label: const Text('Unlock'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _toggleLock(ProjectNote n) async {
    final messenger = ScaffoldMessenger.of(context);
    // Asking first also checks the phone has a lock to use.
    if (!await NoteLock.instance.unlock(
      context,
      reason: n.locked ? 'Remove the lock' : 'Lock this note',
    )) {
      return;
    }
    _flush();
    await _store.updateNote(
      _store.note(n.id)!.copyWith(locked: !n.locked),
      touch: false,
    );
    _unlocked = true;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            n.locked
                ? 'Lock removed'
                : 'Locked: it opens with your fingerprint, face or screen lock',
          ),
        ),
      );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _store = StoreScope.read(context);
    if (!_ready) {
      final n = _store.note(widget.noteId);
      _title.text = n?.title ?? '';
      final ops = n == null ? NoteContent.fromText('').ops : n.rich.ops;
      Document doc;
      try {
        doc = Document.fromJson(ops);
      } catch (_) {
        doc = Document()..insert(0, n?.body ?? '');
      }
      _quill = QuillController(
        document: doc,
        selection: const TextSelection.collapsed(offset: 0),
      );
      _quill.addListener(_onEdit);
      _ready = true;
    }
  }

  @override
  void dispose() {
    _syncSecure(false);
    if (!_deleted) {
      final n = _store.note(widget.noteId);
      if (n != null && widget.isNew && _isEmpty) {
        _store.deleteNote(n.id, trash: false);
      } else {
        _flush();
      }
    }
    _quill.removeListener(_onEdit);
    _quill.dispose();
    _title.dispose();
    _focus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  bool get _isEmpty =>
      _title.text.trim().isEmpty &&
      _plain.trim().isEmpty &&
      NoteContent.parse(_json).attachments.isEmpty;

  String get _plain => _quill.document
      .toPlainText()
      .replaceAll('\uFFFC', '')
      .replaceAll(RegExp(r'\n+$'), '');

  String get _json => jsonEncode(_quill.document.toDelta().toJson());

  void _onEdit() {
    // Toolbar buttons follow the cursor; text changes get saved.
    setState(() {});
    _changed();
  }

  void _changed() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 500), _flush);
  }

  void _flush() {
    _debounce?.cancel();
    final n = _store.note(widget.noteId);
    if (n == null) return;
    final json = _json, plain = _plain;
    if (n.title == _title.text && n.body == plain && n.content == json) {
      return;
    }
    _store.updateNote(
      n.copyWith(title: _title.text, body: plain, content: json),
    );
  }

  // ------------------------------------------------------------ formatting

  Attribute? _active(String key) => _quill.getSelectionStyle().attributes[key];

  bool _has(Attribute a) => _active(a.key)?.value == a.value;

  void _toggle(Attribute a) {
    _quill.formatSelection(_has(a) ? Attribute.clone(a, null) : a);
  }

  void _toggleList(Attribute a) {
    final cur = _active(Attribute.list.key)?.value;
    final isChecklist =
        a.value == Attribute.unchecked.value &&
        (cur == 'checked' || cur == 'unchecked');
    _quill.formatSelection(
      cur == a.value || isChecklist ? Attribute.clone(Attribute.list, null) : a,
    );
  }

  void _cycleHeading() {
    final h = _active(Attribute.header.key)?.value;
    _quill.formatSelection(switch (h) {
      1 => Attribute.h2,
      2 => Attribute.clone(Attribute.header, null),
      _ => Attribute.h1,
    });
  }

  Future<void> _highlight() async {
    final scheme = Theme.of(context).colorScheme;
    const colors = [
      ('Yellow', '#FFE58F'),
      ('Green', '#B7EB8F'),
      ('Blue', '#91D5FF'),
      ('Pink', '#FFADD2'),
    ];
    const inks = [
      ('Red', '#D9534F'),
      ('Blue', '#2F6FB0'),
      ('Green', '#3C8D5A'),
      ('Purple', '#7B5BB5'),
    ];
    final pick = await showModalBottomSheet<Attribute>(
      context: context,
      showDragHandle: true,
      builder: (context) {
        Widget swatch(
          String label,
          String hex,
          Attribute a, {
          bool ink = false,
        }) {
          final c = Color(int.parse('FF${hex.substring(1)}', radix: 16));
          return Semantics(
            button: true,
            label: '$label ${ink ? 'text' : 'highlight'}',
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () => Navigator.pop(context, a),
              child: Container(
                width: 52,
                height: 44,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: ink ? scheme.surfaceContainerHigh : c,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  'Aa',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: ink ? c : Colors.black87,
                  ),
                ),
              ),
            ),
          );
        }

        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Highlight',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    for (final (l, h) in colors)
                      swatch(l, h, BackgroundAttribute(h)),
                    _ClearSwatch(
                      onTap: () => Navigator.pop(
                        context,
                        const BackgroundAttribute(null),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                Text(
                  'Text color',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    for (final (l, h) in inks)
                      swatch(l, h, ColorAttribute(h), ink: true),
                    _ClearSwatch(
                      onTap: () =>
                          Navigator.pop(context, const ColorAttribute(null)),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
    if (pick != null) _quill.formatSelection(pick);
  }

  void _insert(List<BlockEmbed> embeds) {
    var at = _quill.selection.baseOffset;
    if (at < 0 || at > _quill.document.length - 1) {
      at = _quill.document.length - 1;
    }
    for (final e in embeds) {
      _quill.replaceText(at, 0, e, null);
      at++;
    }
    _quill.updateSelection(
      TextSelection.collapsed(offset: at),
      ChangeSource.local,
    );
  }

  /// Build 306: talk, and the words go in where the cursor is.
  Future<void> _dictate() async {
    final c = TextEditingController();
    final text = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (s) => Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          0,
          20,
          20 + MediaQuery.viewInsetsOf(s).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Dictate', style: Theme.of(s).textTheme.titleLarge),
            const SizedBox(height: 4),
            const Text('Tap the mic and talk; fix anything, then Insert.'),
            const SizedBox(height: 12),
            Stack(
              children: [
                TextField(
                  key: const ValueKey('dictate-text'),
                  controller: c,
                  minLines: 3,
                  maxLines: 8,
                  decoration: InputDecoration(
                    contentPadding: const EdgeInsets.fromLTRB(14, 14, 70, 14),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                ),
                Positioned(
                  right: 8,
                  bottom: 8,
                  child: MicButton(controller: c, big: true),
                ),
              ],
            ),
            const SizedBox(height: 12),
            FilledButton(
              key: const ValueKey('dictate-insert'),
              onPressed: () => Navigator.pop(s, c.text),
              child: const Text('Insert'),
            ),
          ],
        ),
      ),
    );
    c.dispose();
    final t = text?.trim() ?? '';
    if (t.isEmpty || !mounted) return;
    var at = _quill.selection.baseOffset;
    if (at < 0 || at > _quill.document.length - 1) {
      at = _quill.document.length - 1;
    }
    _quill.replaceText(
      at,
      0,
      t,
      TextSelection.collapsed(offset: at + t.length),
    );
  }

  Future<void> _addPhotos() async {
    final paths = await _vault.pickNotePhotos();
    if (paths.isEmpty || !mounted) return;
    _insert([for (final p in paths) BlockEmbed.image(p)]);
  }

  /// A new drawing page; added to the note if anything was drawn.
  Future<void> _addDrawing() async {
    final path = await _vault.newNoteFile('note_ink', '.json');
    if (!mounted) return;
    await Navigator.of(context).push(DrawingScreen.route(path));
    if (!mounted) return;
    if (InkPreview.read(path).isEmpty) {
      await _vault.deleteAll([path]);
      return;
    }
    _insert([BlockEmbed(NoteAttachment.ink, path)]);
  }

  Future<void> _addVoice() async {
    final clip = await recordVoice(context);
    if (clip == null || !mounted) return;
    _insert([BlockEmbed(NoteAttachment.audio, clip.data)]);
  }

  Future<void> _addPdf() async {
    final pdf = await pickPdf(context);
    if (pdf == null || !mounted) return;
    _insert([BlockEmbed(NoteAttachment.pdf, pdf.data)]);
  }

  Future<void> _insertMenu() async {
    final pick = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (id, icon, label, sub) in [
              ('photo', Icons.image_outlined, 'Photo', 'From your gallery'),
              (
                'draw',
                Icons.draw_outlined,
                'Handwriting or drawing',
                'Pen, pencil, highlighter; a stylus works best',
              ),
              (
                'voice',
                Icons.mic_none_rounded,
                'Voice recording',
                'Record now',
              ),
              (
                'pdf',
                Icons.picture_as_pdf_outlined,
                'PDF',
                'Read it here and write on its pages',
              ),
            ])
              ListTile(
                leading: Icon(icon),
                title: Text(label),
                subtitle: Text(sub),
                onTap: () => Navigator.pop(context, id),
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    switch (pick) {
      case 'photo':
        await _addPhotos();
      case 'draw':
        await _addDrawing();
      case 'voice':
        await _addVoice();
      case 'pdf':
        await _addPdf();
    }
  }

  // --------------------------------------------------------------- actions

  Future<void> _delete() async {
    final nav = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    _deleted = true;
    _flush();
    _debounce?.cancel();
    final gone = await _store.deleteNote(widget.noteId);
    nav.pop();
    if (gone == null ||
        (gone.title.isEmpty &&
            gone.body.isEmpty &&
            gone.rich.attachments.isEmpty)) {
      return;
    }
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          persist: false,
          duration: const Duration(seconds: 10),
          content: Text('Deleted “${gone.displayTitle}”'),
          action: SnackBarAction(
            label: 'Undo',
            onPressed: () => _store.restoreNote(gone),
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final n = store.note(widget.noteId);
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    if (n == null) return Scaffold(appBar: AppBar());
    _syncSecure(n.locked);
    if (n.locked && !_unlocked) return _lockedView(n);
    final project = n.inProject ? store.index.list(n.listId) : null;
    final path = store.folders.pathTo(n.folderId);
    final bg = noteTint(context, n.color);
    final tags = tagsIn('${_title.text}\n${n.body}');
    final use24h = MediaQuery.of(context).alwaysUse24HourFormat;

    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(
        backgroundColor: bg,
        centerTitle: true,
        title: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: n.inProject ? null : () => _move(n),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (!n.inProject)
                  Icon(
                    path.isEmpty
                        ? Icons.folder_off_outlined
                        : Icons.folder_rounded,
                    size: 16,
                    color: path.isEmpty
                        ? scheme.onSurfaceVariant
                        : Color(path.last.color),
                  ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    project?.name ??
                        (path.isEmpty
                            ? 'No folder'
                            : path.map((f) => f.name).join(' › ')),
                    overflow: TextOverflow.ellipsis,
                    style: text.bodyMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        actions: [
          IconButton(
            tooltip: n.pinned ? 'Unpin' : 'Pin to top',
            icon: Icon(
              n.pinned ? Icons.push_pin_rounded : Icons.push_pin_outlined,
              color: n.pinned ? scheme.primary : null,
            ),
            onPressed: () {
              _flush();
              store.updateNote(
                store.note(n.id)!.copyWith(pinned: !n.pinned),
                touch: false,
              );
            },
          ),
          IconButton(
            tooltip: 'Note color',
            icon: const Icon(Icons.palette_outlined),
            onPressed: () async {
              final c = await pickNoteColor(context, n.color);
              if (c == null) return;
              _flush();
              await store.updateNote(
                store.note(n.id)!.copyWith(color: c == -1 ? null : c),
                touch: false,
              );
            },
          ),
          PopupMenuButton<String>(
            tooltip: 'More',
            onSelected: (v) {
              if (v == 'move') _move(n);
              if (v == 'lock') _toggleLock(n);
              if (v == 'delete') _delete();
            },
            itemBuilder: (_) => [
              PopupMenuItem(
                value: 'lock',
                child: ListTile(
                  leading: Icon(
                    n.locked
                        ? Icons.lock_open_rounded
                        : Icons.lock_outline_rounded,
                  ),
                  title: Text(n.locked ? 'Remove lock' : 'Lock note'),
                ),
              ),
              if (!n.inProject)
                const PopupMenuItem(
                  value: 'move',
                  child: ListTile(
                    leading: Icon(Icons.drive_file_move_outline),
                    title: Text('Move to folder'),
                  ),
                ),
              const PopupMenuItem(
                value: 'delete',
                child: ListTile(
                  leading: Icon(Icons.delete_outline_rounded),
                  title: Text('Delete note'),
                ),
              ),
            ],
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: GestureDetector(
              // Tapping the empty space below the text puts the cursor there.
              behavior: HitTestBehavior.translucent,
              onTap: () => _focus.requestFocus(),
              child: ListView(
                controller: _scroll,
                padding: const EdgeInsets.fromLTRB(24, 4, 24, 80),
                children: [
                  TextField(
                    controller: _title,
                    textCapitalization: TextCapitalization.sentences,
                    maxLines: null,
                    onChanged: (_) => _changed(),
                    textInputAction: TextInputAction.next,
                    onSubmitted: (_) => _focus.requestFocus(),
                    style: text.headlineSmall,
                    decoration: const InputDecoration(
                      hintText: 'Title',
                      border: InputBorder.none,
                      filled: false,
                    ),
                  ),
                  TagSuggestions(controller: _title),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(
                      'Edited ${relativeDay(n.updatedAt, store.now).toLowerCase()} · '
                      '${formatMinutes(n.updatedAt.hour * 60 + n.updatedAt.minute, use24h: use24h)}',
                      style: text.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  // Quill reads Flutter's own Theme, not material_ui's:
                  // hand it the app's colors (check boxes, selection).
                  fm.Theme(
                    data: _quillTheme(context, bg),
                    child: QuillEditor(
                      controller: _quill,
                      focusNode: _focus,
                      scrollController: _scroll,
                      config: QuillEditorConfig(
                        scrollable: false,
                        placeholder: 'Write anything… #tags too',
                        padding: EdgeInsets.zero,
                        minHeight: 240,
                        embedBuilders: [
                          _PhotoEmbed(onRemove: _removeEmbed),
                          _InkEmbed(onRemove: _removeEmbed),
                          _VoiceEmbed(onRemove: _removeEmbed),
                          _PdfEmbed(onRemove: _removeEmbed),
                        ],
                        customStyles: _styles(context),
                      ),
                    ),
                  ),
                  TagsSection(
                    controller: _title,
                    fixed: tags,
                    onChanged: _changed,
                    padding: const EdgeInsets.only(top: 20),
                  ),
                  const SizedBox(height: 16),
                  RelatedCard(ref: noteRef(n.id)),
                ],
              ),
            ),
          ),
          _Toolbar(
            background: Color.alphaBlend(
              scheme.surfaceContainerHigh.withValues(alpha: 0.9),
              bg,
            ),
            buttons: [
              _Tool(
                Icons.checklist_rounded,
                'Checklist',
                _has(Attribute.unchecked) || _has(Attribute.checked),
                () => _toggleList(Attribute.unchecked),
              ),
              _Tool(
                Icons.format_list_bulleted_rounded,
                'Bullets',
                _has(Attribute.ul),
                () => _toggleList(Attribute.ul),
              ),
              _Tool(
                Icons.format_list_numbered_rounded,
                'Numbers',
                _has(Attribute.ol),
                () => _toggleList(Attribute.ol),
              ),
              _Tool(
                Icons.add_circle_outline_rounded,
                'Insert photo, drawing, voice or PDF',
                false,
                _insertMenu,
              ),
              _Tool(Icons.draw_outlined, 'Handwriting', false, _addDrawing),
              _Tool(Icons.mic_none_rounded, 'Voice note', false, _addVoice),
              if (voiceOn(StoreScope.of(context)))
                _Tool(
                  Icons.record_voice_over_outlined,
                  'Dictate (type by talking)',
                  false,
                  _dictate,
                ),
              _Tool(
                Icons.title_rounded,
                switch (_active(Attribute.header.key)?.value) {
                  1 => 'Heading 1 (tap for 2)',
                  2 => 'Heading 2 (tap for none)',
                  _ => 'Heading',
                },
                _active(Attribute.header.key)?.value != null,
                _cycleHeading,
              ),
              _Tool(
                Icons.format_bold_rounded,
                'Bold',
                _has(Attribute.bold),
                () => _toggle(Attribute.bold),
              ),
              _Tool(
                Icons.format_italic_rounded,
                'Italic',
                _has(Attribute.italic),
                () => _toggle(Attribute.italic),
              ),
              _Tool(
                Icons.format_underlined_rounded,
                'Underline',
                _has(Attribute.underline),
                () => _toggle(Attribute.underline),
              ),
              _Tool(
                Icons.strikethrough_s_rounded,
                'Strikethrough',
                _has(Attribute.strikeThrough),
                () => _toggle(Attribute.strikeThrough),
              ),
              _Tool(
                Icons.border_color_outlined,
                'Highlight and color',
                _active(Attribute.background.key) != null ||
                    _active(Attribute.color.key) != null,
                _highlight,
              ),
              _Tool(
                Icons.undo_rounded,
                'Undo',
                false,
                _quill.hasUndo ? _quill.undo : null,
              ),
              _Tool(
                Icons.redo_rounded,
                'Redo',
                false,
                _quill.hasRedo ? _quill.redo : null,
              ),
            ],
          ),
        ],
      ),
    );
  }

  void _removeEmbed(int offset) {
    _quill.replaceText(offset, 1, '', TextSelection.collapsed(offset: offset));
  }

  Future<void> _move(ProjectNote n) async {
    final c = await pickFolder(context, current: n.folderId, title: 'Move to');
    if (c == null || !mounted) return;
    _flush();
    await _store.updateNote(
      _store.note(n.id)!.copyWith(folderId: c.folderId),
      touch: false,
    );
  }

  fm.ThemeData _quillTheme(BuildContext context, Color bg) {
    final scheme = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return fm.ThemeData(
      brightness: dark ? Brightness.dark : Brightness.light,
      colorScheme:
          fm.ColorScheme.fromSeed(
            seedColor: scheme.primary,
            brightness: dark ? Brightness.dark : Brightness.light,
          ).copyWith(
            primary: scheme.primary,
            onPrimary: scheme.onPrimary,
            surface: bg,
            onSurface: scheme.onSurface,
          ),
      textSelectionTheme: fm.TextSelectionThemeData(
        cursorColor: scheme.primary,
        selectionColor: scheme.primary.withValues(alpha: 0.25),
        selectionHandleColor: scheme.primary,
      ),
    );
  }

  DefaultStyles _styles(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final base = text.bodyLarge!.copyWith(
      height: 1.55,
      color: scheme.onSurface,
    );
    const none = HorizontalSpacing(0, 0);
    return DefaultStyles(
      paragraph: DefaultTextBlockStyle(
        base,
        none,
        const VerticalSpacing(2, 2),
        const VerticalSpacing(0, 0),
        null,
      ),
      h1: DefaultTextBlockStyle(
        text.headlineSmall!.copyWith(
          fontWeight: FontWeight.w700,
          color: scheme.onSurface,
        ),
        none,
        const VerticalSpacing(14, 4),
        const VerticalSpacing(0, 0),
        null,
      ),
      h2: DefaultTextBlockStyle(
        text.titleLarge!.copyWith(
          fontWeight: FontWeight.w700,
          color: scheme.onSurface,
        ),
        none,
        const VerticalSpacing(10, 2),
        const VerticalSpacing(0, 0),
        null,
      ),
      placeHolder: DefaultTextBlockStyle(
        base.copyWith(color: scheme.onSurfaceVariant.withValues(alpha: 0.7)),
        none,
        const VerticalSpacing(0, 0),
        const VerticalSpacing(0, 0),
        null,
      ),
    );
  }
}

class _ClearSwatch extends StatelessWidget {
  const _ClearSwatch({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      label: 'None',
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Container(
          width: 52,
          height: 44,
          decoration: BoxDecoration(
            border: Border.all(color: scheme.outlineVariant),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(
            Icons.format_color_reset_outlined,
            color: scheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}

class _Tool {
  const _Tool(this.icon, this.label, this.active, this.onTap);
  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback? onTap;
}

/// The formatting row above the keyboard.
class _Toolbar extends StatelessWidget {
  const _Toolbar({required this.buttons, required this.background});

  final List<_Tool> buttons;
  final Color background;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: background,
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 56,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            children: [
              for (final b in buttons)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: IconButton(
                    tooltip: b.label,
                    isSelected: b.active,
                    onPressed: b.onTap,
                    style: IconButton.styleFrom(
                      backgroundColor: b.active
                          ? scheme.primaryContainer
                          : null,
                      foregroundColor: b.active
                          ? scheme.onPrimaryContainer
                          : scheme.onSurface,
                      minimumSize: const Size(44, 44),
                    ),
                    icon: Icon(b.icon),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A drawing in a note, on its paper; tap to keep drawing.
class _InkEmbed extends EmbedBuilder {
  const _InkEmbed({required this.onRemove});

  final void Function(int offset) onRemove;

  @override
  String get key => NoteAttachment.ink;

  @override
  Widget build(BuildContext context, EmbedContext embedContext) {
    final path = embedContext.node.value.data as String;
    final offset = embedContext.node.documentOffset;
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Stack(
        children: [
          Material(
            color: paperColor,
            clipBehavior: Clip.antiAlias,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(color: scheme.outlineVariant),
            ),
            child: InkWell(
              onTap: () =>
                  Navigator.of(context).push(DrawingScreen.route(path)),
              child: InkPreview(path: path, minHeight: 280),
            ),
          ),
          Positioned(
            right: 4,
            top: 4,
            child: PopupMenuButton<String>(
              tooltip: 'Drawing options',
              icon: const Icon(
                Icons.more_horiz_rounded,
                color: Color(0xFF55606E),
              ),
              onSelected: (v) {
                if (v == 'edit') {
                  Navigator.of(context).push(DrawingScreen.route(path));
                } else {
                  onRemove(offset);
                }
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'edit', child: Text('Draw more')),
                PopupMenuItem(value: 'remove', child: Text('Remove from note')),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _VoiceEmbed extends EmbedBuilder {
  const _VoiceEmbed({required this.onRemove});

  final void Function(int offset) onRemove;

  @override
  String get key => NoteAttachment.audio;

  @override
  Widget build(BuildContext context, EmbedContext embedContext) {
    final clip = NoteAttachment.fromEmbed(key, embedContext.node.value.data);
    final offset = embedContext.node.documentOffset;
    if (clip == null) return const SizedBox();
    return VoicePlayer(
      key: ValueKey(clip.path),
      clip: clip,
      onRemove: () => onRemove(offset),
    );
  }
}

class _PdfEmbed extends EmbedBuilder {
  const _PdfEmbed({required this.onRemove});

  final void Function(int offset) onRemove;

  @override
  String get key => NoteAttachment.pdf;

  @override
  Widget build(BuildContext context, EmbedContext embedContext) {
    final pdf = NoteAttachment.fromEmbed(key, embedContext.node.value.data);
    final offset = embedContext.node.documentOffset;
    if (pdf == null) return const SizedBox();
    return PdfCard(pdf: pdf, onRemove: () => onRemove(offset));
  }
}

/// A photo in a note: rounded, tap for full screen (zoom, remove).
class _PhotoEmbed extends EmbedBuilder {
  const _PhotoEmbed({required this.onRemove});

  final void Function(int offset) onRemove;

  @override
  String get key => BlockEmbed.imageType;

  @override
  Widget build(BuildContext context, EmbedContext embedContext) {
    final path = embedContext.node.value.data as String;
    final offset = embedContext.node.documentOffset;
    final scheme = Theme.of(context).colorScheme;
    final file = File(path);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: GestureDetector(
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) =>
                _PhotoViewer(path: path, onRemove: () => onRemove(offset)),
          ),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 360),
            child: Image.file(
              file,
              fit: BoxFit.cover,
              width: double.infinity,
              errorBuilder: (_, _, _) => Container(
                height: 120,
                color: scheme.surfaceContainerHighest,
                alignment: Alignment.center,
                child: Icon(
                  Icons.broken_image_outlined,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PhotoViewer extends StatelessWidget {
  const _PhotoViewer({required this.path, required this.onRemove});

  final String path;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.black,
    appBar: AppBar(
      backgroundColor: Colors.black,
      foregroundColor: Colors.white,
      actions: [
        IconButton(
          tooltip: 'Remove from note',
          icon: const Icon(Icons.delete_outline_rounded),
          onPressed: () {
            onRemove();
            Navigator.pop(context);
          },
        ),
      ],
    ),
    body: InteractiveViewer(
      maxScale: 5,
      child: Center(child: Image.file(File(path))),
    ),
  );
}
