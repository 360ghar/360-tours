import 'package:flutter_test/flutter_test.dart';
import 'package:tours360/features/capture/domain/pivot_monitor.dart';

import 'support/pose_replay.dart';

/// Adds [n] good samples at [p], 30 per second, from [t0].
double _feed(PivotMonitor m, List<double> p, int n, {double t0 = 0}) {
  var t = t0;
  for (var i = 0; i < n; i++) {
    t = t0 + i / 30;
    m.add(t, p, trackingGood: true);
  }
  return t;
}

void main() {
  group('replay (5 mm jitter, then 3 cm and 5 cm drift)', () {
    final replay = PoseReplay.load(kPrecisePanFixturePath);
    final hold0 = replay.segmentsNamed('hold').first;
    final firstMove = replay.segmentsNamed('move').first;
    final drifts = replay.segmentsNamed('drift');

    test('jitter stays ok; 3 cm is warn; 5 cm is block', () {
      final m = PivotMonitor();
      var anchored = false;
      final states = <double, PivotState>{};
      for (final s in replay.samples) {
        m.add(s.t, s.p!, trackingGood: s.tracking == 'good');
        if (!anchored && s.t >= hold0.t1 - 1e-9) anchored = m.anchorNow();
        if (anchored) states[s.t] = m.state();
      }
      expect(anchored, isTrue);
      final beforeDrift = states.entries.where((e) => e.key < firstMove.t0);
      expect(beforeDrift, isNotEmpty);
      expect(beforeDrift.every((e) => e.value == PivotState.ok), isTrue);
      // The window is all plateau at the end of each drift segment.
      expect(states[drifts[0].t1], PivotState.warn);
      expect(states[drifts[1].t1], PivotState.block);
    });

    test('the offset at the end of a plateau is close to the drift', () {
      final m = PivotMonitor();
      for (final s in replay.samples) {
        m.add(s.t, s.p!, trackingGood: true);
        if (s.t == hold0.t1) expect(m.anchorNow(), isTrue);
        if (s.t == drifts[0].t1) {
          expect(m.offsetM(), closeTo(0.03, 0.002));
        }
        if (s.t == drifts[1].t1) {
          expect(m.offsetM(), closeTo(0.05, 0.002));
          final back = m.backDirection(horizontalOnly: true)!;
          expect(back[0], closeTo(-1, 0.05));
        }
      }
    });
  });

  test('fewer than 10 good samples: unknown, and anchorNow sets nothing', () {
    final m = PivotMonitor();
    _feed(m, const [0, 0, 0], 9);
    expect(m.anchorNow(), isFalse);
    expect(m.anchor, isNull);
    expect(m.state(), PivotState.unknown);
    m.add(9 / 30, const [0, 0, 0], trackingGood: true);
    expect(m.anchorNow(), isTrue);
    expect(m.state(), PivotState.ok);
  });

  test('samples without good tracking do not count', () {
    final m = PivotMonitor()..anchor = [0, 0, 0];
    for (var i = 0; i < 30; i++) {
      m.add(i / 30, const [0.1, 0, 0], trackingGood: false);
    }
    expect(m.state(), PivotState.unknown);
    expect(m.offsetM(), isNull);
  });

  test('samples older than 1.5 s leave the window', () {
    final m = PivotMonitor()..anchor = [0, 0, 0];
    final t = _feed(m, const [0.1, 0, 0], 30);
    expect(m.state(), PivotState.block);
    _feed(m, const [0, 0, 0], 46, t0: t + 1 / 30);
    expect(m.state(), PivotState.ok);
    // A long tracking loss empties the window.
    m.add(t + 5, const [0, 0, 0], trackingGood: false);
    expect(m.state(), PivotState.unknown);
  });

  test('thresholds: ok ≤ 2 cm < warn ≤ 4 cm < block', () {
    PivotState at(double x) {
      final m = PivotMonitor()..anchor = [0, 0, 0];
      _feed(m, [x, 0, 0], 12);
      return m.state();
    }

    expect(at(0.0199), PivotState.ok);
    expect(at(0.0201), PivotState.warn);
    expect(at(0.0399), PivotState.warn);
    expect(at(0.0401), PivotState.block);
  });

  test('nadir: only the horizontal part counts', () {
    final m = PivotMonitor()..anchor = [0, 1.4, 0];
    _feed(m, const [0.01, 1.32, 0], 12);
    expect(m.state(), PivotState.block);
    expect(m.state(horizontalOnly: true), PivotState.ok);
    expect(m.offsetM(horizontalOnly: true), closeTo(0.01, 1e-9));
    final back = m.backDirection(horizontalOnly: true)!;
    expect(back, [closeTo(-1, 1e-9), 0, closeTo(0, 1e-9)]);
  });

  test('clearWindow keeps the anchor', () {
    final m = PivotMonitor();
    _feed(m, const [0.2, 0, 0.1], 12);
    expect(m.anchorNow(), isTrue);
    m.clearWindow();
    expect(m.anchor, [closeTo(0.2, 1e-9), 0, closeTo(0.1, 1e-9)]);
    expect(m.state(), PivotState.unknown);
  });
}
