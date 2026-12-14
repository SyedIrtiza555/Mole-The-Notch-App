import 'package:fake_async/fake_async.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notch_app/core/icons.dart';
import 'package:notch_app/core/pill.dart';

import 'fake_bridge.dart';

void main() {
  late FakeBridge bridge;
  late PillController pill;

  setUp(() {
    bridge = FakeBridge();
    pill = PillController(bridge);
  });
  tearDown(() => pill.dispose());

  test('rests collapsed and click-through', () {
    pill.settle();
    expect(pill.mode, PillMode.collapsed);
    expect(bridge.lastPill['clickThrough'], isTrue);
    expect(bridge.lastPill['focus'], isFalse);
  });

  test('hover peeks without focus, leaving collapses after a grace period', () {
    fakeAsync((t) {
      pill.hover(true);
      expect(pill.mode, PillMode.peek);
      expect(bridge.lastPill['clickThrough'], isFalse);
      expect(bridge.lastPill['focus'], isFalse);
      pill.hover(false);
      expect(pill.mode, PillMode.peek);
      t.elapse(const Duration(milliseconds: 500));
      expect(pill.mode, PillMode.collapsed);
    });
  });

  test('returning within the grace period keeps it open', () {
    fakeAsync((t) {
      pill.hover(true);
      pill.hover(false);
      t.elapse(const Duration(milliseconds: 100));
      pill.hover(true);
      t.elapse(const Duration(seconds: 2));
      expect(pill.mode, PillMode.peek);
    });
  });

  test('keyboard-opened panels take focus and ignore hover leaving', () {
    fakeAsync((t) {
      pill.open('launcher', focus: true);
      expect(bridge.lastPill['focus'], isTrue);
      pill.hover(false);
      t.elapse(const Duration(seconds: 2));
      expect(pill.mode, PillMode.expanded);
    });
  });

  test('mouse-opened panels never take focus', () {
    pill.hover(true);
    pill.open('home');
    expect(pill.mode, PillMode.expanded);
    expect(bridge.lastPill['focus'], isFalse);
  });

  test('switching panels keeps focus already held', () {
    pill.open('launcher', focus: true);
    pill.open('manual');
    expect(pill.focused, isTrue);
  });

  test('escape steps from a panel to home, then collapses', () {
    pill.open('settings', focus: true);
    pill.escape();
    expect(pill.mode, PillMode.expanded);
    expect(pill.panel, 'home');
    pill.escape();
    expect(pill.mode, PillMode.collapsed);
    expect(bridge.lastPill['focus'], isFalse);
  });

  test('escape on a hotkey card closes it straight away', () {
    pill.toggle('launcher');
    pill.escape();
    expect(pill.mode, PillMode.collapsed);
  });

  test('toggle closes the panel it opened', () {
    pill.toggle('clipboard');
    expect(pill.panel, 'clipboard');
    pill.toggle('clipboard');
    expect(pill.mode, PillMode.collapsed);
  });

  test('toast shows when collapsed and expires', () {
    fakeAsync((t) {
      pill.toast(const Toast('Volume', value: .5));
      expect(pill.mode, PillMode.toast);
      expect(bridge.lastPill['clickThrough'], isTrue);
      t.elapse(const Duration(seconds: 5));
      expect(pill.mode, PillMode.collapsed);
    });
  });

  test('toast never interrupts an open panel', () {
    pill.open('home');
    pill.toast(const Toast('Volume'));
    expect(pill.mode, PillMode.expanded);
  });

  test('repeated toasts extend instead of stacking', () {
    fakeAsync((t) {
      for (var i = 0; i < 10; i++) {
        pill.toast(Toast('Volume', value: i / 10));
        t.elapse(const Duration(milliseconds: 500));
      }
      expect(pill.mode, PillMode.toast);
      expect(pill.currentToast!.value, .9);
      t.elapse(const Duration(seconds: 5));
      expect(pill.mode, PillMode.collapsed);
    });
  });

  test('window region covers both sizes until the shrink settles', () {
    pill.open('home');
    final big = bridge.lastPill['w'] as double;
    pill.settle();
    pill.collapse();
    expect(bridge.lastPill['w'], big);
    pill.settle();
    expect(bridge.lastPill['w'], lessThan(big));
  });

  test('pill stays horizontally centred on the canvas', () {
    pill.open('home');
    final p = bridge.lastPill;
    expect((p['x'] as double) * 2 + (p['w'] as double), PillController.canvasW);
  });

  group('actionable', () {
    const coral = Toast('5% left', actionable: true, key: 'battery');

    test('stays until settled, through peeks and other toasts', () {
      fakeAsync((t) {
        pill.toast(coral);
        t.elapse(const Duration(minutes: 10));
        expect(pill.currentToast, coral);
        expect(bridge.lastPill['clickThrough'], isFalse);
        pill.toast(const Toast('Volume', value: .5));
        expect(pill.currentToast!.text, 'Volume');
        t.elapse(const Duration(seconds: 5));
        expect(pill.currentToast, coral);
        pill.open('home');
        pill.collapse();
        expect(pill.mode, PillMode.toast);
        pill.settleToast(coral);
        expect(pill.mode, PillMode.collapsed);
      });
    });

    test('waits behind an open panel', () {
      pill.open('home');
      pill.toast(coral);
      expect(pill.mode, PillMode.expanded);
      pill.collapse();
      expect(pill.currentToast, coral);
    });

    test('resting on it does not replace it with the peek bar', () {
      pill.toast(coral);
      pill.hover(true);
      expect(pill.mode, PillMode.toast);
    });

    test('the same key replaces, and the app can clear it', () {
      pill.toast(coral);
      pill.toast(const Toast('4% left', actionable: true, key: 'battery'));
      expect(pill.currentToast!.text, '4% left');
      pill.clearHeld('battery');
      expect(pill.mode, PillMode.collapsed);
    });
  });

  test('a toast with actions waits while the pointer rests on it', () {
    fakeAsync((t) {
      pill.toast(Toast('Zip saved',
          actions: [ToastAction(I.x, 'Undo', () {})]));
      pill.hover(true);
      t.elapse(const Duration(seconds: 20));
      expect(pill.mode, PillMode.toast);
      pill.hover(false);
      t.elapse(const Duration(seconds: 5));
      expect(pill.mode, PillMode.collapsed);
    });
  });

  List<Rect> parts() => [
        for (final p in bridge.lastPill['parts'] as List)
          Rect.fromLTWH(
              p[0] as double, p[1] as double, p[2] as double, p[3] as double),
      ];
  Offset gap() => Offset(PillController.canvasW / 2,
      pill.size.height + PillController.trayGap / 2);

  test('settled window leaves the gap above the tray to the desktop', () {
    pill.open('home');
    pill.settle();
    expect(parts().any((r) => r.contains(gap())), isFalse);
    for (final r in parts()) {
      expect(r.left >= 0 && r.right <= PillController.canvasW, isTrue);
      expect(r.bottom <= pill.canvasH, isTrue);
    }
  });

  test('while the pointer is on it, the window has room for tooltips', () {
    for (final open in [() => pill.hover(true), () => pill.open('home')]) {
      open();
      pill.settle();
      final r = parts().single;
      expect(r.contains(gap()), isTrue);
      expect(r, Rect.fromLTRB(0, 0, PillController.canvasW,
          pill.trayRect.bottom + PillController.tipRoom));
      // Hover is still judged by the island itself, not the band.
      expect(bridge.lastPill['w'], lessThan(PillController.canvasW));
    }
    pill.hover(false); // same shape for a moment, but trimmed at once
    expect(parts(), hasLength(greaterThan(1)));
  });
}
