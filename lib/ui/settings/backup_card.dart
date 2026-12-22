import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../../core/dates.dart';
import '../../data/backup.dart';
import '../../platform/backups.dart';
import '../store_scope.dart';

/// Settings → Backup: back up now, restore, automatic weekly backup.
class BackupCard extends StatelessWidget {
  const BackupCard({super.key});

  @override
  Widget build(BuildContext context) {
    final b = Backups.instance;
    if (b == null) return const SizedBox.shrink();
    return ListenableBuilder(
      listenable: Listenable.merge([b, StoreScope.of(context)]),
      builder: (context, _) => _card(context, b),
    );
  }

  Widget _card(BuildContext context, Backups b) {
    final scheme = Theme.of(context).colorScheme;
    final now = StoreScope.of(context).now;
    String ago(DateTime? t) => t == null
        ? 'never'
        : '${relativeDay(t, now)}, ${formatMinutes(t.hour * 60 + t.minute, use24h: MediaQuery.of(context).alwaysUse24HourFormat)}';
    final folder = b.autoFolder;
    final auto = folder != null && folder.isNotEmpty;
    final busy = b.busy;

    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          ListTile(
            leading: Icon(Icons.backup_outlined, color: scheme.primary),
            title: const Text('Back up now'),
            subtitle: Text(
              busy ??
                  'Tasks, notes (drawings, voice, PDFs), habits and '
                      'settings in one file. Last: ${ago(b.lastManual)}',
            ),
            trailing: busy == null
                ? null
                : const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(strokeWidth: 2.5),
                  ),
            onTap: busy != null ? null : () => _save(context, b),
          ),
          const Divider(indent: 16, endIndent: 16),
          SwitchListTile(
            secondary: Icon(Icons.event_repeat_rounded, color: scheme.primary),
            title: const Text('Back up every week'),
            subtitle: Text(
              auto
                  ? b.autoError != null
                        ? 'Last try failed: ${b.autoError}'
                        : 'Into “$folder” when you open the app. Keeps the '
                              'last 4. Last: ${ago(b.lastAuto)}'
                  : 'Pick a folder (Drive works too). Safe if you lose '
                        'your phone.',
              style: b.autoError != null && auto
                  ? TextStyle(color: scheme.error)
                  : null,
            ),
            value: auto,
            onChanged: busy != null
                ? null
                : (on) async {
                    if (on) {
                      await b.chooseAutoFolder();
                    } else {
                      await b.stopAuto();
                    }
                  },
          ),
          if (auto)
            Align(
              alignment: Alignment.centerLeft,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(60, 0, 16, 8),
                child: TextButton(
                  onPressed: busy != null ? null : b.chooseAutoFolder,
                  child: const Text('Change folder'),
                ),
              ),
            ),
          const Divider(indent: 16, endIndent: 16),
          SwitchListTile(
            secondary: Icon(Icons.lock_outline_rounded, color: scheme.primary),
            title: const Text('Protect with a password'),
            subtitle: Text(
              b.hasPassword
                  ? 'Backups are encrypted. You’ll need the password to '
                        'restore; it can’t be recovered if forgotten.'
                  : 'Encrypt backups so only you can open them.',
            ),
            value: b.hasPassword,
            onChanged: busy != null
                ? null
                : (on) async {
                    if (on) {
                      final p = await askNewBackupPassword(context);
                      if (p != null) await b.setPassword(p);
                    } else {
                      await b.setPassword(null);
                    }
                  },
          ),
          if (b.hasPassword)
            Align(
              alignment: Alignment.centerLeft,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(60, 0, 16, 8),
                child: TextButton(
                  onPressed: busy != null
                      ? null
                      : () async {
                          final p = await askNewBackupPassword(context);
                          if (p != null) await b.setPassword(p);
                        },
                  child: const Text('Change password'),
                ),
              ),
            ),
          const Divider(indent: 16, endIndent: 16),
          ListTile(
            leading: Icon(
              Icons.settings_backup_restore_rounded,
              color: scheme.primary,
            ),
            title: const Text('Restore from a backup'),
            subtitle: const Text(
              'Replaces everything on this phone with the backup.',
            ),
            onTap: busy != null ? null : () => _restore(context, b),
          ),
        ],
      ),
    );
  }

  Future<void> _save(BuildContext context, Backups b) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final ok = await b.saveAs();
      if (ok) {
        messenger.showSnackBar(const SnackBar(content: Text('Backup saved')));
      }
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('Couldn’t back up: $e')));
    }
  }

  Future<void> _restore(BuildContext context, Backups b) async {
    final messenger = ScaffoldMessenger.of(context);
    final (File, BackupManifest?)? picked;
    try {
      picked = await b.pickBackup();
    } on BackupException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
      return;
    }
    if (picked == null || !context.mounted) return;
    final file = picked.$1;
    var manifest = picked.$2;
    // Password-protected: ask until it opens or they give up.
    String? error;
    while (manifest == null) {
      final p = await _askPassword(context, error);
      if (p == null || !context.mounted) {
        unawaited(
          file.parent.delete(recursive: true).catchError((_) => file.parent),
        );
        return;
      }
      try {
        manifest = await b.unlock(file, p);
      } on BackupException catch (e) {
        error = e.message;
      }
      if (!context.mounted) return;
    }
    final m = manifest;
    final c = m.counts;
    String n(String key, String one) {
      final v = c[key] ?? 0;
      return '$v $one${v == 1 ? '' : 's'}';
    }

    final now = StoreScope.read(context).now;
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        icon: const Icon(Icons.settings_backup_restore_rounded),
        title: const Text('Restore this backup?'),
        content: Text(
          'From ${relativeDay(m.created, now)}'
          ': '
          '${n('tasks', 'task')}, ${n('notes', 'note')}, '
          '${n('lists', 'list')}, ${n('habits', 'habit')}.\n\n'
          'Everything on this phone now is replaced. Calm Tasks restarts '
          'when it’s done.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Restore'),
          ),
        ],
      ),
    );
    if (yes != true) return;
    try {
      await b.restore(file);
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('Couldn’t restore: $e')));
    }
  }
}

Future<String?> _askPassword(BuildContext context, String? error) {
  final c = TextEditingController();
  return showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      icon: const Icon(Icons.lock_outline_rounded),
      title: const Text('This backup has a password'),
      content: TextField(
        controller: c,
        autofocus: true,
        obscureText: true,
        decoration: InputDecoration(labelText: 'Password', errorText: error),
        onSubmitted: (v) => Navigator.pop(context, v),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, c.text),
          child: const Text('Open'),
        ),
      ],
    ),
  );
}

/// Asks for a new backup password twice. Null if canceled.
Future<String?> askNewBackupPassword(BuildContext context) =>
    showDialog<String>(context: context, builder: (_) => const _NewPassword());

class _NewPassword extends StatefulWidget {
  const _NewPassword();

  @override
  State<_NewPassword> createState() => _NewPasswordState();
}

class _NewPasswordState extends State<_NewPassword> {
  final _a = TextEditingController();
  final _b = TextEditingController();
  String? _error;

  void _ok() {
    if (_a.text.length < 6) {
      setState(() => _error = 'At least 6 characters');
    } else if (_a.text != _b.text) {
      setState(() => _error = 'The two don’t match');
    } else {
      Navigator.pop(context, _a.text);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    icon: const Icon(Icons.lock_outline_rounded),
    title: const Text('Backup password'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Text(
          'Write it down somewhere safe: without it, a backup can’t be '
          'opened, not even by us.',
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _a,
          autofocus: true,
          obscureText: true,
          decoration: const InputDecoration(labelText: 'Password'),
        ),
        TextField(
          controller: _b,
          obscureText: true,
          decoration: InputDecoration(labelText: 'Again', errorText: _error),
          onSubmitted: (_) => _ok(),
        ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(onPressed: _ok, child: const Text('Save')),
    ],
  );
}
