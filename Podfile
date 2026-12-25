platform :osx, '13.5.2'

use_frameworks!

MDCD_COMMIT = 'b8f6df6ed21ebe6ad3b71c1c563f913ea46fe941'

target 'hallelujah' do
    pod 'FMDB'
    pod 'MDCDamerauLevenshtein', :git => 'https://github.com/modocache/MDCDamerauLevenshtein.git', :commit => MDCD_COMMIT
end

target 'Tests' do
  pod 'FMDB'
  pod 'MDCDamerauLevenshtein', :git => 'https://github.com/modocache/MDCDamerauLevenshtein.git', :commit => MDCD_COMMIT
end

post_install do |installer|
  installer.generated_projects.each do |project|
    project.targets.each do |target|
        target.build_configurations.each do |config|
            config.build_settings['MACOSX_DEPLOYMENT_TARGET'] = '13.5.2'
         end
    end
  end
end
