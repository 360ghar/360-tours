import 'dart:math';

/// Runs [check] with [cases] seeds. A failure prints its seed, so the same
/// input can be built again with `Random(seed)`.
void forSeeds(int cases, void Function(Random random) check) {
  for (var seed = 0; seed < cases; seed++) {
    try {
      check(Random(seed));
    } on Object {
      // ignore: avoid_print
      print('Failed with seed $seed');
      rethrow;
    }
  }
}

extension Pick on Random {
  T pick<T>(List<T> values) => values[nextInt(values.length)];

  double between(double low, double high) => low + nextDouble() * (high - low);
}
