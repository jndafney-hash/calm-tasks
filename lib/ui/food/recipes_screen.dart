import 'package:material_ui/material_ui.dart';

import '../settings/test_run_link.dart';

import '../../core/nutrition.dart';
import '../../data/nutrition_store.dart';
import '../store_scope.dart';
import '../widgets/bubble_card.dart';
import 'add_food_screen.dart';
import 'food_style.dart';

/// Your recipes.
class RecipesScreen extends StatelessWidget {
  const RecipesScreen({super.key});

  static Route<void> route() =>
      MaterialPageRoute(builder: (_) => const RecipesScreen());

  @override
  Widget build(BuildContext context) {
    final n = NutritionStore.of(StoreScope.of(context));
    return ListenableBuilder(
      listenable: n,
      builder: (context, _) {
        final scheme = Theme.of(context).colorScheme;
        final list = n.recipes;
        return Scaffold(
          appBar: AppBar(title: const Text('Recipes')),
          floatingActionButtonLocation:
              FloatingActionButtonLocation.centerFloat,
          floatingActionButton: FloatingActionButton.extended(
            backgroundColor: foodColor,
            foregroundColor: Colors.white,
            shape: const StadiumBorder(),
            onPressed: () =>
                Navigator.of(context).push(RecipeEditorScreen.route()),
            icon: const Icon(Icons.add_rounded),
            label: const Text('New recipe'),
          ),
          body: list.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(32),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const BubbleIcon(
                          icon: Icons.menu_book_rounded,
                          color: foodColor,
                          size: 84,
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'Cook it once, log it in a tap',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Add the ingredients and how many servings it '
                          'makes. The nutrition adds up for you.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: scheme.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 120),
                  children: [
                    for (final r in list)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: BubbleCard(
                          tint: foodColor,
                          child: ListTile(
                            leading: const BubbleIcon(
                              icon: Icons.menu_book_rounded,
                              color: foodColor,
                            ),
                            title: Text(r.name),
                            subtitle: Text(
                              '${formatNutrient(r.kcal)} kcal a serving · '
                              'makes ${formatNutrient(r.recipeServings)} · '
                              '${n.itemsOf(r.id).length} ingredients',
                            ),
                            trailing: r.favorite
                                ? const Icon(
                                    Icons.star_rounded,
                                    color: foodColor,
                                  )
                                : null,
                            onTap: () =>
                                Navigator.of(context)
                                    .push(RecipeEditorScreen.route(r)),
                          ),
                        ),
                      ),
                    TestRunLink(page: 'Food · Recipes'),
                  ],
                ),
        );
      },
    );
  }
}

/// Make or change a recipe: ingredients and how many servings it makes;
/// one serving's nutrition is worked out live.
class RecipeEditorScreen extends StatefulWidget {
  const RecipeEditorScreen({super.key, this.recipe});
  final Food? recipe;

  static Route<void> route([Food? recipe]) =>
      MaterialPageRoute(builder: (_) => RecipeEditorScreen(recipe: recipe));

  @override
  State<RecipeEditorScreen> createState() => _RecipeEditorScreenState();
}

class _RecipeEditorScreenState extends State<RecipeEditorScreen> {
  late final NutritionStore _n = NutritionStore.of(StoreScope.read(context));
  late final _name = TextEditingController(text: widget.recipe?.name ?? '');
  late double _makes = widget.recipe?.recipeServings ?? 4;
  late final List<RecipeItem> _items = widget.recipe == null
      ? []
      : _n.itemsOf(widget.recipe!.id);

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    final item = await Navigator.of(context).push(AddFoodScreen.pickRoute());
    if (item != null && mounted) setState(() => _items.add(item));
  }

  Future<void> _save() async {
    if (_items.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Add at least one ingredient')),
      );
      return;
    }
    await _n.saveRecipe(
      id: widget.recipe?.id ?? 0,
      name: _name.text,
      makes: _makes,
      items: _items,
    );
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final per = recipePerServing(_items, _makes);
    final total = scaled(per, _makes);
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.recipe == null ? 'New recipe' : 'Edit recipe'),
        actions: [
          if (widget.recipe != null)
            IconButton(
              tooltip: 'Delete recipe',
              onPressed: () async {
                await _n.deleteFood(widget.recipe!.id);
                if (context.mounted) Navigator.pop(context);
              },
              icon: const Icon(Icons.delete_outline_rounded),
            ),
          TextButton(onPressed: _save, child: const Text('Save')),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
        children: [
          TextField(
            controller: _name,
            textCapitalization: TextCapitalization.sentences,
            style: Theme.of(context).textTheme.titleLarge,
            decoration: const InputDecoration(hintText: 'Recipe name'),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              const Expanded(child: Text('Makes')),
              IconButton.filledTonal(
                tooltip: 'Fewer servings',
                onPressed: _makes > 1 ? () => setState(() => _makes--) : null,
                icon: const Icon(Icons.remove_rounded),
              ),
              SizedBox(
                width: 80,
                child: Text(
                  '${formatNutrient(_makes)} serving${_makes == 1 ? '' : 's'}',
                  textAlign: TextAlign.center,
                ),
              ),
              IconButton.filledTonal(
                tooltip: 'More servings',
                onPressed: () => setState(() => _makes++),
                icon: const Icon(Icons.add_rounded),
              ),
            ],
          ),
          const SizedBox(height: 12),
          BubbleCard(
            tint: foodColor,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${formatNutrient(per['kcal'] ?? 0)} kcal a serving',
                    style: Theme.of(context).textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.w800),
                  ),
                  Text(
                    [
                      for (final k in ['protein', 'carbs', 'fat'])
                        '${nutrientByKey[k]!.label} '
                            '${amountWithUnit(per[k] ?? 0, nutrientByKey[k]!)}',
                    ].join(' · '),
                    style: TextStyle(color: scheme.onSurfaceVariant),
                  ),
                  Text(
                    'Whole recipe: ${formatNutrient(total['kcal'] ?? 0)} kcal',
                    style: TextStyle(
                      fontSize: 12,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text('Ingredients', style: Theme.of(context).textTheme.titleSmall),
          for (final (i, item) in _items.indexed)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(item.food.fullName),
              subtitle: Text(
                '${servingsText(item.servings, item.food.servingLabel)} · '
                '${formatNutrient(item.food.kcal * item.servings)} kcal',
              ),
              trailing: IconButton(
                tooltip: 'Remove',
                onPressed: () => setState(() => _items.removeAt(i)),
                icon: const Icon(Icons.close_rounded),
              ),
            ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: _add,
            icon: const Icon(Icons.add_rounded),
            label: const Text('Add an ingredient'),
          ),
          TestRunLink(page: 'Food · Recipe'),
        ],
      ),
    );
  }
}
