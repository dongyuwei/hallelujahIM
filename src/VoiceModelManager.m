#import "VoiceModelManager.h"
#include <time.h>

#import "ConversionEngine.h"
#import "VoiceInputSupport.h"
#import "VoiceLanguageCatalog.h"
#include <CommonCrypto/CommonDigest.h>
#include <stdatomic.h>
#include <zlib.h>

NSString *const HIMVoiceVADModelFileName = @"silero_vad.onnx";
NSString *const HIMVoiceDownloadSourceAuto = @"auto";
NSString *const HIMVoiceDownloadSourceMirror = @"mirror";
NSString *const HIMVoiceDownloadSourceGitHub = @"github";

static NSString *const kHFRevision = @"7a22af6ecb5b28aab96afb92be6b528b079a4d7d";
static NSString *const kGitHubCommit = @"39021c5372df3d311c9968583c60331e03ab097b";
static NSString *const kErrorDomain = @"com.hallelujah.voice.model";

#pragma mark - Probe race

static CFTimeInterval HIMVoiceMonotonicNow(void) {
    struct timespec ts;
    clock_gettime(CLOCK_MONOTONIC, &ts);
    return (CFTimeInterval)ts.tv_sec + (CFTimeInterval)ts.tv_nsec / 1e9;
}

@class HIMVoiceProbeDelegate;

@interface HIMProbeRaceState : NSObject
@property(nonatomic, strong) NSMutableArray<NSURLSession *> *sessions;
@property(nonatomic, strong) NSMutableArray<HIMVoiceProbeDelegate *> *delegates;
@end

@implementation HIMProbeRaceState

- (instancetype)init {
    self = [super init];
    if (self) {
        _sessions = [NSMutableArray array];
        _delegates = [NSMutableArray array];
    }
    return self;
}

@end

@interface HIMVoiceProbeDelegate : NSObject <NSURLSessionDataDelegate>
@property(nonatomic, copy) NSString *source;
@end

@implementation HIMVoiceProbeDelegate {
    NSUInteger _bytes;
    NSLock *_byteLock;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _byteLock = [[NSLock alloc] init];
    }
    return self;
}

- (NSUInteger)byteCount {
    [_byteLock lock];
    NSUInteger b = _bytes;
    [_byteLock unlock];
    return b;
}

- (void)URLSession:(NSURLSession *)session dataTask:(NSURLSessionDataTask *)dataTask didReceiveData:(NSData *)data {
    [_byteLock lock];
    _bytes += data.length;
    [_byteLock unlock];
}

- (void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task didCompleteWithError:(NSError *)error {
}

@end

#pragma mark - Full streaming download

@interface HIMVoiceStreamDelegate : NSObject <NSURLSessionDataDelegate>
@property(nonatomic, strong) NSLock *lock;
@property(nonatomic, strong) NSFileHandle *fileHandle;
@property(nonatomic) unsigned long long startOffset;
@property(nonatomic) unsigned long long receivedBytes;
@property(nonatomic) unsigned long long totalBytes;
@property(nonatomic) CFTimeInterval lastDataTime;
@property(nonatomic) CFTimeInterval firstDataTime;
@property(nonatomic) BOOL finishedOK;
@property(nonatomic) BOOL aborted;
@property(nonatomic, strong) NSError *failureError;
@property(nonatomic, strong) dispatch_semaphore_t doneSemaphore;
@end

@implementation HIMVoiceStreamDelegate

- (instancetype)init {
    self = [super init];
    if (self) {
        _lock = [[NSLock alloc] init];
        _lastDataTime = HIMVoiceMonotonicNow();
        _doneSemaphore = dispatch_semaphore_create(0);
    }
    return self;
}

- (NSURLSessionResponseDisposition)validateResponse:(NSURLResponse *)response {
    NSHTTPURLResponse *http = (NSHTTPURLResponse *)response;
    NSInteger status = [http isKindOfClass:[NSHTTPURLResponse class]] ? http.statusCode : 200;
    NSDictionary *headers = http.allHeaderFields;
    unsigned long long contentRangeTotal = 0;
    if (status == 206) {
        NSString *range = nil;
        for (NSString *key in headers) {
            if ([key caseInsensitiveCompare:@"Content-Range"] == NSOrderedSame) {
                range = [headers[key] isKindOfClass:[NSString class]] ? headers[key] : nil;
                break;
            }
        }
        NSRange slashRange = [range rangeOfString:@"/"];
        if (slashRange.location != NSNotFound) {
            contentRangeTotal = strtoull([[range substringFromIndex:slashRange.location + 1] UTF8String], NULL, 10);
        }
    }

    [self.lock lock];
    NSURLSessionResponseDisposition disposition = NSURLSessionResponseAllow;
    if (self.aborted) {
        disposition = NSURLSessionResponseCancel;
    } else if (status != 200 && status != 206) {
        self.failureError = [NSError errorWithDomain:kErrorDomain
                                                code:status
                                            userInfo:@{NSLocalizedDescriptionKey : [NSString stringWithFormat:@"HTTP %ld", (long)status]}];
        disposition = NSURLSessionResponseCancel;
        dispatch_semaphore_signal(self.doneSemaphore);
    } else {
        if (status == 200 && self.startOffset > 0) {
            [self.fileHandle truncateFileAtOffset:0];
            [self.fileHandle seekToFileOffset:0];
            self.startOffset = 0;
        }
        self.receivedBytes = self.startOffset;
        unsigned long long fromLength = response.expectedContentLength > 0
                                            ? (unsigned long long)response.expectedContentLength + (status == 206 ? self.startOffset : 0)
                                            : 0;
        self.totalBytes = contentRangeTotal ?: fromLength;
        self.lastDataTime = HIMVoiceMonotonicNow();
    }
    [self.lock unlock];
    return disposition;
}

- (void)URLSession:(NSURLSession *)session
              dataTask:(NSURLSessionDataTask *)dataTask
    didReceiveResponse:(NSURLResponse *)response
     completionHandler:(void (^)(NSURLSessionResponseDisposition disposition))completionHandler {
    completionHandler([self validateResponse:response]);
}

- (void)URLSession:(NSURLSession *)session dataTask:(NSURLSessionDataTask *)dataTask didReceiveData:(NSData *)data {
    [self.lock lock];
    if (!self.aborted && !self.failureError && !self.finishedOK) {
        [self.fileHandle writeData:data];
        self.receivedBytes += data.length;
        self.lastDataTime = HIMVoiceMonotonicNow();
        if (self.firstDataTime == 0) {
            self.firstDataTime = self.lastDataTime;
        }
    }
    [self.lock unlock];
}

- (void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task didCompleteWithError:(NSError *)error {
    [self.lock lock];
    if (!self.aborted) {
        if (error) {
            self.failureError = error;
        } else if (!self.failureError) {
            self.finishedOK = YES;
        }
    }
    [self.lock unlock];
    dispatch_semaphore_signal(self.doneSemaphore);
}

@end

#pragma mark - Helpers

static BOOL HIMInflateGz(NSString *srcPath, NSString *dstPath, unsigned long long *rawSize, NSString **sha256Out) {
    FILE *fin = fopen(srcPath.fileSystemRepresentation, "rb");
    if (!fin) {
        return NO;
    }
    FILE *fout = fopen(dstPath.fileSystemRepresentation, "wb");
    if (!fout) {
        fclose(fin);
        return NO;
    }

    z_stream strm;
    memset(&strm, 0, sizeof(strm));
    if (inflateInit2(&strm, 15 + 32) != Z_OK) {
        fclose(fin);
        fclose(fout);
        return NO;
    }

    CC_SHA256_CTX sha;
    CC_SHA256_Init(&sha);
    uint8_t inBuf[65536];
    uint8_t outBuf[65536];
    unsigned long long total = 0;
    BOOL ok = YES;
    BOOL ended = NO;

    while (!ended && ok) {
        size_t nread = fread(inBuf, 1, sizeof(inBuf), fin);
        if (nread == 0) {
            ok = NO;
            break;
        }
        strm.next_in = inBuf;
        strm.avail_in = (uInt)nread;

        while (ok && !ended) {
            strm.next_out = outBuf;
            strm.avail_out = (uInt)sizeof(outBuf);
            int ret = inflate(&strm, Z_NO_FLUSH);
            if (ret != Z_OK && ret != Z_STREAM_END) {
                ok = NO;
                break;
            }
            size_t produced = sizeof(outBuf) - strm.avail_out;
            if (produced > 0) {
                CC_SHA256_Update(&sha, outBuf, (CC_LONG)produced);
                if (fwrite(outBuf, 1, produced, fout) != produced) {
                    ok = NO;
                    break;
                }
                total += produced;
            }
            if (ret == Z_STREAM_END) {
                if (strm.avail_in > 0) {
                    inflateReset(&strm);
                    continue;
                }
                ended = YES;
            }
            if (strm.avail_out > 0) {
                break;
            }
        }
    }

    inflateEnd(&strm);
    fclose(fin);
    if (fclose(fout) != 0) {
        ok = NO;
    }

    if (ok) {
        unsigned char digest[CC_SHA256_DIGEST_LENGTH];
        CC_SHA256_Final(digest, &sha);
        NSMutableString *hex = [NSMutableString stringWithCapacity:CC_SHA256_DIGEST_LENGTH * 2];
        for (int i = 0; i < CC_SHA256_DIGEST_LENGTH; i++) {
            [hex appendFormat:@"%02x", digest[i]];
        }
        *sha256Out = hex;
        *rawSize = total;
    }
    return ok;
}

static NSError *HIMVoiceModelError(NSInteger code, NSString *message) {
    return [NSError errorWithDomain:kErrorDomain code:code userInfo:@{NSLocalizedDescriptionKey : message ?: @"Voice model error"}];
}

static NSError *HIMVoiceCancelledError(void) { return [NSError errorWithDomain:NSCocoaErrorDomain code:NSUserCancelledError userInfo:nil]; }

@interface VoiceModelManager ()
@property(nonatomic, copy) NSString *userModelDirectory;
@property(nonatomic, strong) NSBundle *bundle;
@end

@implementation VoiceModelManager {
    dispatch_queue_t _workQueue;
    atomic_uint_fast64_t _activeRequestID;
    atomic_uint_fast64_t _nextRequestID;
    uint_fast64_t _workRequestID; // accessed on _workQueue only
}

- (instancetype)init {
    NSString *dir = [HIMSupportDirectory() stringByAppendingPathComponent:@"asr"];
    return [self initWithUserModelDirectory:dir bundle:[NSBundle mainBundle]];
}

- (instancetype)initWithUserModelDirectory:(NSString *)userModelDirectory bundle:(NSBundle *)bundle {
    self = [super init];
    if (self) {
        _userModelDirectory = [userModelDirectory copy];
        _bundle = bundle ?: [NSBundle mainBundle];
        _workQueue = dispatch_queue_create("com.hallelujah.asr.models", DISPATCH_QUEUE_SERIAL);
        atomic_init(&_activeRequestID, 0);
        atomic_init(&_nextRequestID, 0);
        _workRequestID = 0;
    }
    return self;
}

- (void)cancelDownload {
    atomic_store_explicit(&_activeRequestID, 0, memory_order_relaxed);
}

- (BOOL)isCancelledForWorkRequest {
    uint_fast64_t workID = _workRequestID;
    return workID == 0 || atomic_load_explicit(&_activeRequestID, memory_order_relaxed) != workID;
}

+ (NSArray<NSString *> *)sourceOrderForPreference:(NSString *)sourcePreference {
    if ([sourcePreference isEqualToString:HIMVoiceDownloadSourceGitHub]) {
        return @[ HIMVoiceDownloadSourceGitHub, HIMVoiceDownloadSourceMirror ];
    }
    return @[ HIMVoiceDownloadSourceMirror, HIMVoiceDownloadSourceGitHub ];
}

+ (NSURL *)downloadURLForGzFileName:(NSString *)gzFileName source:(NSString *)source {
    if ([source isEqualToString:HIMVoiceDownloadSourceGitHub]) {
        return [NSURL URLWithString:[NSString stringWithFormat:@"https://raw.githubusercontent.com/dkaraush/tinyasr/%@/models/%@",
                                                               kGitHubCommit, gzFileName]];
    }
    return [NSURL URLWithString:[NSString stringWithFormat:@"https://hf-mirror.com/TelegramMessenger/TinyASR/resolve/%@/models/%@",
                                                           kHFRevision, gzFileName]];
}

+ (NSUInteger)expectedRawSizeForModelFile:(NSString *)fileName {
    return [VoiceLanguageCatalog expectedRawSizeForModelFile:fileName];
}

+ (NSString *)expectedSHA256ForModelFile:(NSString *)fileName {
    return [VoiceLanguageCatalog expectedSHA256ForModelFile:fileName];
}

- (nullable NSString *)verifiedFileAtDirectory:(NSString *)dir fileName:(NSString *)fileName {
    if (!dir.length) {
        return nil;
    }
    NSString *path = [dir stringByAppendingPathComponent:fileName];
    NSDictionary *attrs = [[NSFileManager defaultManager] attributesOfItemAtPath:path error:nil];
    NSUInteger expectedSize = [VoiceModelManager expectedRawSizeForModelFile:fileName];
    if (attrs && expectedSize > 0 && attrs.fileSize == expectedSize) {
        return path;
    }
    return nil;
}

- (nullable NSString *)installedPathForModelFile:(NSString *)fileName {
    NSString *bundledDir = [_bundle.resourcePath stringByAppendingPathComponent:@"asr"];
    NSString *bundled = [self verifiedFileAtDirectory:bundledDir fileName:fileName];
    if (bundled) {
        return bundled;
    }
    return [self verifiedFileAtDirectory:_userModelDirectory fileName:fileName];
}

- (BOOL)hasModelsForLanguage:(NSString *)language {
    if ([HIMCanonicalVoiceLanguage(language) isEqualToString:HIMVoiceAutoLanguage]) {
        return [self installedPathForModelFile:HIMVoiceVADModelFileName].length > 0 &&
               [self installedPathForModelFile:HIMVoiceLIDModelFileName].length > 0;
    }
    NSString *modelFile = HIMVoiceModelFileNameForLanguage(language);
    return [self installedPathForModelFile:HIMVoiceVADModelFileName].length > 0 && [self installedPathForModelFile:modelFile].length > 0;
}

- (NSString *)localStatusDescriptionForLanguage:(NSString *)language {
    if ([HIMCanonicalVoiceLanguage(language) isEqualToString:HIMVoiceAutoLanguage]) {
        BOOL ready = [self hasModelsForLanguage:HIMVoiceAutoLanguage];
        return ready ? @"Detector ready (target language model downloads after detection)"
                     : @"Language detector not downloaded (~5.5 MB, downloads on switch or voice use)";
    }
    NSString *modelFile = HIMVoiceModelFileNameForLanguage(language);
    BOOL hasModel = [self installedPathForModelFile:modelFile].length > 0;
    BOOL hasVAD = [self installedPathForModelFile:HIMVoiceVADModelFileName].length > 0;
    if (hasModel && hasVAD) {
        return @"Model ready locally";
    }
    if (hasModel) {
        return @"VAD not downloaded (~2 MB)";
    }
    return @"Not downloaded (~30–38 MB; auto-downloads on switch/voice use or click Download Model)";
}

- (void)notifyCompletion:(void (^)(BOOL, NSError *))completion success:(BOOL)success error:(NSError *)error {
    if (!completion) {
        return;
    }
    dispatch_async(dispatch_get_main_queue(), ^{
        completion(success, error);
    });
}

- (void)notifyProgress:(void (^)(double, NSString *))progress fraction:(double)fraction status:(NSString *)status {
    if (!progress) {
        return;
    }
    dispatch_async(dispatch_get_main_queue(), ^{
        progress(fraction, status);
    });
}

// Fixed-duration throughput probe: compares bytes actually transferred over a 1.8 s window rather than
// first-burst latency (GitHub edge caches can burst the first few KB then throttle to ~50 KB/s, while
// mirrors with a 302 redirect + CDN TLS handshake need ~1.5 s to ramp up to multi-MB/s).
- (nullable NSString *)raceWinnerForGzName:(NSString *)gzName sources:(NSArray<NSString *> *)sources {
    if (sources.count <= 1) {
        return sources.firstObject;
    }
    HIMProbeRaceState *state = [[HIMProbeRaceState alloc] init];
    for (NSString *source in sources) {
        HIMVoiceProbeDelegate *delegate = [[HIMVoiceProbeDelegate alloc] init];
        delegate.source = source;
        NSURLSessionConfiguration *config = [NSURLSessionConfiguration ephemeralSessionConfiguration];
        config.timeoutIntervalForRequest = 3.0;
        config.URLCache = nil;
        NSOperationQueue *delegateQueue = [[NSOperationQueue alloc] init];
        delegateQueue.maxConcurrentOperationCount = 1;
        NSURLSession *session = [NSURLSession sessionWithConfiguration:config delegate:delegate delegateQueue:delegateQueue];
        [state.sessions addObject:session];
        [state.delegates addObject:delegate];

        NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:[VoiceModelManager downloadURLForGzFileName:gzName source:source]
                                                               cachePolicy:NSURLRequestReloadIgnoringLocalCacheData
                                                           timeoutInterval:3.0];
        [request setValue:@"bytes=0-524287" forHTTPHeaderField:@"Range"];
        [request setValue:@"identity" forHTTPHeaderField:@"Accept-Encoding"];
        NSURLSessionDataTask *task = [session dataTaskWithRequest:request];
        [task resume];
    }

    CFTimeInterval deadline = HIMVoiceMonotonicNow() + 1.8;
    while (HIMVoiceMonotonicNow() < deadline && ![self isCancelledForWorkRequest]) {
        [NSThread sleepForTimeInterval:0.1];
    }

    NSString *winner = nil;
    NSUInteger bestBytes = 0;
    for (HIMVoiceProbeDelegate *delegate in state.delegates) {
        NSUInteger bytes = [delegate byteCount];
        if (bytes > bestBytes) {
            bestBytes = bytes;
            winner = delegate.source;
        }
    }
    for (NSURLSession *session in state.sessions) {
        [session invalidateAndCancel];
    }
    return winner ?: sources.firstObject;
}

- (NSError *)downloadGzFileName:(NSString *)gzFileName
                         source:(NSString *)source
                       partPath:(NSString *)partPath
                       progress:(void (^)(double fileFraction))progress {
    NSFileManager *fm = [NSFileManager defaultManager];
    if (![fm fileExistsAtPath:partPath]) {
        [fm createFileAtPath:partPath contents:nil attributes:nil];
    }
    unsigned long long offset = [fm attributesOfItemAtPath:partPath error:nil].fileSize;
    if (offset > 200ULL * 1024ULL * 1024ULL) {
        [fm removeItemAtPath:partPath error:nil];
        [fm createFileAtPath:partPath contents:nil attributes:nil];
        offset = 0;
    }
    NSFileHandle *fh = [NSFileHandle fileHandleForWritingAtPath:partPath];
    [fh seekToEndOfFile];

    HIMVoiceStreamDelegate *delegate = [[HIMVoiceStreamDelegate alloc] init];
    delegate.fileHandle = fh;
    delegate.startOffset = offset;

    NSURLSessionConfiguration *config = [NSURLSessionConfiguration ephemeralSessionConfiguration];
    config.timeoutIntervalForRequest = 30;
    config.timeoutIntervalForResource = 600;
    config.URLCache = nil;
    NSOperationQueue *delegateQueue = [[NSOperationQueue alloc] init];
    delegateQueue.maxConcurrentOperationCount = 1;
    NSURLSession *session = [NSURLSession sessionWithConfiguration:config delegate:delegate delegateQueue:delegateQueue];

    NSURL *url = [VoiceModelManager downloadURLForGzFileName:gzFileName source:source];
    NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:url
                                                           cachePolicy:NSURLRequestReloadIgnoringLocalCacheData
                                                       timeoutInterval:30];
    if (offset > 0) {
        [request setValue:[NSString stringWithFormat:@"bytes=%llu-", offset] forHTTPHeaderField:@"Range"];
    }
    [request setValue:@"identity" forHTTPHeaderField:@"Accept-Encoding"];
    NSURLSessionDataTask *task = [session dataTaskWithRequest:request];

    void (^blockProgress)(double) = progress;
    CFTimeInterval speedWindowStart = 0;
    unsigned long long speedWindowBytes = offset;
    CFTimeInterval lastReport = 0;
    NSError *resultError = nil;

    [task resume];
    while (YES) {
        dispatch_semaphore_wait(delegate.doneSemaphore, dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.25 * NSEC_PER_SEC)));

        [delegate.lock lock];
        BOOL finishedOK = delegate.finishedOK;
        NSError *failure = delegate.failureError;
        unsigned long long received = delegate.receivedBytes;
        unsigned long long total = delegate.totalBytes;
        CFTimeInterval lastData = delegate.lastDataTime;
        CFTimeInterval firstData = delegate.firstDataTime;
        [delegate.lock unlock];

        CFTimeInterval now = HIMVoiceMonotonicNow();
        if ([self isCancelledForWorkRequest]) {
            resultError = HIMVoiceCancelledError();
            break;
        }
        if (finishedOK) {
            if (progress) {
                progress(1.0);
            }
            break;
        }
        if (failure) {
            resultError = failure;
            break;
        }
        if (now - lastData > 15.0) {
            resultError = HIMVoiceModelError(-30, @"Download stalled");
            break;
        }

        if (speedWindowStart == 0 && firstData > 0) {
            speedWindowStart = now;
            speedWindowBytes = received;
        }
        double elapsedWindow = (speedWindowStart > 0) ? (now - speedWindowStart) : 0;
        if (elapsedWindow >= 8.0) {
            double avgSpeed = (double)(received - speedWindowBytes) / elapsedWindow;
            BOOL smallFile = total > 0 && total < 5ULL * 1024ULL * 1024ULL;
            if (!smallFile && avgSpeed < 100.0 * 1024.0) {
                resultError = HIMVoiceModelError(-31, @"Download too slow, switching mirror");
                break;
            }
            speedWindowStart = now;
            speedWindowBytes = received;
        }

        if (progress && now - lastReport >= 0.3) {
            lastReport = now;
            double fraction = (total > 0 && received <= total) ? (double)received / (double)total : 0.0;
            blockProgress(fraction);
        }
    }

    [delegate.lock lock];
    delegate.aborted = YES;
    [delegate.lock unlock];
    [task cancel];
    [session invalidateAndCancel];
    [fh closeFile];

    if (resultError) {
        return resultError;
    }
    // Truncation guard: if server closed connection early without error.
    unsigned long long finalSize = [fm attributesOfItemAtPath:partPath error:nil].fileSize;
    [delegate.lock lock];
    unsigned long long expectedTotal = delegate.totalBytes;
    [delegate.lock unlock];
    if (expectedTotal > 0 && finalSize < expectedTotal) {
        return HIMVoiceModelError(-32, @"Downloaded file incomplete");
    }
    return nil;
}

- (void)ensureModelsForLanguage:(NSString *)language
               sourcePreference:(NSString *)sourcePreference
                       progress:(void (^)(double fraction, NSString *status))progress
                     completion:(void (^)(BOOL success, NSError *_Nullable error))completion {
    NSString *canonicalLang = HIMCanonicalVoiceLanguage(language);
    NSArray<NSString *> *files;
    NSString *label;
    if ([canonicalLang isEqualToString:HIMVoiceAutoLanguage]) {
        files = @[ HIMVoiceVADModelFileName, HIMVoiceLIDModelFileName ];
        label = @"language detector";
    } else {
        files = @[ HIMVoiceVADModelFileName, HIMVoiceModelFileNameForLanguage(canonicalLang) ];
        label = [[VoiceLanguageCatalog displayNameForLanguageCode:canonicalLang] stringByAppendingString:@" model"];
    }
    [self ensureModelFiles:files
                     label:label
          sourcePreference:sourcePreference
                  progress:progress
                completion:^(BOOL success, NSError *error) {
                    if (success) {
                        BOOL has = [self hasModelsForLanguage:canonicalLang];
                        if (completion) {
                            completion(has, has ? nil : HIMVoiceModelError(-2, @"Model files missing after install"));
                        }
                    } else if (completion) {
                        completion(NO, error);
                    }
                }];
}

- (NSArray<NSNumber *> *)downloadRetryDelays {
    return @[ @2.0, @5.0 ];
}

- (void)ensureModelFiles:(NSArray<NSString *> *)fileNames
                   label:(NSString *)label
        sourcePreference:(NSString *)sourcePreference
                progress:(void (^)(double fraction, NSString *status))progress
              completion:(void (^)(BOOL success, NSError *_Nullable error))completion {
    NSArray<NSString *> *requested = [fileNames copy];
    NSString *labelCopy = [label copy];
    uint_fast64_t requestID = atomic_fetch_add_explicit(&_nextRequestID, 1, memory_order_relaxed) + 1;
    atomic_store_explicit(&_activeRequestID, requestID, memory_order_relaxed);
    dispatch_async(_workQueue, ^{
        self->_workRequestID = requestID;
        NSFileManager *fm = [NSFileManager defaultManager];
        NSError *dirError = nil;
        [fm createDirectoryAtPath:self->_userModelDirectory withIntermediateDirectories:YES attributes:nil error:&dirError];
        if (dirError) {
            [self notifyCompletion:completion success:NO error:dirError];
            return;
        }

        NSMutableArray<NSString *> *missing = [NSMutableArray array];
        for (NSString *fileName in requested) {
            if (![self installedPathForModelFile:fileName]) {
                [missing addObject:fileName];
            }
        }

        if (missing.count == 0) {
            [self notifyProgress:progress fraction:1.0 status:@"Ready"];
            [self notifyCompletion:completion success:YES error:nil];
            return;
        }

        NSArray<NSString *> *sources = [VoiceModelManager sourceOrderForPreference:sourcePreference];
        if ([sourcePreference isEqualToString:HIMVoiceDownloadSourceAuto]) {
            NSString *firstGz = [missing.firstObject stringByAppendingString:@".gz"];
            NSString *winner = [self raceWinnerForGzName:firstGz sources:sources];
            if (winner.length) {
                NSMutableArray<NSString *> *reordered = [NSMutableArray arrayWithObject:winner];
                for (NSString *s in sources) {
                    if (![s isEqualToString:winner]) {
                        [reordered addObject:s];
                    }
                }
                sources = reordered;
            }
        }

        NSUInteger totalFiles = missing.count;
        NSError *lastError = nil;
        BOOL cancelled = NO;

        NSMutableArray<NSString *> *orderedSources = [sources mutableCopy];
        NSArray<NSNumber *> *retryDelays = [self downloadRetryDelays];
        for (NSUInteger attempt = 0; attempt <= retryDelays.count && !cancelled; attempt++) {
            NSMutableArray<NSString *> *pending = [NSMutableArray array];
            for (NSString *fileName in requested) {
                if (![self installedPathForModelFile:fileName]) {
                    [pending addObject:fileName];
                }
            }
            if (pending.count == 0) {
                break;
            }
            if (attempt > 0) {
                NSTimeInterval delay = MAX(0.0, retryDelays[attempt - 1].doubleValue);
                NSUInteger doneCount = totalFiles >= pending.count ? (totalFiles - pending.count) : 0;
                [self notifyProgress:progress
                            fraction:((double)doneCount / (double)totalFiles)
                              status:[NSString stringWithFormat:@"Download interrupted, retrying %@…", labelCopy]];
                CFTimeInterval deadline = HIMVoiceMonotonicNow() + delay;
                while (![self isCancelledForWorkRequest] && HIMVoiceMonotonicNow() < deadline) {
                    [NSThread sleepForTimeInterval:MIN(0.1, MAX(0.01, deadline - HIMVoiceMonotonicNow()))];
                }
                if ([self isCancelledForWorkRequest]) {
                    cancelled = YES;
                    break;
                }
            }

            for (NSUInteger i = 0; i < pending.count && !cancelled; i++) {
                NSString *fileName = pending[i];
                NSString *gzName = [fileName stringByAppendingString:@".gz"];
                BOOL fileDone = NO;
                NSArray<NSString *> *fileSources = [orderedSources copy];

                for (NSString *source in fileSources) {
                    if ([self isCancelledForWorkRequest]) {
                        cancelled = YES;
                        break;
                    }
                    NSString *partName = [NSString stringWithFormat:@"%@.%@.part", gzName, source];
                    NSString *partPath = [self->_userModelDirectory stringByAppendingPathComponent:partName];

                    __block double lastReportedFraction = -1;
                    NSError *dlError =
                        [self downloadGzFileName:gzName
                                          source:source
                                        partPath:partPath
                                        progress:^(double fileFraction) {
                                            if (fileFraction - lastReportedFraction < 0.005 && fileFraction < 1.0) {
                                                return;
                                            }
                                            lastReportedFraction = fileFraction;
                                            NSUInteger doneCount = totalFiles >= pending.count ? (totalFiles - pending.count) : 0;
                                            double overall = ((double)(doneCount + i) + fileFraction) / (double)totalFiles;
                                            [self notifyProgress:progress
                                                        fraction:MIN(1.0, overall)
                                                          status:[NSString stringWithFormat:@"Downloading %@ (%@) %.0f%%", labelCopy,
                                                                                            source, fileFraction * 100.0]];
                                        }];

                    if ([self isCancelledForWorkRequest]) {
                        cancelled = YES;
                        break;
                    }
                    if (dlError) {
                        lastError = dlError;
                        [orderedSources removeObject:source];
                        [orderedSources addObject:source];
                        continue;
                    }

                    [self notifyProgress:progress
                                fraction:MIN(1.0, ((double)(totalFiles - pending.count + i) + 0.98) / (double)totalFiles)
                                  status:[NSString stringWithFormat:@"Verifying %@…", labelCopy]];
                    NSString *tmpOut =
                        [self->_userModelDirectory stringByAppendingPathComponent:[fileName stringByAppendingString:@".tmp"]];
                    [fm removeItemAtPath:tmpOut error:nil];
                    unsigned long long rawSize = 0;
                    NSString *sha = nil;
                    BOOL inflated = HIMInflateGz(partPath, tmpOut, &rawSize, &sha);
                    BOOL verified = inflated && rawSize == [VoiceModelManager expectedRawSizeForModelFile:fileName] &&
                                    [sha isEqualToString:[VoiceModelManager expectedSHA256ForModelFile:fileName]];
                    if (!verified) {
                        [fm removeItemAtPath:partPath error:nil];
                        [fm removeItemAtPath:tmpOut error:nil];
                        lastError = HIMVoiceModelError(-13, @"Model checksum mismatch");
                        continue;
                    }

                    NSString *destPath = [self->_userModelDirectory stringByAppendingPathComponent:fileName];
                    [fm removeItemAtPath:destPath error:nil];
                    NSError *moveError = nil;
                    [fm moveItemAtPath:tmpOut toPath:destPath error:&moveError];
                    if (moveError) {
                        lastError = moveError;
                        continue;
                    }
                    [fm removeItemAtPath:partPath error:nil];
                    for (NSString *s in sources) {
                        NSString *otherPart =
                            [self->_userModelDirectory stringByAppendingPathComponent:[NSString stringWithFormat:@"%@.%@.part", gzName, s]];
                        [fm removeItemAtPath:otherPart error:nil];
                    }
                    fileDone = YES;
                    [orderedSources removeObject:source];
                    [orderedSources insertObject:source atIndex:0];
                    break;
                }

                if (!fileDone && !cancelled) {
                    break;
                }
            }
        }

        BOOL allInstalled = YES;
        for (NSString *fileName in requested) {
            if (![self installedPathForModelFile:fileName]) {
                allInstalled = NO;
                break;
            }
        }
        BOOL success = !cancelled && allInstalled;
        [self notifyCompletion:completion
                       success:success
                         error:success ? nil
                                       : (cancelled ? HIMVoiceCancelledError()
                                                    : (lastError ?: HIMVoiceModelError(-1, @"Model download failed")))];
    });
}

@end
