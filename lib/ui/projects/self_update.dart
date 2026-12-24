import 'package:material_ui/material_ui.dart';

import '../../platform/app_updater.dart';
import '../update_scope.dart';

/// Calm Tasks' own Download button (build 241): downloads the new build
/// right here and opens Android's installer, like App Shortcuts, instead
/// of sending you to Settings. Fills with progress while it downloads.
class SelfUpdateButton extends StatelessWidget {
  const SelfUpdateButton({super.key, required this.number, this.onElsewhere});

  /// The build the box is about (shown as "Download build N").
  final int number;

  /// No updater here (not the Android app): what Download does instead.
  final VoidCallback? onElsewhere;

  static const teal = Color(0xFF6BA89E);

  Future<void> _go(AppUpdater u) async {
    if (!u.hasUpdate) await u.check(force: true);
    if (u.hasUpdate) await u.downloadAndInstall();
  }

  @override
  Widget build(BuildContext context) {
    final u = UpdateScope.maybeOf(context);
    if (u == null || !u.supported) {
      return _button(
        label: 'Download',
        onTap: onElsewhere,
        icon: Icons.download_rounded,
      );
    }
    final (label, icon, busy) = switch (u.status) {
      UpdateStatus.checking => ('Checking…', Icons.sync_rounded, true),
      UpdateStatus.downloading => (
        u.progress == null
            ? 'Downloading…'
            : 'Downloading ${(u.progress! * 100).round()}%',
        Icons.downloading_rounded,
        true,
      ),
      UpdateStatus.installing => ('Installing…', Icons.install_mobile, true),
      UpdateStatus.failed => ('Try again', Icons.refresh_rounded, false),
      _ => ('Download', Icons.download_rounded, false),
    };
    return _button(
      label: label,
      icon: icon,
      progress: u.status == UpdateStatus.downloading ? (u.progress ?? 0) : null,
      onTap: busy ? null : () => _go(u),
      error: u.status == UpdateStatus.failed ? u.error : null,
    );
  }

  Widget _button({
    required String label,
    required IconData icon,
    VoidCallback? onTap,
    double? progress,
    String? error,
  }) {
    final btn = ClipRRect(
      key: const ValueKey('self-update'),
      borderRadius: BorderRadius.circular(99),
      child: Material(
        color: teal,
        child: InkWell(
          onTap: onTap,
          child: Stack(
            children: [
              if (progress != null)
                Positioned.fill(
                  child: FractionallySizedBox(
                    alignment: Alignment.centerLeft,
                    widthFactor: progress.clamp(0, 1),
                    child: const ColoredBox(color: Color(0xFF4E8C82)),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 10,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(icon, size: 18, color: Colors.white),
                    const SizedBox(width: 8),
                    Text(
                      label,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (error == null) return btn;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        btn,
        Padding(
          padding: const EdgeInsets.only(top: 4, left: 6),
          child: Text(
            error,
            style: const TextStyle(fontSize: 12, color: Color(0xFFB2503F)),
          ),
        ),
      ],
    );
  }
}
