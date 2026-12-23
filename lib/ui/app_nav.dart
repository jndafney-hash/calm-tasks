import 'package:material_ui/material_ui.dart';

/// The app's navigator and messenger, for things drawn over every page
/// (the Test Run mini checklist) that sit outside them.
final appNavigator = GlobalKey<NavigatorState>();
final appMessenger = GlobalKey<ScaffoldMessengerState>();

/// Ask the bottom bar to show a tab (0 Today, 1 Calendar, 2 Notes,
/// 3 Habits).
final rootTabRequest = ValueNotifier<int?>(null);

/// Back to Today, closing any pages on top.
void goToToday() {
  appNavigator.currentState?.popUntil((r) => r.isFirst);
  rootTabRequest.value = null;
  rootTabRequest.value = 0;
}
