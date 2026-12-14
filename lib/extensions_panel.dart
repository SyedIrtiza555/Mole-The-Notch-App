import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import 'core/app.dart';
import 'core/ui.dart';
import 'modules/extensions.dart';

class ExtensionsPanel extends StatefulWidget {
  const ExtensionsPanel(this.app, {super.key});
  final App app;

  @override
  State<ExtensionsPanel> createState() => _ExtensionsPanelState();
}

class _ExtensionsPanelState extends State<ExtensionsPanel> {
  final _find = TextEditingController();
  bool _finding = false;
  String _note = '';

  App get app => widget.app;

  @override
  void initState() {
    super.initState();
    unawaited(app.extensions.reload());
  }

  @override
  void dispose() {
    _find.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    final l = await app.shelf.sys.pickFiles(
        'Add an extension', 'Notch packs', '*.json');
    if (l.isEmpty) return;
    final e = await app.extensions.add(l.first);
    if (mounted) setState(() => _note = e);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([app.extensions, app.configChanged]),
        builder: (context, _) {
          final q = _find.text.trim().toLowerCase();
          final list = [
            for (final p in app.extensions.packs)
              if (p.name.toLowerCase().contains(q)) p,
          ];
          return Column(children: [
            Head(_finding ? '' : 'Extensions', actions: [
              if (_finding)
                SizedBox(
                    width: 300,
                    child: Field(_find, 'Find an extension',
                        autofocus: true, onChanged: (_) => setState(() {}))),
              IconBtn(_finding ? I.x : I.search,
                  _finding ? 'Stop searching' : 'Search extensions',
                  () => setState(() {
                        _finding = !_finding;
                        _find.clear();
                      })),
              IconBtn(I.dir, 'Open extensions folder', () {
                app.extensions.dir.createSync(recursive: true);
                app.pill.collapse();
                app.bridge.open(app.extensions.dir.path);
              }),
              IconBtn(I.plus, 'Add extension', () => unawaited(_add()),
                  fill: T.accent, color: T.ink),
            ]),
            if (_note.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(children: [
                  Ic(I.warn, size: 16, color: T.danger),
                  const SizedBox(width: 8),
                  Expanded(
                      child: Text(_note,
                          style: T.small.copyWith(color: T.danger))),
                ]),
              ),
            Expanded(
              child: list.isEmpty
                  ? const Empty('No extension matches.')
                  : SingleChildScrollView(
                      child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            for (var c = 0; c < 3; c++) ...[
                              if (c > 0) const SizedBox(width: 12),
                              Expanded(
                                child: Column(children: [
                                  for (var i = c; i < list.length; i += 3)
                                    Padding(
                                      padding:
                                          const EdgeInsets.only(bottom: 12),
                                      child: _card(
                                          list[i], const [150.0, 112.0, 130.0][(i + c) % 3]),
                                    ),
                                ]),
                              ),
                            ],
                          ]),
                    ),
            ),
          ]);
        },
      );

  Widget _card(Pack p, double height) {
    final on = app.config.extensions.contains(p.id);
    final broken = p.error.isNotEmpty;
    return Container(
      decoration: BoxDecoration(
          color: T.raised,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
              color: broken ? const Color(0xFFA8483F) : Colors.transparent,
              width: 2)),
      clipBehavior: Clip.antiAlias,
      child: Column(children: [
        SizedBox(
          height: height,
          width: double.infinity,
          child: Stack(children: [
            Positioned.fill(
                child: CustomPaint(
                    painter: PackArt(p.art, broken: broken, off: !on))),
            if (p.opensPages || p.pastes)
              Positioned(
                left: 8,
                top: 8,
                child: Row(children: [
                  if (p.opensPages) _badge(I.globe, 'Opens web pages'),
                  if (p.pastes) _badge(I.clip, 'Pastes or copies text'),
                ]),
              ),
            if (broken)
              Positioned(
                left: 10,
                right: 10,
                bottom: 10,
                child: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                      color: T.shell, borderRadius: BorderRadius.circular(10)),
                  child: Text(p.error,
                      style: T.small.copyWith(color: T.text), maxLines: 3),
                ),
              ),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
          child: Row(children: [
            if (broken) ...[
              Ic(I.warn, size: 18, color: T.danger),
              const SizedBox(width: 8),
            ],
            Expanded(
                child: Text(p.name,
                    style: T.strong,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis)),
            broken
                ? IconBtn(I.open, 'Open file to fix', () {
                    app.pill.collapse();
                    app.bridge.open(p.file);
                  }, bare: true)
                : Sw(
                    p.name,
                    on,
                    (v) => app.editConfig((c) => v
                        ? c.extensions.add(p.id)
                        : c.extensions.remove(p.id))),
          ]),
        ),
      ]),
    );
  }

  Widget _badge(IcData icon, String label) => Tip(
        message: label,
        child: Container(
          width: 26,
          height: 26,
          margin: const EdgeInsets.only(right: 6),
          alignment: Alignment.center,
          decoration:
              BoxDecoration(color: T.shell, shape: BoxShape.circle),
          child: Ic(icon, size: 14),
        ),
      );
}

/// A small picture per pack, drawn rather than shipped as a file.
class PackArt extends CustomPainter {
  const PackArt(this.art, {this.broken = false, this.off = false});
  final String art;
  final bool broken, off;

  @override
  void paint(Canvas canvas, Size s) {
    Color c(int v) {
      final k = Color(v);
      if (!off && !broken) return k;
      final g = k.computeLuminance();
      return Color.lerp(const Color(0xFF2B2F38), const Color(0xFF9A9DA5), g)!;
    }

    Paint fill(int v) => Paint()..color = c(v);
    Paint line(int v, double w) => Paint()
      ..color = c(v)
      ..style = PaintingStyle.stroke
      ..strokeWidth = w
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final r = Offset.zero & s;
    Offset at(double x, double y) => Offset(x * s.width, y * s.height);
    switch (broken ? 'plain' : art) {
      case 'links':
        canvas.drawRect(r, fill(0xFF17324F));
        final p = [at(.18, .7), at(.44, .38), at(.72, .6), at(.9, .28), at(.44, .86), at(.6, .88)];
        final l = line(0xFF6DB8FF, 2.5);
        for (final (a, b) in [(0, 1), (1, 2), (2, 3), (1, 4), (2, 5)]) {
          canvas.drawLine(p[a], p[b], l);
        }
        for (final (i, o) in p.indexed) {
          canvas.drawCircle(o, const [8.0, 12.0, 9.0, 7.0, 7.0, 6.0][i], fill(0xFFF5F3EF));
        }
      case 'writing':
        canvas.drawRect(r, fill(0xFFF1EEE8));
        for (final y in [.4, .68]) {
          final path = Path()..moveTo(s.width * .25, s.height * y);
          for (var i = 0; i < (y < .5 ? 4 : 2); i++) {
            path.relativeQuadraticBezierTo(s.width * .04, -s.height * .22, s.width * .08, 0);
            path.relativeQuadraticBezierTo(s.width * .03, s.height * .16, s.width * .06, -s.height * .02);
          }
          canvas.drawPath(path, line(0xFF17181B, 3));
        }
        canvas.drawPath(
            Path()..addPolygon([at(.88, .18), at(.93, .24), at(.78, .78), at(.72, .84), at(.74, .7)], true),
            fill(0xFFD46A2C));
      case 'colour':
        for (final (x, y, w, h, v) in [
          (0.0, 0.0, .34, .6, 0xFFFF9F45), (0.0, .6, .34, .4, 0xFFC7652A),
          (.34, 0.0, .38, .36, 0xFF2F7AA6), (.34, .36, .38, .64, 0xFF6FD6B4),
          (.72, 0.0, .28, .68, 0xFFFF8FB3), (.72, .68, .28, .32, 0xFFF5F3EF),
        ]) {
          canvas.drawRect(
              Rect.fromLTWH(x * s.width, y * s.height, w * s.width + 1, h * s.height + 1),
              fill(v));
        }
      case 'cards':
        canvas.drawRect(r, fill(0xFF17463C));
        for (final (a, v) in [(.12, 0xFF2F7A63), (-.1, 0xFF3F9A7E), (0.0, 0xFFF5F3EF)]) {
          canvas.save();
          canvas.translate(s.width / 2, s.height / 2);
          canvas.rotate(a);
          canvas.drawRect(Rect.fromCenter(center: Offset.zero, width: 78, height: 78), fill(v));
          canvas.restore();
        }
        for (var i = 0; i < 3; i++) {
          canvas.drawLine(Offset(s.width / 2 - 24, s.height / 2 - 18 + i * 18),
              Offset(s.width / 2 + (i == 2 ? 8 : 24), s.height / 2 - 18 + i * 18), line(0xFF17463C, 3));
        }
      case 'clock':
        canvas.drawRect(r, fill(0xFF3A3D45));
        final o = s.center(Offset.zero), rad = min(s.width, s.height) * .44;
        canvas.drawCircle(o, rad, fill(0xFFB9BCC4));
        for (var i = 0; i < 12; i++) {
          final d = Offset(cos(i * pi / 6), sin(i * pi / 6));
          canvas.drawLine(o + d * rad * .84, o + d * rad * .93, line(0xFF17181B, 2));
        }
        canvas.drawLine(o, o + Offset(0, -rad * .6), line(0xFF17181B, 4));
        canvas.drawLine(o, o + Offset(rad * .42, rad * .28), line(0xFF17181B, 4));
      default:
        canvas.drawRect(r, fill(0xFF2B2F38));
        for (final (x, y, a) in [(.34, .4, 0.0), (.7, .36, .3), (.52, .8, -.1)]) {
          canvas.save();
          canvas.translate(x * s.width, y * s.height);
          canvas.rotate(a);
          canvas.drawRect(Rect.fromCenter(center: Offset.zero, width: 44, height: 44), fill(0xFF4A4F5C));
          canvas.restore();
        }
    }
  }

  @override
  bool shouldRepaint(PackArt o) =>
      o.art != art || o.off != off || o.broken != broken;
}
