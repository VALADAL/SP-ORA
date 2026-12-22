#import "Core/SGCore.h"
#import "Settings/SGPage.h"
#import "Settings/SGPageStyle.h"
#import "Settings/SGModPage.h"
#import "Settings/SGGlowSwitch.h"
#import "Native/Home/Home.h"
#import "Shared/Privacy/Privacy.h"
#import "Shared/Player/PlayerSettings.h"
#import "Redesigned/Album/Album.h"
#import "Redesigned/Artist/Artist.h"
#import "Redesigned/Lyrics/Sing.h"
#import "Shared/Sing/SGSingModel.h"
#import "Shared/Flags/Flags.h"
#import "Shared/AudioEffects/AudioEffectsPage.h"
#import "Shared/LiveActivity/LiveActivity.h"
#import "Shared/HeadGestures/HeadGestures.h"
#import "Shared/Haptics/Haptics.h"
#import "Shared/Downloads/Downloads.h"
#import "Shared/ListeningStats/ListeningStats.h"
#import "App/About/About.h"
#import "Pages.h"
#import "Shared/AutoMix/AutoMix.h"

static const CGFloat kRowHeight = 56;
static char kRowKey, kInsetKey;

// The Misc page's switch that hides the Discord banner row in modSettingsPage below.
#define SGKeyHideDiscordBanner @"spotifyglass.hide.discordBanner"

static SGModRow *pageRow(NSString *title, NSString *symbol, UIViewController *(^page)(void)) {
    return SGWithSymbol(SGPageRow(title, page), symbol);
}

// How long the wordmark takes to carry its spectrum all the way round, matching the glow switch's turn.
static const double kRainbowSpinSeconds = 4;

static UIColor *SGRainbowTextColor(CGFloat width, CGFloat height, double phase) {
    return [UIColor colorWithRed:0.04 green:0.24 blue:1 alpha:1];   // SP-ORA deep blue
    width = MAX(1, width);
    height = MAX(1, height);
    NSArray<UIColor *> *stops = SGGlowRainbowColors();
    NSUInteger count = stops.count;
    if (count < 2) return UIColor.whiteColor;
    NSMutableArray *colors = [NSMutableArray arrayWithCapacity:count];
    for (UIColor *stop in stops) [colors addObject:(id)stop.CGColor];
    CGFloat *locations = malloc(sizeof(CGFloat) * count);
    for (NSUInteger i = 0; i < count; i++) locations[i] = (CGFloat)i / (CGFloat)(count - 1);
    CGFloat offset = (CGFloat)phase * width;
    UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(width, height)];
    UIImage *image = [renderer imageWithActions:^(UIGraphicsImageRendererContext *context) {
        CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
        CGGradientRef gradient = CGGradientCreateWithColors(space, (__bridge CFArrayRef)colors, locations);
        CGContextDrawLinearGradient(context.CGContext, gradient, CGPointMake(-offset, 0), CGPointMake(width - offset, 0), 0);
        CGContextDrawLinearGradient(context.CGContext, gradient, CGPointMake(width - offset, 0), CGPointMake(2 * width - offset, 0), 0);
        CGGradientRelease(gradient);
        CGColorSpaceRelease(space);
    }];
    free(locations);
    return [UIColor colorWithPatternImage:image];
}

static UIImage *sporaLogo(void) {
    NSString *data =
    @"iVBORw0KGgoAAAANSUhEUgAAAKwAAADYCAYAAAB2gggPAAAqTklEQVR42u2dd3xd1ZHHv3PvkywXbBM6pkMgkBDYlF0WklBCKGETlmKCMcFYkmWaMY4Dxt1y"
    @"d2zTsbEsuYBNAC8JJUCAhazZZSGNEJaShJBGr+7Yst69s3+cJ1ldd+4rkqU7n88D+b373jvvnN+dMzNn5jeQSH6lTC+mXA9OJiI34iVTkFewHomwEBiVTEYC"
    @"2K4tU9VDmEQRewLDKddjk0lJANt15U1OBc4jDfgMRKnkRE0lE5MAtuvJFdoPj2l49EKBEPA4i8M4J5mcBLBdT2opxeNfCTP/VsDDByZQoQOSCUoA23WkQvcB"
    @"xrR4PgB8jiWgPJmkBLBdR0IqSHFQg3ZtKaMo1QOTiUoA2xW069HAVW2CNQRSHIjPxGSyEsB2sqhHwAR8dkfb1cAQMpQyPSGZswSwnSeXchLCOe2YAjscsBR9"
    @"gOuYmoS5EsB2jinQB5+J+JkwVkcSAB7f5k3OTiYvAWxnOFqX4HMKgWnmU3hczzAdmExgAtjCSbnuhzLO/D4X5voKPiOSSUwAW0Bfi9EdhLHat2c9xlKhn0sm"
    @"MgFs/qVMvwiMiAXW+ohBir0IuR5UkglNAJtP1Soo40gxIJKj1Z5pIFxAOV9L5jQBbB61K6fjMdjkaLVtFvQGJjBYi5OJTQCbe7lC+wFT8SnKyec50J/GAM5L"
    @"JjcBbO5lO8PwOS5r7dpYfDxIwlwJYHMtpbovyticf647TPgiKa5OJjkBbO5EuIYUB8eODHT8+VcnYa4EsLmRcj0WMYaxLMGqEPDZLQlzJYDNXgarqxhw9VnR"
    @"wRqy2fQ9ISB8jzJOTSY9AWx82YUzEM6OrF0FUDYBpSgvRp5pF+YqAaZxsfZNJj4BrF0u1r4IE/AojqxdfQDuokbWoMxDCSObBy7P4Hh6MSSZ/ASwdulNOT7H"
    @"Rw5jeUAdbxOwEIC+/JSQp82zLYyjVPdNFiABbHQZpgcR8oMY3v4ClstfALhValFmE7ItspZ1DthheDG+OwFsD5YiribFAZFtVx8I+RUhNU2e35+1KP+RMRWi"
    @"g1Yp51L9UrIQCWA7llL9J+BSUxgroI6Q6SyTTU2er5SQgAWkWRdZy7pymgH4/DBhjUkA275M1WI8JuGza2RHKwUo91PDo62+vlx+j1JtmnXHGnMeh/PtZFES"
    @"wLYt7/AdhO9GdrQESLMOmIOItqOBbyXNX01hLqGYkEou110TwCbSUkZpf0Im4ZEyzuQiauSldq9bIW/iscCUQ+scsGPZTmkC2ERayqdcSopjTWGsNG/gcXuk"
    @"6wdyF8ovTbPvDhSuYaQelAA2kcaO1oHAWHMVgcd8quTdSNfOl02EzEcNCYoK+OxHmmt6cp5BAtiWtuh15jBWwFq2ssr0PfvzIMrDpjCXK6cpp4zjE8AmAiP0"
    @"qwjDTPkCIdtQZrBKtpi+q1LS+MwhYJMpzOXTF2FcT2WNSQBbL1M1hTIVn76RzQEPCLmPZTwd6zuXyK+AlaZVcFr227zVM8tpEsDWy9t8B+EMk3ZN8x7CLJBs"
    @"6mbnkeZvppUQfIQJPTHMlQAW6osKJ+Lhm7SrcjvV8qesvrta3kKZb3qPO0z4Itu5LAFsT5RaRuLxZWMY6xXqWJyT79/OSgKeMzlgTq7mMj0iAWxPkmF6ENIK"
    @"xXt7pgAECNO5Sz7OyRhWyRaE2YSkTdlcRexNmvE9KcyVALaI6/AZFNl29YCA/+R1fpLTcWzgMZSHYjhgF1DKKQlge4KU6r8CQ41hrC0Is1gr6ZyOZY0ECHMJ"
    @"2GAKc3n0RpjcU8ppei5gK7QImIJPf5OjFbCcavnvvIxpqfwaWGLWsh7foIShCWC7s4Scj8/pRlPgTWBBnsd1MwF/MYa5BLg203IpAWy3k4t0V5Tr8BBjyfYt"
    @"LJO/53Vsy+QdYK4R5K6cJuCHCWC7o/SmNNPkLZq4fIHfsa1Z2Uu+ZAOrCFhrLqcRKijX4xLAdicp14MRQ2GfAAFpQqZzt6wryBjXyFZglqlo0eUZ9AMmdOc8"
    @"g54FWFVn6/nsa8rGUn7CJh4u6Fj34ylC7jE7YHAW73Tf7jRdL+A8RnvzKXtRSxGpzPi2E9C70dIFCCGCl7FAQzZnbL/2ZYQeDzwBERNcHHvLBkJOZpn8rhN2"
    @"g8NR1uKzt8k5DHkJ5WRq5JPuBtiut3Vs5VAC/oMUu6IZkBYTEDQCrCIZh0kzi7SeCh1Clfymzc8dpiUok/HpazyCXdopYAWolj9RqgvBkGvgHLAvkqbC7Lwl"
    @"JkEMeY0/oLxAEXvisTseuyPshbBHw8M9t1vD6ykOI2Byu6XQKc5HOMME1oA/I9zcyTOyhJBfxXDArqFcD08Am29ZK2mEWdTxUYMz0dEjDXicxWcZ3OpnXqZ7"
    @"IkwyGkAK/IhqeatT52OZbEKZSch208h99kKZ1N3yDLqm01Utr6DMNwFM8FGmMUz3bvFaHVfgc4SRveVZPFZ3ifnYj0cIWRNDy17IcM5IAFsI8VlCYKCpdD2v"
    @"DifVLGRVpkciXGEsq96OMJsq+bRLzEWlhBQzi4CPjGGuInwmUKF9EsDmW6pkAzDfRFPpSCfKMg3f6jXveHz2MGrX+1nPE11qPhbLa4TGPAOnZU8g5JIEsIWQ"
    @"PtxPyGMmLevzGYQpGe36LeB7xnyB9xGmsUaCLjcfwg0E/F9k08DdwN0qz6BrA/ZWqcWjksBAoOZyRM+hTK/GZWMVm8wB4Yasy17yJTXyCUIlIYGRtvOQ7pJn"
    @"0PVPupbKr80EauAhzANOMIaxfsen3NGl52M9DxAaE73DjKk0Qr+aALYQUhyLQK0ksx1GfY8izGW1bOzSc+ESvaebdh3ngA0gZOLOnmewcwB2sbwJzDO9x2IG"
    @"uHyBx+nNgzvFfFTLi8BtMWg7/423OTcBbCFkI3eaU+6i2awQsAVhBrdK7U4zH9u4jTR/MHan8VEmUaafSQCb/61wKzCNgE9zmrLj+AVWslT+d6dauVXyAcp8"
    @"004SACmOxmNkAtiCeMmsRVmds1E7R+vvpIxEFl1FBvBjQp42n4CFjKJCD00Am3cRpY55BLyXMy2r3MAS+dtOCdgbZSvKJAI2Gvsm7JNxwLwEsPmWO+UNlBuz"
    @"Bqwre3keZfnO7ISwTJ5DY52ADeFtTtrZfu7OmckzVPtTwloTS3bLX72dkPOpkfYrCVw5uJN9EF5t47qjgFcz/6edvwE+ycG8v4eyd+ZztnIg8AQeBxp5bZ/B"
    @"5yI+YQN7tOncCX2bjbe2QLhp/D0BdaySLUKZfg84AaEXSgnCdpTt0JAirQiS+a80WfIQzVzjEqrr/+2uk8wWJA13v/u0sKFWVSlG+CODuJFKIzFFuZ4D3ItQ"
    @"ZGbL9oE091DDRR0yD5brKJTBmTEXEWbG736t1+Qm0EYqYMexqDZ5nsy762sDmt5E0soGLi3+rZmkSiHVaAxH4Bk63tR/W8gbwOZm368Nn+PqOrxmv6AtZacd"
    @"KkFtNhONn2tew6z4DfjymU2VrEwBGxAuJ0Uq1sK39++o29ObvA48YHpfNQ9QxgP4DDZpWbdInxAwPxJNZsjv8bihYX58up40zg22vs+naztfLuz4Hj7/7WzY"
    @"Gh5HqUYzYY9CP5yumcQwHWh2wGCBOczl9No9rJAXItqIzwBVnTY/UR5hDLA2jRp03Ye7Eeew2LVB9UAUYZaZVDdX4pIzvkyKy2O8ey8kVl3aoYzSXpGvrmM+"
    @"AW8k1HkFlvo2qH1Y0TRK4MpAbuvULU0YwzD9XOT3lOouwDRTS3io56L6Ftu4IPJ7VsrfCJmHJhgqqCkQsp2QWdy6I7/Da4TmakJ+24ladg+KDDytHpeR4kux"
    @"ogQeHspEU45oitWE/E+XtGG7ozjT7SE28Ujzp524DP8ZJlLdXINWGJKhwGxfhushKGNia7wA8DmCgCsiv6dKPsVjNgHpBE0FcbQ2EfCj5on0TfXpIB5GeaBT"
    @"tKxLztgFjxkM05IObJsfZk5rsvs+qDCVQu/L48D9iZYtgHaFZayQX7f+Ur1USkjITNKs6zTTwOObpBjW5jWX6vHA97MCa/13pdgTZRKDNRoEKyUkxUwCPk4c"
    @"sDyCNeAvtEFr2nLal8vvgduzMgsk5oOG/49r1b4cpiV4TMOnX04cIGc7X0h/Q2v3O+RlQqroCV0FJMtH/HVZ2BYfROt6ohe3k+ZPsbSIUouyiZDNhGxu9vcW"
    @"QrY0/LvlNVtIswVhd4JWSDFSnIvPN8lVeaCLThQhTKJCBxgW8mbS/AE/5oI1v0EL8Yhj6SvbCaklpDbzd13mUdvs4U5Hdzy2omwF40rVh7G2s7K9qWtdRuiF"
    @"KKuxJMg4z+5ufGZRi99A1qb4FDUqnfNR0igphHQjXVl/iKuEeKxvcpd9X3ejmP/E59iszYHWt6HR1Mgtkd8zUo8izZfwCQlJA0V4KGlqM4nSeyNMRNiz0TEn"
    @"hCwFnszYwUHmkLd35lgybHI8Gbayj9QfVba+mgFQ1Mi1rEPpjTAaj382Vg+/gs8PCNmIZnrWuAN4j4DtCAGKjxLiZ8j53AyEQC0Bg3D09/sYiPfq8DiPqrbz"
    @"O9oOupfwUz7lcVKcabpPlH+llk2skDdzCqpiroid7BJNrqVUH4zMsL1EXoU2U2GgTM+FZmf7Lll8ENWypqBbe6l+BPysEZijOMCHkqaOZfJ8rO8s15MQ9o5s"
    @"uvlAHQ+wT9MwVjSTAFyJtSt222QqKU5xMCmm5ZTTqVw/j3C1yW71DFuh0x/74TEhJ+N19vccvGYAcUfRZ1CmwwoK2E08ZYpuOMCWIExksPaOsV6HA9dGLgJ1"
    @"bVA/po5KKiWMB1iAankeZVmMXMuhOesdtYOEeHdTe6KAVwgNeQZOc19MRYQ4cMefNYYiDm91vM7suZbhukfBALtGApTppPnIREricQoDuDiG03StmdMWqrhT"
    @"Xol2afuq+gZTnoG7O3shXG86r29TW3EGwoUmsCrvAxchBgZrl7nUh5BJTXJgrTJcj0Eob9N0cbvQ50lRXlAtWyOvodxspH0SlHGU6V6G3/81PEPvs/owlkaj"
    @"Ne14OavkHwizG2VIRtNWHqewOcbd2Viu0H4oU/HoZer2otxAjbxEwKxMx22Llj2DkPNjbgeCx1j8DvJSXQbS1ZTpYQUOUy0i4CUjwd6hKKMjXT9Yi/GZiE/v"
    @"yOvlcDWfGnk/N4AFqOMuQp4ynfAIHh5TKNUDY09wLZfi8S/mbi9pqgBYLn8BI2vMjjyD3c3jLeNMhAs61C4u/rs3wqgCa9lPMpW20eMszjQYwUg9qsNrB3AR"
    @"wmmm9VLWso27LK5Jx7JSthEy05R76hyZA/AMHVuaOi4HIFxntJ3ShMxlpaxv9NwtpHnVqFU+T8g15t0AJuNH3A0cZC4pOH1QH9agBuXjTKXdSTOu3aLFUt0X"
    @"ZXyj+pKOd8KQbQRMY5VsyS1gnbZaC9xj0rLuTiuNtSjOcN/f2O3lCTY3q1xYLh8iVKJGAjW4vAltZ0eynYvxOS6ydnFAGEjA9QzW4oIB9lapjaV8PC7kLb7Z"
    @"3i1Lqg1Hs23b9V6W84xl+LazLJ+51PGu0ZHphzLNtCil+hXgUmPT4o2EzGSNtKRWH8RPUJ4wjTvFZ4DxkUqhr9C9gbExogngczYD+PeCallXRXGX0ZEuRpjS"
    @"KjlyuX4ejwpjFOdDUsyNVKYUG7BL5HWU20xHfS72eCb9OC+i4e4Dk0z5Ai4gv4Jl8lyrr1dKOpMauNXkgHn8e6RS6G2MxuewWCdw7lRsgr1EKGuZR5q3IiPA"
    @"reMJLRxSd0NPwGcP03rBHVTJH+zTZZVeLCbgd0YHTPCZEInTaQDn4PEdI03m3wi5of1oB88ScqdRq5QAk9pt7V6hR+MbtEvrWvYYehWYJbta/godzFlr6wjX"
    @"N4khv8mZCOebTIE0r5KKV+FiB+xiWUfI9EwfAIsN9AXgqnavc1pmMr5hXO5kfX7HR6qiwBwC/mHSKh4nU9xGumOFFhEwFY/PZJ09FjCGS3RQQUG7jRoCfh1Z"
    @"+bjoxpH4mcqQCu2DMMFUpuQiFHO4Qz4oDGABlvEgIWtivHsUZXpkm68WMRKfL5rCIiHPsbXt7J5mttvfkRg8Wh7Xcanu3+L5NKfhcXaOcnMPilmIGV9Wy0Y0"
    @"U0VhOVCoT3wPuRif441hrJ/Th9i5FDHTkEURppPmA2O4aHfg+lbzDBw52TXGdvDO4zWERfiUOwn5rVGrHIjXrN5srPbNaJdUznJzPcojxTtzKSkeQXnEtI7C"
    @"bijLUSab1stxgM3KhtY0ft686wNwi9kB87iQcr7bykRcZz5/Vh5gOT83axWPmabaNQem4QzXYxqeW89wk3aJFlHZi6DAJG1VUofHLIIG9peoYz0ej/2MjtbS"
    @"bGlNs5uYrSwi4P9MnyIUA1ObeMUVejJiKHupZ2/xmGUNiwCwjocJecAYPB+Iz/jMeA8AxuUcPO73n8+bnFpQLbtUfg0sNSc5WcAa8Gc8FmY71OwAe7esA6ai"
    @"hkpSp63+qcGRuVj7EjATz3D+7LTr7VTJ/8Uat6vEnEGaj415BucyQr9LwDhS7JfzRHJ3YxQjBT5McOuygNDQR8L++Qupknc7F7DgKm1DHjFXkipjKNUDKWGo"
    @"aWt1d+trBNya1bhr5CVCaoy7QxHKYiyHGvU7gs38+AYD2uibmy9ZJu8QGvtIRHeMn2V79HyB/AK2UtIExq4mblEOxKMm5tY6l+XyYdZjT3NLZquKrgGFffHo"
    @"Y3S0VqARs8bcd7jDhO/rbgUFrc9dhDyTszJ252htRWz5AvkFLMAKeQHllhhdTb6JcIixreaT9ObenIz7Tnkbj3mm1EkLS6AL4/yGIkYRUmWMqBxFUYF7Ebje"
    @"upUEOWKAdb/3TpbyVK6GmDuLpZZFBIasKKvh7u7WT/GYntNuL31ZTcizeSHHcGWXs1kkmymiypQI727oKwueMzuI/0L5cdbIcCda7xLwo1iOcd4Bu0o+QJiB"
    @"5qlM0Gmre6ji2Zx+7o2yFZhOQG0exvsgg3AVoEvkbdRgIzoHbF+kwC03KyVEWGAqp2lbbsrkJNP1AOu04P2E/Czn2srdrR8AC3J5tzZywJ5EuTentlvIJtLM"
    @"asIsXsIqQp4zHVrAUCr0XwoK2mp5BWuMvfnNGvAiG1lCHqCQSxuoDphNwIacM6MoN1Ejr+VtkdwR5fs5mREXdlvcgjR5kWwmZBYh2yI7YD79CBjPiQVuuVnM"
    @"bQT83jwfznRLAzNYIxu6NmCdtvoVanAwomnXlyjOc9PiZfJHyEF3Gjfe10m1ESRfxqOmPAyX1ncWn+U7BQXsYlmHMJeQOtOcuGvv5888lI9h5StMvJCA13Ly"
    @"6fXZWItlXd4XSVlqKqdpe9EWtJ2NJErIQgLWRwaCRwqYaKJTyoWs50GUl803ccjDrJX0zgNYVwGZvQNW37Q4i+we47g/aSiniTvekGfZxup2r1suv0cNGf8u"
    @"YvBlAgpLwDGAryAcau5MI1yakxL/AmpY2MD9KE/EdmScLbS54E2LN/AAys9jjdvFL2dFCpIrC0kbcnPdnFxt4gjIRgZrMcp4fPrHoOT/Jlvz0zU8f4BdI9vx"
    @"qIztgDnH5c6CNy12NWEzCdli7k6j3JshPY5iM/8dWBi55NqlOR6KxqxCtkp/zsHj9JiU/IJGrDDpMoB1UYNfEnJbi4ZhUUYV8Df8PJxtRwvrPE9gdBwduP/a"
    @"ETdUM3nJ5NTUcwRU6NF5/f0OaNfjxcSH6xr+Bch9Qnr+8y6FFYRGLevYW56lSv5BZ0kt80kbWh05mJZF7pLtsrHGRuYxcGYE+OxKkElzzJ9UZM0U6RK9R5s6"
    @"A3UJwCrnIUY7yC3+KVTk9seaZLW8i8+Nht/pGBCDiCdT/bkAj7PMKYoOCOdSrqfn5XcP10MQRmedOulurj0oMhKSdCpgh+sheIyJzAbS+MfWt0hX7Uxy9lWm"
    @"Ij0XM/0+I/T4dq8brQMRfhiZjrIlEHqhjMu9J66Cl2EezFXZDwylTE/YOQDrcT0+e8W6W917BlPKGZ0G1yrZgDI7cjmNA1NfQqYyph1e1c1ciccxWZaGf4Mt"
    @"DMnp7y3nawiX5Cwxvf6kDiYzNTcJ6fkD7Ag9HuGi2D++XpN4VBY8YN5YNvEwIT8znUz5nMbGNjotluoRCKNzoMF8PCYyMkel4aO0F8pEfHOub8fz4XEqb3F2"
    @"1wWsi+FNxqdvVj/eLf5XCfh+pwHWkQHPMp1MOcdxXEsGRBU8fmBiSWlvB/I5jICrc/I7t/I9PL6Vl1w7wQeuZaj275qA7c8QJGYMr3W5xtRmM9eyTH5jYiKv"
    @"J5wImoV1yjgesth1WjebhrfL9RBFLtddgbEmX8NKye/zVXplf1KXe8BerHsC42M5FG392BSHEnItnSm9mG9qBeW8+VFcpkcAZLo7Ts9Zj7HGnjiMyao0PM1l"
    @"eHzRSOb2R0IDV5l735hMxXEXAmwJl5PiiJxWlLrPGkGFfqXTALtI3kP4kRlMdUwG6nuMnZLzLTfMRCbe4rRY7y/TwyIzbNcjRvkYYSgYKhPqG7YE2Z3U5Raw"
    @"w/UYlKvyVP7cjyDL/gPZyjbuMXNRCedSqqWQpx3CzU0JMN7e8UUFmGKK5DiNWkO1/BZhHmk+MpkGwnCGx09Izx1gB6uPxwRS7I7mYWGct/kd0hFpO/Mhq2RL"
    @"JtG7zlAB2xuP2xBzQzxbTwmfb7CLMcxVzsmRKO4boyXgj2iG9bBa/oSw0khI0h+PcUyNl5CeO8AO5DSEc/JWr++u9xAmFrz8uXmYC0PH83rQWuZEeYOQuaZe"
    @"BO69EyjVfSP6Gn1RphmPhhWY26SBhsctBAYCjjCjeGKaMLkB7GDtR8gkfIoMVbBKyA2EvGC0g75ArwKXPzcPc4VMJzBshbYdx4FiE5OBx03mR4pD8TqgNN3h"
    @"RF6Cz9eNTJHP4nFfk+etXYYc724qc3Pt0jmAHUB5DNrF5/G5HmE6aqZ7vCrTba+zwlwvE7Io5y6rm5enSbOKNRLgMc/EGu708cgOw1zDdQ/E4Gi5osrthMzO"
    @"cBc0l7sJ+aXpCNvnBIThhQfscD0EDJ5f/Y+H2VRJHYN4hJCHjTHOfQiZkNP2oFYRFsXueN52qGgrMJuVss1pL54B7jPaiJ8BprRbtOhzFZ4hkuMiAz/lAJ5s"
    @"9fUq+RSPBYSGGIhTPNdENmFyBljhOnO3l5BH2MBjAJky6GmEBmK2+q4m5ZzcaYCtkfcJDWGuaCtxH9X8YsfciuIzizTvGFnDz+ezbXR8KdUvAFcaCUzWUcfc"
    @"JiXrzWVfHiTgUaMJczAYNH3WgC3X4/AMJzfux38MTMswCNYv/kuELDF2p+mFMq3dJJN8SxE/JmRt1nwGzvt+H78V+tAl8joSra1lo89LQWvZXCoZBbObkSmy"
    @"hpXyYrvXVUqaFNNMFSYuzDWScv1y/gHr4qGT8dnF9ONDFlMjL7Wy+DebtlhnB32dDQUuzGu+FcL0yDwD7d3IcAtL5PVWX0+xlIAXjWmOJ7K1WcJJGafiMdjY"
    @"QOMN6rgp4ny8gLLKZMKkGEDU9lJZATZkCMIZxhjeH/Db0BZ3yAcIczJl3TaTZGSBm1k0lmp5mpDVsWeynj5U2+FdcBwBc0zN8QQPZQqX6Z5AfafGaXiUGJPp"
    @"b+ROedvwjptI87axUuO7vMVZ+QPscN2DMFPzoxE1iBISMp8q+ajN6zZwNyFPmY/70gUqzGtLUswjbWi41/J3LKBGPulgpX5KyKPmFqTbuRKAWr5vjuQE/NLM"
    @"61ojf0YiauQd5l0Rwvh220tlBViPKyniSBMJsfIUm1jV7nVrZDvKFAJDxaqzg0otdlDOxW3ldi4q54A+RcDdEbbbOpSZBGwytpAvo1xPN5PKOebFeayWjTFM"
    @"nKWEBpojZ8IcRwlDcw9Yl4A80uhoOZrM1tpqNpdl8hzKCqMDNhC4NtNFsXOkmCWmfg8uvLeFgGkNYawOtRe/JmSVMWNsELDaxMObAkIeYkNMuiFXqbHAxLsr"
    @"CMrYjngXbICdqh4eE001P+4b7qVK/sewTcwn4O/G475zGdBKd5pCiWu4Ny8ya4zTrvew3EIfKoqygDTvGu383UxhrDTrCJjZJJJjlTT/QcjTxjDX4dD+TmAD"
    @"rOtucoHRy3yXNHNM3+NIJmabyp+FIoh33JczeYN7I7V294A63nXpikb6UMe3epMJsJZvcOZbVQvmRauslG0IlaSNXcNhBOV6bPsBlSgyRnuzkcdJGc6fnQc8"
    @"E5/p9Grj5ngvM517Z8ZS/+/+7Io7Sz/GdIOEjGUQt/EJwsZMgXnz78iFNP7sPngNfw/kOyh3Ie10xXE38nRSzKQWn08RPqAuMoHaMB1IimfwOTqnqZxu/v5C"
    @"MSewSN7LmIC7IPShCKUOQfFJodSi9EJIIxQhbCMglXluW2athT7AKnz+xXSwFHA3S7kYaXkzR1/ACi1HqTIGnQBeBdYR4mcobHbcS/XxAyFEM3rJXRGipBAO"
    @"QtjLtJ0p61FezVQ8+JkwWTozbq9B52i7NRHSqg5v+qo0bP+uiUaIEAK9gSOBkg503isom5FM6+iQv5OmnJWyPtJvLdehCHfFWI+OFMxoauSWhudG6KkotwIl"
    @"KF4GUjv0trM93TulYV69zBUe0D8DXMsa1hJwDsvlsXiAHamDSLMWn0PNd7QHsaZUsTXAaPyLCtdHsPWtN4wxLwLU8UNqJFrztVHai608jJ+jwkEHud/hczJV"
    @"jYiIh2kJRTxKESc36cYmraxNa8/FyY32gTTP4HNm82SbaEub5oeZuqo4MUYXtrA+wpg/VmN+Xy4eYUSwtjYv7n1jM8lEHcutUotSSWCwEdsfTxphRhOw1tui"
    @"HjOoY2sTRRI2UyptPRdH6k8xAy6yO10V+iWE0pyXvSTSmpe8T0Nr90hhLnkW5c6sdxSX1vhwQwORlmGqX0AWp3nxRBCubp6s3/4QBmsxAVPMHKGJxActDGe4"
    @"nmjYUW4i4MPYYKqPk/vMbzcbC2ZndZoXZy58jqaYUdEB25+z8fm3PDUySqQ1c8anLx6TOSMib9Yy+SPKoqxsV+XHVPF8u9dVy18Rbiv4DSxcxXA9qmPAOnKF"
    @"yY28wkQKIe6Y8mQGmYotF5ub+u3Qru/iMydSPLiORQS8XDAt627g3fAZU08K6LUzuIqcx/kSiar1XLFlfaZVx7asy6W19mZwztqNVMkbka5fKetRZpmLI7PX"
    @"skMo5YS2AVuuB0NT2yGRAm+FHkdRx2UGbfSBKf1wh3xiunp/fkLIkwXbd13RYl88JjBKe3ltXHQdPoMS7drJIlwVidR5qhYTMhqPYpNz7K79ganRR6VsB2YQ"
    @"sJUUFOThjoDO5FMuank/lukZeDyWydjp2lpoZzpUiCM+sJ3lbGBEu4ko5Tokc+rlx/qOgLlUi42GvlyH4k70AlNWVvvro60aSG7HqUP5fUvAjtATUb7eyB7S"
    @"hgF5LbatxnaGZq6WJn/T7LWOBtjWtfVDV0KUXsBwfD5rzDN4ipBHGw4TGx8j7tA60mTcrY1DzHURNDkIDhuWgTbnRTOHtsI7CPdk2qK2lArdnZC1eBwVS8G4"
    @"06mNKN+iRn7V9TednVVG6Hko90XWme7o8UX6c3ymg3f3kBE6Ho/ZWYUenZZ9mA2ck1VKYUH80Z3XvnsI5TFTvqXPsWzMbZOITpXheggho3JCjgxn0q8T84m7"
    @"PWBdycg0AjYa94lRWRMAdwnJNNBwzUuy98R9UnhM6lR6/m4NWIjHjJ1iH+D6nR6vZZyIMCxnjrFLOPkSAVckgM2vJ30jaTN73gVcpl/faX+z68gyBb+dJPG4"
    @"mla4plP7o3V7wLpuifNNi+JRQprrM90Idz55iwvwOCnnOR7ONNgzcnO8BLAxZRurCXje5IDBGQzoRHLkuFKhuyNMMPWQsNj4LkT5PSr0awlg8yWrZSPCXEK2"
    @"R2bGdiQg4ximA3eq3xoyCp8jTbarlc7Upx8hMzuVt6xbAxZgAz9D+amxrPgYUhlmlJ1B6pkHbf0IPiZkNKGBgNkxIJ7IppYZ/wlgcyUu4D2XNOuMrDGjd44w"
    @"lwpeLObBapbJIuAW82orYzqVnr9bAxagWl4ElhpZY/ZAuLaTmzB3LGWcCJxvJN/7M+kGnqvbCXjZuAN9nl4RKegTwMaWW0nzNyN73oWUcVKX/UXDtARlqimM"
    @"5fI/ZrEywy/gyObmRm70XH9Dw5WUZprjJYDNi5Z9C2GBYdsDn954TM50K+x6kmIIviGM5YoK/5s67mlm59+D8pCRnn8P6Dphru6oYWEDK01hLleWchKpHLdz"
    @"z4kpoHsB1xl4YSGkFmVmC5K5NRIgLDTTB3kMoVyPSwCbPwdsMz6VBNRFfo9L5RvHkOYduDvb12I0KT5nbKBxH/vxVKuvL+U54B58dvRJa+/hNHxfQqZ2hR2o"
    @"ewIWYB+eQLnfmM11BH0NZSn5llL9Ah4VRmrTdYT8iEpp412i+MwnzavA+4S8i/J+5vFe5tH47/dI8z4ex9Kb4zt7SoTuLJfrkdTxXwh7RnJWXJL3e/h8o81+"
    @"A4U1B1aS4hIja/YMqmVKh9cO1z1QSvAI8PBII6TamKU0QjHCFtbHIjhOAGuQcp2KzzTToqdZRo2UdfK4T0d4ACL2JHA322sEnMhy+bC7LqfX7QEbsIg0rxuz"
    @"uS5ihJ7aaWN2XP+TIzfQqCdhU+Z3Z7D2DMAulw9R5hp7oZYQMiVKk4i8SC8uQAwNNJyj9SQbm4WxEsDupDKAHxPyP8ZeqF+jhMEFH+uVuq8pG2tHD4mZrOlG"
    @"tWo9GrA3ylY8phNQa7LvlWtNNfu5kG1cg89hxjDWaqrkmZ6wlD0DsAD78jTKj41n6UchBSwZGanHgCGMVd9DIjAksCeA3UmkUkICZhPwfoyz9C/kfXyD1SfN"
    @"JFIMMFHke9zKii4QgksAmwdZIa8TGtLsnJbdDeH6qL1Qs7Czz0T4d2PDE9dUugdJzwIsQIoq0oYGcC6ZeTDvcHrexlShfVAm4pOK/B4lwGNmhy0/E8Du5OJ6"
    @"3UanjHRhrmICpuWtB1hIGT7HmQ43Qh4DHuhpy9fzAAvwNg8Q8p+mMFeKf0bJ/enXpbo/ynWG2AWk2YzP7Db5thLAdjP5udQCcwjYbDqc9hhLhR6QYxNlNCn2"
    @"M4axVlAlz/XEpeuZgAWokf8ydWBxDth+hIzNoXb9ElBuDGO9BYYE9QSw3Uh8biAwNBqu7/KSi1b3g9XHYwq+IYzl5KZML94EsD3QAXsDZbGxaHEXlClZt7rv"
    @"z7mmDj3O0foNaWp68pL1bMA6ICw2hblcNtdZ7JJFnsEwHYgwHi+i2+fKXtKEzIrcizYBbLfVsh8hLIjMqe3CXD4eE2KzxqS4BI9/MmZjPcT+/KynL1cCWIDe"
    @"3IvytOkwwedoUjHKaUbqQYjBcXNhrA3A7A46FSaA7THiGg3PNDUarqemNNXsq5DmWnwOiBwZcEbDUqrlt8lCJYDdIS7MtdpYs78XwgSIyBpTwQkIlxrDWH9B"
    @"uDlZoASwrcmPCPjABFrh/AyNUPsySnsRMhGfPsZeWjdSLW8lS5MAtjUt+2fgViM1ZR9gEoM7oKbcytkIpxkrYP+XWpYnC5MAtm2pNYa5nAN2Cv25tM1rrtTd"
    @"UKa06AnWnqMVUEvITFbJlmRREsC2LXfJx2BuACzAtZTqvq2+up0KUnze5GgpD3EAjycLkgC2Y9nITwl51FhOczAwusVrI/WzKKNN7C11fIRQ2TZ7SwLYRBrL"
    @"GtmOMMvUA8w5YCMydVmNTYbx+OxlIiGGO6iWV5KFSAAbXarleWCFKc8gxa4EjGl4rkxPQhhiJCF+FT8JY7W3ASXSlpTqgXisxePASKBzDCxbCTmLTTxDf54k"
    @"xcmRIgOS0dPKJVTL6mTyEw1rF5fGtzDy9TvIkacxgHGIgYTY5Qs8wQbWJBOfaNj4coX2o5YnSRlqrpykIWJRodPMW4BTM6ZIIomGjSmLZDPKPEKsiScp0yqE"
    @"rErAmgA2N5LiEUJ+gp+nFQj4gDpuSCY6AWxuxLW6n0Ha0JzNZpTdzF3yp2SiE8Dm0gF7Gbg9pzPmtOsL1LEomeAEsLmXIhaR5o2czZoSAHN6etlLAth8yR3y"
    @"AcI8IPsjU1dU+BAeDyYTmwA2f1LHXYQ8k5UD5kyB9fjM7InsLQlgCykrZRvCNAK2xnbAXNx1EVXyQjKhCWDzL0tlLXBPrNlzZS9vkEocrQSwhRSfOQR8GEvL"
    @"esxnibydTGIC2MLJEnkd5WYTYJ2j9Qv6syqZwASwnSGLCXk50iw69pZtwEwWJmUvCWA7Q2rkE5SZkXqAuXyB+6jmF8nEJYDtTFv2Jyg/azfM5dhb3qWI2SCa"
    @"TFoC2M6TKqkjzTQC1rVpz3qAx03cIX9MJiwBbOfLCnkBpaZVLeuaLb9CSHUyUQlgu46kuIm6ZnkGjl8gRJjT07q9JIDt6rJE3s7kGWiT2VUew+O+ZIISwHY9"
    @"cXkGa/EbtOtGlGlJvkAC2K4pK2UbaWYQsDVTILOcZfKbZGISwHZlB+xpYDV1/IMiQ8VtIol0mgzTz1Gm5yYTkXv5f0hnsCdThBqAAAAAAElFTkSuQmCC";
    return [UIImage imageWithData:[[NSData alloc] initWithBase64EncodedString:data options:0] scale:3];
}

@interface SGTaurusSettingsPage : SGModPage
- (instancetype)initWithSections:(NSArray<SGModSection *> *)sections;
@end

@implementation SGTaurusSettingsPage {
    UIView *_masthead;
    UILabel *_mastheadTitle, *_mastheadByline, *_compactTitle;
    BOOL _compactTitleVisible;
    CADisplayLink *_rainbowLink;
    CFTimeInterval _rainbowLast;
    double _rainbowPhase;
}

- (instancetype)initWithSections:(NSArray<SGModSection *> *)sections {
    return [super initWithTitle:@"SP-ORA" intro:nil sections:sections footer:nil];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    _masthead = [[UIView alloc] initWithFrame:CGRectMake(0, 0, self.tableView.bounds.size.width, 214)];
    _masthead.backgroundColor = SGPageBackground();
    _masthead.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    _mastheadTitle = [UILabel new];
    _mastheadTitle.text = @"SP-ORA";
    _mastheadTitle.font = [UIFont systemFontOfSize:48 weight:UIFontWeightHeavy];
    _mastheadTitle.textAlignment = NSTextAlignmentCenter;
    [_mastheadTitle sizeToFit];
    _mastheadTitle.textColor = SGRainbowTextColor(_mastheadTitle.bounds.size.width, _mastheadTitle.bounds.size.height, 0);
    _mastheadByline = [UILabel new];
    _mastheadByline.font = [UIFont systemFontOfSize:13 weight:UIFontWeightMedium];
    _mastheadByline.textColor = [UIColor colorWithWhite:1 alpha:0.72];
    _mastheadByline.textAlignment = NSTextAlignmentCenter;
    [_masthead addSubview:_mastheadTitle];
    UIImageView *logo = [[UIImageView alloc] initWithImage:sporaLogo()];
    logo.contentMode = UIViewContentModeScaleAspectFit;
    logo.tag = 0x5B0;
    [_masthead addSubview:logo];
    [_masthead addSubview:_mastheadByline];
    self.tableView.tableHeaderView = _masthead;

    _compactTitle = [UILabel new];
    _compactTitle.text = @"SP-ORA";
    _compactTitle.font = [UIFont systemFontOfSize:17 weight:UIFontWeightSemibold];
    [_compactTitle sizeToFit];
    _compactTitle.textColor = SGRainbowTextColor(_compactTitle.bounds.size.width, _compactTitle.bounds.size.height, 0);
    _compactTitle.alpha = 0;
    _compactTitle.isAccessibilityElement = YES;
    _compactTitle.accessibilityElementsHidden = YES;
    self.navigationItem.titleView = _compactTitle;
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    _mastheadByline.text = @"by valadal";
    [self startRainbow];
}

- (void)viewDidDisappear:(BOOL)animated {
    [super viewDidDisappear:animated];
    [self stopRainbow];
}

- (void)startRainbow {
    if (_rainbowLink) return;
    _rainbowLink = [CADisplayLink displayLinkWithTarget:self selector:@selector(rainbowTick:)];
    _rainbowLink.preferredFrameRateRange = CAFrameRateRangeMake(24, 30, 30);
    [_rainbowLink addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
}

- (void)stopRainbow {
    [_rainbowLink invalidate];
    _rainbowLink = nil;
    _rainbowLast = 0;
}

- (void)rainbowTick:(CADisplayLink *)link {
    CFTimeInterval step = _rainbowLast > 0 ? MIN(link.timestamp - _rainbowLast, 0.1) : 0;
    _rainbowLast = link.timestamp;
    _rainbowPhase += step / kRainbowSpinSeconds;
    _rainbowPhase -= floor(_rainbowPhase);
    [self applyRainbow];
}

- (void)applyRainbow {
    CGSize compact = _compactTitle.bounds.size;
    if (_compactTitleVisible) {
        if (compact.width >= 1)
            _compactTitle.textColor = SGRainbowTextColor(compact.width, compact.height, _rainbowPhase);
        return;
    }
    CGSize title = _mastheadTitle.bounds.size;
    if (title.width >= 1)
        _mastheadTitle.textColor = SGRainbowTextColor(title.width, title.height, _rainbowPhase);
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGFloat width = self.tableView.bounds.size.width;
    if (width > 0) {
        BOOL sizeChanged = _masthead.bounds.size.width != width || _masthead.bounds.size.height != 214;
        _masthead.frame = CGRectMake(0, 0, width, 214);
        if (sizeChanged || self.tableView.tableHeaderView != _masthead) self.tableView.tableHeaderView = _masthead;
        _masthead.backgroundColor = UIColor.blackColor;
        _mastheadByline.textColor = UIColor.whiteColor;
        CGSize title = _mastheadTitle.bounds.size;
        _mastheadTitle.frame = CGRectMake(round((width - title.width) / 2), 98 + (60 - title.height) / 2, title.width, title.height);
        [_masthead viewWithTag:0x5B0].frame = CGRectMake(round((width - 76) / 2), 8, 76, 84);
        _mastheadByline.frame = CGRectMake(16, 160, MAX(0, width - 32), 20);
    }
    [self updateCompactTitleForScrollView:self.tableView];
}

- (void)scrollViewDidScroll:(UIScrollView *)scrollView {
    [self updateCompactTitleForScrollView:scrollView];
}

- (void)updateCompactTitleForScrollView:(UIScrollView *)scrollView {
    CGFloat scrolled = scrollView.contentOffset.y + scrollView.adjustedContentInset.top;
    BOOL show = scrolled >= CGRectGetHeight(_masthead.bounds);
    if (show == _compactTitleVisible) return;
    _compactTitleVisible = show;
    if (show) {
        _compactTitle.accessibilityElementsHidden = NO;
        [UIView animateWithDuration:0.18 animations:^{ self->_compactTitle.alpha = 1; }];
    } else {
        _compactTitle.accessibilityElementsHidden = YES;
        [UIView animateWithDuration:0.18 animations:^{ self->_compactTitle.alpha = 0; }];
    }
}

@end

static UIViewController *miscSettingsPage(void) {
    SGModRow *hideSigning = SGHideRow(@"Hide the lock screen alert", @"Hide the notice that this build cannot be opened from the lock screen", SGKeyHideSigningWarning);
    SGModRow *hideDiscord = SGHideRow(@"Hide the Discord banner", @"Hide the row here that advertises the Discord server", SGKeyHideDiscordBanner);
    hideSigning.defaultOn = YES;
    hideDiscord.defaultOn = YES;
    SGModSection *banners = SGSection(nil, @[
        SGWithSymbol(hideSigning, @"lock.slash"),
        SGWithSymbol(hideDiscord, @"bubble.left.and.bubble.right"),
    ]);
    return [[SGModPage alloc] initWithTitle:@"Misc" intro:SGRestartNote sections:@[banners] footer:nil];
}

static UIViewController *modSettingsPage(void) {
    // Opening the page is the only thing that asks; the cache keeps it to once every six hours.
    SGCheckForUpdate();
    NSMutableArray<SGModSection *> *sections = [NSMutableArray array];
    SGModRow *signing = SGSigningWarningRow();
    if (signing) signing.visible = ^BOOL { return !SGFlag(SGKeyHideSigningWarning, YES); };
    NSMutableArray<SGModRow *> *topRows = [NSMutableArray array];
    SGModRow *update = SGActionRow(@"Taurus update available", @"Tap to view the latest release", ^{
        NSString *url = SGUpdateNewestRelease().url;
        if (url.length) SGOpenURL(url);
    });
    update.symbol = @"arrow.down.circle.fill";
    update.color = SGGreen();
    update.visible = ^BOOL { return SGUpdateVersion() != nil; };
    update.refreshOn = SGUpdateCheckedNotification;
    // Not added: the release it offers is the original build, which would replace this one.
    (void)update;
    SGModRow *discord = SGLinkRow(@"Join the Discord", @"Release pings, help and previews", SGDiscordURL);
    discord.image = SGDiscordIcon();
    discord.color = SGDiscordColor();
    discord.visible = ^BOOL { return !SGFlag(SGKeyHideDiscordBanner, YES); };
    [topRows addObject:discord];
    if (signing) [topRows addObject:signing];
    [sections addObject:SGSection(nil, topRows)];
    SGModRow *mod = pageRow(@"Mod", @"info.circle", ^UIViewController *{ return SGAboutPage(); });
    mod.value = ^NSString *{ return @(SG_VERSION); };
    // The audio effects work on the sound, so both looks have them, with what they are doing beside the chevron.
    SGModRow *audioEffects = pageRow(@"Audio effects", @"slider.vertical.3", ^UIViewController *{ return SGDSPSettingsPage(); });
    audioEffects.value = ^NSString *{ return SGDSPSummary(); };
    SGModRow *downloads = pageRow(@"Downloads", @"arrow.down.circle", ^UIViewController *{ return SGDownloadsSettingsPage(); });
    downloads.value = ^NSString *{ return SGDownloadsRowSummary(); };
    downloads.refreshOn = SGDownloadsDidChangeNotification;
    SGModRow *autoMix = pageRow(@"AutoMix", @"waveform.path", ^UIViewController *{ return SGAutoMixSettingsPage(); });
    autoMix.value = ^NSString *{ return SGFlag(SGKeyAutoMix, NO) ? SGAutoMixStatus() : @"Off"; };
    autoMix.refreshOn = SGAutoMixStatusDidChangeNotification;
    NSMutableArray<SGModRow *> *parts = [NSMutableArray arrayWithArray:@[
        pageRow(@"Appearance", @"paintpalette", ^UIViewController *{ return SGAppearanceSettingsPage(); }),
        pageRow(@"Navbar", @"dock.rectangle", ^UIViewController *{ return SGNavbarPage(); }),
        pageRow(@"Player", @"play.circle", ^UIViewController *{ return SGPlayerSettingsPage(); }),
        pageRow(@"Lyrics", @"quote.bubble", ^UIViewController *{ return SGLyricsSettingsPage(); }),
        downloads,
        pageRow(@"Lock Screen", @"lock.iphone", ^UIViewController *{ return SGLockScreenSettingsPage(); }),
        audioEffects,
        autoMix,
        pageRow(@"Vibrations", @"iphone.radiowaves.left.and.right", ^UIViewController *{ return SGVibrationsSettingsPage(); }),
    ]];
    if (@available(iOS 17.0, *)) {
        SGModRow *liveActivity = pageRow(@"Live Activity", @"platter.filled.top.iphone", ^UIViewController *{ return SGLiveActivitySettingsPage(); });
        liveActivity.value = ^NSString *{ return SGLiveActivitySummary(); };
        [parts addObject:liveActivity];
    }
    [parts addObjectsFromArray:@[
        pageRow(@"AirPods gestures", @"airpods.pro", ^UIViewController *{ return SGHeadGesturesSettingsPage(); }),
        pageRow(@"Listening stats", @"chart.bar", ^UIViewController *{ return SGListeningStatsPage(); }),
    ]];
    if (SGRedesignedUIStored()) {
        [parts addObject:pageRow(@"Albums", @"square.stack", ^UIViewController *{ return SGRAlbumSettingsPage(); })];
        [parts addObject:pageRow(@"Artists", @"person.2", ^UIViewController *{ return SGRArtistSettingsPage(); })];
    }
    else [parts addObject:pageRow(@"Home & Library", @"house", ^UIViewController *{ return SGHomeSettingsPage(); })];
    [parts addObject:pageRow(@"Misc", @"ellipsis.circle", ^UIViewController *{ return miscSettingsPage(); })];
    // Sing's microphone is the redesigned player's, so Karaoke is the redesign's; its row follows a download.
    if (SGRedesignedUIStored()) {
        SGModRow *karaoke = pageRow(@"Karaoke", @"music.mic", ^UIViewController *{ return SGRKaraokeSettingsPage(); });
        karaoke.value = ^NSString *{ return SGRKaraokeSummary(); };
        karaoke.refreshOn = SGSingModelDidChangeNotification;
        [sections addObject:SGSection(nil, @[karaoke])];
    }
    [sections addObjectsFromArray:@[
        SGSection(nil, parts),
        SGSection(nil, @[
            pageRow(@"Privacy", @"hand.raised", ^UIViewController *{
                return [[SGModPage alloc] initWithTitle:@"Privacy" intro:SGRestartNote sections:@[SGPrivacySection(), SGPrivacyCountersSection()] footer:nil];
            }),
            pageRow(@"Labs", @"testtube.2", ^UIViewController *{ return SGLabsPage(); }),
        ]),
        SGSection(nil, @[
            pageRow(@"All flags", @"flag", ^UIViewController *{ return SGAllFlagsPage(); }),
            mod,
        ]),
    ]];
    return [[SGTaurusSettingsPage alloc] initWithSections:sections];
}

#pragma mark - row in the settings list

@interface SGModSettingsRow : UIControl
@property (nonatomic) BOOL drawer;
@end

@implementation SGModSettingsRow {
    UIImageView *_icon;
    UILabel *_title;
    UIImageView *_chevron;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    _icon = SGSymbolView(@"slider.horizontal.3", 20, UIImageSymbolWeightRegular, 24);
    _title = [UILabel new];
    _title.text = @"SP-ORA settings";
    _title.textColor = UIColor.whiteColor;
    _chevron = SGSymbolView(@"chevron.right", 11, UIImageSymbolWeightSemibold, 12);
    for (UIView *v in @[_icon, _title, _chevron]) [self addSubview:v];
    [self addTarget:self action:@selector(open) forControlEvents:UIControlEventTouchUpInside];
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    _title.font = SGTitleFont();
    CGFloat width = self.bounds.size.width, height = self.bounds.size.height, lead = self.drawer ? 4 : 0;
    _icon.frame = CGRectMake(12 + lead, (height - 24) / 2, 24, 24);
    _title.frame = CGRectMake(48 + lead, 0, width - 96, height);
    _chevron.frame = CGRectMake(width - 24, (height - 12) / 2, 12, 12);
    _chevron.hidden = self.drawer;
}

- (void)setHighlighted:(BOOL)highlighted {
    [super setHighlighted:highlighted];
    self.alpha = highlighted ? 0.5 : 1;
}

static UINavigationController *navigationIn(UIViewController *page) {
    if ([page isKindOfClass:UINavigationController.class]) return (UINavigationController *)page;
    for (UIViewController *child in page.childViewControllers) {
        UINavigationController *found = navigationIn(child);
        if (found) return found;
    }
    return nil;
}

- (void)open {
    UIViewController *owner = nil;
    for (UIResponder *r = self; r && !owner; r = r.nextResponder) {
        if ([r isKindOfClass:UIViewController.class]) owner = (UIViewController *)r;
    }
    UIViewController *presenting = self.drawer ? owner.presentingViewController : nil;
    if (presenting) {
        [presenting dismissViewControllerAnimated:YES completion:^{
            SGShowPage(navigationIn(presenting).topViewController ?: presenting, modSettingsPage());
        }];
        return;
    }
    SGShowPage(owner, modSettingsPage());
}

@end

// The tab bar's controller holds no stack itself; the selected tab's sits among its parent's children.
void SGOpenModSettings(UIView *source) {
    UIViewController *owner = nil;
    for (UIResponder *r = source; r && !owner; r = r.nextResponder) {
        if ([r isKindOfClass:UIViewController.class]) owner = (UIViewController *)r;
    }
    UINavigationController *nav = nil;
    for (UIViewController *page = owner; page && !nav; page = page.parentViewController) nav = navigationIn(page);
    SGShowPage(nav.topViewController ?: SGTopController(), modSettingsPage());
}

static void placeRow(UICollectionView *list, SGModSettingsRow *row) {
    SGAdoptFonts(list, row);
    CGFloat bottom = list.contentSize.height;
    row.hidden = !row.drawer && bottom <= 0;
    row.frame = CGRectMake(0, row.drawer ? -kRowHeight : bottom, list.bounds.size.width, kRowHeight);

    UIEdgeInsets inset = list.contentInset;
    NSValue *applied = objc_getAssociatedObject(list, &kInsetKey);
    if (applied && UIEdgeInsetsEqualToEdgeInsets(inset, applied.UIEdgeInsetsValue)) return;
    if (row.drawer) inset.top += kRowHeight;
    else inset.bottom += kRowHeight;
    objc_setAssociatedObject(list, &kInsetKey, [NSValue valueWithUIEdgeInsets:inset], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    list.contentInset = inset;
}

static SGModSettingsRow *ensureDrawerRow(UICollectionView *list) {
    SGModSettingsRow *row = objc_getAssociatedObject(list, &kRowKey);
    if (!row) {
        row = [[SGModSettingsRow alloc] initWithFrame:CGRectZero];
        row.drawer = YES;
        objc_setAssociatedObject(list, &kRowKey, row, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (row.superview != list) [list addSubview:row];
    return row;
}

static UIViewController *settingsListIn(UIViewController *page, Class kind) {
    if ([page isKindOfClass:kind]) return page;
    for (UIViewController *child in page.childViewControllers) {
        UIViewController *found = settingsListIn(child, kind);
        if (found) return found;
    }
    return nil;
}

static BOOL isSettingsRoot(UIViewController *list) {
    for (UIViewController *page in list.navigationController.viewControllers) {
        UIViewController *found = settingsListIn(page, list.class);
        if (found) return found == list;
    }
    return YES;
}

%hook _TtC21Settings_PlatformImpl26SettingsListViewController
- (void)viewDidLayoutSubviews {
    %orig;
    BOOL root = isSettingsRoot((UIViewController *)self);
    for (UIView *sub in ((UIViewController *)self).view.subviews) {
        if (![sub isKindOfClass:UICollectionView.class]) continue;
        SGModSettingsRow *row = objc_getAssociatedObject(sub, &kRowKey);
        if (!root) {
            [row removeFromSuperview];
            objc_setAssociatedObject(sub, &kRowKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            continue;
        }
        if (row) continue;
        row = [[SGModSettingsRow alloc] initWithFrame:CGRectZero];
        objc_setAssociatedObject(sub, &kRowKey, row, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [sub addSubview:row];
    }
}
%end

static UIColor *planBadgeColor(void) {
    if (!SGRedesignedUI()) return SGGreen();
    NSInteger rgb = SGInt(@"spotifyglass.redesign.accent", 0x37F200);
    if (rgb < 0 || rgb > 0xFFFFFF) return SGGreen();
    return [UIColor colorWithRed:((rgb >> 16) & 0xFF) / 255.0
                           green:((rgb >> 8) & 0xFF) / 255.0
                            blue:(rgb & 0xFF) / 255.0 alpha:1];
}

static __weak UIView *sg_drawerRoot;
static char kPlanBadgeLabelKey;

static NSString *sidebarBadgeText(void) {
    NSString *text = [NSUserDefaults.standardUserDefaults stringForKey:SGKeySidebarBadgeText];
    return text.length ? text : @"Taurus";
}

static BOOL isSidebarBadgeText(NSString *text) {
    return [text isEqualToString:@"Spotify Free"] || [text isEqualToString:@"Taurine"]
        || [text isEqualToString:@"Taurus"] || [text isEqualToString:sidebarBadgeText()];
}

static BOOL isDrawerBadgeLabel(UILabel *label) {
    for (UIView *view = label; view; view = view.superview) {
        if (view == sg_drawerRoot ||
            [NSStringFromClass(view.class) containsString:@"SideDrawerListCollectionView"]) return YES;
    }
    return NO;
}

static BOOL isPlanBadgeLabel(UILabel *label) {
    return objc_getAssociatedObject(label, &kPlanBadgeLabelKey) != nil || isSidebarBadgeText(label.text);
}

static void stylePlanBadgeLabel(UILabel *label) {
    UIColor *color = planBadgeColor();
    CGFloat red = 0, green = 0, blue = 0, alpha = 0;
    [color getRed:&red green:&green blue:&blue alpha:&alpha];
    NSString *text = sidebarBadgeText();
    if (![label.text isEqualToString:text]) label.text = text;
    label.textColor = (0.2126 * red + 0.7152 * green + 0.0722 * blue) > 0.55 ? UIColor.blackColor : UIColor.whiteColor;
    label.backgroundColor = color;
    label.layer.backgroundColor = color.CGColor;
    label.layer.cornerRadius = MIN(8, CGRectGetHeight(label.bounds) / 2);
    label.clipsToBounds = YES;
    objc_setAssociatedObject(label, &kPlanBadgeLabelKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);

    CGRect labelBounds = label.bounds;
    for (UIView *badge = label.superview; badge && badge != sg_drawerRoot; badge = badge.superview) {
        CGRect labelFrame = [label convertRect:labelBounds toView:badge];
        if (badge.bounds.size.width > CGRectGetWidth(labelFrame) + 80 ||
            badge.bounds.size.height > CGRectGetHeight(labelFrame) + 32) break;
        badge.backgroundColor = color;
        badge.layer.backgroundColor = color.CGColor;
        badge.layer.cornerRadius = MIN(8, CGRectGetHeight(badge.bounds) / 2);
        badge.layer.masksToBounds = YES;
    }
}

static void updatePlanBadge(UIView *root) {
    SGForEachView(root, ^(UIView *view) {
        if (![view isKindOfClass:UILabel.class]) return;
        UILabel *label = (UILabel *)view;
        if (!isPlanBadgeLabel(label)) return;
        stylePlanBadgeLabel(label);
    });
}

%hook UILabel
- (void)setText:(NSString *)text {
    %orig;
    if (![text isEqualToString:@"Spotify Free"] && ![text isEqualToString:@"Taurine"] &&
        ![text isEqualToString:@"Taurus"]) return;
    if (!isDrawerBadgeLabel(self)) return;
    stylePlanBadgeLabel(self);
}
%end

// Keep the drawer's plan badge and the Taurus settings row current as Spotify rebuilds its view.
%hook _TtC23SideDrawer_ListPageImpl18ListViewController
- (void)viewDidLayoutSubviews {
    %orig;
    sg_drawerRoot = ((UIViewController *)self).view;
    updatePlanBadge(sg_drawerRoot);
    SGForEachView(sg_drawerRoot, ^(UIView *view) {
        if (![view isKindOfClass:UICollectionView.class] ||
            ![NSStringFromClass(view.class) containsString:@"SideDrawerListCollectionView"]) return;
        ensureDrawerRow((UICollectionView *)view);
    });
}
%end

// The lists lay out after their controllers and again whenever their content changes.
%hook UICollectionView
- (void)layoutSubviews {
    %orig;
    SGModSettingsRow *row = objc_getAssociatedObject(self, &kRowKey);
    BOOL drawerList = [NSStringFromClass(self.class) containsString:@"SideDrawerListCollectionView"];
    if (drawerList) updatePlanBadge(self);
    if (!row && drawerList)
        row = ensureDrawerRow(self);
    if (row && row.superview != self) [self addSubview:row];
    if (row) placeRow(self, row);
}
%end

%ctor {
    %init;
    [NSNotificationCenter.defaultCenter addObserverForName:SGSidebarBadgeTextDidChangeNotification object:nil queue:NSOperationQueue.mainQueue
                                                usingBlock:^(NSNotification *note) {
        if (sg_drawerRoot) updatePlanBadge(sg_drawerRoot);
    }];
    SGRequireClasses(@[@"_TtC21Settings_PlatformImpl26SettingsListViewController", @"_TtC23SideDrawer_ListPageImpl18ListViewController"]);
    SGRegisterPages();
    SGCheckSigningOnce();
}
