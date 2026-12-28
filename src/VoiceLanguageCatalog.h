#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT NSString *const HIMVoiceAutoLanguage;
FOUNDATION_EXPORT NSString *const HIMVoiceLIDModelFileName;

@interface VoiceLanguageCatalog : NSObject

+ (NSArray<NSDictionary<NSString *, id> *> *)allLanguages;
+ (nullable NSString *)modelFileForLanguageCode:(NSString *)code;
+ (NSString *)displayNameForLanguageCode:(NSString *)code;
+ (nullable NSString *)languageCodeForDisplayName:(NSString *)displayName;
+ (NSString *)modelGroupNameForFile:(NSString *)fileName;
+ (NSArray<NSString *> *)allLanguageCodes;
+ (NSArray<NSString *> *)sanitizedAutoCandidateCodesFromCSV:(nullable NSString *)csv;

+ (NSUInteger)expectedRawSizeForModelFile:(NSString *)fileName;
+ (NSString *)expectedSHA256ForModelFile:(NSString *)fileName;

@end

NS_ASSUME_NONNULL_END
