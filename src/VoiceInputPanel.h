#import <Cocoa/Cocoa.h>

NS_ASSUME_NONNULL_BEGIN

@interface VoiceInputPanel : NSObject

- (void)showNearClient:(nullable id)client;
- (void)hide;
- (void)updateWithStatus:(NSString *)status
        committedPreview:(NSString *)committedPreview
             partialText:(NSString *)partialText
                progress:(nullable NSNumber *)progressFraction
                   level:(float)level;

@end

NS_ASSUME_NONNULL_END
