#import <Foundation/Foundation.h>

@class JSValue;

FOUNDATION_EXPORT NSString *HIMSupportDirectory(void);

@interface ConversionEngine : NSObject

// Default support directory is ~/Library/Application Support/hallelujah; tests
// pass an isolated directory and resource bundle so user data is untouched.
- (instancetype)init;
- (instancetype)initWithSupportDirectory:(NSString *)supportDirectory bundle:(NSBundle *)bundle NS_DESIGNATED_INITIALIZER;

// Schema version the bundled database is expected to carry, and the version
// stored in the database at `path` (-1 when it cannot be read). initDatabase
// replaces the copy in Application Support whenever the two disagree.
+ (NSInteger)expectedDatabaseSchemaVersion;
+ (NSInteger)schemaVersionOfDatabaseAtPath:(NSString *)path;

// Blocks until the background phonex dictionary preload has finished. Runtime
// lookups skip an unloaded dictionary; tests use it for deterministic state.
- (void)waitForPreparedData;

- (NSMutableArray *)wordsStartsWith:(NSString *)prefix;
- (NSMutableArray *)wordsStartsWith:(NSString *)prefix limit:(NSUInteger)limit;

// Up to three English prefix completions for pinyin-mode letters that cannot
// be complete pinyin. The typed word itself leads when it is in the dictionary.
// Inputs shorter than four letters or non-letter input get nothing.
- (NSArray<NSString *> *)englishCandidatesForNonPinyinInput:(NSString *)input;

// Spelling suggestions for non-pinyin input (five letters and up): phonex +
// edit distance first, then system spell-checker guesses up to three total.
- (NSArray<NSString *> *)spellingSuggestionsForNonPinyinInput:(NSString *)input;

- (NSString *)phonexEncode:(NSString *)word;
- (NSArray *)getTranslations:(NSString *)word;
- (NSString *)getPhoneticSymbolOfWord:(NSString *)candidateString;
- (NSString *)getAnnotation:(NSString *)word;
- (NSArray *)sortByDamerauLevenshteinDistance:(NSArray *)original inputText:(NSString *)text;

// English-mode fallback: system spell-checker guesses merged with up to four
// phonex suggestions (or the raw spell-checker list when phonex has no match).
- (NSArray *)getSuggestionOfSpellChecker:(NSString *)buffer;
- (NSArray *)getCandidates:(NSString *)originalInput;
- (NSArray<NSString *> *)getCandidates:(NSString *)originalInput capitalizeInitial:(BOOL)capitalizeInitial;
- (NSDictionary *)getPhonexEncodedWords;

- (NSDictionary *)allSubstitutions;
- (void)addSubstitution:(NSString *)key value:(NSString *)value;
- (void)removeSubstitution:(NSString *)key;

@property NSDictionary *substitutions;
@property NSDictionary *phonexEncoded;
@property JSValue *phonexEncoder;

@end
