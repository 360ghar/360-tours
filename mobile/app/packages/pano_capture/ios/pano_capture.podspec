Pod::Spec.new do |s|
  s.name             = 'pano_capture'
  s.version          = '0.1.0'
  s.summary          = 'Pose-tagged still capture and live preview for 360 Tours.'
  s.description      = 'ARKit high-resolution frames (mode A) or ultra-wide stills with CoreMotion attitude (mode B), written as JPEG with typed metadata for capture log v1.'
  s.homepage         = 'https://360ghar.com'
  s.license          = { :type => 'MIT' }
  s.author           = { '360Ghar' => 'dev@360ghar.com' }
  s.source           = { :path => '.' }
  s.source_files     = 'Classes/**/*'
  s.dependency 'Flutter'
  s.platform         = :ios, '15.0'
  s.swift_version    = '5.0'
  s.frameworks       = 'ARKit', 'AVFoundation', 'CoreMotion', 'CoreLocation', 'CoreImage', 'SceneKit', 'UIKit'
  s.pod_target_xcconfig = { 'DEFINES_MODULE' => 'YES' }
end
