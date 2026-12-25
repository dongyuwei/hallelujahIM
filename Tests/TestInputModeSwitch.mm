#import "InputModeSwitch.h"
#import <XCTest/XCTest.h>

@interface TestInputModeSwitch : XCTestCase

@end

@implementation TestInputModeSwitch

- (BOOL)switchOnKeyCode:(unsigned short)keyCode previousModifiers:(NSUInteger)previousModifiers leftShift:(BOOL)leftShiftEnabled {
    return ShouldSwitchInputModeOnFlagsChanged(NSEventTypeFlagsChanged, 0, NSEventTypeFlagsChanged, previousModifiers, keyCode,
                                               leftShiftEnabled);
}

- (void)testRightCommandAlwaysSwitchesOnRelease {
    XCTAssertTrue([self switchOnKeyCode:54 previousModifiers:NSEventModifierFlagCommand leftShift:NO]);
    XCTAssertTrue([self switchOnKeyCode:54 previousModifiers:NSEventModifierFlagCommand leftShift:YES]);
}

- (void)testLeftShiftSwitchesOnlyWhenEnabled {
    XCTAssertFalse([self switchOnKeyCode:56 previousModifiers:NSEventModifierFlagShift leftShift:NO]);
    XCTAssertTrue([self switchOnKeyCode:56 previousModifiers:NSEventModifierFlagShift leftShift:YES]);
}

- (void)testOtherKeysDoNotSwitch {
    XCTAssertFalse([self switchOnKeyCode:60 previousModifiers:NSEventModifierFlagShift leftShift:YES]);
    XCTAssertFalse([self switchOnKeyCode:55 previousModifiers:NSEventModifierFlagCommand leftShift:YES]);
}

- (void)testKeyPressOrHeldKeyDoesNotSwitch {
    XCTAssertFalse(ShouldSwitchInputModeOnFlagsChanged(NSEventTypeKeyDown, 0, NSEventTypeFlagsChanged, NSEventModifierFlagShift, 56, YES));
    XCTAssertFalse(ShouldSwitchInputModeOnFlagsChanged(NSEventTypeFlagsChanged, 0, NSEventTypeKeyDown, NSEventModifierFlagShift, 56, YES));
    XCTAssertFalse(
        ShouldSwitchInputModeOnFlagsChanged(NSEventTypeFlagsChanged, NSEventModifierFlagShift, NSEventTypeFlagsChanged, 0, 56, YES));
    XCTAssertFalse([self switchOnKeyCode:56 previousModifiers:0 leftShift:YES]);
}

- (void)testCapsLockOrFunctionFlagDoesNotBlockSwitch {
    XCTAssertTrue(ShouldSwitchInputModeOnFlagsChanged(NSEventTypeFlagsChanged, NSEventModifierFlagCapsLock, NSEventTypeFlagsChanged,
                                                      NSEventModifierFlagCommand | NSEventModifierFlagCapsLock, 54, NO));
    XCTAssertTrue(ShouldSwitchInputModeOnFlagsChanged(NSEventTypeFlagsChanged, NSEventModifierFlagFunction, NSEventTypeFlagsChanged,
                                                      NSEventModifierFlagShift | NSEventModifierFlagFunction, 56, YES));
}

- (void)testCommandReleaseWithShiftStillHeldDoesNotSwitch {
    XCTAssertFalse(ShouldSwitchInputModeOnFlagsChanged(NSEventTypeFlagsChanged, NSEventModifierFlagShift, NSEventTypeFlagsChanged,
                                                       NSEventModifierFlagCommand | NSEventModifierFlagShift, 54, NO));
}

@end
