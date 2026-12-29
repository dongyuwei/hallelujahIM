#import <Foundation/Foundation.h>

@protocol HIMSentenceContextClient <NSObject>
- (NSRange)selectedRange;
- (NSAttributedString *)attributedSubstringFromRange:(NSRange)range;
@end

static inline BOOL HIMShouldCapitalizeAtContext(NSString *context, BOOL includesStart) {
    if (!context)
        return NO;
    NSUInteger i = context.length;
    BOOL hasSpace = NO;
    BOOL hasClosingDelimiter = NO;
    NSCharacterSet *spaces = [NSCharacterSet whitespaceCharacterSet];
    NSCharacterSet *newlines = [NSCharacterSet newlineCharacterSet];
    NSCharacterSet *opening = [NSCharacterSet characterSetWithCharactersInString:@"\"'‘“([{"];
    NSCharacterSet *closing = [NSCharacterSet characterSetWithCharactersInString:@"’”)]}"];
    while (i > 0) {
        unichar c = [context characterAtIndex:i - 1];
        if ([newlines characterIsMember:c])
            return YES;
        if ([spaces characterIsMember:c])
            hasSpace = YES;
        else if ([closing characterIsMember:c])
            hasClosingDelimiter = YES;
        else if (![opening characterIsMember:c])
            break;
        i--;
    }
    if (i == 0)
        return includesStart && !hasClosingDelimiter;
    if (!hasSpace)
        return NO;
    unichar c = [context characterAtIndex:--i];
    if (c == '!' || c == '?')
        return YES;
    if (c != '.')
        return NO;

    // Keep internal dots in initialisms, but exclude surrounding punctuation.
    NSUInteger end = i;
    NSCharacterSet *letters = [NSCharacterSet letterCharacterSet];
    while (i > 0) {
        unichar ch = [context characterAtIndex:i - 1];
        BOOL internalDot = ch == '.' && i < end && i > 1 && [letters characterIsMember:[context characterAtIndex:i - 2]];
        if (![letters characterIsMember:ch] && !internalDot)
            break;
        i--;
    }
    NSString *token = [[context substringWithRange:NSMakeRange(i, end - i)] lowercaseString];
    if (token.length == 1 || [token containsString:@"."])
        return NO;
    if ([@[ @"mr", @"mrs", @"ms", @"dr", @"prof", @"sr", @"jr", @"vs", @"etc" ] containsObject:token])
        return NO;
    return YES;
}

static inline BOOL HIMShouldCapitalizeClient(id client) {
    @try {
        if (![client respondsToSelector:@selector(selectedRange)] || ![client respondsToSelector:@selector(attributedSubstringFromRange:)])
            return NO;
        id<HIMSentenceContextClient> textClient = client;
        NSRange selection = [textClient selectedRange];
        if (selection.location == NSNotFound || selection.length != 0)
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
