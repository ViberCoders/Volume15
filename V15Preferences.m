#import "V15Preferences.h"

static CFStringRef const kDomain = CFSTR("com.0utlier.volume15");
static CFStringRef const kChanged = CFSTR("com.0utlier.volume15/changed");

static BOOL gEnabled = YES, gHaptic = NO, gWake = NO;
static float gMinimum = 0;
static BOOL gHUD = YES;
static double gDuration = 2;
static UIColor *gBackground, *gDotColor;

BOOL V15HUD(void) { return gHUD; }
NSTimeInterval V15Duration(void) { return gDuration; }
UIColor *V15BackgroundColor(void) { return gBackground; }
UIColor *V15DotColor(void) { return gDotColor; }

BOOL V15Enabled(void) { return gEnabled; }
BOOL V15Haptic(void) { return gHaptic; }
BOOL V15WakeScreen(void) { return gWake; }
float V15MinimumLevel(void) { return gMinimum; }

static id V15Value(NSString *key) {
	return CFBridgingRelease(CFPreferencesCopyAppValue((__bridge CFStringRef)key, kDomain));
}

// Colours are stored as "RRGGBB".
static UIColor *V15Color(NSString *key, UIColor *fallback) {
	id value = V15Value(key);
	unsigned int rgb = 0;
	if (![value isKindOfClass:[NSString class]] || [value length] != 6
		|| ![[NSScanner scannerWithString:value] scanHexInt:&rgb]) return fallback;
	return [UIColor colorWithRed:(rgb >> 16 & 0xff) / 255.0 green:(rgb >> 8 & 0xff) / 255.0
	                        blue:(rgb & 0xff) / 255.0 alpha:1];
}

static void V15Reload(void) {
	CFPreferencesAppSynchronize(kDomain);
	id enabled = V15Value(@"enabled");
	gEnabled = enabled ? [enabled boolValue] : YES;
	gHaptic = [V15Value(@"haptic") boolValue];
	gWake = [V15Value(@"wakeScreen") boolValue];
	gMinimum = [V15Value(@"minimumLevel") floatValue];
	id hud = V15Value(@"hud");
	gHUD = hud ? [hud boolValue] : YES;
	id duration = V15Value(@"duration");
	gDuration = duration ? MIN(MAX([duration doubleValue], 1), 5) : 2;
	gBackground = V15Color(@"backgroundColor", [UIColor blackColor]);
	gDotColor = V15Color(@"dotColor", [UIColor whiteColor]);
}

// UnlockVol 1.x stored its switches in SpringBoard's own defaults. Copy them once.
static void V15Migrate(NSString *oldKey, NSString *newKey) {
	if (V15Value(newKey)) return;
	id old = [[NSUserDefaults standardUserDefaults] objectForKey:oldKey];
	if (!old) return;
	CFPreferencesSetAppValue((__bridge CFStringRef)newKey, (__bridge CFPropertyListRef)@([old boolValue]), kDomain);
	CFPreferencesAppSynchronize(kDomain);
}

static void V15Changed(CFNotificationCenterRef center, void *observer, CFNotificationName name,
                       const void *object, CFDictionaryRef userInfo) {
	V15Reload();
}

void V15LoadPreferences(void) {
	V15Migrate(@"UnlockVol_enabled", @"enabled");
	V15Migrate(@"UnlockVol_wakeDevice", @"wakeScreen");
	V15Reload();
	CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), NULL, V15Changed,
	                                kChanged, NULL, CFNotificationSuspensionBehaviorDeliverImmediately);
}
