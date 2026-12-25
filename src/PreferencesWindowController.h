#import <AppKit/AppKit.h>

@class InputServices;

@interface PreferencesWindowController : NSWindowController

+ (void)showPreferences;
+ (void)showPreferencesWithServices:(InputServices *)services;
- (instancetype)initWithServices:(InputServices *)services;

@end
