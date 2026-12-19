#import <Cocoa/Cocoa.h>

// Mode switches happen on modifier release. A key press while the modifier is
// held makes the previous event a key down, so uppercase and shortcut typing
// do not switch modes.
static inline BOOL ShouldSwitchInputModeOnFlagsChanged(NSEventType eventType, NSUInteger modifiers, NSEventType previousEventType,
                                                       NSUInteger previousModifiers, unsigned short keyCode, BOOL leftShiftEnabled) {
    if (eventType != NSEventTypeFlagsChanged || previousEventType != NSEventTypeFlagsChanged) {
        return NO;
    }
    if (modifiers != 0 || previousModifiers == 0) {
        return NO;
    }
    if (keyCode == 54) {
        return YES;
    }
    return leftShiftEnabled && keyCode == 56;
}
