#import "VoiceInputService.h"
#import <AppKit/AppKit.h>
#include <stdatomic.h>
#include <time.h>

#import "PreferenceKeys.h"
#import "TinyAsrEngine.h"
#import "VoiceAudioCapture.h"
#import "VoiceInputPanel.h"
#import "VoiceInputSupport.h"
#import "VoiceLanguageCatalog.h"
#import "VoiceModelManager.h"
#import "VoiceSoundFeedback.h"

typedef NS_ENUM(NSInteger, VoiceSessionState) {
    VoiceSessionStateIdle = 0,
    VoiceSessionStatePreparing = 1,
    VoiceSessionStateRecording = 2,
    VoiceSessionStateFinishing = 3,
};

static CFTimeInterval HIMVoiceMonotonicNow(void) {
    struct timespec ts;
    clock_gettime(CLOCK_MONOTONIC, &ts);
    return (CFTimeInterval)ts.tv_sec + (CFTimeInterval)ts.tv_nsec / 1e9;
}

@implementation VoiceInputService {
    NSUserDefaults *_preferences;
    VoiceModelManager *_modelManager;
    TinyAsrEngine *_asrEngine;
    VoiceAudioCapture *_audioCapture;
    VoiceInputPanel *_panel;
    VoiceSoundFeedback *_soundFeedback;
    _Atomic VoiceSessionState _state;
    NSUInteger _generation;
    _Atomic NSUInteger _asrToken;
    id _client;
    NSString *_language;
    NSString *_lastInsertedContext;
    NSMutableString *_previewBuffer;
    NSString *_partialText;
    CFTimeInterval _lastLevelTime;

    NSMutableData *_detectBuffer;
    BOOL _autoModelRequestStarted;
    BOOL _autoDetectInFlight;
    NSUInteger _autoStageIndex;
}

- (instancetype)init {
    VoiceModelManager *models = [[VoiceModelManager alloc] init];
    TinyAsrEngine *engine = [[TinyAsrEngine alloc] init];
    return [self initWithPreferences:[NSUserDefaults standardUserDefaults] modelManager:models asrEngine:engine];
}

- (instancetype)initWithPreferences:(NSUserDefaults *)preferences
                       modelManager:(VoiceModelManager *)modelManager
                          asrEngine:(TinyAsrEngine *)asrEngine {
    self = [super init];
    if (self) {
        _preferences = preferences;
        _modelManager = modelManager;
        _asrEngine = asrEngine;
        _state = VoiceSessionStateIdle;
        _previewBuffer = [NSMutableString string];
        _partialText = @"";
        _lastInsertedContext = @"";
        _panel = [[VoiceInputPanel alloc] init];
        _audioCapture = [[VoiceAudioCapture alloc] init];
        _soundFeedback = [[VoiceSoundFeedback alloc] initWithDefaults:preferences];
        [_soundFeedback warmUp];

        __weak typeof(self) weakSelf = self;
        _asrEngine.onEvents = ^(NSArray<NSDictionary *> *events, NSUInteger token) {
            [weakSelf handleASREvents:events token:token];
        };
        _audioCapture.onConfigurationChange = ^{
            __strong typeof(weakSelf) strongSelf = weakSelf;
            if (!strongSelf) {
                return;
            }
            if (strongSelf->_state == VoiceSessionStateRecording) {
                [strongSelf stopAndFinish];
            } else if (strongSelf->_state == VoiceSessionStatePreparing) {
                [strongSelf cancel];
            }
        };
    }
    return self;
}

- (VoiceModelManager *)modelManager {
    return _modelManager;
}

- (BOOL)isActive {
    return _state != VoiceSessionStateIdle;
}

- (BOOL)isRecording {
    return _state == VoiceSessionStateRecording;
}

- (NSString *)sourcePreference {
    return [_preferences stringForKey:HIMPreferenceVoiceDownloadSource] ?: HIMVoiceDownloadSourceAuto;
}

- (NSString *)listeningStatus {
    return [NSString stringWithFormat:@"Listening… (%@)", [VoiceLanguageCatalog displayNameForLanguageCode:_language]];
}

- (void)toggleWithClient:(id)client {
    if (self.isActive) {
        [self stopAndFinish];
    } else {
        [self startWithClient:client];
    }
}

- (void)startWithClient:(id)client {
    NSAssert([NSThread isMainThread], @"VoiceInputService must be driven on the main thread");
    if (_state != VoiceSessionStateIdle || ![_preferences boolForKey:HIMPreferenceEnableVoiceInput]) {
        return;
    }

    _state = VoiceSessionStatePreparing;
    _generation++;
    NSUInteger gen = _generation;
    _client = client;
    _language = HIMCanonicalVoiceLanguage([_preferences stringForKey:HIMPreferenceVoiceLanguage]);
    _lastInsertedContext = @"";
    [_previewBuffer setString:@""];
    _partialText = @"";
    _autoModelRequestStarted = NO;
    _autoDetectInFlight = NO;
    _autoStageIndex = 0;

    [_panel showNearClient:client];
    [self refreshHUDStatus:@"Preparing…" progress:nil];

    __weak typeof(self) weakSelf = self;
    [VoiceAudioCapture requestMicrophoneAccess:^(BOOL granted) {
        __strong typeof(weakSelf) self = weakSelf;
        if (!self || self->_generation != gen || self->_state != VoiceSessionStatePreparing) {
            return;
        }
        if (!granted) {
            NSURL *micSettings = [NSURL URLWithString:@"x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone"];
            [[NSWorkspace sharedWorkspace] openURL:micSettings];
            [self failWithStatus:@"Microphone access denied — opening System Settings…"];
            return;
        }

        // Play the start chime during model loading so it finishes as microphone capture opens.
        [self->_soundFeedback playStart];
        BOOL isAuto = [self->_language isEqualToString:HIMVoiceAutoLanguage];
        [self refreshHUDStatus:(isAuto ? @"Loading language detector…" : @"Loading model…") progress:nil];
        [self->_modelManager ensureModelsForLanguage:self->_language
            sourcePreference:[self sourcePreference]
            progress:^(double fraction, NSString *status) {
                __strong typeof(weakSelf) innerSelf = weakSelf;
                if (innerSelf && innerSelf->_generation == gen && innerSelf->_state == VoiceSessionStatePreparing) {
                    [innerSelf refreshHUDStatus:status progress:@(fraction)];
                }
            }
            completion:^(BOOL success, NSError *error) {
                __strong typeof(weakSelf) innerSelf = weakSelf;
                if (!innerSelf || innerSelf->_generation != gen || innerSelf->_state != VoiceSessionStatePreparing) {
                    return;
                }
                if (!success) {
                    if (![error.domain isEqualToString:NSCocoaErrorDomain] || error.code != NSUserCancelledError) {
                        [innerSelf failWithStatus:@"Model download failed — tap Right Option to retry"];
                    } else {
                        [innerSelf resetToIdle];
                    }
                    return;
                }
                if (isAuto) {
                    [innerSelf startAutoDetectionWithGeneration:gen];
                } else {
                    [innerSelf startSessionForLanguage:innerSelf->_language generation:gen useBufferedCapture:NO];
                }
            }];
    }];
}

#pragma mark - Audio capture and session handoff

- (BOOL)startUnifiedAudioCaptureWithGeneration:(NSUInteger)gen {
    (void)gen;
    __weak typeof(self) weakSelf = self;
    NSError *audioError = nil;
    BOOL started = [_audioCapture
        startWithPCMHandler:^(NSData *pcmFloat32, float rms) {
            __strong typeof(weakSelf) strongSelf = weakSelf;
            if (!strongSelf) {
                return;
            }
            NSUInteger tokenToPush = 0;
            @synchronized(strongSelf) {
                if (strongSelf->_detectBuffer) {
                    NSUInteger maxBytes = 90ULL * 16000ULL * 4ULL; // cap pre-session buffer at 90 s
                    if (strongSelf->_detectBuffer.length < maxBytes) {
                        [strongSelf->_detectBuffer appendData:pcmFloat32];
                    }
                } else if (strongSelf->_state == VoiceSessionStateRecording) {
                    tokenToPush = strongSelf->_asrToken;
                }
            }
            if (tokenToPush != 0) {
                [strongSelf->_asrEngine pushSamples:(const float *)pcmFloat32.bytes
                                              count:pcmFloat32.length / sizeof(float)
                                       sessionToken:tokenToPush];
            }

            dispatch_async(dispatch_get_main_queue(), ^{
                __strong typeof(weakSelf) hudSelf = weakSelf;
                if (hudSelf && hudSelf->_state == VoiceSessionStateRecording) {
                    CFTimeInterval now = HIMVoiceMonotonicNow();
                    if (now - hudSelf->_lastLevelTime >= 0.06) {
                        hudSelf->_lastLevelTime = now;
                        [hudSelf refreshHUDStatus:[hudSelf listeningStatus] progress:nil withLevel:MIN(1.0, rms * 8.0)];
                    }
                }
            });
        }
                      error:&audioError];
    if (!started) {
        [self failWithStatus:@"Cannot start microphone input"];
        return NO;
    }
    return YES;
}

// For auto detection (useBufferedCapture = YES), the mic is already running: snapshots _detectBuffer under the same
// lock that stops further buffering and dispatches the replay onto TinyAsrEngine's serial queue before live pushes.
- (void)startSessionForLanguage:(NSString *)language generation:(NSUInteger)gen useBufferedCapture:(BOOL)useBufferedCapture {
    NSString *modelFile = HIMVoiceModelFileNameForLanguage(language);
    NSString *asrPath = [_modelManager installedPathForModelFile:modelFile];
    NSString *vadPath = [_modelManager installedPathForModelFile:HIMVoiceVADModelFileName];
    if (!asrPath.length || !vadPath.length) {
        [self failWithStatus:@"Voice model files not found"];
        return;
    }

    if (!useBufferedCapture) {
        [self refreshHUDStatus:@"Loading speech model…" progress:nil];
    }

    __weak typeof(self) weakSelf = self;
    [_asrEngine startSessionWithLanguage:language
                                 asrPath:asrPath
                                 vadPath:vadPath
                              completion:^(BOOL success, NSError *error, NSUInteger sessionToken) {
                                  __strong typeof(weakSelf) strongSelf = weakSelf;
                                  if (!strongSelf) {
                                      return;
                                  }
                                  if (strongSelf->_generation != gen || strongSelf->_state != VoiceSessionStatePreparing) {
                                      if (strongSelf->_asrToken == 0) {
                                          [strongSelf->_asrEngine cancelSession];
                                      }
                                      return;
                                  }
                                  if (!success || sessionToken == 0) {
                                      [strongSelf failWithStatus:@"Speech recognizer failed to start"];
                                      return;
                                  }

                                  strongSelf->_language = [language copy];
                                  strongSelf->_asrToken = sessionToken;
                                  if (useBufferedCapture) {
                                      @synchronized(strongSelf) {
                                          NSData *bufferedToReplay = strongSelf->_detectBuffer;
                                          strongSelf->_detectBuffer = nil;
                                          if (bufferedToReplay.length > 0) {
                                              [strongSelf->_asrEngine pushBufferedPCMData:bufferedToReplay sessionToken:sessionToken];
                                          }
                                          strongSelf->_state = VoiceSessionStateRecording;
                                      }
                                      [strongSelf refreshHUDStatus:[strongSelf listeningStatus] progress:nil];
                                  } else {
                                      @synchronized(strongSelf) {
                                          strongSelf->_detectBuffer = nil;
                                          strongSelf->_state = VoiceSessionStateRecording;
                                      }
                                      if ([strongSelf startUnifiedAudioCaptureWithGeneration:gen]) {
                                          [strongSelf refreshHUDStatus:[strongSelf listeningStatus] progress:nil];
                                      }
                                  }
                              }];
}

#pragma mark - Auto language detection (tinylid)

- (void)startAutoDetectionWithGeneration:(NSUInteger)gen {
    (void)gen;
    @synchronized(self) {
        _detectBuffer = [NSMutableData data];
    }
    _autoStageIndex = 0;
    [self refreshHUDStatus:@"Listening… (detecting language…)" progress:nil];
    if (![self startUnifiedAudioCaptureWithGeneration:gen]) {
        return;
    }
    [self scheduleAutoLanguageCheckWithGeneration:gen afterDelay:0.5];
}

- (void)scheduleAutoLanguageCheckWithGeneration:(NSUInteger)gen afterDelay:(NSTimeInterval)delay {
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (strongSelf && strongSelf->_generation == gen && strongSelf->_state == VoiceSessionStatePreparing) {
            [strongSelf runAutoLanguageCheckWithGeneration:gen];
        }
    });
}

- (void)runAutoLanguageCheckWithGeneration:(NSUInteger)gen {
    if (_state != VoiceSessionStatePreparing || _autoModelRequestStarted || _autoDetectInFlight) {
        return;
    }
    NSArray<NSArray<NSNumber *> *> *stages = @[ @[ @2.5, @0.70 ], @[ @5.0, @0.60 ], @[ @8.0, @0.0 ] ];
    NSArray<NSNumber *> *stage = stages[MIN(_autoStageIndex, stages.count - 1)];

    NSData *snapshot = nil;
    @synchronized(self) {
        if (_detectBuffer) {
            snapshot = [_detectBuffer copy];
        }
    }
    double bufferedSeconds = (double)snapshot.length / (4.0 * 16000.0);
    if (!snapshot || bufferedSeconds < stage[0].doubleValue) {
        [self scheduleAutoLanguageCheckWithGeneration:gen afterDelay:0.5];
        return;
    }

    NSString *lidPath = [_modelManager installedPathForModelFile:HIMVoiceLIDModelFileName];
    NSString *vadPath = [_modelManager installedPathForModelFile:HIMVoiceVADModelFileName];
    if (!lidPath.length || !vadPath.length) {
        [self failWithStatus:@"Language detector model missing"];
        return;
    }

    _autoDetectInFlight = YES;
    __weak typeof(self) weakSelf = self;
    [_asrEngine
        detectLanguageWithSamples:(const float *)snapshot.bytes
                            count:snapshot.length / sizeof(float)
                          lidPath:lidPath
                          vadPath:vadPath
                       candidates:[VoiceLanguageCatalog
                                      sanitizedAutoCandidateCodesFromCSV:[_preferences stringForKey:HIMPreferenceVoiceAutoCandidates]]
                       completion:^(NSString *lang, float prob, int32_t status) {
                           __strong typeof(weakSelf) strongSelf = weakSelf;
                           if (!strongSelf) {
                               return;
                           }
                           strongSelf->_autoDetectInFlight = NO;
                           if (strongSelf->_generation != gen || strongSelf->_state != VoiceSessionStatePreparing ||
                               strongSelf->_autoModelRequestStarted) {
                               return;
                           }

                           BOOL validLang = (status == 1 && [VoiceLanguageCatalog modelFileForLanguageCode:lang].length > 0);
                           BOOL lastStage = (strongSelf->_autoStageIndex >= stages.count - 1);
                           if (validLang && (prob >= stage[1].floatValue || lastStage)) {
                               [strongSelf beginAutoSessionForDetectedLanguage:lang probability:prob generation:gen];
                               return;
                           }

                           if (validLang) {
                               // Speech was heard but confidence below threshold: advance to longer window stage.
                               strongSelf->_autoStageIndex = MIN(strongSelf->_autoStageIndex + 1, stages.count - 1);
                           }
                           [strongSelf scheduleAutoLanguageCheckWithGeneration:gen afterDelay:(status == 0 ? 2.0 : 0.8)];
                       }];
}

- (void)beginAutoSessionForDetectedLanguage:(NSString *)detectedLang probability:(float)prob generation:(NSUInteger)gen {
    _autoModelRequestStarted = YES;
    _language = HIMCanonicalVoiceLanguage(detectedLang);
    NSString *name = [VoiceLanguageCatalog displayNameForLanguageCode:_language];
    NSString *modelFile = [VoiceLanguageCatalog modelFileForLanguageCode:_language];

    [self refreshHUDStatus:[NSString stringWithFormat:@"Detected %@ (%.0f%%) — preparing model…", name, prob * 100.0] progress:nil];
    __weak typeof(self) weakSelf = self;
    [_modelManager ensureModelFiles:@[ modelFile ]
        label:[name stringByAppendingString:@" model"]
        sourcePreference:[self sourcePreference]
        progress:^(double fraction, NSString *status) {
            __strong typeof(weakSelf) innerSelf = weakSelf;
            if (innerSelf && innerSelf->_generation == gen && innerSelf->_state == VoiceSessionStatePreparing) {
                [innerSelf refreshHUDStatus:status progress:@(fraction)];
            }
        }
        completion:^(BOOL success, NSError *error) {
            __strong typeof(weakSelf) innerSelf = weakSelf;
            if (!innerSelf || innerSelf->_generation != gen || innerSelf->_state != VoiceSessionStatePreparing) {
                return;
            }
            if (!success) {
                if (![error.domain isEqualToString:NSCocoaErrorDomain] || error.code != NSUserCancelledError) {
                    [innerSelf failWithStatus:@"Model download failed — tap Right Option to retry"];
                }
                return;
            }
            [innerSelf startSessionForLanguage:innerSelf->_language generation:gen useBufferedCapture:YES];
        }];
}

#pragma mark - Stop / cancel / lifecycle

- (void)stopAndFinish {
    if (_state == VoiceSessionStatePreparing) {
        [self cancel];
        return;
    }
    if (_state != VoiceSessionStateRecording) {
        return;
    }
    _state = VoiceSessionStateFinishing;
    [_audioCapture stop];
    // Microphone is stopped first so the stop chime is never recorded into the session.
    [_soundFeedback playStop];
    [self refreshHUDStatus:@"Finishing…" progress:nil];

    NSUInteger token = _asrToken;
    NSUInteger gen = _generation;
    __weak typeof(self) weakSelf = self;
    [_asrEngine finishSessionForToken:token
                           completion:^{
                               __strong typeof(weakSelf) strongSelf = weakSelf;
                               if (strongSelf && strongSelf->_generation == gen && strongSelf->_state == VoiceSessionStateFinishing) {
                                   [strongSelf resetToIdle];
                               }
                           }];
}

- (void)cancel {
    _generation++;
    [_modelManager cancelDownload];
    [_audioCapture stop];
    [_asrEngine cancelSession];
    [self resetToIdle];
}

- (void)resetToIdle {
    _state = VoiceSessionStateIdle;
    _asrToken = 0;
    _client = nil;
    @synchronized(self) {
        _detectBuffer = nil;
    }
    [_previewBuffer setString:@""];
    _partialText = @"";
    _lastInsertedContext = @"";
    [_panel hide];
}

- (void)failWithStatus:(NSString *)status {
    NSUInteger gen = ++_generation;
    _state = VoiceSessionStateIdle;
    _asrToken = 0;
    @synchronized(self) {
        _detectBuffer = nil;
    }
    [_audioCapture stop];
    [_asrEngine cancelSession];
    [_soundFeedback playError];
    [_panel showNearClient:_client];
    [_panel updateWithStatus:status committedPreview:@"" partialText:@"" progress:nil level:0];

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(4.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (self->_generation == gen && self->_state == VoiceSessionStateIdle) {
            [self->_panel hide];
        }
    });
}

#pragma mark - ASR events & HUD

- (void)handleASREvents:(NSArray<NSDictionary *> *)events token:(NSUInteger)token {
    if (_state == VoiceSessionStateIdle || token != _asrToken || token == 0) {
        return;
    }

    BOOL textChanged = NO;
    for (NSDictionary *event in events) {
        NSString *type = event[@"type"];
        if ([type isEqualToString:@"commit"]) {
            NSArray *words = [event[@"words"] isKindOfClass:[NSArray class]] ? event[@"words"] : @[];
            NSString *insertPiece = HIMJoinVoiceWordsContinuing(words, _lastInsertedContext);
            if (insertPiece.length > 0 && _client) {
                @try {
                    [_client insertText:insertPiece replacementRange:NSMakeRange(NSNotFound, NSNotFound)];
                    NSString *context = [_lastInsertedContext stringByAppendingString:insertPiece];
                    _lastInsertedContext = [context substringFromIndex:context.length > 64 ? context.length - 64 : 0];
                } @catch (__unused NSException *exception) {
                }
            }
            NSString *previewPiece = HIMJoinVoiceWords(words);
            if (previewPiece.length) {
                if (_previewBuffer.length > 0) {
                    NSString *joined = HIMJoinVoiceTexts(_previewBuffer, previewPiece);
                    [_previewBuffer setString:joined];
                } else {
                    [_previewBuffer setString:previewPiece];
                }
                if (_previewBuffer.length > 240) {
                    [_previewBuffer deleteCharactersInRange:NSMakeRange(0, _previewBuffer.length - 200)];
                }
            }
            textChanged = YES;
        } else if ([type isEqualToString:@"partial"]) {
            NSArray *open = [event[@"open"] isKindOfClass:[NSArray class]] ? event[@"open"] : @[];
            NSArray *tail = [event[@"tail"] isKindOfClass:[NSArray class]] ? event[@"tail"] : @[];
            NSMutableArray *all = [NSMutableArray arrayWithCapacity:open.count + tail.count];
            [all addObjectsFromArray:open];
            [all addObjectsFromArray:tail];
            _partialText = HIMJoinVoiceWords(all);
            textChanged = YES;
        }
    }

    if (textChanged) {
        NSString *status = (_state == VoiceSessionStateFinishing) ? @"Finishing…" : [self listeningStatus];
        [self refreshHUDStatus:status progress:nil];
    }
}

- (void)refreshHUDStatus:(NSString *)status progress:(NSNumber *)progressFraction {
    [self refreshHUDStatus:status progress:progressFraction withLevel:-1];
}

- (void)refreshHUDStatus:(NSString *)status progress:(NSNumber *)progressFraction withLevel:(float)level {
    if (level < 0) {
        [_panel updateWithStatus:status committedPreview:_previewBuffer partialText:_partialText progress:progressFraction level:-1];
        return;
    }
    [_panel updateWithStatus:status committedPreview:_previewBuffer partialText:_partialText progress:progressFraction level:level];
}

- (void)dealloc {
    [_audioCapture stop];
    [_asrEngine cancelSession];
}

@end
