import '../../core/page_theme.dart';
import '../../data/task_store.dart';
import 'page_theme_ui.dart';

/// Themes that come with a page of their own (Gaming, Clay, 3D printing,
/// Plants).
const panelMotifs = {
  PageMotif.pixels,
  PageMotif.clay,
  PageMotif.wheel,
  PageMotif.printer,
  PageMotif.terrarium,
};

/// Where a hobby's page lives (build 261): the topmost list in
/// [listId]'s path that wears one of [panelMotifs]. A "Gaming" hobby is
/// its own home; its projects (Emulation, Coming soon…) share it, so the
/// devices and modes live on the hobby's page. null: none.
int? panelHome(TaskStore store, int listId) {
  for (final l in store.index.listPath(listId)) {
    if (panelMotifs.contains(pageThemeOf(store, l.id)?.motif)) return l.id;
  }
  return null;
}

/// The page's saved data under `<prefix>.<home>`. If the home has none yet
/// but one of its projects does (set up there before build 261), that
/// project's data is used until the home's is saved.
Object? panelJson(TaskStore store, String prefix, int home) {
  final own = store.prefJson('$prefix.$home');
  if (own != null) return own;
  for (final l in store.index.childLists(home)) {
    final j = store.prefJson('$prefix.${l.id}');
    if (j != null) return j;
  }
  return null;
}
