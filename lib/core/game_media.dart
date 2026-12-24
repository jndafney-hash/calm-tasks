/// Build 296: the Game shelf shows games as physical media. Store games
/// are cases (with the store's band); ROMs are the media of their system:
/// a cartridge, a small handheld cartridge or a disc. ROMs count as Retro
/// and store games as Modern unless you switch one.
library;

enum GameMedia { gameCase, cart, miniCart, disc }

const _discSystems = [
  'ps1',
  'psx',
  'playstation',
  'ps2',
  'psp',
  'saturn',
  'dreamcast',
  'gamecube',
  'gc',
  'sega cd',
  'segacd',
  'pc engine cd',
  'pce-cd',
  '3do',
  'wii',
  'xbox',
  'neo geo cd',
  'cd-i',
];
const _handheldSystems = [
  'gb',
  'gbc',
  'gba',
  'game boy',
  'gameboy',
  'ds',
  'nds',
  '3ds',
  'game gear',
  'gamegear',
  'gg',
  'neo geo pocket',
  'ngp',
  'lynx',
  'wonderswan',
  'ws',
  'virtual boy',
  'pokemon mini',
];

/// Sources that are ROMs (emulated games).
bool isRomSource(String source) =>
    source == 'rom' || source == 'emulators' || source == 'esde';

/// Whether a game counts as Retro: its own switch if set, else ROMs are
/// Retro and store games Modern.
bool isRetro(String source, {bool? override}) =>
    override ?? isRomSource(source);

/// How a game sits on the shelf.
GameMedia mediaFor({required bool retro, String system = ''}) {
  if (!retro) return GameMedia.gameCase;
  final s = system.trim().toLowerCase();
  if (s.isEmpty) return GameMedia.cart;
  bool has(List<String> names) => names.any(
    (n) => s == n || RegExp('\\b${RegExp.escape(n)}\\b').hasMatch(s),
  );
  // "PS2" / "Sega Saturn" are discs; "GBA" / "Nintendo DS" are small carts.
  if (has(_discSystems)) return GameMedia.disc;
  if (has(_handheldSystems)) return GameMedia.miniCart;
  return GameMedia.cart;
}

/// The band across the top of a case: (label, ARGB color).
(String, int) caseBand(String source) => switch (source) {
  'steam' => ('STEAM', 0xFF1B2838),
  'xbox' => ('XBOX', 0xFF107C10),
  'gog' => ('GOG', 0xFF5C2D91),
  'epic' => ('EPIC', 0xFF2A2A2A),
  'ea' => ('EA', 0xFFE4002B),
  'ubisoft' => ('UBISOFT', 0xFF0070FF),
  'battlenet' => ('BATTLE.NET', 0xFF148EFF),
  'playstation' => ('PLAYSTATION', 0xFF00439C),
  'amazon' => ('PRIME', 0xFF146EB4),
  _ => ('PC', 0xFF3A3550),
};

/// Steam's transparent logo and wide hero art for an app.
String steamLogo(String appId) =>
    'https://cdn.cloudflare.steamstatic.com/steam/apps/$appId/logo.png';
String steamHero(String appId) =>
    'https://cdn.cloudflare.steamstatic.com/steam/apps/$appId/library_hero.jpg';

/// The Steam app id in a Steam art URL, or ''.
String steamIdFromArt(String url) =>
    RegExp(r'/steam/apps/(\d+)/').firstMatch(url)?.group(1) ?? '';

/// Your Retro/Modern switches, stored as "r:<title>\n" / "m:<title>\n".
Map<String, bool> parseEraOverrides(String? raw) {
  final out = <String, bool>{};
  for (final line in (raw ?? '').split('\n')) {
    if (line.length < 3 || line[1] != ':') continue;
    if (line[0] == 'r') out[line.substring(2).toLowerCase()] = true;
    if (line[0] == 'm') out[line.substring(2).toLowerCase()] = false;
  }
  return out;
}

String encodeEraOverrides(Map<String, bool> m) =>
    [for (final e in m.entries) '${e.value ? 'r' : 'm'}:${e.key}'].join('\n');
