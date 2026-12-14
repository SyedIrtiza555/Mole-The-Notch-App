import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart' show FTheme;
import 'finders.dart';
import 'package:notch_app/core/trace.dart';
import 'package:notch_app/core/ui.dart';

void main() {
  late List<Map<String, Object?>> got;
  setUp(() {
    got = [];
    Trace.on = true;
    Trace.sink = got.add;
  });
  tearDown(() {
    Trace.on = false;
    Trace.sink = null;
  });

  testWidgets('a pressed button and a view switch are recorded by name', (t) async {
    var pressed = 0;
    await t.pumpWidget(MaterialApp(
        builder: (context, c) => FTheme(data: T.forui, child: c!),
        home: Row(children: [
      IconBtn(I.plus, 'New note', () => pressed++),
      ViewSwitch(const [(I.grid, 'Grid'), (I.list, 'List')], 0, (_) {}),
    ])));
    await t.tap(findTip('New note'));
    await t.tap(findTip('List'));
    await t.pump(const Duration(milliseconds: 150)); // forui's press feedback
    expect(pressed, 1);
    expect([for (final e in got) e['l']], ['New note', 'List']);
    expect(got.first['k'], 'tap');
    expect(DateTime.parse(got.first['t']! as String).isUtc, isTrue);
  });

  test('off means nothing is recorded', () {
    Trace.on = false;
    Trace.tap('x');
    expect(got, isEmpty);
  });
}
