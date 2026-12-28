#import "PreferencesWindowController.h"
#import "CandidatePanel.h"
#import "CandidateTheme.h"
#import "ConversionEngine.h"
#import "InputServices.h"
#import "PinyinCandidateRows.h"
#import "PreferenceKeys.h"
#import "TinyAsrEngine.h"
#import "VoiceInputService.h"
#import "VoiceInputSupport.h"
#import "VoiceLanguageCatalog.h"
#import "VoiceModelManager.h"
#include <math.h>

static PreferencesWindowController *sharedWindow = nil;

static const CGFloat kMaxTableHeight = 160;

@interface PreferencesWindowController () <NSTableViewDataSource, NSTableViewDelegate>
@end

@implementation PreferencesWindowController {
    NSTableView *_substitutionsTable;
    NSArray<NSString *> *_substitutionKeys;
    NSDictionary<NSString *, NSString *> *_substitutions;
    NSTextField *_shortcutField;
    NSTextField *_expansionField;
    NSButton *_removeButton;
    NSLayoutConstraint *_tableHeightConstraint;
    InputServices *_services;
    NSButton *_enableVoiceCheckbox;
    NSPopUpButton *_voiceLanguagePopup;
    NSPopUpButton *_voiceSourcePopup;
    NSTextField *_voiceModelStatusLabel;
    NSProgressIndicator *_voiceDownloadProgress;
    NSButton *_voiceDownloadButton;
    NSButton *_voiceCancelDownloadButton;
    BOOL _voiceDownloadInProgress;
    NSUInteger _voiceDownloadSeq;
    dispatch_block_t _voiceAutoDownloadDebounce;
    NSPopUpButton *_autoCandidate1Popup;
    NSPopUpButton *_autoCandidate2Popup;
    NSTextField *_autoCandidateHintLabel;
    NSStackView *_autoCandidate1Row;
    NSStackView *_autoCandidate2Row;
}

- (void)setServices:(InputServices *)services {
    _services = services;
}

+ (void)showPreferences {
    [self showPreferencesWithServices:[InputServices sharedServices]];
}

+ (void)showPreferencesWithServices:(InputServices *)services {
    if (!sharedWindow) {
        sharedWindow = [[PreferencesWindowController alloc] initWithServices:services];
    } else {
        [sharedWindow setServices:services];
    }
    [sharedWindow reloadVoiceControls];
    NSWindow *window = sharedWindow.window;
    // Clicking the IM menu leaves the host app active, and this background
    // (LSUIElement) app can lose the activation race — the window would stay
    // buried under the host app's windows. Float above normal windows so it is
    // always visible (including over fullscreen hosts); activation below only
    // decides whether it also takes focus without an extra click.
    window.level = NSFloatingWindowLevel;
    window.collectionBehavior = NSWindowCollectionBehaviorCanJoinAllSpaces | NSWindowCollectionBehaviorFullScreenAuxiliary;
    [window makeKeyAndOrderFront:nil];
    // Deferred one tick: the menu click first completes the host app's own
    // activation, which would otherwise push us right back down.
    dispatch_async(dispatch_get_main_queue(), ^{
        if (@available(macOS 14.0, *)) {
            [NSApp activate];
        } else {
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
            [NSApp activateIgnoringOtherApps:YES];
#pragma clang diagnostic pop
        }
        [window makeKeyAndOrderFront:nil];
    });
}

- (instancetype)init {
    return [self initWithServices:[InputServices sharedServices]];
}

- (instancetype)initWithServices:(InputServices *)services {
    self = [super initWithWindow:nil];
    if (self) {
        _services = services;
        NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 560, 745)
                                                       styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable
                                                         backing:NSBackingStoreBuffered
                                                           defer:NO];
        window.title = @"Hallelujah Preferences";
        // The controller keeps the window alive across closes.
        window.releasedWhenClosed = NO;
        window.contentView = [self buildContentView];
        [window center];
        self.window = window;
        [self reloadSubstitutions];
        [self reloadVoiceControls];
    }
    return self;
}

- (NSView *)buildContentView {
    NSTextField *prefsHeader = [self sectionHeader:@"Preferences"];

    NSButton *showTranslation = [NSButton checkboxWithTitle:@"Show translation" target:self action:@selector(toggleTranslation:)];
    showTranslation.state =
        [_services.preferences boolForKey:HIMPreferenceShowTranslation] ? NSControlStateValueOn : NSControlStateValueOff;

    NSButton *commitWithSpace = [NSButton checkboxWithTitle:@"Commit word with space" target:self action:@selector(toggleCommitWithSpace:)];
    commitWithSpace.state =
        [_services.preferences boolForKey:HIMPreferenceCommitWordWithSpace] ? NSControlStateValueOn : NSControlStateValueOff;

    NSPopUpButton *gridColumns = [[NSPopUpButton alloc] init];
    for (NSInteger n = 5; n <= 9; n++) {
        [gridColumns addItemWithTitle:[NSString stringWithFormat:@"%ld", (long)n]];
        gridColumns.lastItem.tag = n;
    }
    [gridColumns selectItemWithTag:[_services.preferences integerForKey:HIMPreferenceGridColumns]];
    gridColumns.target = self;
    gridColumns.action = @selector(chooseGridColumns:);

    NSPopUpButton *skin = [[NSPopUpButton alloc] init];
    NSString *currentSkin = [_services.preferences stringForKey:HIMPreferenceSkin] ?: [CandidateTheme defaultSkinID];
    for (NSString *skinID in [CandidateTheme allSkinIDs]) {
        [skin addItemWithTitle:[self displayNameForSkinID:skinID]];
        skin.lastItem.representedObject = skinID;
        // Preview the skin on each item: active-word color on the panel background.
        skin.lastItem.attributedTitle = [self attributedSkinTitle:skinID];
        if ([skinID isEqualToString:currentSkin]) {
            [skin selectItem:skin.lastItem];
        }
    }
    skin.target = self;
    skin.action = @selector(chooseSkin:);

    NSButton *enablePinyin = [NSButton checkboxWithTitle:@"Enable pinyin (Rime) input" target:self action:@selector(togglePinyin:)];
    enablePinyin.state = [_services.preferences boolForKey:HIMPreferenceEnablePinyinInput] ? NSControlStateValueOn : NSControlStateValueOff;

    NSButton *leftShiftSwitch = [NSButton checkboxWithTitle:@"Use left Shift to switch input modes"
                                                     target:self
                                                     action:@selector(toggleLeftShiftSwitch:)];
    leftShiftSwitch.state =
        [_services.preferences boolForKey:HIMPreferenceEnableLeftShiftSwitch] ? NSControlStateValueOn : NSControlStateValueOff;

    NSPopUpButton *pinyinPosition = [[NSPopUpButton alloc] init];
    for (NSInteger n = [PinyinCandidateRows minPosition]; n <= [PinyinCandidateRows maxPosition]; n++) {
        [pinyinPosition addItemWithTitle:[NSString stringWithFormat:@"%ld", (long)n]];
        pinyinPosition.lastItem.tag = n;
    }
    [pinyinPosition
        selectItemWithTag:[PinyinCandidateRows clampedPosition:[_services.preferences integerForKey:HIMPreferencePinyinRawInputPosition]]];
    pinyinPosition.target = self;
    pinyinPosition.action = @selector(choosePinyinPosition:);

    NSTextField *subsHeader = [self sectionHeader:@"Substitutions"];
    NSTextField *hint = [self substitutionsHint];
    NSScrollView *scroll = [self substitutionsScrollView];
    NSStackView *fieldRow = [self substitutionsFieldRow];

    NSView *columnsRow = [self formRowWithControl:gridColumns label:@"Grid columns (5-9)"];
    NSView *skinRow = [self formRowWithControl:skin label:@"Skin"];
    NSView *positionRow = [self formRowWithControl:pinyinPosition label:@"Pinyin raw input candidate position"];

    _enableVoiceCheckbox = [NSButton checkboxWithTitle:@"Enable voice input (tap Right Option to start/stop)"
                                                target:self
                                                action:@selector(toggleVoiceEnabledPref:)];
    _voiceLanguagePopup = [[NSPopUpButton alloc] init];
    [_voiceLanguagePopup addItemWithTitle:@"Auto-detect language"];
    _voiceLanguagePopup.lastItem.representedObject = HIMVoiceAutoLanguage;
    [_voiceLanguagePopup.menu addItem:[NSMenuItem separatorItem]];
    for (NSDictionary *entry in [VoiceLanguageCatalog allLanguages]) {
        [_voiceLanguagePopup addItemWithTitle:entry[@"name"]];
        _voiceLanguagePopup.lastItem.representedObject = entry[@"code"];
    }
    _voiceLanguagePopup.target = self;
    _voiceLanguagePopup.action = @selector(chooseVoiceLanguage:);

    _voiceSourcePopup = [[NSPopUpButton alloc] init];
    for (NSDictionary *entry in @[
             @{@"title" : @"Auto (fastest mirror)", @"code" : HIMVoiceDownloadSourceAuto},
             @{@"title" : @"HF mirror (hf-mirror.com) first", @"code" : HIMVoiceDownloadSourceMirror},
             @{@"title" : @"GitHub first", @"code" : HIMVoiceDownloadSourceGitHub}
         ]) {
        [_voiceSourcePopup addItemWithTitle:entry[@"title"]];
        _voiceSourcePopup.lastItem.representedObject = entry[@"code"];
    }
    _voiceSourcePopup.target = self;
    _voiceSourcePopup.action = @selector(chooseVoiceSource:);

    NSView *voiceLanguageRow = [self formRowWithControl:_voiceLanguagePopup label:@"Voice language"];
    _voiceModelStatusLabel = [NSTextField wrappingLabelWithString:@""];
    _voiceModelStatusLabel.font = [NSFont systemFontOfSize:11];
    _voiceModelStatusLabel.textColor = NSColor.secondaryLabelColor;

    _voiceDownloadProgress = [[NSProgressIndicator alloc] initWithFrame:NSMakeRect(0, 0, 300, 6)];
    _voiceDownloadProgress.style = NSProgressIndicatorStyleBar;
    _voiceDownloadProgress.minValue = 0;
    _voiceDownloadProgress.maxValue = 1;
    _voiceDownloadProgress.indeterminate = NO;
    _voiceDownloadProgress.hidden = YES;

    _voiceDownloadButton = [NSButton buttonWithTitle:@"Download Model" target:self action:@selector(downloadSelectedVoiceModel:)];
    _voiceCancelDownloadButton = [NSButton buttonWithTitle:@"Cancel" target:self action:@selector(cancelVoiceModelDownload:)];
    _voiceCancelDownloadButton.enabled = NO;
    NSStackView *voiceButtonsRow = [NSStackView stackViewWithViews:@[ _voiceDownloadButton, _voiceCancelDownloadButton ]];
    voiceButtonsRow.orientation = NSUserInterfaceLayoutOrientationHorizontal;
    voiceButtonsRow.spacing = 8;

    NSView *voiceSourceRow = [self formRowWithControl:_voiceSourcePopup label:@"Model download source"];

    _autoCandidate1Popup = [[NSPopUpButton alloc] init];
    _autoCandidate2Popup = [[NSPopUpButton alloc] init];
    [_autoCandidate2Popup addItemWithTitle:@"None (detect only 1 language)"];
    _autoCandidate2Popup.lastItem.representedObject = @"none";
    [_autoCandidate2Popup.menu addItem:[NSMenuItem separatorItem]];
    for (NSDictionary *entry in [VoiceLanguageCatalog allLanguages]) {
        [_autoCandidate1Popup addItemWithTitle:entry[@"name"]];
        _autoCandidate1Popup.lastItem.representedObject = entry[@"code"];
        [_autoCandidate2Popup addItemWithTitle:entry[@"name"]];
        _autoCandidate2Popup.lastItem.representedObject = entry[@"code"];
    }
    _autoCandidate1Popup.target = self;
    _autoCandidate1Popup.action = @selector(chooseAutoCandidate1:);
    _autoCandidate2Popup.target = self;
    _autoCandidate2Popup.action = @selector(chooseAutoCandidate2:);

    _autoCandidateHintLabel =
        [NSTextField wrappingLabelWithString:@"Auto-detect checks only the selected 1 or 2 languages (models download only for those)."];
    _autoCandidateHintLabel.font = [NSFont systemFontOfSize:11];
    _autoCandidateHintLabel.textColor = NSColor.secondaryLabelColor;
    _autoCandidate1Row = (NSStackView *)[self formRowWithControl:_autoCandidate1Popup label:@"Auto-detect language 1"];
    _autoCandidate2Row = (NSStackView *)[self formRowWithControl:_autoCandidate2Popup label:@"Auto-detect language 2"];

    NSTextField *voiceHeader = [self sectionHeader:@"Voice Input"];

    NSStackView *stack = [NSStackView stackViewWithViews:@[
        prefsHeader,
        showTranslation,
        commitWithSpace,
        columnsRow,
        skinRow,
        enablePinyin,
        leftShiftSwitch,
        positionRow,
        voiceHeader,
        _enableVoiceCheckbox,
        voiceLanguageRow,
        _voiceModelStatusLabel,
        _voiceDownloadProgress,
        voiceButtonsRow,
        voiceSourceRow,
        _autoCandidateHintLabel,
        _autoCandidate1Row,
        _autoCandidate2Row,
        subsHeader,
        hint,
        scroll,
        fieldRow,
        _removeButton
    ]];
    stack.orientation = NSUserInterfaceLayoutOrientationVertical;
    stack.alignment = NSLayoutAttributeLeading;
    stack.spacing = 8;
    [stack setCustomSpacing:4 afterView:prefsHeader];
    [stack setCustomSpacing:24 afterView:positionRow];
    [stack setCustomSpacing:4 afterView:voiceHeader];
    [stack setCustomSpacing:8 afterView:voiceSourceRow];
    [stack setCustomSpacing:4 afterView:_autoCandidateHintLabel];
    [stack setCustomSpacing:4 afterView:_autoCandidate1Row];
    [stack setCustomSpacing:20 afterView:_autoCandidate2Row];
    [stack setCustomSpacing:4 afterView:_voiceModelStatusLabel];
    [stack setCustomSpacing:6 afterView:_voiceDownloadProgress];
    [stack setCustomSpacing:6 afterView:voiceButtonsRow];
    [stack setCustomSpacing:4 afterView:subsHeader];
    [stack setCustomSpacing:10 afterView:hint];
    stack.edgeInsets = NSEdgeInsetsMake(16, 16, 16, 16);
    stack.translatesAutoresizingMaskIntoConstraints = NO;

    NSView *content = [[NSView alloc] init];
    [content addSubview:stack];
    [NSLayoutConstraint activateConstraints:@[
        [stack.topAnchor constraintEqualToAnchor:content.topAnchor],
        [stack.leadingAnchor constraintEqualToAnchor:content.leadingAnchor],
        [stack.trailingAnchor constraintEqualToAnchor:content.trailingAnchor],
        [stack.bottomAnchor constraintLessThanOrEqualToAnchor:content.bottomAnchor],
        // Stack width includes its edgeInsets; subtract them so these views stay
        // inside the inset instead of outdenting to the window edge.
        [hint.widthAnchor constraintEqualToAnchor:stack.widthAnchor constant:-32],
        [_autoCandidateHintLabel.widthAnchor constraintEqualToAnchor:stack.widthAnchor constant:-32],
        [_voiceDownloadProgress.widthAnchor constraintEqualToAnchor:stack.widthAnchor constant:-32],
        [_voiceDownloadProgress.heightAnchor constraintEqualToConstant:6],
        [scroll.widthAnchor constraintEqualToAnchor:stack.widthAnchor constant:-32],
    ]];
    return content;
}

- (NSTextField *)sectionHeader:(NSString *)title {
    NSTextField *label = [NSTextField labelWithString:title];
    label.font = [NSFont systemFontOfSize:[NSFont labelFontSize] weight:NSFontWeightSemibold];
    return label;
}

- (NSView *)formRowWithControl:(NSView *)control label:(NSString *)labelText {
    NSTextField *label = [NSTextField labelWithString:labelText];

    NSStackView *row = [NSStackView stackViewWithViews:@[ label, control ]];
    row.orientation = NSUserInterfaceLayoutOrientationHorizontal;
    row.spacing = 10;
    row.alignment = NSLayoutAttributeCenterY;
    row.translatesAutoresizingMaskIntoConstraints = NO;
    return row;
}

- (NSTextField *)substitutionsHint {
    NSTextField *hint = [NSTextField wrappingLabelWithString:@"Shortcuts that expand into full text (e.g. \"yem\" → \"you expand me\")"];
    hint.textColor = NSColor.secondaryLabelColor;
    return hint;
}

- (NSScrollView *)substitutionsScrollView {
    NSTableColumn *keyColumn = [[NSTableColumn alloc] initWithIdentifier:@"key"];
    keyColumn.title = @"Shortcut";
    keyColumn.width = 140;
    NSTableColumn *valueColumn = [[NSTableColumn alloc] initWithIdentifier:@"value"];
    valueColumn.title = @"Expansion";

    _substitutionsTable = [[NSTableView alloc] init];
    [_substitutionsTable addTableColumn:keyColumn];
    [_substitutionsTable addTableColumn:valueColumn];
    _substitutionsTable.dataSource = self;
    _substitutionsTable.delegate = self;
    _substitutionsTable.usesAlternatingRowBackgroundColors = YES;
    _substitutionsTable.rowSizeStyle = NSTableViewRowSizeStyleDefault;
    [_substitutionsTable sizeLastColumnToFit];

    NSScrollView *scroll = [[NSScrollView alloc] init];
    scroll.documentView = _substitutionsTable;
    scroll.hasVerticalScroller = YES;
    scroll.translatesAutoresizingMaskIntoConstraints = NO;
    // Re-fitted to the row count on every reload.
    _tableHeightConstraint = [scroll.heightAnchor constraintEqualToConstant:kMaxTableHeight];
    _tableHeightConstraint.active = YES;
    return scroll;
}

- (NSStackView *)substitutionsFieldRow {
    _shortcutField = [NSTextField textFieldWithString:@""];
    _shortcutField.placeholderString = @"shortcut";
    [_shortcutField.widthAnchor constraintEqualToConstant:140].active = YES;
    _expansionField = [NSTextField textFieldWithString:@""];
    _expansionField.placeholderString = @"expansion";
    [_expansionField.widthAnchor constraintGreaterThanOrEqualToConstant:240].active = YES;

    NSButton *addButton = [NSButton buttonWithTitle:@"Add" target:self action:@selector(addSubstitution:)];
    _removeButton = [NSButton buttonWithTitle:@"Remove" target:self action:@selector(removeSubstitution:)];
    _removeButton.enabled = NO;

    // Return in either field adds the pair.
    for (NSTextField *field in @[ _shortcutField, _expansionField ]) {
        field.target = self;
        field.action = @selector(addSubstitution:);
    }

    NSStackView *fieldRow = [NSStackView stackViewWithViews:@[ _shortcutField, _expansionField, addButton, _removeButton ]];
    fieldRow.orientation = NSUserInterfaceLayoutOrientationHorizontal;
    fieldRow.spacing = 8;
    fieldRow.alignment = NSLayoutAttributeCenterY;
    fieldRow.translatesAutoresizingMaskIntoConstraints = NO;
    return fieldRow;
}

#pragma mark - Actions

- (void)toggleTranslation:(NSButton *)sender {
    [_services.preferences setBool:sender.state == NSControlStateValueOn forKey:HIMPreferenceShowTranslation];
}

- (void)toggleCommitWithSpace:(NSButton *)sender {
    [_services.preferences setBool:sender.state == NSControlStateValueOn forKey:HIMPreferenceCommitWordWithSpace];
}

- (void)chooseGridColumns:(NSPopUpButton *)sender {
    // CandidatePanelState clamps; store the accepted value.
    [_services.candidatePanel setGridColumns:sender.selectedTag];
    [_services.preferences setInteger:[_services.candidatePanel gridColumns] forKey:HIMPreferenceGridColumns];
}

- (void)chooseSkin:(NSPopUpButton *)sender {
    NSString *skinID = sender.selectedItem.representedObject;
    if (skinID.length == 0) {
        return;
    }
    [_services.candidatePanel setSkin:skinID];
    [_services.preferences setObject:skinID forKey:HIMPreferenceSkin];
}

- (void)togglePinyin:(NSButton *)sender {
    BOOL enable = sender.state == NSControlStateValueOn;
    [_services.preferences setBool:enable forKey:HIMPreferenceEnablePinyinInput];
    if (enable) {
        // Runs synchronously on the main queue, same as launch.
        [_services startRimeEngineIfEnabled];
    }
}

- (VoiceModelManager *)voiceModelManager {
    return _services.voiceInputService.modelManager;
}

- (void)reloadVoiceControls {
    NSUserDefaults *prefs = _services.preferences;
    _enableVoiceCheckbox.state = [prefs boolForKey:HIMPreferenceEnableVoiceInput] ? NSControlStateValueOn : NSControlStateValueOff;
    NSString *lang = HIMCanonicalVoiceLanguage([prefs stringForKey:HIMPreferenceVoiceLanguage]);
    for (NSMenuItem *item in _voiceLanguagePopup.itemArray) {
        if ([item.representedObject isEqual:lang]) {
            [_voiceLanguagePopup selectItem:item];
            break;
        }
    }
    NSString *source = [prefs stringForKey:HIMPreferenceVoiceDownloadSource] ?: HIMVoiceDownloadSourceAuto;
    for (NSMenuItem *item in _voiceSourcePopup.itemArray) {
        if ([item.representedObject isEqual:source]) {
            [_voiceSourcePopup selectItem:item];
            break;
        }
    }
    _voiceLanguagePopup.enabled = !_services.voiceInputService.isActive;

    BOOL isAutoDetect = [lang isEqualToString:HIMVoiceAutoLanguage];
    NSArray<NSString *> *autoCodes =
        [VoiceLanguageCatalog sanitizedAutoCandidateCodesFromCSV:[prefs stringForKey:HIMPreferenceVoiceAutoCandidates]];
    [self selectCode:autoCodes.firstObject inPopup:_autoCandidate1Popup fallbackToFirst:YES];
    [self selectCode:(autoCodes.count > 1 ? autoCodes[1] : @"none") inPopup:_autoCandidate2Popup fallbackToFirst:NO];
    _autoCandidateHintLabel.hidden = !isAutoDetect;
    _autoCandidate1Row.hidden = !isAutoDetect;
    _autoCandidate2Row.hidden = !isAutoDetect;
    if (self.window) {
        CGFloat targetH = isAutoDetect ? 915.0 : 745.0;
        NSSize contentSize = self.window.contentView.frame.size;
        if (fabs(contentSize.height - targetH) > 1.0) {
            [self.window setContentSize:NSMakeSize(560, targetH)];
        }
    }

    if (!_voiceDownloadInProgress) {
        NSString *selectedLang = _voiceLanguagePopup.selectedItem.representedObject ?: HIMVoiceLanguageEnglish;
        NSString *statusText = [[self voiceModelManager] localStatusDescriptionForLanguage:selectedLang];
        _voiceModelStatusLabel.stringValue =
            [NSString stringWithFormat:@"%@: %@", [VoiceLanguageCatalog displayNameForLanguageCode:selectedLang], statusText];
    }
    [self updateVoiceDownloadButtons];
}

- (void)updateVoiceDownloadButtons {
    NSString *selectedLang = _voiceLanguagePopup.selectedItem.representedObject ?: HIMVoiceLanguageEnglish;
    BOOL ready = [[self voiceModelManager] hasModelsForLanguage:selectedLang];
    _voiceDownloadButton.enabled = !_voiceDownloadInProgress && !ready && !_services.voiceInputService.isActive;
    _voiceCancelDownloadButton.enabled = _voiceDownloadInProgress;
    _voiceDownloadProgress.hidden = !_voiceDownloadInProgress;
}

- (void)selectCode:(NSString *)code inPopup:(NSPopUpButton *)popup fallbackToFirst:(BOOL)fallback {
    for (NSMenuItem *item in popup.itemArray) {
        if ([item.representedObject isKindOfClass:[NSString class]] && [item.representedObject isEqual:code]) {
            [popup selectItem:item];
            return;
        }
    }
    if (fallback && popup.itemArray.count > 0) {
        [popup selectItem:popup.itemArray.firstObject];
    }
}

- (void)saveAutoCandidate1:(NSString *)c1 second:(NSString *)c2 {
    NSString *csv = c2.length ? [NSString stringWithFormat:@"%@,%@", c1, c2] : c1;
    [_services.preferences setObject:csv forKey:HIMPreferenceVoiceAutoCandidates];
    [self reloadVoiceControls];
}

- (void)chooseAutoCandidate1:(NSPopUpButton *)sender {
    NSString *c1 = sender.selectedItem.representedObject;
    if (![c1 isKindOfClass:[NSString class]] || !c1.length) {
        return;
    }
    NSArray<NSString *> *cur =
        [VoiceLanguageCatalog sanitizedAutoCandidateCodesFromCSV:[_services.preferences stringForKey:HIMPreferenceVoiceAutoCandidates]];
    NSString *c2 = cur.count > 1 ? cur[1] : nil;
    if (c2 && [c2 isEqualToString:c1]) {
        c2 = cur.firstObject;
    }
    [self saveAutoCandidate1:c1 second:c2];
}

- (void)chooseAutoCandidate2:(NSPopUpButton *)sender {
    NSString *raw = sender.selectedItem.representedObject;
    NSString *c2 = [raw isKindOfClass:[NSString class]] && ![raw isEqualToString:@"none"] ? raw : nil;
    NSArray<NSString *> *cur =
        [VoiceLanguageCatalog sanitizedAutoCandidateCodesFromCSV:[_services.preferences stringForKey:HIMPreferenceVoiceAutoCandidates]];
    NSString *c1 = cur.firstObject;
    if (c2 && [c2 isEqualToString:c1]) {
        c1 = cur.count > 1 ? cur[1] : ([c2 isEqualToString:@"en"] ? @"zh-Hans" : @"en");
    }
    [self saveAutoCandidate1:c1 second:c2];
}

- (void)toggleVoiceEnabledPref:(NSButton *)sender {
    BOOL enabled = sender.state == NSControlStateValueOn;
    [_services.preferences setBool:enabled forKey:HIMPreferenceEnableVoiceInput];
    if (!enabled) {
        if (_services.voiceInputService.isActive) {
            [_services.voiceInputService cancel];
        }
        [self cancelPendingAutoDownloadAndActiveDownload];
    } else {
        [self scheduleAutoDownloadForCurrentLanguage];
    }
    [self reloadVoiceControls];
}

- (void)chooseVoiceLanguage:(NSPopUpButton *)sender {
    NSString *code = sender.selectedItem.representedObject;
    if (code.length) {
        [_services.preferences setObject:HIMCanonicalVoiceLanguage(code) forKey:HIMPreferenceVoiceLanguage];
        // Switching to another language cancels any in-flight download so we never track stale progress.
        [self cancelPendingAutoDownloadAndActiveDownload];
        [self reloadVoiceControls];
        [self scheduleAutoDownloadForCurrentLanguage];
    }
}

- (void)chooseVoiceSource:(NSPopUpButton *)sender {
    NSString *code = sender.selectedItem.representedObject;
    if (code.length) {
        [_services.preferences setObject:code forKey:HIMPreferenceVoiceDownloadSource];
        if (_voiceDownloadInProgress) {
            NSString *lang = _voiceLanguagePopup.selectedItem.representedObject ?: HIMVoiceLanguageEnglish;
            [self startVoiceModelDownloadForLanguage:lang];
        }
    }
}

- (void)cancelPendingAutoDownloadAndActiveDownload {
    if (_voiceAutoDownloadDebounce) {
        dispatch_block_cancel(_voiceAutoDownloadDebounce);
        _voiceAutoDownloadDebounce = nil;
    }
    _voiceDownloadSeq++;
    if (_voiceDownloadInProgress) {
        _voiceDownloadInProgress = NO;
        [[self voiceModelManager] cancelDownload];
    }
}

- (void)scheduleAutoDownloadForCurrentLanguage {
    if (_voiceAutoDownloadDebounce) {
        dispatch_block_cancel(_voiceAutoDownloadDebounce);
        _voiceAutoDownloadDebounce = nil;
    }
    // Only auto-prefetch when voice input is enabled; never surprise-download models while merely browsing settings.
    if (![_services.preferences boolForKey:HIMPreferenceEnableVoiceInput]) {
        return;
    }
    NSString *lang = [_voiceLanguagePopup.selectedItem.representedObject isKindOfClass:[NSString class]]
                         ? _voiceLanguagePopup.selectedItem.representedObject
                         : HIMVoiceLanguageEnglish;
    if ([[self voiceModelManager] hasModelsForLanguage:lang]) {
        return;
    }
    __weak typeof(self) weakSelf = self;
    dispatch_block_t work = dispatch_block_create(DISPATCH_BLOCK_INHERIT_QOS_CLASS, ^{
        __strong typeof(weakSelf) self = weakSelf;
        if (!self) {
            return;
        }
        self->_voiceAutoDownloadDebounce = nil;
        if (![self->_services.preferences boolForKey:HIMPreferenceEnableVoiceInput]) {
            return;
        }
        NSString *nowLang = self->_voiceLanguagePopup.selectedItem.representedObject;
        if ([nowLang isEqualToString:lang] && ![[self voiceModelManager] hasModelsForLanguage:lang]) {
            [self startVoiceModelDownloadForLanguage:lang];
        }
    });
    _voiceAutoDownloadDebounce = work;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.8 * NSEC_PER_SEC)), dispatch_get_main_queue(), work);
}

- (void)downloadSelectedVoiceModel:(id)sender {
    (void)sender;
    NSString *lang = _voiceLanguagePopup.selectedItem.representedObject ?: HIMVoiceLanguageEnglish;
    [self startVoiceModelDownloadForLanguage:lang];
}

- (void)cancelVoiceModelDownload:(id)sender {
    (void)sender;
    [self cancelPendingAutoDownloadAndActiveDownload];
    [self reloadVoiceControls];
}

- (void)startVoiceModelDownloadForLanguage:(NSString *)language {
    if (!language.length) {
        return;
    }
    if (_voiceAutoDownloadDebounce) {
        dispatch_block_cancel(_voiceAutoDownloadDebounce);
        _voiceAutoDownloadDebounce = nil;
    }
    VoiceModelManager *mm = [self voiceModelManager];
    _voiceDownloadSeq++;
    NSUInteger seq = _voiceDownloadSeq;
    if (_voiceDownloadInProgress) {
        [mm cancelDownload];
    }
    _voiceDownloadInProgress = YES;
    _voiceDownloadProgress.doubleValue = 0;
    _voiceModelStatusLabel.stringValue = @"Starting download…";
    [self updateVoiceDownloadButtons];

    __weak typeof(self) weakSelf = self;
    [mm ensureModelsForLanguage:language
        sourcePreference:[_services.preferences stringForKey:HIMPreferenceVoiceDownloadSource]
        progress:^(double fraction, NSString *status) {
            __strong typeof(weakSelf) self = weakSelf;
            if (!self || seq != self->_voiceDownloadSeq || !self->_voiceDownloadInProgress) {
                return;
            }
            self->_voiceDownloadProgress.doubleValue = MAX(0.0, MIN(1.0, fraction));
            self->_voiceModelStatusLabel.stringValue = status;
        }
        completion:^(BOOL success, NSError *error) {
            __strong typeof(weakSelf) self = weakSelf;
            if (!self || seq != self->_voiceDownloadSeq) {
                return;
            }
            self->_voiceDownloadInProgress = NO;
            [self reloadVoiceControls];
            if (!success && (![error.domain isEqualToString:NSCocoaErrorDomain] || error.code != NSUserCancelledError)) {
                self->_voiceModelStatusLabel.stringValue =
                    [NSString stringWithFormat:@"Download failed (%@). Click Download Model to retry or switch source.",
                                               error.localizedDescription ?: @"network error"];
            }
        }];
}

- (void)toggleLeftShiftSwitch:(NSButton *)sender {
    [_services.preferences setBool:sender.state == NSControlStateValueOn forKey:HIMPreferenceEnableLeftShiftSwitch];
}

- (void)choosePinyinPosition:(NSPopUpButton *)sender {
    [_services.preferences setInteger:[PinyinCandidateRows clampedPosition:sender.selectedTag] forKey:HIMPreferencePinyinRawInputPosition];
}

- (void)addSubstitution:(id)sender {
    NSString *key = _shortcutField.stringValue;
    NSString *value = _expansionField.stringValue;
    if (key.length == 0 || value.length == 0) {
        return;
    }
    [_services.conversionEngine addSubstitution:key value:value];
    _shortcutField.stringValue = @"";
    _expansionField.stringValue = @"";
    [self reloadSubstitutions];
}

- (void)removeSubstitution:(id)sender {
    NSInteger row = _substitutionsTable.selectedRow;
    if (row < 0) {
        return;
    }
    [_services.conversionEngine removeSubstitution:_substitutionKeys[row]];
    [self reloadSubstitutions];
}

#pragma mark - Substitution table

- (void)reloadSubstitutions {
    _substitutions = [_services.conversionEngine allSubstitutions] ?: @{};
    _substitutionKeys = [_substitutions.allKeys sortedArrayUsingSelector:@selector(compare:)];
    [_substitutionsTable reloadData];
    _removeButton.enabled = NO;

    // Fit the scroll view to the rows, capped at kMaxTableHeight. A few spare
    // points keep the vertical scroller from appearing for rounding slop.
    CGFloat contentHeight = _substitutionKeys.count ? NSMaxY([_substitutionsTable rectOfRow:_substitutionKeys.count - 1]) : 0;
    CGFloat headerHeight = _substitutionsTable.headerView.frame.size.height;
    _tableHeightConstraint.constant = MIN(kMaxTableHeight, headerHeight + contentHeight + 2);
}

- (NSInteger)numberOfRowsInTableView:(NSTableView *)tableView {
    return _substitutionKeys.count;
}

- (id)tableView:(NSTableView *)tableView objectValueForTableColumn:(NSTableColumn *)tableColumn row:(NSInteger)row {
    NSString *key = _substitutionKeys[row];
    return [tableColumn.identifier isEqualToString:@"key"] ? key : _substitutions[key];
}

- (void)tableViewSelectionDidChange:(NSNotification *)notification {
    _removeButton.enabled = _substitutionsTable.selectedRow >= 0;
}

#pragma mark - Skin display

- (NSString *)displayNameForSkinID:(NSString *)skinID {
    NSDictionary<NSString *, NSString *> *names = @{
        @"matrix" : @"Matrix 矩阵",
        @"verdant" : @"Verdant 青葱",
        @"carbon" : @"Carbon 碳黑",
        @"graphite" : @"Graphite 石墨",
        @"tangerine" : @"Tangerine 橘色",
        @"classic" : @"Classic 暗色",
    };
    return names[skinID] ?: skinID;
}

// Skin name in the skin's own colors (active-word text on panel background),
// padded on all sides. Horizontal padding uses non-breaking spaces — plain
// trailing spaces get no background paint; vertical padding comes from the
// raised minimum line height.
- (NSAttributedString *)attributedSkinTitle:(NSString *)skinID {
    CandidateTheme *theme = [CandidateTheme themeForSkinID:skinID];
    NSMutableParagraphStyle *paragraph = [[NSMutableParagraphStyle alloc] init];
    paragraph.minimumLineHeight = 20;

    return [[NSAttributedString alloc]
        initWithString:[NSString stringWithFormat:@"\u00A0\u00A0%@\u00A0\u00A0", [self displayNameForSkinID:skinID]]
            attributes:@{
                NSForegroundColorAttributeName : [self colorFromHex:theme.wordActiveColor],
                NSBackgroundColorAttributeName : [self colorFromHex:theme.backgroundColor],
                NSParagraphStyleAttributeName : paragraph,
            }];
}

- (NSColor *)colorFromHex:(NSUInteger)hex {
    return [NSColor colorWithCalibratedRed:((hex >> 16) & 0xFF) / 255.0
                                     green:((hex >> 8) & 0xFF) / 255.0
                                      blue:(hex & 0xFF) / 255.0
                                     alpha:1];
}

- (void)dealloc {
    if (_voiceAutoDownloadDebounce) {
        dispatch_block_cancel(_voiceAutoDownloadDebounce);
    }
    _voiceDownloadSeq++;
}

@end
