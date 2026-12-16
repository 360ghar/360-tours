import AVFoundation

/// The 50 Hz antibanding snap (Decision Log of
/// `docs/exec-plans/active/ws1-m1-1-capture-ux.md`). Pure, so the rule is
/// easy to check.
///
/// iOS has no public antibanding frequency setting. Light from 50 Hz mains
/// flickers at 100 Hz, so an exposure of a whole multiple of 10 ms integrates
/// it evenly. The snap rounds the current duration to the nearest multiple of
/// 10 ms (at least 10 ms) and scales ISO to keep the brightness:
/// `ISO' = ISO · d / d'`. When `d'` is longer than the longest frame duration
/// of the format, it rounds down instead, so the frame rate does not drop.
enum AntibandingSnap {
  enum Outcome: Equatable {
    case snapped(durationMs: Int64, iso: Double)
    case skipped(String)
  }

  struct Limits {
    let minDurationS: Double
    let maxDurationS: Double
    /// `activeVideoMaxFrameDuration` in seconds, or nil when unknown.
    let maxFrameDurationS: Double?
    let minIso: Double
    let maxIso: Double
  }

  static func snap(durationS d: Double, iso: Double, limits: Limits) -> Outcome {
    guard d > 0, iso > 0 else { return .skipped("the current exposure is unknown") }
    let eps = 1e-9
    var steps = max(1, Int64((d / 0.010).rounded()))
    if let frame = limits.maxFrameDurationS, frame > 0, Double(steps) * 0.010 > frame + eps {
      steps = Int64((frame / 0.010 + eps).rounded(.down))
      if steps < 1 {
        return .skipped(String(format: "the frame duration %.1f ms is below 10 ms", frame * 1000))
      }
    }
    let snapped = Double(steps) * 0.010
    if snapped < limits.minDurationS - eps || snapped > limits.maxDurationS + eps {
      return .skipped(
        String(
          format: "%lld ms is outside the format range %.2f…%.0f ms", steps * 10,
          limits.minDurationS * 1000, limits.maxDurationS * 1000))
    }
    let newIso = iso * d / snapped
    if newIso < limits.minIso - eps || newIso > limits.maxIso + eps {
      return .skipped(
        String(
          format: "%lld ms needs ISO %.0f, outside the format range %.0f…%.0f", steps * 10,
          newIso, limits.minIso, limits.maxIso))
    }
    return .snapped(durationMs: steps * 10, iso: newIso)
  }
}

extension AVCaptureDevice {
  /// Locks exposure, white balance and focus. Focus is locked too because
  /// focus breathing changes the field of view.
  ///
  /// With `antibanding50Hz`, exposure goes to `.custom` with the
  /// `AntibandingSnap` values, and the call waits (at most 0.5 s) until the
  /// camera applies them. When the snap cannot apply, exposure is locked at
  /// its current values and `note` says why. On iOS 27+ the note also says
  /// whether the device lists the `flicker` exposure signal (an AE input
  /// that can move the aperture; it is not a 50/60 Hz choice). The call only
  /// reads the signals; it never sets `enabledExposureSignals`.
  func lockCurrentSettings(antibanding50Hz: Bool) throws -> LockResultMsg {
    let applied = DispatchSemaphore(value: 0)
    var notes: [String] = []
    var snapped = false
    var exposure = false
    var whiteBalance = false
    var focus = false
    var durationS: Double?
    var lockedIso: Double?

    try lockForConfiguration()
    do {
      defer { unlockForConfiguration() }
      let currentS = CMTimeGetSeconds(exposureDuration)
      let currentIso = Double(iso)
      durationS = currentS.isFinite && currentS > 0 ? currentS : nil
      lockedIso = currentIso > 0 ? currentIso : nil
      if antibanding50Hz {
        if let target = customSnap(durationS: currentS, iso: currentIso, notes: &notes) {
          setExposureModeCustom(
            duration: target.duration, iso: target.iso,
            completionHandler: { _ in applied.signal() })
          snapped = true
          exposure = true
          durationS = CMTimeGetSeconds(target.duration)
          lockedIso = Double(target.iso)
        }
        if #available(iOS 27, *) {
          let flicker = supportedExposureSignals.contains(.flicker)
          notes.append("flicker exposure signal: \(flicker ? "supported" : "not supported")")
        }
      }
      if !snapped, isExposureModeSupported(.locked) {
        exposureMode = .locked
        exposure = true
      }
      if isWhiteBalanceModeSupported(.locked) {
        setWhiteBalanceModeLocked(
          with: clampedGains(deviceWhiteBalanceGains), completionHandler: nil)
        whiteBalance = true
      }
      if isFocusModeSupported(.locked) {
        focusMode = .locked
        focus = true
      }
    }
    // Wait outside the configuration lock: the camera applies the custom
    // values on its own queue, at the next frame.
    if snapped, applied.wait(timeout: .now() + 0.5) == .timedOut {
      notes.append("the camera did not confirm the custom exposure within 0.5 s")
    }
    return LockResultMsg(
      exposureLocked: exposure, whiteBalanceLocked: whiteBalance, focusLocked: focus,
      antibanding50Hz: snapped, exposureDurationS: durationS, iso: lockedIso,
      note: notes.isEmpty ? nil : notes.joined(separator: "; "))
  }

  /// The custom exposure for the snap, or nil (with a note) when it cannot
  /// apply. `setExposureModeCustom` raises an Objective-C exception for an
  /// out-of-range value, so every limit is checked first. Call it inside
  /// `lockForConfiguration`.
  private func customSnap(durationS: Double, iso: Double, notes: inout [String]) -> (
    duration: CMTime, iso: Float
  )? {
    guard isExposureModeSupported(.custom) else {
      notes.append("50 Hz snap not applied: custom exposure is not supported")
      return nil
    }
    let format = activeFormat
    let frame = CMTimeGetSeconds(activeVideoMaxFrameDuration)
    let limits = AntibandingSnap.Limits(
      minDurationS: CMTimeGetSeconds(format.minExposureDuration),
      maxDurationS: CMTimeGetSeconds(format.maxExposureDuration),
      maxFrameDurationS: frame.isFinite && frame > 0 ? frame : nil,
      minIso: Double(format.minISO), maxIso: Double(format.maxISO))
    switch AntibandingSnap.snap(durationS: durationS, iso: iso, limits: limits) {
    case .skipped(let reason):
      notes.append("50 Hz snap not applied: \(reason)")
      return nil
    case .snapped(let durationMs, let newIso):
      let duration = CMTime(value: durationMs, timescale: 1000)
      guard CMTimeCompare(duration, format.minExposureDuration) >= 0,
        CMTimeCompare(duration, format.maxExposureDuration) <= 0
      else {
        notes.append("50 Hz snap not applied: \(durationMs) ms is outside the format range")
        return nil
      }
      let clampedIso = min(max(Float(newIso), format.minISO), format.maxISO)
      return (duration, clampedIso)
    }
  }

  /// Returns exposure, white balance and focus to continuous auto.
  func restoreAutoSettings() {
    guard (try? lockForConfiguration()) != nil else { return }
    defer { unlockForConfiguration() }
    if isExposureModeSupported(.continuousAutoExposure) {
      exposureMode = .continuousAutoExposure
    }
    if isWhiteBalanceModeSupported(.continuousAutoWhiteBalance) {
      whiteBalanceMode = .continuousAutoWhiteBalance
    }
    if isFocusModeSupported(.continuousAutoFocus) {
      focusMode = .continuousAutoFocus
    }
  }

  /// Current white-balance gains as `[red, green, blue]`.
  var currentGainsRgb: [Double] {
    let g = deviceWhiteBalanceGains
    return [Double(g.redGain), Double(g.greenGain), Double(g.blueGain)]
  }

  private func clampedGains(_ g: WhiteBalanceGains) -> WhiteBalanceGains {
    let high = maxWhiteBalanceGain
    func clamp(_ v: Float) -> Float { min(max(v, 1), high) }
    return WhiteBalanceGains(
      redGain: clamp(g.redGain), greenGain: clamp(g.greenGain), blueGain: clamp(g.blueGain))
  }
}
