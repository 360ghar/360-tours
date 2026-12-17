import 'pivot_monitor.dart';

/// Why the auto-shutter does not fire now. The UI maps each value to a
/// prompt.
enum ShutterBlock {
  none,

  /// Aim error above the limit, or no pose yet.
  aim,

  /// Angular rate at or above the limit, or not enough poses to know it.
  moving,

  /// Pivot state `block` (Precise only).
  pivot,

  /// Tracking `unavailable`.
  tracking,

  /// A shot is in flight.
  busy,

  /// The step-back prompt before the nadir shot is open.
  stepBack,
}

/// One pose update's inputs to the auto-shutter.
class ShutterInputs {
  const ShutterInputs({
    required this.aimErrorDeg,
    required this.rateRadS,
    required this.pivot,
    required this.tracking,
    this.busy = false,
    this.stepBackPending = false,
  });

  /// Null before the first pose: blocks with [ShutterBlock.aim].
  final double? aimErrorDeg;

  /// Null while the rate is unknown: blocks with [ShutterBlock.moving].
  final double? rateRadS;

  /// Only [PivotState.block] blocks; `unknown` does not.
  final PivotState pivot;

  /// Plugin tracking text (`good`, `limited`, `unavailable`). `limited`
  /// does not block. Any other text counts as `unavailable`, as in
  /// `frameFromMsg`.
  final String tracking;
  final bool busy;
  final bool stepBackPending;
}

/// The default aim limit of [AutoShutter], degrees. The UI shows the hold
/// ring within it.
const double kMaxAimErrorDeg = 3;

/// Auto-shutter (ExecPlan `ws1-m1-1-capture-ux.md`, Decision Log "aim
/// error"): fires when aim ≤ [maxAimErrorDeg], rate < [maxRateRadS], pivot
/// not `block`, tracking not `unavailable`, no shot in flight and no
/// step-back prompt, on [holdSamples] consecutive pose updates. It fires
/// once, then stays quiet until [rearm] (the next target).
class AutoShutter {
  AutoShutter({
    this.maxAimErrorDeg = kMaxAimErrorDeg,
    this.maxRateRadS = 0.1,
    this.holdSamples = 2,
  });

  final double maxAimErrorDeg;
  final double maxRateRadS;
  final int holdSamples;

  int _clearRun = 0;
  bool _fired = false;

  /// True after a fire, until [rearm].
  bool get fired => _fired;

  /// The first reason that blocks a shot, in this order: busy, step-back,
  /// tracking, pivot, aim, moving. [ShutterBlock.none] when nothing blocks.
  /// Stateless; the manual shutter uses it too (it ignores aim and moving).
  ShutterBlock block(ShutterInputs i) {
    if (i.busy) return ShutterBlock.busy;
    if (i.stepBackPending) return ShutterBlock.stepBack;
    if (i.tracking != 'good' && i.tracking != 'limited') {
      return ShutterBlock.tracking;
    }
    if (i.pivot == PivotState.block) return ShutterBlock.pivot;
    final aim = i.aimErrorDeg;
    if (aim == null || aim > maxAimErrorDeg) return ShutterBlock.aim;
    final rate = i.rateRadS;
    if (rate == null || rate >= maxRateRadS) return ShutterBlock.moving;
    return ShutterBlock.none;
  }

  /// Call once per pose update. True exactly once per target: on the
  /// [holdSamples]-th consecutive update with no block.
  bool shouldFire(ShutterInputs i) {
    if (block(i) != ShutterBlock.none) {
      _clearRun = 0;
      return false;
    }
    if (_fired) return false;
    _clearRun++;
    if (_clearRun < holdSamples) return false;
    _fired = true;
    _clearRun = 0;
    return true;
  }

  /// Arms the shutter for the next target (after a shot or a target
  /// change).
  void rearm() {
    _fired = false;
    _clearRun = 0;
  }
}
