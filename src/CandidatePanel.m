#import "CandidatePanel.h"
#import "CandidateTheme.h"

static const CGFloat kRowHeight = 24;
static const CGFloat kPadding = 2;
static const CGFloat kCellPadding = 2;
static const CGFloat kSelectionGap = 2;
static const CGFloat kTextOpticalRise = 0.5;
static const CGFloat kMinPanelWidth = 44;
static const CGFloat kMinCellWidth = 44;
static const CGFloat kMaxCellWidth = 150;
static const CGFloat kNumberGapFontSize = 5;
static const CGFloat kFallbackLineHeight = 20;
static const CGFloat kFooterGap = 5;
static const CGFloat kMaxFooterWidth = 240;
static const CGFloat kCellInset = (kPadding + kCellPadding) * 2;

static NSColor *PanelColor(int r, int g, int b, CGFloat alpha) {
    return [NSColor colorWithCalibratedRed:r / 255.0 green:g / 255.0 blue:b / 255.0 alpha:alpha];
}

static NSColor *ThemeColor(NSUInteger hex) { return PanelColor((int)((hex >> 16) & 0xFF), (int)((hex >> 8) & 0xFF), (int)(hex & 0xFF), 1); }

NSPoint CandidatePanelOriginForCursorRect(NSRect cursorRect, NSSize panelSize, NSRect visibleFrame) {
    CGFloat maxX = visibleFrame.origin.x + MAX(0, visibleFrame.size.width - panelSize.width);
    CGFloat originX = MIN(MAX(cursorRect.origin.x, visibleFrame.origin.x), MAX(visibleFrame.origin.x, maxX));
    CGFloat originY = cursorRect.origin.y - panelSize.height - kSelectionGap;
    if (originY < visibleFrame.origin.y) {
        originY = cursorRect.origin.y + cursorRect.size.height + kSelectionGap;
    }
    return NSMakePoint(originX, originY);
}

static NSScreen *ScreenForCursorRect(NSRect cursorRect) {
    NSScreen *mainScreen = NSScreen.mainScreen;
    for (NSScreen *screen in NSScreen.screens) {
        if (NSPointInRect(cursorRect.origin, screen.frame)) {
            return screen;
        }
    }
    NSScreen *best = mainScreen;
    CGFloat bestArea = 0;
    for (NSScreen *screen in NSScreen.screens) {
        NSRect intersection = NSIntersectionRect(cursorRect, screen.frame);
        CGFloat area = intersection.size.width * intersection.size.height;
        if (area > bestArea) {
            bestArea = area;
            best = screen;
        }
    }
    return best ?: NSScreen.screens.firstObject;
}

@interface CandidatePanelContent : NSView

@property(nonatomic, strong) CandidatePanelState *state;
@property(nonatomic, copy) void (^clickHandler)(NSInteger index);
@property(nonatomic, copy) NSString *skin;
@property(nonatomic, copy) NSString *annotation;

@property(nonatomic) BOOL layoutCacheValid;
@property(nonatomic, strong) CandidateTheme *theme;
@property(nonatomic, strong) NSArray<NSNumber *> *cachedGridColumnWidths;
@property(nonatomic) CGFloat cachedFooterHeight;
@property(nonatomic) CGFloat cachedFooterHeightWidth;
@property(nonatomic) CGFloat cachedFooterTextWidth;
@property(nonatomic, copy) NSString *cachedAnnotationText;
@property(nonatomic) BOOL cachedAnnotationTextValid;
@property(nonatomic, strong) NSDictionary *wordAttrs;
@property(nonatomic, strong) NSDictionary *wordAttrsActive;
@property(nonatomic, strong) NSDictionary *numberAttrs;
@property(nonatomic, strong) NSDictionary *numberAttrsActive;
@property(nonatomic, strong) NSDictionary *gapAttrs;
@property(nonatomic, strong) NSDictionary *gapAttrsActive;
@property(nonatomic, strong) NSDictionary *detailAttrs;

- (NSInteger)indexAtPoint:(NSPoint)point;
- (NSArray<NSNumber *> *)gridColumnWidths;
- (CGFloat)footerHeightForWidth:(CGFloat)width;
- (NSArray<NSNumber *> *)measureGridColumnWidths;
- (CGFloat)measureFooterTextWidth;
- (NSAttributedString *)cellText:(NSString *)text number:(NSInteger)number active:(BOOL)active;
- (void)drawCellWithAttributedText:(NSAttributedString *)cellText active:(BOOL)active inRect:(NSRect)cellRect;
- (void)drawGridCellsForState:(CandidatePanelState *)state;
- (void)drawFooterInRect:(NSRect)footerRect;
- (NSRect)footerRect;
- (NSString *)annotationText;
- (void)ensureLayoutCache;
- (CGFloat)maxGridCellWidthForColumns:(NSInteger)columns;
- (void)invalidateLayoutCache;

@end

@implementation CandidatePanelContent

- (instancetype)initWithFrame:(NSRect)frameRect {
    self = [super initWithFrame:frameRect];
    if (self) {
        self.skin = [CandidateTheme defaultSkinID];
    }
    return self;
}

- (void)setSkin:(NSString *)skin {
    if (_skin == skin || [_skin isEqualToString:skin]) {
        return;
    }
    _skin = [skin copy];
    _theme = [CandidateTheme themeForSkinID:_skin];
    [self buildTextAttributes];
    [self invalidateLayoutCache];
    [self setNeedsDisplay:YES];
}

- (void)buildTextAttributes {
    CandidateTheme *theme = self.theme;
    _wordAttrs = @{
        NSFontAttributeName : [NSFont systemFontOfSize:14 weight:NSFontWeightMedium],
        NSForegroundColorAttributeName : ThemeColor(theme.wordColor),
    };
    _wordAttrsActive = @{
        NSFontAttributeName : [NSFont systemFontOfSize:14 weight:NSFontWeightMedium],
        NSForegroundColorAttributeName : ThemeColor(theme.wordActiveColor),
    };
    _numberAttrs = @{
        NSFontAttributeName : [NSFont monospacedSystemFontOfSize:11 weight:NSFontWeightMedium],
        NSForegroundColorAttributeName : ThemeColor(theme.numberColor),
    };
    _numberAttrsActive = @{
        NSFontAttributeName : [NSFont monospacedSystemFontOfSize:11 weight:NSFontWeightMedium],
        NSForegroundColorAttributeName : ThemeColor(theme.numberActiveColor),
    };
    _gapAttrs = @{
        NSFontAttributeName : [NSFont monospacedSystemFontOfSize:kNumberGapFontSize weight:NSFontWeightMedium],
        NSForegroundColorAttributeName : ThemeColor(theme.numberColor),
    };
    _gapAttrsActive = @{
        NSFontAttributeName : [NSFont monospacedSystemFontOfSize:kNumberGapFontSize weight:NSFontWeightMedium],
        NSForegroundColorAttributeName : ThemeColor(theme.numberActiveColor),
    };
    _detailAttrs = @{
        NSFontAttributeName : [NSFont systemFontOfSize:12 weight:NSFontWeightRegular],
        NSForegroundColorAttributeName : ThemeColor(theme.wordColor),
    };
}

- (void)invalidateLayoutCache {
    _layoutCacheValid = NO;
    _cachedGridColumnWidths = nil;
    _cachedFooterHeight = 0;
    _cachedFooterHeightWidth = 0;
    _cachedFooterTextWidth = 0;
}

- (void)setState:(CandidatePanelState *)state {
    _state = state;
    [self invalidateLayoutCache];
}

- (void)setAnnotation:(NSString *)annotation {
    if (_annotation == annotation || [_annotation isEqualToString:annotation]) {
        return;
    }
    _annotation = [annotation copy];
    _cachedAnnotationText = nil;
    _cachedAnnotationTextValid = NO;
    [self invalidateLayoutCache];
}

- (BOOL)isFlipped {
    return YES;
}

- (void)drawRect:(NSRect)dirtyRect {
    CandidatePanelState *state = self.state;
    if (state.candidates.count == 0) {
        return;
    }

    CandidateTheme *theme = self.theme;
    NSBezierPath *bg = [NSBezierPath bezierPathWithRoundedRect:self.bounds xRadius:theme.cornerRadius yRadius:theme.cornerRadius];
    [ThemeColor(theme.backgroundColor) setFill];
    [bg fill];
    [ThemeColor(theme.borderColor) setStroke];
    [bg stroke];

    [self drawGridCellsForState:state];
    [self drawFooterInRect:[self footerRect]];
}

- (void)drawGridCellsForState:(CandidatePanelState *)state {
    NSInteger rowCount = state.gridRenderedRowCount;
    NSInteger rowOffset = state.gridVisibleRowOffset;
    NSInteger columns = state.gridColumns;
    NSArray<NSNumber *> *columnWidths = [self gridColumnWidths];

    for (NSInteger row = 0; row < rowCount; row++) {
        CGFloat x = 0;
        for (NSInteger col = 0; col < columns; col++) {
            NSInteger index = (rowOffset + row) * columns + col;
            if (index >= (NSInteger)state.candidates.count) {
                break;
            }
            CGFloat width = columnWidths[col].doubleValue;
            NSRect cellRect = NSMakeRect(x, row * kRowHeight, width, kRowHeight);
            BOOL active = index == state.selectedIndex;
            // Digits select the column of the active row only.
            NSInteger number = ((rowOffset + row) == state.gridActiveRow) ? col + 1 : 0;
            [self drawCellWithAttributedText:[self cellText:state.candidates[index] number:number active:active]
                                      active:active
                                      inRect:cellRect];
            x += width;
        }
    }
}

- (void)ensureLayoutCache {
    if (self.layoutCacheValid) {
        return;
    }
    self.layoutCacheValid = YES;
    self.cachedGridColumnWidths = [self measureGridColumnWidths];
    self.cachedFooterTextWidth = [self measureFooterTextWidth];
}

- (NSString *)annotationText {
    if (self.annotation.length == 0) {
        return nil;
    }
    if (self.cachedAnnotationTextValid) {
        return self.cachedAnnotationText;
    }
    self.cachedAnnotationTextValid = YES;
    NSArray *lines = [self.annotation componentsSeparatedByString:@"\n"];
    NSMutableArray *trimmed = [NSMutableArray arrayWithCapacity:lines.count];
    for (NSString *line in lines) {
        NSString *t = [line stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
        if (t.length > 0) {
            [trimmed addObject:t];
        }
    }
    self.cachedAnnotationText = trimmed.count > 0 ? [trimmed componentsJoinedByString:@" · "] : nil;
    return self.cachedAnnotationText;
}

- (void)drawFooterInRect:(NSRect)footerRect {
    NSString *text = [self annotationText];
    if (text == nil || NSEqualRects(footerRect, NSZeroRect)) {
        return;
    }
    NSRect box = NSInsetRect(footerRect, kCellPadding, kSelectionGap);
    NSRect textRect = [text boundingRectWithSize:box.size
                                         options:NSStringDrawingUsesLineFragmentOrigin | NSStringDrawingUsesFontLeading
                                      attributes:self.detailAttrs
                                         context:nil];
    textRect.origin.x = box.origin.x;
    textRect.origin.y = box.origin.y + MAX(0, (box.size.height - textRect.size.height) / 2);
    [text drawWithRect:textRect
               options:NSStringDrawingUsesLineFragmentOrigin | NSStringDrawingUsesFontLeading
            attributes:self.detailAttrs
               context:nil];
}

- (NSRect)footerRect {
    if ([self annotationText] == nil) {
        return NSZeroRect;
    }
    NSRect bounds = self.bounds;
    CGFloat height = [self footerHeightForWidth:bounds.size.width];
    return NSMakeRect(kPadding, bounds.size.height - height - kPadding, bounds.size.width - kPadding * 2, height);
}

- (CGFloat)measureFooterTextWidth {
    NSString *text = [self annotationText];
    if (text == nil) {
        return 0;
    }
    return [text sizeWithAttributes:self.detailAttrs].width + kPadding * 2 + kCellPadding * 2;
}

- (CGFloat)footerHeightForWidth:(CGFloat)width {
    NSString *text = [self annotationText];
    if (text == nil) {
        return 0;
    }
    if (self.cachedFooterHeight > 0 && self.cachedFooterHeightWidth == width) {
        return self.cachedFooterHeight;
    }
    CGFloat wrapWidth = MAX(1, width - kPadding * 2 - kCellPadding * 2);
    NSRect textRect = [text boundingRectWithSize:NSMakeSize(wrapWidth, CGFLOAT_MAX)
                                         options:NSStringDrawingUsesLineFragmentOrigin | NSStringDrawingUsesFontLeading
                                      attributes:self.detailAttrs
                                         context:nil];
    self.cachedFooterHeight = ceil(textRect.size.height) + kFooterGap + kSelectionGap * 2;
    self.cachedFooterHeightWidth = width;
    return self.cachedFooterHeight;
}

- (CGFloat)maxGridCellWidthForColumns:(NSInteger)columns {
    CGFloat budget = kMaxCellWidth;
    NSScreen *screen = self.window.screen ?: NSScreen.mainScreen;
    if (screen != nil && columns > 0) {
        budget = MIN(budget, (screen.visibleFrame.size.width - kPadding * 2) / columns);
    }
    return MAX(kMinCellWidth, budget);
}

// Column widths fit only the rows currently on screen so off-screen words never
// widen the HUD.
- (NSArray<NSNumber *> *)gridColumnWidths {
    [self ensureLayoutCache];
    return self.cachedGridColumnWidths ?: @[];
}

- (NSArray<NSNumber *> *)measureGridColumnWidths {
    CandidatePanelState *state = self.state;
    NSInteger columns = state.gridColumns;
    CGFloat widths[kCandidateGridMaxColumns] = {0};
    CGFloat cellCap = [self maxGridCellWidthForColumns:columns];
    NSInteger count = (NSInteger)state.candidates.count;
    NSInteger first = state.gridVisibleRowOffset * columns;
    NSInteger last = MIN(count, first + state.gridRenderedRowCount * columns);
    for (NSInteger index = first; index < last; index++) {
        NSInteger col = index % columns;
        // Measure with the gutter on every cell so numbered/unnumbered rows align.
        NSAttributedString *cell = [self cellText:state.candidates[index] number:col + 1 active:NO];
        widths[col] = MAX(widths[col], cell.size.width + kCellInset);
    }
    NSMutableArray<NSNumber *> *result = [NSMutableArray arrayWithCapacity:columns];
    for (NSInteger col = 0; col < columns; col++) {
        [result addObject:@(MIN(widths[col], cellCap))];
    }
    return result;
}

- (NSAttributedString *)cellText:(NSString *)text number:(NSInteger)number active:(BOOL)active {
    NSDictionary *wordAttrs = active ? self.wordAttrsActive : self.wordAttrs;
    NSDictionary *numberAttrs = active ? self.numberAttrsActive : self.numberAttrs;
    NSDictionary *gapAttrs = active ? self.gapAttrsActive : self.gapAttrs;
    NSString *numberText =
        (number > 0 && number <= kCandidateGridMaxColumns) ? [NSString stringWithFormat:@"%ld", (long)number] : @"\u00A0";
    NSMutableAttributedString *cell = [[NSMutableAttributedString alloc] init];
    [cell appendAttributedString:[[NSAttributedString alloc] initWithString:numberText attributes:numberAttrs]];
    [cell appendAttributedString:[[NSAttributedString alloc] initWithString:@"\u00A0" attributes:gapAttrs]];
    [cell appendAttributedString:[[NSAttributedString alloc] initWithString:text attributes:wordAttrs]];
    return cell;
}

- (void)drawCellWithAttributedText:(NSAttributedString *)cellText active:(BOOL)active inRect:(NSRect)cellRect {
    NSSize textSize = [cellText size];
    CGFloat pillWidth = MIN(textSize.width + kCellPadding * 2, cellRect.size.width - kPadding * 2);
    NSRect pillRect =
        NSMakeRect(cellRect.origin.x + kPadding, cellRect.origin.y + kSelectionGap, pillWidth, cellRect.size.height - kSelectionGap * 2);
    if (active) {
        CGFloat pillRadius = MAX(0, self.theme.cornerRadius - 2);
        NSBezierPath *pill = [NSBezierPath bezierPathWithRoundedRect:pillRect xRadius:pillRadius yRadius:pillRadius];
        [ThemeColor(self.theme.pillColor) setFill];
        [pill fill];
    }

    CGFloat textY = pillRect.origin.y + MAX(0, (pillRect.size.height - textSize.height) / 2) - kTextOpticalRise;
    NSRect textRect = NSMakeRect(pillRect.origin.x + kCellPadding, textY,
                                 MAX(0, MIN(textSize.width, pillRect.size.width - kCellPadding * 2)), textSize.height);
    [cellText drawWithRect:textRect options:NSStringDrawingUsesLineFragmentOrigin | NSStringDrawingTruncatesLastVisibleLine context:nil];
}

- (NSInteger)indexAtPoint:(NSPoint)p {
    CandidatePanelState *state = self.state;
    NSInteger rowCount = state.gridRenderedRowCount;
    NSInteger columns = state.gridColumns;
    if (rowCount <= 0 || columns <= 0 || p.x < 0 || p.y < 0 || p.y >= rowCount * kRowHeight) {
        return NSNotFound;
    }

    NSArray<NSNumber *> *widths = [self gridColumnWidths];
    CGFloat totalWidth = 0;
    for (NSNumber *w in widths) {
        totalWidth += w.doubleValue;
    }
    if (p.x >= totalWidth) {
        return NSNotFound;
    }

    NSInteger row = (NSInteger)(p.y / kRowHeight);
    NSInteger col = 0;
    CGFloat x = 0;
    for (col = 0; col < columns; col++) {
        x += widths[col].doubleValue;
        if (p.x < x) {
            break;
        }
    }
    if (col >= columns) {
        return NSNotFound;
    }
    NSInteger index = (state.gridVisibleRowOffset + row) * columns + col;
    return (index >= 0 && index < (NSInteger)state.candidates.count) ? index : NSNotFound;
}

- (void)mouseDown:(NSEvent *)event {
    NSPoint p = [self convertPoint:event.locationInWindow fromView:nil];
    NSInteger index = [self indexAtPoint:p];
    if (index != NSNotFound && self.clickHandler) {
        self.clickHandler(index);
    }
}

@end

@interface CandidatePanel ()
@property(nonatomic, strong) NSPanel *panel;
@property(nonatomic, strong) CandidatePanelContent *content;
@property(nonatomic, strong) CandidatePanelState *state;
@property(nonatomic) NSRect lastCursorRect;
@end

@implementation CandidatePanel

- (instancetype)init {
    self = [super init];
    if (self) {
        _gridColumns = kCandidateGridDefaultColumns;
        _skin = [CandidateTheme defaultSkinID];
        _panel = [[NSPanel alloc] initWithContentRect:NSMakeRect(0, 0, 300, 30)
                                            styleMask:(NSWindowStyleMaskBorderless | NSWindowStyleMaskNonactivatingPanel)
                                              backing:NSBackingStoreBuffered
                                                defer:YES];
        _panel.level = NSPopUpMenuWindowLevel;
        _panel.hasShadow = NO;
        _panel.opaque = NO;
        _panel.backgroundColor = NSColor.clearColor;
        _panel.hidesOnDeactivate = NO;
        _panel.collectionBehavior = NSWindowCollectionBehaviorCanJoinAllSpaces | NSWindowCollectionBehaviorFullScreenAuxiliary;

        _content = [[CandidatePanelContent alloc] initWithFrame:_panel.contentView.bounds];
        _content.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
        [_panel.contentView addSubview:_content];
        __weak typeof(self) weakSelf = self;
        _content.clickHandler = ^(NSInteger index) {
            [weakSelf.delegate candidatePanel:weakSelf clickedIndex:index];
        };
    }
    return self;
}

- (void)setAnnotation:(NSString *)annotation {
    if ([self.content.annotation isEqual:annotation]) {
        return;
    }
    self.content.annotation = annotation;
    [self.content setNeedsDisplay:YES];
    [self resizeToFit];
    [self reposition];
}

- (void)setSkin:(NSString *)skin {
    if (_skin == skin || [_skin isEqualToString:skin]) {
        return;
    }
    _skin = [skin copy];
    self.content.skin = _skin;
}

- (BOOL)isVisible {
    return self.panel.isVisible;
}

- (NSRect)candidateFrame {
    return self.panel.frame;
}

- (NSInteger)selectedIndex {
    return self.state.selectedIndex;
}

- (void)updateCandidates:(NSArray<NSString *> *)candidates annotation:(NSString *)annotation atClient:(id<IMKTextInput>)client {
    self.state = [[CandidatePanelState alloc] initWithCandidates:candidates columns:self.gridColumns];
    self.content.state = self.state;
    if (annotation != nil) {
        self.content.annotation = annotation;
    }
    if (self.state.candidates.count == 0) {
        [self hide];
        return;
    }
    self.lastCursorRect = [self resolveCursorRectFromClient:client];
    [self.content setNeedsDisplay:YES];
    [self resizeToFit];
    [self reposition];
    [self.panel orderFront:nil];
}

- (void)setGridColumns:(NSInteger)columns {
    NSArray *candidates = self.state.candidates;
    self.state = [[CandidatePanelState alloc] initWithCandidates:candidates columns:columns];
    _gridColumns = self.state.gridColumns;
    self.content.state = self.state;
    [self.content setNeedsDisplay:YES];
    [self resizeToFit];
    [self reposition];
}

- (void)hide {
    [self.panel orderOut:nil];
}

- (void)gridMoveDown {
    [self.state gridMoveDown];
    [self contentDidChangeWithReframe:YES];
}

- (void)gridMoveUp {
    [self.state gridMoveUp];
    [self contentDidChangeWithReframe:YES];
}

- (void)gridMoveRight {
    [self.state gridMoveRight];
    [self contentDidChangeWithReframe:NO];
}

- (void)gridMoveLeft {
    [self.state gridMoveLeft];
    [self contentDidChangeWithReframe:NO];
}

- (NSInteger)indexForDigit:(NSInteger)digit {
    return [self.state indexForDigit:digit];
}

- (void)contentDidChangeWithReframe:(BOOL)reframe {
    if (reframe) {
        [self.content invalidateLayoutCache];
        [self resizeToFit];
        [self reposition];
    }
    [self.content setNeedsDisplay:YES];
}

- (NSRect)resolveCursorRectFromClient:(id<IMKTextInput>)client {
    NSRect rect = NSZeroRect;
    if (client != nil) {
        [client attributesForCharacterIndex:0 lineHeightRectangle:&rect];
        if (!NSEqualRects(rect, NSZeroRect)) {
            return rect;
        }
    }
    NSPoint mouse = NSEvent.mouseLocation;
    return NSMakeRect(mouse.x, mouse.y - kFallbackLineHeight, 0, kFallbackLineHeight);
}

- (NSSize)preferredSize {
    CandidatePanelState *state = self.state;
    if (state.candidates.count == 0) {
        return NSZeroSize;
    }
    NSArray<NSNumber *> *widths = [self.content gridColumnWidths];
    CGFloat panelWidth = 0;
    for (NSNumber *w in widths) {
        panelWidth += w.doubleValue;
    }
    CGFloat footerMinWidth = MIN(self.content.cachedFooterTextWidth, kMaxFooterWidth);
    CGFloat width = MAX(MAX(kMinPanelWidth, panelWidth), footerMinWidth);
    return NSMakeSize(width, state.gridRenderedRowCount * kRowHeight + [self.content footerHeightForWidth:width] + kPadding * 2);
}

- (void)resizeToFit {
    NSSize size = [self preferredSize];
    if (NSEqualSizes(size, NSZeroSize)) {
        return;
    }
    NSRect frame = self.panel.frame;
    if (!NSEqualSizes(frame.size, size)) {
        frame.size = size;
        [self.panel setFrame:frame display:YES];
    }
    [self.content setFrame:self.panel.contentView.bounds];
}

- (void)reposition {
    NSSize size = self.panel.frame.size;
    if (NSEqualSizes(size, NSZeroSize)) {
        return;
    }
    NSScreen *screen = ScreenForCursorRect(self.lastCursorRect) ?: NSScreen.mainScreen;
    NSPoint origin = screen ? CandidatePanelOriginForCursorRect(self.lastCursorRect, size, screen.visibleFrame)
                            : NSMakePoint(self.lastCursorRect.origin.x, self.lastCursorRect.origin.y - size.height);
    if (NSEqualPoints(self.panel.frame.origin, origin)) {
        return;
    }
    [self.panel setFrameOrigin:origin];
}

@end
