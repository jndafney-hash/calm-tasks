import 'package:material_ui/material_ui.dart';

import '../../platform/app_updater.dart';
import '../update_scope.dart';

/// A quiet card on the Today screen when a newer build is out:
/// Update → download with progress → Android's installer.
class UpdateCard extends StatelessWidget {
  const UpdateCard({super.key, this.inset = true});

  /// Its own side margins (Today); off where the page has them.
  final bool inset;

  @override
  Widget build(BuildContext context) {
    final u = UpdateScope.of(context);
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final show =
        u.hasUpdate &&
        const {
          UpdateStatus.available,
          UpdateStatus.downloading,
          UpdateStatus.installing,
          UpdateStatus.failed,
        }.contains(u.status);

    return AnimatedSize(
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOut,
      child: !show
          ? const SizedBox(width: double.infinity)
          : Padding(
              padding: inset
                  ? const EdgeInsets.fromLTRB(16, 12, 16, 0)
                  : EdgeInsets.zero,
              child: Card(
                color: scheme.primaryContainer,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.system_update_rounded,
                            color: scheme.onPrimaryContainer,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Update available',
                                  style: text.titleMedium?.copyWith(
                                    color: scheme.onPrimaryContainer,
                                  ),
                                ),
                                Text(
                                  switch (u.status) {
                                    UpdateStatus.downloading =>
                                      'Downloading… ${((u.progress ?? 0) * 100).round()}%',
                                    UpdateStatus.installing =>
                                      'Opening the installer…',
                                    UpdateStatus.failed =>
                                      u.error ?? 'Something went wrong.',
                                    _ =>
                                      'Build ${u.latest!.build} · your tasks are kept',
                                  },
                                  style: text.bodySmall?.copyWith(
                                    color: scheme.onPrimaryContainer,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (u.status == UpdateStatus.available ||
                              u.status == UpdateStatus.failed)
                            FilledButton(
                              onPressed: u.downloadAndInstall,
                              child: Text(
                                u.status == UpdateStatus.failed
                                    ? 'Retry'
                                    : 'Update',
                              ),
                            ),
                        ],
                      ),
                      if (u.status == UpdateStatus.downloading) ...[
                        const SizedBox(height: 10),
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(3),
                            child: LinearProgressIndicator(
                              value: u.progress,
                              minHeight: 6,
                              backgroundColor: scheme.surfaceContainerLowest
                                  .withValues(alpha: 0.6),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
    );
  }
}
