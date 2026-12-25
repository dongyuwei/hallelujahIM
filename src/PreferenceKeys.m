#import "PreferenceKeys.h"

#import "CandidatePanelState.h"

NSString *const HIMPreferenceCommitWordWithSpace = @"commitWordWithSpace";
NSString *const HIMPreferenceShowTranslation = @"showTranslation";
NSString *const HIMPreferenceGridColumns = @"gridCandidateColumns";
NSString *const HIMPreferenceSkin = @"candidatePanelSkin";
NSString *const HIMPreferenceEnablePinyinInput = @"enablePinyinInput";
NSString *const HIMPreferenceEnableLeftShiftSwitch = @"enableLeftShiftInputModeSwitch";
NSString *const HIMPreferencePinyinRawInputPosition = @"pinyinRawInputCandidatePosition";

void HIMRegisterDefaultPreferences(NSUserDefaults *preferences) {
    [preferences registerDefaults:@{
        HIMPreferenceCommitWordWithSpace : @YES,
        HIMPreferenceShowTranslation : @YES,
        HIMPreferenceGridColumns : @(kCandidateGridDefaultColumns),
        HIMPreferenceSkin : @"matrix",
        HIMPreferenceEnablePinyinInput : @NO,
        HIMPreferenceEnableLeftShiftSwitch : @NO,
        HIMPreferencePinyinRawInputPosition : @2
    }];
}
