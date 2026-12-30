#import <notify.h>
#import <unistd.h>
#import "rootless.h"
#import <mach-o/dyld.h>
#import <sys/utsname.h>
#import <objc/runtime.h>

#import "HUDHelper.h"
#import "TSEventFetcher.h"
#import "BackboardServices.h"
#import "AXEventRepresentation.h"
#import "UIApplication+Private.h"

NSString *mDeviceModel(void) {
    struct utsname systemInfo;
    uname(&systemInfo);
    return [NSString stringWithCString:systemInfo.machine encoding:NSUTF8StringEncoding];
}

void _HUDEventCallback(void *target, void *refcon, IOHIDServiceRef service, IOHIDEventRef event) {
    static UIApplication *app = [UIApplication sharedApplication];

    if (@available(iOS 15.1, *)) {
    } else {
        [app _enqueueHIDEvent:event];
    }

    BOOL isExactly15 = NO;
    static NSOperatingSystemVersion version = [[NSProcessInfo processInfo] operatingSystemVersion];
    if (version.majorVersion == 15 && version.minorVersion == 0 && version.patchVersion == 0) {
        NSString *deviceModel = mDeviceModel();
        if (![deviceModel hasPrefix:@"iPhone13,"] && ![deviceModel hasPrefix:@"iPhone14,"]) {
            isExactly15 = YES;
        }
    }

    BOOL shouldUseAXEvent = NO;
    if (@available(iOS 15.0, *)) {
        shouldUseAXEvent = !isExactly15;
    }

    if (shouldUseAXEvent) {
        static Class AXEventRepresentationCls = nil;
        static dispatch_once_t onceToken;
        dispatch_once(&onceToken, ^{
            [[NSBundle bundleWithPath:@"/System/Library/PrivateFrameworks/AccessibilityUtilities.framework"] load];
            AXEventRepresentationCls = objc_getClass("AXEventRepresentation");
        });

        AXEventRepresentation *rep = [AXEventRepresentationCls representationWithHIDEvent:event hidStreamIdentifier:@"UIApplicationEvents"];

        dispatch_async(dispatch_get_main_queue(), ^{
            static UIWindow *keyWindow = nil;
            static dispatch_once_t windowOnceToken;
            dispatch_once(&windowOnceToken, ^{
                keyWindow = [[app windows] firstObject];
            });

            UIView *keyView = [keyWindow hitTest:[rep location] withEvent:nil];

            UITouchPhase phase = UITouchPhaseEnded;
            if ([rep isTouchDown]) {
                phase = UITouchPhaseBegan;
            } else if ([rep isMove]) {
                phase = UITouchPhaseMoved;
            } else if ([rep isCancel]) {
                phase = UITouchPhaseCancelled;
            } else if ([rep isLift] || [rep isInRange] || [rep isInRangeLift]) {
                phase = UITouchPhaseEnded;
            }

            NSInteger pointerId = [[[[rep handInfo] paths] firstObject] pathIdentity];
            if (pointerId > 0) {
                [TSEventFetcher receiveAXEventID:MIN(MAX(pointerId, 1), 98)
                              atGlobalCoordinate:[rep location]
                                  withTouchPhase:phase
                                        inWindow:keyWindow
                                          onView:keyView];
            }
        });
    }
}

int main(int argc, char *argv[]) {
    @autoreleasepool {
        if (argc <= 1) {
            return UIApplicationMain(argc, argv, @"MainApplication", @"MainApplicationDelegate");
        }

        if (strcmp(argv[1], "-hud") == 0) {
            pid_t pid = getpid();
            NSString *pidFilePath = ROOT_PATH_NS(PID_PATH);

            NSString *pidString = [NSString stringWithFormat:@"%d", pid];
            NSError *writeErr = nil;
            BOOL ok = [pidString writeToFile:pidFilePath
                               atomically:YES
                                 encoding:NSUTF8StringEncoding
                                    error:&writeErr];
            NSLog(@"[HUDApp] pid=%d path=%@ writeOK=%d err=%@", pid, pidFilePath, ok, writeErr);

            [UIScreen initialize];
            CFRunLoopGetCurrent();

            GSInitialize();
            BKSDisplayServicesStart();
            UIApplicationInitialize();

            Class appCls = objc_getClass("HUDMainApplication");
            Class delCls = objc_getClass("HUDMainApplicationDelegate");
            NSLog(@"[HUDApp] appCls=%@ delCls=%@", appCls, delCls);

            UIApplicationInstantiateSingleton(appCls);
            static id<UIApplicationDelegate> appDelegate = [[delCls alloc] init];
            [UIApplication.sharedApplication setDelegate:appDelegate];
            [UIApplication.sharedApplication _accessibilityInit];

            [NSRunLoop currentRunLoop];
            BKSHIDEventRegisterEventCallback(_HUDEventCallback);

            if (@available(iOS 15.0, *)) {
                GSEventInitialize(0);
                GSEventPushRunLoopMode(kCFRunLoopDefaultMode);
            }

            [UIApplication.sharedApplication __completeAndRunAsPlugin];

            static int _destroyHudToken;
            notify_register_dispatch(NOTIFY_DESTROY_HUD, &_destroyHudToken, dispatch_get_main_queue(), ^(int token) {
                notify_cancel(token);
                unlink([pidFilePath UTF8String]);
                CFRunLoopStop(CFRunLoopGetMain());
                _exit(EXIT_SUCCESS);
            });

            static int _springboardBootToken;
            notify_register_dispatch("SBSpringBoardDidLaunchNotification", &_springboardBootToken, dispatch_get_main_queue(), ^(int token) {
                notify_cancel(token);
                unlink([pidFilePath UTF8String]);
                SetHUDEnabled(YES);
                CFRunLoopStop(CFRunLoopGetMain());
                _exit(EXIT_SUCCESS);
            });

            CFRunLoopRun();
            unlink([pidFilePath UTF8String]);
            return EXIT_SUCCESS;
        }
    }
}
