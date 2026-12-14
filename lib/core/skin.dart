import 'dart:math';
import 'dart:ui';

/// Surfaces and text. The accent is separate and works with every skin.
class Skin {
  const Skin({
    required this.id,
    required this.name,
    this.dark = true,
    required this.shell,
    required this.smoke,
    required this.raised,
    required this.hover,
    required this.key,
    required this.well,
    required this.line,
    required this.text,
    required this.dim,
    required this.faint,
    required this.veil,
    required this.cell,
    required this.cellOut,
    required this.track,
    required this.glass,
    required this.glassEdge,
    required this.lip,
    this.danger = const Color(0xFFFF7468),
    this.dangerInk = const Color(0xFF2A0603),
    this.calm = const Color(0xFF7FD3C4),
    this.ears = true,
    this.sheen = 0,
    this.corner = 28,
    this.face,
  });

  final String id, name;
  final bool dark;

  /// The island itself, and where an open panel settles.
  final Color shell, smoke;
  final Color raised, hover, key, well, line;
  final Color text, dim, faint;

  /// Laid over anything under the pointer.
  final Color veil;

  /// A calendar day, and one outside the month.
  final Color cell, cellOut;
  final Color track;

  /// The floating tray, top to bottom, and its edge.
  final (Color, Color) glass;
  final Color glassEdge;

  /// Light caught by the lower edge of an open panel.
  final Color lip;
  final Color danger, dangerInk, calm;

  /// Grows out of the screen edge with concave shoulders.
  final bool ears;

  /// Strength of a highlight along the top, as on glass.
  final double sheen;
  final double corner;

  /// Its own font for figures (clock, timers, counts), or null for Saira.
  final String? face;

  // Older looks that were renamed or removed land on their nearest one.
  static const _moved = {
    'glass': 'day',
    'slate': 'graphite',
    'paper': 'warm',
    'outline': 'bezel',
  };
  static Skin of(String id) => skins.firstWhere(
    (s) => s.id == (_moved[id] ?? id),
    orElse: () => skins.first,
  );
}

const skins = <Skin>[
  // Soft night: solid layers a shade apart, lifted by soft shadows.
  Skin(
    id: 'bezel',
    name: 'Night',
    shell: Color(0xFF1C1F25),
    smoke: Color(0xFF1C1F25),
    raised: Color(0xFF2B2F37),
    hover: Color(0xFF353A43),
    key: Color(0xFF343944),
    well: Color(0xFF262A31),
    line: Color(0x17FFFFFF),
    text: Color(0xFFF5F3EF),
    dim: Color(0xFFAEB3BD),
    faint: Color(0xFF6B7180),
    veil: Color(0x1AFFFFFF),
    cell: Color(0xFF262A31),
    cellOut: Color(0xFF22252C),
    track: Color(0xFF3B404A),
    glass: (Color(0xFF1C1F25), Color(0xFF1C1F25)),
    glassEdge: Color(0x12FFFFFF),
    lip: Color(0x14FFFFFF),
    corner: 24,
  ),
  // Graphite: quiet greys for scanning many controls; tighter corners.
  Skin(
    id: 'graphite',
    name: 'Graphite',
    shell: Color(0xFF18191D),
    smoke: Color(0xFF1E2025),
    raised: Color(0xFF26282E),
    hover: Color(0xFF30333A),
    key: Color(0xFF2E3138),
    well: Color(0xFF151619),
    line: Color(0x1AFFFFFF),
    text: Color(0xFFECEDEF),
    dim: Color(0xFFA3A7B0),
    faint: Color(0xFF6C707A),
    veil: Color(0x14FFFFFF),
    cell: Color(0xFF222429),
    cellOut: Color(0xFF1C1E22),
    track: Color(0xFF34373E),
    glass: (Color(0xFF18191D), Color(0xFF18191D)),
    glassEdge: Color(0x14FFFFFF),
    lip: Color(0x10FFFFFF),
    corner: 16,
  ),
  // Terminal: deep navy, monospaced words, coral for what needs you.
  Skin(
    id: 'terminal',
    name: 'Terminal',
    shell: Color(0xFF11141C),
    smoke: Color(0xFF161A25),
    raised: Color(0xFF1E2331),
    hover: Color(0xFF273046),
    key: Color(0xFF232A3B),
    well: Color(0xFF0D1017),
    line: Color(0x1F8CA3FF),
    text: Color(0xFFE6EAF2),
    dim: Color(0xFF9AA4B8),
    faint: Color(0xFF5F6A80),
    veil: Color(0x1A8CA3FF),
    cell: Color(0xFF1A1F2C),
    cellOut: Color(0xFF141823),
    track: Color(0xFF2A3246),
    glass: (Color(0xFF11141C), Color(0xFF11141C)),
    glassEdge: Color(0x1F8CA3FF),
    lip: Color(0x148CA3FF),
    danger: Color(0xFFFF7A59),
    corner: 10,
    face: 'Cascadia Mono',
  ),
  // Soft day: the same layers in daylight.
  Skin(
    id: 'day',
    name: 'Day',
    dark: false,
    shell: Color(0xFFFFFFFF),
    smoke: Color(0xFFFFFFFF),
    raised: Color(0xFFF1F3F7),
    hover: Color(0xFFE6E9EF),
    key: Color(0xFFECEFF3),
    well: Color(0xFFF6F7F9),
    line: Color(0x14000000),
    text: Color(0xFF1D2027),
    dim: Color(0xFF5B6170),
    faint: Color(0xFF9AA0AA),
    veil: Color(0x0F000000),
    cell: Color(0xFFF6F7F9),
    cellOut: Color(0xFFECEEF2),
    track: Color(0xFFDFE3EA),
    glass: (Color(0xFFFFFFFF), Color(0xFFFFFFFF)),
    glassEdge: Color(0x14000000),
    lip: Color(0x14000000),
    danger: Color(0xFFC62D22),
    dangerInk: Color(0xFFFFF4F2),
    calm: Color(0xFF0F7A68),
    corner: 24,
  ),
  // Warm studio: cream and warm grey ink, calm for notes and planning.
  Skin(
    id: 'warm',
    name: 'Warm studio',
    dark: false,
    shell: Color(0xFFF6F5F2),
    smoke: Color(0xFFFBFAF7),
    raised: Color(0xFFEBE8E0),
    hover: Color(0xFFE1DDD2),
    key: Color(0xFFE4E0D6),
    well: Color(0xFFFFFFFF),
    line: Color(0x1F2A2924),
    text: Color(0xFF2A2924),
    dim: Color(0xFF5E5B52),
    faint: Color(0xFF918D82),
    veil: Color(0x122A2924),
    cell: Color(0xFFFFFFFF),
    cellOut: Color(0xFFEFECE5),
    track: Color(0xFFD6D1C5),
    glass: (Color(0xFFFFFFFF), Color(0xFFF3F1EC)),
    glassEdge: Color(0x1F2A2924),
    lip: Color(0x142A2924),
    danger: Color(0xFFB3261B),
    dangerInk: Color(0xFFFFF4F2),
    calm: Color(0xFF116B5C),
    corner: 22,
  ),
];

double _lum(Color c) => c.computeLuminance();

double contrast(Color a, Color b) {
  final x = _lum(a), y = _lum(b);
  return (max(x, y) + .05) / (min(x, y) + .05);
}

/// The accent, darkened on light skins and lifted on dark ones until it can
/// be read on them.
Color readable(Color accent, Skin s) {
  var c = accent;
  // On a dark skin a deep accent is lifted until it stands out from the panel.
  if (s.dark) {
    bool inked(Color c) =>
        contrast(const Color(0xFFFFFFFF), c) >= 4.5 ||
        contrast(const Color(0xFF1C0F02), c) >= 4.5;
    for (
      var k = 0;
      k < 30 && (contrast(c, s.smoke.withAlpha(255)) < 3.1 || !inked(c));
      k++
    ) {
      c = Color.lerp(c, const Color(0xFFFFFFFF), .06)!;
    }
    return c;
  }
  for (var k = 0; k < 24 && contrast(c, s.raised) < 4.6; k++) {
    c = Color.lerp(c, const Color(0xFF000000), .07)!;
  }
  return c;
}

/// Text that reads on a filled accent.
Color inkOn(Color fill) =>
    contrast(const Color(0xFF1C0F02), fill) >=
        contrast(const Color(0xFFFFFFFF), fill)
    ? const Color(0xFF1C0F02)
    : const Color(0xFFFFFFFF);
