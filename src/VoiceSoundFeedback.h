#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, VoiceSoundCue) {
    VoiceSoundCueStart = 0,
    VoiceSoundCueStop = 1,
    VoiceSoundCueError = 2,
};

@interface VoiceSoundFeedback : NSObject

- (instancetype)initWithDefaults:(NSUserDefaults *)defaults;

+ (NSData *)wavDataForCue:(VoiceSoundCue)cue;

- (void)warmUp;
- (void)playStart;
- (void)playStop;
- (void)playError;

@end

NS_ASSUME_NONNULL_END
