#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface VoiceAudioCapture : NSObject

@property(nonatomic, copy, nullable) void (^onConfigurationChange)(void);

+ (void)requestMicrophoneAccess:(void (^)(BOOL granted))completion;

- (BOOL)startWithPCMHandler:(void (^)(NSData *pcmFloat32, float rms))handler error:(NSError *_Nullable *_Nullable)error;
- (void)stop;
- (BOOL)isRunning;

@end

NS_ASSUME_NONNULL_END
