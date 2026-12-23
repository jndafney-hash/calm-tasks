import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/task_store.dart';
import '../../core/task_fields.dart';
import '../../platform/links.dart';
import '../store_scope.dart';
import '../places/saved_places.dart';
import '../appointments/appointments.dart';
import '../app_shortcuts.dart';

IconData fieldIcon(FieldKind k) => switch (k) {
  FieldKind.phone => Icons.call_outlined,
  FieldKind.email => Icons.mail_outline_rounded,
  FieldKind.website => Icons.link_rounded,
  FieldKind.address => Icons.place_outlined,
  FieldKind.custom => Icons.label_outline_rounded,
  FieldKind.app => Icons.apps_rounded,
};

/// "Details" on a task page: phone numbers, emails, websites, addresses
/// and custom fields. Tap one to call / write / open / navigate.
class TaskFieldsCard extends StatelessWidget {
  const TaskFieldsCard({super.key, required this.taskId});

  final int taskId;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final fields = store.fieldsFor(taskId);
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 14, 8, 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Text('Details', style: text.titleMedium),
            ),
            const SizedBox(height: 4),
            for (final f in fields) _FieldRow(field: f),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => _add(context),
                icon: const Icon(Icons.add_rounded),
                label: Text(
                  fields.isEmpty
                      ? 'Add a phone, email, website, app…'
                      : 'Add detail',
                ),
                style: TextButton.styleFrom(foregroundColor: scheme.primary),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _add(BuildContext context) async {
    final kind = await showModalBottomSheet<FieldKind>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Add detail',
                  style: Theme.of(ctx).textTheme.titleLarge,
                ),
              ),
            ),
            for (final k in FieldKind.values)
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 24),
                leading: Icon(
                  fieldIcon(k),
                  color: Theme.of(ctx).colorScheme.primary,
                ),
                title: Text(k.label),
                onTap: () => Navigator.pop(ctx, k),
              ),
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
    if (kind == null || !context.mounted) return;
    // An app: pick it from the phone's apps.
    if (kind == FieldKind.app) {
      final a = await pickPhoneApp(context);
      if (a != null && context.mounted) {
        await StoreScope.read(context)
            .addField(taskId, FieldKind.app, a.pkg, label: a.label);
      }
      return;
    }
    final r = await editFieldDialog(context, kind: kind);
    if (r != null && context.mounted) {
      await StoreScope.read(context).addField(taskId, kind, r.$2, label: r.$1);
    }
  }
}

class _FieldRow extends StatelessWidget {
  const _FieldRow({required this.field});
  final TaskField field;

  Future<void> _open(BuildContext context, Uri? uri) async {
    final messenger = ScaffoldMessenger.of(context);
    if (uri == null) return;
    if (!await Links.open(uri)) {
      messenger.showSnackBar(
        const SnackBar(content: Text('No app on this phone can open that.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final store = StoreScope.read(context);
    final f = field;
    final title = f.label.isNotEmpty
        ? f.label
        : f.kind == FieldKind.custom
        ? 'Note'
        : f.kind.label;
    // The meeting link shows as its Join button, not the address.
    if (f.kind == FieldKind.website &&
        f.label == meetingLabel &&
        f.value.trim().isNotEmpty) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 0, 4),
        child: Row(
          children: [
            JoinMeetingButton(link: f.value.trim()),
            const Spacer(),
            _menu(context, store, scheme),
          ],
        ),
      );
    }
    // An app shows as a button that opens it.
    if (f.kind == FieldKind.app) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 0, 4),
        child: Row(
          children: [
            Flexible(
              child: AppShortcutButton(
                pkg: f.value,
                label: f.label.isEmpty ? 'app' : f.label,
              ),
            ),
            const Spacer(),
            _menu(context, store, scheme),
          ],
        ),
      );
    }
    return ListTile(
      contentPadding: const EdgeInsets.only(left: 12, right: 0),
      leading: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: scheme.primaryContainer,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(fieldIcon(f.kind), color: scheme.primary, size: 20),
      ),
      title: Text(
        f.display,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontWeight: FontWeight.w600,
          color: f.uri == null ? scheme.onSurface : scheme.primary,
        ),
      ),
      subtitle: Text(title),
      onTap: f.uri == null ? () => _copy(context) : () => _open(context, f.uri),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (f.kind == FieldKind.phone)
            IconButton(
              tooltip: 'Text',
              icon: Icon(Icons.sms_outlined, color: scheme.primary),
              onPressed: () => _open(
                context,
                Uri(scheme: 'smsto', path: f.uri?.path ?? f.value),
              ),
            ),
          _menu(context, store, scheme),
        ],
      ),
    );
  }

  Widget _menu(BuildContext context, TaskStore store, ColorScheme scheme) {
    final f = field;
    return PopupMenuButton<String>(
      tooltip: 'More',
      icon: Icon(Icons.more_vert_rounded, color: scheme.onSurfaceVariant),
      onSelected: (v) async {
        switch (v) {
          case 'copy':
            _copy(context);
          case 'edit' when f.kind == FieldKind.app:
            final a = await pickPhoneApp(context);
            if (a != null) {
              await store.updateField(f.copyWith(label: a.label, value: a.pkg));
            }
          case 'edit':
            final r = await editFieldDialog(
              context,
              kind: f.kind,
              label: f.label,
              value: f.value,
            );
            if (r != null) {
              await store.updateField(f.copyWith(label: r.$1, value: r.$2));
            }
          case 'delete':
            await store.deleteField(f.id);
        }
      },
      itemBuilder: (_) => const [
        PopupMenuItem(value: 'copy', child: Text('Copy')),
        PopupMenuItem(value: 'edit', child: Text('Edit')),
        PopupMenuItem(value: 'delete', child: Text('Remove')),
      ],
    );
  }

  void _copy(BuildContext context) {
    Clipboard.setData(ClipboardData(text: field.value));
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Copied')));
  }
}

/// Label + value. Returns (label, value) or null if canceled.
Future<(String, String)?> editFieldDialog(
  BuildContext context, {
  required FieldKind kind,
  String label = '',
  String value = '',
}) {
  final l = TextEditingController(text: label);
  final v = TextEditingController(text: value);
  String? error;
  return showDialog<(String, String)>(
    context: context,
    builder: (d) => StatefulBuilder(
      builder: (d, setState) {
        void save() {
          final e = validateField(kind, v.text);
          if (e != null) return setState(() => error = e);
          Navigator.pop(d, (l.text.trim(), v.text.trim()));
        }

        return AlertDialog(
          title: Text(kind.label),
          content: SingleChildScrollView(
            child: SizedBox(
              width: 400,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (kind == FieldKind.address)
                    AddressInput(
                      controller: v,
                      label: 'Address',
                      outlined: false,
                      onChanged: () {
                        if (error != null) setState(() => error = null);
                      },
                    )
                  else
                    TextField(
                      controller: v,
                      keyboardType: switch (kind) {
                        FieldKind.phone => TextInputType.phone,
                        FieldKind.email => TextInputType.emailAddress,
                        FieldKind.website => TextInputType.url,
                        FieldKind.address => TextInputType.streetAddress,
                        FieldKind.custom || FieldKind.app => TextInputType.text,
                      },
                      textCapitalization:
                          kind == FieldKind.custom || kind == FieldKind.address
                          ? TextCapitalization.sentences
                          : TextCapitalization.none,
                      decoration: InputDecoration(
                        labelText: switch (kind) {
                          FieldKind.phone => 'Number',
                          FieldKind.email => 'Email address',
                          FieldKind.website => 'Web address',
                          FieldKind.address => 'Address',
                          FieldKind.custom || FieldKind.app => 'Value',
                        },
                        errorText: error,
                      ),
                      onChanged: (_) {
                        if (error != null) setState(() => error = null);
                      },
                    ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: l,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: InputDecoration(
                      labelText: kind == FieldKind.custom
                          ? 'Name, e.g. Order #'
                          : 'Label (optional), e.g. Plumber',
                    ),
                    onSubmitted: (_) => save(),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(d),
              child: const Text('Cancel'),
            ),
            FilledButton(onPressed: save, child: const Text('Save')),
          ],
        );
      },
    ),
  ).whenComplete(() {
    // After the closing animation: the boxes are still drawn until then.
    Future<void>.delayed(const Duration(milliseconds: 400), () {
      l.dispose();
      v.dispose();
    });
  });
}
