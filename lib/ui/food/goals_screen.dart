import 'package:material_ui/material_ui.dart';

import '../settings/test_run_link.dart';

import '../../core/nutrition.dart';
import '../../data/nutrition_store.dart';
import '../store_scope.dart';
import 'food_style.dart';

/// Daily goals for every nutrient, which ones show on the Today card
/// and the home screen widget, and the USDA key.
class GoalsScreen extends StatelessWidget {
  const GoalsScreen({super.key});

  static Route<void> route() =>
      MaterialPageRoute(builder: (_) => const GoalsScreen());

  @override
  Widget build(BuildContext context) {
    final n = NutritionStore.of(StoreScope.of(context));
    return ListenableBuilder(
      listenable: n,
      builder: (context, _) {
        final scheme = Theme.of(context).colorScheme;
        final goals = n.goals;
        final card = n.cardKeys;
        String? group;
        return Scaffold(
          appBar: AppBar(
            title: const Text('Goals'),
            actions: [
              TextButton(onPressed: n.resetGoals, child: const Text('Reset')),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.only(bottom: 40),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                child: Text(
                  'Tap a goal to change it. Pin up to 4 to show them on '
                  'Today and the home screen widget, next to calories. '
                  'Starting goals are the US daily values.',
                  style: TextStyle(color: scheme.onSurfaceVariant),
                ),
              ),
              SwitchListTile(
                title: const Text('Show food card on Today'),
                value: n.onToday,
                onChanged: n.setOnToday,
              ),
              for (final nu in nutrients) ...[
                if (nu.group != group) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
                    child: Text(
                      (group = nu.group) == 'Main' ? 'Main' : nu.group,
                      style: Theme.of(context).textTheme.labelLarge
                          ?.copyWith(color: foodColor),
                    ),
                  ),
                ],
                ListTile(
                  title: Text(nu.label),
                  subtitle: Text(
                    '${nu.kind == GoalKind.reach ? 'At least' : 'At most'} '
                    '${amountWithUnit(goals[nu.key]!, nu)} a day',
                  ),
                  onTap: () => _edit(context, n, nu, goals[nu.key]!),
                  trailing: nu.key == 'kcal'
                      ? null
                      : IconButton(
                          tooltip: card.contains(nu.key)
                              ? 'Unpin from Today and widget'
                              : 'Pin to Today and widget',
                          onPressed: () {
                            final next = [...card];
                            if (!next.remove(nu.key)) {
                              if (next.length >= 4) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text('Up to 4. Unpin one first.'),
                                  ),
                                );
                                return;
                              }
                              next.add(nu.key);
                            }
                            n.setCardKeys(next);
                          },
                          icon: Icon(
                            card.contains(nu.key)
                                ? Icons.push_pin_rounded
                                : Icons.push_pin_outlined,
                            color: card.contains(nu.key) ? foodColor : null,
                          ),
                        ),
                ),
              ],
              const Divider(height: 32),
              ListTile(
                leading: const Icon(Icons.key_rounded),
                title: const Text('USDA food search key'),
                subtitle: Text(
                  n.usdaKey == null
                      ? 'Optional. Without one, USDA allows only a few '
                            'searches an hour. Free at api.data.gov/signup.'
                      : 'Saved',
                ),
                onTap: () => _usda(context, n),
              ),
              TestRunLink(page: 'Food · Goals'),
            ],
          ),
        );
      },
    );
  }

  Future<void> _edit(
    BuildContext context,
    NutritionStore n,
    Nutrient nu,
    double now,
  ) async {
    final c = TextEditingController(
      text: formatNutrient(now).replaceAll(',', ''),
    );
    final v = await showDialog<double>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('${nu.label} goal'),
        content: TextField(
          controller: c,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(suffixText: nu.unit),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.pop(context, double.tryParse(c.text.trim())),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    c.dispose();
    if (v != null && v >= 0) await n.setGoal(nu.key, v);
  }

  Future<void> _usda(BuildContext context, NutritionStore n) async {
    final c = TextEditingController();
    final v = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('USDA key'),
        content: TextField(
          controller: c,
          obscureText: true,
          decoration: InputDecoration(
            labelText: n.usdaKey == null ? 'API key' : 'New key (one is saved)',
          ),
        ),
        actions: [
          if (n.usdaKey != null)
            TextButton(
              onPressed: () => Navigator.pop(context, ''),
              child: const Text('Remove'),
            ),
          FilledButton(
            onPressed: () => Navigator.pop(context, c.text.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    c.dispose();
    if (v == null) return;
    await n.setUsdaKey(v.isEmpty ? null : v);
  }
}
