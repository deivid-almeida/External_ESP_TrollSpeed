#import "esp.h"
#include <cmath>

// Se GetNickName estiver declarada em outro header do seu projeto (ex.: GameLogic.h ou utf.h),
// inclua esse header aqui para usar a implementação real diretamente.
#ifdef __cplusplus
extern "C" {
#endif
NSString *GetNickName(uint64_t pawnObject) __attribute__((weak));
#ifdef __cplusplus
}
#endif

#define sWidth  CGRectGetWidth([UIScreen mainScreen].bounds)
#define sHeight CGRectGetHeight([UIScreen mainScreen].bounds)

namespace {
    constexpr uint64_t kInvalidModuleBase = UINT64_MAX;
    constexpr uint64_t kMainCameraTransformOffset = 0x2B0;
    constexpr uint64_t kPlayerListOffset = 0xC8;
    constexpr uint64_t kPlayerArrayOffset = 0x28;
    constexpr uint64_t kPlayerCountOffset = 0x18;
    constexpr uint64_t kPlayerItemsOffset = 0x20;
}

@interface ESP_View ()
@property (nonatomic, strong) NSMutableArray<CALayer *> *boxLayers;
@property (nonatomic, strong) NSMutableArray<CATextLayer *> *nameLayers;
@property (nonatomic, strong) NSMutableArray<CALayer *> *hpBgLayers;
@property (nonatomic, strong) NSMutableArray<CALayer *> *hpFillLayers;
@property (nonatomic, strong) CADisplayLink *displayLink;
@property (nonatomic, strong) CADisplayLink *displayLinkDATA;
@property (nonatomic, copy) NSArray<NSValue *> *boxesData;
@property (nonatomic, copy) NSArray<NSString *> *namesData;
@property (nonatomic, assign) HUDSettings settings;
@property (nonatomic, assign) BOOL isShuttingDown;
@end

static uint64_t s_moduleBase = kInvalidModuleBase;

@implementation ESP_View

static HUDSettings DefaultHUDSettings(void) {
    HUDSettings cfg;
    cfg.showBoxes = YES;
    cfg.showNames = YES;
    cfg.showHealth = YES;
    cfg.filterTeammates = YES;
    cfg.maxDistance = 220.0f;
    cfg.dataFPS = 30;
    return cfg;
}

+ (NSString *)configFilePath {
    NSArray<NSString *> *paths = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES);
    NSString *docsDir = paths.firstObject ?: NSTemporaryDirectory();
    return [docsDir stringByAppendingPathComponent:@"trollspeed_hud_config.json"];
}

- (void)reloadSettings {
    HUDSettings cfg = DefaultHUDSettings();
    NSString *path = [[self class] configFilePath];
    NSData *data = [NSData dataWithContentsOfFile:path];

    if (data.length > 0) {
        NSError *error = nil;
        id obj = [NSJSONSerialization JSONObjectWithData:data options:0 error:&error];
        if (!error && [obj isKindOfClass:[NSDictionary class]]) {
            NSDictionary *dict = (NSDictionary *)obj;
            if ([dict[@"showBoxes"] respondsToSelector:@selector(boolValue)]) {
                cfg.showBoxes = [dict[@"showBoxes"] boolValue];
            }
            if ([dict[@"showNames"] respondsToSelector:@selector(boolValue)]) {
                cfg.showNames = [dict[@"showNames"] boolValue];
            }
            if ([dict[@"showHealth"] respondsToSelector:@selector(boolValue)]) {
                cfg.showHealth = [dict[@"showHealth"] boolValue];
            }
            if ([dict[@"filterTeammates"] respondsToSelector:@selector(boolValue)]) {
                cfg.filterTeammates = [dict[@"filterTeammates"] boolValue];
            }
            if ([dict[@"maxDistance"] respondsToSelector:@selector(floatValue)]) {
                float dist = [dict[@"maxDistance"] floatValue];
                if (dist > 0.0f && dist <= 5000.0f) {
                    cfg.maxDistance = dist;
                }
            }
            if ([dict[@"dataFPS"] respondsToSelector:@selector(integerValue)]) {
                NSInteger fps = [dict[@"dataFPS"] integerValue];
                if (fps >= 10 && fps <= 120) {
                    cfg.dataFPS = fps;
                }
            }
        }
    }

    self.settings = cfg;

    if (self.displayLinkDATA) {
        if (@available(iOS 10.0, *)) {
            self.displayLinkDATA.preferredFramesPerSecond = self.settings.dataFPS;
        }
    }
}

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        _boxLayers = [NSMutableArray array];
        _nameLayers = [NSMutableArray array];
        _hpBgLayers = [NSMutableArray array];
        _hpFillLayers = [NSMutableArray array];
        _boxesData = @[];
        _namesData = @[];
        _isShuttingDown = NO;

        self.backgroundColor = [UIColor clearColor];
        self.userInteractionEnabled = NO;
        [self reloadSettings];

        static dispatch_once_t onceToken;
        dispatch_once(&onceToken, ^{
            s_moduleBase = static_cast<uint64_t>(GetGameModule_Base("freefireth"));
        });

        self.displayLink = [CADisplayLink displayLinkWithTarget:self selector:@selector(updateBoxes)];
        [self.displayLink addToRunLoop:[NSRunLoop mainRunLoop] forMode:NSRunLoopCommonModes];

        self.displayLinkDATA = [CADisplayLink displayLinkWithTarget:self selector:@selector(update_data)];
        if (@available(iOS 10.0, *)) {
            self.displayLinkDATA.preferredFramesPerSecond = self.settings.dataFPS;
        }
        [self.displayLinkDATA addToRunLoop:[NSRunLoop mainRunLoop] forMode:NSRunLoopCommonModes];
    }
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    if (self.isShuttingDown) return;
    if (self.superview && !CGRectEqualToRect(self.frame, self.superview.bounds)) {
        self.frame = self.superview.bounds;
    }
    [self updateBoxes];
}

- (void)setBoxes:(NSArray<NSValue *> *)boxes {
    [self setBoxes:boxes names:@[]];
}

- (void)setBoxes:(NSArray<NSValue *> *)boxes names:(NSArray<NSString *> *)names {
    if (self.isShuttingDown) return;
    _boxesData = [boxes copy];
    _namesData = [names copy];
    [self updateBoxes];
}

- (void)ensureLayerPoolCount:(NSUInteger)count {
    while (self.boxLayers.count < count) {
        CALayer *boxLayer = [CALayer layer];
        boxLayer.borderColor = [UIColor colorWithRed:1.0 green:0.0 blue:0.0 alpha:0.85].CGColor;
        boxLayer.borderWidth = 1.5;
        boxLayer.cornerRadius = 2.0;
        [self.layer addSublayer:boxLayer];
        [self.boxLayers addObject:boxLayer];

        CATextLayer *nameLayer = [CATextLayer layer];
        nameLayer.fontSize = 11.0;
        nameLayer.alignmentMode = kCAAlignmentCenter;
        nameLayer.foregroundColor = [UIColor whiteColor].CGColor;
        nameLayer.contentsScale = [UIScreen mainScreen].scale;
        nameLayer.wrapped = NO;
        [self.layer addSublayer:nameLayer];
        [self.nameLayers addObject:nameLayer];

        CALayer *hpBg = [CALayer layer];
        hpBg.backgroundColor = [UIColor colorWithWhite:0.0 alpha:0.65].CGColor;
        [self.layer addSublayer:hpBg];
        [self.hpBgLayers addObject:hpBg];

        CALayer *hpFill = [CALayer layer];
        hpFill.backgroundColor = [UIColor greenColor].CGColor;
        [hpBg addSublayer:hpFill];
        [self.hpFillLayers addObject:hpFill];
    }
}

- (void)updateBoxes {
    if (self.isShuttingDown || !self.window) return;

    NSUInteger count = self.boxesData.count;
    [self ensureLayerPoolCount:count];

    HUDSettings cfg = self.settings;

    [CATransaction begin];
    [CATransaction setDisableActions:YES];

    for (NSUInteger i = 0; i < self.boxLayers.count; i++) {
        CALayer *boxLayer = self.boxLayers[i];
        CATextLayer *nameLayer = self.nameLayers[i];
        CALayer *hpBg = self.hpBgLayers[i];
        CALayer *hpFill = self.hpFillLayers[i];

        if (i < count) {
            ESPBox box{};
            [self.boxesData[i] getValue:&box];

            boxLayer.hidden = !cfg.showBoxes;
            if (cfg.showBoxes) {
                boxLayer.frame = CGRectMake(box.pos.x, box.pos.y, box.width, box.height);
            }

            NSString *boxName = (i < self.namesData.count) ? self.namesData[i] : @"";
            nameLayer.hidden = !cfg.showNames || (boxName.length == 0);
            if (!nameLayer.hidden) {
                nameLayer.string = boxName;
                CGFloat labelWidth = MAX(box.width + 24.0, 70.0);
                nameLayer.frame = CGRectMake(box.pos.x + (box.width - labelWidth) * 0.5,
                                             box.pos.y - 15.0,
                                             labelWidth,
                                             14.0);
            }

            hpBg.hidden = !cfg.showHealth || (box.maxHP <= 0);
            if (!hpBg.hidden) {
                CGFloat ratio = static_cast<CGFloat>(box.curHP) / static_cast<CGFloat>(box.maxHP);
                ratio = MAX(0.0, MIN(1.0, ratio));

                CGFloat barWidth = 3.0;
                CGFloat barX = box.pos.x - (barWidth + 2.0);
                hpBg.frame = CGRectMake(barX, box.pos.y, barWidth, box.height);
                hpFill.frame = CGRectMake(0.0, box.height * (1.0 - ratio), barWidth, box.height * ratio);

                if (ratio > 0.5) {
                    hpFill.backgroundColor = [UIColor greenColor].CGColor;
                } else if (ratio > 0.25) {
                    hpFill.backgroundColor = [UIColor yellowColor].CGColor;
                } else {
                    hpFill.backgroundColor = [UIColor redColor].CGColor;
                }
            }
        } else {
            boxLayer.hidden = YES;
            nameLayer.hidden = YES;
            hpBg.hidden = YES;
        }
    }

    [CATransaction commit];
}

- (void)shutdown {
    if (self.isShuttingDown) return;
    self.isShuttingDown = YES;

    [self.displayLink invalidate];
    [self.displayLinkDATA invalidate];
    self.displayLink = nil;
    self.displayLinkDATA = nil;
    _boxesData = nil;
    _namesData = nil;

    for (CALayer *layer in self.boxLayers) {
        [layer removeFromSuperlayer];
    }
    for (CALayer *layer in self.nameLayers) {
        [layer removeFromSuperlayer];
    }
    for (CALayer *layer in self.hpBgLayers) {
        [layer removeFromSuperlayer];
    }

    [self.boxLayers removeAllObjects];
    [self.nameLayers removeAllObjects];
    [self.hpBgLayers removeAllObjects];
    [self.hpFillLayers removeAllObjects];

    [[NSNotificationCenter defaultCenter] removeObserver:self];
    [self removeFromSuperview];
}

- (void)dealloc {
    [self shutdown];
}

- (void)update_data {
    if (self.isShuttingDown || s_moduleBase == 0 || s_moduleBase == kInvalidModuleBase) {
        return;
    }

    uint64_t matchGame = getMatchGame(s_moduleBase);
    if (!isValidPtr(matchGame)) {
        [self setBoxes:@[] names:@[]];
        return;
    }

    uint64_t camera = CameraMain(matchGame);
    uint64_t match = getMatch(matchGame);
    if (!isValidPtr(camera) || !isValidPtr(match)) {
        [self setBoxes:@[] names:@[]];
        return;
    }

    uint64_t myPawnObject = getLocalPlayer(match);
    if (!isValidPtr(myPawnObject)) {
        [self setBoxes:@[] names:@[]];
        return;
    }

    uint64_t mainCameraTransform = 0;
    if (!TryReadAddr(myPawnObject + kMainCameraTransformOffset, mainCameraTransform) || !isValidPtr(mainCameraTransform)) {
        [self setBoxes:@[] names:@[]];
        return;
    }

    Vector3 myLocation = getPositionExt(mainCameraTransform);

    uint64_t playerList = 0;
    uint64_t tValue = 0;
    int32_t countValue = 0;

    if (!TryReadAddr(match + kPlayerListOffset, playerList) || !isValidPtr(playerList) ||
        !TryReadAddr(playerList + kPlayerArrayOffset, tValue) || !isValidPtr(tValue) ||
        !TryReadAddr(tValue + kPlayerCountOffset, countValue) || countValue <= 0) {
        [self setBoxes:@[] names:@[]];
        return;
    }

    if (countValue > 128) {
        countValue = 128;
    }

    float *matrix = GetViewMatrix(camera);
    if (!matrix) {
        [self setBoxes:@[] names:@[]];
        return;
    }

    const CGFloat screenW = sWidth;
    const CGFloat screenH = sHeight;
    const float maxDist = self.settings.maxDistance;
    const BOOL filterTeammates = self.settings.filterTeammates;

    NSMutableArray<NSValue *> *boxesMutable = [NSMutableArray arrayWithCapacity:static_cast<NSUInteger>(countValue)];
    NSMutableArray<NSString *> *namesMutable = [NSMutableArray arrayWithCapacity:static_cast<NSUInteger>(countValue)];

    for (int32_t i = 0; i < countValue; i++) {
        uint64_t pawnObject = 0;
        if (!TryReadAddr(tValue + kPlayerItemsOffset + static_cast<uint64_t>(i) * 8ULL, pawnObject) ||
            !isValidPtr(pawnObject) || pawnObject == myPawnObject) {
            continue;
        }

        if (filterTeammates && isLocalTeamMate(myPawnObject, pawnObject)) {
            continue;
        }

        Vector3 headLocation = getPositionExt(getHead(pawnObject));
        headLocation.y += 0.2f;

        const float dist = Vector3::Distance(myLocation, headLocation);
        if (dist <= 0.0f || dist > maxDist) {
            continue;
        }

        Vector3 rightToePos = getPositionExt(getRightToeNode(pawnObject));
        Vector3 w2sHead = WorldToScreen(headLocation, matrix, screenW, screenH);
        Vector3 w2sToe = WorldToScreen(rightToePos, matrix, screenW, screenH);

        const float boxHeight = std::fabs(w2sHead.y - w2sToe.y);
        if (boxHeight < 2.0f || boxHeight > screenH * 1.5f) {
            continue;
        }

        const float boxWidth = boxHeight * 0.5f;
        const float x = w2sHead.x - boxWidth * 0.5f;
        const float y = w2sHead.y;

        NSString *name = @"";
        if (self.settings.showNames && GetNickName != NULL) {
            name = GetNickName(pawnObject) ?: @"";
        }
        int curHP = self.settings.showHealth ? get_CurHP(pawnObject) : 0;
        int maxHP = self.settings.showHealth ? get_MaxHP(pawnObject) : 0;

        ESPBox espBox{};
        espBox.pos = Vector3(x, y, 0.0f);
        espBox.width = boxWidth;
        espBox.height = boxHeight;
        espBox.curHP = curHP;
        espBox.maxHP = maxHP;

        NSValue *val = [NSValue valueWithBytes:&espBox objCType:@encode(ESPBox)];
        [boxesMutable addObject:val];
        [namesMutable addObject:name];
    }

    [self setBoxes:boxesMutable names:namesMutable];
}

@end
