import AVFoundation

extension AVCaptureDevice {
  /// Locks exposure, white balance and focus at their current values.
  /// Focus is locked too because focus breathing changes the field of view.
  func lockCurrentSettings() throws -> (exposure: Bool, whiteBalance: Bool) {
    try lockForConfiguration()
    defer { unlockForConfiguration() }
    var exposure = false
    var whiteBalance = false
    if isExposureModeSupported(.locked) {
      exposureMode = .locked
      exposure = true
    }
    if isWhiteBalanceModeSupported(.locked) {
      setWhiteBalanceModeLocked(with: clampedGains(deviceWhiteBalanceGains), completionHandler: nil)
      whiteBalance = true
    }
    if isFocusModeSupported(.locked) {
      focusMode = .locked
    }
    return (exposure, whiteBalance)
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
