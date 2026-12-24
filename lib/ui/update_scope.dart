import 'package:material_ui/material_ui.dart';

import '../platform/app_updater.dart';

/// Makes the [AppUpdater] available below it.
class UpdateScope extends InheritedNotifier<AppUpdater> {
  const UpdateScope({
    super.key,
    required AppUpdater updater,
    required super.child,
  }) : super(notifier: updater);

  static AppUpdater of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<UpdateScope>()!.notifier!;

  /// Null where there's no updater (tests, other screens).
  static AppUpdater? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<UpdateScope>()?.notifier;
}
