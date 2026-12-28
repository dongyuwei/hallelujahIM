#import "VoiceInputPanel.h"

#import "VoiceInputSupport.h"
#import <InputMethodKit/InputMethodKit.h>

static const CGFloat kPanelWidth = 460;
static const CGFloat kPadding = 14;
static const CGFloat kStatusRowHeight = 18;
static const CGFloat kTextGap = 8;
static const CGFloat kProgressHeight = 6;
static const CGFloat kHintHeight = 16;
static const CGFloat kBottomPad = 11;

@interface VoiceInputPanel ()
@property(nonatomic, strong) NSPanel *panel;
@property(nonatomic, strong) NSView *content;
@property(nonatomic, strong) NSView *dotView;
@property(nonatomic, strong) NSTextField *statusLabel;
@property(nonatomic, strong) NSProgressIndicator *levelBar;
@property(nonatomic, strong) NSTextField *textLabel;
@property(nonatomic, strong) NSProgressIndicator *progressBar;
@property(nonatomic, strong) NSTextField *hintLabel;
@property(nonatomic, assign) NSRect cursorRect;
@end

@implementation VoiceInputPanel

- (instancetype)init {
    self = [super init];
    if (self) {
        [self buildPanel];
    }
    return self;
}

- (void)buildPanel {
    NSRect frame = NSMakeRect(0, 0, kPanelWidth, 120);
    NSPanel *panel = [[NSPanel alloc] initWithContentRect:frame
                                                styleMask:(NSWindowStyleMaskBorderless | NSWindowStyleMaskNonactivatingPanel)
                                                  backing:NSBackingStoreBuffered
                                                    defer:NO];
    panel.level = NSPopUpMenuWindowLevel;
    panel.opaque = NO;
    panel.backgroundColor = NSColor.clearColor;
    panel.hasShadow = YES;
    panel.ignoresMouseEvents = YES;
    panel.collectionBehavior = NSWindowCollectionBehaviorCanJoinAllSpaces | NSWindowCollectionBehaviorFullScreenAuxiliary;
    panel.releasedWhenClosed = NO;

    NSVisualEffectView *bg = [[NSVisualEffectView alloc] initWithFrame:frame];
    bg.material = NSVisualEffectMaterialHUDWindow;
    bg.blendingMode = NSVisualEffectBlendingModeBehindWindow;
    bg.state = NSVisualEffectStateActive;
    bg.wantsLayer = YES;
    bg.layer.cornerRadius = 12;
    bg.layer.masksToBounds = YES;

    _dotView = [[NSView alloc] initWithFrame:NSMakeRect(kPadding, frame.size.height - kPadding - 12, 10, 10)];
    _dotView.wantsLayer = YES;
    _dotView.layer.cornerRadius = 5;
    _dotView.layer.backgroundColor = NSColor.systemBlueColor.CGColor;
    [bg addSubview:_dotView];

    _statusLabel = [NSTextField labelWithString:@""];
    _statusLabel.font = [NSFont systemFontOfSize:12 weight:NSFontWeightMedium];
    _statusLabel.textColor = NSColor.labelColor;
    _statusLabel.lineBreakMode = NSLineBreakByTruncatingTail;
    [bg addSubview:_statusLabel];

    _levelBar = [[NSProgressIndicator alloc] initWithFrame:NSZeroRect];
    _levelBar.style = NSProgressIndicatorStyleBar;
    _levelBar.minValue = 0;
    _levelBar.maxValue = 1;
    _levelBar.indeterminate = NO;
    _levelBar.displayedWhenStopped = NO;
    [bg addSubview:_levelBar];

    _textLabel = [NSTextField labelWithString:@""];
    _textLabel.font = [NSFont systemFontOfSize:14];
    _textLabel.lineBreakMode = NSLineBreakByWordWrapping;
    _textLabel.maximumNumberOfLines = 4;
    [bg addSubview:_textLabel];

    _progressBar = [[NSProgressIndicator alloc] initWithFrame:NSZeroRect];
    _progressBar.style = NSProgressIndicatorStyleBar;
    _progressBar.minValue = 0;
    _progressBar.maxValue = 1;
    _progressBar.indeterminate = NO;
    _progressBar.hidden = YES;
    [bg addSubview:_progressBar];

    _hintLabel = [NSTextField labelWithString:@"Tap Right Option to finish  ·  Esc to cancel"];
    _hintLabel.font = [NSFont systemFontOfSize:10.5];
    _hintLabel.textColor = NSColor.secondaryLabelColor;
    [bg addSubview:_hintLabel];

    panel.contentView = bg;
    _panel = panel;
    _content = bg;
    _cursorRect = NSZeroRect;
}

- (NSRect)resolveCursorRectFromClient:(id)client {
    NSRect rect = NSZeroRect;
    if (client && [client conformsToProtocol:@protocol(IMKTextInput)]) {
        @try {
            [(id<IMKTextInput>)client attributesForCharacterIndex:0 lineHeightRectangle:&rect];
        } @catch (__unused NSException *exception) {
        }
    }
    if (NSEqualRects(rect, NSZeroRect)) {
        NSPoint mouse = NSEvent.mouseLocation;
        return NSMakeRect(mouse.x, mouse.y - 20, 1, 20);
    }
    return rect;
}

- (NSScreen *)screenForRect:(NSRect)rect {
    for (NSScreen *screen in NSScreen.screens) {
        if (NSPointInRect(rect.origin, screen.frame) || NSIntersectsRect(rect, screen.frame)) {
            return screen;
        }
    }
    return NSScreen.mainScreen ?: NSScreen.screens.firstObject;
}

- (void)showNearClient:(id)client {
    _cursorRect = [self resolveCursorRectFromClient:client];
    [self relayoutWithTextHeight:44 showProgress:NO];
    [self positionPanel];
    [_panel orderFrontRegardless];
}

- (void)positionPanel {
    NSSize size = _panel.frame.size;
    NSScreen *screen = [self screenForRect:_cursorRect];
    NSRect visible = screen ? screen.visibleFrame : NSMakeRect(0, 0, 1440, 900);
    CGFloat x = MIN(MAX(_cursorRect.origin.x, visible.origin.x + 8), NSMaxX(visible) - size.width - 8);
    CGFloat y = _cursorRect.origin.y - size.height - 8;
    if (y < visible.origin.y + 8) {
        y = NSMaxY(_cursorRect) + 8;
    }
    y = MIN(MAX(y, visible.origin.y + 8), NSMaxY(visible) - size.height - 8);
    [_panel setFrameOrigin:NSMakePoint(x, y)];
}

- (void)relayoutWithTextHeight:(CGFloat)textHeight showProgress:(BOOL)showProgress {
    CGFloat h = kPadding + kStatusRowHeight + kTextGap + textHeight + kTextGap + kHintHeight + kBottomPad;
    if (showProgress) {
        h += 6 + kProgressHeight;
    }
    NSRect frame = _panel.frame;
    frame.size = NSMakeSize(kPanelWidth, h);
    [_panel setFrame:frame display:YES];

    CGFloat y = h - kPadding - kStatusRowHeight;
    _dotView.frame = NSMakeRect(kPadding, y + 4, 10, 10);
    _statusLabel.frame = NSMakeRect(kPadding + 16, y + 1, kPanelWidth - kPadding * 2 - 112, 16);
    _levelBar.frame = NSMakeRect(kPanelWidth - kPadding - 88, y + 7, 88, 4);

    y -= kTextGap + textHeight;
    _textLabel.frame = NSMakeRect(kPadding, y, kPanelWidth - kPadding * 2, textHeight);

    if (showProgress) {
        y -= 6 + kProgressHeight;
        _progressBar.hidden = NO;
        _progressBar.frame = NSMakeRect(kPadding, y + 2, kPanelWidth - kPadding * 2, kProgressHeight);
    } else {
        _progressBar.hidden = YES;
    }

    y -= kTextGap + kHintHeight;
    _hintLabel.frame = NSMakeRect(kPadding, y + 2, kPanelWidth - kPadding * 2, kHintHeight);
    _content.frame = NSMakeRect(0, 0, kPanelWidth, h);
}

- (void)updateWithStatus:(NSString *)status
        committedPreview:(NSString *)committedPreview
             partialText:(NSString *)partialText
                progress:(nullable NSNumber *)progressFraction
                   level:(float)level {
    _statusLabel.stringValue = status ?: @"";
    BOOL recording = [status hasPrefix:@"Listening"];
    _dotView.layer.backgroundColor = (recording ? NSColor.systemRedColor : NSColor.systemBlueColor).CGColor;
    _levelBar.hidden = (progressFraction != nil);
    _levelBar.doubleValue = MAX(0.0, MIN(1.0, level));
    if (progressFraction) {
        _progressBar.doubleValue = MAX(0.0, MIN(1.0, progressFraction.doubleValue));
    }

    NSDictionary *baseAttrs = @{NSForegroundColorAttributeName : NSColor.labelColor, NSFontAttributeName : [NSFont systemFontOfSize:14]};
    NSDictionary *dimAttrs =
        @{NSForegroundColorAttributeName : NSColor.secondaryLabelColor, NSFontAttributeName : [NSFont systemFontOfSize:14]};
    NSMutableAttributedString *attr = [[NSMutableAttributedString alloc] init];
    NSString *preview = committedPreview ?: @"";
    NSString *partial = partialText ?: @"";
    if (preview.length == 0 && partial.length == 0) {
        [attr appendAttributedString:[[NSAttributedString alloc] initWithString:@"Speak now…" attributes:dimAttrs]];
    } else {
        [attr appendAttributedString:[[NSAttributedString alloc] initWithString:preview attributes:baseAttrs]];
        if (partial.length) {
            NSString *bridge = HIMJoinVoiceTexts(preview, partial);
            NSString *partialRun = [bridge substringFromIndex:preview.length];
            [attr appendAttributedString:[[NSAttributedString alloc] initWithString:partialRun attributes:dimAttrs]];
        }
    }
    _textLabel.attributedStringValue = attr;

    NSRect fit = [attr.string boundingRectWithSize:NSMakeSize(kPanelWidth - kPadding * 2, CGFLOAT_MAX)
                                           options:NSStringDrawingUsesLineFragmentOrigin | NSStringDrawingUsesFontLeading
                                        attributes:@{NSFontAttributeName : [NSFont systemFontOfSize:14]}
                                           context:nil];
    CGFloat textH = MAX(20.0, MIN(100.0, ceil(fit.size.height) + 2));
    [self relayoutWithTextHeight:textH showProgress:(progressFraction != nil)];
    [self positionPanel];
}

- (void)hide {
    [_panel orderOut:nil];
    _levelBar.doubleValue = 0;
    _progressBar.doubleValue = 0;
}

@end
