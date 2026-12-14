import 'package:notch_app/core/bridge.dart';

class FakeBridge extends Bridge {
  final calls = <(String, Object?)>[];
  final replies = <String, Object?>{};

  @override
  Future<T?> call<T>(String method, [Object? args]) async {
    calls.add((method, args));
    return replies[method] as T?;
  }

  Iterable<Object?> argsOf(String method) =>
      calls.where((c) => c.$1 == method).map((c) => c.$2);

  Map<dynamic, dynamic> get lastPill => argsOf('setPill').last! as Map;
}
