// Counts what each island view shows at once: controls (with a tooltip),
// words, and controls that are icon-only. Run: flutter test tool/clutter_test.dart
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notch_app/core/app.dart';
import 'package:notch_app/core/ui.dart';
import 'package:notch_app/main.dart';

import '../test/fake_bridge.dart';

void main() {
  for (final p in panels) {
    testWidgets('clutter ${p.id}', (t) async {
      final app = App(FakeBridge(), Directory.systemTemp.createTempSync('clutter'));
      t.view.physicalSize = const Size(780, 560);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(RepaintBoundary(child: ColoredBox(color: const Color(0xFF56708C), child: NotchApp(app))));
      app.pill.open(p.id);
      await t.pump();
      await t.pump(const Duration(milliseconds: 400));
      bool onScreen(Element e) {
        final r = t.getRect(find.byElementPredicate((x) => x == e));
        return r.width > 0 && r.top < 560 && r.bottom > 0;
      }
      final tips = find.byType(Tip).evaluate().where(onScreen).length;
      final words = find.byType(Text).evaluate().where(onScreen).length;
      // ignore: avoid_print
      print('CLUTTER ${p.id.padRight(11)} controls=$tips texts=$words');
      await expectLater(find.byType(RepaintBoundary).first, matchesGoldenFile('../build/renders/clutter_${p.id}.png'));
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 6));
    });
  }
}
