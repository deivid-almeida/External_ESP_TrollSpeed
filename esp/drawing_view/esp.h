#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import "../Core/GameLogic.h"

struct HUDSettings {
    BOOL showBoxes;
    BOOL showNames;
    BOOL showHealth;
    BOOL filterTeammates;
    float maxDistance;
    NSInteger dataFPS;
};

struct ESPBox {
    Vector3 pos;
    CGFloat width;
    CGFloat height;
    int curHP;
    int maxHP;
    __unsafe_unretained NSString *name;
};

@interface ESP_View : UIView

- (instancetype)initWithFrame:(CGRect)frame;
- (void)setBoxes:(NSArray<NSValue *> *)boxes;
- (void)updateBoxes;
- (void)update_data;
- (void)reloadSettings;
- (void)shutdown;

@end
