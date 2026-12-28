#import "InputServices.h"

#import "CandidatePanel.h"
#import "ConversionEngine.h"
#import "PreferenceKeys.h"
#import "RimeEngine.h"
#import "TinyAsrEngine.h"
#import "VoiceInputService.h"
#import "VoiceModelManager.h"

@implementation InputServices {
    VoiceInputService *_voiceInputService;
}

+ (instancetype)sharedServices {
    static InputServices *shared;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        shared = [[InputServices alloc] initWithPreferences:[NSUserDefaults standardUserDefaults]
                                           conversionEngine:[[ConversionEngine alloc] init]
                                                 rimeEngine:[[RimeEngine alloc] init]
                                             candidatePanel:[[CandidatePanel alloc] init]];
    });
    return shared;
}

- (instancetype)initWithPreferences:(NSUserDefaults *)preferences
                   conversionEngine:(ConversionEngine *)conversionEngine
                         rimeEngine:(RimeEngine *)rimeEngine
                     candidatePanel:(CandidatePanel *)candidatePanel {
    self = [super init];
    if (self) {
        _preferences = preferences;
        _conversionEngine = conversionEngine;
        _rimeEngine = rimeEngine;
        _candidatePanel = candidatePanel;
        HIMRegisterDefaultPreferences(preferences);
    }
    return self;
}

- (VoiceInputService *)voiceInputService {
    if (!_voiceInputService) {
        _voiceInputService = [[VoiceInputService alloc] initWithPreferences:self.preferences
                                                               modelManager:[[VoiceModelManager alloc] init]
                                                                  asrEngine:[[TinyAsrEngine alloc] init]];
    }
    return _voiceInputService;
}

- (void)startRimeEngineIfEnabled {
    if (![self.preferences boolForKey:HIMPreferenceEnablePinyinInput]) {
        return;
    }
    NSString *sharedDataDir = [[[NSBundle mainBundle] sharedSupportPath] stringByAppendingPathComponent:@"rime-data"];
    if (![[NSFileManager defaultManager] fileExistsAtPath:sharedDataDir]) {
        sharedDataDir = [[NSBundle mainBundle] pathForResource:@"rime-data" ofType:nil];
    }
    if (!sharedDataDir) {
        NSLog(@"[Hallelujah] ERROR: rime-data not found in bundle");
        return;
    }
    NSString *userDataDir = [HIMSupportDirectory() stringByAppendingPathComponent:@"rime"];
    [self.rimeEngine startWithSharedDataDir:sharedDataDir userDataDir:userDataDir];
    [self.rimeEngine warmUpSession];
}

@end
