import 'package:material_ui/material_ui.dart';

import '../../data/vibe_sync.dart';

import '../places/saved_places.dart';

import '../../core/update_info.dart';
import '../../platform/app_updater.dart';
import '../../platform/notifications.dart';
import '../store_scope.dart';
import '../widgets/when_picker.dart';
import '../update_scope.dart';
import 'appearance_screen.dart';
import 'backup_card.dart';
import '../weather/weather_widgets.dart';
import '../../data/test_run.dart';
import 'test_run_screen.dart';
import 'test_run_link.dart';
import 'test_run_home.dart' show clockTime;

/// Version, updates, appearance, reminders.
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
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 120),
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
          const SizedBox(height: 14),
          Card(
            clipBehavior: Clip.antiAlias,
            child: ListTile(
              leading: Icon(Icons.palette_outlined, color: scheme.primary),
              title: const Text('Appearance'),
              subtitle: Text(
                '${StoreScope.of(context).settings.preset.name} · '
                'themes, dark mode, widget colors',
              ),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => Navigator.of(context).push(AppearanceScreen.route()),
            ),
          ),
          const SizedBox(height: 14),
          const _TestRunCard(),
          const SizedBox(height: 14),
          const VibeCard(),
          const SizedBox(height: 14),
          const _RemindersCard(),
          const SizedBox(height: 14),
          const TimeShortcutsCard(),
          const SizedBox(height: 14),
          const SavedPlacesCard(),
          const SizedBox(height: 14),
          const WeatherCard(),
          const SizedBox(height: 14),
          const BackupCard(),
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 14, 8, 0),
            child: Text(
              'Updates download inside the app and open Android’s installer. '
              'Your tasks and lists are kept. The first time, Android asks '
              'you to allow Calm Tasks to install apps.',
              style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ),
          TestRunLink(page: 'Settings'),
        ],
      ),
    );
  }
}

/// Whether reminders can show, with a way to fix it.
class _RemindersCard extends StatefulWidget {
  const _RemindersCard();

  @override
  State<_RemindersCard> createState() => _RemindersCardState();
}

class _RemindersCardState extends State<_RemindersCard>
    with WidgetsBindingObserver {
  NotifyState? _state;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _read();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // Back from the phone's settings: show the new state.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _read();
  }

  Future<void> _read() async {
    final s = await Notifications.state();
    if (mounted) setState(() => _state = s);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final (subtitle, action) = switch (_state) {
      null => ('', null),
      NotifyState.on => ('On. Set one from a task’s date.', null),
      NotifyState.ask => (
        'Allow notifications so reminders can show.',
        FilledButton(
          onPressed: () async {
            await Notifications.request();
            await _read();
          },
          child: const Text('Allow'),
        ),
      ),
      NotifyState.off => (
        'Notifications are off for Calm Tasks.',
        FilledButton(
          onPressed: Notifications.openSettings,
          child: const Text('Turn on'),
        ),
      ),
    };
    return Card(
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        leading: Icon(
          _state == NotifyState.on
              ? Icons.notifications_active_outlined
              : Icons.notifications_off_outlined,
          color: scheme.primary,
        ),
        title: const Text('Reminders'),
        subtitle: subtitle.isEmpty ? null : Text(subtitle),
        trailing: action,
      ),
    );
  }
}

/// Settings › Test run: ideas (#testrun) and each build's test cases.
class _TestRunCard extends StatelessWidget {
  const _TestRunCard();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final t = TestRun.of(StoreScope.of(context));
    return ListenableBuilder(
      listenable: t,
      builder: (context, _) => Card(
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          leading: Icon(Icons.fact_check_outlined, color: scheme.primary),
          title: const Text('Test Run'),
          subtitle: Text(
            [
              t.unsent == 0
                  ? 'Ideas tagged #testrun'
                  : '${t.unsent} new idea${t.unsent == 1 ? '' : 's'} to send',
              '${t.checked} of ${t.active.length} tested'
                  '${t.problems == 0 ? '' : ' · ${t.problems} problem${t.problems == 1 ? '' : 's'}'}',
            ].join(' · '),
          ),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: () => Navigator.of(context).push(TestRunScreen.route()),
        ),
      ),
    );
  }
}

/// Vibe code: your GitHub account's public repos become projects that
/// show Claude's questions, builds to test and builds on their way.
class VibeCard extends StatefulWidget {
  const VibeCard({super.key});

  @override
  State<VibeCard> createState() => _VibeCardState();
}

class _VibeCardState extends State<VibeCard> {
  var _syncing = false;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final v = VibeSync.of(store);
    final scheme = Theme.of(context).colorScheme;
    final at = v.lastSync;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          SwitchListTile(
            key: const ValueKey('vibe-on'),
            secondary: Icon(Icons.code_rounded, color: scheme.primary),
            title: const Text('Vibe code projects'),
            subtitle: Text(
              'From GitHub: ${v.user} · ${v.links.length} '
              '${v.links.length == 1 ? 'project' : 'projects'}',
            ),
            value: v.on,
            onChanged: (on) => v.setOn(on),
          ),
          if (v.on) ...[
            ListTile(
              key: const ValueKey('vibe-user'),
              leading: const SizedBox(width: 24),
              title: const Text('GitHub account'),
              subtitle: Text(v.user),
              trailing: const Icon(Icons.edit_outlined),
              onTap: () async {
                final c = TextEditingController(text: v.user);
                final u = await showDialog<String>(
                  context: context,
                  builder: (d) => AlertDialog(
                    title: const Text('GitHub account'),
                    content: TextField(
                      controller: c,
                      autocorrect: false,
                      decoration: const InputDecoration(
                        helperText: 'Its public repos become projects',
                      ),
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(d),
                        child: const Text('Cancel'),
                      ),
                      FilledButton(
                        onPressed: () => Navigator.pop(d, c.text),
                        child: const Text('Save'),
                      ),
                    ],
                  ),
                );
                if (u != null && u.trim().isNotEmpty) await v.setUser(u);
              },
            ),
            ListTile(
              key: const ValueKey('vibe-sync'),
              leading: const SizedBox(width: 24),
              title: const Text('Check GitHub now'),
              subtitle: Text(
                _syncing
                    ? 'Checking…'
                    : at == null
                    ? 'Not checked yet'
                    : 'Last checked ${clockTime(at)}',
              ),
              trailing: const Icon(Icons.sync_rounded),
              onTap: _syncing
                  ? null
                  : () async {
                      setState(() => _syncing = true);
                      await v.sync(force: true);
                      if (mounted) setState(() => _syncing = false);
                    },
            ),
          ],
        ],
      ),
    );
  }
}
