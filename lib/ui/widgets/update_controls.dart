import 'package:material_ui/material_ui.dart';

import '../../core/update_info.dart';
import '../../platform/app_updater.dart';
import '../update_scope.dart';

/// "Calm Tasks · Build N" and Check for updates / Update, with the
/// download bar. In Settings and on Test Run's Home (build 213).
class UpdateControls extends StatelessWidget {
  const UpdateControls({super.key});

  @override
  Widget build(BuildContext context) {
    final u = UpdateScope.of(context);
    final scheme = Theme.of(context).colorScheme;
    final (String status, Widget? action) = switch (u.status) {
      _ when !u.supported => ('Updates work in the Android app.', null),
      UpdateStatus.checking => ('Checking…', null),
      UpdateStatus.downloading => (
        'Downloading… ${((u.progress ?? 0) * 100).round()}%',
        null,
      ),
      UpdateStatus.installing => ('Opening the installer…', null),
      UpdateStatus.failed => (
        u.error ?? 'Something went wrong.',
        TextButton(
          onPressed: () =>
              u.hasUpdate ? u.downloadAndInstall() : u.check(force: true),
          child: const Text('Retry'),
        ),
      ),
      _ when u.hasUpdate => (
        'Build ${u.latest!.build} is ready',
        FilledButton(
          onPressed: u.downloadAndInstall,
          child: const Text('Update'),
        ),
      ),
      UpdateStatus.upToDate => ('You have the newest version.', null),
      _ => ('', null),
    };

    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          ListTile(
            leading: Icon(Icons.info_outline_rounded, color: scheme.primary),
            title: const Text('Calm Tasks'),
            subtitle: Text(
              appBuild == 0 ? 'Development build' : 'Build $appBuild',
            ),
          ),
          const Divider(indent: 16, endIndent: 16),
          ListTile(
            leading: Icon(Icons.system_update_rounded, color: scheme.primary),
            title: const Text('Check for updates'),
            subtitle: status.isEmpty ? null : Text(status),
            trailing: action,
            onTap:
                u.supported &&
                    u.status != UpdateStatus.checking &&
                    u.status != UpdateStatus.downloading
                ? () => u.check(force: true)
                : null,
          ),
          if (u.status == UpdateStatus.downloading)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(3),
                child: LinearProgressIndicator(value: u.progress, minHeight: 6),
              ),
            ),
        ],
      ),
    );
  }
}
