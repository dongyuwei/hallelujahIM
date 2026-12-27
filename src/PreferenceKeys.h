#import <Foundation/Foundation.h>

FOUNDATION_EXPORT NSString *const HIMPreferenceCommitWordWithSpace;
FOUNDATION_EXPORT NSString *const HIMPreferenceAutoCapitalizeSentences;
FOUNDATION_EXPORT NSString *const HIMPreferenceShowTranslation;
FOUNDATION_EXPORT NSString *const HIMPreferenceGridColumns;
FOUNDATION_EXPORT NSString *const HIMPreferenceSkin;
FOUNDATION_EXPORT NSString *const HIMPreferenceEnablePinyinInput;
FOUNDATION_EXPORT NSString *const HIMPreferenceEnableLeftShiftSwitch;
FOUNDATION_EXPORT NSString *const HIMPreferencePinyinRawInputPosition;
FOUNDATION_EXPORT NSString *const HIMPreferenceEnableVoiceInput;
FOUNDATION_EXPORT NSString *const HIMPreferenceVoiceLanguage;
FOUNDATION_EXPORT NSString *const HIMPreferenceVoiceDownloadSource;
FOUNDATION_EXPORT NSString *const HIMPreferenceVoiceAutoCandidates;
FOUNDATION_EXPORT NSString *const HIMPreferenceVoiceSoundEnabled;

#ifdef __cplusplus
extern "C" {
#endif

void HIMRegisterDefaultPreferences(NSUserDefaults *preferences);

#ifdef __cplusplus
}
#endif
