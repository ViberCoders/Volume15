#import <UIKit/UIKit.h>
#import "V15HUD.h"
#import "V15Preferences.h"

// Never takes a touch, and may be drawn over the lock screen.
@interface V15Window : UIWindow
@end

@implementation V15Window
- (BOOL)pointInside:(CGPoint)point withEvent:(UIEvent *)event { return NO; }
- (BOOL)_ignoresHitTest { return YES; }
- (BOOL)_canBecomeKeyWindow { return NO; }
@end

@interface UIWindow (V15)
- (void)_setSecure:(BOOL)secure;
@end

@interface UIApplication (V15HUD)
- (NSInteger)activeInterfaceOrientation;
@end

#define kSteps 16
static const CGFloat kDot = 6.5, kPitch = 8.5, kIcon = 16, kGap = 4;

static V15Window *gWindow;
static UIView *gRotor;          // rotated to match the screen, clips the slide
static UIView *gPanel;          // the coloured bar
static UILabel *gIcon, *gText;
static UIImageView *gHeadphones;
static UIView *gDots[kSteps];
static BOOL gShowing = NO, gRinger = NO;
static CFAbsoluteTime gDeadline = 0;
static NSUInteger gGeneration = 0;

static BOOL V15Build(void) {
	if (gWindow) return YES;
	CGRect screen = [UIScreen mainScreen].bounds;
	V15Window *window = [[V15Window alloc] initWithFrame:screen];
	if (!window) return NO;
	if (!window.windowScene) {
		for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
			if ([scene isKindOfClass:[UIWindowScene class]] && ((UIWindowScene *)scene).screen == [UIScreen mainScreen]) {
				window.windowScene = (UIWindowScene *)scene;
				break;
			}
		}
	}
	window.windowLevel = 100000;   // above apps, the lock screen and the status bar
	window.userInteractionEnabled = NO;
	window.backgroundColor = [UIColor clearColor];
	if ([window respondsToSelector:@selector(_setSecure:)]) [window _setSecure:YES];

	gRotor = [UIView new];
	gRotor.clipsToBounds = YES;
	[window addSubview:gRotor];
	gPanel = [UIView new];
	[gRotor addSubview:gPanel];

	gIcon = [UILabel new];
	gIcon.textAlignment = NSTextAlignmentCenter;
	gIcon.font = [UIFont systemFontOfSize:14];
	[gPanel addSubview:gIcon];
	gHeadphones = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"headphones"
		withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:12 weight:UIImageSymbolWeightSemibold]]];
	gHeadphones.contentMode = UIViewContentModeCenter;
	[gPanel addSubview:gHeadphones];
	gText = [UILabel new];
	gText.textAlignment = NSTextAlignmentCenter;
	gText.font = [UIFont systemFontOfSize:12 weight:UIFontWeightMedium];
	gText.text = @"Silent";
	[gPanel addSubview:gText];
	for (int i = 0; i < kSteps; i++) {
		gDots[i] = [UIView new];
		gDots[i].layer.cornerRadius = kDot / 2;
		[gPanel addSubview:gDots[i]];
	}
	gWindow = window;
	return YES;
}

// Fit the bar to the top of the screen as it is being held right now.
static void V15Layout(void) {
	CGRect screen = [UIScreen mainScreen].bounds;
	CGFloat shortSide = MIN(screen.size.width, screen.size.height);
	CGFloat longSide = MAX(screen.size.width, screen.size.height);
	gWindow.frame = CGRectMake(0, 0, shortSide, longSide);

	UIApplication *app = [UIApplication sharedApplication];
	NSInteger orientation = [app respondsToSelector:@selector(activeInterfaceOrientation)]
		? [app activeInterfaceOrientation] : UIInterfaceOrientationPortrait;
	BOOL landscape = orientation == UIInterfaceOrientationLandscapeLeft || orientation == UIInterfaceOrientationLandscapeRight;
	CGFloat width = landscape ? longSide : shortSide;
	CGFloat height = 20;

	CGPoint center = CGPointMake(shortSide / 2, height / 2);
	CGFloat angle = 0;
	if (orientation == UIInterfaceOrientationLandscapeRight) {
		center = CGPointMake(shortSide - height / 2, longSide / 2);
		angle = M_PI_2;
	} else if (orientation == UIInterfaceOrientationLandscapeLeft) {
		center = CGPointMake(height / 2, longSide / 2);
		angle = -M_PI_2;
	} else if (orientation == UIInterfaceOrientationPortraitUpsideDown) {
		center = CGPointMake(shortSide / 2, longSide - height / 2);
		angle = M_PI;
	}
	gRotor.transform = CGAffineTransformIdentity;
	gRotor.bounds = CGRectMake(0, 0, width, height);
	gRotor.center = center;
	gRotor.transform = CGAffineTransformMakeRotation(angle);

	gPanel.bounds = gRotor.bounds;
	gPanel.center = CGPointMake(width / 2, height / 2);
	gText.frame = gPanel.bounds;
	CGFloat row = kIcon + kGap + (kSteps - 1) * kPitch + kDot;
	CGFloat x = floor((width - row) / 2);
	gIcon.frame = CGRectMake(x, 0, kIcon, height - 1);
	gHeadphones.frame = CGRectMake(x, 0, kIcon, height);
	for (int i = 0; i < kSteps; i++) {
		gDots[i].frame = CGRectMake(x + kIcon + kGap + i * kPitch, (height - kDot) / 2, kDot, kDot);
	}
}

static void V15Remove(BOOL animated) {
	if (!gShowing) return;
	gShowing = NO;
	NSUInteger generation = ++gGeneration;
	void (^gone)(BOOL) = ^(BOOL finished) {
		if (generation == gGeneration) gWindow.hidden = YES;
	};
	if (!animated) { gone(YES); return; }
	[UIView animateWithDuration:0.2 animations:^{
		gPanel.transform = CGAffineTransformMakeTranslation(0, -gPanel.bounds.size.height);
	} completion:gone];
}

// Wall-clock time, so the countdown carries on while the phone sleeps.
static void V15Schedule(void) {
	NSUInteger generation = ++gGeneration;
	NSTimeInterval left = MAX(gDeadline - CFAbsoluteTimeGetCurrent(), 0);
	dispatch_after(dispatch_walltime(NULL, (int64_t)(left * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
		if (generation == gGeneration) V15Remove(YES);
	});
}

static void V15Present(void) {
	BOOL fresh = !gShowing;
	gShowing = YES;
	V15Layout();
	gPanel.backgroundColor = V15BackgroundColor();
	gIcon.textColor = gText.textColor = gHeadphones.tintColor = V15DotColor();
	gDeadline = CFAbsoluteTimeGetCurrent() + V15Duration();
	V15Schedule();
	gWindow.hidden = NO;
	if (fresh) {
		gPanel.transform = CGAffineTransformMakeTranslation(0, -gPanel.bounds.size.height);
		[UIView animateWithDuration:0.2 animations:^{ gPanel.transform = CGAffineTransformIdentity; }];
	} else {
		[gPanel.layer removeAllAnimations];
		gPanel.transform = CGAffineTransformIdentity;
	}
}

static void V15Fill(float volume) {
	int filled = (int)lroundf(volume * kSteps);
	UIColor *color = V15DotColor();
	for (int i = 0; i < kSteps; i++) {
		gDots[i].hidden = NO;
		gDots[i].backgroundColor = i < filled ? color : [UIColor clearColor];
		gDots[i].layer.borderColor = color.CGColor;
		gDots[i].layer.borderWidth = i < filled ? 0 : 1;
	}
}

BOOL V15HUDShowVolume(float volume, V15Icon icon) {
	if (!V15Build()) return NO;
	gRinger = icon == V15IconPhone;
	gText.hidden = YES;
	gIcon.hidden = icon == V15IconHeadphones;
	gHeadphones.hidden = icon != V15IconHeadphones;
	gIcon.text = icon == V15IconPhone ? @"\u260E\uFE0E" : @"\u266B";   // ☎ or ♫
	V15Fill(volume);
	V15Present();
	return YES;
}

BOOL V15HUDShowSilent(void) {
	if (!V15Build()) return NO;
	gRinger = NO;
	gText.hidden = NO;
	gIcon.hidden = YES;
	gHeadphones.hidden = YES;
	for (int i = 0; i < kSteps; i++) gDots[i].hidden = YES;
	V15Present();
	return YES;
}

void V15HUDUpdateRinger(float volume) {
	if (!gShowing || !gRinger) return;
	V15Fill(volume);
	gDeadline = CFAbsoluteTimeGetCurrent() + V15Duration();
	V15Schedule();
}

void V15HUDScreenTurningOn(void) {
	if (!gShowing) return;
	if (CFAbsoluteTimeGetCurrent() >= gDeadline) V15Remove(NO);
	else V15Schedule();
}
