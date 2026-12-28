#import <Foundation/Foundation.h>

@class CandidatePanel;
@class ConversionEngine;
@class RimeEngine;
@class VoiceInputService;

@interface InputServices : NSObject

@property(nonatomic, strong, readonly) NSUserDefaults *preferences;
@property(nonatomic, strong, readonly) ConversionEngine *conversionEngine;
@property(nonatomic, strong, readonly) RimeEngine *rimeEngine;
@property(nonatomic, strong, readonly) CandidatePanel *candidatePanel;
@property(nonatomic, strong, readonly) VoiceInputService *voiceInputService;

+ (instancetype)sharedServices;

- (instancetype)initWithPreferences:(NSUserDefaults *)preferences
                   conversionEngine:(ConversionEngine *)conversionEngine
                         rimeEngine:(RimeEngine *)rimeEngine
                     candidatePanel:(CandidatePanel *)candidatePanel NS_DESIGNATED_INITIALIZER;
- (instancetype)init NS_UNAVAILABLE;

- (void)startRimeEngineIfEnabled;

@end
