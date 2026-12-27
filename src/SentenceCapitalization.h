#import <Foundation/Foundation.h>

@protocol HIMSentenceContextClient <NSObject>
- (NSRange)selectedRange;
- (NSAttributedString *)attributedSubstringFromRange:(NSRange)range;
@end

static inline BOOL HIMShouldCapitalizeAtContext(NSString *context, BOOL includesStart) {
    if (!context)
        return NO;
    NSInteger i = (NSInteger)context.length - 1;
    BOOL hasSpace = NO;
    NSCharacterSet *spaces = [NSCharacterSet whitespaceCharacterSet];
    NSCharacterSet *newlines = [NSCharacterSet newlineCharacterSet];
    NSCharacterSet *opening = [NSCharacterSet characterSetWithCharactersInString:@"\"‘“("];
    NSCharacterSet *closing = [NSCharacterSet characterSetWithCharactersInString:@"\"’”)"];
    while (i >= 0) {
        unichar c = [context characterAtIndex:(NSUInteger)i];
        if ([newlines characterIsMember:c])
            return YES;
        if ([spaces characterIsMember:c]) {
            hasSpace = YES;
            i--;
        } else if ([opening characterIsMember:c]) {
            i--;
        } else {
            break;
        }
    }
    if (i < 0)
        return includesStart;
    while (i >= 0 && [closing characterIsMember:[context characterAtIndex:(NSUInteger)i]])
        i--;
    if (i < 0 || !hasSpace)
        return NO;
    unichar c = [context characterAtIndex:(NSUInteger)i];
    if (c == '!' || c == '?')
        return YES;
    if (c != '.')
        return NO;

    // Avoid the most common abbreviations and initialisms.
    NSInteger end = i;
    while (i > 0 && ![[NSCharacterSet whitespaceAndNewlineCharacterSet] characterIsMember:[context characterAtIndex:(NSUInteger)(i - 1)]])
        i--;
    NSString *token = [[context substringWithRange:NSMakeRange((NSUInteger)i, (NSUInteger)(end - i))] lowercaseString];
    if (token.length == 1 || [token containsString:@"."])
        return NO;
    if ([@[ @"mr", @"mrs", @"ms", @"dr", @"prof", @"sr", @"jr", @"vs", @"etc" ] containsObject:token])
        return NO;
    return YES;
}

static inline BOOL HIMShouldCapitalizeClient(id client) {
    if (![client respondsToSelector:@selector(selectedRange)] || ![client respondsToSelector:@selector(attributedSubstringFromRange:)])
        return NO;
    @try {
        id<HIMSentenceContextClient> textClient = client;
        NSRange selection = [textClient selectedRange];
        if (selection.location == NSNotFound || selection.length == NSNotFound)
            return NO;
        if (selection.location == 0)
            return YES;
        NSUInteger count = MIN(selection.location, 32);
        NSAttributedString *before = [textClient attributedSubstringFromRange:NSMakeRange(selection.location - count, count)];
        if (![before isKindOfClass:[NSAttributedString class]] || before.length != count)
            return NO;
        return HIMShouldCapitalizeAtContext(before.string, selection.location == count);
    } @catch (__unused NSException *exception) {
        return NO;
    }
}

static inline NSString *HIMUppercaseInitial(NSString *text) {
    if (!text.length)
        return text;
    unichar first = [text characterAtIndex:0];
    if (first < 'a' || first > 'z')
        return text;
    return [[[text substringToIndex:1] uppercaseString] stringByAppendingString:[text substringFromIndex:1]];
}
