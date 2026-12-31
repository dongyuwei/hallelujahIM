#import "CandidatePanel.h"
#import "ConversionEngine.h"
#import "InputController.h"
#import "InputServices.h"
#import "PreferenceKeys.h"
#import "PreferencesWindowController.h"
#import "RimeEngine.h"
#import "TinyAsrEngine.h"
#import "VoiceInputPanel.h"
#import "VoiceInputService.h"
#import "VoiceInputSupport.h"
#import "VoiceLanguageCatalog.h"
#import "VoiceModelManager.h"
#import "VoiceSoundFeedback.h"
#import <XCTest/XCTest.h>

static NSString *HIMRepoRootFromTestFile(void) {
    NSString *dir = [NSString stringWithUTF8String:__FILE__].stringByDeletingLastPathComponent;
    return dir.stringByDeletingLastPathComponent;
}

static NSTextField *_voiceModelStatus(PreferencesWindowController *wc) { return [wc valueForKey:@"_voiceModelStatusLabel"]; }

@interface VoiceModelManager (HIMVoiceDownloadTesting)
- (NSError *)downloadGzFileName:(NSString *)gzFileName
                         source:(NSString *)source
                       partPath:(NSString *)partPath
                       progress:(void (^)(double fileFraction))progress;
- (NSArray<NSNumber *> *)downloadRetryDelays;
@end

@interface HIMRetryFailingModelManager : VoiceModelManager
@property(nonatomic, strong) NSMutableArray<NSString *> *attemptedSources;
@property(nonatomic) NSTimeInterval firstRetryDelay;
@end

@implementation HIMRetryFailingModelManager

- (instancetype)initWithUserModelDirectory:(NSString *)dir bundle:(NSBundle *)bundle {
    self = [super initWithUserModelDirectory:dir bundle:bundle];
    if (self) {
        _attemptedSources = [NSMutableArray array];
        _firstRetryDelay = 0.05;
    }
    return self;
}

- (NSArray<NSNumber *> *)downloadRetryDelays {
    return @[ @(self.firstRetryDelay), @0.05 ];
}

- (NSError *)downloadGzFileName:(NSString *)gzFileName
                         source:(NSString *)source
                       partPath:(NSString *)partPath
                       progress:(void (^)(double))progress {
    (void)gzFileName;
    (void)partPath;
    (void)progress;
    [self.attemptedSources addObject:source];
    return [NSError errorWithDomain:@"com.hallelujah.test.download" code:-99 userInfo:nil];
}

@end

@interface HIMStubVoiceService : VoiceInputService
@property(nonatomic) BOOL stubActive;
@property(nonatomic) NSUInteger startCount;
@property(nonatomic) NSUInteger stopCount;
@property(nonatomic) NSUInteger cancelCount;
@end

@implementation HIMStubVoiceService
- (BOOL)isActive {
    return self.stubActive;
}
- (void)startWithClient:(id)client {
    self.stubActive = YES;
    self.startCount++;
}
- (void)stopAndFinish {
    self.stubActive = NO;
    self.stopCount++;
}
- (void)cancel {
    self.stubActive = NO;
    self.cancelCount++;
}
@end

@interface HIMVoiceTestClient : NSObject
@property(nonatomic, strong) NSMutableArray<NSString *> *insertedTexts;
@property(nonatomic, strong) NSMutableArray<NSAttributedString *> *markedTexts;
@end

@implementation HIMVoiceTestClient
- (instancetype)init {
    self = [super init];
    if (self) {
        _insertedTexts = [NSMutableArray array];
        _markedTexts = [NSMutableArray array];
    }
    return self;
}
- (void)insertText:(id)text replacementRange:(NSRange)replacementRange {
    NSString *str = [text isKindOfClass:[NSAttributedString class]] ? [(NSAttributedString *)text string] : text;
    [_insertedTexts addObject:str ?: @""];
}
- (void)setMarkedText:(id)text selectionRange:(NSRange)selectionRange replacementRange:(NSRange)replacementRange {
    NSAttributedString *attr =
        [text isKindOfClass:[NSAttributedString class]] ? text : [[NSAttributedString alloc] initWithString:text ?: @""];
    [_markedTexts addObject:attr];
}
- (void)overrideKeyboardWithKeyboardNamed:(NSString *)keyboardName {
}
- (void)attributesForCharacterIndex:(NSInteger)index lineHeightRectangle:(NSRectPointer)lineHeightRectangle {
    if (lineHeightRectangle) {
        *lineHeightRectangle = NSMakeRect(100, 500, 0, 20);
    }
}
@end

@interface HIMBlockingDownloadModelManager : VoiceModelManager
@property(nonatomic) dispatch_semaphore_t firstDownloadEntered;
@property(nonatomic) dispatch_semaphore_t releaseFirstDownload;
@property(nonatomic) NSUInteger downloadCalls;
@end

@implementation HIMBlockingDownloadModelManager
- (NSError *)downloadGzFileName:(NSString *)gzFileName
                         source:(NSString *)source
                       partPath:(NSString *)partPath
                       progress:(void (^)(double))progress {
    self.downloadCalls++;
    if (self.downloadCalls == 1) {
        dispatch_semaphore_signal(self.firstDownloadEntered);
        dispatch_semaphore_wait(self.releaseFirstDownload, dispatch_time(DISPATCH_TIME_NOW, 5 * NSEC_PER_SEC));
    }
    return [NSError errorWithDomain:@"com.hallelujah.test.download" code:-99 userInfo:nil];
}
@end

@interface TestVoiceInput : XCTestCase
@property(nonatomic, copy) NSString *tempDir;
@end

@implementation TestVoiceInput

- (void)setUp {
    [super setUp];
    self.tempDir =
        [NSTemporaryDirectory() stringByAppendingPathComponent:[@"him-voice-test-" stringByAppendingString:[NSUUID UUID].UUIDString]];
    [[NSFileManager defaultManager] createDirectoryAtPath:self.tempDir withIntermediateDirectories:YES attributes:nil error:nil];
}

- (void)tearDown {
    [[NSFileManager defaultManager] removeItemAtPath:self.tempDir error:nil];
    [super tearDown];
}

#pragma mark - Right Option trigger

- (BOOL)flagsEvent:(HIMVoiceTriggerState *)state keyCode:(unsigned short)keyCode modifiers:(NSUInteger)modifiers time:(NSTimeInterval)t {
    return HIMVoiceTriggerHandleEvent(state, NSEventTypeFlagsChanged, keyCode, modifiers, t);
}

- (void)testSoloRightOptionTapTriggersOnRelease {
    HIMVoiceTriggerState state;
    HIMVoiceTriggerReset(&state);
    XCTAssertFalse([self flagsEvent:&state keyCode:61 modifiers:NSEventModifierFlagOption time:10.0]);
    XCTAssertTrue([self flagsEvent:&state keyCode:61 modifiers:0 time:10.15]);
}

- (void)testRightOptionWithCharacterOrModifierDoesNotTrigger {
    HIMVoiceTriggerState state;
    HIMVoiceTriggerReset(&state);
    [self flagsEvent:&state keyCode:61 modifiers:NSEventModifierFlagOption time:1.0];
    HIMVoiceTriggerHandleEvent(&state, NSEventTypeKeyDown, 14, NSEventModifierFlagOption, 1.05);
    XCTAssertFalse([self flagsEvent:&state keyCode:61 modifiers:0 time:1.2]);

    HIMVoiceTriggerReset(&state);
    [self flagsEvent:&state keyCode:61 modifiers:NSEventModifierFlagOption time:2.0];
    [self flagsEvent:&state keyCode:56 modifiers:NSEventModifierFlagOption | NSEventModifierFlagShift time:2.05];
    XCTAssertFalse([self flagsEvent:&state keyCode:61 modifiers:0 time:2.2]);
}

- (void)testOtherModifiersAlreadyHeldOnPressOrReleaseDoNotTrigger {
    HIMVoiceTriggerState state;
    // Command already held when Right Option is pressed.
    HIMVoiceTriggerReset(&state);
    [self flagsEvent:&state keyCode:61 modifiers:NSEventModifierFlagOption | NSEventModifierFlagCommand time:1.0];
    XCTAssertFalse([self flagsEvent:&state keyCode:61 modifiers:0 time:1.1]);

    // Shift still held when Right Option is released (even though press looked clean).
    HIMVoiceTriggerReset(&state);
    [self flagsEvent:&state keyCode:61 modifiers:NSEventModifierFlagOption time:2.0];
    XCTAssertFalse([self flagsEvent:&state keyCode:61 modifiers:NSEventModifierFlagShift time:2.1]);

    // Control or Function flag present on press.
    HIMVoiceTriggerReset(&state);
    [self flagsEvent:&state keyCode:61 modifiers:NSEventModifierFlagOption | NSEventModifierFlagControl time:3.0];
    XCTAssertFalse([self flagsEvent:&state keyCode:61 modifiers:0 time:3.1]);
}

- (void)testLongPressDoesNotTriggerButCapsLockStateDoesNotBlock {
    HIMVoiceTriggerState state;
    HIMVoiceTriggerReset(&state);
    [self flagsEvent:&state keyCode:61 modifiers:NSEventModifierFlagOption time:1.0];
    XCTAssertFalse([self flagsEvent:&state keyCode:61 modifiers:0 time:1.0 + kHIMVoiceMaxTapDuration + 0.2]);

    HIMVoiceTriggerReset(&state);
    [self flagsEvent:&state keyCode:61 modifiers:NSEventModifierFlagOption | NSEventModifierFlagCapsLock time:5.0];
    XCTAssertTrue([self flagsEvent:&state keyCode:61 modifiers:NSEventModifierFlagCapsLock time:5.2]);
}

- (void)testLeftOptionAndOtherModifiersDoNotTrigger {
    HIMVoiceTriggerState state;
    HIMVoiceTriggerReset(&state);
    XCTAssertFalse([self flagsEvent:&state keyCode:58 modifiers:NSEventModifierFlagOption time:1.0]);
    XCTAssertFalse([self flagsEvent:&state keyCode:58 modifiers:0 time:1.1]);
    XCTAssertFalse([self flagsEvent:&state keyCode:54 modifiers:NSEventModifierFlagCommand time:2.0]);
    XCTAssertFalse([self flagsEvent:&state keyCode:54 modifiers:0 time:2.1]);
}

- (void)testConsecutiveTapsToggleCleanly {
    HIMVoiceTriggerState state;
    HIMVoiceTriggerReset(&state);
    for (int i = 0; i < 3; i++) {
        NSTimeInterval base = 10.0 + i;
        XCTAssertFalse([self flagsEvent:&state keyCode:61 modifiers:NSEventModifierFlagOption time:base]);
        XCTAssertTrue([self flagsEvent:&state keyCode:61 modifiers:0 time:base + 0.1]);
    }
}

- (void)testMouseDownAndNonOptionEventsInterruptOptionTap {
    HIMVoiceTriggerState state;
    HIMVoiceTriggerReset(&state);
    [self flagsEvent:&state keyCode:61 modifiers:NSEventModifierFlagOption time:1.0];
    XCTAssertFalse(HIMVoiceTriggerHandleEvent(&state, NSEventTypeLeftMouseDown, 0, NSEventModifierFlagOption, 1.1));
    XCTAssertFalse([self flagsEvent:&state keyCode:61 modifiers:0 time:1.2]);

    HIMVoiceTriggerReset(&state);
    [self flagsEvent:&state keyCode:61 modifiers:NSEventModifierFlagOption time:2.0];
    HIMVoiceTriggerHandleEvent(&state, NSEventTypeScrollWheel, 0, 0, 2.05);
    XCTAssertFalse([self flagsEvent:&state keyCode:61 modifiers:0 time:2.1]);
}

#pragma mark - Voice InputController integration (stubbed voice service)

- (NSEvent *)keyEvent:(NSEventType)type
              keyCode:(unsigned short)keyCode
                chars:(NSString *)chars
            modifiers:(NSUInteger)mods
                 time:(NSTimeInterval)t {
    return [NSEvent keyEventWithType:type
                            location:NSZeroPoint
                       modifierFlags:mods
                           timestamp:t
                        windowNumber:0
                             context:nil
                          characters:chars ?: @""
         charactersIgnoringModifiers:(chars ?: @"").lowercaseString
                           isARepeat:NO
                             keyCode:keyCode];
}

- (InputController *)controllerWithStubVoice:(HIMStubVoiceService **)outStub client:(id *)outClient {
    NSUserDefaults *prefs = [[NSUserDefaults alloc] initWithSuiteName:[@"voice-ic-" stringByAppendingString:[NSUUID UUID].UUIDString]];
    HIMRegisterDefaultPreferences(prefs);
    [prefs setBool:YES forKey:HIMPreferenceEnableVoiceInput];
    ConversionEngine *conv = [[ConversionEngine alloc] initWithSupportDirectory:self.tempDir bundle:[NSBundle bundleForClass:[self class]]];
    InputServices *services = [[InputServices alloc] initWithPreferences:prefs
                                                        conversionEngine:conv
                                                              rimeEngine:[[RimeEngine alloc] init]
                                                          candidatePanel:[[CandidatePanel alloc] init]];
    HIMStubVoiceService *stub = [[HIMStubVoiceService alloc]
        initWithPreferences:prefs
               modelManager:[[VoiceModelManager alloc] initWithUserModelDirectory:self.tempDir
                                                                           bundle:[NSBundle bundleForClass:[self class]]]
                  asrEngine:[[TinyAsrEngine alloc] init]];
    [services setValue:stub forKey:@"_voiceInputService"];
    HIMVoiceTestClient *client = [[HIMVoiceTestClient alloc] init];
    InputController *controller = [[InputController alloc] initWithServices:services];
    [controller activateServer:client];
    if (outStub) {
        *outStub = stub;
    }
    if (outClient) {
        *outClient = client;
    }
    return controller;
}

- (void)testEscWhileRightOptionHeldCancelsWithoutRestartingOnRelease {
    HIMStubVoiceService *stub = nil;
    id client = nil;
    InputController *controller = [self controllerWithStubVoice:&stub client:&client];
    NSUInteger mask = [controller recognizedEvents:nil];
    XCTAssertTrue((mask & NSEventMaskLeftMouseDown) && (mask & NSEventMaskRightMouseDown) && (mask & NSEventMaskOtherMouseDown));

    [controller handleEvent:[self keyEvent:NSEventTypeFlagsChanged keyCode:61 chars:nil modifiers:NSEventModifierFlagOption time:10.0]
                     client:client];
    [controller handleEvent:[self keyEvent:NSEventTypeFlagsChanged keyCode:61 chars:nil modifiers:0 time:10.15] client:client];
    XCTAssertEqual(stub.startCount, (NSUInteger)1);
    XCTAssertTrue(stub.stubActive);

    [controller handleEvent:[self keyEvent:NSEventTypeFlagsChanged keyCode:61 chars:nil modifiers:NSEventModifierFlagOption time:10.3]
                     client:client];
    XCTAssertTrue([controller handleEvent:[self keyEvent:NSEventTypeKeyDown keyCode:53 chars:@"\e" modifiers:0 time:10.4] client:client]);
    XCTAssertEqual(stub.cancelCount, (NSUInteger)1);
    XCTAssertFalse(stub.stubActive);

    [controller handleEvent:[self keyEvent:NSEventTypeFlagsChanged keyCode:61 chars:nil modifiers:0 time:10.45] client:client];
    XCTAssertEqual(stub.startCount, (NSUInteger)1, @"releasing Option after Esc must not restart voice");
    XCTAssertEqual(stub.stopCount, (NSUInteger)0);
}

- (void)testOptionClickDoesNotStartVoice {
    HIMStubVoiceService *stub = nil;
    id client = nil;
    InputController *controller = [self controllerWithStubVoice:&stub client:&client];

    [controller handleEvent:[self keyEvent:NSEventTypeFlagsChanged keyCode:61 chars:nil modifiers:NSEventModifierFlagOption time:20.0]
                     client:client];
    NSEvent *click = [NSEvent mouseEventWithType:NSEventTypeLeftMouseDown
                                        location:NSZeroPoint
                                   modifierFlags:NSEventModifierFlagOption
                                       timestamp:20.1
                                    windowNumber:0
                                         context:nil
                                     eventNumber:0
                                      clickCount:1
                                        pressure:1.0];
    XCTAssertFalse([controller handleEvent:click client:client]);
    [controller handleEvent:[self keyEvent:NSEventTypeFlagsChanged keyCode:61 chars:nil modifiers:0 time:20.2] client:client];
    XCTAssertEqual(stub.startCount, (NSUInteger)0, @"⌥-click must not trigger voice");

    [controller handleEvent:[self keyEvent:NSEventTypeFlagsChanged keyCode:61 chars:nil modifiers:NSEventModifierFlagOption time:21.0]
                     client:client];
    [controller handleEvent:[self keyEvent:NSEventTypeFlagsChanged keyCode:61 chars:nil modifiers:0 time:21.1] client:client];
    XCTAssertEqual(stub.startCount, (NSUInteger)1);
}

- (void)testTypingDuringVoiceCancelsTailAndStillComposesKey {
    HIMStubVoiceService *stub = nil;
    HIMVoiceTestClient *client = nil;
    InputController *controller = [self controllerWithStubVoice:&stub client:(id *)&client];
    stub.stubActive = YES;

    [controller handleEvent:[self keyEvent:NSEventTypeKeyDown keyCode:0 chars:@"a" modifiers:0 time:30.0] client:client];
    XCTAssertEqual(stub.cancelCount, (NSUInteger)1);
    XCTAssertFalse(stub.stubActive);
    XCTAssertTrue(client.insertedTexts.count > 0 || client.markedTexts.count > 0, @"typed key must still reach normal composition");

    [controller handleEvent:[self keyEvent:NSEventTypeKeyDown keyCode:53 chars:@"\e" modifiers:0 time:30.2] client:client];
    XCTAssertEqual(stub.cancelCount, (NSUInteger)1, @"once cancelled by typing, Esc goes to normal composition instead");
}

#pragma mark - Text assembly

- (void)testChineseWordJoiningHasNoSpaces {
    NSArray *first = @[ @{@"text" : @"你"}, @{@"text" : @"好", @"join" : @YES}, @{@"text" : @"，", @"join" : @YES} ];
    XCTAssertEqualObjects(HIMJoinVoiceWords(first), @"你好，");

    NSArray *next = @[ @{@"text" : @"世", @"join" : @NO}, @{@"text" : @"界", @"join" : @YES} ];
    XCTAssertEqualObjects(HIMJoinVoiceWordsContinuing(next, HIMJoinVoiceWords(first)), @"世界");
}

- (void)testEnglishWordJoiningAndCrossBatchSpaces {
    NSArray *words = @[ @{@"text" : @"hello"}, @{@"text" : @"world"}, @{@"text" : @".", @"join" : @YES} ];
    XCTAssertEqualObjects(HIMJoinVoiceWords(words), @"hello world.");

    NSString *batch1 = HIMJoinVoiceWords(@[ @{@"text" : @"hello"} ]);
    XCTAssertEqualObjects(batch1, @"hello");
    NSString *piece2 = HIMJoinVoiceWordsContinuing(@[ @{@"text" : @"world"} ], batch1);
    XCTAssertEqualObjects(piece2, @" world");
}

- (void)testMixedPunctuationSpacingRules {
    XCTAssertEqualObjects(HIMJoinVoiceTexts(@"hello,", @"world"), @"hello, world");
    XCTAssertEqualObjects(HIMJoinVoiceTexts(@"你好", @"world"), @"你好 world");
    XCTAssertEqualObjects(HIMJoinVoiceTexts(@"hello", @"你好"), @"hello 你好");
    NSArray *punctFirst = @[ @{@"text" : @",", @"join" : @NO}, @{@"text" : @"hello"} ];
    XCTAssertEqualObjects(HIMJoinVoiceWordsContinuing(punctFirst, @"hello"), @", hello");
}

#pragma mark - Language and model manager

- (void)testLanguageAndModelMapping {
    XCTAssertEqualObjects(HIMCanonicalVoiceLanguage(@"zh-Hans"), @"zh-Hans");
    XCTAssertEqualObjects(HIMCanonicalVoiceLanguage(@"zh-Hant"), @"zh-Hant");
    XCTAssertEqualObjects(HIMCanonicalVoiceLanguage(@"en"), @"en");
    XCTAssertEqualObjects(HIMCanonicalVoiceLanguage(@"fr"), @"fr");
    XCTAssertEqualObjects(HIMCanonicalVoiceLanguage(@"ja-Hira"), @"ja-Hira");
    XCTAssertEqualObjects(HIMCanonicalVoiceLanguage(HIMVoiceAutoLanguage), HIMVoiceAutoLanguage);
    XCTAssertEqualObjects(HIMCanonicalVoiceLanguage(@"not-a-language"), @"en");

    XCTAssertEqualObjects(HIMVoiceModelFileNameForLanguage(@"zh-Hans"), @"zh.tzf");
    XCTAssertEqualObjects(HIMVoiceModelFileNameForLanguage(@"zh-Hant"), @"zh.tzf");
    XCTAssertEqualObjects(HIMVoiceModelFileNameForLanguage(@"en"), @"en-es-it-pt.tzf");
    XCTAssertEqualObjects(HIMVoiceModelFileNameForLanguage(@"fr"), @"fr-de.tzf");
    XCTAssertEqualObjects(HIMVoiceModelFileNameForLanguage(@"ar-EG"), @"ar.tzf");
}

- (void)testAllCatalogLanguagesAndModelHashesComplete {
    NSArray<NSDictionary *> *langs = [VoiceLanguageCatalog allLanguages];
    XCTAssertEqual(langs.count, (NSUInteger)94);
    XCTAssertEqual([VoiceLanguageCatalog allLanguageCodes].count, (NSUInteger)94);
    for (NSDictionary *entry in langs) {
        NSString *code = entry[@"code"];
        NSString *file = [VoiceLanguageCatalog modelFileForLanguageCode:code];
        XCTAssertTrue(file.length > 0, @"missing model file for %@", code);
        XCTAssertGreaterThan([VoiceLanguageCatalog expectedRawSizeForModelFile:file], (NSUInteger)0);
        XCTAssertEqual([VoiceLanguageCatalog expectedSHA256ForModelFile:file].length, (NSUInteger)64);
        XCTAssertEqualObjects(HIMCanonicalVoiceLanguage(code), code);
    }
    for (NSString *aux in @[ HIMVoiceVADModelFileName, HIMVoiceLIDModelFileName ]) {
        XCTAssertGreaterThan([VoiceLanguageCatalog expectedRawSizeForModelFile:aux], (NSUInteger)0);
        XCTAssertEqual([VoiceLanguageCatalog expectedSHA256ForModelFile:aux].length, (NSUInteger)64);
    }
    XCTAssertNil([VoiceLanguageCatalog modelFileForLanguageCode:HIMVoiceAutoLanguage]);
    XCTAssertEqualObjects([VoiceLanguageCatalog displayNameForLanguageCode:HIMVoiceAutoLanguage], @"Auto-detect language");
}

- (void)testDownloadSourceOrderAndURLs {
    NSArray *autoOrder = [VoiceModelManager sourceOrderForPreference:HIMVoiceDownloadSourceAuto];
    XCTAssertEqualObjects(autoOrder.firstObject, HIMVoiceDownloadSourceMirror);
    NSArray *ghOrder = [VoiceModelManager sourceOrderForPreference:HIMVoiceDownloadSourceGitHub];
    XCTAssertEqualObjects(ghOrder.firstObject, HIMVoiceDownloadSourceGitHub);

    NSURL *mirrorURL = [VoiceModelManager downloadURLForGzFileName:@"zh.tzf.gz" source:HIMVoiceDownloadSourceMirror];
    NSURL *ghURL = [VoiceModelManager downloadURLForGzFileName:@"zh.tzf.gz" source:HIMVoiceDownloadSourceGitHub];
    XCTAssertTrue([mirrorURL.absoluteString hasPrefix:@"https://hf-mirror.com/TelegramMessenger/TinyASR/resolve/"]);
    XCTAssertTrue([ghURL.absoluteString hasPrefix:@"https://raw.githubusercontent.com/dkaraush/tinyasr/39021c5372"]);
    XCTAssertTrue(mirrorURL != nil && ghURL != nil);
}

- (void)testModelLookupAndSizeValidationAreIsolated {
    NSBundle *testBundle = [NSBundle bundleForClass:[self class]];
    VoiceModelManager *manager = [[VoiceModelManager alloc] initWithUserModelDirectory:self.tempDir bundle:testBundle];
    XCTAssertNil([manager installedPathForModelFile:HIMVoiceVADModelFileName]);
    XCTAssertFalse([manager hasModelsForLanguage:@"zh-Hans"]);
    XCTAssertFalse([manager hasModelsForLanguage:HIMVoiceAutoLanguage]);

    NSString *vadPath = [self.tempDir stringByAppendingPathComponent:HIMVoiceVADModelFileName];
    NSData *truncated = [NSMutableData dataWithLength:1024];
    [truncated writeToFile:vadPath atomically:YES];
    XCTAssertNil([manager installedPathForModelFile:HIMVoiceVADModelFileName]);

    NSUInteger expectedSize = [VoiceModelManager expectedRawSizeForModelFile:HIMVoiceVADModelFileName];
    NSMutableData *fullSize = [NSMutableData dataWithLength:expectedSize];
    [fullSize writeToFile:vadPath atomically:YES];
    XCTAssertEqualObjects([manager installedPathForModelFile:HIMVoiceVADModelFileName], vadPath);
}

- (void)testVoicePreferenceDefaultsOff {
    NSUserDefaults *defaults = [[NSUserDefaults alloc] initWithSuiteName:[@"voice-pref-" stringByAppendingString:[NSUUID UUID].UUIDString]];
    HIMRegisterDefaultPreferences(defaults);
    XCTAssertFalse([defaults boolForKey:HIMPreferenceEnableVoiceInput]);
    XCTAssertEqualObjects([defaults stringForKey:HIMPreferenceVoiceLanguage], @"en");
    XCTAssertEqualObjects([defaults stringForKey:HIMPreferenceVoiceDownloadSource], @"auto");
    XCTAssertEqualObjects([defaults stringForKey:HIMPreferenceVoiceAutoCandidates], @"zh-Hans,en");
}

#pragma mark - Real tinyasr static library integration (no mic)

- (void)testTinyAsrEngineLoadsZhModelAndRunsSessionOnSilence {
    NSString *root = HIMRepoRootFromTestFile();
    NSString *asrPath = [root stringByAppendingPathComponent:@"tinyasr/models-unpacked/zh.tzf"];
    NSString *vadPath = [root stringByAppendingPathComponent:@"tinyasr/models-unpacked/silero_vad.onnx"];
    XCTAssertTrue([[NSFileManager defaultManager] fileExistsAtPath:asrPath], @"zh.tzf missing; run scripts/fetch-asr-models.sh zh");

    TinyAsrEngine *engine = [[TinyAsrEngine alloc] init];
    XCTestExpectation *started = [self expectationWithDescription:@"session started"];
    __block NSUInteger token = 0;
    [engine startSessionWithLanguage:@"zh-Hans"
                             asrPath:asrPath
                             vadPath:vadPath
                          completion:^(BOOL success, NSError *error, NSUInteger sessionToken) {
                              XCTAssertTrue(success, @"load failed: %@", error);
                              XCTAssertGreaterThan(sessionToken, (NSUInteger)0);
                              token = sessionToken;
                              [started fulfill];
                          }];
    [self waitForExpectationsWithTimeout:30.0 handler:nil];
    XCTAssertGreaterThan(token, (NSUInteger)0);

    NSUInteger count = 16000; // 1 second of silence at 16 kHz
    NSMutableData *pcm = [NSMutableData dataWithLength:count * sizeof(float)];
    NSArray *pushEvents = [engine pushSamplesSynchronouslyForTesting:(const float *)pcm.bytes count:count];
    XCTAssertNotNil(pushEvents);

    NSArray *finishEvents = [engine finishSessionSynchronouslyForTesting];
    XCTAssertNotNil(finishEvents);
    for (NSDictionary *event in pushEvents) {
        XCTAssertNotNil(event[@"type"]);
    }
}

- (void)testTinyAsrEngineLoadsLIDModelAndDetectsSilence {
    NSString *root = HIMRepoRootFromTestFile();
    NSString *lidPath = [root stringByAppendingPathComponent:@"tinyasr/models-unpacked/tinylid.bin"];
    NSString *vadPath = [root stringByAppendingPathComponent:@"tinyasr/models-unpacked/silero_vad.onnx"];
    XCTAssertTrue([[NSFileManager defaultManager] fileExistsAtPath:lidPath], @"tinylid.bin missing; fetch-asr-models.sh lid");

    TinyAsrEngine *engine = [[TinyAsrEngine alloc] init];
    NSUInteger count = 16000 * 2;
    NSMutableData *pcm = [NSMutableData dataWithLength:count * sizeof(float)];
    XCTestExpectation *done = [self expectationWithDescription:@"lid done"];
    __block int32_t gotStatus = -99;
    [engine detectLanguageWithSamples:(const float *)pcm.bytes
                                count:count
                              lidPath:lidPath
                              vadPath:vadPath
                           candidates:@[ @"en", @"zh-Hans", @"fr" ]
                           completion:^(NSString *lang, float prob, int32_t status) {
                               gotStatus = status;
                               XCTAssertNil(lang);
                               [done fulfill];
                           }];
    [self waitForExpectationsWithTimeout:30.0 handler:nil];
    XCTAssertEqual(gotStatus, 0);
}

- (void)testModelManagerCompletionDeliveredOnMainThread {
    NSUInteger size = [VoiceLanguageCatalog expectedRawSizeForModelFile:HIMVoiceVADModelFileName];
    NSMutableData *vadData = [NSMutableData dataWithLength:size];
    [vadData writeToFile:[self.tempDir stringByAppendingPathComponent:HIMVoiceVADModelFileName] atomically:YES];

    VoiceModelManager *manager = [[VoiceModelManager alloc] initWithUserModelDirectory:self.tempDir
                                                                                bundle:[NSBundle bundleForClass:[self class]]];
    XCTestExpectation *done = [self expectationWithDescription:@"model completion"];
    __block BOOL onMain = NO;
    __block BOOL succeeded = NO;
    [manager ensureModelFiles:@[ HIMVoiceVADModelFileName ]
                        label:@"VAD"
             sourcePreference:HIMVoiceDownloadSourceMirror
                     progress:nil
                   completion:^(BOOL success, NSError *error) {
                       onMain = [NSThread isMainThread];
                       succeeded = success;
                       [done fulfill];
                   }];
    [self waitForExpectationsWithTimeout:10.0 handler:nil];
    XCTAssertTrue(succeeded);
    XCTAssertTrue(onMain, @"VoiceModelManager completion must be delivered on the main thread");
}

static void HIMWriteSparseFileAtSize(NSString *path, NSUInteger size) {
    [[NSFileManager defaultManager] createFileAtPath:path contents:nil attributes:nil];
    NSFileHandle *fh = [NSFileHandle fileHandleForWritingAtPath:path];
    [fh truncateFileAtOffset:size];
    [fh closeFile];
}

- (void)testHasModelsForLanguageHandlesSharedPacksAndAuto {
    VoiceModelManager *m = [[VoiceModelManager alloc] initWithUserModelDirectory:self.tempDir
                                                                          bundle:[NSBundle bundleForClass:[self class]]];
    HIMWriteSparseFileAtSize([self.tempDir stringByAppendingPathComponent:HIMVoiceVADModelFileName],
                             [VoiceModelManager expectedRawSizeForModelFile:HIMVoiceVADModelFileName]);
    XCTAssertFalse([m hasModelsForLanguage:@"fr"]);
    HIMWriteSparseFileAtSize([self.tempDir stringByAppendingPathComponent:@"fr-de.tzf"],
                             [VoiceModelManager expectedRawSizeForModelFile:@"fr-de.tzf"]);
    XCTAssertTrue([m hasModelsForLanguage:@"fr"]);
    XCTAssertTrue([m hasModelsForLanguage:@"de"]); // same pack, no second download needed
    XCTAssertFalse([m hasModelsForLanguage:@"zh-Hans"]);
    XCTAssertFalse([m hasModelsForLanguage:HIMVoiceAutoLanguage]);

    HIMWriteSparseFileAtSize([self.tempDir stringByAppendingPathComponent:HIMVoiceLIDModelFileName],
                             [VoiceModelManager expectedRawSizeForModelFile:HIMVoiceLIDModelFileName]);
    XCTAssertTrue([m hasModelsForLanguage:HIMVoiceAutoLanguage]);
}

- (void)testPreferencesDownloadControlsStateWithoutNetwork {
    NSString *suite = [@"prefs-dl-test-" stringByAppendingString:[NSUUID UUID].UUIDString];
    NSUserDefaults *prefs = [[NSUserDefaults alloc] initWithSuiteName:suite];
    [prefs removePersistentDomainForName:suite];
    HIMRegisterDefaultPreferences(prefs);

    ConversionEngine *conv = [[ConversionEngine alloc] initWithSupportDirectory:self.tempDir bundle:[NSBundle bundleForClass:[self class]]];
    InputServices *services = [[InputServices alloc] initWithPreferences:prefs
                                                        conversionEngine:conv
                                                              rimeEngine:[[RimeEngine alloc] init]
                                                          candidatePanel:[[CandidatePanel alloc] init]];
    VoiceModelManager *mm = [[VoiceModelManager alloc] initWithUserModelDirectory:self.tempDir
                                                                           bundle:[NSBundle bundleForClass:[self class]]];
    HIMWriteSparseFileAtSize([self.tempDir stringByAppendingPathComponent:HIMVoiceVADModelFileName],
                             [VoiceModelManager expectedRawSizeForModelFile:HIMVoiceVADModelFileName]);
    HIMWriteSparseFileAtSize([self.tempDir stringByAppendingPathComponent:@"fr-de.tzf"],
                             [VoiceModelManager expectedRawSizeForModelFile:@"fr-de.tzf"]);
    VoiceInputService *voiceService = [[VoiceInputService alloc] initWithPreferences:prefs
                                                                        modelManager:mm
                                                                           asrEngine:[[TinyAsrEngine alloc] init]];
    [services setValue:voiceService forKey:@"_voiceInputService"];

    PreferencesWindowController *prefsWC = [[PreferencesWindowController alloc] initWithServices:services];
    NSPopUpButton *langPopup = [prefsWC valueForKey:@"_voiceLanguagePopup"];

    // 1. Voice disabled + missing language: explicit button enabled, no auto download started.
    for (NSMenuItem *item in langPopup.itemArray) {
        if ([item.representedObject isEqual:@"ja"]) {
            [langPopup selectItem:item];
            break;
        }
    }
    [prefsWC performSelector:NSSelectorFromString(@"chooseVoiceLanguage:") withObject:langPopup];
    XCTAssertEqualObjects([prefs stringForKey:HIMPreferenceVoiceLanguage], @"ja");
    XCTAssertFalse([[prefsWC valueForKey:@"_voiceDownloadInProgress"] boolValue]);
    NSProgressIndicator *dlBar = [prefsWC valueForKey:@"_voiceDownloadProgress"];
    NSButton *dlBtn = [prefsWC valueForKey:@"_voiceDownloadButton"];
    XCTAssertTrue(dlBar.hidden);
    XCTAssertTrue(dlBtn.enabled);
    XCTAssertTrue([[_voiceModelStatus(prefsWC) stringValue] containsString:@"Not downloaded"]);

    // 2. Voice disabled + already installed language (fr via fr-de.tzf): no auto download, status ready, Download disabled.
    for (NSMenuItem *item in langPopup.itemArray) {
        if ([item.representedObject isEqual:@"fr"]) {
            [langPopup selectItem:item];
            break;
        }
    }
    [prefsWC performSelector:NSSelectorFromString(@"chooseVoiceLanguage:") withObject:langPopup];
    XCTAssertFalse([[prefsWC valueForKey:@"_voiceDownloadInProgress"] boolValue]);
    XCTAssertFalse(dlBtn.enabled);
    XCTAssertTrue([[_voiceModelStatus(prefsWC) stringValue] containsString:@"Model ready locally"]);

    // 3. Voice enabled + missing language: debounce block scheduled (still no network for 0.8s window).
    [prefs setBool:YES forKey:HIMPreferenceEnableVoiceInput];
    for (NSMenuItem *item in langPopup.itemArray) {
        if ([item.representedObject isEqual:@"ja"]) {
            [langPopup selectItem:item];
            break;
        }
    }
    [prefsWC performSelector:NSSelectorFromString(@"chooseVoiceLanguage:") withObject:langPopup];
    XCTAssertNotNil([prefsWC valueForKey:@"_voiceAutoDownloadDebounce"]);
    // Cancel debounce immediately so test never triggers a real download.
    [prefsWC performSelector:NSSelectorFromString(@"cancelVoiceModelDownload:") withObject:nil];
    XCTAssertNil([prefsWC valueForKey:@"_voiceAutoDownloadDebounce"]);
}

- (void)testAutoCandidateSanitizerLimitsToAtMostTwoLanguages {
    XCTAssertEqualObjects([VoiceLanguageCatalog sanitizedAutoCandidateCodesFromCSV:nil], (@[ @"zh-Hans", @"en" ]));
    XCTAssertEqualObjects([VoiceLanguageCatalog sanitizedAutoCandidateCodesFromCSV:@"bogus"], (@[ @"zh-Hans", @"en" ]));
    XCTAssertEqualObjects([VoiceLanguageCatalog sanitizedAutoCandidateCodesFromCSV:@"fr"], (@[ @"fr" ]));
    XCTAssertEqualObjects([VoiceLanguageCatalog sanitizedAutoCandidateCodesFromCSV:@"fr,de,ja,en"], (@[ @"fr", @"de" ]));
    XCTAssertEqualObjects([VoiceLanguageCatalog sanitizedAutoCandidateCodesFromCSV:@"fr,fr,zh-Hans"], (@[ @"fr", @"zh-Hans" ]));
    XCTAssertEqualObjects([VoiceLanguageCatalog sanitizedAutoCandidateCodesFromCSV:@" ja , en "], (@[ @"ja", @"en" ]));
}

- (void)testPreferencesAutoCandidateDropdownsAtMostTwoAndVisibility {
    NSString *suite = [@"prefs-cand-test-" stringByAppendingString:[NSUUID UUID].UUIDString];
    NSUserDefaults *prefs = [[NSUserDefaults alloc] initWithSuiteName:suite];
    [prefs removePersistentDomainForName:suite];
    HIMRegisterDefaultPreferences(prefs);

    ConversionEngine *conv = [[ConversionEngine alloc] initWithSupportDirectory:self.tempDir bundle:[NSBundle bundleForClass:[self class]]];
    InputServices *services = [[InputServices alloc] initWithPreferences:prefs
                                                        conversionEngine:conv
                                                              rimeEngine:[[RimeEngine alloc] init]
                                                          candidatePanel:[[CandidatePanel alloc] init]];
    VoiceModelManager *mm = [[VoiceModelManager alloc] initWithUserModelDirectory:self.tempDir
                                                                           bundle:[NSBundle bundleForClass:[self class]]];
    VoiceInputService *voiceService = [[VoiceInputService alloc] initWithPreferences:prefs
                                                                        modelManager:mm
                                                                           asrEngine:[[TinyAsrEngine alloc] init]];
    [services setValue:voiceService forKey:@"_voiceInputService"];

    PreferencesWindowController *wc = [[PreferencesWindowController alloc] initWithServices:services];
    NSStackView *row1 = [wc valueForKey:@"_autoCandidate1Row"];
    NSStackView *row2 = [wc valueForKey:@"_autoCandidate2Row"];
    XCTAssertTrue(row1.hidden); // default language is en, not auto
    XCTAssertTrue(row2.hidden);

    [prefs setObject:HIMVoiceAutoLanguage forKey:HIMPreferenceVoiceLanguage];
    [wc performSelector:NSSelectorFromString(@"reloadVoiceControls")];
    XCTAssertFalse(row1.hidden);
    XCTAssertFalse(row2.hidden);

    NSPopUpButton *p1 = [wc valueForKey:@"_autoCandidate1Popup"];
    NSPopUpButton *p2 = [wc valueForKey:@"_autoCandidate2Popup"];
    XCTAssertEqual(p1.itemArray.count, (NSUInteger)94);
    XCTAssertEqual(p2.itemArray.count, (NSUInteger)(94 + 2)); // None + separator + 94 languages
    XCTAssertEqualObjects(p1.selectedItem.representedObject, @"zh-Hans");
    XCTAssertEqualObjects(p2.selectedItem.representedObject, @"en");

    // Select language 2 == language 1 ("ja"): must swap/keep two distinct codes.
    for (NSMenuItem *item in p2.itemArray) {
        if ([item.representedObject isEqual:@"ja"]) {
            [p2 selectItem:item];
            break;
        }
    }
    [wc performSelector:NSSelectorFromString(@"chooseAutoCandidate2:") withObject:p2];
    NSArray *codes = [VoiceLanguageCatalog sanitizedAutoCandidateCodesFromCSV:[prefs stringForKey:HIMPreferenceVoiceAutoCandidates]];
    XCTAssertEqual(codes.count, (NSUInteger)2);
    XCTAssertFalse([codes[0] isEqualToString:codes[1]]);

    // Select duplicate in popup1 too: stays 2 distinct codes.
    for (NSMenuItem *item in p1.itemArray) {
        if ([item.representedObject isEqual:p2.selectedItem.representedObject]) {
            [p1 selectItem:item];
            break;
        }
    }
    [wc performSelector:NSSelectorFromString(@"chooseAutoCandidate1:") withObject:p1];
    codes = [VoiceLanguageCatalog sanitizedAutoCandidateCodesFromCSV:[prefs stringForKey:HIMPreferenceVoiceAutoCandidates]];
    XCTAssertEqual(codes.count, (NSUInteger)2);
    XCTAssertFalse([codes[0] isEqualToString:codes[1]]);

    // Choose "None" in popup 2 -> exactly 1 candidate language.
    [p2 selectItem:p2.itemArray.firstObject];
    [wc performSelector:NSSelectorFromString(@"chooseAutoCandidate2:") withObject:p2];
    codes = [VoiceLanguageCatalog sanitizedAutoCandidateCodesFromCSV:[prefs stringForKey:HIMPreferenceVoiceAutoCandidates]];
    XCTAssertEqual(codes.count, (NSUInteger)1);
}

#pragma mark - Sound cues and compact voice HUD

static uint16_t HIMReadUInt16LE(const uint8_t *p) { return (uint16_t)(p[0] | (p[1] << 8)); }
static uint32_t HIMReadUInt32LE(const uint8_t *p) { return (uint32_t)(p[0] | (p[1] << 8) | (p[2] << 16) | ((uint32_t)p[3] << 24)); }

- (void)testVoiceSoundWAVDataIsWellFormedAndAudible {
    struct {
        VoiceSoundCue cue;
        NSTimeInterval expectedSeconds;
    } cases[] = {
        {VoiceSoundCueStart, 0.192},
        {VoiceSoundCueStop, 0.142},
        {VoiceSoundCueError, 0.222},
    };
    for (NSUInteger i = 0; i < 3; i++) {
        NSData *wav = [VoiceSoundFeedback wavDataForCue:cases[i].cue];
        const uint8_t *bytes = (const uint8_t *)wav.bytes;
        XCTAssertGreaterThan(wav.length, (NSUInteger)44);
        XCTAssertEqual(memcmp(bytes, "RIFF", 4), 0);
        XCTAssertEqual(memcmp(bytes + 8, "WAVE", 4), 0);
        XCTAssertEqual(HIMReadUInt16LE(bytes + 22), (uint16_t)1); // mono
        XCTAssertEqual(HIMReadUInt32LE(bytes + 24), (uint32_t)44100);
        XCTAssertEqual(HIMReadUInt16LE(bytes + 34), (uint16_t)16); // 16-bit PCM
        NSTimeInterval duration = (double)(wav.length - 44) / (44100.0 * 2.0);
        XCTAssertEqualWithAccuracy(duration, cases[i].expectedSeconds, 0.005);

        int16_t peak = 0;
        for (NSUInteger offset = 44; offset + 2 <= wav.length; offset += 2) {
            int16_t sample = (int16_t)HIMReadUInt16LE(bytes + offset);
            int16_t absSample = (sample < 0) ? (int16_t)(-sample) : sample;
            if (absSample > peak) {
                peak = absSample;
            }
        }
        XCTAssertGreaterThan(peak, 5000);
        XCTAssertLessThan(peak, 14000);
    }
}

- (void)testVoiceWaveformAndTailFollowHelpers {
    XCTAssertEqualWithAccuracy(HIMVoiceTranscriptTailOffset(100, 200), 0, 0.001);
    XCTAssertEqualWithAccuracy(HIMVoiceTranscriptTailOffset(260, 200), -60, 0.001);

    XCTAssertEqualWithAccuracy(HIMVoiceWaveformBarHeight(0.0f, 2.5, 20.0), 2.5, 0.001);
    XCTAssertEqualWithAccuracy(HIMVoiceWaveformBarHeight(0.04f, 2.5, 20.0), 2.5, 0.001);
    CGFloat mid = HIMVoiceWaveformBarHeight(0.8f, 2.5, 20.0);
    XCTAssertGreaterThan(mid, 10.0);
    XCTAssertLessThanOrEqual(mid, 20.0);

    NSUserDefaults *defaults =
        [[NSUserDefaults alloc] initWithSuiteName:[@"voice-sound-" stringByAppendingString:[NSUUID UUID].UUIDString]];
    HIMRegisterDefaultPreferences(defaults);
    XCTAssertTrue([defaults boolForKey:HIMPreferenceVoiceSoundEnabled]);
}

- (void)testCompactVoicePanelLayoutStatesWithoutOrderingOnScreen {
    VoiceInputPanel *panel = [[VoiceInputPanel alloc] init];
    NSView *content = [panel valueForKey:@"content"];
    NSPanel *window = [panel valueForKey:@"panel"];

    [panel updateWithStatus:@"Listening… (English)" committedPreview:@"你好世界" partialText:@"hello" progress:nil level:0.8];
    XCTAssertEqualWithAccuracy(content.frame.size.width, 330.0, 0.5);
    XCTAssertEqualWithAccuracy(content.frame.size.height, 36.0, 0.5);
    XCTAssertTrue(window.ignoresMouseEvents); // Right Option / Esc only, never steal clicks
    XCTAssertFalse(window.hidesOnDeactivate);

    // level < 0 from text-only refreshes must keep the last measured mic level.
    [panel updateWithStatus:@"Listening… (English)" committedPreview:@"你好世界" partialText:@"hello world" progress:nil level:-1];
    id waveform = [panel valueForKey:@"waveform"];
    XCTAssertEqualWithAccuracy([[waveform valueForKey:@"level"] floatValue], 0.8, 0.001);

    [panel updateWithStatus:@"Downloading model 42%" committedPreview:@"" partialText:@"" progress:@0.42 level:0];
    XCTAssertEqualWithAccuracy(content.frame.size.height, 36.0, 0.5);
    XCTAssertTrue(window.ignoresMouseEvents);

    [panel updateWithStatus:@"Model download failed — tap Right Option to retry" committedPreview:@"" partialText:@"" progress:nil level:0];
    XCTAssertEqualWithAccuracy(content.frame.size.height, 36.0, 0.5);
    XCTAssertGreaterThan(content.frame.size.width, 200.0);
    XCTAssertTrue(window.ignoresMouseEvents);
    [panel performSelector:@selector(hide)];
}

#pragma mark - Hidden download source, download retry, replay cancellation

- (void)testPreferencesHasNoDownloadSourcePopupAndExpectedWindowHeights {
    NSString *suite = [@"prefs-src-hidden-" stringByAppendingString:[NSUUID UUID].UUIDString];
    NSUserDefaults *prefs = [[NSUserDefaults alloc] initWithSuiteName:suite];
    [prefs removePersistentDomainForName:suite];
    HIMRegisterDefaultPreferences(prefs);

    ConversionEngine *conv = [[ConversionEngine alloc] initWithSupportDirectory:self.tempDir bundle:[NSBundle bundleForClass:[self class]]];
    InputServices *services = [[InputServices alloc] initWithPreferences:prefs
                                                        conversionEngine:conv
                                                              rimeEngine:[[RimeEngine alloc] init]
                                                          candidatePanel:[[CandidatePanel alloc] init]];
    VoiceModelManager *mm = [[VoiceModelManager alloc] initWithUserModelDirectory:self.tempDir
                                                                           bundle:[NSBundle bundleForClass:[self class]]];
    VoiceInputService *voiceService = [[VoiceInputService alloc] initWithPreferences:prefs
                                                                        modelManager:mm
                                                                           asrEngine:[[TinyAsrEngine alloc] init]];
    [services setValue:voiceService forKey:@"_voiceInputService"];

    PreferencesWindowController *wc = [[PreferencesWindowController alloc] initWithServices:services];
    XCTAssertEqualObjects([prefs stringForKey:HIMPreferenceVoiceDownloadSource], HIMVoiceDownloadSourceAuto);
    XCTAssertEqualWithAccuracy(wc.window.contentView.frame.size.height, 739.0, 1.0);

    NSMutableArray<NSView *> *queue = [NSMutableArray arrayWithObject:wc.window.contentView];
    BOOL foundSourceLabel = NO;
    BOOL foundSourcePopup = NO;
    while (queue.count > 0) {
        NSView *view = queue.firstObject;
        [queue removeObjectAtIndex:0];
        if ([view isKindOfClass:[NSTextField class]] && [((NSTextField *)view).stringValue isEqualToString:@"Model download source"]) {
            foundSourceLabel = YES;
        }
        if ([view isKindOfClass:[NSPopUpButton class]]) {
            for (NSMenuItem *item in ((NSPopUpButton *)view).itemArray) {
                if ([item.title isEqualToString:@"GitHub first"] || [item.title isEqualToString:@"HF mirror (hf-mirror.com) first"]) {
                    foundSourcePopup = YES;
                }
            }
        }
        [queue addObjectsFromArray:view.subviews];
    }
    XCTAssertFalse(foundSourceLabel);
    XCTAssertFalse(foundSourcePopup);

    [prefs setObject:HIMVoiceAutoLanguage forKey:HIMPreferenceVoiceLanguage];
    [wc performSelector:NSSelectorFromString(@"reloadVoiceControls")];
    XCTAssertEqualWithAccuracy(wc.window.contentView.frame.size.height, 909.0, 1.0);
}

- (void)testDownloadRetriesAfterBothSourcesFailWithBackoff {
    HIMRetryFailingModelManager *manager =
        [[HIMRetryFailingModelManager alloc] initWithUserModelDirectory:self.tempDir bundle:[NSBundle bundleForClass:[self class]]];
    manager.firstRetryDelay = 0.05;
    XCTestExpectation *done = [self expectationWithDescription:@"download retries exhausted"];
    __block BOOL onMain = NO;
    __block BOOL succeeded = YES;
    __block NSError *outError = nil;
    [manager ensureModelFiles:@[ HIMVoiceVADModelFileName ]
                        label:@"VAD"
             sourcePreference:HIMVoiceDownloadSourceMirror
                     progress:nil
                   completion:^(BOOL success, NSError *error) {
                       onMain = [NSThread isMainThread];
                       succeeded = success;
                       outError = error;
                       [done fulfill];
                   }];
    [self waitForExpectationsWithTimeout:10.0 handler:nil];

    XCTAssertFalse(succeeded);
    XCTAssertTrue(onMain);
    XCTAssertEqualObjects(outError.domain, @"com.hallelujah.test.download");
    XCTAssertEqual(manager.attemptedSources.count, (NSUInteger)6);
    NSArray *expected = @[
        HIMVoiceDownloadSourceMirror, HIMVoiceDownloadSourceGitHub, HIMVoiceDownloadSourceMirror, HIMVoiceDownloadSourceGitHub,
        HIMVoiceDownloadSourceMirror, HIMVoiceDownloadSourceGitHub
    ];
    XCTAssertEqualObjects(manager.attemptedSources, expected);
}

- (void)testDownloadCancelDuringRetryBackoffStopsRetrying {
    HIMRetryFailingModelManager *manager =
        [[HIMRetryFailingModelManager alloc] initWithUserModelDirectory:self.tempDir bundle:[NSBundle bundleForClass:[self class]]];
    manager.firstRetryDelay = 10.0;
    XCTestExpectation *done = [self expectationWithDescription:@"cancelled during backoff"];
    __block BOOL succeeded = YES;
    __block NSError *outError = nil;
    [manager ensureModelFiles:@[ HIMVoiceVADModelFileName ]
        label:@"VAD"
        sourcePreference:HIMVoiceDownloadSourceMirror
        progress:^(double fraction, NSString *status) {
            (void)fraction;
            if ([status containsString:@"retrying"]) {
                [manager cancelDownload];
            }
        }
        completion:^(BOOL success, NSError *error) {
            succeeded = success;
            outError = error;
            [done fulfill];
        }];
    [self waitForExpectationsWithTimeout:10.0 handler:nil];

    XCTAssertFalse(succeeded);
    XCTAssertEqualObjects(outError.domain, NSCocoaErrorDomain);
    XCTAssertEqual(outError.code, NSUserCancelledError);
    XCTAssertEqual(manager.attemptedSources.count, (NSUInteger)2);
}

- (void)testTinyAsrEngineCancelDuringBufferedReplayDoesNotBlockNextSession {
    NSString *root = HIMRepoRootFromTestFile();
    NSString *asrPath = [root stringByAppendingPathComponent:@"tinyasr/models-unpacked/zh.tzf"];
    NSString *vadPath = [root stringByAppendingPathComponent:@"tinyasr/models-unpacked/silero_vad.onnx"];
    XCTAssertTrue([[NSFileManager defaultManager] fileExistsAtPath:asrPath]);

    TinyAsrEngine *engine = [[TinyAsrEngine alloc] init];
    XCTestExpectation *firstStarted = [self expectationWithDescription:@"first session started"];
    __block NSUInteger firstToken = 0;
    [engine startSessionWithLanguage:@"zh-Hans"
                             asrPath:asrPath
                             vadPath:vadPath
                          completion:^(BOOL success, NSError *error, NSUInteger sessionToken) {
                              XCTAssertTrue(success, @"load failed: %@", error);
                              firstToken = sessionToken;
                              [firstStarted fulfill];
                          }];
    [self waitForExpectationsWithTimeout:30.0 handler:nil];

    NSMutableData *pcm = [NSMutableData dataWithLength:(NSUInteger)(30.0 * 16000.0 * sizeof(float))];
    float *samples = (float *)pcm.mutableBytes;
    for (NSUInteger i = 0; i < pcm.length / sizeof(float); i++) {
        samples[i] = ((i * 1103515245u + 12345u) & 0xffff) / 32768.0f - 1.0f;
    }
    [engine pushBufferedPCMData:pcm sessionToken:firstToken];
    [engine cancelSession];

    XCTestExpectation *secondStarted = [self expectationWithDescription:@"second session started after cancel"];
    __block NSUInteger secondToken = 0;
    [engine startSessionWithLanguage:@"zh-Hans"
                             asrPath:asrPath
                             vadPath:vadPath
                          completion:^(BOOL success, NSError *error, NSUInteger sessionToken) {
                              XCTAssertTrue(success, @"second start failed: %@", error);
                              secondToken = sessionToken;
                              [secondStarted fulfill];
                          }];
    [self waitForExpectationsWithTimeout:30.0 handler:nil];
    XCTAssertGreaterThan(secondToken, firstToken);

    NSArray *events = [engine finishSessionSynchronouslyForTesting];
    XCTAssertNotNil(events);
}

- (void)testRingBufferLIDTailAndSurrogateSafeTailHelpers {
    NSMutableData *ring = [NSMutableData data];
    NSMutableData *first = [NSMutableData dataWithLength:8];
    for (NSUInteger i = 0; i < 8; i++) {
        ((uint8_t *)first.mutableBytes)[i] = (uint8_t)i;
    }
    HIMVoiceAppendRingData(ring, first, 10);
    XCTAssertEqual(ring.length, (NSUInteger)8);

    NSMutableData *second = [NSMutableData dataWithLength:8];
    for (NSUInteger i = 0; i < 8; i++) {
        ((uint8_t *)second.mutableBytes)[i] = (uint8_t)(8 + i);
    }
    HIMVoiceAppendRingData(ring, second, 10);
    XCTAssertEqual(ring.length, (NSUInteger)10);
    XCTAssertEqual(((const uint8_t *)ring.bytes)[0], (uint8_t)6, @"oldest bytes must be dropped first");
    XCTAssertEqual(((const uint8_t *)ring.bytes)[9], (uint8_t)15, @"newest audio must be retained at the end");

    NSMutableData *big = [NSMutableData dataWithLength:20];
    for (NSUInteger i = 0; i < 20; i++) {
        ((uint8_t *)big.mutableBytes)[i] = (uint8_t)(100 + i);
    }
    HIMVoiceAppendRingData(ring, big, 10);
    XCTAssertEqual(ring.length, (NSUInteger)10);
    XCTAssertEqual(((const uint8_t *)ring.bytes)[0], (uint8_t)110);

    NSData *tail = HIMVoiceTailData(big, 6);
    XCTAssertEqual(tail.length, (NSUInteger)6);
    XCTAssertEqual(((const uint8_t *)tail.bytes)[0], (uint8_t)114);
    XCTAssertEqualObjects(HIMVoiceTailData(big, 100), big);

    NSMutableString *s = [NSMutableString string];
    for (int i = 0; i < 62; i++) {
        [s appendString:@"a"];
    }
    [s appendString:@"😀"]; // UTF-16 indices 62 (high), 63 (low)
    for (int i = 0; i < 138; i++) {
        [s appendString:@"b"];
    }
    NSString *kept = HIMVoiceStringByKeepingTail(s, 139); // naive cut at index 63 splits the surrogate pair
    XCTAssertEqualObjects(kept, [@"" stringByPaddingToLength:138 withString:@"b" startingAtIndex:0]);
    XCTAssertNotNil([kept dataUsingEncoding:NSUTF8StringEncoding]);
    NSString *kept2 = HIMVoiceStringByKeepingTail(s, 140); // cut at high surrogate index 62 keeps pair intact
    XCTAssertEqual(kept2.length, (NSUInteger)140);
    XCTAssertTrue([kept2 hasPrefix:@"😀"]);
    XCTAssertNotNil([kept2 dataUsingEncoding:NSUTF8StringEncoding]);
}

- (void)testCorruptLIDModelAndEmptyInputReportStatusMinusOneOnMainThread {
    NSString *badLid = [self.tempDir stringByAppendingPathComponent:@"bad-linylid.bin"];
    NSMutableData *junk = [NSMutableData dataWithLength:4096];
    memset(junk.mutableBytes, 0x5a, junk.length);
    [junk writeToFile:badLid atomically:YES];
    NSString *vadPath = [HIMRepoRootFromTestFile() stringByAppendingPathComponent:@"tinyasr/models-unpacked/silero_vad.onnx"];

    TinyAsrEngine *engine = [[TinyAsrEngine alloc] init];
    XCTestExpectation *corruptDone = [self expectationWithDescription:@"corrupt lid completion"];
    __block BOOL corruptOnMain = NO;
    __block int32_t corruptStatus = 0;
    [engine detectLanguageWithSamples:(const float *)junk.bytes
                                count:100
                              lidPath:badLid
                              vadPath:vadPath
                           candidates:@[ @"en", @"zh-Hans" ]
                           completion:^(NSString *lang, float prob, int32_t status) {
                               corruptOnMain = [NSThread isMainThread];
                               corruptStatus = status;
                               XCTAssertNil(lang);
                               [corruptDone fulfill];
                           }];

    XCTestExpectation *emptyDone = [self expectationWithDescription:@"empty input completion"];
    __block BOOL emptyReturnedToCaller = NO;
    __block BOOL emptyOnMain = NO;
    __block int32_t emptyStatus = 0;
    [engine detectLanguageWithSamples:NULL
                                count:0
                              lidPath:badLid
                              vadPath:vadPath
                           candidates:@[ @"en" ]
                           completion:^(NSString *lang, float prob, int32_t status) {
                               emptyOnMain = [NSThread isMainThread];
                               emptyStatus = status;
                               XCTAssertTrue(emptyReturnedToCaller, @"empty-input completion must be async on main");
                               [emptyDone fulfill];
                           }];
    emptyReturnedToCaller = YES;

    [self waitForExpectationsWithTimeout:10.0 handler:nil];
    XCTAssertTrue(corruptOnMain);
    XCTAssertEqual(corruptStatus, -1);
    XCTAssertTrue(emptyOnMain);
    XCTAssertEqual(emptyStatus, -1);
}

- (void)testCancelBeforeQueuedDownloadStartsIsNotLost {
    HIMBlockingDownloadModelManager *manager =
        [[HIMBlockingDownloadModelManager alloc] initWithUserModelDirectory:self.tempDir bundle:[NSBundle bundleForClass:[self class]]];
    manager.firstDownloadEntered = dispatch_semaphore_create(0);
    manager.releaseFirstDownload = dispatch_semaphore_create(0);

    XCTestExpectation *firstDone = [self expectationWithDescription:@"first superseded"];
    [manager ensureModelFiles:@[ HIMVoiceVADModelFileName ]
                        label:@"VAD"
             sourcePreference:HIMVoiceDownloadSourceMirror
                     progress:nil
                   completion:^(BOOL success, NSError *error) {
                       XCTAssertFalse(success);
                       [firstDone fulfill];
                   }];

    XCTAssertEqual(dispatch_semaphore_wait(manager.firstDownloadEntered, dispatch_time(DISPATCH_TIME_NOW, 5 * NSEC_PER_SEC)), 0);
    XCTestExpectation *secondDone = [self expectationWithDescription:@"second cancelled before start"];
    __block BOOL secondSuccess = YES;
    __block NSError *secondError = nil;
    [manager ensureModelFiles:@[ HIMVoiceVADModelFileName ]
                        label:@"VAD"
             sourcePreference:HIMVoiceDownloadSourceMirror
                     progress:nil
                   completion:^(BOOL success, NSError *error) {
                       secondSuccess = success;
                       secondError = error;
                       [secondDone fulfill];
                   }];
    [manager cancelDownload];
    dispatch_semaphore_signal(manager.releaseFirstDownload);

    [self waitForExpectationsWithTimeout:10.0 handler:nil];
    XCTAssertFalse(secondSuccess);
    XCTAssertEqualObjects(secondError.domain, NSCocoaErrorDomain);
    XCTAssertEqual(secondError.code, NSUserCancelledError);
    XCTAssertEqual(manager.downloadCalls, (NSUInteger)1, @"cancelled queued download must not attempt network fetches");
}

- (void)testFetchScriptHashesMatchCatalogAndLocalUnpackedSizes {
    NSString *scriptPath = [HIMRepoRootFromTestFile() stringByAppendingPathComponent:@"scripts/fetch-asr-models.sh"];
    NSString *script = [NSString stringWithContentsOfFile:scriptPath encoding:NSUTF8StringEncoding error:nil];
    XCTAssertNotNil(script);
    NSDictionary *names = @{
        @"ZH" : @"zh.tzf",
        @"EN" : @"en-es-it-pt.tzf",
        @"VAD" : HIMVoiceVADModelFileName,
        @"LID" : HIMVoiceLIDModelFileName,
    };
    for (NSString *key in names) {
        NSRange start = [script rangeOfString:[NSString stringWithFormat:@"RAW_SHA_%@=\"", key]];
        XCTAssertNotEqual(start.location, NSNotFound);
        NSString *rest = [script substringFromIndex:NSMaxRange(start)];
        NSRange end = [rest rangeOfString:@"\""];
        NSString *sha = [rest substringToIndex:end.location];
        NSString *fileName = names[key];
        XCTAssertEqualObjects(sha, [VoiceLanguageCatalog expectedSHA256ForModelFile:fileName]);

        NSString *unpacked = [HIMRepoRootFromTestFile() stringByAppendingPathComponent:@"tinyasr/models-unpacked/"];
        unpacked = [unpacked stringByAppendingPathComponent:fileName];
        NSDictionary *attrs = [[NSFileManager defaultManager] attributesOfItemAtPath:unpacked error:nil];
        if (attrs) {
            XCTAssertEqual(attrs.fileSize, [VoiceLanguageCatalog expectedRawSizeForModelFile:fileName]);
        }
    }
}

- (void)testTinyAsrEngineReleasesModelsWhenIdleOrCancelled {
    NSString *root = HIMRepoRootFromTestFile();
    NSString *asrPath = [root stringByAppendingPathComponent:@"tinyasr/models-unpacked/zh.tzf"];
    NSString *vadPath = [root stringByAppendingPathComponent:@"tinyasr/models-unpacked/silero_vad.onnx"];
    XCTAssertTrue([[NSFileManager defaultManager] fileExistsAtPath:asrPath]);

    TinyAsrEngine *engine = [[TinyAsrEngine alloc] init];
    for (int round = 0; round < 2; round++) {
        XCTestExpectation *started = [self expectationWithDescription:[NSString stringWithFormat:@"session %d started", round]];
        __block NSUInteger token = 0;
        [engine startSessionWithLanguage:@"zh-Hans"
                                 asrPath:asrPath
                                 vadPath:vadPath
                              completion:^(BOOL success, NSError *error, NSUInteger sessionToken) {
                                  XCTAssertTrue(success, @"load failed: %@", error);
                                  token = sessionToken;
                                  [started fulfill];
                              }];
        [self waitForExpectationsWithTimeout:30.0 handler:nil];
        XCTAssertNotNil([engine valueForKey:@"_modelsPath"]);

        XCTestExpectation *stopped = [self expectationWithDescription:[NSString stringWithFormat:@"session %d stopped", round]];
        if (round == 0) {
            [engine finishSessionForToken:token
                               completion:^{
                                   XCTAssertNil([engine valueForKey:@"_modelsPath"]);
                                   XCTAssertNil([engine valueForKey:@"_lidModelPath"]);
                                   [stopped fulfill];
                               }];
        } else {
            [engine cancelSession];
            [engine finishSessionForToken:token
                               completion:^{
                                   XCTAssertNil([engine valueForKey:@"_modelsPath"]);
                                   XCTAssertNil([engine valueForKey:@"_lidModelPath"]);
                                   [stopped fulfill];
                               }];
        }
        [self waitForExpectationsWithTimeout:30.0 handler:nil];
    }
}

@end
