#import <Foundation/Foundation.h>

FOUNDATION_EXPORT NSString *const HIMPreferenceCommitWordWithSpace;
FOUNDATION_EXPORT NSString *const HIMPreferenceShowTranslation;
FOUNDATION_EXPORT NSString *const HIMPreferenceGridColumns;
FOUNDATION_EXPORT NSString *const HIMPreferenceSkin;
FOUNDATION_EXPORT NSString *const HIMPreferenceEnablePinyinInput;
FOUNDATION_EXPORT NSString *const HIMPreferenceEnableLeftShiftSwitch;
FOUNDATION_EXPORT NSString *const HIMPreferencePinyinRawInputPosition;

void HIMRegisterDefaultPreferences(NSUserDefaults *preferences);
