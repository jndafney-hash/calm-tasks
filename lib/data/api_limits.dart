import 'dart:convert';

import '../platform/notifications.dart';
import 'task_store.dart';

/// How much of a limited API is left.
class ApiQuota {
  const ApiQuota({
    required this.id,
    required this.label,
    required this.left,
    required this.limit,
    this.monthly = true,
    this.exact = false,
  });
  final String id;
  final String label;
  final int left;
  final int limit;

  /// Resets each month (else a one-time allowance, e.g. free credits).
  final bool monthly;

  /// From the service itself (else counted by the app).
  final bool exact;

  int get used => limit - left;

  /// Running low: 20 % or 10 left, whichever comes first.
  bool get low => limit > 0 && (left <= 10 || left <= limit * 0.2);
  bool get out => limit > 0 && left <= 0;
}

/// Keeps an eye on APIs with limits (your own keys). Warns once per month
/// (or once, for one-time credits) with a notification, and Today shows a
/// banner until you dismiss it.
class ApiLimits {
  ApiLimits._();

  static String _month(TaskStore s) =>
      '${s.now.year}-${s.now.month.toString().padLeft(2, '0')}';

  static int _int(TaskStore s, String k) => int.tryParse(s.pref(k) ?? '') ?? 0;

  /// SerpApi's own numbers (from its free account API), saved by
  /// PriceSearch as pref `price.quota.serpApi`.
  static Future<void> saveExact(
    TaskStore s,
    String id, {
    required int left,
    required int total,
  }) => s.setQuietPref(
    'price.quota.$id',
    jsonEncode({'left': left, 'total': total, 'm': _month(s)}),
  );

  static List<ApiQuota> all(TaskStore s) {
    final m = _month(s);
    final out = <ApiQuota>[];
    if ((s.pref('serp_key') ?? '').trim().isNotEmpty) {
      Map<String, Object?>? exact;
      try {
        final j = jsonDecode(s.pref('price.quota.serpApi') ?? '');
        if (j is Map<String, Object?> && j['m'] == m) exact = j;
      } catch (_) {}
      final limit = exact?['total'] is int
          ? exact!['total'] as int
          : int.tryParse(s.pref('price.limit.serpApi') ?? '') ?? 250;
      final left = exact?['left'] is int
          ? exact!['left'] as int
          : limit - _int(s, 'price.used.serpApi.$m');
      out.add(
        ApiQuota(
          id: 'serpApi',
          label: 'SerpApi price searches',
          left: s.pref('price.out.serpApi.$m') == '1' ? 0 : left,
          limit: limit,
          exact: exact != null,
        ),
      );
    }
    if ((s.pref('serper_key') ?? '').trim().isNotEmpty) {
      // Free credits, not monthly: count every search ever.
      final limit = int.tryParse(s.pref('price.limit.serper') ?? '') ?? 2500;
      final used = _int(s, 'price.used.serper.all');
      out.add(
        ApiQuota(
          id: 'serper',
          label: 'Serper backup searches',
          left: limit - used,
          limit: limit,
          monthly: false,
        ),
      );
    }
    return out;
  }

  static String _period(TaskStore s, ApiQuota q) =>
      q.monthly ? _month(s) : 'once';

  /// The low ones you haven't dismissed (for Today's banner).
  static List<ApiQuota> shown(TaskStore s) => [
    for (final q in all(s))
      if (q.low && s.pref('api.dismissed.${q.id}') != _period(s, q)) q,
  ];

  static Future<void> dismiss(TaskStore s, ApiQuota q) =>
      s.setPref('api.dismissed.${q.id}', _period(s, q));

  static String describe(ApiQuota q) => q.out
      ? '${q.label}: none left${q.monthly ? ' this month' : ''}'
      : '${q.label}: ${q.left} of ${q.limit} left'
            '${q.monthly ? ' this month' : ''}';

  /// After a call: a notification the first time one runs low.
  static Future<void> check(
    TaskStore s, {
    Future<bool> Function(String, String)? notify,
  }) async {
    for (final q in all(s)) {
      if (!q.low) continue;
      final k = 'api.warned.${q.id}';
      if (s.pref(k) == _period(s, q)) continue;
      await s.setPref(k, _period(s, q));
      try {
        await (notify ?? Notifications.post)(
          q.out ? 'Out of ${q.label}' : 'Running low: ${q.label}',
          '${describe(q)}. '
          '${q.monthly ? 'It resets next month' : 'Add another service'} '
          '— open Calm Tasks for options.',
        );
      } catch (_) {
        // No notifications here: the banner on Today still shows.
      }
    }
  }
}
