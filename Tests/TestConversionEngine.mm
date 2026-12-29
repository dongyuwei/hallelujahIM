
#import "ConversionEngine.h"
#import "FMDB.h"
#import <JavaScriptCore/JavaScriptCore.h>
#import <XCTest/XCTest.h>

@interface RecordingConversionEngine : ConversionEngine
@property NSArray *suggestions;
@end

@implementation RecordingConversionEngine

- (NSArray *)getSuggestionOfSpellChecker:(NSString *)buffer {
    self.suggestions = [super getSuggestionOfSpellChecker:buffer];
    return self.suggestions;
}

@end

// Stable spellings independent of the system spell checker's language and version.
@interface SpellingTestEngine : ConversionEngine
@property(nonatomic, copy) NSArray<NSString *> *prefixes;
@property(nonatomic, copy) NSArray<NSString *> *guesses;
@property(nonatomic, copy) NSString *correction;
@property(nonatomic) NSUInteger correctionQueries;
@end

@implementation SpellingTestEngine
- (NSMutableArray *)wordsStartsWith:(NSString *)prefix {
    return [self.prefixes mutableCopy] ?: [NSMutableArray array];
}

- (NSArray *)spellCheckerGuessesForInput:(NSString *)buffer {
    return self.guesses ?: @[ @"iPhone", @"iPad", @"macOS", @"awesome", @"Awesome" ];
}

- (NSString *)spellCheckerCorrectionForInput:(NSString *)buffer {
    self.correctionQueries++;
    return self.correction;
}

- (NSArray *)phonexWordsForInput:(NSString *)input {
    return self.guesses ? @[ @"makes" ] : @[];
}
@end

@interface TestConversionEngine : XCTestCase
@property RecordingConversionEngine *engine;
@property NSString *supportDir;

@end

@implementation TestConversionEngine

- (void)setUp {
    self.supportDir =
        [NSTemporaryDirectory() stringByAppendingPathComponent:[@"him-engine-test-" stringByAppendingString:[NSUUID UUID].UUIDString]];
    self.engine = [[RecordingConversionEngine alloc] initWithSupportDirectory:self.supportDir
                                                                       bundle:[NSBundle bundleForClass:[self class]]];
    [self.engine waitForPreparedData];
}

- (void)tearDown {
    [self.engine waitForPreparedData];
    self.engine = nil;
    [[NSFileManager defaultManager] removeItemAtPath:self.supportDir error:nil];
}

- (void)testWordsStartsWith {
    NSArray *words = [self.engine wordsStartsWith:@"tes"];
    XCTAssertEqual(words.count, 50U); // capped at the panel's candidate limit
    NSArray *words5 = [words subarrayWithRange:NSMakeRange(0, 5)];
    XCTAssertTrue([[words5 componentsJoinedByString:@";"] isEqualToString:@"test;testing;tests;tested;testimonials"]);
    NSArray *words10 = [words subarrayWithRange:NSMakeRange(0, 10)];
    XCTAssertTrue([[words10 componentsJoinedByString:@";"]
        isEqualToString:@"test;testing;tests;tested;testimonials;testimony;testament;tester;testified;testers"]);
}

// The prefix lookup is a B-tree range (`word >= prefix AND word < prefix +
// U+10FFFF`) rather than LIKE: same words, but it uses idx_word instead of
// scanning all 140k rows.
- (void)testWordsStartsWithRangeBoundaries {
    // a whole word that is also a prefix is itself the first match
    XCTAssertTrue([[[self.engine wordsStartsWith:@"in"] objectAtIndex:0] isEqualToString:@"in"]);
    // the range is exact: nothing that sorts after the prefix leaks in
    NSArray *testamentWords = [self.engine wordsStartsWith:@"testament"];
    XCTAssertEqual(testamentWords.count, 3U);
    for (NSString *word in testamentWords) {
        XCTAssertTrue([word hasPrefix:@"testament"]);
    }
    XCTAssertEqual([self.engine wordsStartsWith:@"notaword"].count, 0U);
    XCTAssertEqual([self.engine wordsStartsWith:@"zz"].count, 5U);
    // non-ASCII input must not break the range bound
    XCTAssertEqual([self.engine wordsStartsWith:@"日本語"].count, 0U);
    XCTAssertEqual([self.engine wordsStartsWith:@"caFé"].count, 0U);
}

- (void)testWordsStartsWithFoldsCase {
    NSArray *upper = [self.engine wordsStartsWith:@"TES"];
    NSArray *lower = [self.engine wordsStartsWith:@"tes"];
    XCTAssertTrue([upper isEqualToArray:lower]);
}

// LIKE treated `_` and `%` from the typed prefix as wildcards; a range query
// treats them as literal characters.
- (void)testWordsStartsWithTreatsWildcardsLiterally {
    XCTAssertEqual([self.engine wordsStartsWith:@"a_c"].count, 0U);
    XCTAssertEqual([self.engine wordsStartsWith:@"a%c"].count, 0U);
}

- (void)testWordsStartsWithLimit {
    NSArray *words = [self.engine wordsStartsWith:@"tes" limit:5];
    XCTAssertEqual(words.count, 5U);
    XCTAssertTrue([[words componentsJoinedByString:@";"] isEqualToString:@"test;testing;tests;tested;testimonials"]);
    XCTAssertEqual([self.engine wordsStartsWith:@"notaword" limit:5].count, 0U);
}

// Non-pinyin letters from four characters on can offer English completions.
- (void)testEnglishCandidatesForNonPinyinInput {
    NSArray *hello = [self.engine englishCandidatesForNonPinyinInput:@"hello"];
    XCTAssertEqualObjects(hello.firstObject, @"hello");

    NSArray *consid = [self.engine englishCandidatesForNonPinyinInput:@"consid"];
    XCTAssertEqual(consid.count, 3U);
    XCTAssertTrue([[consid firstObject] hasPrefix:@"consid"]);

    // full pinyin keeps the panel Chinese-first
    XCTAssertEqualObjects([self.engine englishCandidatesForNonPinyinInput:@"zhongwen"], @[]);
    XCTAssertEqualObjects([self.engine englishCandidatesForNonPinyinInput:@"women"], @[]);
    // short strings are too ambiguous (every sh- start passes through them)
    XCTAssertEqualObjects([self.engine englishCandidatesForNonPinyinInput:@"ok"], @[]);
    XCTAssertEqualObjects([self.engine englishCandidatesForNonPinyinInput:@"sh"], @[]);
    // the gate sits at four letters, so three-letter words stay Chinese-first
    XCTAssertEqualObjects([self.engine englishCandidatesForNonPinyinInput:@"the"], @[]);
    // the pinyin delimiter is not a letter
    XCTAssertEqualObjects([self.engine englishCandidatesForNonPinyinInput:@"wo'men"], @[]);
    XCTAssertEqualObjects([self.engine englishCandidatesForNonPinyinInput:@""], @[]);
    // no prefix match: not this method's business (spelling suggestions follow)
    XCTAssertEqualObjects([self.engine englishCandidatesForNonPinyinInput:@"conectivity"], @[]);
    XCTAssertEqualObjects([self.engine englishCandidatesForNonPinyinInput:@"qzwxec"], @[]);
}

// Rime keeps the typed case, so the gate runs on the lowercased input and
// clones the typed case onto the prefix matches (Tes -> Test, Testing).
- (void)testEnglishCandidatesPreserveTypedCase {
    NSArray *words = [self.engine englishCandidatesForNonPinyinInput:@"Hello"];
    XCTAssertEqual(words.count, 2U);
    XCTAssertEqualObjects(words, (@[ @"Hello", @"Hellos" ]));

    NSArray *upper = [self.engine englishCandidatesForNonPinyinInput:@"BOOK"];
    XCTAssertEqual(upper.count, 3U);
    XCTAssertEqualObjects(upper, (@[ @"BOOK", @"BOOKs", @"BOOKmark" ]));
}

// The typed word, when it is a dictionary word, is offered first even though
// longer completions outrank it in frequency - otherwise space would commit a
// word the user never typed (book -> books, star -> start).
- (void)testExactDictionaryWordIsOfferedFirst {
    NSArray *book = [self.engine englishCandidatesForNonPinyinInput:@"book"];
    XCTAssertEqualObjects(book, (@[ @"book", @"books", @"bookmark" ]));

    NSArray *star = [self.engine englishCandidatesForNonPinyinInput:@"star"];
    XCTAssertEqualObjects(star, (@[ @"star", @"start", @"started" ]));

    NSArray *right = [self.engine englishCandidatesForNonPinyinInput:@"right"];
    XCTAssertEqualObjects(right, (@[ @"right", @"rights", @"righteous" ]));
}

// Pinyin spelling guesses are offered from five letters on.
- (void)testSpellingSuggestionsForNonPinyinInput {
    NSArray *words = [self.engine spellingSuggestionsForNonPinyinInput:@"conectivity"];
    XCTAssertLessThanOrEqual(words.count, 3U);
    XCTAssertTrue([words containsObject:@"connectivity"]);
    XCTAssertEqualObjects(words.firstObject, @"connectivity");

    // gated like the prefix lookup, and only from five letters on: short
    // abbreviations (zme, dagn) stay Chinese-first
    XCTAssertEqualObjects([self.engine spellingSuggestionsForNonPinyinInput:@"zhongwen"], @[]);
    XCTAssertEqualObjects([self.engine spellingSuggestionsForNonPinyinInput:@"ok"], @[]);
    XCTAssertEqualObjects([self.engine spellingSuggestionsForNonPinyinInput:@"wo'men"], @[]);
    XCTAssertEqualObjects([self.engine spellingSuggestionsForNonPinyinInput:@"zme"], @[]);
    XCTAssertEqualObjects([self.engine spellingSuggestionsForNonPinyinInput:@"dagn"], @[]);
    XCTAssertLessThanOrEqual([self.engine spellingSuggestionsForNonPinyinInput:@"qzwxec"].count, 3U);
}

// Long shorthand can still offer English rows; PinyinCandidateRows decides
// whether strong pinyin puts three Chinese candidates ahead of them.
- (void)testLongPinyinShorthandStillOffersEnglishRows {
    XCTAssertGreaterThan([self.engine englishCandidatesForNonPinyinInput:@"shenm"].count, 0U);
    XCTAssertGreaterThan([self.engine spellingSuggestionsForNonPinyinInput:@"weishenm"].count, 0U);
}

- (void)testPhonexEncode {
    JSValue *phonexFunc = self.engine.phonexEncoder;
    XCTAssertTrue([[[phonexFunc callWithArguments:@[ @"test" ]] toString] isEqualToString:@"T23"]);

    XCTAssertTrue([[[phonexFunc callWithArguments:@[ @"courage" ]] toString]
        isEqualToString:[[phonexFunc callWithArguments:@[ @"cerrage" ]] toString]]);

    XCTAssertTrue([[[phonexFunc callWithArguments:@[ @"kerrage" ]] toString]
        isEqualToString:[[phonexFunc callWithArguments:@[ @"cerrage" ]] toString]]);

    XCTAssertTrue([[[phonexFunc callWithArguments:@[ @"inderpendent" ]] toString]
        isEqualToString:[[phonexFunc callWithArguments:@[ @"independent" ]] toString]]);

    XCTAssertTrue([[[phonexFunc callWithArguments:@[ @"aosome" ]] toString]
        isEqualToString:[[phonexFunc callWithArguments:@[ @"awesome" ]] toString]]);

    XCTAssertTrue([[[phonexFunc callWithArguments:@[ @"ausome" ]] toString]
        isEqualToString:[[phonexFunc callWithArguments:@[ @"awesome" ]] toString]]);
}

- (void)testGetTranslations {
    NSArray *translations = [self.engine getTranslations:@"test"];
    XCTAssertTrue([[translations objectAtIndex:0] isEqualToString:@"n. 考验；试验；测试"]);
    XCTAssertTrue([[translations objectAtIndex:1] isEqualToString:@"vt. 试验；测试；接受测验"]);
}

- (void)testGetPhoneticSymbolOfWord {
    NSString *ipa = [self.engine getPhoneticSymbolOfWord:@"test"];
    XCTAssertTrue([ipa isEqualToString:@"tɛst"]);
}

- (void)testGetAnnotation {
    NSString *annotation = [self.engine getAnnotation:@"test"];
    NSArray *list = @[ @"[tɛst]", @"n. 考验；试验；测试", @"vt. 试验；测试；接受测验" ];
    XCTAssertTrue([[list componentsJoinedByString:@"\n"] isEqualToString:annotation]);
}

- (void)testGetAnnotationOfUpperCaseWord {
    NSString *annotation = [self.engine getAnnotation:@"Test"];
    NSArray *list = @[ @"[tɛst]", @"n. 考验；试验；测试", @"vt. 试验；测试；接受测验" ];
    XCTAssertTrue([[list componentsJoinedByString:@"\n"] isEqualToString:annotation]);
}

- (void)testGetSuggestionOfSpellChecker {
    NSArray *suggestions = [self.engine getSuggestionOfSpellChecker:@"aosome"];
    XCTAssertTrue([[suggestions componentsJoinedByString:@";"] isEqualToString:@"Amos;assume;awesome;assumes"]);

    NSArray *suggestions2 = [self.engine getSuggestionOfSpellChecker:@"Ausome"];
    XCTAssertTrue([[suggestions2 componentsJoinedByString:@";"] isEqualToString:@"Assume;Amos;ASME;assume;awesome;outcome"]);

    NSArray *suggestions3 = [self.engine getSuggestionOfSpellChecker:@"kerrage"];
    XCTAssertTrue([[suggestions3 componentsJoinedByString:@";"] isEqualToString:@"Kerrie;kerne;courage;carriage"]);

    NSArray *suggestions4 = [self.engine getSuggestionOfSpellChecker:@"cerrage"];
    XCTAssertTrue([[suggestions4 componentsJoinedByString:@";"] isEqualToString:@"courage;courage;carriage"]);

    NSArray *suggestions5 = [self.engine getSuggestionOfSpellChecker:@"Awsome"];
    XCTAssertTrue([[suggestions5 componentsJoinedByString:@";"] isEqualToString:@"Awesome;awesome;assume"]);
}

- (void)assertCeshiCandidatesForInput:(NSString *)input {
    NSArray *candidates = [self.engine getCandidates:input];
    XCTAssertEqualObjects(candidates.firstObject, input);

    // Check Phonex before deduplication: macOS can suggest the same words first.
    NSArray *phonex = @[ @"cash", @"case", @"cases", @"cisco" ];
    NSArray *suggestions = self.engine.suggestions;
    XCTAssertGreaterThanOrEqual(suggestions.count, phonex.count);
    if (suggestions.count < phonex.count) {
        return;
    }
    NSUInteger guessCount = suggestions.count - phonex.count;
    XCTAssertLessThanOrEqual(guessCount, 4U);
    XCTAssertEqualObjects([suggestions subarrayWithRange:NSMakeRange(guessCount, phonex.count)], phonex);

    NSMutableOrderedSet *expected = [NSMutableOrderedSet orderedSetWithObject:input];
    for (NSString *guess in [suggestions subarrayWithRange:NSMakeRange(0, guessCount)]) {
        [expected addObject:[guess hasPrefix:@"ceshi"] ? [input stringByAppendingString:[guess substringFromIndex:input.length]] : guess];
    }
    [expected addObjectsFromArray:phonex];
    NSArray *translations = @[
        @"测试", @"to test (machinery etc)", @"to test (students)", @"test", @"quiz", @"exam", @"beta (software)", @"侧室", @"sideroom",
        @"concubine", @"策士", @"strategist", @"counsellor on military strategy", @"策试",
        @"imperial exam involving writing essay on policy 策論|策论"
    ];
    [expected addObjectsFromArray:translations];
    XCTAssertEqualObjects(candidates, expected.array);
}

- (void)testGetCandidates {
    NSArray *candidates = [self.engine getCandidates:@"tes"];
    XCTAssertTrue(candidates.count == 50);
    NSArray *words5 = [candidates subarrayWithRange:NSMakeRange(0, 5)];
    XCTAssertTrue([[words5 componentsJoinedByString:@";"] isEqualToString:@"tes;test;testing;tests;tested"]);

    [self assertCeshiCandidatesForInput:@"ceshi"];

    NSArray *candidates3 = [self.engine getCandidates:@"awsome"];
    XCTAssertTrue(candidates3.count == 4);
    NSArray *words4 = [candidates3 subarrayWithRange:NSMakeRange(0, 4)];
    XCTAssertTrue([[words4 componentsJoinedByString:@","] isEqualToString:@"awsome,awesome,assume,assumes"]);
}

- (void)testGetCandidatesWithUpperCaseInput {
    NSArray *candidates = [self.engine getCandidates:@"Tes"];
    XCTAssertTrue(candidates.count == 50);
    NSArray *words5 = [candidates subarrayWithRange:NSMakeRange(0, 5)];
    XCTAssertTrue([[words5 componentsJoinedByString:@";"] isEqualToString:@"Tes;Test;Testing;Tests;Tested"]);

    [self assertCeshiCandidatesForInput:@"Ceshi"];

    NSArray *candidates3 = [self.engine getCandidates:@"Awsome"];
    XCTAssertTrue(candidates3.count == 4);
    NSArray *words4 = [candidates3 subarrayWithRange:NSMakeRange(0, 4)];
    XCTAssertTrue([[words4 componentsJoinedByString:@","] isEqualToString:@"Awsome,awesome,assume,assumes"]);
}

- (void)testSentenceCapitalizationPreservesSuggestedCase {
    SpellingTestEngine *engine = [[SpellingTestEngine alloc] initWithSupportDirectory:self.supportDir
                                                                               bundle:[NSBundle bundleForClass:[self class]]];
    NSArray *candidates = [engine getCandidates:@"iphnoe" capitalizeInitial:YES];
    XCTAssertEqualObjects(candidates, (@[ @"Iphnoe", @"iPhone", @"iPad", @"macOS", @"Awesome" ]));
    XCTAssertEqualObjects([engine getCandidates:@"iphone" capitalizeInitial:YES].firstObject, @"iPhone");
    XCTAssertEqualObjects([engine getCandidates:@"IPhone" capitalizeInitial:YES].firstObject, @"IPhone");
    [engine waitForPreparedData];
}

- (void)testSentenceCapitalizationChecksCaseBeforeTruncatingSuggestions {
    SpellingTestEngine *engine = [[SpellingTestEngine alloc] initWithSupportDirectory:self.supportDir
                                                                               bundle:[NSBundle bundleForClass:[self class]]];
    engine.guesses = @[ @"Marcos", @"tacos", @"camos", @"mamos", @"macOS" ];
    XCTAssertFalse([[engine getSuggestionOfSpellChecker:@"macos"] containsObject:@"macOS"]);
    XCTAssertEqualObjects([engine getCandidates:@"macos" capitalizeInitial:YES].firstObject, @"macOS");
    XCTAssertEqualObjects([engine getCandidates:@"macos"].firstObject, @"macos");
    XCTAssertEqual(engine.correctionQueries, 0U);
    [engine waitForPreparedData];
}

- (void)testSentenceCapitalizationChecksCaseDespitePrefixMatches {
    SpellingTestEngine *engine = [[SpellingTestEngine alloc] initWithSupportDirectory:self.supportDir
                                                                               bundle:[NSBundle bundleForClass:[self class]]];
    engine.prefixes = @[ @"ipaddress" ];
    engine.correction = @"iPad";
    XCTAssertEqualObjects([engine getCandidates:@"ipad" capitalizeInitial:YES], (@[ @"iPad", @"Ipaddress" ]));
    XCTAssertEqualObjects([engine getCandidates:@"ipad"].firstObject, @"ipad");
    XCTAssertEqualObjects([engine getCandidates:@"IPad" capitalizeInitial:YES].firstObject, @"IPad");
    XCTAssertEqual(engine.correctionQueries, 1U);
    engine.correction = @"iPod";
    XCTAssertEqualObjects([engine getCandidates:@"ipad" capitalizeInitial:YES].firstObject, @"Ipad");
    engine.correction = nil;
    XCTAssertEqualObjects([engine getCandidates:@"ipad" capitalizeInitial:YES].firstObject, @"Ipad");
    [engine waitForPreparedData];
}

- (void)testSentenceCapitalizationKeepsExpansionSeparateFromPrefixMatches {
    [self.engine addSubstitution:@"tes" value:@"test"];
    NSArray *words = [self.engine getCandidates:@"tes" capitalizeInitial:YES];
    XCTAssertEqualObjects([words subarrayWithRange:NSMakeRange(0, 3)], (@[ @"Tes", @"test", @"Test" ]));
    XCTAssertEqualObjects([self.engine getCandidates:@"Tes" capitalizeInitial:YES][1], @"test");
    XCTAssertEqualObjects([self.engine getCandidates:@"Tes"][1], @"Test");
}

- (void)testGetPinyinCandidates {
    NSArray *candidates = [self.engine getCandidates:@"xihongshi"];
    XCTAssertTrue(candidates.count == 4);
    NSArray *words3 = [candidates subarrayWithRange:NSMakeRange(0, 3)];
    XCTAssertTrue([[words3 componentsJoinedByString:@";"] isEqualToString:@"xihongshi;西红柿;tomato"]);

    NSArray *candidates2 = [self.engine getCandidates:@"xhs"];
    XCTAssertTrue(candidates2.count == 26);
    NSArray *words = [candidates2 subarrayWithRange:NSMakeRange(0, 26)];
    XCTAssertTrue([[words componentsJoinedByString:@";"]
        isEqualToString:
            @"xhs;新华社;Xinhua News Agency;西红柿;tomato;CL:隻|只;循环赛;round-robin tournament;新化市;Xinhua city in Hunan;新会市;Xinhui "
            @"city in Guangdong;消火栓;fire hydrant;猩红色;scarlet (color);兴化市;Xinghua county level city in Taizhou 泰州;蟹黄水;crab "
            @"roe;crab spawn;(used for crab meat in general);血红素;hemoglobin;须后水;aftershave"]);
}

- (void)testPinyinCandidatesForUmlautU {
    for (NSString *input in @[ @"nvedai", @"nuedai", @"nyuedai", @"nüedai" ]) {
        NSArray *candidates = [self.engine getCandidates:input];
        XCTAssertEqualObjects(candidates.firstObject, input);
        XCTAssertTrue([candidates containsObject:@"虐待"], @"%@", candidates);
        XCTAssertTrue([candidates containsObject:@"to abuse"], @"%@", candidates);
    }
    XCTAssertTrue([[self.engine getCandidates:@"zhanlue"] containsObject:@"strategy"]);
    XCTAssertTrue([[self.engine getCandidates:@"lvelve"] containsObject:@"略略"]);
    XCTAssertTrue([[self.engine getCandidates:@"lvelue"] containsObject:@"略略"]);
    XCTAssertTrue([[self.engine getCandidates:@"lvse"] containsObject:@"green"]);
}

- (void)testExplicitUmlautPreservesPrecedingYue {
    for (NSString *input in @[ @"dianyuelv", @"dianyuelü" ]) {
        NSArray *candidates = [self.engine getCandidates:input];
        XCTAssertEqualObjects(candidates.firstObject, input);
        XCTAssertTrue([candidates containsObject:@"点阅率"], @"%@", candidates);
        XCTAssertTrue([candidates containsObject:@"click-through rate (for websites or online advertisements)"], @"%@", candidates);
    }
}

- (void)testLueKeepsBothEntriesAndDeduplicatesMeanings {
    NSArray *candidates = [self.engine getCandidates:@"lue"];
    XCTAssertEqualObjects(candidates.firstObject, @"lue");
    XCTAssertTrue([candidates containsObject:@"略"]);
    XCTAssertTrue([candidates containsObject:@"掠"]);
    NSCountedSet *counts = [[NSCountedSet alloc] initWithArray:candidates];
    XCTAssertEqual([counts countForObject:@"to rob"], 1U);
    XCTAssertEqual([counts countForObject:@"to plunder"], 1U);
}

- (void)testPinyinCandidatesPreserveExactSpellings {
    XCTAssertTrue([[self.engine getCandidates:@"sanyue"] containsObject:@"March"]);
    NSArray *candidates = [self.engine getCandidates:@"luse"];
    XCTAssertTrue([candidates containsObject:@"卢瑟"]);
    XCTAssertFalse([candidates containsObject:@"绿色"]);
}

- (void)testGetPhonexEncodedWordsLoadsJSON {
    NSDictionary *encodedWords = [self.engine getPhonexEncodedWords];
    XCTAssertNotNil(encodedWords);
    XCTAssertGreaterThan(encodedWords.count, 0U);
}

// The phonex dictionary is preloaded on a background queue, so the properties
// are nil until -waitForPreparedData returns; the lookups that use them have to
// work afterwards.
- (void)testPreparedDataLoadsThePhonexDictionary {
    [self.engine waitForPreparedData];
    XCTAssertNotNil(self.engine.phonexEncoded);
    XCTAssertGreaterThan(self.engine.phonexEncoded.count, 0U);
    XCTAssertNotNil(self.engine.phonexEncoder);
}

// phonexEncode wrapper around the JavaScriptCore function.
- (void)testPhonexEncodeWrapper {
    [self.engine waitForPreparedData];
    XCTAssertEqualObjects([self.engine phonexEncode:@"test"], @"T23");
    XCTAssertEqualObjects([self.engine phonexEncode:@"courage"], [self.engine phonexEncode:@"cerrage"]);
}

#pragma mark - Bundled database and migration

// CI runs on a clean runner, so Application Support starts empty and
// initDatabase: always takes the "copy the bundled database" branch. A schema
// version that disagrees with the code is therefore invisible to CI while
// breaking every existing install: the copy is replaced on every launch, or -
// after a table rename that forgot to bump the version - the pinyin rows
// silently disappear for users who already had a copy. These tests pin the
// contract that dictionary/build-sqlite.py and ConversionEngine must keep.
- (NSString *)bundledDatabasePath {
    NSString *path = [[NSBundle bundleForClass:[self class]] pathForResource:@"words_with_frequency_and_translation_and_ipa"
                                                                      ofType:@"sqlite3"];
    XCTAssertNotNil(path, @"the app bundle must ship the words database");
    return path;
}

- (void)testBundledDatabaseSchemaVersionMatchesTheAppsExpectation {
    XCTAssertEqual([ConversionEngine schemaVersionOfDatabaseAtPath:[self bundledDatabasePath]],
                   [ConversionEngine expectedDatabaseSchemaVersion]);
}

- (void)testBundledDatabaseHasCedictPinyinAndNoDeadSchema {
    FMDatabase *db = [FMDatabase databaseWithPath:[self bundledDatabasePath]];
    XCTAssertTrue([db open]);
    XCTAssertTrue([db tableExists:@"words"]);
    XCTAssertTrue([db tableExists:@"cedict_pinyin"]);
    XCTAssertFalse([db tableExists:@"ngrams"], @"the unused ngrams table is not referenced by src/");
    XCTAssertFalse([db tableExists:@"pinyin"], @"the pre-rename name of cedict_pinyin must not ship");
    XCTAssertEqual([db intForQuery:@"SELECT count(*) FROM sqlite_master WHERE type='index' AND name='idx_word'"], 0,
                   @"idx_word duplicates the PRIMARY KEY's implicit index");
    [db close];
}

// Read-write probe must read the schema version under both journal modes.
- (void)testSchemaVersionProbeHandlesEveryJournalMode {
    for (NSString *mode in @[ @"DELETE", @"WAL" ]) {
        NSString *path = [self.supportDir stringByAppendingPathComponent:[NSString stringWithFormat:@"schema-probe-%@.sqlite3", mode]];

        FMDatabase *db = [FMDatabase databaseWithPath:path];
        XCTAssertTrue([db open]);
        NSString *appliedMode = [db stringForQuery:[NSString stringWithFormat:@"PRAGMA journal_mode = %@", mode]];
        XCTAssertEqualObjects(appliedMode.uppercaseString, mode);
        [db executeUpdate:@"PRAGMA user_version = 7"];
        XCTAssertEqual([db intForQuery:@"PRAGMA user_version"], 7);
        [db close];

        XCTAssertEqual([ConversionEngine schemaVersionOfDatabaseAtPath:path], 7, @"journal mode %@", mode);
    }
}

- (void)testSchemaVersionProbeReportsUnreadableDatabase {
    NSString *missing = [self.supportDir stringByAppendingPathComponent:@"missing-dir/nope.sqlite3"];
    XCTAssertEqual([ConversionEngine schemaVersionOfDatabaseAtPath:missing], -1);
}

- (void)testSubstitutionsAreCaseInsensitivePersistentAndRemovable {
    [self.engine addSubstitution:@"YEM" value:@"you expand me"];
    XCTAssertEqualObjects(self.engine.substitutions[@"yem"], @"you expand me");
    XCTAssertEqualObjects(self.engine.allSubstitutions[@"yem"], @"you expand me");
    XCTAssertTrue([[self.engine getCandidates:@"yem"] containsObject:@"you expand me"]);

    [self.engine addSubstitution:@"yem" value:@"second expansion"];
    XCTAssertEqual(self.engine.allSubstitutions.count, 1U);

    ConversionEngine *reloaded = [[ConversionEngine alloc] initWithSupportDirectory:self.supportDir
                                                                             bundle:[NSBundle bundleForClass:[self class]]];
    XCTAssertEqualObjects([reloaded allSubstitutions][@"yem"], @"second expansion");

    [self.engine removeSubstitution:@"YEM"];
    XCTAssertEqual(self.engine.allSubstitutions.count, 0U);
    XCTAssertFalse([[self.engine getCandidates:@"yem"] containsObject:@"second expansion"]);
}

@end
