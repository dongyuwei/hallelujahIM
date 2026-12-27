#import "InputController.h"

#import "CandidatePanel.h"
#import "ConversionEngine.h"
#import "InputApplicationDelegate.h"
#import "InputModeSwitch.h"
#import "InputServices.h"
#import "MarkedTextState.h"
#import "PinyinCandidateRows.h"
#import "PinyinSegmenter.h"
#import "PreferenceKeys.h"
#import "PreferencesWindowController.h"
#import "RimeEngine.h"
#import "RimeKeymap.h"
#import "VoiceInputService.h"
#import "VoiceInputSupport.h"
#import "SentenceCapitalization.h"

typedef NSInteger KeyCode;
static const KeyCode KEY_RETURN = 36, KEY_SPACE = 49, KEY_DELETE = 51, KEY_ESC = 53, KEY_ARROW_DOWN = 125, KEY_ARROW_UP = 126,
                     KEY_ARROW_LEFT = 123, KEY_ARROW_RIGHT = 124;

static BOOL HasStrongChineseCandidates(NSArray<NSString *> *candidates) {
    NSUInteger strongCount = 0;
    for (NSString *candidate in candidates) {
        NSUInteger hanCount = 0;
        for (NSUInteger i = 0; i < candidate.length; i++) {
            unichar c = [candidate characterAtIndex:i];
            if (c >= 0x4e00 && c <= 0x9fff) {
                hanCount++;
            }
        }
        if (hanCount >= 2 && ++strongCount >= 2) {
            return YES;
        }
    }
    return NO;
}

@interface InputController () <CandidatePanelDelegate> {
    InputServices *_services;
    HIMVoiceTriggerState _voiceTriggerState;
}
@end

@implementation InputController

- (instancetype)init {
    return [self initWithServices:[InputServices sharedServices]];
}

- (instancetype)initWithServer:(IMKServer *)server delegate:(id)delegate client:(id)inputClient {
    self = [super initWithServer:server delegate:delegate client:inputClient];
    if (self) {
        [self configureWithServices:[InputServices sharedServices]];
    }
    return self;
}

- (instancetype)initWithServices:(InputServices *)services {
    self = [super init];
    if (self) {
        [self configureWithServices:services];
    }
    return self;
}

- (void)configureWithServices:(InputServices *)services {
    _services = services;
    _preferences = services.preferences;
    _conversionEngine = services.conversionEngine;
    _rimeEngine = services.rimeEngine;
    _candidatePanel = services.candidatePanel;
    _candidates = [NSMutableArray array];
    HIMVoiceTriggerReset(&_voiceTriggerState);
}

- (VoiceInputService *)voiceService {
    return _services.voiceInputService;
}

- (void)dealloc {
    [_rimeEngine destroySession:(RimeSessionId)_rimeSession];
    _rimeSession = 0;
}

- (NSUInteger)recognizedEvents:(id)sender {
    return NSEventMaskKeyDown | NSEventMaskFlagsChanged | NSEventMaskLeftMouseDown | NSEventMaskRightMouseDown | NSEventMaskOtherMouseDown;
}

- (BOOL)handleEvent:(NSEvent *)event client:(id)sender {
    NSUInteger modifiers = event.modifierFlags;
    BOOL isKeyOrFlagsEvent = (event.type == NSEventTypeKeyDown || event.type == NSEventTypeKeyUp || event.type == NSEventTypeFlagsChanged);
    unsigned short keyCode = isKeyOrFlagsEvent ? event.keyCode : 0;
    auto recordHistory = [&]() {
        _lastModifiers[0] = _lastModifiers[1];
        _lastEventTypes[0] = _lastEventTypes[1];
        _lastModifiers[1] = modifiers;
        _lastEventTypes[1] = event.type;
    };

    BOOL voiceEnabled = [_preferences boolForKey:HIMPreferenceEnableVoiceInput];
    if (voiceEnabled) {
        VoiceInputService *voiceService = [self voiceService];
        if (voiceService.isActive) {
            _currentClient = sender;
            if (event.type == NSEventTypeKeyDown) {
                HIMVoiceTriggerReset(&_voiceTriggerState);
                [voiceService cancel];
                if (event.keyCode == KEY_ESC) {
                    recordHistory();
                    return YES;
                }
                // Non-ESC typing takes back the keyboard: cancel first (state becomes Idle synchronously,
                // so no late ASR insert can clobber marked text) and let this key compose normally.
            } else if (HIMVoiceTriggerHandleEvent(&_voiceTriggerState, event.type, keyCode, modifiers, event.timestamp)) {
                [voiceService stopAndFinish];
                recordHistory();
                return YES;
            }
        } else if (HIMVoiceTriggerHandleEvent(&_voiceTriggerState, event.type, keyCode, modifiers, event.timestamp)) {
            [self startVoiceInputWithClient:sender];
            recordHistory();
            return YES;
        }
    } else {
        HIMVoiceTriggerReset(&_voiceTriggerState);
    }

    BOOL handled = NO;
    switch (event.type) {
    case NSEventTypeFlagsChanged:
        if (_lastEventTypes[1] == NSEventTypeFlagsChanged && _lastModifiers[1] == modifiers) {
            recordHistory();
            return YES;
        }
        if (ShouldSwitchInputModeOnFlagsChanged(event.type, modifiers, _lastEventTypes[1], _lastModifiers[1], event.keyCode,
                                                [_preferences boolForKey:HIMPreferenceEnableLeftShiftSwitch])) {
            [self cycleInputMode:sender];
        }
        break;
    case NSEventTypeKeyDown:
        if (_inputMode == InputModeRawEnglish) {
            break;
        }
        if (modifiers & NSEventModifierFlagCommand) {
            break;
        }
        if (_inputMode == InputModePinyin) {
            handled = [self onRimeKeyEvent:event client:sender];
            break;
        }
        if (modifiers & (NSEventModifierFlagOption | NSEventModifierFlagControl)) {
            break;
        }
        handled = [self onKeyEvent:event client:sender];
        break;
    default:
        break;
    }

    recordHistory();
    return handled;
}

// Right Command (or left Shift when enabled) cycles: hallelujah-english ->
// pinyin -> raw-english -> back. Switching away commits buffered English and
// flushes unconverted pinyin raw input.
- (void)cycleInputMode:(id)sender {
    if ([_preferences boolForKey:HIMPreferenceEnableVoiceInput] && [self voiceService].isActive) {
        [[self voiceService] stopAndFinish];
    }
    switch (_inputMode) {
    case InputModeHallelujahEnglish: {
        NSString *bufferedText = [self originalBuffer];
        if (bufferedText.length > 0) {
            [self commitCompositionWithoutSpace:sender];
        }
        break;
    }
    case InputModeRawEnglish:
        break;
    case InputModePinyin: {
        RimeSessionId session = (RimeSessionId)_rimeSession;
        NSString *rawInput = [_rimeEngine rawInput:session];
        [_rimeEngine clearComposition:session];
        if (rawInput.length > 0) {
            [sender insertText:rawInput replacementRange:NSMakeRange(NSNotFound, NSNotFound)];
        }
        break;
    }
    }
    InputMode next = (InputMode)((_inputMode + 1) % 3);
    if (next == InputModePinyin && ![_preferences boolForKey:HIMPreferenceEnablePinyinInput]) {
        next = InputModeRawEnglish;
    }
    _inputMode = next;
    [self reset];
}

- (BOOL)onRimeKeyEvent:(NSEvent *)event client:(id)sender {
    _currentClient = sender;

    if (_rimeSession == 0 || ![_rimeEngine sessionAlive:(RimeSessionId)_rimeSession]) {
        _rimeSession = [_rimeEngine createSession];
    }
    RimeSessionId session = (RimeSessionId)_rimeSession;
    if (session == 0) {
        return NO;
    }

    NSString *rawInput = [_rimeEngine rawInput:session];
    if (rawInput.length > 0) {
        NSString *chars = event.characters;
        if (chars.length == 1) {
            unichar ch = [chars characterAtIndex:0];
            if (ch >= '1' && ch <= '9' && [self onCandidateDigitKey:chars sender:sender]) {
                return YES;
            }
            if (ch == ' ' && [self commitHighlightedCandidateWithSpace:YES sender:sender]) {
                return YES;
            }
        }
        if (event.keyCode == KEY_RETURN && [self commitHighlightedCandidateWithSpace:NO sender:sender]) {
            return YES;
        }
        if ((event.keyCode == KEY_ARROW_DOWN || event.keyCode == KEY_ARROW_UP || event.keyCode == KEY_ARROW_LEFT ||
             event.keyCode == KEY_ARROW_RIGHT) &&
            [self navigateGridPanelWithKeyCode:event.keyCode sender:sender]) {
            return YES;
        }
    }

    // Punctuation uses shifted character (librime punctuator matches keysym);
    // non-ASCII input with modifiers keeps its composed character.
    NSString *keyChars = event.charactersIgnoringModifiers;
    NSEventModifierFlags relevantModifiers =
        event.modifierFlags & (NSEventModifierFlagShift | NSEventModifierFlagCapsLock | NSEventModifierFlagControl |
                               NSEventModifierFlagOption | NSEventModifierFlagCommand);
    BOOL capitalModifiersOnly = (relevantModifiers & ~(NSEventModifierFlagShift | NSEventModifierFlagCapsLock)) == 0;
    if (keyChars.length > 0) {
        unichar first = [keyChars characterAtIndex:0];
        BOOL isLetter = [[NSCharacterSet letterCharacterSet] characterIsMember:first];
        if ((capitalModifiersOnly && !isLetter) || (!capitalModifiersOnly && first > 0x7f)) {
            keyChars = event.characters;
        }
    }

    int keycode = [RimeKeymap rimeKeycodeForKeyCode:event.keyCode character:keyChars modifierFlags:event.modifierFlags];
    if (keycode == RimeXK_VoidSymbol) {
        return NO;
    }
    int mask = [RimeKeymap rimeMaskForModifiers:event.modifierFlags];
    BOOL handled = [_rimeEngine processKey:session keycode:keycode mask:mask];
    [self rimeUpdate:sender];
    return handled;
}

- (BOOL)onCandidateDigitKey:(NSString *)chars sender:(id)sender {
    int digit = chars.intValue;
    if (digit < 1 || digit > 9) {
        return NO;
    }
    NSInteger index = [_candidatePanel indexForDigit:digit];
    if (index == NSNotFound || index >= (NSInteger)_candidates.count) {
        return NO;
    }
    [self commitSelectedRow:index withSpace:YES sender:sender];
    return YES;
}

- (BOOL)commitHighlightedCandidateWithSpace:(BOOL)withSpace sender:(id)sender {
    if (_candidates.count == 0) {
        return NO;
    }
    NSInteger row = _panelHighlight;
    if (row < 0 || row >= (NSInteger)_candidates.count) {
        row = 0;
    }
    [self commitSelectedRow:row withSpace:withSpace sender:sender];
    return YES;
}

- (BOOL)navigateGridPanelWithKeyCode:(NSInteger)keyCode sender:(id)sender {
    if (_candidates.count == 0) {
        return NO;
    }
    switch (keyCode) {
    case KEY_ARROW_LEFT:
        [_candidatePanel gridMoveLeft];
        break;
    case KEY_ARROW_RIGHT:
        [_candidatePanel gridMoveRight];
        break;
    case KEY_ARROW_UP:
        [_candidatePanel gridMoveUp];
        break;
    case KEY_ARROW_DOWN:
        [_candidatePanel gridMoveDown];
        break;
    default:
        return NO;
    }
    [self syncHighlightFromPanel];
    return YES;
}

- (void)syncHighlightFromPanel {
    _panelHighlight = _candidatePanel.selectedIndex;
    [self applyHighlightToComposition];
    NSString *annotation = [self annotationForHighlightedCandidate];
    if (annotation != nil) {
        [_candidatePanel setAnnotation:annotation];
    }
}

- (void)applyHighlightToComposition {
    if (_inputMode == InputModePinyin || _panelHighlight < 0 || _panelHighlight >= (NSInteger)_candidates.count) {
        return;
    }
    NSString *word = _candidates[_panelHighlight];
    [self setComposedBuffer:word];
    [self showPreeditString:word];
}

- (NSString *)annotationForHighlightedCandidate {
    if (_inputMode == InputModePinyin || ![_preferences boolForKey:HIMPreferenceShowTranslation]) {
        return nil;
    }
    if (_panelHighlight < 0 || _panelHighlight >= (NSInteger)_candidates.count) {
        return @"";
    }
    return [_conversionEngine getAnnotation:_candidates[_panelHighlight]] ?: @"";
}

- (void)commitSelectedRow:(NSInteger)row withSpace:(BOOL)withSpace sender:(id)sender {
    if (row < 0 || row >= (NSInteger)_candidates.count) {
        return;
    }
    if (_inputMode == InputModePinyin) {
        if ([_pinyinRows rowIsRawInput:row]) {
            [self commitRimeRawInput:withSpace sender:sender];
            return;
        }
        if ([_pinyinRows rowIsEnglish:row]) {
            [self commitPinyinEnglishWord:_candidates[row] withSpace:withSpace sender:sender];
            return;
        }
        [_rimeEngine selectCandidateOnCurrentPage:(RimeSessionId)_rimeSession index:[_pinyinRows rimeIndexForRow:row]];
    } else {
        [self setComposedBuffer:_candidates[row]];
        [self commitEnglishComposition:sender];
        return;
    }
    [self rimeUpdate:sender];
}

- (void)commitPinyinText:(NSString *)text withSpace:(BOOL)withSpace sender:(id)sender {
    if (withSpace && [_preferences boolForKey:HIMPreferenceCommitWordWithSpace] && text.length > 0) {
        unichar firstChar = [text characterAtIndex:0];
        unichar lastChar = [text characterAtIndex:text.length - 1];
        if (![[NSCharacterSet decimalDigitCharacterSet] characterIsMember:firstChar] && lastChar != '\'') {
            text = [NSString stringWithFormat:@"%@ ", text];
        }
    }
    [sender insertText:[text copy] replacementRange:NSMakeRange(NSNotFound, NSNotFound)];
    [self reset];
}

- (void)commitRimeRawInput:(BOOL)withSpace sender:(id)sender {
    RimeSessionId session = (RimeSessionId)_rimeSession;
    NSString *rawInput = [_rimeEngine rawInput:session];
    [_rimeEngine clearComposition:session];
    if (rawInput.length == 0) {
        [self reset];
        return;
    }
    [self commitPinyinText:rawInput withSpace:withSpace sender:sender];
}

- (void)commitPinyinEnglishWord:(NSString *)word withSpace:(BOOL)withSpace sender:(id)sender {
    [_rimeEngine clearComposition:(RimeSessionId)_rimeSession];
    [self commitPinyinText:word withSpace:withSpace sender:sender];
}

- (void)rimeUpdate:(id)sender {
    _currentClient = sender;
    RimeSessionId session = (RimeSessionId)_rimeSession;
    NSString *commitText = [_rimeEngine commitText:session];
    if (commitText.length > 0) {
        [sender insertText:commitText replacementRange:NSMakeRange(NSNotFound, NSNotFound)];
        [self forgetMarkedText];
    }

    RimeContextSnapshot *snapshot = [_rimeEngine contextSnapshot:session];
    NSString *rawInput = snapshot.rawInput;
    NSArray<NSString *> *englishCandidates = @[];
    if (snapshot.page == 0) {
        englishCandidates = [_conversionEngine englishCandidatesForNonPinyinInput:rawInput];
        if (englishCandidates.count == 0) {
            englishCandidates = [_conversionEngine spellingSuggestionsForNonPinyinInput:rawInput];
        }
    }

    NSString *lowerInput = rawInput.lowercaseString;
    NSUInteger prefixLength = [PinyinSegmenter completePrefixLength:lowerInput];
    NSUInteger chineseLeadCount = 0;
    if (englishCandidates.count > 0 && lowerInput.length >= 4 && prefixLength >= 3 && prefixLength * 10 >= lowerInput.length * 7 &&
        [PinyinSegmenter hasPlausibleAbbreviationTail:lowerInput prefixLength:prefixLength] &&
        HasStrongChineseCandidates(snapshot.candidates)) {
        chineseLeadCount = MIN((NSUInteger)3, snapshot.candidates.count);
    }
    _pinyinRows = [[PinyinCandidateRows alloc] initWithRawInput:rawInput
                                              englishCandidates:englishCandidates
                                                 rimeCandidates:snapshot.candidates
                                               chineseLeadCount:chineseLeadCount
                                              preferredPosition:[_preferences integerForKey:HIMPreferencePinyinRawInputPosition]];
    _candidates = [_pinyinRows.rows mutableCopy];
    _panelHighlight = 0;

    NSString *preedit = snapshot.preedit;
    if (preedit.length == 0) {
        [_candidatePanel hide];
        [self clearMarkedTextOnClient:sender];
        return;
    }

    [_candidatePanel updateCandidates:_candidates annotation:nil atClient:_currentClient];

    NSRange fullRange = NSMakeRange(0, preedit.length);
    NSDictionary *rawAttrs = [self markForStyle:kTSMHiliteSelectedRawText atRange:fullRange];
    NSMutableAttributedString *attrString = [[NSMutableAttributedString alloc] initWithString:preedit attributes:rawAttrs];
    NSInteger selStart = MAX(0, MIN((NSInteger)preedit.length, snapshot.selStart));
    NSInteger selLength = MAX(0, MIN((NSInteger)preedit.length - selStart, snapshot.selLength));
    if (selLength > 0) {
        NSRange convertedRange = NSMakeRange(selStart, selLength);
        NSDictionary *convertedAttrs = [self markForStyle:kTSMHiliteConvertedText atRange:convertedRange];
        [attrString setAttributes:convertedAttrs range:convertedRange];
    }
    NSUInteger caretPos = MIN((NSUInteger)preedit.length, (NSUInteger)MAX(0, snapshot.caretPos));
    [self setMarkedTextIfChanged:attrString selectionRange:NSMakeRange(caretPos, 0) replacementRange:NSMakeRange(NSNotFound, NSNotFound)];
}

- (BOOL)onKeyEvent:(NSEvent *)event client:(id)sender {
    _currentClient = sender;
    NSInteger keyCode = event.keyCode;
    NSString *characters = event.characters ?: @"";
    NSString *bufferedText = [self originalBuffer];
    BOOL hasBufferedText = bufferedText.length > 0;

    if (keyCode == KEY_DELETE) {
        return hasBufferedText ? [self deleteBackward:sender] : NO;
    }
    if (keyCode == KEY_SPACE) {
        if (hasBufferedText) {
            [self commitComposition:sender];
            return YES;
        }
        return NO;
    }
    if (keyCode == KEY_RETURN) {
        if (hasBufferedText) {
            [self commitCompositionWithoutSpace:sender];
            return YES;
        }
        return NO;
    }
    if (keyCode == KEY_ESC) {
        [self clearMarkedTextOnClient:sender];
        [self reset];
        return YES;
    }

    unichar ch = characters.length > 0 ? [characters characterAtIndex:0] : 0;
    if ((ch >= 'a' && ch <= 'z') || (ch >= 'A' && ch <= 'Z')) {
        if (!hasBufferedText) {
            _capitalizeComposition = [_preferences boolForKey:HIMPreferenceAutoCapitalizeSentences] && HIMShouldCapitalizeClient(sender);
            if (_capitalizeComposition) {
                characters = HIMUppercaseInitial(characters);
            }
        }
        [self originalBufferAppend:characters];
        [self refreshEnglishCandidates];
        _panelHighlight = 0;
        [_candidatePanel updateCandidates:_candidates annotation:[self annotationForHighlightedCandidate] atClient:_currentClient];
        [self applyHighlightToComposition];
        return YES;
    }

    BOOL isCandidatesVisible = [_candidatePanel isVisible];
    if (isCandidatesVisible &&
        (keyCode == KEY_ARROW_DOWN || keyCode == KEY_ARROW_UP || keyCode == KEY_ARROW_LEFT || keyCode == KEY_ARROW_RIGHT)) {
        return [self navigateGridPanelWithKeyCode:keyCode sender:sender];
    }

    if (ch >= '0' && ch <= '9') {
        if (!hasBufferedText) {
            [self appendToComposedBuffer:characters];
            [self commitCompositionWithoutSpace:sender];
            return YES;
        }
        if (isCandidatesVisible) {
            NSInteger index = [_candidatePanel indexForDigit:ch - '0'];
            if (index == NSNotFound || index >= (NSInteger)_candidates.count) {
                return NO;
            }
            NSString *candidate = _candidates[index];
            [self setComposedBuffer:candidate];
            [self setOriginalBuffer:candidate];
            [self commitComposition:sender];
            return YES;
        }
    }

    if ([[NSCharacterSet punctuationCharacterSet] characterIsMember:ch] || [[NSCharacterSet symbolCharacterSet] characterIsMember:ch]) {
        if (hasBufferedText) {
            [self appendToComposedBuffer:characters];
            [self commitCompositionWithoutSpace:sender];
            return YES;
        }
    }
    return NO;
}

- (BOOL)deleteBackward:(id)sender {
    NSString *originalText = [self originalBuffer];
    if (originalText.length == 0) {
        return NO;
    }
    NSString *convertedString = [originalText substringToIndex:originalText.length - 1];
    [self setComposedBuffer:convertedString];
    [self setOriginalBuffer:convertedString];

    if (convertedString.length > 0) {
        [self refreshEnglishCandidates];
        _panelHighlight = 0;
        [_candidatePanel updateCandidates:_candidates annotation:[self annotationForHighlightedCandidate] atClient:_currentClient];
        [self applyHighlightToComposition];
    } else {
        [self clearMarkedTextOnClient:sender];
        [self reset];
    }
    return YES;
}

- (void)commitComposition:(id)sender {
    if (_inputMode == InputModePinyin) {
        RimeSessionId session = (RimeSessionId)_rimeSession;
        NSString *rawInput = [_rimeEngine rawInput:session];
        [_rimeEngine clearComposition:session];
        if (rawInput.length > 0) {
            [sender insertText:rawInput replacementRange:NSMakeRange(NSNotFound, NSNotFound)];
        }
        [self reset];
        return;
    }
    [self commitEnglishComposition:sender];
}

- (void)commitEnglishComposition:(id)sender {
    NSString *text = [self composedBuffer];
    if (text.length == 0) {
        text = [self originalBuffer];
    }
    if (text.length > 0 && [_preferences boolForKey:HIMPreferenceCommitWordWithSpace]) {
        unichar firstChar = [text characterAtIndex:0];
        unichar lastChar = [text characterAtIndex:text.length - 1];
        if (![[NSCharacterSet decimalDigitCharacterSet] characterIsMember:firstChar] && lastChar != '\'') {
            text = [NSString stringWithFormat:@"%@ ", text];
        }
    }
    [sender insertText:[text copy] replacementRange:NSMakeRange(NSNotFound, NSNotFound)];
    [self reset];
}

- (void)commitCompositionWithoutSpace:(id)sender {
    NSString *text = [self composedBuffer];
    if (text.length == 0) {
        text = [self originalBuffer];
    }
    [sender insertText:[text copy] replacementRange:NSMakeRange(NSNotFound, NSNotFound)];
    [self reset];
}

- (void)reset {
    [self forgetMarkedText];
    _capitalizeComposition = NO;
    [self setComposedBuffer:@""];
    [self setOriginalBuffer:@""];
    _candidates = [NSMutableArray array];
    _pinyinRows = nil;
    _panelHighlight = 0;
    [_candidatePanel updateCandidates:@[] annotation:@"" atClient:_currentClient];
}

- (NSMutableString *)composedBuffer {
    if (_composedBuffer == nil) {
        _composedBuffer = [[NSMutableString alloc] init];
    }
    return _composedBuffer;
}

- (void)setComposedBuffer:(NSString *)string {
    [[self composedBuffer] setString:string ?: @""];
}

- (NSMutableString *)originalBuffer {
    if (_originalBuffer == nil) {
        _originalBuffer = [[NSMutableString alloc] init];
    }
    return _originalBuffer;
}

- (void)setOriginalBuffer:(NSString *)input {
    [[self originalBuffer] setString:input ?: @""];
}

- (void)showPreeditString:(NSString *)input {
    NSRange selectionRange = NSMakeRange(input.length, 0);
    NSString *originalBuff = [self originalBuffer];
    NSString *display = input;
    if ([input.lowercaseString hasPrefix:originalBuff.lowercaseString]) {
        display = [NSString stringWithFormat:@"%@%@", originalBuff, [input substringFromIndex:originalBuff.length]];
    }
    if ([self.markedText isCurrentForString:display selectionRange:selectionRange client:_currentClient]) {
        return;
    }
    NSDictionary *attrs = [self markForStyle:kTSMHiliteSelectedRawText atRange:NSMakeRange(0, input.length)];
    NSAttributedString *attrString = [[NSAttributedString alloc] initWithString:display attributes:attrs];
    [self setMarkedTextIfChanged:attrString selectionRange:selectionRange replacementRange:NSMakeRange(NSNotFound, NSNotFound)];
}

- (MarkedTextState *)markedText {
    if (_markedText == nil) {
        _markedText = [[MarkedTextState alloc] init];
    }
    return _markedText;
}

- (void)setMarkedTextIfChanged:(NSAttributedString *)attrString
                selectionRange:(NSRange)selectionRange
              replacementRange:(NSRange)replacementRange {
    MarkedTextState *markedText = [self markedText];
    if ([markedText isCurrentForAttributedString:attrString selectionRange:selectionRange client:_currentClient]) {
        return;
    }
    [markedText recordAttributedString:attrString selectionRange:selectionRange client:_currentClient];
    [_currentClient setMarkedText:attrString selectionRange:selectionRange replacementRange:replacementRange];
}

- (void)clearMarkedTextOnClient:(id)client {
    if (!client) {
        return;
    }
    _currentClient = client;
    [self setMarkedTextIfChanged:[[NSAttributedString alloc] initWithString:@""]
                  selectionRange:NSMakeRange(0, 0)
                replacementRange:NSMakeRange(NSNotFound, NSNotFound)];
}

- (void)forgetMarkedText {
    [[self markedText] forget];
}

- (void)originalBufferAppend:(NSString *)input {
    [[self originalBuffer] appendString:input];
    [self showPreeditString:[self originalBuffer]];
}

- (void)appendToComposedBuffer:(NSString *)input {
    [[self composedBuffer] appendString:input];
}

- (void)refreshEnglishCandidates {
    NSArray<NSString *> *candidates = [_conversionEngine getCandidates:[self originalBuffer]];
    if (_capitalizeComposition) {
        NSMutableArray<NSString *> *capitalized = [NSMutableArray arrayWithCapacity:candidates.count];
        for (NSString *candidate in candidates) {
            [capitalized addObject:HIMUppercaseInitial(candidate)];
        }
        candidates = [[NSOrderedSet orderedSetWithArray:capitalized] array];
    }
    _candidates = [NSMutableArray arrayWithArray:candidates];
}

- (void)candidatePanel:(CandidatePanel *)panel clickedIndex:(NSInteger)index {
    [self commitSelectedRow:index withSpace:YES sender:_currentClient];
}

- (void)activateServer:(id)sender {
    _currentClient = sender;
    [sender overrideKeyboardWithKeyboardNamed:@"com.apple.keylayout.US"];
    _candidatePanel.delegate = self;
    [self reset];
}

- (void)deactivateServer:(id)sender {
    // Intentionally stopAndFinish (not cancel): final dictated tail is still committed to the client.
    if ([_preferences boolForKey:HIMPreferenceEnableVoiceInput] && [self voiceService].isActive) {
        [[self voiceService] stopAndFinish];
    }
    [_rimeEngine clearComposition:(RimeSessionId)_rimeSession];
    [self clearMarkedTextOnClient:sender];
    [self reset];
}

- (void)startVoiceInputWithClient:(id)sender {
    if (!sender) {
        return;
    }
    _currentClient = sender;
    if (_inputMode == InputModePinyin) {
        RimeSessionId session = (RimeSessionId)_rimeSession;
        if (session != 0) {
            NSString *rawInput = [_rimeEngine rawInput:session];
            [_rimeEngine clearComposition:session];
            if (rawInput.length > 0) {
                [sender insertText:rawInput replacementRange:NSMakeRange(NSNotFound, NSNotFound)];
                [self forgetMarkedText];
            }
        }
    } else if ([self originalBuffer].length > 0 || [self composedBuffer].length > 0) {
        [self commitCompositionWithoutSpace:sender];
    }
    [self reset];
    [[self voiceService] startWithClient:sender];
}

- (NSMenu *)menu {
    return [(InputApplicationDelegate *)NSApp.delegate menu];
}

- (void)showIMEPreferences:(id)sender {
    InputServices *services = [[InputServices alloc] initWithPreferences:_preferences
                                                        conversionEngine:_conversionEngine
                                                              rimeEngine:_rimeEngine
                                                          candidatePanel:_candidatePanel];
    [PreferencesWindowController showPreferencesWithServices:services];
}

- (void)clickAbout:(NSMenuItem *)sender {
    [self openUrl:@"https://github.com/dongyuwei/hallelujahIM"];
}

- (void)clickUpgrade:(NSMenuItem *)sender {
    [self openUrl:@"https://github.com/dongyuwei/hallelujahIM/releases/latest"];
}

- (void)openUrl:(NSString *)url {
    NSWorkspaceOpenConfiguration *configuration = [NSWorkspaceOpenConfiguration new];
    configuration.promptsUserIfNeeded = YES;
    configuration.createsNewApplicationInstance = NO;
    [[NSWorkspace sharedWorkspace] openURL:[NSURL URLWithString:url]
                             configuration:configuration
                         completionHandler:^(NSRunningApplication *_Nullable app, NSError *_Nullable error) {
                             if (error) {
                                 NSLog(@"Failed to open URL: %@", error.localizedDescription);
                             }
                         }];
}

@end
