#import "CandidatePanel.h"
#import "InputApplicationDelegate.h"
#import "InputServices.h"
#import "PreferenceKeys.h"
#import "RimeEngine.h"
#import <Carbon/Carbon.h>
#import <Cocoa/Cocoa.h>
#import <InputMethodKit/InputMethodKit.h>

static const unsigned char kInstallLocation[] = "/Library/Input Methods/hallelujah.app";
static NSString *const kSourceID = @"github.dongyuwei.inputmethod.hallelujahInputMethod";

static void registerInputSource(void) {
    CFURLRef installedLocationURL =
        CFURLCreateFromFileSystemRepresentation(NULL, kInstallLocation, strlen((const char *)kInstallLocation), NO);
    if (installedLocationURL) {
        TISRegisterInputSource(installedLocationURL);
        CFRelease(installedLocationURL);
        NSLog(@"Registered input source from %s", kInstallLocation);
    }
}

static void activateInputSource(void) {
    CFArrayRef sourceList = TISCreateInputSourceList(NULL, true);
    for (int i = 0; i < CFArrayGetCount(sourceList); ++i) {
        TISInputSourceRef inputSource = (TISInputSourceRef)(CFArrayGetValueAtIndex(sourceList, i));
        NSString *sourceID = (__bridge NSString *)(TISGetInputSourceProperty(inputSource, kTISPropertyInputSourceID));
        if ([sourceID isEqualToString:kSourceID]) {
            TISEnableInputSource(inputSource);
            NSLog(@"Enabled input source: %@", sourceID);
            CFBooleanRef isSelectable = (CFBooleanRef)TISGetInputSourceProperty(inputSource, kTISPropertyInputSourceIsSelectCapable);
            if (isSelectable && CFBooleanGetValue(isSelectable)) {
                TISSelectInputSource(inputSource);
                NSLog(@"Selected input source: %@", sourceID);
            }
        }
    }
    if (sourceList) {
        CFRelease(sourceList);
    }
}

static void deactivateInputSource(void) {
    CFArrayRef sourceList = TISCreateInputSourceList(NULL, true);
    for (int i = (int)CFArrayGetCount(sourceList); i > 0; --i) {
        TISInputSourceRef inputSource = (TISInputSourceRef)(CFArrayGetValueAtIndex(sourceList, i - 1));
        NSString *sourceID = (__bridge NSString *)(TISGetInputSourceProperty(inputSource, kTISPropertyInputSourceID));
        if ([sourceID isEqualToString:kSourceID]) {
            TISDeselectInputSource(inputSource);
            TISDisableInputSource(inputSource);
            NSLog(@"Deselected and disabled input source: %@", sourceID);
        }
    }
    if (sourceList) {
        CFRelease(sourceList);
    }
}

int main(int argc, char *argv[]) {
    NSLog(@"[Hallelujah] version %@ built %@", [InputApplicationDelegate buildVersion], [InputApplicationDelegate buildDate] ?: @"unknown");

    if (argc > 1 && !strcmp("--deactivate", argv[1])) {
        deactivateInputSource();
        return 0;
    }
    if (argc > 1 && !strcmp("--install", argv[1])) {
        registerInputSource();
        [NSThread sleepForTimeInterval:0.5];
        activateInputSource();
        return 0;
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
