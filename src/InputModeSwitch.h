#import <Cocoa/Cocoa.h>

// Mode switches happen on modifier release. A key press while the modifier is
// held makes the previous event a key down, so uppercase and shortcut typing
// do not switch modes. Only Command and Shift participate in the check, so an
// active Caps Lock or Function flag does not block switching.
static inline BOOL ShouldSwitchInputModeOnFlagsChanged(NSEventType eventType, NSUInteger modifiers, NSEventType previousEventType,
                                                       NSUInteger previousModifiers, unsigned short keyCode, BOOL leftShiftEnabled) {
    if (eventType != NSEventTypeFlagsChanged || previousEventType != NSEventTypeFlagsChanged) {
        return NO;
    }
    NSUInteger relevantMask = NSEventModifierFlagCommand | NSEventModifierFlagShift;
    NSUInteger currentRelevant = modifiers & relevantMask;
    NSUInteger previousRelevant = previousModifiers & relevantMask;
    if (currentRelevant != 0 || previousRelevant == 0) {
        return NO;
    }
    if (keyCode == 54) {
        return (previousRelevant & NSEventModifierFlagCommand) != 0;
    }
    return leftShiftEnabled && keyCode == 56 && (previousRelevant & NSEventModifierFlagShift) != 0;
}
