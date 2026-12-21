# Greffon local notifications_prestige (3.22.0) : notifications locales iOS (UserNotifications), sans dépendance.
Pod::Spec.new do |s|
  s.name             = 'notifications_prestige'
  s.version          = '1.0.0'
  s.summary          = 'Notifications locales de Prestige Pharmacien.'
  s.description      = 'Notification quotidienne planifiée et ouverture au toucher (Prestige Pharmacien).'
  s.homepage         = 'https://github.com/airm5500/prestige_app'
  s.license          = { :type => 'Propriétaire', :text => 'Prestige Pharmacien' }
  s.author           = { 'Prestige' => 'contact@invalid.invalid' }
  s.source           = { :path => '.' }
  s.source_files     = 'Classes/**/*'
  s.dependency 'Flutter'
  s.platform         = :ios, '12.0'
  s.frameworks       = 'UserNotifications'
  s.swift_version    = '5.0'
  s.pod_target_xcconfig = { 'DEFINES_MODULE' => 'YES' }
end
