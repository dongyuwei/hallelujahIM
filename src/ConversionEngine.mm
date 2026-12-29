#import "ConversionEngine.h"

#import "FMDB.h"
#import "PinyinSegmenter.h"
#import "SentenceCapitalization.h"
#import <AppKit/NSSpellChecker.h>
#import <JavaScriptCore/JavaScriptCore.h>
#import <MDCDamerauLevenshtein/MDCDamerauLevenshtein.h>

static const NSUInteger kMaxCandidates = 50;
static const NSUInteger kEnglishCandidateLimit = 3;
static NSString *const kPrefixUpperBound = @"\U0010FFFF";
static const NSInteger kWordsDatabaseSchemaVersion = 3;

NSString *HIMSupportDirectory(void) {
    return [[NSHomeDirectory() stringByAppendingPathComponent:@"Library/Application Support"] stringByAppendingPathComponent:@"hallelujah"];
}

// Read-write on purpose: opening a WAL database read-only fails when SQLite
// cannot create -shm, which would misread its schema version and force a copy.
static NSInteger wordsDatabaseSchemaVersionAtPath(NSString *path) {
    FMDatabase *db = [FMDatabase databaseWithPath:path];
    if (![db open]) {
        return -1;
    }
    NSInteger version = [db intForQuery:@"PRAGMA user_version"];
    [db close];
    return version;
}

static NSDictionary *deserializeJSON(NSString *path) {
    if (!path) {
        return nil;
    }
    NSInputStream *inputStream = [[NSInputStream alloc] initWithFileAtPath:path];
    [inputStream open];
    NSDictionary *dict = [NSJSONSerialization JSONObjectWithStream:inputStream options:0 error:nil];
    [inputStream close];
    return [dict isKindOfClass:[NSDictionary class]] ? dict : nil;
}

@implementation ConversionEngine {
    FMDatabaseQueue *_dbQueue;
    FMDatabaseQueue *_subDbQueue;
    dispatch_group_t _prepareGroup;
    NSString *_supportDirectory;
    NSBundle *_resourceBundle;
}

- (instancetype)init {
    return [self initWithSupportDirectory:HIMSupportDirectory() bundle:[NSBundle mainBundle]];
}

- (instancetype)initWithSupportDirectory:(NSString *)supportDirectory bundle:(NSBundle *)bundle {
    self = [super init];
    if (self) {
        _supportDirectory = [supportDirectory copy];
        _resourceBundle = bundle ?: [NSBundle mainBundle];
        [self loadPreparedData];
    }
    return self;
}

+ (NSInteger)expectedDatabaseSchemaVersion {
    return kWordsDatabaseSchemaVersion;
}

+ (NSInteger)schemaVersionOfDatabaseAtPath:(NSString *)path {
    return wordsDatabaseSchemaVersionAtPath(path);
}

- (void)loadPreparedData {
    [self initDatabase];
    [self initSubstitutionDatabase];
    self.substitutions = [self loadSubstitutionsFromDB];
    // JSValue calls stay on the main thread where the JSContext was created.
    self.phonexEncoder = [self getPhonexEncoder];
    [self preloadPhonexDictionaryInBackground];
}

- (void)preloadPhonexDictionaryInBackground {
    dispatch_group_t group = dispatch_group_create();
    _prepareGroup = group;
    dispatch_group_enter(group);
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
        // Atomic property: readers see nil (lookup skipped) or the whole dict.
        self.phonexEncoded = [self getPhonexEncodedWords];
        dispatch_group_leave(group);
    });
}

- (void)waitForPreparedData {
    if (_prepareGroup) {
        dispatch_group_wait(_prepareGroup, DISPATCH_TIME_FOREVER);
    }
}

- (NSString *)resourcePathForName:(NSString *)name extension:(NSString *)extension {
    NSString *path = [_resourceBundle pathForResource:name ofType:extension];
    if (!path) {
        path = [[NSBundle mainBundle] pathForResource:name ofType:extension];
    }
    if (!path) {
        path = [[NSBundle bundleForClass:[self class]] pathForResource:name ofType:extension];
    }
    return path;
}

- (void)initDatabase {
    NSString *supportDir = _supportDirectory;
    NSString *dbPath = [supportDir stringByAppendingPathComponent:@"words_with_frequency_and_translation_and_ipa.sqlite3"];
    NSString *sourcePath = [self resourcePathForName:@"words_with_frequency_and_translation_and_ipa" extension:@"sqlite3"];
    if (!sourcePath) {
        NSLog(@"[Hallelujah] ERROR: words_with_frequency_and_translation_and_ipa.sqlite3 not found");
        return;
    }

    NSFileManager *fileManager = [NSFileManager defaultManager];
    BOOL needsCopy = ![fileManager fileExistsAtPath:dbPath];
    if (!needsCopy && wordsDatabaseSchemaVersionAtPath(dbPath) != kWordsDatabaseSchemaVersion) {
        needsCopy = YES;
    }

    if (needsCopy) {
        [fileManager createDirectoryAtPath:supportDir withIntermediateDirectories:YES attributes:nil error:nil];
        [fileManager removeItemAtPath:dbPath error:nil];
        [fileManager removeItemAtPath:[dbPath stringByAppendingString:@"-wal"] error:nil];
        [fileManager removeItemAtPath:[dbPath stringByAppendingString:@"-shm"] error:nil];
        NSError *error = nil;
        [fileManager copyItemAtPath:sourcePath toPath:dbPath error:&error];
        if (error) {
            NSLog(@"[Hallelujah] ERROR: Failed to copy database: %@", error.localizedDescription);
            if (![fileManager fileExistsAtPath:dbPath]) {
                return;
            }
        }
    }

    _dbQueue = [FMDatabaseQueue databaseQueueWithPath:dbPath];
    if (!_dbQueue) {
        NSLog(@"[Hallelujah] ERROR: Failed to open database at %@", dbPath);
    }
}

- (NSDictionary *)getPhonexEncodedWords {
    return deserializeJSON([self resourcePathForName:@"phonex_encoded_words" extension:@"json"]);
}

- (JSValue *)getPhonexEncoder {
    NSString *scriptPath = [self resourcePathForName:@"phonex" extension:@"js"];
    NSString *scriptString = [NSString stringWithContentsOfFile:scriptPath encoding:NSUTF8StringEncoding error:nil];
    if (!scriptString) {
        NSLog(@"[Hallelujah] ERROR: phonex.js not found or unreadable");
        return nil;
    }
    JSContext *context = [[JSContext alloc] init];
    [context evaluateScript:scriptString];
    return context[@"phonex"];
}

- (void)initSubstitutionDatabase {
    [[NSFileManager defaultManager] createDirectoryAtPath:_supportDirectory withIntermediateDirectories:YES attributes:nil error:nil];
    NSString *dbPath = [_supportDirectory stringByAppendingPathComponent:@"substitutions.sqlite3"];
    _subDbQueue = [FMDatabaseQueue databaseQueueWithPath:dbPath];
    [_subDbQueue inDatabase:^(FMDatabase *db) {
        [db executeUpdate:@"CREATE TABLE IF NOT EXISTS substitutions (key TEXT PRIMARY KEY, value TEXT)"];
    }];
}

- (NSDictionary *)loadSubstitutionsFromDB {
    NSMutableDictionary *dict = [NSMutableDictionary dictionary];
    if (_subDbQueue) {
        [_subDbQueue inDatabase:^(FMDatabase *db) {
            FMResultSet *rs = [db executeQuery:@"SELECT key, value FROM substitutions"];
            while ([rs next]) {
                NSString *key = [rs stringForColumn:@"key"];
                NSString *value = [rs stringForColumn:@"value"];
                if (key && value) {
                    dict[key.lowercaseString] = value;
                }
            }
            [rs close];
        }];
    }
    return [dict copy];
}

- (NSDictionary *)allSubstitutions {
    return self.substitutions ?: @{};
}

- (void)addSubstitution:(NSString *)key value:(NSString *)value {
    if (!_subDbQueue || key.length == 0 || value.length == 0) {
        return;
    }
    NSString *normalizedKey = key.lowercaseString;
    [_subDbQueue inDatabase:^(FMDatabase *db) {
        [db executeUpdate:@"INSERT OR REPLACE INTO substitutions (key, value) VALUES (?, ?)", normalizedKey, value];
    }];
    self.substitutions = [self loadSubstitutionsFromDB];
}

- (void)removeSubstitution:(NSString *)key {
    if (!_subDbQueue || key.length == 0) {
        return;
    }
    NSString *normalizedKey = key.lowercaseString;
    [_subDbQueue inDatabase:^(FMDatabase *db) {
        [db executeUpdate:@"DELETE FROM substitutions WHERE key = ? OR lower(key) = ?", normalizedKey, normalizedKey];
    }];
    self.substitutions = [self loadSubstitutionsFromDB];
}

- (NSMutableArray *)wordsStartsWith:(NSString *)prefix {
    return [self wordsStartsWith:prefix limit:kMaxCandidates];
}

// B-tree range on the BINARY primary key (LIKE '%' cannot use it) and LIMIT keeps
// the ORDER BY sorter bounded. `_` and `%` stay literal characters.
- (NSMutableArray *)wordsStartsWith:(NSString *)prefix limit:(NSUInteger)limit {
    if (!_dbQueue || prefix.length == 0) {
        return [[NSMutableArray alloc] init];
    }
    NSString *lowerPrefix = prefix.lowercaseString;
    NSString *upperBound = [lowerPrefix stringByAppendingString:kPrefixUpperBound];
    NSMutableArray *filtered = [[NSMutableArray alloc] init];
    [_dbQueue inDatabase:^(FMDatabase *db) {
        NSString *sql = @"SELECT word FROM words WHERE word >= ? AND word < ? "
                         "ORDER BY frequency DESC, word ASC LIMIT ?";
        FMResultSet *resultSet = [db executeQuery:sql, lowerPrefix, upperBound, @(limit)];
        while ([resultSet next]) {
            NSString *word = [resultSet stringForColumn:@"word"];
            if (word) {
                [filtered addObject:word];
            }
        }
        [resultSet close];
    }];
    return filtered;
}

- (NSString *)lowercaseNonPinyinInput:(NSString *)input {
    NSString *lower = input.lowercaseString;
    if (lower.length < 4) {
        return nil;
    }
    for (NSUInteger i = 0; i < lower.length; i++) {
        unichar c = [lower characterAtIndex:i];
        if (c < 'a' || c > 'z') {
            return nil;
        }
    }
    return [PinyinSegmenter canFullySegment:lower] ? nil : lower;
}

- (NSArray<NSString *> *)englishCandidatesForNonPinyinInput:(NSString *)input {
    NSString *lower = [self lowercaseNonPinyinInput:input];
    if (!lower) {
        return @[];
    }
    NSMutableArray *words = [[NSMutableArray alloc] init];
    if ([self isDictionaryWord:lower]) {
        [words addObject:lower];
    }
    for (NSString *word in [self wordsStartsWith:lower limit:kEnglishCandidateLimit]) {
        if (![word isEqualToString:lower]) {
            [words addObject:word];
        }
    }
    return [self cloneTypedCase:input ontoWords:[self subarray:words limit:kEnglishCandidateLimit]];
}

- (BOOL)isDictionaryWord:(NSString *)word {
    if (!_dbQueue) {
        return NO;
    }
    __block BOOL found = NO;
    [_dbQueue inDatabase:^(FMDatabase *db) {
        found = [db boolForQuery:@"SELECT 1 FROM words WHERE word = ?", word];
    }];
    return found;
}

- (NSArray<NSString *> *)spellingSuggestionsForNonPinyinInput:(NSString *)input {
    NSString *lower = [self lowercaseNonPinyinInput:input];
    if (lower.length < 5) {
        return @[];
    }
    return [self cloneTypedCase:input ontoWords:[self spellingSuggestionsForInput:lower]];
}

- (NSArray<NSString *> *)cloneTypedCase:(NSString *)input ontoWords:(NSArray<NSString *> *)words {
    if ([input isEqualToString:input.lowercaseString]) {
        return words;
    }
    NSString *lower = input.lowercaseString;
    NSMutableArray *cased = [NSMutableArray array];
    for (NSString *word in words) {
        if ([word hasPrefix:lower]) {
            [cased addObject:[input stringByAppendingString:[word substringFromIndex:lower.length]]];
        } else {
            [cased addObject:word];
        }
    }
    return cased;
}

- (NSArray *)phonexWordsForInput:(NSString *)input {
    if (input.length <= 3) {
        return @[];
    }
    NSArray *bucket = self.phonexEncoded[[self phonexEncode:input]];
    return [self sortByDamerauLevenshteinDistance:bucket inputText:input];
}

- (NSArray<NSString *> *)spellingSuggestionsForInput:(NSString *)input {
    NSMutableArray *result = [NSMutableArray array];
    for (NSString *word in [self phonexWordsForInput:input]) {
        if (![word isEqualToString:input]) {
            [result addObject:word];
        }
    }
    if (result.count < kEnglishCandidateLimit) {
        NSArray *guesses = [[NSSpellChecker sharedSpellChecker] guessesForWordRange:NSMakeRange(0, input.length)
                                                                           inString:input
                                                                           language:@"en"
                                                             inSpellDocumentWithTag:0];
        for (NSString *guess in guesses ?: @[]) {
            if ([guess isEqualToString:input] || [result containsObject:guess]) {
                continue;
            }
            [result addObject:guess];
            if (result.count == kEnglishCandidateLimit) {
                break;
            }
        }
    }
    return [self subarray:result limit:kEnglishCandidateLimit];
}

- (NSString *)phonexEncode:(NSString *)word {
    if (!self.phonexEncoder || word.length == 0) {
        return @"";
    }
    return [[self.phonexEncoder callWithArguments:@[ word ]] toString] ?: @"";
}

- (NSArray *)getTranslations:(NSString *)word {
    if (!_dbQueue) {
        return @[];
    }
    __block NSArray *translation = @[];
    [_dbQueue inDatabase:^(FMDatabase *db) {
        NSString *transStr = [db stringForQuery:@"SELECT translation FROM words WHERE word = ?", word.lowercaseString];
        if (transStr.length > 0) {
            translation = [transStr componentsSeparatedByString:@"|"];
        }
    }];
    return translation;
}

- (NSString *)getPhoneticSymbolOfWord:(NSString *)candidateString {
    if (!_dbQueue || candidateString.length <= 3) {
        return nil;
    }
    __block NSString *ipa = nil;
    NSString *word = candidateString.lowercaseString;
    [_dbQueue inDatabase:^(FMDatabase *db) {
        FMResultSet *rs = [db executeQuery:@"SELECT ipa FROM words WHERE word = ?", word];
        if ([rs next]) {
            ipa = [rs stringForColumn:@"ipa"];
        }
        [rs close];
    }];
    return ipa;
}

- (NSString *)getAnnotation:(NSString *)word {
    NSString *input = word.lowercaseString;
    if (!_dbQueue || input.length == 0) {
        return @"";
    }
    __block NSString *translationStr = nil;
    __block NSString *ipa = nil;
    [_dbQueue inDatabase:^(FMDatabase *db) {
        FMResultSet *rs = [db executeQuery:@"SELECT translation, ipa FROM words WHERE word = ?", input];
        if ([rs next]) {
            translationStr = [rs stringForColumn:@"translation"];
            if (input.length > 3) {
                ipa = [rs stringForColumn:@"ipa"];
            }
        }
        [rs close];
    }];
    if (translationStr.length == 0) {
        return @"";
    }
    NSArray *translation = [translationStr componentsSeparatedByString:@"|"];
    if (ipa.length > 0) {
        return [[@[ [NSString stringWithFormat:@"[%@]", ipa] ] arrayByAddingObjectsFromArray:translation] componentsJoinedByString:@"\n"];
    }
    return [translation componentsJoinedByString:@"\n"];
}

- (NSArray *)sortByDamerauLevenshteinDistance:(NSArray *)original inputText:(NSString *)text {
    NSMutableArray *mutableArray = [NSMutableArray new];
    for (NSString *word in original) {
        NSUInteger distance = [text mdc_levenshteinDistanceTo:word];
        if (distance <= 3) {
            [mutableArray addObject:@{@"w" : word, @"d" : @(distance)}];
        }
    }
    NSSortDescriptor *descriptor = [[NSSortDescriptor alloc] initWithKey:@"d" ascending:YES];
    NSArray *sorted = [mutableArray sortedArrayUsingDescriptors:@[ descriptor ]];
    NSMutableArray *result = [NSMutableArray new];
    for (NSDictionary *obj in sorted) {
        [result addObject:obj[@"w"]];
    }
    return result;
}

- (NSArray<NSString *> *)spellCheckerGuessesForInput:(NSString *)buffer {
    return [[NSSpellChecker sharedSpellChecker] guessesForWordRange:NSMakeRange(0, buffer.length)
                                                           inString:buffer
                                                           language:@"en"
                                             inSpellDocumentWithTag:0]
               ?: @[];
}

- (NSString *)spellCheckerCorrectionForInput:(NSString *)buffer {
    return [[NSSpellChecker sharedSpellChecker] correctionForWordRange:NSMakeRange(0, buffer.length)
                                                              inString:buffer
                                                              language:@"en"
                                                inSpellDocumentWithTag:0];
}

- (NSArray *)getSuggestionOfSpellChecker:(NSString *)buffer {
    if (!buffer.length)
        return @[];
    return [self mergeGuesses:[self spellCheckerGuessesForInput:buffer] forInput:buffer];
}

- (NSArray *)mergeGuesses:(NSArray *)result forInput:(NSString *)buffer {
    NSArray *phonexWords = [self phonexWordsForInput:buffer];
    if (phonexWords.count > 0) {
        NSMutableArray *merged = [NSMutableArray arrayWithArray:[self subarray:result limit:4]];
        [merged addObjectsFromArray:[self subarray:phonexWords limit:4]];
        return merged;
    }
    return result;
}

- (NSArray *)subarray:(NSArray *)array limit:(NSUInteger)limit {
    return [array subarrayWithRange:NSMakeRange(0, MIN(array.count, limit))];
}

// Stored pinyin rows are pre-capped at kMaxCandidates by build-sqlite.py.
- (NSArray<NSString *> *)pinyinWordsForKey:(NSString *)pinyin {
    if (!_dbQueue || pinyin.length == 0) {
        return @[];
    }
    __block NSArray<NSString *> *words = @[];
    [_dbQueue inDatabase:^(FMDatabase *db) {
        FMResultSet *rs = [db executeQuery:@"SELECT words FROM cedict_pinyin WHERE pinyin = ?", pinyin];
        if ([rs next]) {
            NSString *joined = [rs stringForColumn:@"words"];
            if (joined.length > 0) {
                words = [joined componentsSeparatedByString:@"\n"];
            }
        }
        [rs close];
    }];
    return words;
}

- (NSArray<NSString *> *)pinyinWordsForInput:(NSString *)pinyin {
    NSArray<NSString *> *words = [self pinyinWordsForKey:pinyin];
    if (words.count > 0) {
        return words;
    }

    // Try explicit ü spellings before interpreting ue/yue: dianyuelv is dian + yue + lü.
    NSMutableString *key = [pinyin mutableCopy];
    for (NSString *pattern in @[ @"([nl])[vü]", @"([nl])y?u(?=e)" ]) {
        if ([key replaceOccurrencesOfString:pattern
                                 withString:@"$1u:"
                                    options:NSRegularExpressionSearch
                                      range:NSMakeRange(0, key.length)]) {
            words = [self pinyinWordsForKey:key];
            if (words.count > 0) {
                break;
            }
        }
    }
    return words;
}

- (NSString *)sentenceSpellingForInput:(NSString *)input
                            candidates:(NSArray<NSString *> *)candidates
                       checkCorrection:(BOOL)checkCorrection {
    for (NSString *candidate in candidates) {
        if (candidate.length == input.length && ![candidate isEqualToString:input] && [candidate.lowercaseString isEqualToString:input])
            return candidate;
    }
    // Prefix completions bypass spell checking. Accept only changes of case.
    if (checkCorrection && input.length >= 3) {
        NSString *correction = [self spellCheckerCorrectionForInput:input];
        if (![correction isEqualToString:input] && [correction.lowercaseString isEqualToString:input])
            return correction;
    }
    return HIMUppercaseInitial(input);
}

- (NSArray *)getCandidates:(NSString *)originalInput {
    return [self getCandidates:originalInput capitalizeInitial:NO];
}

- (NSArray<NSString *> *)getCandidates:(NSString *)originalInput capitalizeInitial:(BOOL)capitalizeInitial {
    if (!originalInput.length)
        return @[];

    NSString *buffer = originalInput.lowercaseString;
    BOOL capitalize = capitalizeInitial && [originalInput isEqualToString:buffer];
    NSArray<NSString *> *words = [self wordsStartsWith:buffer];
    NSArray<NSString *> *spellings = words;
    BOOL hasPrefixMatches = words.count > 0;
    if (!hasPrefixMatches) {
        if (capitalize) {
            // Keep all guesses for casing, even when the phonex merge truncates the list.
            spellings = [self spellCheckerGuessesForInput:buffer];
            words = [self mergeGuesses:spellings forInput:buffer];
        } else {
            // Preserve the existing spell-checker/Phonex fallback when not auto-capitalizing.
            words = [self getSuggestionOfSpellChecker:buffer];
        }
    }
    NSString *typed =
        capitalize ? [self sentenceSpellingForInput:buffer candidates:spellings checkCorrection:hasPrefixMatches] : [originalInput copy];
    NSMutableArray<NSString *> *result = [NSMutableArray arrayWithObject:typed];
    NSString *substitution = self.substitutions[buffer];
    NSArray *pinyin = [self pinyinWordsForInput:buffer];
    if (capitalize) {
        for (NSString *word in words) {
            NSString *lower = word.lowercaseString;
            if ([lower isEqualToString:buffer])
                continue;
            [result addObject:[word isEqualToString:lower] ? HIMUppercaseInitial(word) : word];
        }
        [result addObjectsFromArray:pinyin];
    } else {
        NSMutableArray *matches = [words mutableCopy];
        [matches addObjectsFromArray:pinyin];
        if (!capitalizeInitial && substitution)
            [matches insertObject:substitution atIndex:0];
        [matches removeObject:buffer];
        [result addObjectsFromArray:[self cloneTypedCase:originalInput ontoWords:matches]];
    }
    // Keep expansions out of both automatic and typed prefix casing at a sentence start.
    if (capitalizeInitial && substitution)
        [result insertObject:substitution atIndex:1];
    NSArray *candidates = [self subarray:result limit:kMaxCandidates];
    return [[NSOrderedSet orderedSetWithArray:candidates] array];
}

@end
