#import "esp.h"
#include <cmath>

// Se GetNickName estiver em GameLogic.h ou utf.h, inclua o header correto aqui:
// #import "../Core/GameLogic.h"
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
