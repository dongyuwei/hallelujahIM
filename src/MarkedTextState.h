#import <Foundation/Foundation.h>

// Remembers the marked text last handed to a client, so an identical update can
// be skipped. Pure logic; the record must be forgotten after commit, cancel,
// reset or client switch.
@interface MarkedTextState : NSObject

// String-only comparison (attributes are not considered).
- (BOOL)isCurrentForString:(NSString *)string selectionRange:(NSRange)selectionRange client:(id)client;
- (void)recordString:(NSString *)string selectionRange:(NSRange)selectionRange client:(id)client;

// Full attributed-string comparison, for preedit where converted ranges change.
- (BOOL)isCurrentForAttributedString:(NSAttributedString *)attrString selectionRange:(NSRange)selectionRange client:(id)client;
- (void)recordAttributedString:(NSAttributedString *)attrString selectionRange:(NSRange)selectionRange client:(id)client;

- (void)forget;

@end
