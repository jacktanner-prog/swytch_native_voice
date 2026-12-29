require 'yaml'
pubspec = YAML.load_file(File.join('..', 'pubspec.yaml'))
if defined?($FirebaseSDKVersion)
  firebase_sdk_version = $FirebaseSDKVersion
else
  core_script = File.join(File.expand_path('..', File.expand_path('..', File.dirname(__FILE__))), 'firebase_core/ios/firebase_sdk_version.rb')
  raise 'The existing firebase_core SDK version is required.' unless File.exist?(core_script)
  require core_script
  firebase_sdk_version = firebase_sdk_version!()
end
Pod::Spec.new do |s|
  s.name = pubspec['name']
  s.version = pubspec['version']
  s.summary = pubspec['description']
  s.description = pubspec['description']
  s.homepage = pubspec['homepage']
  s.license = { :type => 'Proprietary' }
  s.author = { 'VertexifyCX' => 'support@vertexifycx.com' }
  s.source = { :path => '.' }
  s.source_files = 'Classes/**/*.swift'
  s.swift_version = '5.0'
  s.ios.deployment_target = '15.0'
  s.dependency 'Flutter'
  s.dependency 'firebase_core'
  s.dependency 'Firebase/Auth', firebase_sdk_version
  s.static_framework = true
  s.pod_target_xcconfig = { 'DEFINES_MODULE' => 'YES' }
end
