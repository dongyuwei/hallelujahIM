#import "TinyAsrEngine.h"

#include "tinyasr.h"
#include "tinylid.h"
#include <stdatomic.h>
#include <sys/sysctl.h>
#include <time.h>

static const NSUInteger kMaxCachedASRModels = 2;

static double HIMTinyAsrClock(void) {
    struct timespec ts;
    clock_gettime(CLOCK_MONOTONIC, &ts);
    return (double)ts.tv_sec + (double)ts.tv_nsec / 1e9;
}

static uint32_t HIMPerfCores(void) {
    uint32_t perfCores = 0;
    size_t len = sizeof(perfCores);
    sysctlbyname("hw.perflevel0.physicalcpu", &perfCores, &len, NULL, 0);
    if (perfCores == 0) {
        perfCores = (uint32_t)MIN((NSUInteger)8, NSProcessInfo.processInfo.activeProcessorCount ?: 1);
    }
    return MAX(1u, MIN(perfCores, 16u));
}

static dispatch_queue_t gTinyAsrGCDQueue = nil;

static void HIMGCDParallelFor(void *user, size_t n, tinyasr_task task, void *ctx) {
    (void)user;
    if (n == 0) {
        return;
    }
    if (n == 1) {
        task(ctx, 0);
        return;
    }
    dispatch_apply_f(n, gTinyAsrGCDQueue, ctx, task);
}

static BOOL HIMSessionTokenMatches(NSUInteger sessionToken, NSUInteger activeToken) {
    return sessionToken == 0 || sessionToken == activeToken;
}

static NSArray<NSDictionary *> *HIMParsedEvents(const char *json) {
    if (!json || !json[0]) {
        return @[];
    }
    NSString *str = [[NSString alloc] initWithUTF8String:json];
    if (!str) {
        return @[];
    }
    id obj = [NSJSONSerialization JSONObjectWithData:[str dataUsingEncoding:NSUTF8StringEncoding] options:0 error:nil];
    return [obj isKindOfClass:[NSArray class]] ? (NSArray<NSDictionary *> *)obj : @[];
}

static NSError *HIMTinyAsrError(NSString *reason) {
    return [NSError errorWithDomain:@"com.hallelujah.tinyasr"
                               code:-1
                           userInfo:@{NSLocalizedDescriptionKey : reason.length ? reason : @"tinyasr error"}];
}

@implementation TinyAsrEngine {
    dispatch_queue_t _queue;
    NSMutableDictionary<NSString *, NSValue *> *_modelsByPath;
    NSMutableArray<NSString *> *_modelLRU;
    tinyasr_session *_session;
    NSString *_activeModelPath;
    NSUInteger _activeToken;
    NSUInteger _nextToken;
    atomic_uint_fast64_t _cancelGeneration;
    TinylidModel *_lidModel;
    NSString *_lidModelPath;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        dispatch_queue_attr_t attr = dispatch_queue_attr_make_with_qos_class(DISPATCH_QUEUE_SERIAL, QOS_CLASS_USER_INITIATED, 0);
        _queue = dispatch_queue_create("com.hallelujah.tinyasr.session", attr);
        _modelsByPath = [NSMutableDictionary dictionary];
        _modelLRU = [NSMutableArray array];
        _nextToken = 1;
        atomic_init(&_cancelGeneration, 0);
        if (!gTinyAsrGCDQueue) {
            gTinyAsrGCDQueue =
                dispatch_queue_create("com.hallelujah.tinyasr.parallel",
                                      dispatch_queue_attr_make_with_qos_class(DISPATCH_QUEUE_CONCURRENT, QOS_CLASS_USER_INITIATED, 0));
        }
    }
    return self;
}

// Must run on _queue.
- (tinyasr_models *)loadModelsAtASRPath:(NSString *)asrPath vadPath:(NSString *)vadPath error:(NSError **)error {
    NSValue *cached = _modelsByPath[asrPath];
    if (cached) {
        [_modelLRU removeObject:asrPath];
        [_modelLRU addObject:asrPath];
        return (tinyasr_models *)cached.pointerValue;
    }

    while (_modelLRU.count >= kMaxCachedASRModels) {
        NSString *victim = _modelLRU.firstObject;
        if ([victim isEqualToString:_activeModelPath]) {
            break;
        }
        [_modelLRU removeObjectAtIndex:0];
        NSValue *box = _modelsByPath[victim];
        [_modelsByPath removeObjectForKey:victim];
        if (box) {
            tinyasr_free((tinyasr_models *)box.pointerValue);
        }
    }

    char err[512] = {0};
    tinyasr_models *m = tinyasr_load_file(asrPath.UTF8String, vadPath.UTF8String, err, sizeof(err));
    if (!m) {
        if (error) {
            *error = HIMTinyAsrError([NSString stringWithUTF8String:err] ?: @"Failed to load tinyasr model");
        }
        return NULL;
    }
    tinyasr_set_parallel_for(m, HIMGCDParallelFor, NULL, HIMPerfCores());
    _modelsByPath[asrPath] = [NSValue valueWithPointer:m];
    [_modelLRU addObject:asrPath];
    return m;
}

- (void)startSessionWithLanguage:(NSString *)language
                         asrPath:(NSString *)asrPath
                         vadPath:(NSString *)vadPath
                      completion:(void (^)(BOOL success, NSError *_Nullable error, NSUInteger sessionToken))completion {
    atomic_fetch_add_explicit(&_cancelGeneration, 1, memory_order_relaxed);
    dispatch_async(_queue, ^{
        if (self->_session) {
            tinyasr_session_free(self->_session);
            self->_session = NULL;
        }
        self->_activeModelPath = nil;
        self->_activeToken = 0;

        NSError *loadError = nil;
        tinyasr_models *m = [self loadModelsAtASRPath:asrPath vadPath:vadPath error:&loadError];
        char err[512] = {0};
        NSUInteger token = self->_nextToken++;
        tinyasr_session *session = NULL;
        if (m) {
            session = tinyasr_session_new(m, language.UTF8String, HIMTinyAsrClock, 0, 0, err, sizeof(err));
        }
        if (session) {
            self->_session = session;
            self->_activeModelPath = [asrPath copy];
            self->_activeToken = token;
        }
        BOOL startedOK = (session != NULL);
        NSError *outError = startedOK ? nil : (loadError ?: HIMTinyAsrError([NSString stringWithUTF8String:err]));
        if (completion) {
            dispatch_async(dispatch_get_main_queue(), ^{
                completion(startedOK, outError, startedOK ? token : 0);
            });
        }
    });
}

- (void)pushSamples:(const float *)samples count:(NSUInteger)count sessionToken:(NSUInteger)sessionToken {
    if (!samples || count == 0 || sessionToken == 0) {
        return;
    }
    NSData *pcm = [NSData dataWithBytes:samples length:count * sizeof(float)];
    [self pushBufferedPCMData:pcm sessionToken:sessionToken];
}

- (void)pushBufferedPCMData:(NSData *)pcmData sessionToken:(NSUInteger)sessionToken {
    if (pcmData.length == 0 || sessionToken == 0) {
        return;
    }
    // Captured before enqueueing so a cancel racing with dispatch aborts the replay too.
    uint_fast64_t cancelGeneration = atomic_load_explicit(&_cancelGeneration, memory_order_relaxed);
    dispatch_async(_queue, ^{
        if (!self->_session || !HIMSessionTokenMatches(sessionToken, self->_activeToken)) {
            return;
        }
        const float *base = (const float *)pcmData.bytes;
        NSUInteger totalFloats = pcmData.length / sizeof(float);
        const NSUInteger chunkFloats = 32000; // 2 seconds per call
        for (NSUInteger offset = 0; offset < totalFloats && self->_session; offset += chunkFloats) {
            if (self->_activeToken != sessionToken ||
                atomic_load_explicit(&self->_cancelGeneration, memory_order_relaxed) != cancelGeneration) {
                break;
            }
            NSUInteger n = MIN(chunkFloats, totalFloats - offset);
            const char *json = tinyasr_session_push(self->_session, base + offset, n);
            NSArray<NSDictionary *> *events = HIMParsedEvents(json);
            if (events.count > 0 && self->_onEvents) {
                dispatch_async(dispatch_get_main_queue(), ^{
                    if (self->_onEvents) {
                        self->_onEvents(events, sessionToken);
                    }
                });
            }
        }
    });
}

- (void)finishSessionForToken:(NSUInteger)sessionToken completion:(void (^)(void))completion {
    dispatch_async(_queue, ^{
        NSArray<NSDictionary *> *events = @[];
        if (self->_session && HIMSessionTokenMatches(sessionToken, self->_activeToken)) {
            const char *json = tinyasr_session_finish(self->_session);
            events = HIMParsedEvents(json);
        }
        if (self->_session && (sessionToken == 0 || self->_activeToken == sessionToken)) {
            tinyasr_session_free(self->_session);
            self->_session = NULL;
            self->_activeModelPath = nil;
            self->_activeToken = 0;
        }
        void (^onEvents)(NSArray<NSDictionary *> *, NSUInteger) = self->_onEvents;
        if (completion || (events.count > 0 && onEvents)) {
            dispatch_async(dispatch_get_main_queue(), ^{
                if (events.count > 0 && onEvents) {
                    onEvents(events, sessionToken);
                }
                if (completion) {
                    completion();
                }
            });
        }
    });
}

- (void)cancelSession {
    atomic_fetch_add_explicit(&_cancelGeneration, 1, memory_order_relaxed);
    dispatch_async(_queue, ^{
        self->_activeToken = 0;
        if (self->_session) {
            tinyasr_session_free(self->_session);
            self->_session = NULL;
        }
        self->_activeModelPath = nil;
    });
}

- (void)detectLanguageWithSamples:(const float *)samples
                            count:(NSUInteger)count
                          lidPath:(NSString *)lidPath
                          vadPath:(NSString *)vadPath
                       candidates:(NSArray<NSString *> *)candidates
                       completion:(void (^)(NSString *language, float probability, int32_t status))completion {
    if (!samples || count == 0 || completion == nil) {
        if (completion) {
            completion(nil, 0, -1);
        }
        return;
    }
    NSData *pcm = [NSData dataWithBytes:samples length:count * sizeof(float)];
    NSString *csv = [candidates componentsJoinedByString:@","];

    dispatch_async(_queue, ^{
        if (!self->_lidModel || ![self->_lidModelPath isEqualToString:lidPath]) {
            if (self->_lidModel) {
                tinylid_free(self->_lidModel);
                self->_lidModel = NULL;
            }
            NSData *modelData = [NSData dataWithContentsOfFile:lidPath options:NSDataReadingMappedIfSafe error:nil];
            NSData *vadData = [NSData dataWithContentsOfFile:vadPath options:NSDataReadingMappedIfSafe error:nil];
            if (modelData.length > 0) {
                self->_lidModel = tinylid_load((const uint8_t *)modelData.bytes, modelData.length);
            }
            if (self->_lidModel) {
                if (vadData.length > 0) {
                    tinylid_set_vad(self->_lidModel, (const uint8_t *)vadData.bytes, vadData.length);
                }
                tinylid_set_parallel_for(self->_lidModel, (tinylid_parallel_for)HIMGCDParallelFor, NULL, HIMPerfCores());
                self->_lidModelPath = [lidPath copy];
            }
        }

        char langBuf[64] = {0};
        float prob = 0;
        int32_t status = -1;
        if (self->_lidModel) {
            status = tinylid_detect(self->_lidModel, (const float *)pcm.bytes, pcm.length / sizeof(float), csv.UTF8String, langBuf,
                                    sizeof(langBuf), &prob);
        }
        NSString *lang = (status == 1 && langBuf[0]) ? [NSString stringWithUTF8String:langBuf] : nil;
        dispatch_async(dispatch_get_main_queue(), ^{
            completion(lang, prob, status);
        });
    });
}

- (NSArray<NSDictionary *> *)pushSamplesSynchronouslyForTesting:(const float *)samples count:(NSUInteger)count {
    __block NSArray<NSDictionary *> *out = @[];
    dispatch_sync(_queue, ^{
        if (self->_session && samples && count > 0) {
            out = HIMParsedEvents(tinyasr_session_push(self->_session, samples, count));
        }
    });
    return out;
}

- (NSArray<NSDictionary *> *)finishSessionSynchronouslyForTesting {
    __block NSArray<NSDictionary *> *out = @[];
    dispatch_sync(_queue, ^{
        if (self->_session) {
            out = HIMParsedEvents(tinyasr_session_finish(self->_session));
            tinyasr_session_free(self->_session);
            self->_session = NULL;
            self->_activeModelPath = nil;
            self->_activeToken = 0;
        }
    });
    return out;
}

- (void)dealloc {
    if (_session) {
        tinyasr_session_free(_session);
        _session = NULL;
    }
    if (_lidModel) {
        tinylid_free(_lidModel);
        _lidModel = NULL;
    }
    for (NSValue *box in _modelsByPath.allValues) {
        tinyasr_free((tinyasr_models *)box.pointerValue);
    }
}

@end
