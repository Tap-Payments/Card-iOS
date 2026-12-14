Pod::Spec.new do |s|
  s.name             = 'Card-iOS'
  s.version          = '1.0.11'
  s.summary          = 'From the shelf card processing library provided by Tap Payments'
  s.homepage         = 'https://github.com/Tap-Payments/Card-iOS'
  s.license          = { :type => 'MIT', :file => 'LICENSE' }
  s.author           = { 'o.rabie' => 'o.rabie@tap.company', 'h.sheshtawy' => 'h.sheshtawy@tap.company' }
  s.source           = { :git => 'https://github.com/Tap-Payments/Card-iOS.git', :tag => s.version.to_s }
  s.ios.deployment_target = '15.0'
  s.swift_version = '5.0'
  s.source_files = 'Sources/Card-iOS/Logic/**/*.swift'
  s.resource_bundles = {
    'Card-iOS_Card-iOS' => ['Sources/Card-iOS/Resources/**/*.{xcassets,json,xib,pdf,png,gif,storyboard,xcdatamodeld,lproj}']
  }  
  s.dependency 'TapSwiftEntryKit'
  s.dependency 'SharedDataModels-iOS'
  # The card scanner. CardlensKit is not on CocoaPods trunk, which is read-only: like Card-iOS,
  # it comes from Tap's spec repo (Tap-Payments/PodSpecs), so its podspec must be there first.
  s.dependency 'CardlensKit', '0.4.0'
  # 0.0.13+ ships the Lato and Tajawal licences (OFL) with the fonts.
  s.dependency 'TapFontKit-iOS', '>= 0.0.13', '< 1.0'
  
  
end
