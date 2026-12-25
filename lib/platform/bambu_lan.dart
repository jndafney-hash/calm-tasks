/// Reads a Bambu printer's live status over your own Wi-Fi (build 363).
///
/// Read only: it subscribes to the printer's report and asks for one full
/// report ("pushall"); it never sends a print, move, heat or any other
/// command. Only private LAN addresses are allowed, the access code comes
/// sealed from the phone's keystore and is never logged, and the printer's
/// own certificate is remembered on first connect (its SHA-256) so a
/// different device at that address is refused.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:crypto/crypto.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mqtt_client/mqtt_client.dart';
import 'package:mqtt_client/mqtt_server_client.dart';

import '../core/print3d.dart';
import '../data/task_store.dart';
import 'ai_key.dart';

/// The connection behind a [PrinterLink], swappable in tests.
abstract class PrinterConnection {
  /// Connects and starts sending report messages (decoded JSON) to
  /// [onMessage]. Returns an error message, or null when connected.
  Future<String?> open(void Function(Object? msg) onMessage);
  Future<void> close();
}

class _MqttConnection implements PrinterConnection {
  _MqttConnection(this.store, this.printer, this.code);
  final TaskStore store;
  final PrinterInfo printer;
  final String code;
  MqttServerClient? _c;
  StreamSubscription<List<MqttReceivedMessage<MqttMessage>>>? _sub;

  String get _pinPref => 'print.pin.${printer.id}';

  @override
  Future<String?> open(void Function(Object? msg) onMessage) async {
    if (!isLanHost(printer.host) || !isSerial(printer.serial)) {
      return 'Check the printer’s address and serial number.';
    }
    final id = 'calm-${math.Random.secure().nextInt(1 << 30)}';
    final c = MqttServerClient.withPort(printer.host, id, 8883)
      ..secure = true
      ..keepAlivePeriod = 30
      ..connectTimeoutPeriod = 6000
      ..autoReconnect = true
      ..setProtocolV311()
      ..logging(on: false);
    String? pinned = store.pref(_pinPref);
    c.onBadCertificate = (X509Certificate cert) {
      // Bambu printers use their own certificate, so the usual check
      // fails. Remember this printer's on first connect; refuse others.
      final fp = sha256.convert(cert.der).toString();
      if (pinned == null || pinned!.isEmpty) {
        pinned = fp;
        unawaited(store.setPref(_pinPref, fp));
        return true;
      }
      return fp == pinned;
    };
    c.connectionMessage = MqttConnectMessage()
        .withClientIdentifier(id)
        .authenticateAs('bblp', code)
        .startClean();
    _c = c;
    try {
      final s = await c.connect();
      if (s?.state != MqttConnectionState.connected) {
        return s?.returnCode == MqttConnectReturnCode.badUsernameOrPassword ||
                s?.returnCode == MqttConnectReturnCode.notAuthorized
            ? 'The access code didn’t work.'
            : 'Couldn’t reach the printer.';
      }
    } catch (_) {
      return 'Couldn’t reach the printer. Is it on the same Wi-Fi?';
    }
    c.subscribe('device/${printer.serial}/report', MqttQos.atMostOnce);
    _sub = c.updates?.listen((msgs) {
      for (final m in msgs) {
        final p = m.payload;
        if (p is! MqttPublishMessage) continue;
        try {
          onMessage(
            jsonDecode(utf8.decode(p.payload.message, allowMalformed: true)),
          );
        } catch (_) {}
      }
    });
    // Ask for one full report (a read request, not a command).
    final b = MqttClientPayloadBuilder()
      ..addString(
        jsonEncode({
          'pushing': {'sequence_id': '0', 'command': 'pushall'},
        }),
      );
    c.publishMessage(
      'device/${printer.serial}/request',
      MqttQos.atMostOnce,
      b.payload!,
    );
    return null;
  }

  @override
  Future<void> close() async {
    await _sub?.cancel();
    try {
      _c?.disconnect();
    } catch (_) {}
  }
}

/// A printer's live status while something on screen is watching it.
class PrinterLink {
  PrinterLink._(this.printerId);
  final String printerId;
  final status = ValueNotifier(const PrinterStatus());
  final problem = ValueNotifier<String?>(null);
  PrinterConnection? _conn;
  int _users = 0;

  /// Tests swap this to feed reports without a printer.
  static Future<PrinterConnection?> Function(
    TaskStore store,
    PrinterInfo printer,
  )
  connector = _connect;

  static Future<PrinterConnection?> _connect(
    TaskStore store,
    PrinterInfo printer,
  ) async {
    final code = await SealedKey(printer.codePref).read(store);
    if (code == null || code.isEmpty) return null;
    return _MqttConnection(store, printer, code);
  }

  static final _links = <String, PrinterLink>{};

  /// Starts watching [printer] (shared by everything showing it); call
  /// [release] when done. The connection closes when nobody watches.
  static PrinterLink watch(TaskStore store, PrinterInfo printer) {
    final l = _links.putIfAbsent(printer.id, () => PrinterLink._(printer.id));
    l._users++;
    if (l._users == 1) unawaited(l._open(store, printer));
    return l;
  }

  /// Saves a new access code and reconnects anyone watching.
  static Future<bool> saveCode(
    TaskStore store,
    PrinterInfo printer,
    String code,
  ) async {
    final ok = await SealedKey(printer.codePref).save(store, code.trim());
    final l = _links[printer.id];
    if (ok && l != null && l._users > 0) {
      await l._conn?.close();
      unawaited(l._open(store, printer));
    }
    return ok;
  }

  Future<void> _open(TaskStore store, PrinterInfo printer) async {
    problem.value = null;
    final c = await connector(store, printer);
    if (c == null) {
      problem.value = 'Add the printer’s access code to see it live.';
      return;
    }
    if (_users == 0) return;
    _conn = c;
    final err = await c.open((msg) {
      status.value = applyReport(status.value, msg, DateTime.now());
    });
    if (err != null) {
      problem.value = err;
      status.value = const PrinterStatus();
    }
  }

  void release() {
    _users = math.max(0, _users - 1);
    if (_users == 0) {
      unawaited(_conn?.close());
      _conn = null;
      _links.remove(printerId);
    }
  }

  /// Closes everything (tests).
  static Future<void> closeAll() async {
    for (final l in _links.values) {
      await l._conn?.close();
    }
    _links.clear();
  }
}
