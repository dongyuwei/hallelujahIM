#import "CandidatePanel.h"
#import "InputApplicationDelegate.h"
#import "InputServices.h"
#import "PreferenceKeys.h"
#import "RimeEngine.h"
#import <Carbon/Carbon.h>
#import <Cocoa/Cocoa.h>
#import <InputMethodKit/InputMethodKit.h>

static NSString *const kSourceID = @"github.dongyuwei.inputmethod.hallelujahInputMethod.mode";

static BOOL isInputSourceEnabled(TISInputSourceRef source) {
    CFBooleanRef value = (CFBooleanRef)TISGetInputSourceProperty(source, kTISPropertyInputSourceIsEnabled);
    return value && CFBooleanGetValue(value);
}

static BOOL isInputSourceSelectCapable(TISInputSourceRef source) {
    CFBooleanRef value = (CFBooleanRef)TISGetInputSourceProperty(source, kTISPropertyInputSourceIsSelectCapable);
    return value && CFBooleanGetValue(value);
}

static BOOL belongsToBundle(TISInputSourceRef source, NSString *bundlePath) {
    NSURL *iconURL = (__bridge NSURL *)TISGetInputSourceProperty(source, kTISPropertyIconImageURL);
    NSString *iconPath = iconURL.absoluteURL.path;
    return iconPath && [iconPath hasPrefix:[bundlePath stringByAppendingString:@"/"]];
}

static BOOL hasValidInstallBundlePath(NSString *bundlePath) {
    NSString *userInputMethods = [NSHomeDirectory() stringByAppendingPathComponent:@"Library/Input Methods"];
    BOOL inUserDir = [bundlePath hasPrefix:[userInputMethods stringByAppendingString:@"/"]];
    BOOL inSystemDir = [bundlePath hasPrefix:@"/Library/Input Methods/"];
    return (inUserDir || inSystemDir) && [[NSFileManager defaultManager] fileExistsAtPath:bundlePath];
}

static BOOL registerInputSourceStep(void) {
    NSString *bundlePath = NSBundle.mainBundle.bundlePath;
    if (!hasValidInstallBundlePath(bundlePath)) {
        NSLog(@"[Hallelujah] ERROR: --install must run from an Input Methods bundle, got %@", bundlePath);
        return NO;
    }
    NSURL *url = [NSURL fileURLWithPath:bundlePath];
    OSStatus status = TISRegisterInputSource((__bridge CFURLRef)url);
    NSLog(@"Registered input source from %@ (status=%d)", bundlePath, (int)status);
    return status == noErr;
}

static BOOL enableInputSourceStep(void) {
    NSString *bundlePath = NSBundle.mainBundle.bundlePath;
    CFArrayRef list = TISCreateInputSourceList(NULL, true);
    BOOL foundTarget = NO;
    BOOL ok = YES;
    for (CFIndex i = 0; list && i < CFArrayGetCount(list); ++i) {
        TISInputSourceRef s = (TISInputSourceRef)CFArrayGetValueAtIndex(list, i);
        NSString *sid = (__bridge NSString *)TISGetInputSourceProperty(s, kTISPropertyInputSourceID);
        if (![sid isEqualToString:kSourceID] || !belongsToBundle(s, bundlePath)) {
            continue;
        }
        foundTarget = YES;
        if (!isInputSourceEnabled(s)) {
            OSStatus st = TISEnableInputSource(s);
            if (st != noErr) {
                NSLog(@"[Hallelujah] TISEnableInputSource status=%d", (int)st);
                ok = NO;
            }
        }
        break;
    }
    if (list) {
        CFRelease(list);
    }
    return ok && foundTarget;
}

static BOOL selectInputSourceStep(void) {
    NSString *bundlePath = NSBundle.mainBundle.bundlePath;
    CFArrayRef list = TISCreateInputSourceList(NULL, true);
    BOOL ok = NO;
    for (CFIndex i = 0; list && i < CFArrayGetCount(list); ++i) {
        TISInputSourceRef s = (TISInputSourceRef)CFArrayGetValueAtIndex(list, i);
        NSString *sid = (__bridge NSString *)TISGetInputSourceProperty(s, kTISPropertyInputSourceID);
        if (![sid isEqualToString:kSourceID] || !belongsToBundle(s, bundlePath)) {
            continue;
        }
        if (isInputSourceEnabled(s) && isInputSourceSelectCapable(s)) {
            ok = (TISSelectInputSource(s) == noErr);
        }
        break;
    }
    if (list) {
        CFRelease(list);
    }
    return ok;
}

static BOOL verifyInputSourceState(void) {
    NSString *bundlePath = NSBundle.mainBundle.bundlePath;
    CFArrayRef enabledList = TISCreateInputSourceList(NULL, false);
    int totalEnabled = 0;
    int targetEnabled = 0;
    for (CFIndex i = 0; enabledList && i < CFArrayGetCount(enabledList); ++i) {
        TISInputSourceRef s = (TISInputSourceRef)CFArrayGetValueAtIndex(enabledList, i);
        NSString *sid = (__bridge NSString *)TISGetInputSourceProperty(s, kTISPropertyInputSourceID);
        if ([sid isEqualToString:kSourceID]) {
            totalEnabled++;
            if (belongsToBundle(s, bundlePath)) {
                targetEnabled++;
            }
        }
    }
    if (enabledList) {
        CFRelease(enabledList);
    }
    return targetEnabled == 1 && totalEnabled == 1;
}

static BOOL deactivateInputSource(void) {
    CFArrayRef list = TISCreateInputSourceList(NULL, true);
    for (CFIndex i = 0; list && i < CFArrayGetCount(list); ++i) {
        TISInputSourceRef source = (TISInputSourceRef)CFArrayGetValueAtIndex(list, i);
        NSString *sid = (__bridge NSString *)TISGetInputSourceProperty(source, kTISPropertyInputSourceID);
        if ([sid isEqualToString:kSourceID]) {
            TISDeselectInputSource(source);
            TISDisableInputSource(source);
        }
    }
    if (list) {
        CFRelease(list);
    }
    NSLog(@"Deselected and disabled input source: %@", kSourceID);
    return YES;
}

int main(int argc, char *argv[]) {
    NSLog(@"[Hallelujah] version %@ built %@", [InputApplicationDelegate buildVersion], [InputApplicationDelegate buildDate] ?: @"unknown");

    if (argc > 1 && !strcmp("--deactivate", argv[1])) {
        return deactivateInputSource() ? 0 : 1;
    }
    if (argc > 1 && !strcmp("--install", argv[1])) {
        return registerInputSourceStep() ? 0 : 1;
    }
    if (argc > 1 && !strcmp("--enable", argv[1])) {
        return enableInputSourceStep() ? 0 : 1;
    }
    if (argc > 1 && !strcmp("--select", argv[1])) {
        return selectInputSourceStep() ? 0 : 1;
    }
    if (argc > 1 && !strcmp("--verify", argv[1])) {
        return verifyInputSourceState() ? 0 : 1;
    }

    NSApplication *app = [NSApplication sharedApplication];
    InputServices *services = [InputServices sharedServices];
    [services.candidatePanel setGridColumns:[services.preferences integerForKey:HIMPreferenceGridColumns]];
    [services.candidatePanel setSkin:[services.preferences stringForKey:HIMPreferenceSkin]];

    [[NSBundle mainBundle] loadNibNamed:@"PreferencesMenu" owner:app topLevelObjects:nil];

    // librime starts after launch on the main queue (kept synchronous off the
    // first pinyin keystroke); warmUpSession absorbs schema loading there.
    dispatch_async(dispatch_get_main_queue(), ^{
        [services startRimeEngineIfEnabled];
    });

    // Create the server only after preferences, services and menu are ready.
    NSString *identifier = [NSBundle mainBundle].bundleIdentifier;
    NSString *connectionName = [identifier stringByAppendingString:@"_Connection"];
    IMKServer *server = [[IMKServer alloc] initWithName:connectionName bundleIdentifier:identifier];
    (void)server;

    [app run];
    [services.rimeEngine shutdown];
    return 0;
}
