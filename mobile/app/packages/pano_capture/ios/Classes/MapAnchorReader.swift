import CoreLocation
import CoreMotion
import Foundation

/// A single foreground fix and attitude on the main run loop. Dart has
/// already asked for permission. This object never requests authorization.
final class MapAnchorReader: NSObject, CLLocationManagerDelegate {
  private var location: CLLocationManager?
  private var completion: ((MapAnchorMsg) -> Void)?
  private var result = MapAnchorMsg()
  private var sampling = false
  private var motionStarted = false

  func read(_ request: MapAnchorRequestMsg, completion: @escaping (MapAnchorMsg) -> Void) {
    self.completion = completion
    let budget = Double(min(max(request.timeoutMs, 1), 5000)) / 1000
    DispatchQueue.main.asyncAfter(deadline: .now() + budget) { [weak self] in
      self?.finish()
    }
    guard request.wantLocation, budget >= 0.6 else {
      sampleAttitude()
      return
    }
    let manager = CLLocationManager()
    guard authorized(manager) else {
      sampleAttitude()
      return
    }
    location = manager
    manager.delegate = self
    manager.desiredAccuracy = kCLLocationAccuracyNearestTenMeters
    if CLLocationManager.headingAvailable() { manager.startUpdatingHeading() }
    manager.requestLocation()
    // A fix indoors may never arrive. Leave time to get a fresh attitude.
    DispatchQueue.main.asyncAfter(deadline: .now() + (budget - 0.5)) { [weak self] in
      self?.sampleAttitude()
    }
  }

  private func authorized(_ manager: CLLocationManager) -> Bool {
    let status = manager.authorizationStatus
    return status == .authorizedWhenInUse || status == .authorizedAlways
  }

  func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
    guard completion != nil, !sampling else { return }
    if authorized(manager), let fix = locations.last,
       CLLocationCoordinate2DIsValid(fix.coordinate), fix.horizontalAccuracy >= 0,
       abs(fix.timestamp.timeIntervalSinceNow) <= 60 {
      result.latitude = fix.coordinate.latitude
      result.longitude = fix.coordinate.longitude
      result.accuracyM = fix.horizontalAccuracy
      if fix.verticalAccuracy >= 0 { result.altitudeM = fix.altitude }
    }
    sampleAttitude()
  }

  func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
    sampleAttitude()
  }

  func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
    if !authorized(manager) {
      result = MapAnchorMsg()
      sampleAttitude()
    }
  }

  private func sampleAttitude() {
    guard completion != nil, !sampling else { return }
    sampling = true
    location?.stopUpdatingLocation()
    let manager = SharedMotion.manager
    let frames = CMMotionManager.availableAttitudeReferenceFrames()
    guard manager.isDeviceMotionAvailable, !manager.isDeviceMotionActive else {
      finish()
      return
    }
    let frame: CMAttitudeReferenceFrame
    if let location, authorized(location), frames.contains(.xTrueNorthZVertical) {
      frame = .xTrueNorthZVertical
    } else if frames.contains(.xMagneticNorthZVertical) {
      frame = .xMagneticNorthZVertical
    } else {
      finish()
      return
    }
    motionStarted = true
    manager.deviceMotionUpdateInterval = 1.0 / 30
    manager.startDeviceMotionUpdates(using: frame, to: .main) { [weak self] sample, error in
      guard let self, self.completion != nil else { return }
      guard let sample, error == nil else {
        self.finish()
        return
      }
      self.receive(sample, frame: frame)
    }
  }

  private func receive(_ sample: CMDeviceMotion, frame: CMAttitudeReferenceFrame) {
    // The first camera pose on the same clock bounds the age in Dart.
    guard sample.timestamp.isFinite, sample.timestamp >= 0 else { return }
    let heading = location?.heading
    if let heading, abs(heading.timestamp.timeIntervalSinceNow) <= 2 {
      guard heading.headingAccuracy >= 0, heading.headingAccuracy <= 30 else { return }
      result.headingAccuracyDeg = heading.headingAccuracy
    } else {
      let quality = sample.magneticField.accuracy
      guard quality == .medium || quality == .high else { return }
    }
    let q = sample.attitude.quaternion
    if frame == .xTrueNorthZVertical {
      result.headingFrame = .trueNorthNwu
      result.qw = q.w
      result.qx = q.x
      result.qy = q.y
      result.qz = q.z
    } else {
      // Magnetic CoreMotion uses north/west/up. Rotate the basis +90°
      // about z into east/north/up before using the Android bearing rule.
      // A missing declination leaves only magnetic data. The app never
      // substitutes it for true north.
      if let heading, result.headingAccuracyDeg != nil, heading.trueHeading >= 0 {
        result.declinationDeg = heading.trueHeading - heading.magneticHeading
      }
      let s = sqrt(0.5)
      result.headingFrame = .magneticEnu
      result.qw = (q.w - q.z) * s
      result.qx = (q.x - q.y) * s
      result.qy = (q.x + q.y) * s
      result.qz = (q.z + q.w) * s
    }
    result.attitudeTimestampS = sample.timestamp
    finish()
  }

  func cancel() {
    result = MapAnchorMsg()
    finish()
  }

  private func finish() {
    guard let reply = completion else { return }
    completion = nil
    if motionStarted { SharedMotion.manager.stopDeviceMotionUpdates() }
    if let location {
      if !authorized(location) { result = MapAnchorMsg() }
      location.delegate = nil
      location.stopUpdatingLocation()
      location.stopUpdatingHeading()
    }
    location = nil
    reply(result)
  }
}
