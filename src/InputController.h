#import <Cocoa/Cocoa.h>
#import <InputMethodKit/InputMethodKit.h>

@class CandidatePanel;
@class ConversionEngine;
@class InputServices;
@class MarkedTextState;
@class PinyinCandidateRows;
@class RimeEngine;

typedef NS_ENUM(NSInteger, InputMode) {
    InputModeHallelujahEnglish = 0,
    InputModePinyin = 1,
    InputModeRawEnglish = 2,
};

@interface InputController : IMKInputController {
    NSMutableString *_composedBuffer;
    NSMutableString *_originalBuffer;
    BOOL _capitalizeComposition;
    NSMutableArray<NSString *> *_candidates;
    InputMode _inputMode;
    NSUInteger _rimeSession;
    NSInteger _panelHighlight;
    PinyinCandidateRows *_pinyinRows;
    id _currentClient;
    NSUInteger _lastModifiers[2];
    NSEventType _lastEventTypes[2];
    MarkedTextState *_markedText;
}

@property(nonatomic, strong) NSUserDefaults *preferences;
@property(nonatomic, strong) ConversionEngine *conversionEngine;
@property(nonatomic, strong) RimeEngine *rimeEngine;
@property(nonatomic, strong) CandidatePanel *candidatePanel;

- (instancetype)initWithServices:(InputServices *)services;

- (void)showIMEPreferences:(id)sender;
- (void)clickAbout:(id)sender;
- (void)clickUpgrade:(id)sender;

@end
