import 'package:material_ui/material_ui.dart';

import '../../core/vibe.dart';
import '../../data/project_extras.dart';
import '../../data/vibe_sync.dart';
import '../../platform/links.dart';
import '../settings/settings_screen.dart';
import '../store_scope.dart';
import '../widgets/copy_text.dart';
import 'project_extras_ui.dart';

const vibeColor = Color(0xFF7E57C2);

/// A vibe code project's news from GitHub: the build on its way (with a
/// bar), Claude's question, a build to test or one that failed, and the
/// buttons for each. [dense]: the Today card's one-line version.
class VibePanel extends StatelessWidget {
  const VibePanel({super.key, required this.listId, this.dense = false});
  final int listId;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final sync = VibeSync.of(store);
    final repo = sync.repoOf(listId);
    if (repo == null) return const SizedBox.shrink();
    final st = sync.stateOf(listId);
    final session = sync.sessionOf(listId);
    final scheme = Theme.of(context).colorScheme;

    Future<void> openSession() async {
      final ok = await Links.open(
        Uri.parse(session.isEmpty ? 'https://claude.ai/code' : session),
      );
      if (!ok && context.mounted) {
        await copyText(context, session, what: 'the chat link');
      }
    }

    final continueBtn = TextButton.icon(
      key: ValueKey('vibe-continue-$listId'),
      onPressed: openSession,
      icon: const Icon(Icons.forum_outlined, size: 18),
      label: const Text('Continue in Claude'),
    );

    final actions = <Widget>[
      if (st?.kind == VibeKind.question) continueBtn,
      if (st?.kind == VibeKind.failed)
        TextButton.icon(
          key: ValueKey('vibe-tell-$listId'),
          onPressed: () async {
            await copyText(
              context,
              'Build run ${st!.build} of $repo failed: '
              'https://github.com/$repo/actions',
              what: 'the failure',
            );
            await openSession();
          },
          icon: const Icon(Icons.bug_report_outlined, size: 18),
          label: const Text('Tell Claude'),
        ),
      if (st?.kind == VibeKind.ready) ...[
        FilledButton.tonalIcon(
          key: ValueKey('vibe-get-$listId'),
          onPressed: () => repo == ownRepo
              ? Navigator.of(context).push(SettingsScreen.route())
              : Links.open(
                  Uri.parse('https://github.com/$repo/releases/latest'),
                ),
          icon: const Icon(Icons.download_rounded, size: 18),
          label: Text(repo == ownRepo ? 'Update' : 'Download'),
        ),
        TextButton(
          key: ValueKey('vibe-tested-$listId'),
          onPressed: () => sync.markTested(listId, st!.build),
          child: const Text('Tested it'),
        ),
      ],
    ];

    final bar = st?.kind == VibeKind.building
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Build ${st!.build} on its way'
                '${st.left.inMinutes > 0 ? ' · about ${st.left.inMinutes} min' : ''}',
                style: const TextStyle(fontSize: 12.5),
              ),
              const SizedBox(height: 4),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  key: ValueKey('vibe-bar-$listId'),
                  value: st.fraction,
                  minHeight: 6,
                  color: vibeColor,
                  backgroundColor: vibeColor.withValues(alpha: 0.15),
                ),
              ),
            ],
          )
        : st?.kind == VibeKind.working
        ? Text(
            st!.text,
            style: TextStyle(fontSize: 12.5, color: scheme.onSurfaceVariant),
          )
        : null;

    if (dense) {
      if (bar == null && actions.isEmpty) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ?bar,
            if (actions.isNotEmpty) Wrap(spacing: 4, children: actions),
          ],
        ),
      );
    }

    return Container(
      key: ValueKey('vibe-panel-$listId'),
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(12, 10, 8, 6),
      decoration: BoxDecoration(
        color: vibeColor.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.code_rounded, size: 18, color: vibeColor),
              const SizedBox(width: 6),
              Expanded(
                child: InkWell(
                  onTap: () =>
                      Links.open(Uri.parse('https://github.com/$repo')),
                  child: Text(
                    repo,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
              ),
              IconButton(
                tooltip: 'GitHub and Claude',
                icon: const Icon(Icons.tune_rounded, size: 20),
                onPressed: () => showVibeLink(context, listId),
              ),
            ],
          ),
          if (bar != null) ...[bar, const SizedBox(height: 6)],
          Wrap(
            spacing: 4,
            children: [
              ...actions,
              if (st?.kind != VibeKind.question) continueBtn,
            ],
          ),
          StatusHistory(listId: listId),
        ],
      ),
    );
  }
}

/// The last 30 days as little colored bars, with a count of stuck days.
class StatusHistory extends StatelessWidget {
  const StatusHistory({super.key, required this.listId});
  final int listId;

  @override
  Widget build(BuildContext context) {
    final days = ProjectExtras(StoreScope.of(context), listId).statusDays(30);
    final stuck = days.where((d) => d != ProjectStatus.green).length;
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(0, 6, 4, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            key: ValueKey('status-history-$listId'),
            children: [
              for (final d in days)
                Expanded(
                  child: Container(
                    height: 8,
                    margin: const EdgeInsets.symmetric(horizontal: 0.6),
                    decoration: BoxDecoration(
                      color: statusColor(d).withValues(alpha: 0.75),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            stuck == 0
                ? 'Moving every day of the last 30'
                : 'Stuck $stuck of the last 30 days',
            style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}

/// Follow a GitHub repo (owner/name) and keep the Claude chat link.
Future<void> showVibeLink(BuildContext context, int listId) async {
  final store = StoreScope.read(context);
  final sync = VibeSync.of(store);
  final repo = TextEditingController(text: sync.repoOf(listId) ?? '');
  final chat = TextEditingController(
    text: store.pref('vibe.session.$listId') ?? '',
  );
  final had = sync.repoOf(listId) != null;
  final r = await showDialog<String>(
    context: context,
    builder: (d) => AlertDialog(
      title: const Text('GitHub and Claude'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            key: const ValueKey('vibe-repo'),
            controller: repo,
            decoration: const InputDecoration(
              labelText: 'GitHub repo',
              hintText: 'owner/name',
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            key: const ValueKey('vibe-session'),
            controller: chat,
            keyboardType: TextInputType.url,
            decoration: const InputDecoration(
              labelText: 'Claude chat link (optional)',
              hintText: 'https://claude.ai/code/…',
              helperText: 'Else the newest one Claude leaves in the repo',
            ),
          ),
        ],
      ),
      actions: [
        if (had)
          TextButton(
            key: const ValueKey('vibe-unlink'),
            onPressed: () => Navigator.pop(d, 'unlink'),
            child: const Text('Stop following'),
          ),
        TextButton(
          onPressed: () => Navigator.pop(d),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const ValueKey('vibe-save'),
          onPressed: () => Navigator.pop(d, 'save'),
          child: const Text('Save'),
        ),
      ],
    ),
  );
  if (r == 'unlink') {
    await sync.link(listId, null);
  } else if (r == 'save') {
    final name = repo.text
        .trim()
        .replaceFirst(RegExp(r'^https?://github\.com/'), '')
        .replaceAll(RegExp(r'/+$'), '');
    final url = chat.text.trim();
    await sync.setSession(listId, url.startsWith('https://') ? url : '');
    if (name.contains('/')) {
      await sync.link(listId, name);
      await sync.sync(force: true);
    }
  }
}
