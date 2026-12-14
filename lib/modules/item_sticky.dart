import 'notes_doc.dart' show doneBox, openBox;
import 'planner_doc.dart';

/// How a planner task or event reads on a desktop sticky:
///   ☐ 🎯 Title        (a tick box for tasks)
///   Due Fri 12 December · 15:00–16:00 · Room 4
///   notes…
/// The second line is display only.

const _eventMark = '📅 ';

/// The next day [i] shows on, from [today]; its own day when it does not
/// repeat. Null without a date.
int? _nextDay(PlanItem i, int today) {
  final d = i.day;
  if (d == null || !i.repeats || d >= today) return d;
  for (var k = today; k < today + 400; k++) {
    if (i.startsOn(k)) return k;
  }
  return d;
}

String itemStickyMeta(PlanItem i, int today) {
  final task = i.kind == PlanKind.task;
  final d = _nextDay(i, today);
  final s = i.start;
  return [
    if (d == null && task) 'No date',
    if (d != null) '${task ? 'Due ' : ''}${dayLabel(d)}',
    if (d != null && s != null)
      i.kind == PlanKind.event
          ? '${clock(s)}–${clock((s + i.len) % 1440)}'
          : clock(s),
    if (i.repeats) 'repeats',
    if (i.place.isNotEmpty) i.place,
  ].join(' · ');
}

String itemStickyText(PlanItem i, int today) {
  final task = i.kind == PlanKind.task;
  final done = i.repeats ? i.isDone(today) : i.closed;
  final head = task
      ? (done ? doneBox : openBox)
      : (i.emoji.isEmpty ? _eventMark : '');
  final title =
      '$head${i.emoji.isEmpty ? '' : '${i.emoji} '}'
      '${i.title.isEmpty ? 'Untitled' : i.title}';
  final meta = itemStickyMeta(i, today);
  return [title, if (meta.isNotEmpty) meta, if (i.desc.isNotEmpty) i.desc]
      .join('\n');
}

/// The title and notes typed on [i]'s sticky; the meta line is skipped.
({String title, String desc}) itemStickyEdit(
    PlanItem i, String text, int today) {
  final lines = text.split('\n');
  var t = lines.first;
  for (final p in [openBox, doneBox, _eventMark]) {
    if (t.startsWith(p)) t = t.substring(p.length);
  }
  if (i.emoji.isNotEmpty && t.startsWith(i.emoji)) {
    t = t.substring(i.emoji.length);
  }
  var rest = lines.skip(1).toList();
  if (rest.isNotEmpty && rest.first == itemStickyMeta(i, today)) {
    rest = rest.skip(1).toList();
  }
  return (title: t.trim(), desc: rest.join('\n'));
}
