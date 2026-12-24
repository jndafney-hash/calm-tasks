import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';

import '../core/gaming.dart';
import '../core/hint_chat.dart';
import '../platform/ai_key.dart';
import '../platform/web_json.dart';
import 'task_store.dart';

/// Each game's ✨ hint chat (pref `hints.<listId>.<gameId>`, newest 30
/// turns), and sending a question to Claude with your own key.
class HintStore {
  static const _files = MethodChannel('calm_tasks/files');

  /// Swappable in tests.
  static WebJson http = webJson;
  static Future<String?> Function() takePhoto = _takePhoto;
  static Future<String?> Function(String path) shrink = _shrink;

  static String _key(int listId, String gameId) => 'hints.$listId.$gameId';

  static List<HintTurn> turns(TaskStore s, int listId, String gameId) {
    final raw = s.pref(_key(listId, gameId));
    if (raw == null || raw.isEmpty) return const [];
    try {
      final j = jsonDecode(raw);
      return [
        if (j is List)
          for (final x in j) ?HintTurn.fromJson(x),
      ];
    } on FormatException {
      return const [];
    }
  }

  static Future<void> save(
    TaskStore s,
    int listId,
    String gameId,
    List<HintTurn> t,
  ) => s.setPref(
    _key(listId, gameId),
    jsonEncode([for (final x in trimHints(t)) x.toJson()]),
  );

  static Future<void> clear(TaskStore s, int listId, String gameId) async {
    for (final t in turns(s, listId, gameId)) {
      for (final p in t.images) {
        try {
          await File(p).delete();
        } on FileSystemException {
          // already gone
        }
      }
    }
    await s.setPref(_key(listId, gameId), '');
  }

  /// Sends the chat (ending in your question) and returns Claude's turn
  /// or what went wrong.
  static Future<HintReply> ask(
    TaskStore s,
    Game game,
    List<HintTurn> chat, {
    bool spoilers = false,
    String device = '',
  }) async {
    final key = await AiKey.read(s);
    if (key == null || key.isEmpty) {
      return const HintProblem(
        'Add your Anthropic key first (✨ settings).',
        badKey: true,
      );
    }
    final images = <String, String>{};
    for (final t in chat) {
      for (final p in t.images) {
        try {
          images[p] = base64Encode(await File(p).readAsBytes());
        } on FileSystemException {
          // picture deleted: sent without it
        }
      }
    }
    final body = hintRequest(
      game,
      chat,
      images: images,
      spoilers: spoilers,
      device: device,
    );
    final (status, j) = await http(
      'POST',
      Uri.parse('https://api.anthropic.com/v1/messages'),
      headers: {
        'x-api-key': key,
        'anthropic-version': '2026-10-21',
        'anthropic-beta': 'server-side-fallback-2026-07-01',
      },
      body: jsonEncode(body),
      timeout: const Duration(seconds: 120),
    );
    if (status == 0) {
      return const HintProblem('No connection. Try again when you\'re online.');
    }
    return parseHintReply(status, j, s.now);
  }

  static Future<String?> _takePhoto() async {
    try {
      return await _files.invokeMethod<String>('takePhoto');
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  static Future<String?> _shrink(String path) async {
    try {
      return await _files.invokeMethod<String>('shrinkImage', {'path': path});
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }
}
