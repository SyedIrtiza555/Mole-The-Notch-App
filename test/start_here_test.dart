import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notch_app/core/app.dart';
import 'package:notch_app/main.dart';
import 'package:notch_app/modules/planner_doc.dart';

import 'fake_bridge.dart';

void main() {
  late App app;
  setUp(() async {
    app = App(FakeBridge(), Directory.systemTemp.createTempSync('notch_guide'));
  });

  Future<void> home(WidgetTester t) async {
    t.view.physicalSize = const Size(780, 560);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.runAsync(() async {
      await app.notes.enable();
      await app.planner.enable();
      await app.widgets.enable();
    });
    await t.pumpWidget(NotchApp(app));
    app.pill.open('home');
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
  }

  Future<void> done(WidgetTester t) async {
    await t.pump(const Duration(milliseconds: 150)); // forui press feedback
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 6));
  }

  testWidgets('a new person sees the first step and its one button', (t) async {
    await home(t);
    expect(find.text('Step 1 of 3'), findsOneWidget);
    expect(find.text('Open apps'), findsOneWidget);
    expect(find.text('Write a note'), findsNothing); // one step at a time
    expect(t.takeException(), isNull);
    await done(t);
  });

  testWidgets('opening Apps and writing a note tick their steps', (t) async {
    await home(t);
    await t.tap(find.text('Open apps'));
    await t.pump();
    expect(app.pill.panel, 'more');
    app.notes.add('Milk');
    app.pill.open('home');
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
    expect(find.text('Step 3 of 3'), findsOneWidget);
    expect(find.text('Plan your day'), findsOneWidget);
    await done(t);
  });

  testWidgets('it leaves when all three are done, or when hidden', (t) async {
    await home(t);
    app.editConfig((c) => c.guide.add('hidden'));
    await t.pump();
    expect(find.textContaining('of 3'), findsNothing);
    app.editConfig((c) => c.guide.remove('hidden'));
    await t.pump();
    expect(find.textContaining('of 3'), findsOneWidget);
    app.editConfig((c) => c.guide.add('apps'));
    app.notes.add('Milk');
    app.planner.run({'op': 'put', 'item': PlanItem(id: 'p1', title: 'Call Sam').toJson()});
    await t.pump();
    expect(find.textContaining('of 3'), findsNothing);
    await done(t);
  });
}
