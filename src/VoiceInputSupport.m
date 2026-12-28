#import "VoiceInputSupport.h"

#import "VoiceLanguageCatalog.h"

NSString *const HIMVoiceLanguageZhHans = @"zh-Hans";
NSString *const HIMVoiceLanguageZhHant = @"zh-Hant";
NSString *const HIMVoiceLanguageEnglish = @"en";

static BOOL HIMIsWideScriptChar(unichar c) {
    return (c >= 0x2e80 && c <= 0x9fff) || (c >= 0xf900 && c <= 0xfaff) || (c >= 0x3040 && c <= 0x30ff) || (c >= 0xac00 && c <= 0xd7a3);
}

static BOOL HIMIsFullwidthPunct(unichar c) { return (c >= 0x3000 && c <= 0x303f) || (c >= 0xff00 && c <= 0xff65); }

static NSCharacterSet *HIMNoSpaceBeforeSet(void) {
    static NSCharacterSet *set;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        set = [NSCharacterSet characterSetWithCharactersInString:@".!,?;:%)]}'\"、。，！？；：）】》」』”’…"];
    });
    return set;
}

static NSCharacterSet *HIMNoSpaceAfterSet(void) {
    static NSCharacterSet *set;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        set = [NSCharacterSet characterSetWithCharactersInString:@"([{'\"〈《「『（【｛“‘"];
    });
    return set;
}

static BOOL HIMNeedsSpaceBetweenTailHead(unichar tail, unichar head) {
    NSCharacterSet *ws = [NSCharacterSet whitespaceAndNewlineCharacterSet];
    if ([ws characterIsMember:tail] || [ws characterIsMember:head]) {
        return NO;
    }
    if ([HIMNoSpaceBeforeSet() characterIsMember:head] || [HIMNoSpaceAfterSet() characterIsMember:tail]) {
        return NO;
    }
    if (HIMIsFullwidthPunct(tail) || HIMIsFullwidthPunct(head)) {
        return NO;
    }
    if (HIMIsWideScriptChar(tail) && HIMIsWideScriptChar(head)) {
        return NO;
    }
    return YES;
}

static NSString *HIMConcatPiece(NSString *acc, NSString *piece, BOOL joinFlag) {
    if (piece.length == 0 || [piece isEqualToString:@"\n"] || [piece isEqualToString:@"\n\n"]) {
        return acc;
    }
    if (acc.length == 0 || joinFlag) {
        return [acc stringByAppendingString:piece];
    }
    unichar tail = [acc characterAtIndex:acc.length - 1];
    unichar head = [piece characterAtIndex:0];
    if (HIMNeedsSpaceBetweenTailHead(tail, head)) {
        return [acc stringByAppendingFormat:@" %@", piece];
    }
    return [acc stringByAppendingString:piece];
}

NSString *HIMCanonicalVoiceLanguage(NSString *language) {
    if ([language isEqualToString:HIMVoiceAutoLanguage]) {
        return HIMVoiceAutoLanguage;
    }
    if ([VoiceLanguageCatalog modelFileForLanguageCode:language].length > 0) {
        return language;
    }
    return HIMVoiceLanguageEnglish;
}

NSString *HIMVoiceModelFileNameForLanguage(NSString *language) {
    NSString *file = [VoiceLanguageCatalog modelFileForLanguageCode:HIMCanonicalVoiceLanguage(language)];
    return file ?: @"zh.tzf";
}

NSString *HIMJoinVoiceWords(NSArray<NSDictionary *> *words) { return HIMJoinVoiceWordsContinuing(words, @""); }

NSString *HIMJoinVoiceWordsContinuing(NSArray<NSDictionary *> *words, NSString *previousTail) {
    NSString *acc = previousTail ?: @"";
    NSUInteger baseLength = acc.length;
    for (NSDictionary *word in words) {
        NSString *text = [word[@"text"] isKindOfClass:[NSString class]] ? word[@"text"] : nil;
        if (text.length == 0) {
            continue;
        }
        acc = HIMConcatPiece(acc, text, [word[@"join"] boolValue]);
    }
    if (acc.length <= baseLength) {
        return @"";
    }
    return [acc substringFromIndex:baseLength];
}

NSString *HIMJoinVoiceTexts(NSString *left, NSString *right) { return HIMConcatPiece(left ?: @"", right ?: @"", NO); }
