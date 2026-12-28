#import "VoiceLanguageCatalog.h"
#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT NSString *const HIMVoiceVADModelFileName;
FOUNDATION_EXPORT NSString *const HIMVoiceDownloadSourceAuto;
FOUNDATION_EXPORT NSString *const HIMVoiceDownloadSourceMirror;
FOUNDATION_EXPORT NSString *const HIMVoiceDownloadSourceGitHub;

@interface VoiceModelManager : NSObject

- (instancetype)init;
- (instancetype)initWithUserModelDirectory:(NSString *)userModelDirectory bundle:(NSBundle *)bundle NS_DESIGNATED_INITIALIZER;

@property(nonatomic, readonly, copy) NSString *userModelDirectory;

- (nullable NSString *)installedPathForModelFile:(NSString *)fileName;
- (BOOL)hasModelsForLanguage:(NSString *)language;
- (NSString *)localStatusDescriptionForLanguage:(NSString *)language;

- (void)cancelDownload;

- (void)ensureModelFiles:(NSArray<NSString *> *)fileNames
                   label:(NSString *)label
        sourcePreference:(NSString *)sourcePreference
                progress:(nullable void (^)(double fraction, NSString *status))progress
              completion:(nullable void (^)(BOOL success, NSError *_Nullable error))completion;

- (void)ensureModelsForLanguage:(NSString *)language
               sourcePreference:(NSString *)sourcePreference
                       progress:(nullable void (^)(double fraction, NSString *status))progress
                     completion:(nullable void (^)(BOOL success, NSError *_Nullable error))completion;

+ (NSArray<NSString *> *)sourceOrderForPreference:(NSString *)sourcePreference;
+ (nullable NSURL *)downloadURLForGzFileName:(NSString *)gzFileName source:(NSString *)source;
+ (NSUInteger)expectedRawSizeForModelFile:(NSString *)fileName;
+ (NSString *)expectedSHA256ForModelFile:(NSString *)fileName;

@end

NS_ASSUME_NONNULL_END
