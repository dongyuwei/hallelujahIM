#import "VoiceAudioCapture.h"

#import <AVFoundation/AVFoundation.h>
#include <math.h>
#include <stdatomic.h>

static const double kTargetSampleRate = 16000.0;

@interface VoiceAudioCapture ()
@end

@implementation VoiceAudioCapture {
    AVAudioEngine *_engine;
    AVAudioConverter *_converter;
    AVAudioFormat *_targetFormat;
    dispatch_queue_t _handlerQueue;
    atomic_bool _running;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _handlerQueue = dispatch_queue_create("com.hallelujah.voice.audio-handling", DISPATCH_QUEUE_SERIAL);
        atomic_init(&_running, false);
    }
    return self;
}

+ (void)requestMicrophoneAccess:(void (^)(BOOL granted))completion {
    AVAuthorizationStatus status = [AVCaptureDevice authorizationStatusForMediaType:AVMediaTypeAudio];
    if (status == AVAuthorizationStatusAuthorized) {
        dispatch_async(dispatch_get_main_queue(), ^{
            completion(YES);
        });
        return;
    }
    if (status == AVAuthorizationStatusNotDetermined) {
        [AVCaptureDevice requestAccessForMediaType:AVMediaTypeAudio
                                 completionHandler:^(BOOL granted) {
                                     dispatch_async(dispatch_get_main_queue(), ^{
                                         completion(granted);
                                     });
                                 }];
        return;
    }
    dispatch_async(dispatch_get_main_queue(), ^{
        completion(NO);
    });
}

- (BOOL)isRunning {
    return atomic_load(&_running);
}

- (BOOL)startWithPCMHandler:(void (^)(NSData *, float))handler error:(NSError *_Nullable *)error {
    [self stop];

    AVAudioEngine *engine = [[AVAudioEngine alloc] init];
    AVAudioInputNode *input = engine.inputNode;
    AVAudioFormat *inputFormat = [input outputFormatForBus:0];

    AVAudioFormat *targetFormat = [[AVAudioFormat alloc] initWithCommonFormat:AVAudioPCMFormatFloat32
                                                                   sampleRate:kTargetSampleRate
                                                                     channels:1
                                                                  interleaved:NO];

    _engine = engine;
    _converter = (inputFormat.sampleRate > 0 && inputFormat.channelCount > 0)
                     ? [[AVAudioConverter alloc] initFromFormat:inputFormat toFormat:targetFormat]
                     : nil;
    _targetFormat = targetFormat;
    atomic_store(&_running, true);

    __weak typeof(self) weakSelf = self;
    @try {
        [input installTapOnBus:0
                    bufferSize:4096
                        format:nil
                         block:^(AVAudioPCMBuffer *buffer, AVAudioTime *when) {
                             __strong typeof(weakSelf) strongSelf = weakSelf;
                             if (!strongSelf || !atomic_load(&strongSelf->_running)) {
                                 return;
                             }
                             AVAudioConverter *converter = strongSelf->_converter;
                             if (!converter && buffer.format.sampleRate > 0) {
                                 converter = [[AVAudioConverter alloc] initFromFormat:buffer.format toFormat:strongSelf->_targetFormat];
                                 strongSelf->_converter = converter;
                             }
                             if (!converter) {
                                 return;
                             }
                             AVAudioFormat *outFormat = strongSelf->_targetFormat;
                             double ratio = outFormat.sampleRate / buffer.format.sampleRate;
                             AVAudioFrameCount capacity = (AVAudioFrameCount)((double)buffer.frameLength * ratio) + 128;
                             AVAudioPCMBuffer *out = [[AVAudioPCMBuffer alloc] initWithPCMFormat:outFormat frameCapacity:capacity];
                             __block BOOL consumed = NO;
                             NSError *convError = nil;
                             [converter convertToBuffer:out
                                                  error:&convError
                                     withInputFromBlock:^AVAudioBuffer *(AVAudioPacketCount inNum, AVAudioConverterInputStatus *outStatus) {
                                         if (consumed) {
                                             *outStatus = AVAudioConverterInputStatus_NoDataNow;
                                             return nil;
                                         }
                                         consumed = YES;
                                         *outStatus = AVAudioConverterInputStatus_HaveData;
                                         return buffer;
                                     }];
                             if (convError || out.frameLength == 0) {
                                 return;
                             }
                             const float *samples = out.floatChannelData[0];
                             NSUInteger count = out.frameLength;
                             double sumSq = 0;
                             for (NSUInteger i = 0; i < count; i++) {
                                 sumSq += (double)samples[i] * samples[i];
                             }
                             float rms = (float)sqrt(sumSq / (double)count);
                             NSData *pcm = [NSData dataWithBytes:samples length:count * sizeof(float)];
                             dispatch_async(strongSelf->_handlerQueue, ^{
                                 if (handler) {
                                     handler(pcm, rms);
                                 }
                             });
                         }];
    } @catch (NSException *exception) {
        [self stop];
        if (error) {
            *error = [NSError errorWithDomain:@"com.hallelujah.voice.audio"
                                         code:-5
                                     userInfo:@{NSLocalizedDescriptionKey : exception.reason ?: @"Cannot attach audio tap"}];
        }
        return NO;
    }

    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(handleConfigurationChange:)
                                                 name:AVAudioEngineConfigurationChangeNotification
                                               object:engine];

    @try {
        [engine prepare];
        [engine startAndReturnError:error];
    } @catch (NSException *exception) {
        [self stop];
        if (error) {
            *error = [NSError errorWithDomain:@"com.hallelujah.voice.audio"
                                         code:-3
                                     userInfo:@{NSLocalizedDescriptionKey : exception.reason ?: @"Audio engine start failed"}];
        }
        return NO;
    }
    if (error && *error != nil) {
        [self stop];
        return NO;
    }
    if (!engine.isRunning) {
        [self stop];
        if (error) {
            *error = [NSError errorWithDomain:@"com.hallelujah.voice.audio"
                                         code:-4
                                     userInfo:@{NSLocalizedDescriptionKey : @"Audio engine did not start"}];
        }
        return NO;
    }
    return YES;
}

- (void)handleConfigurationChange:(NSNotification *)notification {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (self->_onConfigurationChange) {
            self->_onConfigurationChange();
        }
    });
}

- (void)stop {
    atomic_store(&_running, false);
    [[NSNotificationCenter defaultCenter] removeObserver:self name:AVAudioEngineConfigurationChangeNotification object:nil];
    if (_engine) {
        AVAudioInputNode *input = _engine.inputNode;
        @try {
            [input removeTapOnBus:0];
        } @catch (__unused NSException *exception) {
        }
        [_engine stop];
        _engine = nil;
    }
    _converter = nil;
}

- (void)dealloc {
    [self stop];
}

@end
