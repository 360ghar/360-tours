import 'package:flutter_test/flutter_test.dart';
import 'package:tours360/features/capture/domain/arcore_gate.dart';

void main() {
  const sample = {'samples': 40, 'angle': 60.0, 'drift': .10, 'seconds': 3.0};
  test('empty allowlist, exact device and ten centimetre boundary', () {
    expect(ArCoreGate('').accepts('test:model', sample), isFalse);
    final gate = ArCoreGate(' Test:Model, other:device');
    expect(gate.accepts('test:model', sample), isTrue);
    expect(gate.accepts('test:model2', sample), isFalse);
    for (final change in [
      {'drift': .10001},
      {'drift': double.nan},
      {'angle': 10},
      {'samples': 2},
      {'seconds': 2.999},
      {'drift': -1},
    ]) {
      expect(gate.accepts('test:model', {...sample, ...change}), isFalse);
    }
  });
}
