import 'dart:math' as math;

/// How far the phone moved from the capture point (Precise mode only).
enum PivotState {
  /// Fewer than `minSamples` good positions in the window, or no anchor.
  /// Does not block the shutter.
  unknown,

  /// Offset at most `warnM`.
  ok,

  /// Offset above `warnM`, at most `blockM`.
  warn,

  /// Offset above `blockM`. Blocks the auto and manual shutter.
  block,
}

/// Pivot check (ExecPlan `ws1-m1-1-capture-ux.md`, Decision Log "pivot
/// check"). Samples are ARKit camera positions in metres with tracking
/// `good`; other samples only move the window end. The statistic is
/// `|mean(window) − anchor|` over the last [windowS] seconds.
///
/// The anchor (P0) is the window mean when the first frame is accepted
/// ([anchorNow]). With fewer than [minSamples] good positions [anchorNow]
/// sets nothing and returns false; the caller tries again at the next
/// accepted frame. A resumed session sets [anchor] directly.
class PivotMonitor {
  PivotMonitor({
    this.windowS = 1.5,
    this.warnM = 0.02,
    this.blockM = 0.04,
    this.minSamples = 10,
  });

  final double windowS;
  final double warnM;
  final double blockM;
  final int minSamples;

  /// P0 in metres, or null before the first successful [anchorNow].
  List<double>? anchor;

  final List<({double t, List<double> p})> _samples = [];
  double? _latestT;

  void add(double tS, List<double> positionM, {required bool trackingGood}) {
    if (_latestT != null && tS < _latestT!) _samples.clear();
    _latestT = tS;
    if (trackingGood) _samples.add((t: tS, p: List.of(positionM)));
    final from = tS - windowS - 1e-9;
    while (_samples.isNotEmpty && _samples.first.t < from) {
      _samples.removeAt(0);
    }
  }

  /// Mean of the window, or null with fewer than [minSamples] samples.
  List<double>? get windowMean {
    if (_samples.length < minSamples) return null;
    final sum = [0.0, 0.0, 0.0];
    for (final s in _samples) {
      for (var i = 0; i < 3; i++) {
        sum[i] += s.p[i];
      }
    }
    return [for (final v in sum) v / _samples.length];
  }

  /// Sets [anchor] to the window mean. Returns false (and changes nothing)
  /// when the window has fewer than [minSamples] samples.
  bool anchorNow() {
    final mean = windowMean;
    if (mean == null) return false;
    anchor = mean;
    return true;
  }

  /// Offset of the window mean from [anchor] in metres; null when the
  /// state is unknown. [horizontalOnly] ignores the vertical (y) part (the
  /// nadir shot, where the user steps back and may lower the phone).
  double? offsetM({bool horizontalOnly = false}) {
    final d = _delta(horizontalOnly);
    if (d == null) return null;
    return math.sqrt(d[0] * d[0] + d[1] * d[1] + d[2] * d[2]);
  }

  PivotState state({bool horizontalOnly = false}) {
    final offset = offsetM(horizontalOnly: horizontalOnly);
    if (offset == null) return PivotState.unknown;
    if (offset <= warnM) return PivotState.ok;
    if (offset <= blockM) return PivotState.warn;
    return PivotState.block;
  }

  /// Unit vector (world) from the window mean back to [anchor]; null when
  /// the state is unknown or the offset is zero.
  List<double>? backDirection({bool horizontalOnly = false}) {
    final d = _delta(horizontalOnly);
    if (d == null) return null;
    final n = math.sqrt(d[0] * d[0] + d[1] * d[1] + d[2] * d[2]);
    if (n == 0) return null;
    return [-d[0] / n, -d[1] / n, -d[2] / n];
  }

  /// Drops the window but keeps [anchor] (a new plugin session).
  void clearWindow() {
    _samples.clear();
    _latestT = null;
  }

  /// window mean − anchor.
  List<double>? _delta(bool horizontalOnly) {
    final a = anchor;
    final mean = windowMean;
    if (a == null || mean == null) return null;
    return [
      mean[0] - a[0],
      horizontalOnly ? 0.0 : mean[1] - a[1],
      mean[2] - a[2],
    ];
  }
}
