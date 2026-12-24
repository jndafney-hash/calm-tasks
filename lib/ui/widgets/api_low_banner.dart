import 'package:material_ui/material_ui.dart';

import '../../data/api_limits.dart';
import '../../platform/links.dart';
import '../store_scope.dart';

/// Today: an amber card while one of your API keys is running low (one
/// bounce when it appears; × hides it until the next month).
class ApiLowBanner extends StatelessWidget {
  const ApiLowBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final low = ApiLimits.shown(store);
    if (low.isEmpty) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    const amber = Color(0xFFE0A21E);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: Column(
        children: [
          for (final q in low)
            TweenAnimationBuilder<double>(
              key: ValueKey('api-low-${q.id}'),
              tween: Tween(begin: 0.85, end: 1),
              duration: const Duration(milliseconds: 700),
              curve: Curves.elasticOut,
              builder: (_, v, child) => Transform.scale(scale: v, child: child),
              child: Card(
                margin: const EdgeInsets.only(bottom: 6),
                color: Color.alphaBlend(
                  (q.out ? scheme.error : amber).withValues(alpha: 0.14),
                  scheme.surface,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                  side: BorderSide(
                    color: (q.out ? scheme.error : amber).withValues(
                      alpha: 0.55,
                    ),
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
                  child: Row(
                    children: [
                      Icon(
                        q.out
                            ? Icons.block_rounded
                            : Icons.battery_alert_rounded,
                        color: q.out ? scheme.error : amber,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              q.out ? 'Used up' : 'Running low',
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            Text(
                              ApiLimits.describe(q),
                              style: const TextStyle(fontSize: 13),
                            ),
                            const SizedBox(height: 6),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(4),
                              child: LinearProgressIndicator(
                                value: q.limit == 0
                                    ? 0
                                    : (q.left / q.limit).clamp(0, 1).toDouble(),
                                minHeight: 5,
                                color: q.out ? scheme.error : amber,
                                backgroundColor: amber.withValues(alpha: 0.2),
                              ),
                            ),
                            Text(
                              q.monthly
                                  ? 'Resets next month. A backup key '
                                        '(serper.dev) keeps searches going.'
                                  : 'One-time credits: add another key '
                                        'when they run out.',
                              style: TextStyle(
                                fontSize: 12,
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Column(
                        children: [
                          IconButton(
                            key: ValueKey('api-low-x-${q.id}'),
                            tooltip: 'Hide until next month',
                            icon: const Icon(Icons.close_rounded, size: 20),
                            onPressed: () => ApiLimits.dismiss(store, q),
                          ),
                          IconButton(
                            tooltip: 'Open the service',
                            icon: const Icon(
                              Icons.open_in_new_rounded,
                              size: 18,
                            ),
                            onPressed: () => Links.open(
                              Uri.parse(
                                q.id == 'serper'
                                    ? 'https://serper.dev'
                                    : 'https://serpapi.com/dashboard',
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
