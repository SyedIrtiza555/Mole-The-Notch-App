import 'dart:math';

import 'package:flutter/material.dart';

import '../core/ui.dart';
import '../modules/planner_doc.dart';
import 'ctx.dart';
import 'parts.dart';

/// Tasks as bars along the days. Drag a bar to move it, its end to change how
/// long it lasts, and an unplanned task onto a day to give it one.
class TaskTimeline extends StatefulWidget {
  const TaskTimeline({super.key, required this.scope, required this.group});
  final Scope scope;
  final GroupBy group;

  @override
  State<TaskTimeline> createState() => _TaskTimelineState();
}

class _TaskTimelineState extends State<TaskTimeline> {
  static const _before = 21, _days = 180, rowH = 34.0, names = 190.0;
  double _w = 34;
  late final _across = ScrollController(initialScrollOffset: (_before - 3) * _w);
  final _gridKey = GlobalKey();

  @override
  void dispose() {
    _across.dispose();
    super.dispose();
  }

  void _zoom(double w) {
    final at = (_across.offset / _w);
    setState(() => _w = w);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_across.hasClients) _across.jumpTo(at * w);
    });
  }

  @override
  Widget build(BuildContext context) {
    final x = PlanScope.of(context);
    final first = x.today - _before;
    final groups = x.doc.rowsOf(widget.scope, x.today,
        group: widget.group, sort: SortBy.date);
    final rows = <(String?, Row2?)>[];
    final loose = <PlanItem>[];
    for (final g in groups) {
      final dated = [for (final r in g.rows) if (r.day != null) r];
      loose.addAll([for (final r in g.rows) if (r.day == null) r.item]);
      if (dated.isEmpty) continue;
      if (g.name.isNotEmpty) rows.add((g.name, null));
      rows.addAll([for (final r in dated) (null, r)]);
    }
    return Column(children: [
      Expanded(
        child: rows.isEmpty
            ? const Empty('Nothing here has a date yet.')
            : SingleChildScrollView(
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  SizedBox(
                    width: names,
                    child: Column(children: [
                      const SizedBox(height: 40),
                      for (final (name, r) in rows)
                        SizedBox(
                          height: rowH,
                          child: name != null
                              ? Align(
                                  alignment: Alignment.centerLeft,
                                  child: Text(name,
                                      style: T.small.copyWith(
                                          fontWeight: FontWeight.w600)))
                              : Row(children: [
                                  TickBox(r!.item, () => x.tick(r.item, r.day),
                                      size: 15),
                                  Expanded(
                                    child: InkWell(
                                      onTap: () => x.select(r.item, r.day),
                                      child: Text(
                                          '${r.item.emoji} ${r.item.title}'.trim(),
                                          style: T.body,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis),
                                    ),
                                  ),
                                ]),
                        ),
                    ]),
                  ),
                  Expanded(
                    child: SingleChildScrollView(
                      controller: _across,
                      scrollDirection: Axis.horizontal,
                      child: DragTarget<PlanItem>(
                        onAcceptWithDetails: (e) {
                          final b = _gridKey.currentContext!.findRenderObject()!
                              as RenderBox;
                          final d = first +
                              (b.globalToLocal(e.offset).dx / _w).floor();
                          x.setDay(e.data, d);
                        },
                        builder: (context, over, _) => SizedBox(
                          key: _gridKey,
                          width: _days * _w,
                          height: 40 + rows.length * rowH,
                          child: CustomPaint(
                            painter: _Grid(first, _w, x.today, T.line, T.accent,
                                over.isNotEmpty ? T.hover : T.cell, T.dim, T.faint),
                            child: Stack(children: [
                              for (final (n, (_, r)) in rows.indexed)
                                if (r != null)
                                  Positioned(
                                    left: (r.day! - first) * _w,
                                    top: 40 + n * rowH + 4,
                                    width: max(14, r.item.days * _w - 3),
                                    height: rowH - 8,
                                    child: _Bar(
                                        key: ValueKey('${r.item.id}${r.day}'),
                                        r,
                                        _w),
                                  ),
                            ]),
                          ),
                        ),
                      ),
                    ),
                  ),
                ]),
              ),
      ),
      const SizedBox(height: 6),
      Row(children: [
        Text('No date', style: T.small),
        const SizedBox(width: 10),
        Expanded(
          child: SizedBox(
            height: 40,
            child: ListView(scrollDirection: Axis.horizontal, children: [
              for (final i in loose)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: Draggable<PlanItem>(
                    data: i,
                    dragAnchorStrategy: pointerDragAnchorStrategy,
                    feedback: Material(
                        color: Colors.transparent, child: Btn(i.title, () {})),
                    child: Btn('${i.emoji} ${i.title}'.trim(), () => x.select(i)),
                  ),
                ),
            ]),
          ),
        ),
        IconBtn(I.target, 'Today',
            () => _across.jumpTo((_before - 3) * _w), bare: true),
        ViewSwitch(const [(I.d0, 'Days'), (I.d1, 'Weeks'), (I.d2, 'Months')],
            _w > 30 ? 0 : _w > 14 ? 1 : 2,
            (i) => _zoom(const [34.0, 20.0, 9.0][i])),
      ]),
    ]);
  }
}

class _Bar extends StatefulWidget {
  const _Bar(this.r, this.w, {super.key});
  final Row2 r;
  final double w;

  @override
  State<_Bar> createState() => _BarState();
}

class _BarState extends State<_Bar> {
  double _dx = 0, _grow = 0;

  @override
  Widget build(BuildContext context) {
    final x = PlanScope.of(context);
    final i = widget.r.item;
    final list = x.doc.listById(i.list);
    final c = list == null ? T.accent : hueColor(list.hue);
    final ro = x.doc.readOnly(i);
    return Transform.translate(
      offset: Offset(_dx, 0),
      child: Stack(clipBehavior: Clip.none, children: [
        Positioned.fill(
          right: -_grow,
          child: GestureDetector(
            supportedDevices: dragDevices,
            onTap: () => x.select(i, widget.r.day),
            onHorizontalDragUpdate:
                ro ? null : (e) => setState(() => _dx += e.delta.dx),
            onHorizontalDragEnd: ro
                ? null
                : (_) {
                    final d = (_dx / widget.w).round();
                    setState(() => _dx = 0);
                    if (d != 0) x.setDay(i, widget.r.day! + d);
                  },
            child: Tip(
              message: '${i.title}, ${shortDay(widget.r.day!)}'
                  '${i.days > 1 ? ' to ${shortDay(widget.r.day! + i.days - 1)}' : ''}',
              child: Container(
                decoration: BoxDecoration(
                    color: c.withValues(alpha: i.priority > 1 ? .95 : .7),
                    border: x.sel == i.id
                        ? Border.all(color: T.text, width: 2)
                        : null,
                    borderRadius: BorderRadius.circular(8)),
                padding: const EdgeInsets.symmetric(horizontal: 6),
                alignment: Alignment.centerLeft,
                child: Text(i.title,
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.clip,
                    style: T.small.copyWith(color: inkOn(c))),
              ),
            ),
          ),
        ),
        if (!ro && !i.timed)
          Positioned(
            right: -_grow - 2,
            top: 0,
            bottom: 0,
            width: 8,
            child: MouseRegion(
              cursor: SystemMouseCursors.resizeLeftRight,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                supportedDevices: dragDevices,
                onHorizontalDragUpdate: (e) =>
                    setState(() => _grow += e.delta.dx),
                onHorizontalDragEnd: (_) {
                  final d = (_grow / widget.w).round();
                  setState(() => _grow = 0);
                  if (d != 0) x.setOn(i, {'days': max(1, i.days + d)});
                },
              ),
            ),
          ),
      ]),
    );
  }
}

class _Grid extends CustomPainter {
  _Grid(this.first, this.w, this.today, this.line, this.accent, this.ground,
      this.ink, this.faint);
  final int first, today;
  final double w;
  final Color line, accent, ground, ink, faint;

  @override
  void paint(Canvas canvas, Size s) {
    canvas.drawRRect(
        RRect.fromRectAndRadius(
            Rect.fromLTWH(0, 38, s.width, s.height - 38),
            const Radius.circular(10)),
        Paint()..color = ground);
    final p = Paint()..color = line;
    final n = (s.width / w).floor();
    void text(String t, double x, double y, Color c) {
      final tp = TextPainter(
          text: TextSpan(text: t, style: T.digits(12, color: c)),
          textDirection: TextDirection.ltr)
        ..layout();
      tp.paint(canvas, Offset(x, y));
    }

    for (var k = 0; k < n; k++) {
      final d = first + k;
      final date = dateOf(d);
      final monday = date.weekday == 1;
      if (w > 14 && date.weekday > 5) {
        canvas.drawRect(Rect.fromLTWH(k * w, 38, w, s.height - 38),
            Paint()..color = line.withValues(alpha: line.a * .5));
      }
      if (w > 30 || monday || date.day == 1) {
        canvas.drawLine(Offset(k * w, 38), Offset(k * w, s.height), p);
      }
      if (date.day == 1 || k == 0) {
        text(monthNames[date.month - 1], k * w + 4, 2, ink);
      }
      if (w > 30 || (w > 14 && monday)) {
        text('${date.day}', k * w + 4, 20, d == today ? accent : faint);
      }
    }
    final tx = (today - first + .5) * w;
    canvas.drawLine(
        Offset(tx, 34),
        Offset(tx, s.height),
        Paint()
          ..color = accent
          ..strokeWidth = 2);
  }

  @override
  bool shouldRepaint(_Grid o) => true;
}
