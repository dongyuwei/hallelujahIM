#import "RimeTestSupport.h"

#import "RimeEngine.h"
#import <XCTest/XCTest.h>

@implementation RimeTestSupport

+ (NSString *)sharedDataDir {
    NSString *path = [[NSBundle bundleForClass:[self class]] pathForResource:@"rime-data" ofType:nil];
    if (!path) {
        path = [[[NSBundle mainBundle] sharedSupportPath] stringByAppendingPathComponent:@"rime-data"];
    }
    if (![[NSFileManager defaultManager] fileExistsAtPath:path]) {
        path = [[NSFileManager defaultManager].currentDirectoryPath stringByAppendingPathComponent:@"rime-data"];
    }
    return path;
}

+ (RimeEngine *)sharedEngine {
    static RimeEngine *engine;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        NSString *sharedDataDir = [self sharedDataDir];
        XCTAssertTrue([[NSFileManager defaultManager] fileExistsAtPath:sharedDataDir], @"rime-data must exist for Rime tests");
        NSString *uuid = [NSUUID UUID].UUIDString;
        NSString *userDataDir =
            [NSTemporaryDirectory() stringByAppendingPathComponent:[@"hallelujah-rime-tests-" stringByAppendingString:uuid]];
        engine = [[RimeEngine alloc] init];
        [engine startWithSharedDataDir:sharedDataDir userDataDir:userDataDir];
        [engine warmUpSession];

        // A failed deployment used to leave tests green by running on stale or
        // production dictionaries; require compiled artifacts up front.
        NSString *buildDir = [userDataDir stringByAppendingPathComponent:@"build"];
        NSFileManager *fm = [NSFileManager defaultManager];
        XCTAssertTrue([fm fileExistsAtPath:[buildDir stringByAppendingPathComponent:@"luna_pinyin.extended.table.bin"]],
                      @"luna_pinyin.extended table must be compiled in isolated test directory");
        XCTAssertTrue([fm fileExistsAtPath:[buildDir stringByAppendingPathComponent:@"luna_pinyin.extended.prism.bin"]],
                      @"luna_pinyin.extended prism must be compiled in isolated test directory");
    });
    return engine;
}

@end
