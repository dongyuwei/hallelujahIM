#import <Foundation/Foundation.h>

@class TinyAsrEngine;
@class VoiceModelManager;

NS_ASSUME_NONNULL_BEGIN

@interface VoiceInputService : NSObject

@property(nonatomic, readonly, getter=isActive) BOOL active;
@property(nonatomic, readonly, getter=isRecording) BOOL recording;
@property(nonatomic, strong, readonly) VoiceModelManager *modelManager;

- (instancetype)initWithPreferences:(NSUserDefaults *)preferences
                       modelManager:(VoiceModelManager *)modelManager
                          asrEngine:(TinyAsrEngine *)asrEngine NS_DESIGNATED_INITIALIZER;

- (void)toggleWithClient:(nullable id)client;
- (void)startWithClient:(nullable id)client;
- (void)stopAndFinish;
- (void)cancel;

@end

NS_ASSUME_NONNULL_END
