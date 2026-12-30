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
