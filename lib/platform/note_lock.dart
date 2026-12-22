import 'package:flutter/services.dart';
import 'package:local_auth/local_auth.dart';
import 'package:material_ui/material_ui.dart';

/// Unlocks locked notes with the phone's own lock: fingerprint, face, or
/// its PIN / pattern / password. Once unlocked, notes stay open until the
/// app goes to the background or [_grace] passes.
class NoteLock with WidgetsBindingObserver {
  NoteLock._() {
    WidgetsBinding.instance.addObserver(this);
  }

  static final instance = NoteLock._();

  static const _grace = Duration(minutes: 5);

  final _auth = LocalAuthentication();
  DateTime? _until;

  /// For tests: unlock without asking.
  @visibleForTesting
  static bool Function()? testUnlock;

  bool get isOpen => _until != null && DateTime.now().isBefore(_until!);

  void lockNow() => _until = null;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // The fingerprint prompt itself pauses the app briefly: only lock
    // when really leaving.
    if (state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      if (!_asking) lockNow();
    }
  }

  var _asking = false;

  /// Asks for the phone's lock unless already open. True if unlocked.
  /// Says why on [context] when it can't.
  Future<bool> unlock(BuildContext context, {String? reason}) async {
    if (testUnlock != null) return testUnlock!();
    if (isOpen) return true;
    final messenger = ScaffoldMessenger.maybeOf(context);
    _asking = true;
    try {
      if (!await _auth.isDeviceSupported()) {
        messenger?.showSnackBar(
          const SnackBar(
            content: Text(
              'Set a screen lock (PIN, pattern or fingerprint) on your '
              'phone to use locked notes.',
            ),
          ),
        );
        return false;
      }
      final ok = await _auth.authenticate(
        localizedReason: reason ?? 'Unlock your notes',
        persistAcrossBackgrounding: true,
      );
      if (ok) _until = DateTime.now().add(_grace);
      return ok;
    } on MissingPluginException {
      return false;
    } on PlatformException catch (e) {
      debugPrint('unlock failed: $e');
      messenger?.showSnackBar(
        SnackBar(content: Text('Couldn\'t unlock: ${e.message ?? e.code}')),
      );
      return false;
    } on LocalAuthException catch (e) {
      debugPrint('unlock failed: $e');
      if (e.code != LocalAuthExceptionCode.userCanceled &&
          e.code != LocalAuthExceptionCode.systemCanceled) {
        messenger?.showSnackBar(
          SnackBar(
            content: Text('Couldn\'t unlock: ${e.description ?? e.code.name}'),
          ),
        );
      }
      return false;
    } finally {
      _asking = false;
    }
  }
}
