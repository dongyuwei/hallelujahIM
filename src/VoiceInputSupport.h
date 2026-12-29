#import <Cocoa/Cocoa.h>

#ifdef __cplusplus
extern "C" {
#endif

FOUNDATION_EXPORT NSString *const HIMVoiceLanguageZhHans;
FOUNDATION_EXPORT NSString *const HIMVoiceLanguageZhHant;
FOUNDATION_EXPORT NSString *const HIMVoiceLanguageEnglish;

NSString *HIMCanonicalVoiceLanguage(NSString *language);
NSString *HIMVoiceModelFileNameForLanguage(NSString *language);
NSString *HIMJoinVoiceWords(NSArray<NSDictionary *> *words);
NSString *HIMJoinVoiceWordsContinuing(NSArray<NSDictionary *> *words, NSString *previousTail);
NSString *HIMJoinVoiceTexts(NSString *left, NSString *right);
CGFloat HIMVoiceTranscriptTailOffset(CGFloat textWidth, CGFloat viewportWidth);
CGFloat HIMVoiceWaveformBarHeight(float normalizedLevel, CGFloat minHeight, CGFloat maxHeight);
void HIMVoiceAppendRingData(NSMutableData *buffer, NSData *data, NSUInteger maxBytes);
NSData *HIMVoiceTailData(NSData *data, NSUInteger maxBytes);
NSString *HIMVoiceStringByKeepingTail(NSString *string, NSUInteger maxUTF16Length);

#ifdef __cplusplus
}
#endif

static const NSTimeInterval kHIMVoiceMaxTapDuration = 0.6;

typedef struct {
    BOOL optionDown;
    BOOL interrupted;
    NSTimeInterval pressTimestamp;
} HIMVoiceTriggerState;

static inline void HIMVoiceTriggerReset(HIMVoiceTriggerState *state) {
    state->optionDown = NO;
    state->interrupted = NO;
    state->pressTimestamp = 0;
}

// kVK_RightOption == 61. Triggers only when Right Option alone is pressed and released within
// 0.6 s: no other key down/up, mouse down, or other modifier (Cmd/Shift/Ctrl or their FlagsChanged)
// held or pressed in between. Caps Lock state is ignored.
static inline BOOL HIMVoiceTriggerHandleEvent(HIMVoiceTriggerState *state, NSEventType eventType, unsigned short keyCode,
                                              NSUInteger modifiers, NSTimeInterval timestamp) {
    NSUInteger otherModifierMask =
        NSEventModifierFlagCommand | NSEventModifierFlagShift | NSEventModifierFlagControl | NSEventModifierFlagFunction;
    if (eventType != NSEventTypeFlagsChanged) {
        if (state->optionDown) {
            state->interrupted = YES;
        }
        return NO;
    }
    if (keyCode != 61) {
        if (state->optionDown) {
            state->interrupted = YES;
        }
        return NO;
    }
    if (modifiers & NSEventModifierFlagOption) {
        state->optionDown = YES;
        state->pressTimestamp = timestamp;
        state->interrupted = (modifiers & otherModifierMask) != 0;
        return NO;
    }
    BOOL soloTap = state->optionDown && !state->interrupted && (modifiers & otherModifierMask) == 0 &&
                   (timestamp <= 0 || state->pressTimestamp <= 0 || (timestamp - state->pressTimestamp) <= kHIMVoiceMaxTapDuration);
    state->optionDown = NO;
    state->interrupted = NO;
    state->pressTimestamp = 0;
    return soloTap;
}
