#import "VoiceLanguageCatalog.h"

NSString *const HIMVoiceAutoLanguage = @"auto";
NSString *const HIMVoiceLIDModelFileName = @"tinylid.bin";

static NSArray<NSDictionary *> *HIMGeneratedLanguages(void) {
    static NSArray<NSDictionary *> *list;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        list = @[
            @{
                @"code" : @"af",
                @"name" : @"Afrikaans",
                @"modelFile" : @"nl-sv-no-da-is-af.tzf",
                @"modelGroup" : @"Dutch, Swedish, Norwegian, Danish, Icelandic, Afrikaans",
                @"size" : @(42774575)
            },
            @{
                @"code" : @"sq",
                @"name" : @"Albanian",
                @"modelFile" : @"ro-sq.tzf",
                @"modelGroup" : @"Romanian, Albanian",
                @"size" : @(41175750)
            },
            @{@"code" : @"am",
              @"name" : @"Amharic",
              @"modelFile" : @"am.tzf",
              @"modelGroup" : @"Amharic",
              @"size" : @(41182851)},
            @{
                @"code" : @"ar",
                @"name" : @"Arabic",
                @"modelFile" : @"ar.tzf",
                @"modelGroup" : @"Arabic (standard + 11 dialects)",
                @"size" : @(47732701)
            },
            @{
                @"code" : @"ar-DZ",
                @"name" : @"Arabic (Algeria)",
                @"modelFile" : @"ar.tzf",
                @"modelGroup" : @"Arabic (standard + 11 dialects)",
                @"size" : @(47732701)
            },
            @{
                @"code" : @"ar-EG",
                @"name" : @"Arabic (Egypt)",
                @"modelFile" : @"ar.tzf",
                @"modelGroup" : @"Arabic (standard + 11 dialects)",
                @"size" : @(47732701)
            },
            @{
                @"code" : @"ar-Gulf",
                @"name" : @"Arabic (Gulf)",
                @"modelFile" : @"ar.tzf",
                @"modelGroup" : @"Arabic (standard + 11 dialects)",
                @"size" : @(47732701)
            },
            @{
                @"code" : @"ar-IQ",
                @"name" : @"Arabic (Iraq)",
                @"modelFile" : @"ar.tzf",
                @"modelGroup" : @"Arabic (standard + 11 dialects)",
                @"size" : @(47732701)
            },
            @{
                @"code" : @"ar-Levantine",
                @"name" : @"Arabic (Levantine)",
                @"modelFile" : @"ar.tzf",
                @"modelGroup" : @"Arabic (standard + 11 dialects)",
                @"size" : @(47732701)
            },
            @{
                @"code" : @"ar-LY",
                @"name" : @"Arabic (Libya)",
                @"modelFile" : @"ar.tzf",
                @"modelGroup" : @"Arabic (standard + 11 dialects)",
                @"size" : @(47732701)
            },
            @{
                @"code" : @"ar-MR",
                @"name" : @"Arabic (Mauritania)",
                @"modelFile" : @"ar.tzf",
                @"modelGroup" : @"Arabic (standard + 11 dialects)",
                @"size" : @(47732701)
            },
            @{
                @"code" : @"ar-MA",
                @"name" : @"Arabic (Morocco)",
                @"modelFile" : @"ar.tzf",
                @"modelGroup" : @"Arabic (standard + 11 dialects)",
                @"size" : @(47732701)
            },
            @{
                @"code" : @"ar-SD",
                @"name" : @"Arabic (Sudan)",
                @"modelFile" : @"ar.tzf",
                @"modelGroup" : @"Arabic (standard + 11 dialects)",
                @"size" : @(47732701)
            },
            @{
                @"code" : @"ar-TN",
                @"name" : @"Arabic (Tunisia)",
                @"modelFile" : @"ar.tzf",
                @"modelGroup" : @"Arabic (standard + 11 dialects)",
                @"size" : @(47732701)
            },
            @{
                @"code" : @"ar-YE",
                @"name" : @"Arabic (Yemen)",
                @"modelFile" : @"ar.tzf",
                @"modelGroup" : @"Arabic (standard + 11 dialects)",
                @"size" : @(47732701)
            },
            @{
                @"code" : @"hy",
                @"name" : @"Armenian",
                @"modelFile" : @"ka-hy.tzf",
                @"modelGroup" : @"Georgian, Armenian",
                @"size" : @(41183471)
            },
            @{
                @"code" : @"as",
                @"name" : @"Assamese",
                @"modelFile" : @"gu-bn-pa-si-or-as.tzf",
                @"modelGroup" : @"Gujarati, Bengali, Punjabi, Sinhala, Odia, Assamese",
                @"size" : @(42788832)
            },
            @{
                @"code" : @"az",
                @"name" : @"Azerbaijani",
                @"modelFile" : @"tr-az.tzf",
                @"modelGroup" : @"Turkish, Azerbaijani",
                @"size" : @(37020527)
            },
            @{@"code" : @"ba",
              @"name" : @"Bashkir",
              @"modelFile" : @"tt-ba.tzf",
              @"modelGroup" : @"Tatar, Bashkir",
              @"size" : @(42248672)},
            @{@"code" : @"be",
              @"name" : @"Belarusian",
              @"modelFile" : @"be.tzf",
              @"modelGroup" : @"Belarusian",
              @"size" : @(41182431)},
            @{
                @"code" : @"bn",
                @"name" : @"Bengali",
                @"modelFile" : @"gu-bn-pa-si-or-as.tzf",
                @"modelGroup" : @"Gujarati, Bengali, Punjabi, Sinhala, Odia, Assamese",
                @"size" : @(42788832)
            },
            @{
                @"code" : @"bs",
                @"name" : @"Bosnian",
                @"modelFile" : @"bg-sr-hr-bs-sl-mk.tzf",
                @"modelGroup" : @"Bulgarian, Serbian, Croatian, Bosnian, Slovenian, Macedonian",
                @"size" : @(41178617)
            },
            @{
                @"code" : @"bg",
                @"name" : @"Bulgarian",
                @"modelFile" : @"bg-sr-hr-bs-sl-mk.tzf",
                @"modelGroup" : @"Bulgarian, Serbian, Croatian, Bosnian, Slovenian, Macedonian",
                @"size" : @(41178617)
            },
            @{@"code" : @"my",
              @"name" : @"Burmese",
              @"modelFile" : @"my.tzf",
              @"modelGroup" : @"Burmese",
              @"size" : @(40117529)},
            @{@"code" : @"yue",
              @"name" : @"Cantonese",
              @"modelFile" : @"yue.tzf",
              @"modelGroup" : @"Cantonese",
              @"size" : @(44359429)},
            @{
                @"code" : @"zh-Hans",
                @"name" : @"Chinese (Simplified)",
                @"modelFile" : @"zh.tzf",
                @"modelGroup" : @"Chinese (Simplified, Traditional)",
                @"size" : @(49852403)
            },
            @{
                @"code" : @"zh-Hant",
                @"name" : @"Chinese (Traditional)",
                @"modelFile" : @"zh.tzf",
                @"modelGroup" : @"Chinese (Simplified, Traditional)",
                @"size" : @(49852403)
            },
            @{
                @"code" : @"hr",
                @"name" : @"Croatian",
                @"modelFile" : @"bg-sr-hr-bs-sl-mk.tzf",
                @"modelGroup" : @"Bulgarian, Serbian, Croatian, Bosnian, Slovenian, Macedonian",
                @"size" : @(41178617)
            },
            @{
                @"code" : @"cs",
                @"name" : @"Czech",
                @"modelFile" : @"pl-cs-sk.tzf",
                @"modelGroup" : @"Polish, Czech, Slovak",
                @"size" : @(39697123)
            },
            @{
                @"code" : @"da",
                @"name" : @"Danish",
                @"modelFile" : @"nl-sv-no-da-is-af.tzf",
                @"modelGroup" : @"Dutch, Swedish, Norwegian, Danish, Icelandic, Afrikaans",
                @"size" : @(42774575)
            },
            @{
                @"code" : @"nl",
                @"name" : @"Dutch",
                @"modelFile" : @"nl-sv-no-da-is-af.tzf",
                @"modelGroup" : @"Dutch, Swedish, Norwegian, Danish, Icelandic, Afrikaans",
                @"size" : @(42774575)
            },
            @{
                @"code" : @"en",
                @"name" : @"English",
                @"modelFile" : @"en-es-it-pt.tzf",
                @"modelGroup" : @"Spanish, Italian, Portuguese",
                @"size" : @(36923569)
            },
            @{
                @"code" : @"et",
                @"name" : @"Estonian",
                @"modelFile" : @"hu-fi-et.tzf",
                @"modelGroup" : @"Hungarian, Finnish, Estonian",
                @"size" : @(42240304)
            },
            @{
                @"code" : @"fi",
                @"name" : @"Finnish",
                @"modelFile" : @"hu-fi-et.tzf",
                @"modelGroup" : @"Hungarian, Finnish, Estonian",
                @"size" : @(42240304)
            },
            @{@"code" : @"fr",
              @"name" : @"French",
              @"modelFile" : @"fr-de.tzf",
              @"modelGroup" : @"French, German",
              @"size" : @(37013290)},
            @{
                @"code" : @"ka",
                @"name" : @"Georgian",
                @"modelFile" : @"ka-hy.tzf",
                @"modelGroup" : @"Georgian, Armenian",
                @"size" : @(41183471)
            },
            @{@"code" : @"de",
              @"name" : @"German",
              @"modelFile" : @"fr-de.tzf",
              @"modelGroup" : @"French, German",
              @"size" : @(37013290)},
            @{@"code" : @"el",
              @"name" : @"Greek",
              @"modelFile" : @"el.tzf",
              @"modelGroup" : @"Greek",
              @"size" : @(40113843)},
            @{
                @"code" : @"gu",
                @"name" : @"Gujarati",
                @"modelFile" : @"gu-bn-pa-si-or-as.tzf",
                @"modelGroup" : @"Gujarati, Bengali, Punjabi, Sinhala, Odia, Assamese",
                @"size" : @(42788832)
            },
            @{@"code" : @"he",
              @"name" : @"Hebrew",
              @"modelFile" : @"he.tzf",
              @"modelGroup" : @"Hebrew",
              @"size" : @(42249722)},
            @{
                @"code" : @"hi",
                @"name" : @"Hindi",
                @"modelFile" : @"hi-mr-ur.tzf",
                @"modelGroup" : @"Hindi, Marathi, Urdu",
                @"size" : @(42916681)
            },
            @{
                @"code" : @"hi-Deva",
                @"name" : @"Hindi (Devanagari)",
                @"modelFile" : @"hi-mr-ur.tzf",
                @"modelGroup" : @"Hindi, Marathi, Urdu",
                @"size" : @(42916681)
            },
            @{
                @"code" : @"hu",
                @"name" : @"Hungarian",
                @"modelFile" : @"hu-fi-et.tzf",
                @"modelGroup" : @"Hungarian, Finnish, Estonian",
                @"size" : @(42240304)
            },
            @{
                @"code" : @"is",
                @"name" : @"Icelandic",
                @"modelFile" : @"nl-sv-no-da-is-af.tzf",
                @"modelGroup" : @"Dutch, Swedish, Norwegian, Danish, Icelandic, Afrikaans",
                @"size" : @(42774575)
            },
            @{
                @"code" : @"id",
                @"name" : @"Indonesian",
                @"modelFile" : @"id-ms.tzf",
                @"modelGroup" : @"Indonesian, Malay",
                @"size" : @(37020915)
            },
            @{
                @"code" : @"it",
                @"name" : @"Italian",
                @"modelFile" : @"en-es-it-pt.tzf",
                @"modelGroup" : @"Spanish, Italian, Portuguese",
                @"size" : @(36923569)
            },
            @{
                @"code" : @"ja",
                @"name" : @"Japanese",
                @"modelFile" : @"ja.tzf",
                @"modelGroup" : @"Japanese (Standard, Hiragana, Katakana)",
                @"size" : @(43302166)
            },
            @{
                @"code" : @"ja-Hira",
                @"name" : @"Japanese (Hiragana)",
                @"modelFile" : @"ja.tzf",
                @"modelGroup" : @"Japanese (Standard, Hiragana, Katakana)",
                @"size" : @(43302166)
            },
            @{
                @"code" : @"ja-Kana",
                @"name" : @"Japanese (Katakana)",
                @"modelFile" : @"ja.tzf",
                @"modelGroup" : @"Japanese (Standard, Hiragana, Katakana)",
                @"size" : @(43302166)
            },
            @{
                @"code" : @"kn",
                @"name" : @"Kannada",
                @"modelFile" : @"ta-te-kn-ml.tzf",
                @"modelGroup" : @"Tamil, Telugu, Kannada, Malayalam",
                @"size" : @(43324246)
            },
            @{@"code" : @"kk",
              @"name" : @"Kazakh",
              @"modelFile" : @"kk-ky.tzf",
              @"modelGroup" : @"Kazakh, Kyrgyz",
              @"size" : @(42249763)},
            @{@"code" : @"km",
              @"name" : @"Khmer",
              @"modelFile" : @"en-km.tzf",
              @"modelGroup" : @"Khmer",
              @"size" : @(34618350)},
            @{@"code" : @"ko",
              @"name" : @"Korean",
              @"modelFile" : @"ko.tzf",
              @"modelGroup" : @"Korean",
              @"size" : @(42241406)},
            @{
                @"code" : @"ku-Kurmanji",
                @"name" : @"Kurdish (Kurmanji)",
                @"modelFile" : @"ku.tzf",
                @"modelGroup" : @"Kurdish (Kurmanji, Sorani)",
                @"size" : @(41178347)
            },
            @{
                @"code" : @"ku-Sorani",
                @"name" : @"Kurdish (Sorani)",
                @"modelFile" : @"ku.tzf",
                @"modelGroup" : @"Kurdish (Kurmanji, Sorani)",
                @"size" : @(41178347)
            },
            @{@"code" : @"ky",
              @"name" : @"Kyrgyz",
              @"modelFile" : @"kk-ky.tzf",
              @"modelGroup" : @"Kazakh, Kyrgyz",
              @"size" : @(42249763)},
            @{@"code" : @"lo",
              @"name" : @"Lao",
              @"modelFile" : @"th-lo.tzf",
              @"modelGroup" : @"Thai, Lao",
              @"size" : @(41183271)},
            @{
                @"code" : @"lv",
                @"name" : @"Latvian",
                @"modelFile" : @"lt-lv.tzf",
                @"modelGroup" : @"Lithuanian, Latvian",
                @"size" : @(41175992)
            },
            @{
                @"code" : @"lt",
                @"name" : @"Lithuanian",
                @"modelFile" : @"lt-lv.tzf",
                @"modelGroup" : @"Lithuanian, Latvian",
                @"size" : @(41175992)
            },
            @{
                @"code" : @"mk",
                @"name" : @"Macedonian",
                @"modelFile" : @"bg-sr-hr-bs-sl-mk.tzf",
                @"modelGroup" : @"Bulgarian, Serbian, Croatian, Bosnian, Slovenian, Macedonian",
                @"size" : @(41178617)
            },
            @{
                @"code" : @"ms",
                @"name" : @"Malay",
                @"modelFile" : @"id-ms.tzf",
                @"modelGroup" : @"Indonesian, Malay",
                @"size" : @(37020915)
            },
            @{
                @"code" : @"ml",
                @"name" : @"Malayalam",
                @"modelFile" : @"ta-te-kn-ml.tzf",
                @"modelGroup" : @"Tamil, Telugu, Kannada, Malayalam",
                @"size" : @(43324246)
            },
            @{
                @"code" : @"mr",
                @"name" : @"Marathi",
                @"modelFile" : @"hi-mr-ur.tzf",
                @"modelGroup" : @"Hindi, Marathi, Urdu",
                @"size" : @(42916681)
            },
            @{
                @"code" : @"mr-Deva",
                @"name" : @"Marathi (Devanagari)",
                @"modelFile" : @"hi-mr-ur.tzf",
                @"modelGroup" : @"Hindi, Marathi, Urdu",
                @"size" : @(42916681)
            },
            @{@"code" : @"mn",
              @"name" : @"Mongolian",
              @"modelFile" : @"mn.tzf",
              @"modelGroup" : @"Mongolian",
              @"size" : @(41184009)},
            @{
                @"code" : @"no-Bokmål",
                @"name" : @"Norwegian (Bokmål)",
                @"modelFile" : @"nl-sv-no-da-is-af.tzf",
                @"modelGroup" : @"Dutch, Swedish, Norwegian, Danish, Icelandic, Afrikaans",
                @"size" : @(42774575)
            },
            @{
                @"code" : @"no-Nynorsk",
                @"name" : @"Norwegian (Nynorsk)",
                @"modelFile" : @"nl-sv-no-da-is-af.tzf",
                @"modelGroup" : @"Dutch, Swedish, Norwegian, Danish, Icelandic, Afrikaans",
                @"size" : @(42774575)
            },
            @{
                @"code" : @"or",
                @"name" : @"Odia",
                @"modelFile" : @"gu-bn-pa-si-or-as.tzf",
                @"modelGroup" : @"Gujarati, Bengali, Punjabi, Sinhala, Odia, Assamese",
                @"size" : @(42788832)
            },
            @{@"code" : @"fa",
              @"name" : @"Persian",
              @"modelFile" : @"fa.tzf",
              @"modelGroup" : @"Persian",
              @"size" : @(40114515)},
            @{
                @"code" : @"pl",
                @"name" : @"Polish",
                @"modelFile" : @"pl-cs-sk.tzf",
                @"modelGroup" : @"Polish, Czech, Slovak",
                @"size" : @(39697123)
            },
            @{
                @"code" : @"pt",
                @"name" : @"Portuguese",
                @"modelFile" : @"en-es-it-pt.tzf",
                @"modelGroup" : @"Spanish, Italian, Portuguese",
                @"size" : @(36923569)
            },
            @{
                @"code" : @"pa",
                @"name" : @"Punjabi",
                @"modelFile" : @"gu-bn-pa-si-or-as.tzf",
                @"modelGroup" : @"Gujarati, Bengali, Punjabi, Sinhala, Odia, Assamese",
                @"size" : @(42788832)
            },
            @{
                @"code" : @"ro",
                @"name" : @"Romanian",
                @"modelFile" : @"ro-sq.tzf",
                @"modelGroup" : @"Romanian, Albanian",
                @"size" : @(41175750)
            },
            @{
                @"code" : @"ru",
                @"name" : @"Russian",
                @"modelFile" : @"en-ru-uk.tzf",
                @"modelGroup" : @"English, Russian, Ukrainian",
                @"size" : @(38257705)
            },
            @{
                @"code" : @"sr",
                @"name" : @"Serbian",
                @"modelFile" : @"bg-sr-hr-bs-sl-mk.tzf",
                @"modelGroup" : @"Bulgarian, Serbian, Croatian, Bosnian, Slovenian, Macedonian",
                @"size" : @(41178617)
            },
            @{
                @"code" : @"sr_latn",
                @"name" : @"Serbian (Latin)",
                @"modelFile" : @"bg-sr-hr-bs-sl-mk.tzf",
                @"modelGroup" : @"Bulgarian, Serbian, Croatian, Bosnian, Slovenian, Macedonian",
                @"size" : @(41178617)
            },
            @{
                @"code" : @"si",
                @"name" : @"Sinhala",
                @"modelFile" : @"gu-bn-pa-si-or-as.tzf",
                @"modelGroup" : @"Gujarati, Bengali, Punjabi, Sinhala, Odia, Assamese",
                @"size" : @(42788832)
            },
            @{
                @"code" : @"sk",
                @"name" : @"Slovak",
                @"modelFile" : @"pl-cs-sk.tzf",
                @"modelGroup" : @"Polish, Czech, Slovak",
                @"size" : @(39697123)
            },
            @{
                @"code" : @"sl",
                @"name" : @"Slovenian",
                @"modelFile" : @"bg-sr-hr-bs-sl-mk.tzf",
                @"modelGroup" : @"Bulgarian, Serbian, Croatian, Bosnian, Slovenian, Macedonian",
                @"size" : @(41178617)
            },
            @{
                @"code" : @"es",
                @"name" : @"Spanish",
                @"modelFile" : @"en-es-it-pt.tzf",
                @"modelGroup" : @"Spanish, Italian, Portuguese",
                @"size" : @(36923569)
            },
            @{
                @"code" : @"sv",
                @"name" : @"Swedish",
                @"modelFile" : @"nl-sv-no-da-is-af.tzf",
                @"modelGroup" : @"Dutch, Swedish, Norwegian, Danish, Icelandic, Afrikaans",
                @"size" : @(42774575)
            },
            @{@"code" : @"tg",
              @"name" : @"Tajik",
              @"modelFile" : @"tg.tzf",
              @"modelGroup" : @"Tajik",
              @"size" : @(41182427)},
            @{
                @"code" : @"ta",
                @"name" : @"Tamil",
                @"modelFile" : @"ta-te-kn-ml.tzf",
                @"modelGroup" : @"Tamil, Telugu, Kannada, Malayalam",
                @"size" : @(43324246)
            },
            @{@"code" : @"tt",
              @"name" : @"Tatar",
              @"modelFile" : @"tt-ba.tzf",
              @"modelGroup" : @"Tatar, Bashkir",
              @"size" : @(42248672)},
            @{
                @"code" : @"te",
                @"name" : @"Telugu",
                @"modelFile" : @"ta-te-kn-ml.tzf",
                @"modelGroup" : @"Tamil, Telugu, Kannada, Malayalam",
                @"size" : @(43324246)
            },
            @{@"code" : @"th",
              @"name" : @"Thai",
              @"modelFile" : @"th-lo.tzf",
              @"modelGroup" : @"Thai, Lao",
              @"size" : @(41183271)},
            @{
                @"code" : @"tr",
                @"name" : @"Turkish",
                @"modelFile" : @"tr-az.tzf",
                @"modelGroup" : @"Turkish, Azerbaijani",
                @"size" : @(37020527)
            },
            @{@"code" : @"tk",
              @"name" : @"Turkmen",
              @"modelFile" : @"tk.tzf",
              @"modelGroup" : @"Turkmen",
              @"size" : @(41178490)},
            @{
                @"code" : @"uk",
                @"name" : @"Ukrainian",
                @"modelFile" : @"en-ru-uk.tzf",
                @"modelGroup" : @"English, Russian, Ukrainian",
                @"size" : @(38257705)
            },
            @{
                @"code" : @"ur",
                @"name" : @"Urdu",
                @"modelFile" : @"hi-mr-ur.tzf",
                @"modelGroup" : @"Hindi, Marathi, Urdu",
                @"size" : @(42916681)
            },
            @{
                @"code" : @"uz-Cyrl",
                @"name" : @"Uzbek (Cyrillic)",
                @"modelFile" : @"uz.tzf",
                @"modelGroup" : @"Uzbek",
                @"size" : @(39151265)
            },
            @{@"code" : @"uz-Latn",
              @"name" : @"Uzbek (Latin)",
              @"modelFile" : @"uz.tzf",
              @"modelGroup" : @"Uzbek",
              @"size" : @(39151265)},
            @{
                @"code" : @"uz-Latin-Russian",
                @"name" : @"Uzbek (Latin-Russian)",
                @"modelFile" : @"uz.tzf",
                @"modelGroup" : @"Uzbek",
                @"size" : @(39151265)
            },
            @{@"code" : @"vi",
              @"name" : @"Vietnamese",
              @"modelFile" : @"vi.tzf",
              @"modelGroup" : @"Vietnamese",
              @"size" : @(41179177)},
        ];
    });
    return list;
}

static NSDictionary<NSString *, NSNumber *> *HIMGeneratedRawSizes(void) {
    static NSDictionary<NSString *, NSNumber *> *sizes;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        sizes = @{
            @"am.tzf" : @(41182851),
            @"ar.tzf" : @(47732701),
            @"be.tzf" : @(41182431),
            @"bg-sr-hr-bs-sl-mk.tzf" : @(41178617),
            @"bn.tzf" : @(40115488),
            @"el.tzf" : @(40113843),
            @"en-es-it-pt.tzf" : @(36923569),
            @"en-fa.tzf" : @(34619127),
            @"en-km.tzf" : @(34618350),
            @"en-ru-uk.tzf" : @(38257705),
            @"fa.tzf" : @(40114515),
            @"fr-de.tzf" : @(37013290),
            @"gu-bn-pa-si-or-as.tzf" : @(42788832),
            @"he.tzf" : @(42249722),
            @"hi-mr-ur.tzf" : @(42916681),
            @"hu-fi-et.tzf" : @(42240304),
            @"id-ms.tzf" : @(37020915),
            @"ja.tzf" : @(43302166),
            @"ka-hy.tzf" : @(41183471),
            @"kk-ky.tzf" : @(42249763),
            @"ko.tzf" : @(42241406),
            @"ku.tzf" : @(41178347),
            @"lt-lv.tzf" : @(41175992),
            @"mn.tzf" : @(41184009),
            @"my.tzf" : @(40117529),
            @"nl-sv-no-da-is-af.tzf" : @(42774575),
            @"pl-cs-sk.tzf" : @(39697123),
            @"ro-sq.tzf" : @(41175750),
            @"silero_vad.onnx" : @(2204103),
            @"ta-te-kn-ml.tzf" : @(43324246),
            @"tg.tzf" : @(41182427),
            @"th-lo.tzf" : @(41183271),
            @"tinylid.bin" : @(4443098),
            @"tk.tzf" : @(41178490),
            @"tr-az.tzf" : @(37020527),
            @"tt-ba.tzf" : @(42248672),
            @"uz.tzf" : @(39151265),
            @"vi.tzf" : @(41179177),
            @"yue.tzf" : @(44359429),
            @"zh.tzf" : @(49852403),
        };
    });
    return sizes;
}

static NSDictionary<NSString *, NSString *> *HIMGeneratedSHA256(void) {
    static NSDictionary<NSString *, NSString *> *shas;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        shas = @{
            @"am.tzf" : @"a055c0c0e7b50a5ee20f1a7185f8da096138e3f6f863abac93cb2eae8f4b59e6",
            @"ar.tzf" : @"9d7104277ee5cb5e6e2b66ad135ea1eea841ea43b1eb4108227e1ad47bcfaf41",
            @"be.tzf" : @"9a7deed4e0a6d5e9a6c700b4f50a450fccd0866c13aebea8cd6600aca3491e40",
            @"bg-sr-hr-bs-sl-mk.tzf" : @"e368b3d48c6cf6d33f7b601eda3eed32c29240ac84ee03950daedcc41e4f9eb3",
            @"bn.tzf" : @"4ffebaba81f6b29ea4a17e36c7027469b582ef53bd813c640176db3418bb8d04",
            @"el.tzf" : @"1812d4438bf59356ffc03658f2a6889b59a7dec00269f3735a0c7465e55c5c6a",
            @"en-es-it-pt.tzf" : @"93d31b5893148bc52012611ad0075fd84d1b51eee5b32bac8fca39fa1c8afdf3",
            @"en-fa.tzf" : @"35464d05b0f542c898a1194fb7d5abcb99f2743760abcf4dc48934e08a0583c8",
            @"en-km.tzf" : @"5ab914b9d8e694ebfbb97483e732b0988ba2921baf4d36ce65f75182ca8d92d1",
            @"en-ru-uk.tzf" : @"78ab8bfdf294829dcc804ec9403283bb9ce4e69483ea59812c49ea5934b7ee69",
            @"fa.tzf" : @"a80a02ad9ebf8d07b44ab748f7117a76406dab060b4db24d919095e4aab18d8e",
            @"fr-de.tzf" : @"18d414e8063fc51930fde88790432d1072043f8a23962c494371471d3cdbb4dc",
            @"gu-bn-pa-si-or-as.tzf" : @"51e11a0bd0b8f4d5ca1f5fd30211fb9f5f06e9de6a19a7a14af079e7c96bbab1",
            @"he.tzf" : @"5e31c234cc34fa53237b0064ddf077f2d82379948b7897390817b63c9e6e02bf",
            @"hi-mr-ur.tzf" : @"8b936c34c4aa1857425c016e5e304db87419129d3509835fd539ade5ddd4a133",
            @"hu-fi-et.tzf" : @"0195c174615b8ebf537631b4d7e701afccb4267fbca371d0db6b58ab89790566",
            @"id-ms.tzf" : @"6cf71c6dff66da4e56b82cba4aa1b2042674cd3da3ba599e84e9fdf9b3533b3b",
            @"ja.tzf" : @"a26b9d0a81371d26fd8bb53feff6488051496d9843da86a74f5838dc560b6da8",
            @"ka-hy.tzf" : @"597b4283e5d0656afa6442e6e01d080370b4706e089fc518c429cc75a971d2df",
            @"kk-ky.tzf" : @"10a4794ec58ad81a25be9e41e15c06f7a0e8fb567091730cdf69309a50a094fd",
            @"ko.tzf" : @"e35c44fd5da9f41daed7a7a2f18ef5cf3c00946a828de698258a28dce367dc4b",
            @"ku.tzf" : @"0c0a05fb7876b20ebe3abbe58ccddf56f2294561bd75ee175e4a8939f26d20ca",
            @"lt-lv.tzf" : @"6b9cd898258b9e7eef85879e0b41a2af56e91ca6975aa5a570ef3e5f3b388148",
            @"mn.tzf" : @"499b413f1e53cedb90c535c62ed024622130e67bfe0762fcf4b8a075b583d32d",
            @"my.tzf" : @"98a6517d220300f8fe9ff2a40b54097a0157149f2efbdf3bc453377b4c65ea09",
            @"nl-sv-no-da-is-af.tzf" : @"e1e95c3cee91f2c3f812ef772588260b91312858924b791976af831baa1604be",
            @"pl-cs-sk.tzf" : @"85fe86f3c4dd21c290d8e564def1b3c0b45c92590a39f17baf3205d16189ca84",
            @"ro-sq.tzf" : @"4e87e1938a0ec5c6e709c9e8188cb206e70c85abaa02097ce4ea2d7e6da335bf",
            @"silero_vad.onnx" : @"f6f4407b41e05e277e7f5cfd9b9ae957b1dfe763c6076a934734c0b448e09b31",
            @"ta-te-kn-ml.tzf" : @"f00f25e36f8c93b2fa5dc013551082da6084efc23154eab9f60aaf35500659e4",
            @"tg.tzf" : @"1b08f1e609a6d5f92e7f1e38ef9177318736edba49846278df07078a0ae0fd21",
            @"th-lo.tzf" : @"2d80ed75a6ac3e7e7bf7a584f8ec3c879e82f100e5d0a5559147623e1764a42e",
            @"tinylid.bin" : @"fd4535843d26625a3267b5ca269e145007c62188da718672930bb409653e64bc",
            @"tk.tzf" : @"949368e54cf9627e7efb169359b4efbc371a05f72db30a0065d5cb939d579fac",
            @"tr-az.tzf" : @"7026d94521e77c9a85daa14a24a5b255cb27fce9455de2bb4d1c92a3ff2cd3e6",
            @"tt-ba.tzf" : @"ec7282b816c9a8f2086b3ca97ee88a585f14b576c27fed3679b79039700b326c",
            @"uz.tzf" : @"1d792a998e99f902e9fb5222efcbf9c0672bcd933f7b547f796dc5e29586058a",
            @"vi.tzf" : @"6c4f2ad58ad6444bae8c636c98d0ed6ef8305f266bac5769d948dcb366ade31f",
            @"yue.tzf" : @"a1976fee77ded43003a17bfd6c77645b264c79b3d09543e2bb07d26fa648132c",
            @"zh.tzf" : @"77e634e6b16298862169df056b9f279dc9d4fd13f982eccc4f690c86a35e1bdd",
        };
    });
    return shas;
}

@implementation VoiceLanguageCatalog

+ (NSArray<NSDictionary<NSString *, id> *> *)allLanguages {
    return HIMGeneratedLanguages();
}

+ (NSDictionary<NSString *, NSDictionary *> *)byCodeMap {
    static NSDictionary<NSString *, NSDictionary *> *map;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        NSMutableDictionary *m = [NSMutableDictionary dictionaryWithCapacity:HIMGeneratedLanguages().count];
        for (NSDictionary *entry in HIMGeneratedLanguages()) {
            m[entry[@"code"]] = entry;
        }
        map = [m copy];
    });
    return map;
}

+ (nullable NSString *)modelFileForLanguageCode:(NSString *)code {
    if (code.length == 0 || [code isEqualToString:HIMVoiceAutoLanguage]) {
        return nil;
    }
    return [self byCodeMap][code][@"modelFile"];
}

+ (NSString *)displayNameForLanguageCode:(NSString *)code {
    if ([code isEqualToString:HIMVoiceAutoLanguage]) {
        return @"Auto-detect language";
    }
    NSString *name = [self byCodeMap][code][@"name"];
    return name ?: (code.length ? code : @"Unknown");
}

+ (nullable NSString *)languageCodeForDisplayName:(NSString *)displayName {
    if ([displayName isEqualToString:@"Auto-detect language"]) {
        return HIMVoiceAutoLanguage;
    }
    static NSDictionary<NSString *, NSString *> *codeByName;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        NSMutableDictionary *m = [NSMutableDictionary dictionaryWithCapacity:HIMGeneratedLanguages().count];
        for (NSDictionary *entry in HIMGeneratedLanguages()) {
            m[entry[@"name"]] = entry[@"code"];
        }
        codeByName = [m copy];
    });
    return codeByName[displayName];
}

+ (NSString *)modelGroupNameForFile:(NSString *)fileName {
    for (NSDictionary *entry in HIMGeneratedLanguages()) {
        if ([entry[@"modelFile"] isEqualToString:fileName]) {
            return entry[@"modelGroup"];
        }
    }
    return fileName;
}

+ (NSArray<NSString *> *)allLanguageCodes {
    NSMutableArray<NSString *> *codes = [NSMutableArray arrayWithCapacity:HIMGeneratedLanguages().count];
    for (NSDictionary *entry in HIMGeneratedLanguages()) {
        [codes addObject:entry[@"code"]];
    }
    return codes;
}

+ (NSArray<NSString *> *)sanitizedAutoCandidateCodesFromCSV:(NSString *)csv {
    NSMutableArray<NSString *> *out = [NSMutableArray arrayWithCapacity:2];
    NSArray<NSString *> *parts = [csv componentsSeparatedByString:@","];
    NSCharacterSet *ws = [NSCharacterSet whitespaceAndNewlineCharacterSet];
    for (NSString *part in parts) {
        NSString *code = [part stringByTrimmingCharactersInSet:ws];
        if (code.length == 0 || [self modelFileForLanguageCode:code].length == 0) {
            continue;
        }
        if (![out containsObject:code]) {
            [out addObject:code];
        }
        if (out.count >= 2) {
            break;
        }
    }
    if (out.count == 0) {
        return @[ @"zh-Hans", @"en" ];
    }
    return [out copy];
}

+ (NSUInteger)expectedRawSizeForModelFile:(NSString *)fileName {
    return HIMGeneratedRawSizes()[fileName].unsignedIntegerValue;
}

+ (NSString *)expectedSHA256ForModelFile:(NSString *)fileName {
    return HIMGeneratedSHA256()[fileName] ?: @"";
}

@end
