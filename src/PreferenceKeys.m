#import "PreferenceKeys.h"

#import "CandidatePanelState.h"

NSString *const HIMPreferenceCommitWordWithSpace = @"commitWordWithSpace";
NSString *const HIMPreferenceAutoCapitalizeSentences = @"autoCapitalizeSentences";
NSString *const HIMPreferenceShowTranslation = @"showTranslation";
NSString *const HIMPreferenceGridColumns = @"gridCandidateColumns";
NSString *const HIMPreferenceSkin = @"candidatePanelSkin";
NSString *const HIMPreferenceEnablePinyinInput = @"enablePinyinInput";
NSString *const HIMPreferenceEnableLeftShiftSwitch = @"enableLeftShiftInputModeSwitch";
NSString *const HIMPreferencePinyinRawInputPosition = @"pinyinRawInputCandidatePosition";
NSString *const HIMPreferenceEnableVoiceInput = @"enableVoiceInput";
NSString *const HIMPreferenceVoiceLanguage = @"voiceInputLanguage";
NSString *const HIMPreferenceVoiceDownloadSource = @"voiceDownloadSource";
NSString *const HIMPreferenceVoiceAutoCandidates = @"voiceAutoCandidates";
NSString *const HIMPreferenceVoiceSoundEnabled = @"voiceSoundEnabled";

void HIMRegisterDefaultPreferences(NSUserDefaults *preferences) {
    [preferences registerDefaults:@{
        HIMPreferenceCommitWordWithSpace : @YES,
        HIMPreferenceAutoCapitalizeSentences : @NO,
        HIMPreferenceShowTranslation : @YES,
        HIMPreferenceGridColumns : @(kCandidateGridDefaultColumns),
        HIMPreferenceSkin : @"matrix",
        HIMPreferenceEnablePinyinInput : @NO,
        HIMPreferenceEnableLeftShiftSwitch : @NO,
        HIMPreferencePinyinRawInputPosition : @2,
        HIMPreferenceEnableVoiceInput : @NO,
        HIMPreferenceVoiceLanguage : @"en",
        HIMPreferenceVoiceDownloadSource : @"auto",
        HIMPreferenceVoiceAutoCandidates : @"zh-Hans,en",
        HIMPreferenceVoiceSoundEnabled : @YES
    }];
}
