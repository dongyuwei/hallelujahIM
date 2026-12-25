#import <Foundation/Foundation.h>

@class RimeEngine;

@interface RimeTestSupport : NSObject

+ (RimeEngine *)sharedEngine;
+ (NSString *)sharedDataDir;

@end
