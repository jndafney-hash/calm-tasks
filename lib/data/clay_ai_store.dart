import 'dart:convert';
import 'dart:io';

import '../core/clay.dart';
import '../core/clay_ai.dart';
import '../core/hint_chat.dart';
import '../platform/ai_key.dart';
import 'hint_store.dart';
import 'task_store.dart';

/// Sends ✨ Clay questions to Claude with your own key (only to
/// api.anthropic.com). Uses [HintStore.http], so tests swap the same hook.
class ClayAi {
  static final _api = Uri.parse('https://api.anthropic.com/v1/messages');

  /// A reply, or what went wrong.
  static Future<(Object?, String?)> _send(
    TaskStore s,
    Map<String, Object?> body,
  ) async {
    final key = await AiKey.read(s);
    if (key == null || key.isEmpty) {
      return (null, 'Add your Anthropic key first (✨ settings).');
    }
    var req = body;
    // Web search can pause a long turn; carry on up to twice.
    for (var i = 0; i < 3; i++) {
      final (status, j) = await HintStore.http(
        'POST',
        _api,
        headers: {
          'x-api-key': key,
          'anthropic-version': '2026-10-21',
          'anthropic-beta': 'server-side-fallback-2026-07-01',
        },
        body: jsonEncode(req),
        timeout: const Duration(seconds: 180),
      );
      if (status == 0) {
        return (null, 'No connection. Try again when you\'re online.');
      }
      if (status != 200) {
        final p = parseHintReply(status, j, s.now);
        return (null, p is HintProblem ? p.message : 'Something went wrong.');
      }
      if (j is Map && j['stop_reason'] == 'pause_turn' && i < 2) {
        req = {
          ...req,
          'messages': [
            ...(req['messages'] as List),
            {'role': 'assistant', 'content': j['content']},
          ],
        };
        continue;
      }
      if (j is Map && j['stop_reason'] == 'refusal') {
        return (null, 'Claude couldn\'t help with this one.');
      }
      return (j, null);
    }
    return (null, 'That took too long. Try again.');
  }

  /// Up to 3 of the piece's pictures (front first), small, as
  /// (media type, base64).
  static Future<List<(String, String)>> _pictures(ClayPiece p) async {
    final paths = [
      for (final a in inspoAngles(p.kind)) ?p.inspo[a],
      for (final e in p.inspo.entries)
        if (!inspoAngles(p.kind).contains(e.key)) e.value,
    ];
    final out = <(String, String)>[];
    for (final path in paths) {
      if (out.length == 3) break;
      try {
        final small = await HintStore.shrink(path);
        final f = File(small ?? path);
        final bytes = await f.readAsBytes();
        if (bytes.length > 3500000) continue;
        out.add((
          small != null ? 'image/jpeg' : _type(path),
          base64Encode(bytes),
        ));
      } on FileSystemException {
        // picture gone: sent without it
      }
    }
    return out;
  }

  static String _type(String path) =>
      switch (path.split('.').last.toLowerCase()) {
        'png' => 'image/png',
        'webp' => 'image/webp',
        'gif' => 'image/gif',
        _ => 'image/jpeg',
      };

  /// ✨ Plan [p]: the piece with the plan in, or what went wrong.
  static Future<(ClayPiece?, String?)> plan(
    TaskStore s,
    ClayData d,
    ClayPiece p,
  ) async {
    final stash = [
      for (final c in d.library)
        if (c.count > 0) '${c.name} ${hexOf(c.color)}',
    ];
    final (j, problem) = await _send(
      s,
      clayPlanRequest(p, images: await _pictures(p), stash: stash),
    );
    if (problem != null) return (null, problem);
    final plan = parseClayPlan(j);
    if (plan == null) {
      return (null, 'Claude\'s answer didn\'t come through. Try again.');
    }
    return (applyPlan(p, plan, d, s.now), null);
  }

  /// ✨ Find pages with pictures for each of [angles].
  static Future<(Map<String, List<FoundLink>>?, String?)> find(
    TaskStore s,
    ClayPiece p,
    List<String> angles,
  ) async {
    final (j, problem) = await _send(s, clayFindRequest(p, angles));
    if (problem != null) return (null, problem);
    final found = parseClayFind(j, angles);
    if (found.isEmpty) return (null, 'No pictures turned up. Try again.');
    return (found, null);
  }
}
