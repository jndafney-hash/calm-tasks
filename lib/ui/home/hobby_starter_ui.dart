import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../data/hobby_starter.dart';
import '../../data/vibe_sync.dart';
import '../store_scope.dart';

/// "Your hobbies, ready to go" (build 273): pick the starter hobbies you
/// want (all picked) and add them in one tap. Each opens its own page.
/// Hidden once they're all there, or with ✕ (pref `hobby.starter.hide`).
class HobbyStarterCard extends StatefulWidget {
  const HobbyStarterCard({super.key});

  @override
  State<HobbyStarterCard> createState() => _HobbyStarterCardState();
}

class _HobbyStarterCardState extends State<HobbyStarterCard> {
  final _off = <String>{};
  bool _busy = false;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    if (store.pref('hobby.starter.hide') == '1') return const SizedBox.shrink();
    final missing = missingHobbies(store);
    if (missing.isEmpty) return const SizedBox.shrink();
    final picks = {
      for (final h in missing)
        if (!_off.contains(h.id)) h.id,
    };
    return Padding(
      key: const ValueKey('hobby-starter'),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0.9, end: 1),
        duration: const Duration(milliseconds: 600),
        curve: Curves.elasticOut,
        builder: (_, v, child) => Transform.scale(scale: v, child: child),
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 12, 8, 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFFEDE7FF), Color(0xFFE3F4E6)],
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      '✨ Your hobbies, ready to go',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 16,
                        color: Color(0xFF2B2440),
                      ),
                    ),
                  ),
                  IconButton(
                    key: const ValueKey('hobby-starter-hide'),
                    tooltip: 'Hide',
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.close_rounded, size: 18),
                    color: const Color(0xFF2B2440),
                    onPressed: () => store.setPref('hobby.starter.hide', '1'),
                  ),
                ],
              ),
              const Text(
                'Each one gets its own page. Tap to leave one out.',
                style: TextStyle(fontSize: 12.5, color: Color(0xFF4A4560)),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final (i, h) in missing.indexed)
                    _Tile(
                      key: ValueKey('hobby-starter-${h.id}'),
                      starter: h,
                      on: picks.contains(h.id),
                      delay: i * 70,
                      onTap: () => setState(
                        () => _off.contains(h.id)
                            ? _off.remove(h.id)
                            : _off.add(h.id),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                key: const ValueKey('hobby-starter-add'),
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF6C5CE7),
                  shape: const StadiumBorder(),
                ),
                onPressed: picks.isEmpty || _busy
                    ? null
                    : () async {
                        setState(() => _busy = true);
                        final n = await setUpHobbies(store, picks);
                        if (picks.contains('vibe')) {
                          // Your apps and their builds, in the background.
                          unawaited(VibeSync.of(store).sync(force: true));
                        }
                        if (!context.mounted) return;
                        setState(() => _busy = false);
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              'Added $n ${n == 1 ? 'hobby' : 'hobbies'} 🎉',
                            ),
                          ),
                        );
                      },
                icon: const Icon(Icons.auto_awesome_rounded, size: 18),
                label: Text(
                  picks.isEmpty
                      ? 'Pick at least one'
                      : 'Add ${picks.length} ${picks.length == 1 ? 'hobby' : 'hobbies'}',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({
    super.key,
    required this.starter,
    required this.on,
    required this.delay,
    required this.onTap,
  });
  final HobbyStarter starter;
  final bool on;
  final int delay;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = Color(starter.color);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: 450 + delay),
      curve: Curves.easeOutBack,
      builder: (_, v, child) => Opacity(
        opacity: v.clamp(0, 1),
        child: Transform.scale(scale: 0.6 + 0.4 * v, child: child),
      ),
      child: AnimatedScale(
        scale: on ? 1 : 0.94,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutBack,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          decoration: BoxDecoration(
            color: on ? Colors.white : Colors.white.withValues(alpha: 0.45),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: on ? c : Colors.transparent, width: 2),
            boxShadow: on
                ? [BoxShadow(color: c.withValues(alpha: 0.25), blurRadius: 10)]
                : const [],
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(starter.emoji, style: const TextStyle(fontSize: 18)),
                  const SizedBox(width: 6),
                  Text(
                    starter.name,
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: on ? const Color(0xFF2B2440) : Colors.black45,
                    ),
                  ),
                  const SizedBox(width: 4),
                  Icon(
                    on ? Icons.check_circle_rounded : Icons.circle_outlined,
                    size: 16,
                    color: on ? c : Colors.black26,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
