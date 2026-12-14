import 'package:flutter/material.dart';

/// One heading of a note, for the outline and the mind map.
typedef Heading = ({int level, String title, int at});

/// What a note holds that other parts need: headings, `[[links]]`, `#tags`.
/// The text itself stays the only truth; this is read from it every time.
({List<Heading> headings, Set<String> links, Set<String> tags}) parseMd(
    String text) {
  final headings = <Heading>[];
  var at = 0, fence = false;
  for (final line in text.split('\n')) {
    if (line.startsWith('```')) fence = !fence;
    final m = fence ? null : RegExp(r'^(#{1,6}) +(.+)$').firstMatch(line);
    if (m != null) {
      headings.add((level: m[1]!.length, title: m[2]!.trim(), at: at));
    }
    at += line.length + 1;
  }
  return (
    headings: headings,
    links: {
      for (final m in RegExp(r'\[\[([^\]|#]+)(?:[#|][^\]]*)?\]\]').allMatches(text))
        m[1]!.trim(),
    },
    tags: {
      for (final m in RegExp(r'(?:^|\s)#([\p{L}\d_/-]+)', unicode: true)
          .allMatches(text))
        if (!RegExp(r'^\d+$').hasMatch(m[1]!)) m[1]!,
    },
  );
}

/// How marks look: hidden on lines the caret is not on, dim where it is.
enum MdView { live, source, read }

/// A text controller that draws Markdown as it is typed. Marks (`**`, `#`,
/// `==`) are never removed from the text, only drawn tiny and clear away from
/// the caret's line, so every offset stays true to the file.
class MdController extends TextEditingController {
  MdController({super.text});

  MdView view = MdView.live;

  /// Colours, set by the window from its skin.
  Color accent = const Color(0xFF2563EB), dim = const Color(0xFF8A8C93);

  static final _inline = RegExp(
      r'(\*\*)(.+?)(\*\*)|(==)(.+?)(==)|(~~)(.+?)(~~)|(`)([^`]+)(`)|(\[\[)([^\]]+)(\]\])|(?<![\w*])(\*)([^*\s][^*]*?)(\*)(?!\*)|(?:^|(?<=\s))(#[\p{L}\d_/-]+)',
      unicode: true);

  @override
  TextSpan buildTextSpan(
      {required BuildContext context, TextStyle? style, required bool withComposing}) {
    final base = style ?? const TextStyle();
    final hide = base.copyWith(fontSize: .1, color: Colors.transparent, letterSpacing: 0);
    final faint = base.copyWith(color: dim);
    final caret = selection.isValid ? selection.start : -1;
    final out = <InlineSpan>[];
    var at = 0;
    final lines = text.split('\n');
    for (var n = 0; n < lines.length; n++) {
      final line = lines[n];
      final here = view == MdView.source ||
          (view == MdView.live && caret >= at && caret <= at + line.length);
      final mark = here ? faint : hide;
      out.add(_line(line, base, mark, here));
      if (n < lines.length - 1) out.add(TextSpan(text: '\n', style: base));
      at += line.length + 1;
    }
    return TextSpan(style: base, children: out);
  }

  InlineSpan _line(String line, TextStyle base, TextStyle mark, bool here) {
    final parts = <InlineSpan>[];
    var body = line;
    var style = base;
    final h = RegExp(r'^(#{1,6} )').firstMatch(line);
    final task = RegExp(r'^(\s*[-*] \[([ xX])\] )').firstMatch(line);
    final quote = RegExp(r'^(> ?)').firstMatch(line);
    if (h != null) {
      final level = h[1]!.length - 1;
      style = base.copyWith(
          fontSize: (base.fontSize ?? 15) * const [1.9, 1.5, 1.25, 1.1, 1, 1][level - 1],
          fontWeight: FontWeight.w600,
          height: 1.35);
      parts.add(TextSpan(text: h[1], style: mark.copyWith(fontSize: here ? style.fontSize : .1)));
      body = line.substring(h[1]!.length);
    } else if (task != null) {
      final done = task[2] != ' ';
      final lead = task[1]!;
      final box = lead.indexOf('[');
      if (here) {
        parts.add(TextSpan(text: lead, style: mark.copyWith(fontSize: base.fontSize)));
      } else {
        // Away from the caret the box is drawn from its own character: a filled
        // square when ticked, an outline-grey one when not.
        parts
          ..add(TextSpan(text: lead.substring(0, box + 1), style: mark))
          ..add(TextSpan(
              text: lead.substring(box + 1, box + 2),
              style: base.copyWith(
                  fontFamily: 'Consolas',
                  color: done ? Colors.white : Colors.transparent,
                  backgroundColor: done ? accent : dim.withValues(alpha: .35),
                  fontWeight: FontWeight.w700)))
          ..add(TextSpan(text: lead.substring(box + 2, box + 3), style: mark))
          ..add(TextSpan(text: lead.substring(box + 3), style: base));
      }
      body = line.substring(lead.length);
      if (done) style = base.copyWith(color: dim, decoration: TextDecoration.lineThrough);
    } else if (quote != null) {
      parts.add(TextSpan(text: quote[1], style: base.copyWith(color: accent, fontWeight: FontWeight.w700)));
      body = line.substring(quote[1]!.length);
      style = base.copyWith(color: dim, fontStyle: FontStyle.italic);
    } else if (line.startsWith('```')) {
      return TextSpan(text: line, style: here ? mark.copyWith(fontSize: base.fontSize) : base.copyWith(color: dim, fontFamily: 'Consolas'));
    }
    var i = 0;
    for (final m in _inline.allMatches(body)) {
      if (m.start > i) parts.add(TextSpan(text: body.substring(i, m.start), style: style));
      i = m.end;
      if (m[19] != null) {
        parts.add(TextSpan(text: m[19], style: style.copyWith(color: accent)));
        continue;
      }
      // Groups come in threes: opening mark, content, closing mark.
      final k = const [1, 4, 7, 10, 13, 16].firstWhere((k) => m[k] != null);
      final s = switch (k) {
        1 => style.copyWith(fontWeight: FontWeight.w700),
        4 => style.copyWith(backgroundColor: accent.withValues(alpha: .28)),
        7 => style.copyWith(decoration: TextDecoration.lineThrough),
        10 => style.copyWith(
            fontFamily: 'Consolas', backgroundColor: dim.withValues(alpha: .16)),
        13 => style.copyWith(
            color: accent,
            decoration: TextDecoration.underline,
            decorationColor: accent.withValues(alpha: .5)),
        _ => style.copyWith(fontStyle: FontStyle.italic),
      };
      parts
        ..add(TextSpan(text: m[k], style: mark))
        ..add(TextSpan(text: m[k + 1], style: s))
        ..add(TextSpan(text: m[k + 2], style: mark));
    }
    if (i < body.length) parts.add(TextSpan(text: body.substring(i), style: style));
    return TextSpan(children: parts);
  }

  /// Wraps the selection in [mark], or takes it away when it is already there.
  void wrap(String mark, [String? end]) {
    end ??= mark;
    final s = selection;
    if (!s.isValid) return;
    final t = text;
    final a = s.start, b = s.end;
    final before = a >= mark.length && t.substring(a - mark.length, a) == mark;
    final after = b + end.length <= t.length && t.substring(b, b + end.length) == end;
    if (before && after) {
      value = TextEditingValue(
          text: t.replaceRange(b, b + end.length, '').replaceRange(a - mark.length, a, ''),
          selection: TextSelection(baseOffset: a - mark.length, extentOffset: b - mark.length));
    } else {
      value = TextEditingValue(
          text: t.replaceRange(b, b, end).replaceRange(a, a, mark),
          selection: TextSelection(baseOffset: a + mark.length, extentOffset: b + mark.length));
    }
  }

  /// Puts [prefix] at the start of every selected line, or takes it away.
  void prefixLines(String prefix) {
    final s = selection;
    if (!s.isValid) return;
    final t = text;
    final a = _lineStart(t, s.start);
    var b = t.indexOf('\n', s.end);
    if (b < 0) b = t.length;
    final lines = t.substring(a, b).split('\n');
    final all = lines.every((l) => l.startsWith(prefix));
    final next = [for (final l in lines) all ? l.substring(prefix.length) : '$prefix$l'].join('\n');
    value = TextEditingValue(
        text: t.replaceRange(a, b, next),
        selection: TextSelection(baseOffset: a, extentOffset: a + next.length));
  }

  /// Ticks or unticks the check item on the caret's line.
  void toggleTask() {
    final t = text;
    final c = selection.isValid ? selection.start : 0;
    final a = _lineStart(t, c);
    final m = RegExp(r'^(\s*[-*] \[)([ xX])\]').matchAsPrefix(t, a);
    if (m == null) return prefixLines('- [ ] ');
    final at = a + m[1]!.length;
    value = value.copyWith(
        text: t.replaceRange(at, at + 1, m[2] == ' ' ? 'x' : ' '));
  }

  static int _lineStart(String t, int i) =>
      i <= 0 ? 0 : t.lastIndexOf('\n', i - 1) + 1;
}
