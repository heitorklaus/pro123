Pod::Spec.new do |s|
  s.name             = 'taos_roof_ar'
  s.version          = '0.1.0'
  s.summary          = 'Escaneamento de telhado com ARKit (LiDAR quando houver).'
  s.description      = 'Tela nativa de escaneamento de telhado para o TAOS CRM.'
  s.homepage         = 'https://taos.app'
  s.license          = { :type => 'Proprietary' }
  s.author           = { 'TAOS' => 'dev@taos.app' }
  s.source           = { :path => '.' }
  s.source_files     = 'Classes/**/*'
  s.dependency 'Flutter'
  s.platform         = :ios, '15.0'
  s.frameworks       = 'ARKit', 'SceneKit'
  s.swift_version    = '5.0'
  s.pod_target_xcconfig = { 'DEFINES_MODULE' => 'YES' }
end
