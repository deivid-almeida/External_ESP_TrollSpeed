#import <notify.h>

#import "HUDHelper.h"
#import "MainApplication.h"
#import "RootViewController.h"
#import "UIApplication+Private.h"

static const CGFloat _gAuthorLabelBottomConstraintConstantCompact = -20.f;
static const CGFloat _gAuthorLabelBottomConstraintConstantRegular = -80.f;

@implementation RootViewController {
    UIButton *mainButton;
    UILabel *authorLabel;
    NSLayoutConstraint *authorLabelBottomConstraint;
    BOOL isRemoteHUDActive;
    int hudNotifyToken;
    BOOL hasHudNotifyToken;
}

- (BOOL)isHUDEnabled {
    return IsHUDEnabled();
}

- (void)setHUDEnabled:(BOOL)enabled {
    SetHUDEnabled(enabled);
}

- (void)loadView {
    CGRect bounds = UIScreen.mainScreen.bounds;

    self.view = [[UIView alloc] initWithFrame:bounds];
    self.view.backgroundColor = [UIColor colorWithRed:0.0f green:0.0f blue:0.0f alpha:0.580f];

    self.backgroundView = [[UIView alloc] initWithFrame:bounds];
    self.backgroundView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.backgroundView.backgroundColor = [UIColor colorWithDynamicProvider:^UIColor * _Nonnull(UITraitCollection * _Nonnull traitCollection) {
        if ([traitCollection userInterfaceStyle] == UIUserInterfaceStyleDark) {
            return [UIColor colorWithRed:28.0 / 255.0 green:74.0 / 255.0 blue:82.0 / 255.0 alpha:1.0];
        }
        return [UIColor colorWithRed:26.0 / 255.0 green:188.0 / 255.0 blue:156.0 / 255.0 alpha:1.0];
    }];
    [self.view addSubview:self.backgroundView];

    mainButton = [UIButton buttonWithType:UIButtonTypeSystem];
    [mainButton setTintColor:[UIColor whiteColor]];
    [mainButton addTarget:self action:@selector(tapMainButton:) forControlEvents:UIControlEventTouchUpInside];

    if (@available(iOS 15.0, *)) {
        UIButtonConfiguration *config = [UIButtonConfiguration tintedButtonConfiguration];
        [config setTitleTextAttributesTransformer:^NSDictionary <NSAttributedStringKey, id> * _Nonnull(NSDictionary <NSAttributedStringKey, id> * _Nonnull textAttributes) {
            NSMutableDictionary *newAttributes = [textAttributes mutableCopy];
            newAttributes[NSFontAttributeName] = [UIFont boldSystemFontOfSize:32.0];
            return newAttributes;
        }];
        [config setCornerStyle:UIButtonConfigurationCornerStyleLarge];
        [mainButton setConfiguration:config];
    } else {
        [mainButton.titleLabel setFont:[UIFont boldSystemFontOfSize:32.0]];
    }
    [self.backgroundView addSubview:mainButton];

    UILayoutGuide *safeArea = self.backgroundView.safeAreaLayoutGuide;
    [mainButton setTranslatesAutoresizingMaskIntoConstraints:NO];
    [NSLayoutConstraint activateConstraints:@[
        [mainButton.centerXAnchor constraintEqualToAnchor:safeArea.centerXAnchor],
        [mainButton.centerYAnchor constraintEqualToAnchor:self.backgroundView.centerYAnchor],
    ]];

    authorLabel = [[UILabel alloc] init];
    [authorLabel setNumberOfLines:0];
    [authorLabel setTextAlignment:NSTextAlignmentCenter];
    [authorLabel setTextColor:[UIColor whiteColor]];
    [authorLabel setFont:[UIFont systemFontOfSize:14.0]];
    [self.backgroundView addSubview:authorLabel];

    authorLabelBottomConstraint = [authorLabel.bottomAnchor constraintEqualToAnchor:safeArea.bottomAnchor constant:_gAuthorLabelBottomConstraintConstantRegular];
    [authorLabel setTranslatesAutoresizingMaskIntoConstraints:NO];
    [NSLayoutConstraint activateConstraints:@[
        authorLabelBottomConstraint,
        [authorLabel.centerXAnchor constraintEqualToAnchor:safeArea.centerXAnchor],
    ]];

    UITapGestureRecognizer *authorTapGesture = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(tapAuthorLabel:)];
    [authorLabel setUserInteractionEnabled:YES];
    [authorLabel addGestureRecognizer:authorTapGesture];

    [self verticalSizeClassUpdated];
    [self reloadMainButtonState];
}

- (void)viewDidLoad {
    [super viewDidLoad];

#pragma push_macro("weak")
#undef weak
    __weak __typeof__(self) weakSelf = self;
    uint32_t status = notify_register_dispatch(NOTIFY_DESTROY_HUD, &hudNotifyToken, dispatch_get_main_queue(), ^(int token) {
        __strong __typeof__(self) strongSelf = weakSelf;
        if (!strongSelf) return;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.2 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            [strongSelf reloadMainButtonState];
        });
    });
    hasHudNotifyToken = (status == NOTIFY_STATUS_OK);
#pragma pop_macro("weak")
}

- (void)dealloc {
    if (hasHudNotifyToken) {
        notify_cancel(hudNotifyToken);
        hasHudNotifyToken = NO;
    }
}

- (void)reloadMainButtonState {
    isRemoteHUDActive = [self isHUDEnabled];

    static NSAttributedString *hintAttributedString = nil;
    static NSAttributedString *creditsAttributedString = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        NSDictionary *defaultAttributes = @{
            NSForegroundColorAttributeName: [UIColor whiteColor],
            NSFontAttributeName: [UIFont systemFontOfSize:14],
        };

        NSMutableParagraphStyle *creditsParaStyle = [[NSMutableParagraphStyle alloc] init];
        creditsParaStyle.lineHeightMultiple = 1.2;
        creditsParaStyle.alignment = NSTextAlignmentCenter;

        NSDictionary *creditsAttributes = @{
            NSForegroundColorAttributeName: [UIColor whiteColor],
            NSFontAttributeName: [UIFont systemFontOfSize:14],
            NSParagraphStyleAttributeName: creditsParaStyle,
        };

        NSString *hintText = NSLocalizedString(@"You can quit this app now.\nThe HUD will persist on your screen.", nil);
        hintAttributedString = [[NSAttributedString alloc] initWithString:hintText attributes:defaultAttributes];

        NSString *creditsText = NSLocalizedString(@"Telegram: @Flork0", nil);
        creditsAttributedString = [[NSAttributedString alloc] initWithString:creditsText attributes:creditsAttributes];
    });

    NSString *buttonTitle = isRemoteHUDActive ? NSLocalizedString(@"Exit HUD", nil) : NSLocalizedString(@"Open HUD", nil);
    if (@available(iOS 15.0, *)) {
        UIButtonConfiguration *config = mainButton.configuration ?: [UIButtonConfiguration tintedButtonConfiguration];
        config.title = buttonTitle;
        mainButton.configuration = config;
    } else {
        [mainButton setTitle:buttonTitle forState:UIControlStateNormal];
    }
    [authorLabel setAttributedText:(isRemoteHUDActive ? hintAttributedString : creditsAttributedString)];
}

- (void)tapAuthorLabel:(UITapGestureRecognizer *)sender {
    if (isRemoteHUDActive) {
        return;
    }
    NSURL *repoURL = [NSURL URLWithString:@"https://t.me/Flork0"];
    if (repoURL) {
        [[UIApplication sharedApplication] openURL:repoURL options:@{} completionHandler:nil];
    }
}

- (void)tapMainButton:(UIButton *)sender {
    BOOL currentlyEnabled = [self isHUDEnabled];
    [self setHUDEnabled:!currentlyEnabled];
    [self reloadMainButtonState];

    [self.backgroundView setUserInteractionEnabled:NO];
#pragma push_macro("weak")
#undef weak
    __weak __typeof__(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        __strong __typeof__(self) strongSelf = weakSelf;
        if (!strongSelf) return;
        [strongSelf reloadMainButtonState];
        strongSelf.backgroundView.userInteractionEnabled = YES;
    });
#pragma pop_macro("weak")
}

- (void)verticalSizeClassUpdated {
    UIUserInterfaceSizeClass verticalClass = self.traitCollection.verticalSizeClass;
    CGFloat constant = (verticalClass == UIUserInterfaceSizeClassCompact)
        ? _gAuthorLabelBottomConstraintConstantCompact
        : _gAuthorLabelBottomConstraintConstantRegular;
    [authorLabelBottomConstraint setConstant:constant];
}

- (void)traitCollectionDidChange:(UITraitCollection *)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    [self verticalSizeClassUpdated];
}

@end
