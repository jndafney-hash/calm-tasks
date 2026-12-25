import 'package:material_ui/material_ui.dart';

import '../../platform/ai_key.dart' show SealedKey;

import '../../data/task_store.dart';
import '../../data/vibe_sync.dart';

import '../places/saved_places.dart';

import '../../platform/notifications.dart';
import '../projects/render_review.dart';
import '../store_scope.dart';
import '../widgets/when_picker.dart';
import '../widgets/update_controls.dart';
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
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(title: Text('Settings', style: text.titleLarge)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 120),
        children: [
          const UpdateControls(),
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
          const _BugsAndVoiceCard(),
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
              key: const ValueKey('vibe-renders'),
              leading: const SizedBox(width: 24),
              title: const Text('Renders'),
              subtitle: const Text(
                'Mockups Claude made for you, and your picks',
              ),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => openRenders(context),
            ),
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
            // Build 372: optional, so build tracking never hits GitHub's
            // 60-an-hour limit. Sealed on the phone; only to api.github.com.
            ListTile(
              key: const ValueKey('vibe-github-key'),
              leading: const SizedBox(width: 24),
              title: const Text('GitHub key (optional)'),
              subtitle: Text(
                SealedKey.github.has(store)
                    ? 'Saved · builds update every minute'
                    : 'Without one GitHub allows 60 checks an hour, so builds '
                          'can go stale. A read-only key makes it 5,000.',
              ),
              trailing: Icon(
                SealedKey.github.has(store)
                    ? Icons.check_circle_outline_rounded
                    : Icons.key_rounded,
              ),
              onTap: () => _githubKey(context, store),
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

/// Build 306: the floating bug and voice typing.
class _BugsAndVoiceCard extends StatelessWidget {
  const _BugsAndVoiceCard();

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final scheme = Theme.of(context).colorScheme;
    bool on(String k) => store.pref(k) != 'off';
    Future<void> set(String k, bool v) => store.setPref(k, v ? 'on' : 'off');
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          SwitchListTile(
            key: const ValueKey('set-bug-button'),
            secondary: Icon(Icons.bug_report_outlined, color: scheme.primary),
            title: const Text('The + bubble'),
            subtitle: const Text(
              'Floats over every page: tap it to add anything. Hold it for '
              'Today, Report a bug and your 2 shortcuts. Drag it anywhere. '
              'Sharing a screenshot to Calm Tasks works too.',
            ),
            value: on('bug.button'),
            onChanged: (v) => set('bug.button', v),
          ),
          const Divider(height: 1),
          SwitchListTile(
            key: const ValueKey('set-voice'),
            secondary: Icon(Icons.mic_none_rounded, color: scheme.primary),
            title: const Text('Voice typing'),
            subtitle: const Text(
              'A mic in text boxes: tap it, talk, and your words type '
              'themselves.',
            ),
            value: on('voice.on'),
            onChanged: (v) => set('voice.on', v),
          ),
          if (on('voice.on'))
            SwitchListTile(
              key: const ValueKey('set-voice-local'),
              secondary: const SizedBox(width: 24),
              title: const Text('On this phone only'),
              subtitle: const Text(
                'Speech stays on the phone when it has the language; '
                'otherwise Android’s normal speech service is used.',
              ),
              value: on('voice.local'),
              onChanged: (v) => set('voice.local', v),
            ),
        ],
      ),
    );
  }
}

/// Build 372: ask for (or remove) the optional GitHub key.
Future<void> _githubKey(BuildContext context, TaskStore store) async {
  final has = SealedKey.github.has(store);
  final c = TextEditingController();
  final messenger = ScaffoldMessenger.maybeOf(context);
  final r = await showDialog<String>(
    context: context,
    builder: (d) => AlertDialog(
      title: const Text('GitHub key'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'On github.com: Settings › Developer settings › Fine-grained '
            'tokens › Generate. Pick "Public repositories (read-only)", no '
            'other permissions. It stays encrypted on this phone and only '
            'goes to api.github.com.',
          ),
          const SizedBox(height: 10),
          TextField(
            key: const ValueKey('vibe-github-key-field'),
            controller: c,
            autocorrect: false,
            enableSuggestions: false,
            obscureText: true,
            decoration: const InputDecoration(hintText: 'github_pat_…'),
          ),
        ],
      ),
      actions: [
        if (has)
          TextButton(
            key: const ValueKey('vibe-github-key-remove'),
            onPressed: () => Navigator.pop(d, '-'),
            child: const Text('Remove'),
          ),
        TextButton(
          onPressed: () => Navigator.pop(d),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const ValueKey('vibe-github-key-save'),
          onPressed: () => Navigator.pop(d, c.text),
          child: const Text('Save'),
        ),
      ],
    ),
  );
  c.dispose();
  if (r == null) return;
  if (r == '-') {
    await store.setPref(SealedKey.github.pref, '');
    VibeSync.githubKey = null;
    messenger?.showSnackBar(
      const SnackBar(content: Text('GitHub key removed')),
    );
    return;
  }
  final ok = await SealedKey.github.save(store, r);
  if (ok) VibeSync.githubKey = r.trim();
  messenger?.showSnackBar(
    SnackBar(
      content: Text(
        ok
            ? 'GitHub key saved: builds update every minute'
            : 'That key didn’t save',
      ),
    ),
  );
}
