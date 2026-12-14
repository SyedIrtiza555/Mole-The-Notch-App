import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart' show FTheme;
import 'package:notch_app/core/ui.dart';

import 'finders.dart';

void main() {
  Future<void> head(WidgetTester t, int n, {double width = 716}) async {
    t.view.physicalSize = Size(width, 300);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(
      builder: (context, c) => FTheme(data: T.forui, child: c!),
      home: Scaffold(
        body: Head('Notes', actions: [
          for (var i = 0; i < n; i++)
            IconBtn(I.plus, 'Action number $i', () {}, word: 'Do $i'),
        ]),
      ),
    ));
  }

  testWidgets('header actions show their word', (t) async {
    await head(t, 2);
    expect(find.text('Do 0'), findsOneWidget);
    expect(find.text('Do 1'), findsOneWidget);
    expect(find.text('More'), findsNothing);
  });

  testWidgets('one main and five more show; the rest wait under More', (t) async {
    await head(t, 9, width: 2000);
    for (var i = 0; i < 6; i++) {
      expect(find.text('Do $i'), findsOneWidget);
    }
    expect(find.text('Do 6'), findsNothing);
    await t.tap(find.text('More'));
    await t.pumpAndSettle();
    for (var i = 6; i < 9; i++) {
      expect(find.text('Do $i'), findsOneWidget);
    }
    expect(t.takeException(), isNull);
  });

  testWidgets('a narrow header moves what does not fit to More, never overflows', (t) async {
    await head(t, 5, width: 520);
    expect(t.takeException(), isNull);
    expect(find.text('More'), findsOneWidget);
    expect(find.text('Do 4'), findsNothing);
    expect(findTip('Action number 0'), findsOneWidget);
  });
}
