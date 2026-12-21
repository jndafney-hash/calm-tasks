import 'package:material_ui/material_ui.dart';

import '../../core/update_info.dart';
import '../../platform/app_updater.dart';
import '../update_scope.dart';

/// Version and updates (more settings later).
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  static Route<void> route() =>
      MaterialPageRoute(builder: (_) => const SettingsScreen());

  @override
  Widget build(BuildContext context) {
    final u = UpdateScope.of(context);
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;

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

    return Scaffold(
      appBar: AppBar(title: Text('Settings', style: text.titleLarge)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                ListTile(
                  leading: Icon(
                    Icons.info_outline_rounded,
                    color: scheme.primary,
                  ),
                  title: const Text('Calm Tasks'),
                  subtitle: Text(
                    appBuild == 0 ? 'Development build' : 'Build $appBuild',
                  ),
                ),
                const Divider(indent: 16, endIndent: 16),
                ListTile(
                  leading: Icon(
                    Icons.system_update_rounded,
                    color: scheme.primary,
                  ),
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
                      child: LinearProgressIndicator(
                        value: u.progress,
                        minHeight: 6,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 14, 8, 0),
            child: Text(
              'Updates download inside the app and open Android’s installer. '
              'Your tasks and lists are kept. The first time, Android asks '
              'you to allow Calm Tasks to install apps.',
              style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ),
        ],
      ),
    );
  }
}
