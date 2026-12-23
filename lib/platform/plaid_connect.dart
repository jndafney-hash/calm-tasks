import 'dart:async';

import 'package:plaid_flutter/plaid_flutter.dart';

/// Opens Plaid Link (Plaid's own sign-in screens) with a link token from
/// your server. Completes with (public token, bank name), or null if you
/// closed it. Your bank password goes to Plaid, never to Calm Tasks.
Future<(String, String)?> openPlaidLink(String linkToken) async {
  final done = Completer<(String, String)?>();
  late StreamSubscription<LinkSuccess> ok;
  late StreamSubscription<LinkExit> exit;
  ok = PlaidLink.onSuccess.listen((s) {
    if (!done.isCompleted) {
      done.complete((s.publicToken, s.metadata.institution?.name ?? 'Bank'));
    }
  });
  exit = PlaidLink.onExit.listen((_) {
    if (!done.isCompleted) done.complete(null);
  });
  try {
    await PlaidLink.create(
      configuration: LinkTokenConfiguration(token: linkToken),
    );
    await PlaidLink.open();
    return await done.future;
  } finally {
    await ok.cancel();
    await exit.cancel();
  }
}
