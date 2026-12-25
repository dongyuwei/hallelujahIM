#import "RimeEngine.h"

@implementation RimeCandidateItem
@end

@implementation RimeContextSnapshot
- (instancetype)init {
    self = [super init];
    if (self) {
        _preedit = @"";
        _rawInput = @"";
        _candidates = @[];
        _highlightedIndex = -1;
    }
    return self;
}
@end

@implementation RimeEngine {
    RimeApi *_api;
    BOOL _started;
    RimeSessionId _warmUpSession;
}

// Maps UTF-8 byte offsets from librime to UTF-16 offsets in one byte scan, with
// no intermediate NSString prefix allocations.
static void utf16Positions(const char *utf8, NSInteger selStartByte, NSInteger selEndByte, NSInteger cursorByte, NSInteger *selStart,
                           NSInteger *selLength, NSInteger *caretPos) {
    NSInteger targets[3] = {selStartByte, selEndByte, cursorByte};
    NSInteger found[3] = {-1, -1, -1};
    NSInteger byteLength = utf8 ? (NSInteger)strlen(utf8) : 0;
    for (int k = 0; k < 3; ++k) {
        targets[k] = MAX(0, MIN(byteLength, targets[k]));
    }

    NSInteger i = 0;
    NSInteger units = 0;
    while (YES) {
        for (int k = 0; k < 3; ++k) {
            if (found[k] < 0 && i == targets[k]) {
                found[k] = units;
            }
        }
        if (i >= byteLength) {
            break;
        }
        unsigned char lead = (unsigned char)utf8[i];
        NSInteger step = 1;
        NSInteger unitWidth = 1;
        if ((lead & 0x80) != 0) {
            if ((lead & 0xE0) == 0xC0) {
                step = 2;
            } else if ((lead & 0xF0) == 0xE0) {
                step = 3;
            } else if ((lead & 0xF8) == 0xF0) {
                step = 4;
                unitWidth = 2;
            }
        }
        i = MIN(byteLength, i + step);
        units += unitWidth;
    }

    if (selStart) {
        *selStart = found[0];
    }
    if (caretPos) {
        *caretPos = found[2];
    }
    if (selLength) {
        *selLength = MAX(0, found[1] - found[0]);
    }
}

- (void)startWithSharedDataDir:(NSString *)sharedDataDir userDataDir:(NSString *)userDataDir {
    if (_started) {
        return;
    }
    _api = rime_get_api();

    NSFileManager *fileManager = [NSFileManager defaultManager];
    if (![fileManager fileExistsAtPath:userDataDir]) {
        [fileManager createDirectoryAtPath:userDataDir withIntermediateDirectories:YES attributes:nil error:nil];
    }
    NSString *logDir = [NSTemporaryDirectory() stringByAppendingPathComponent:@"hallelujah.rime.log"];
    if (![fileManager fileExistsAtPath:logDir]) {
        [fileManager createDirectoryAtPath:logDir withIntermediateDirectories:YES attributes:nil error:nil];
    }

    RIME_STRUCT(RimeTraits, traits);
    traits.shared_data_dir = sharedDataDir.UTF8String;
    traits.user_data_dir = userDataDir.UTF8String;
    traits.log_dir = logDir.UTF8String;
    traits.app_name = "im.hallelujah.rime";
    traits.min_log_level = 2; // ERROR

    _api->setup(&traits);
    _api->initialize(&traits);
    // Deployment compiles schemas before the first session uses them; kept
    // synchronous for now (no background deployment change).
    if (_api->start_maintenance(False)) {
        _api->join_maintenance_thread();
    }
    _started = YES;
}

- (void)shutdown {
    if (!_started) {
        return;
    }
    if (_warmUpSession) {
        _api->destroy_session(_warmUpSession);
        _warmUpSession = 0;
    }
    _api->cleanup_all_sessions();
    _api->finalize();
    _started = NO;
}

- (void)warmUpSession {
    if (!_started || _warmUpSession) {
        return;
    }
    _warmUpSession = _api->create_session();
}

- (RimeSessionId)createSession {
    return _started ? _api->create_session() : 0;
}

- (void)destroySession:(RimeSessionId)session {
    if (_started && session) {
        _api->destroy_session(session);
    }
}

- (BOOL)sessionAlive:(RimeSessionId)session {
    return _started && session && _api->find_session(session);
}

- (BOOL)processKey:(RimeSessionId)session keycode:(int)keycode mask:(int)mask {
    return _started && session && _api->process_key(session, keycode, mask);
}

- (NSString *)commitText:(RimeSessionId)session {
    if (!_started || !session) {
        return @"";
    }
    RIME_STRUCT(RimeCommit, commit);
    if (!_api->get_commit(session, &commit)) {
        return @"";
    }
    NSString *text = commit.text ? [NSString stringWithUTF8String:commit.text] : @"";
    _api->free_commit(&commit);
    return text ?: @"";
}

- (NSString *)rawInput:(RimeSessionId)session {
    if (!_started || !session) {
        return @"";
    }
    const char *input = _api->get_input(session);
    return input ? [NSString stringWithUTF8String:input] : @"";
}

- (RimeContextSnapshot *)contextSnapshot:(RimeSessionId)session {
    RimeContextSnapshot *snapshot = [[RimeContextSnapshot alloc] init];
    snapshot.rawInput = [self rawInput:session];
    if (!_started || !session) {
        return snapshot;
    }

    RIME_STRUCT(RimeContext, context);
    if (!_api->get_context(session, &context)) {
        return snapshot;
    }

    if (context.composition.preedit) {
        snapshot.preedit = [NSString stringWithUTF8String:context.composition.preedit] ?: @"";
        NSInteger selStart = 0, selLength = 0, caretPos = 0;
        utf16Positions(context.composition.preedit, context.composition.sel_start, context.composition.sel_end,
                       context.composition.cursor_pos, &selStart, &selLength, &caretPos);
        snapshot.selStart = selStart;
        snapshot.selLength = selLength;
        snapshot.caretPos = caretPos;
    }

    NSMutableArray<NSString *> *texts = [NSMutableArray arrayWithCapacity:context.menu.num_candidates];
    for (int i = 0; i < context.menu.num_candidates; ++i) {
        const char *text = context.menu.candidates[i].text;
        [texts addObject:text ? ([NSString stringWithUTF8String:text] ?: @"") : @""];
    }
    snapshot.candidates = [texts copy];
    snapshot.page = context.menu.page_no;
    snapshot.highlightedIndex = context.menu.highlighted_candidate_index;

    _api->free_context(&context);
    return snapshot;
}

- (NSString *)preedit:(RimeSessionId)session
             selStart:(NSInteger *)selStart
            selLength:(NSInteger *)selLength
             caretPos:(NSInteger *)caretPos {
    RimeContextSnapshot *snapshot = [self contextSnapshot:session];
    if (selStart) {
        *selStart = snapshot.selStart;
    }
    if (selLength) {
        *selLength = snapshot.selLength;
    }
    if (caretPos) {
        *caretPos = snapshot.caretPos;
    }
    return snapshot.preedit;
}

- (NSArray<RimeCandidateItem *> *)candidates:(RimeSessionId)session {
    NSMutableArray<RimeCandidateItem *> *items = [NSMutableArray array];
    for (NSString *text in [self contextSnapshot:session].candidates) {
        RimeCandidateItem *item = [[RimeCandidateItem alloc] init];
        item.text = text;
        [items addObject:item];
    }
    return items;
}

- (NSInteger)page:(RimeSessionId)session {
    return [self contextSnapshot:session].page;
}

- (NSInteger)highlightedIndex:(RimeSessionId)session {
    return [self contextSnapshot:session].highlightedIndex;
}

- (BOOL)selectCandidateOnCurrentPage:(RimeSessionId)session index:(NSInteger)index {
    return _started && session && _api->select_candidate_on_current_page(session, index);
}

- (void)clearComposition:(RimeSessionId)session {
    if (_started && session) {
        _api->clear_composition(session);
    }
}

@end
