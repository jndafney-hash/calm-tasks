import 'package:material_ui/material_ui.dart';

import '../search/search_screen.dart';

/// The magnifier at the top of each main screen.
class SearchButton extends StatelessWidget {
  const SearchButton({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return IconButton.filledTonal(
      tooltip: 'Search',
      style: IconButton.styleFrom(
        backgroundColor: scheme.surfaceContainerLowest,
        foregroundColor: scheme.primary,
        minimumSize: const Size(48, 48),
      ),
      onPressed: () => Navigator.of(context).push(SearchScreen.route()),
      icon: const Icon(Icons.search_rounded),
    );
  }
}
