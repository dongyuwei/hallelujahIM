#import "MarkedTextState.h"

@implementation MarkedTextState {
    __weak id _client;
    NSAttributedString *_attributedString;
    NSRange _selectionRange;
}

- (BOOL)isCurrentForString:(NSString *)string selectionRange:(NSRange)selectionRange client:(id)client {
    if (client == nil || client != _client || !NSEqualRanges(_selectionRange, selectionRange)) {
        return NO;
    }
    return [_attributedString.string isEqualToString:string] && _attributedString.length == string.length;
}

- (void)recordString:(NSString *)string selectionRange:(NSRange)selectionRange client:(id)client {
    [self recordAttributedString:[[NSAttributedString alloc] initWithString:string] selectionRange:selectionRange client:client];
}

- (BOOL)isCurrentForAttributedString:(NSAttributedString *)attrString selectionRange:(NSRange)selectionRange client:(id)client {
    return client != nil && client == _client && NSEqualRanges(_selectionRange, selectionRange) &&
           [_attributedString isEqualToAttributedString:attrString];
}

- (void)recordAttributedString:(NSAttributedString *)attrString selectionRange:(NSRange)selectionRange client:(id)client {
    _client = client;
    _attributedString = [attrString copy];
    _selectionRange = selectionRange;
}

- (void)forget {
    _client = nil;
    _attributedString = nil;
    _selectionRange = NSMakeRange(NSNotFound, 0);
}

@end
