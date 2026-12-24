import 'package:material_ui/material_ui.dart';

import '../../platform/backups.dart';
import '../store_scope.dart';

/// Build 273 (after builds 263-267 crashed and an uninstall lost
/// everything): asks once where daily backups go. A folder outside the app
/// (Documents, Downloads…) survives an uninstall. Pref `backup.asked`.
Future<void> askBackupFolderOnce(BuildContext context) async {
  final b = Backups.instance;
  final store = StoreScope.read(context);
  if (b == null || store.pref('backup.asked') == '1') return;
  final folder = b.autoFolder;
  if (folder != null && folder.isNotEmpty) return;
  await store.setPref('backup.asked', '1');
  if (!context.mounted) return;
  final pick = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      key: const ValueKey('backup-ask'),
      icon: const Text('🛟', style: TextStyle(fontSize: 34)),
      title: const Text('Keep your stuff safe'),
      content: const Text(
        'Pick a folder (like Documents) and Calm Tasks backs up there every '
        'day. Those backups stay even if the app is uninstalled.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(c, false),
          child: const Text('Not now'),
        ),
        FilledButton(
          key: const ValueKey('backup-ask-pick'),
          onPressed: () => Navigator.pop(c, true),
          child: const Text('Pick a folder'),
        ),
      ],
    ),
  );
  if (pick != true || !context.mounted) return;
  final ok = await b.chooseAutoFolder();
  if (!ok || !context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text('Backing up to ${b.autoFolder} every day 🛟')),
  );
}
