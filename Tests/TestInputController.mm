#import "CandidatePanel.h"
#import "ConversionEngine.h"
#import "InputController.h"
#import "InputServices.h"
#import "PreferenceKeys.h"
#import "RimeEngine.h"
#import "RimeTestSupport.h"
#import "SentenceCapitalization.h"
#import <InputMethodKit/InputMethodKit.h>
#import <XCTest/XCTest.h>

@interface MockTextClient : NSObject
@property(nonatomic, strong) NSMutableArray<NSString *> *insertedTexts;
@property(nonatomic, strong) NSMutableArray<NSAttributedString *> *markedTexts;
@property(nonatomic, copy) NSString *context;
@property(nonatomic) NSRange selection;
@property(nonatomic) BOOL denyContext;
@property(nonatomic) BOOL throwOnContext;
@property(nonatomic, copy) NSString *returnedContext;
@property(nonatomic) NSRange requestedRange;
@property(nonatomic) NSUInteger selectionReads;
@end

@implementation MockTextClient

- (instancetype)init {
    self = [super init];
    if (self) {
        _insertedTexts = [NSMutableArray array];
        _markedTexts = [NSMutableArray array];
        _selection = NSMakeRange(NSNotFound, 0);
    }
    return self;
}

- (void)insertText:(id)text replacementRange:(NSRange)replacementRange {
    NSString *str = [text isKindOfClass:[NSAttributedString class]] ? [(NSAttributedString *)text string] : text;
    [_insertedTexts addObject:[str copy] ?: @""];
}

- (void)setMarkedText:(id)text selectionRange:(NSRange)selectionRange replacementRange:(NSRange)replacementRange {
    NSAttributedString *attr =
        [text isKindOfClass:[NSAttributedString class]] ? text : [[NSAttributedString alloc] initWithString:text ?: @""];
    [_markedTexts addObject:attr];
}

- (void)attributesForCharacterIndex:(NSInteger)index lineHeightRectangle:(NSRectPointer)lineHeightRectangle {
    if (lineHeightRectangle) {
        *lineHeightRectangle = NSMakeRect(100, 500, 0, 20);
    }
}

- (NSRange)selectedRange {
    self.selectionReads++;
    return self.selection;
}

- (NSAttributedString *)attributedSubstringFromRange:(NSRange)range {
    self.requestedRange = range;
    if (self.throwOnContext)
        [NSException raise:NSRangeException format:@"Context changed"];
    if (self.returnedContext)
        return [[NSAttributedString alloc] initWithString:self.returnedContext];
    if (self.denyContext || !self.context || NSMaxRange(range) > self.context.length) {
        return nil;
    }
    return [[NSAttributedString alloc] initWithString:[self.context substringWithRange:range]];
}

- (void)overrideKeyboardWithKeyboardNamed:(NSString *)keyboardName {
}

@end

@interface TestInputController : XCTestCase
@property(nonatomic, strong) NSString *supportDir;
@property(nonatomic, strong) NSString *defaultsSuite;
@property(nonatomic, strong) NSUserDefaults *preferences;
@property(nonatomic, strong) ConversionEngine *engine;
@property(nonatomic, strong) RimeEngine *unstartedRime;
@property(nonatomic, strong) CandidatePanel *panel;
@property(nonatomic, strong) InputController *controller;
@property(nonatomic, strong) MockTextClient *client;
@end

@implementation TestInputController

- (void)setUp {
    [NSApplication sharedApplication];
    self.supportDir =
        [NSTemporaryDirectory() stringByAppendingPathComponent:[@"him-ic-test-" stringByAppendingString:[NSUUID UUID].UUIDString]];
    self.defaultsSuite = [@"him-ic-defaults-" stringByAppendingString:[NSUUID UUID].UUIDString];
    self.preferences = [[NSUserDefaults alloc] initWithSuiteName:self.defaultsSuite];
    [self.preferences removePersistentDomainForName:self.defaultsSuite];
    self.engine = [[ConversionEngine alloc] initWithSupportDirectory:self.supportDir bundle:[NSBundle bundleForClass:[self class]]];
    [self.engine waitForPreparedData];
    self.unstartedRime = [[RimeEngine alloc] init];
    self.panel = [[CandidatePanel alloc] init];
    self.controller = [self controllerWithRimeEngine:self.unstartedRime];
    self.client = [[MockTextClient alloc] init];
    [self.controller activateServer:self.client];
}

- (void)tearDown {
    [self.panel hide];
    [self.engine waitForPreparedData];
    self.controller = nil;
    self.engine = nil;
    [self.preferences removePersistentDomainForName:self.defaultsSuite];
    self.preferences = nil;
    [[NSFileManager defaultManager] removeItemAtPath:self.supportDir error:nil];
}

- (InputController *)controllerWithRimeEngine:(RimeEngine *)rimeEngine {
    InputServices *services = [[InputServices alloc] initWithPreferences:self.preferences
                                                        conversionEngine:self.engine
                                                              rimeEngine:rimeEngine
                                                          candidatePanel:self.panel];
    return [[InputController alloc] initWithServices:services];
}

static NSEvent *KeyDown(unsigned short keyCode, NSString *characters) {
    return [NSEvent keyEventWithType:NSEventTypeKeyDown
                            location:NSZeroPoint
                       modifierFlags:0
                           timestamp:0
                        windowNumber:0
                             context:nil
                          characters:characters
         charactersIgnoringModifiers:characters.lowercaseString
                           isARepeat:NO
                             keyCode:keyCode];
}

static NSEvent *FlagsChanged(unsigned short keyCode, NSEventModifierFlags flags) {
    return [NSEvent keyEventWithType:NSEventTypeFlagsChanged
                            location:NSZeroPoint
                       modifierFlags:flags
                           timestamp:0
                        windowNumber:0
                             context:nil
                          characters:@""
         charactersIgnoringModifiers:@""
                           isARepeat:NO
                             keyCode:keyCode];
}

- (void)typeString:(NSString *)string {
    for (NSUInteger i = 0; i < string.length; i++) {
        NSString *ch = [string substringWithRange:NSMakeRange(i, 1)];
        [self.controller handleEvent:KeyDown(0, ch) client:self.client];
    }
}

- (void)tapRightCommandWithFlagsOnRelease:(NSEventModifierFlags)flags {
    [self.controller handleEvent:FlagsChanged(54, NSEventModifierFlagCommand) client:self.client];
    [self.controller handleEvent:FlagsChanged(54, flags) client:self.client];
}

- (void)testSentenceCapitalizationContext {
    XCTAssertTrue(HIMShouldCapitalizeAtContext(@"", YES));
    XCTAssertTrue(HIMShouldCapitalizeAtContext(@"  ", YES));
    XCTAssertTrue(HIMShouldCapitalizeAtContext(@"Hello world. ", YES));
    XCTAssertTrue(HIMShouldCapitalizeAtContext(@"Are you here? ", YES));
    XCTAssertTrue(HIMShouldCapitalizeAtContext(@"Hello! ", YES));
    XCTAssertTrue(HIMShouldCapitalizeAtContext(@"End of paragraph\n  ", NO));
    XCTAssertTrue(HIMShouldCapitalizeAtContext(@"He said \"Hi!\" ", YES));
    XCTAssertFalse(HIMShouldCapitalizeAtContext(@"Hello ", YES));
    XCTAssertFalse(HIMShouldCapitalizeAtContext(@"example.", YES));
    XCTAssertFalse(HIMShouldCapitalizeAtContext(@"Mr. ", YES));
    XCTAssertFalse(HIMShouldCapitalizeAtContext(@"e.g. ", YES));
    XCTAssertFalse(HIMShouldCapitalizeAtContext(@"  ", NO));
    XCTAssertFalse(HIMShouldCapitalizeAtContext(nil, YES));
    XCTAssertFalse(HIMShouldCapitalizeAtContext(@"", NO));
    XCTAssertFalse(HIMShouldCapitalizeAtContext(@"(etc. ", YES));
    XCTAssertFalse(HIMShouldCapitalizeAtContext(@"(Mr. ", YES));
    XCTAssertFalse(HIMShouldCapitalizeAtContext(@"\"Mr. \" ", YES));
    XCTAssertFalse(HIMShouldCapitalizeAtContext(@"[“U.S.”] ", YES));
    XCTAssertFalse(HIMShouldCapitalizeAtContext(@"'Dr.' ", YES));
    XCTAssertTrue(HIMShouldCapitalizeAtContext(@"[Hello!] ", YES));
    XCTAssertTrue(HIMShouldCapitalizeAtContext(@"{\"'Really?'\"} \"", YES));
    XCTAssertTrue(HIMShouldCapitalizeAtContext(@"\"Hello. \" ", YES));
    XCTAssertFalse(HIMShouldCapitalizeAtContext(@"[Hello!]", YES));
}

- (void)testSentenceCapitalizationRequiresAnInsertionPoint {
    XCTAssertFalse(HIMShouldCapitalizeClient([NSObject new]));
    XCTAssertFalse(HIMShouldCapitalizeClient(self.client)); // NSNotFound
    self.client.selection = NSMakeRange(0, 3);
    XCTAssertFalse(HIMShouldCapitalizeClient(self.client));
    self.client.context = @"Hi! world";
    self.client.selection = NSMakeRange(4, 5);
    XCTAssertFalse(HIMShouldCapitalizeClient(self.client));
    self.client.selection = NSMakeRange(4, 0);
    XCTAssertTrue(HIMShouldCapitalizeClient(self.client));
    self.client.returnedContext = @"";
    XCTAssertFalse(HIMShouldCapitalizeClient(self.client));
    self.client.throwOnContext = YES;
    XCTAssertFalse(HIMShouldCapitalizeClient(self.client));
}

- (void)testSentenceCapitalizationBoundsUTF16Context {
    NSString *spaces = [@"" stringByPaddingToLength:32 withString:@" " startingAtIndex:0];
    self.client.context = [@"x" stringByAppendingString:spaces];
    self.client.selection = NSMakeRange(33, 0);
    XCTAssertFalse(HIMShouldCapitalizeClient(self.client));
    XCTAssertTrue(NSEqualRanges(self.client.requestedRange, NSMakeRange(1, 32)));

    self.client.context = [@"😀" stringByAppendingString:[[spaces substringToIndex:29] stringByAppendingString:@"! "]];
    // A client may expand the range to avoid splitting the leading surrogate pair.
    self.client.returnedContext = self.client.context;
    XCTAssertFalse(HIMShouldCapitalizeClient(self.client));
    XCTAssertTrue(NSEqualRanges(self.client.requestedRange, NSMakeRange(1, 32)));
    self.client.returnedContext = nil;
    self.client.context = @"😀 Hello! ";
    self.client.selection = NSMakeRange(self.client.context.length, 0);
    XCTAssertTrue(HIMShouldCapitalizeClient(self.client));
}

- (void)testSentenceCapitalizationPreservesSubstitutionPreeditAndCommit {
    [self.preferences setBool:YES forKey:HIMPreferenceAutoCapitalizeSentences];
    self.client.selection = NSMakeRange(0, 0);
    NSDictionary *expansions = @{@"you" : @"you@example.com", @"ec" : @"echo hi", @"ph" : @"iPhone", @"hi" : @"hello"};
    for (NSString *key in expansions) {
        [self.engine addSubstitution:key value:expansions[key]];
        [self typeString:key];
        NSArray *candidates = [self.controller valueForKey:@"_candidates"];
        XCTAssertEqualObjects(candidates[1], expansions[key]);
        XCTAssertTrue([self.controller handleEvent:KeyDown(124, @"\uF703") client:self.client]);
        XCTAssertEqualObjects(self.client.markedTexts.lastObject.string, expansions[key]);
        XCTAssertTrue([self.controller handleEvent:KeyDown(36, @"\r") client:self.client]);
        XCTAssertEqualObjects(self.client.insertedTexts.lastObject, expansions[key]);
    }
}

- (void)testSentenceCapitalizationRespectsTypedCaseAndBackspace {
    XCTAssertFalse([self.preferences boolForKey:HIMPreferenceAutoCapitalizeSentences]);
    [self.preferences setBool:YES forKey:HIMPreferenceAutoCapitalizeSentences];
    self.client.selection = NSMakeRange(0, 0);
    for (NSString *word in @[ @"iPhone", @"iPad", @"macOS", @"hELLo", @"IPad" ]) {
        [self typeString:word];
        XCTAssertEqualObjects(self.client.markedTexts.lastObject.string, word);
        XCTAssertTrue([self.controller handleEvent:KeyDown(36, @"\r") client:self.client]);
        XCTAssertEqualObjects(self.client.insertedTexts.lastObject, word);
    }
    [self typeString:@"heL"];
    XCTAssertTrue([self.controller handleEvent:KeyDown(51, @"\b") client:self.client]);
    XCTAssertEqualObjects(self.client.markedTexts.lastObject.string, @"He");
    XCTAssertEqual(self.client.selectionReads, 6U);
}

- (void)testSentenceCapitalizationOfSpellingSuggestions {
    [self.preferences setBool:YES forKey:HIMPreferenceAutoCapitalizeSentences];
    self.client.selection = NSMakeRange(0, 0);
    [self typeString:@"awsome"];
    NSArray *candidates = [self.controller valueForKey:@"_candidates"];
    XCTAssertTrue([candidates containsObject:@"Awesome"]);
    XCTAssertFalse([candidates containsObject:@"awesome"]);
    XCTAssertEqualObjects(candidates.firstObject, @"Awsome");
}

- (void)testSentenceCapitalizationUsesClientContextAndPreference {
    [self.preferences setBool:YES forKey:HIMPreferenceAutoCapitalizeSentences];
    self.client.context = @"";
    self.client.selection = NSMakeRange(0, 0);
    [self typeString:@"hello"];
    XCTAssertEqualObjects(self.client.markedTexts.lastObject.string, @"Hello");
    XCTAssertTrue([self.controller handleEvent:KeyDown(49, @" ") client:self.client]);
    XCTAssertEqualObjects(self.client.insertedTexts.lastObject, @"Hello ");

    self.client.context = @"Hello ";
    self.client.selection = NSMakeRange(self.client.context.length, 0);
    [self typeString:@"world"];
    XCTAssertEqualObjects(self.client.markedTexts.lastObject.string, @"world");
    XCTAssertTrue([self.controller handleEvent:KeyDown(47, @".") client:self.client]);
    XCTAssertEqualObjects(self.client.insertedTexts.lastObject, @"world.");

    self.client.context = @"Hello world. ";
    self.client.selection = NSMakeRange(self.client.context.length, 0);
    [self typeString:@"how"];
    XCTAssertEqualObjects(self.client.markedTexts.lastObject.string, @"How");
    NSArray<NSString *> *candidates = [self.controller valueForKey:@"_candidates"];
    XCTAssertTrue([candidates.firstObject hasPrefix:@"H"]);
    XCTAssertTrue([self.controller handleEvent:KeyDown(49, @" ") client:self.client]);

    [self.preferences setBool:NO forKey:HIMPreferenceAutoCapitalizeSentences];
    self.client.context = @"";
    self.client.selection = NSMakeRange(0, 0);
    [self typeString:@"hello"];
    XCTAssertEqualObjects(self.client.markedTexts.lastObject.string, @"hello");
}

- (void)testSentenceCapitalizationSkipsUnavailableContext {
    [self.preferences setBool:YES forKey:HIMPreferenceAutoCapitalizeSentences];
    self.client.context = @"Hello world. ";
    self.client.selection = NSMakeRange(self.client.context.length, 0);
    self.client.denyContext = YES;
    [self typeString:@"hello"];
    XCTAssertEqualObjects(self.client.markedTexts.lastObject.string, @"hello");
}

- (void)testTypingSendsOneMarkedTextPerKeyAndSpaceCommitsOnce {
    XCTAssertTrue([self.controller handleEvent:KeyDown(17, @"t") client:self.client]);
    XCTAssertTrue([self.controller handleEvent:KeyDown(14, @"e") client:self.client]);
    XCTAssertEqual(self.client.markedTexts.count, 2U, @"each key must update marked text at most once");
    XCTAssertEqualObjects(self.client.markedTexts.lastObject.string, @"te");
    XCTAssertEqual(self.client.insertedTexts.count, 0U);

    XCTAssertTrue([self.controller handleEvent:KeyDown(49, @" ") client:self.client]);
    XCTAssertEqual(self.client.insertedTexts.count, 1U);
    XCTAssertTrue([self.client.insertedTexts.firstObject hasSuffix:@" "]);
    XCTAssertFalse(self.panel.isVisible);
}

- (void)testSmartEnglishOffersTranslationsForASCIIUmlautSpellings {
    for (NSString *input in @[ @"nvedai", @"nuedai", @"nyuedai", @"dianyuelv" ]) {
        [self typeString:input];
        XCTAssertEqualObjects(self.client.markedTexts.lastObject.string, input);
        NSArray *candidates = [self.controller valueForKey:@"_candidates"];
        XCTAssertEqualObjects(candidates.firstObject, input);
        if ([input isEqualToString:@"dianyuelv"]) {
            XCTAssertTrue([candidates containsObject:@"点阅率"], @"%@", candidates);
            XCTAssertTrue([candidates containsObject:@"click-through rate (for websites or online advertisements)"], @"%@", candidates);
        } else {
            XCTAssertTrue([candidates containsObject:@"虐待"], @"%@", candidates);
            XCTAssertTrue([candidates containsObject:@"to abuse"], @"%@", candidates);
        }
        XCTAssertTrue([self.controller handleEvent:KeyDown(53, @"\x1b") client:self.client]);
    }
}

- (void)testDigitSelectionCommitsSelectedCandidateOnlyOnce {
    [self typeString:@"tes"];
    NSArray *candidates = [self.controller valueForKey:@"_candidates"];
    XCTAssertGreaterThan(candidates.count, 1U);
    NSInteger index = [self.panel indexForDigit:2];
    XCTAssertTrue(index != NSNotFound && index < (NSInteger)candidates.count);
    NSString *expected = candidates[index];

    XCTAssertTrue([self.controller handleEvent:KeyDown(19, @"2") client:self.client]);
    XCTAssertEqual(self.client.insertedTexts.count, 1U);
    NSString *expectedCommit =
        [self.preferences boolForKey:HIMPreferenceCommitWordWithSpace] ? [expected stringByAppendingString:@" "] : expected;
    XCTAssertEqualObjects(self.client.insertedTexts.firstObject, expectedCommit);
}

- (void)testPunctuationCommitsBufferWithPunctuationOnce {
    [self typeString:@"hello"];
    NSUInteger countBefore = self.client.insertedTexts.count;
    XCTAssertTrue([self.controller handleEvent:KeyDown(41, @";") client:self.client]);
    XCTAssertEqual(self.client.insertedTexts.count, countBefore + 1);
    XCTAssertTrue([self.client.insertedTexts.lastObject hasSuffix:@";"]);
}

- (void)testEmptyCharactersDoesNotCrashOrCorruptState {
    NSEvent *empty = KeyDown(17, @"");
    XCTAssertFalse([self.controller handleEvent:empty client:self.client]);
    [self typeString:@"ok"];
    XCTAssertEqualObjects([[self.client.markedTexts lastObject] string], @"ok");
}

- (void)testCapsLockDoesNotBlockRightCommandSwitchAndRawModePassesKeysThrough {
    [self tapRightCommandWithFlagsOnRelease:NSEventModifierFlagCapsLock];
    // Pinyin disabled -> raw English, which passes keyDowns through unhandled.
    XCTAssertFalse([self.controller handleEvent:KeyDown(0, @"a") client:self.client]);
    XCTAssertEqual(self.client.markedTexts.count, 0U);

    [self tapRightCommandWithFlagsOnRelease:NSEventModifierFlagCapsLock];
    XCTAssertTrue([self.controller handleEvent:KeyDown(0, @"a") client:self.client]);
}

- (void)testModeSwitchFlushesBufferedEnglishWithoutSpace {
    [self typeString:@"hel"];
    self.client.insertedTexts = [NSMutableArray array];
    [self tapRightCommandWithFlagsOnRelease:0];
    XCTAssertEqual(self.client.insertedTexts.count, 1U);
    XCTAssertEqualObjects(self.client.insertedTexts.firstObject, @"hel");
}

- (void)testEscAndDeactivateClearInlineMarkedTextAndAllowRepeatingString {
    [self typeString:@"ab"];
    NSUInteger count = self.client.markedTexts.count;
    XCTAssertTrue([self.controller handleEvent:KeyDown(53, @"\u001b") client:self.client]);
    XCTAssertEqual(self.client.markedTexts.count, count + 1);
    XCTAssertEqualObjects(self.client.markedTexts.lastObject.string, @"");
    XCTAssertEqual(self.client.insertedTexts.count, 0U);

    [self typeString:@"ab"];
    XCTAssertEqualObjects(self.client.markedTexts.lastObject.string, @"ab");
    [self.controller deactivateServer:self.client];
    XCTAssertEqualObjects(self.client.markedTexts.lastObject.string, @"");
    XCTAssertFalse(self.panel.isVisible);
}

- (void)testBackspaceToEmptyClearsMarkedTextAndLeavesCleanState {
    [self typeString:@"a"];
    XCTAssertTrue([self.controller handleEvent:KeyDown(51, @"\b") client:self.client]);
    XCTAssertFalse(self.panel.isVisible);
    // Typing the same first letter again must still be delivered to the client.
    NSUInteger before = self.client.markedTexts.count;
    [self typeString:@"a"];
    XCTAssertEqual(self.client.markedTexts.count, before + 1);
}

- (void)testPinyinDisabledSkipsPinyinAndUnstartedPinyinModeIsSafeWhenEnabled {
    [self.preferences setBool:YES forKey:HIMPreferenceAutoCapitalizeSentences];
    self.client.selection = NSMakeRange(0, 0);
    [self tapRightCommandWithFlagsOnRelease:0]; // -> raw English
    [self tapRightCommandWithFlagsOnRelease:0]; // -> smart English
    [self.preferences setBool:YES forKey:HIMPreferenceEnablePinyinInput];
    [self tapRightCommandWithFlagsOnRelease:0]; // -> pinyin
    // Rime was not started (e.g. still deploying); key must not crash or claim input.
    XCTAssertFalse([self.controller handleEvent:KeyDown(45, @"n") client:self.client]);
    [self tapRightCommandWithFlagsOnRelease:0]; // -> raw English
    XCTAssertFalse([self.controller handleEvent:KeyDown(0, @"a") client:self.client]);
    XCTAssertEqual(self.client.selectionReads, 0U);
}

- (void)testDeallocDestroysOwnedRimeSession {
    RimeEngine *realRime = [RimeTestSupport sharedEngine];
    InputServices *services = [[InputServices alloc] initWithPreferences:self.preferences
                                                        conversionEngine:self.engine
                                                              rimeEngine:realRime
                                                          candidatePanel:self.panel];
    [self.preferences setBool:YES forKey:HIMPreferenceEnablePinyinInput];
    RimeSessionId sessionId = 0;
    @autoreleasepool {
        InputController *controller = [[InputController alloc] initWithServices:services];
        [controller activateServer:self.client];
        [controller handleEvent:FlagsChanged(54, NSEventModifierFlagCommand) client:self.client];
        [controller handleEvent:FlagsChanged(54, 0) client:self.client];
        [controller handleEvent:KeyDown(45, @"n") client:self.client];
        sessionId = [[controller valueForKey:@"_rimeSession"] unsignedIntegerValue];
        XCTAssertNotEqual(sessionId, 0U);
        XCTAssertTrue([realRime sessionAlive:sessionId]);
        controller = nil;
    }
    XCTAssertFalse([realRime sessionAlive:sessionId], @"releasing controller must destroy its Rime session");
}

@end
