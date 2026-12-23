import 'package:material_ui/material_ui.dart';

import '../../platform/notifications.dart';

/// After a reminder is set: asks Android for permission if it still can,
/// and if notifications are off, says so with a way to turn them on.
Future<void> ensureReminderPermission(BuildContext context) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  var state = await Notifications.state();
  if (state == NotifyState.ask) state = await Notifications.request();
  if (state == NotifyState.off) {
    messenger?.showSnackBar(
      SnackBar(
        persist: false,
        duration: const Duration(seconds: 10),
        content: const Text('Notifications are off, so reminders can’t show.'),
        action: const SnackBarAction(
          label: 'Turn on',
          onPressed: Notifications.openSettings,
        ),
      ),
    );
  }
}
