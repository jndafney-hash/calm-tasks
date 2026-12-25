/// Build 334: where tapping a notification takes you. Each notification
/// carries one of these short links; the app opens that exact place
/// instead of Home. Repos stay as the key (they're the same for the app
/// and the background build bell).
library;

String vibeTestLink(String repo, int build) => 'vibe_test:$repo|$build';

/// Build 342: a build bell's notification: the app page, that build's ring.
String vibeBuildLink(String repo, int build) => 'vibe_build:$repo|$build';
String vibeFailLink(String repo, int build) => 'vibe_fail:$repo|$build';
String vibeRenderLink(String repo, String id) => 'vibe_render:$repo|$id';
String vibeQuestionLink(String repo) => 'vibe_question:$repo';

/// A parsed link: what kind, which repo, and the build or render id.
typedef NotifyLink = ({String kind, String repo, String arg});

/// Only these shapes are ever opened (anything else is ignored).
final _shape = RegExp(
  r'^[A-Za-z0-9][A-Za-z0-9_.-]*/[A-Za-z0-9][A-Za-z0-9_.-]*$',
);
final _arg = RegExp(r'^[A-Za-z0-9_.-]{0,80}$');

NotifyLink? parseNotifyLink(String action) {
  final i = action.indexOf(':');
  if (i <= 0) return null;
  final kind = action.substring(0, i);
  if (!const {
    'vibe_test',
    'vibe_fail',
    'vibe_build',
    'vibe_render',
    'vibe_question',
  }.contains(kind)) {
    return null;
  }
  final rest = action.substring(i + 1);
  final bar = rest.indexOf('|');
  final repo = bar < 0 ? rest : rest.substring(0, bar);
  final arg = bar < 0 ? '' : rest.substring(bar + 1);
  if (!_shape.hasMatch(repo) || !_arg.hasMatch(arg)) return null;
  return (kind: kind, repo: repo, arg: arg);
}
