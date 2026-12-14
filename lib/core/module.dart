import 'package:flutter/widgets.dart';

/// A feature that holds nothing while disabled.
abstract class NotchModule extends ChangeNotifier {
  String get id;
  bool _enabled = false;
  bool get enabled => _enabled;

  @mustCallSuper
  Future<void> enable() async => _enabled = true;

  @mustCallSuper
  Future<void> disable() async => _enabled = false;

  void onEvent(String name, Map<dynamic, dynamic> data) {}
}
