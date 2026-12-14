import 'package:flutter_test/flutter_test.dart';
import 'package:notch_app/core/ui.dart';

/// A control by its tooltip text. Notch's tooltips are [Tip], drawn by forui,
/// so Flutter's own find.byTooltip does not see them.
Finder findTip(Object m) => find.byWidgetPredicate((w) =>
    w is Tip && (m is RegExp ? m.hasMatch(w.message) : w.message == m));
