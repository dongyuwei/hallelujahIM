#import "CandidatePanel.h"
#import <XCTest/XCTest.h>

@protocol CandidatePanelHitTesting <NSObject>
- (NSInteger)indexAtPoint:(NSPoint)point;
@end

@interface TestCandidatePanelLayout : XCTestCase
@property(nonatomic, strong) CandidatePanel *panel;
@end

@implementation TestCandidatePanelLayout

static const CGFloat kRowHeight = 24;
static const CGFloat kPadding = 2;
static NSString *const kAnnotation = @"[tɛst]\nn. 考验；试验；测试";

- (void)setUp {
    self.panel = [[CandidatePanel alloc] init];
}

- (void)tearDown {
    [self.panel hide];
    self.panel = nil;
}

static NSArray<NSString *> *Candidates(NSUInteger count) {
    NSMutableArray *words = [NSMutableArray arrayWithCapacity:count];
    for (NSUInteger i = 0; i < count; i++) {
        [words addObject:[NSString stringWithFormat:@"candidate%lu", (unsigned long)i]];
    }
    return words;
}

- (void)testGridCollapsedShowsOneRow {
    [self.panel updateCandidates:Candidates(20) annotation:nil atClient:nil];
    XCTAssertEqualWithAccuracy(self.panel.candidateFrame.size.height, kRowHeight + 2 * kPadding, 0.5);
}

- (void)testGridAnnotationAddsFooterRow {
    [self.panel updateCandidates:Candidates(20) annotation:nil atClient:nil];
    CGFloat withoutAnnotation = self.panel.candidateFrame.size.height;
    [self.panel setAnnotation:kAnnotation];
    XCTAssertGreaterThan(self.panel.candidateFrame.size.height, withoutAnnotation);
}

- (void)testGridAnnotationWidensNarrowPanelToFitFooter {
    [self.panel updateCandidates:@[ @"ab" ] annotation:nil atClient:nil];
    CGFloat narrow = self.panel.candidateFrame.size.width;
    [self.panel setAnnotation:kAnnotation];
    XCTAssertGreaterThan(self.panel.candidateFrame.size.width, narrow);
    XCTAssertGreaterThanOrEqual(self.panel.candidateFrame.size.width, 120);
}

- (void)testGridColumnsAreClampedToRange {
    [self.panel setGridColumns:20];
    XCTAssertEqual(self.panel.gridColumns, 9);
    [self.panel setGridColumns:1];
    XCTAssertEqual(self.panel.gridColumns, 5);
    [self.panel setGridColumns:7];
    XCTAssertEqual(self.panel.gridColumns, 7);
}

- (void)testRedundantUpdateKeepsFrameSizeStable {
    [self.panel updateCandidates:Candidates(50) annotation:kAnnotation atClient:nil];
    NSSize settled = self.panel.candidateFrame.size;
    [self.panel updateCandidates:Candidates(50) annotation:kAnnotation atClient:nil];
    XCTAssertTrue(NSEqualSizes(settled, self.panel.candidateFrame.size));
}

- (void)testNewContentAfterSettledFrameResizes {
    [self.panel updateCandidates:@[ @"ab" ] annotation:nil atClient:nil];
    CGFloat narrow = self.panel.candidateFrame.size.width;
    [self.panel updateCandidates:@[ @"internationalization" ] annotation:nil atClient:nil];
    XCTAssertGreaterThan(self.panel.candidateFrame.size.width, narrow);
}

- (void)testGridScrollRefitsColumnWidths {
    [self.panel setGridColumns:5];
    NSMutableArray *words = [NSMutableArray array];
    for (NSUInteger i = 0; i < 5; i++) {
        [words addObject:@"ab"];
    }
    for (NSUInteger i = 0; i < 15; i++) {
        [words addObject:@"internationalization"];
    }
    [self.panel updateCandidates:words annotation:nil atClient:nil];
    CGFloat collapsed = self.panel.candidateFrame.size.width;
    for (NSUInteger i = 0; i < 3; i++) {
        [self.panel gridMoveDown];
    }
    XCTAssertGreaterThanOrEqual(self.panel.candidateFrame.size.width, collapsed);
}

- (void)testHorizontalMoveKeepsFrameSizeStable {
    [self.panel updateCandidates:Candidates(30) annotation:kAnnotation atClient:nil];
    NSSize size = self.panel.candidateFrame.size;
    [self.panel gridMoveDown];
    size = self.panel.candidateFrame.size;
    NSInteger initial = self.panel.selectedIndex;
    [self.panel gridMoveRight];
    XCTAssertNotEqual(self.panel.selectedIndex, initial);
    XCTAssertTrue(NSEqualSizes(size, self.panel.candidateFrame.size));
    [self.panel gridMoveLeft];
    XCTAssertEqual(self.panel.selectedIndex, initial);
}

- (void)testEmptyCandidatesHidePanel {
    [self.panel updateCandidates:@[] annotation:kAnnotation atClient:nil];
    XCTAssertFalse(self.panel.isVisible);
}

- (void)testBatchedUpdateMatchesSequentialAnnotationUpdate {
    CandidatePanel *sequential = [[CandidatePanel alloc] init];
    [sequential updateCandidates:Candidates(50) annotation:nil atClient:nil];
    [sequential setAnnotation:kAnnotation];

    CandidatePanel *batched = [[CandidatePanel alloc] init];
    [batched updateCandidates:Candidates(50) annotation:kAnnotation atClient:nil];
    XCTAssertTrue(NSEqualSizes(sequential.candidateFrame.size, batched.candidateFrame.size));
}

- (void)testBatchedUpdateKeepsAnnotationWhenNil {
    [self.panel updateCandidates:Candidates(9) annotation:kAnnotation atClient:nil];
    CGFloat withAnnotation = self.panel.candidateFrame.size.width;
    [self.panel updateCandidates:Candidates(9) annotation:nil atClient:nil];
    XCTAssertEqualWithAccuracy(self.panel.candidateFrame.size.width, withAnnotation, 0.5);
}

- (void)testBatchedUpdateHidesOnEmptyCandidates {
    [self.panel updateCandidates:Candidates(9) annotation:kAnnotation atClient:nil];
    XCTAssertTrue(self.panel.isVisible);
    [self.panel updateCandidates:@[] annotation:kAnnotation atClient:nil];
    XCTAssertFalse(self.panel.isVisible);
}

- (void)testFooterAndOutsideClicksDoNotSelectCandidates {
    [self.panel setGridColumns:5];
    [self.panel updateCandidates:Candidates(20) annotation:kAnnotation atClient:nil];
    id<CandidatePanelHitTesting> content = [self.panel valueForKey:@"content"];
    XCTAssertEqual([content indexAtPoint:NSMakePoint(5, 5)], 0);
    // Grid is one 24pt row; y = 30 sits in the footer area below it.
    XCTAssertEqual([content indexAtPoint:NSMakePoint(5, 30)], NSNotFound);
    XCTAssertEqual([content indexAtPoint:NSMakePoint(10000, 5)], NSNotFound);
    XCTAssertEqual([content indexAtPoint:NSMakePoint(-1, 5)], NSNotFound);
}

- (void)testHitTestTracksScrolledWindowAndRow {
    [self.panel setGridColumns:5];
    [self.panel updateCandidates:Candidates(30) annotation:nil atClient:nil];
    [self.panel gridMoveDown];
    id<CandidatePanelHitTesting> content = [self.panel valueForKey:@"content"];
    XCTAssertEqual([content indexAtPoint:NSMakePoint(5, kRowHeight + 1)], 5);
    [self.panel gridMoveRight];
    XCTAssertEqual([content indexAtPoint:NSMakePoint(5, kRowHeight + 1)], 5);
}

- (void)testPanelOriginClampsToVisibleFrameAndFlipsAboveCaretNearBottom {
    NSRect visible = NSMakeRect(2000, 100, 1440, 900); // secondary screen
    NSSize panelSize = NSMakeSize(300, 120);

    NSPoint below = CandidatePanelOriginForCursorRect(NSMakeRect(2500, 500, 0, 20), panelSize, visible);
    XCTAssertEqual(below.x, 2500);
    XCTAssertLessThan(below.y, 500);

    NSPoint nearBottom = CandidatePanelOriginForCursorRect(NSMakeRect(2500, 130, 0, 20), panelSize, visible);
    XCTAssertGreaterThanOrEqual(nearBottom.y, 150);
    XCTAssertGreaterThanOrEqual(nearBottom.y, visible.origin.y);

    NSPoint offRight = CandidatePanelOriginForCursorRect(NSMakeRect(3430, 500, 0, 20), panelSize, visible);
    XCTAssertLessThanOrEqual(offRight.x + panelSize.width, NSMaxX(visible));

    NSPoint offLeft = CandidatePanelOriginForCursorRect(NSMakeRect(2010, 500, 0, 20), panelSize, visible);
    XCTAssertGreaterThanOrEqual(offLeft.x, visible.origin.x);
}

@end
