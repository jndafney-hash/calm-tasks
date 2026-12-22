import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../data/task_store.dart';
import '../store_scope.dart';
import '../tags/tag_text.dart';

/// Full-screen note: title and body, saved as you type. Pin or delete from
/// the top bar. An untouched new note is removed when you leave.
class NoteEditorScreen extends StatefulWidget {
  const NoteEditorScreen({super.key, required this.noteId, this.isNew = false});

  final int noteId;
  final bool isNew;

  static Route<void> route(int noteId, {bool isNew = false}) =>
      MaterialPageRoute(
        builder: (_) => NoteEditorScreen(noteId: noteId, isNew: isNew),
      );

  @override
  State<NoteEditorScreen> createState() => _NoteEditorScreenState();
}

class _NoteEditorScreenState extends State<NoteEditorScreen> {
  final _title = TagTextController();
  final _body = TagTextController();
  late TaskStore _store;
  Timer? _debounce;
  var _ready = false;
  var _deleted = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _store = StoreScope.read(context);
    if (!_ready) {
      final n = _store.note(widget.noteId);
      _title.text = n?.title ?? '';
      _body.text = n?.body ?? '';
      _ready = true;
    }
  }

  @override
  void dispose() {
    if (!_deleted) {
      final n = _store.note(widget.noteId);
      if (n != null &&
          widget.isNew &&
          _title.text.trim().isEmpty &&
          _body.text.trim().isEmpty) {
        _store.deleteNote(n.id);
      } else {
        _flush();
      }
    }
    _title.dispose();
    _body.dispose();
    super.dispose();
  }

  void _changed() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 500), _flush);
  }

  void _flush() {
    _debounce?.cancel();
    final n = _store.note(widget.noteId);
    if (n == null) return;
    if (n.title == _title.text && n.body == _body.text) return;
    _store.updateNote(n.copyWith(title: _title.text, body: _body.text));
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final n = store.note(widget.noteId);
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    if (n == null) return Scaffold(appBar: AppBar());
    final project = store.index.list(n.listId);

    return Scaffold(
      backgroundColor: scheme.surfaceContainerLowest,
      appBar: AppBar(
        backgroundColor: scheme.surfaceContainerLowest,
        centerTitle: true,
        title: Text(
          project?.name ?? '',
          style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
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
            tooltip: 'Delete note',
            icon: const Icon(Icons.delete_outline_rounded),
            onPressed: () async {
              final nav = Navigator.of(context);
              final ok = await showDialog<bool>(
                context: context,
                builder: (d) => AlertDialog(
                  title: const Text('Delete this note?'),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(d, false),
                      child: const Text('Cancel'),
                    ),
                    FilledButton(
                      onPressed: () => Navigator.pop(d, true),
                      child: const Text('Delete'),
                    ),
                  ],
                ),
              );
              if (ok == true) {
                _deleted = true;
                _debounce?.cancel();
                await store.deleteNote(n.id);
                nav.pop();
              }
            },
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(24, 8, 24, 48),
        children: [
          TextField(
            controller: _title,
            autofocus: widget.isNew,
            textCapitalization: TextCapitalization.sentences,
            maxLines: null,
            onChanged: (_) => _changed(),
            style: text.headlineMedium,
            decoration: const InputDecoration(hintText: 'Title'),
          ),
          TagSuggestions(controller: _title),
          const SizedBox(height: 12),
          TextField(
            controller: _body,
            maxLines: null,
            minLines: 12,
            keyboardType: TextInputType.multiline,
            textCapitalization: TextCapitalization.sentences,
            onChanged: (_) => _changed(),
            style: text.bodyLarge?.copyWith(height: 1.6),
            decoration: InputDecoration(
              hintText: 'Write anything… #tags too',
              hintStyle: TextStyle(
                color: scheme.onSurfaceVariant.withValues(alpha: 0.7),
              ),
            ),
          ),
          TagSuggestions(controller: _body),
        ],
      ),
    );
  }
}
