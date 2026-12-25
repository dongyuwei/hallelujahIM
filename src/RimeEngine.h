#import <Foundation/Foundation.h>
#import <rime_api.h>

@interface RimeCandidateItem : NSObject
@property(nonatomic, copy) NSString *text;
@end

// One get_context snapshot for a keystroke refresh, avoiding repeated context
// copies and RimeCandidateItem allocations on the hot path.
@interface RimeContextSnapshot : NSObject
@property(nonatomic, copy) NSString *preedit;
@property(nonatomic) NSInteger selStart;
@property(nonatomic) NSInteger selLength;
@property(nonatomic) NSInteger caretPos;
@property(nonatomic, copy) NSString *rawInput;
@property(nonatomic) NSInteger page;
@property(nonatomic, copy) NSArray<NSString *> *candidates;
@property(nonatomic) NSInteger highlightedIndex;
@end

// Thin Objective-C wrapper around librime's C API. librime is initialized once
// per process; the owner of this instance is responsible for starting it once.
@interface RimeEngine : NSObject

- (void)startWithSharedDataDir:(NSString *)sharedDataDir userDataDir:(NSString *)userDataDir;
- (void)shutdown;

// Keeps one session open for the process lifetime so schema dictionaries stay
// loaded and the first pinyin keystroke avoids schema loading (~30 ms).
- (void)warmUpSession;

- (RimeSessionId)createSession;
- (void)destroySession:(RimeSessionId)session;
- (BOOL)sessionAlive:(RimeSessionId)session;

- (BOOL)processKey:(RimeSessionId)session keycode:(int)keycode mask:(int)mask;
- (NSString *)commitText:(RimeSessionId)session;
- (NSString *)rawInput:(RimeSessionId)session;

// Single get_context snapshot; UTF-16 offsets are relative to preedit.
- (RimeContextSnapshot *)contextSnapshot:(RimeSessionId)session;

// Individual accessors below remain for focused callers and tests.
- (NSString *)preedit:(RimeSessionId)session selStart:(NSInteger *)selStart selLength:(NSInteger *)selLength caretPos:(NSInteger *)caretPos;
- (NSArray<RimeCandidateItem *> *)candidates:(RimeSessionId)session;
- (NSInteger)page:(RimeSessionId)session;
- (NSInteger)highlightedIndex:(RimeSessionId)session;
- (BOOL)selectCandidateOnCurrentPage:(RimeSessionId)session index:(NSInteger)index;
- (void)clearComposition:(RimeSessionId)session;

@end
