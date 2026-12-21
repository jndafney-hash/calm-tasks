import 'package:material_ui/material_ui.dart';

import '../data/task_store.dart';

/// Makes the [TaskStore] available below it and rebuilds dependents when it
/// changes.
class StoreScope extends InheritedNotifier<TaskStore> {
  const StoreScope({super.key, required TaskStore store, required super.child})
      : super(notifier: store);

  static TaskStore of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<StoreScope>()!.notifier!;

  /// Without listening (for callbacks).
  static TaskStore read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<StoreScope>()!.notifier!;
}
