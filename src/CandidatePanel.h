#import <AppKit/AppKit.h>
#import <InputMethodKit/InputMethodKit.h>

#import "CandidatePanelState.h"

@class CandidatePanel;

@protocol CandidatePanelDelegate <NSObject>
- (void)candidatePanel:(CandidatePanel *)panel clickedIndex:(NSInteger)index;
@end

FOUNDATION_EXPORT NSPoint CandidatePanelOriginForCursorRect(NSRect cursorRect, NSSize panelSize, NSRect visibleFrame);

@interface CandidatePanel : NSObject

@property(nonatomic, weak) id<CandidatePanelDelegate> delegate;
@property(nonatomic, readonly) BOOL isVisible;
@property(nonatomic, readonly) NSInteger selectedIndex;
@property(nonatomic, readonly) NSRect candidateFrame;

// Clamped to kCandidateGridMinColumns...kCandidateGridMaxColumns and applied immediately.
@property(nonatomic) NSInteger gridColumns;
@property(nonatomic, copy) NSString *skin;

// Single layout/position pass for new candidates and gloss. A nil annotation
// keeps the current gloss (pinyin mode passes nil and shows no gloss of its own).
- (void)updateCandidates:(NSArray<NSString *> *)candidates annotation:(NSString *)annotation atClient:(id<IMKTextInput>)client;
- (void)setAnnotation:(NSString *)annotation;
- (void)hide;

- (void)gridMoveDown;
- (void)gridMoveUp;
- (void)gridMoveRight;
- (void)gridMoveLeft;

// 1-based column in the active row -> absolute candidate index, or NSNotFound.
- (NSInteger)indexForDigit:(NSInteger)digit;

@end
