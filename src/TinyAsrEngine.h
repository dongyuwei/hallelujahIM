#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface TinyAsrEngine : NSObject

@property(nonatomic, copy, nullable) void (^onEvents)(NSArray<NSDictionary *> *events, NSUInteger sessionToken);

- (void)startSessionWithLanguage:(NSString *)language
                         asrPath:(NSString *)asrPath
                         vadPath:(NSString *)vadPath
                      completion:(nullable void (^)(BOOL success, NSError *_Nullable error, NSUInteger sessionToken))completion;

- (void)pushSamples:(const float *)samples count:(NSUInteger)count sessionToken:(NSUInteger)sessionToken;
- (void)pushBufferedPCMData:(NSData *)pcmData sessionToken:(NSUInteger)sessionToken;
- (void)finishSessionForToken:(NSUInteger)sessionToken completion:(nullable void (^)(void))completion;
- (void)cancelSession;

- (void)detectLanguageWithSamples:(const float *)samples
                            count:(NSUInteger)count
                          lidPath:(NSString *)lidPath
                          vadPath:(NSString *)vadPath
                       candidates:(NSArray<NSString *> *)candidates
                       completion:(void (^)(NSString *_Nullable language, float probability, int32_t status))completion;

// Synchronous helpers for unit tests (never called from audio threads).
- (nullable NSArray<NSDictionary *> *)pushSamplesSynchronouslyForTesting:(const float *)samples count:(NSUInteger)count;
- (NSArray<NSDictionary *> *)finishSessionSynchronouslyForTesting;

@end

NS_ASSUME_NONNULL_END
