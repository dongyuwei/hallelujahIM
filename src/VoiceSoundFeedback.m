#import "VoiceSoundFeedback.h"

#import "PreferenceKeys.h"
#import <AVFoundation/AVFoundation.h>
#include <math.h>

static const double kHIMSoundSampleRate = 44100.0;

static void HIMAppendUInt16LE(NSMutableData *data, uint16_t v) {
    uint8_t bytes[2] = {(uint8_t)(v & 0xff), (uint8_t)((v >> 8) & 0xff)};
    [data appendBytes:bytes length:sizeof(bytes)];
}

static void HIMAppendUInt32LE(NSMutableData *data, uint32_t v) {
    uint8_t bytes[4] = {(uint8_t)(v & 0xff), (uint8_t)((v >> 8) & 0xff), (uint8_t)((v >> 16) & 0xff), (uint8_t)((v >> 24) & 0xff)};
    [data appendBytes:bytes length:sizeof(bytes)];
}

@implementation VoiceSoundFeedback {
    NSUserDefaults *_defaults;
    dispatch_queue_t _queue;
    NSDictionary<NSNumber *, NSData *> *_wavData;
    NSMutableDictionary<NSNumber *, AVAudioPlayer *> *_players;
}

- (instancetype)initWithDefaults:(NSUserDefaults *)defaults {
    self = [super init];
    if (self) {
        _defaults = defaults ?: [NSUserDefaults standardUserDefaults];
        _queue = dispatch_queue_create("com.hallelujah.voice.sound", DISPATCH_QUEUE_SERIAL);
        _wavData = @{
            @(VoiceSoundCueStart) : [VoiceSoundFeedback wavDataForCue:VoiceSoundCueStart],
            @(VoiceSoundCueStop) : [VoiceSoundFeedback wavDataForCue:VoiceSoundCueStop],
            @(VoiceSoundCueError) : [VoiceSoundFeedback wavDataForCue:VoiceSoundCueError],
        };
        _players = [NSMutableDictionary dictionary];
    }
    return self;
}

// Synthesized two-note chimes (frequency Hz, duration s), inspired by Type4Me's SoundFeedback.
+ (NSData *)wavDataForCue:(VoiceSoundCue)cue {
    NSArray<NSArray<NSNumber *> *> *tones;
    float amplitude = 0.32f;
    switch (cue) {
    case VoiceSoundCueStart:
        tones = @[ @[ @587.0, @0.06 ], @[ @880.0, @0.09 ] ];
        amplitude = 0.32f;
        break;
    case VoiceSoundCueStop:
        tones = @[ @[ @740.0, @0.04 ], @[ @1175.0, @0.06 ] ];
        amplitude = 0.30f;
        break;
    case VoiceSoundCueError:
        tones = @[ @[ @330.0, @0.08 ], @[ @220.0, @0.10 ] ];
        amplitude = 0.38f;
        break;
    }

    NSUInteger leadIn = (NSUInteger)(0.012 * kHIMSoundSampleRate);
    NSUInteger tailOut = (NSUInteger)(0.03 * kHIMSoundSampleRate);
    NSUInteger totalFrames = leadIn + tailOut;
    for (NSArray<NSNumber *> *tone in tones) {
        totalFrames += (NSUInteger)(tone[1].doubleValue * kHIMSoundSampleRate);
    }

    NSMutableData *pcm = [NSMutableData dataWithLength:totalFrames * sizeof(int16_t)];
    int16_t *out = (int16_t *)pcm.mutableBytes;
    NSUInteger offset = leadIn;
    for (NSArray<NSNumber *> *tone in tones) {
        double freq = tone[0].doubleValue;
        double duration = tone[1].doubleValue;
        NSUInteger frames = (NSUInteger)(duration * kHIMSoundSampleRate);
        for (NSUInteger i = 0; i < frames; i++) {
            double t = (double)i / kHIMSoundSampleRate;
            double env = sin(M_PI * t / duration);
            env *= env; // squared-sine envelope: zero value and slope at both ends, click-free
            double sample = sin(2.0 * M_PI * freq * t) * env * amplitude;
            out[offset + i] = (int16_t)(sample * 32767.0);
        }
        offset += frames;
    }

    uint32_t dataBytes = (uint32_t)pcm.length;
    NSMutableData *wav = [NSMutableData dataWithCapacity:44 + pcm.length];
    [wav appendBytes:"RIFF" length:4];
    HIMAppendUInt32LE(wav, 36 + dataBytes);
    [wav appendBytes:"WAVE" length:4];
    [wav appendBytes:"fmt " length:4];
    HIMAppendUInt32LE(wav, 16);
    HIMAppendUInt16LE(wav, 1); // PCM
    HIMAppendUInt16LE(wav, 1); // mono
    HIMAppendUInt32LE(wav, (uint32_t)kHIMSoundSampleRate);
    HIMAppendUInt32LE(wav, (uint32_t)kHIMSoundSampleRate * 2);
    HIMAppendUInt16LE(wav, 2);
    HIMAppendUInt16LE(wav, 16);
    [wav appendBytes:"data" length:4];
    HIMAppendUInt32LE(wav, dataBytes);
    [wav appendData:pcm];
    return wav;
}

- (void)warmUp {
    if (NSClassFromString(@"XCTestCase") != nil) {
        return; // keep unit tests headless: never open audio hardware
    }
    dispatch_async(_queue, ^{
        [self playerForCue:VoiceSoundCueStart];
        [self playerForCue:VoiceSoundCueStop];
        [self playerForCue:VoiceSoundCueError];
    });
}

- (BOOL)soundEnabled {
    id value = [_defaults objectForKey:HIMPreferenceVoiceSoundEnabled];
    return value ? [value boolValue] : YES;
}

- (void)playStart {
    [self playCue:VoiceSoundCueStart];
}

- (void)playStop {
    [self playCue:VoiceSoundCueStop];
}

- (void)playError {
    [self playCue:VoiceSoundCueError];
}

- (void)playCue:(VoiceSoundCue)cue {
    if (![self soundEnabled]) {
        return;
    }
    dispatch_async(_queue, ^{
        for (NSNumber *key in self->_players) {
            AVAudioPlayer *other = self->_players[key];
            if (key.integerValue != (NSInteger)cue && other.isPlaying) {
                [other stop];
            }
        }
        AVAudioPlayer *player = [self playerForCue:cue];
        player.volume = 1.0;
        player.currentTime = 0;
        [player prepareToPlay];
        if (![player play]) {
            [self->_players removeObjectForKey:@(cue)];
            AVAudioPlayer *rebuilt = [self playerForCue:cue];
            rebuilt.volume = 1.0;
            [rebuilt prepareToPlay];
            [rebuilt play];
        }
    });
}

// Must run on _queue. Players are cached after first warmUp; subsequent plays only reset currentTime.
- (AVAudioPlayer *)playerForCue:(VoiceSoundCue)cue {
    NSNumber *key = @(cue);
    AVAudioPlayer *player = _players[key];
    if (player) {
        return player;
    }
    player = [[AVAudioPlayer alloc] initWithData:_wavData[key] error:nil];
    [player prepareToPlay];
    if (player) {
        _players[key] = player;
    }
    return player;
}

@end
