// Volume15: change the volume with the side buttons while the phone is locked,
// and show volume and silent mode in the status bar (V15HUD.m).
//
// Since iOS 13, SpringBoard asks SBVolumeControl whether a volume change is
// allowed, passing a snapshot of the current state. A locked phone with nothing
// playing is refused. Volume15 asks the same question about a copy of that
// snapshot marked "not locked", so every other rule of Apple's still applies.
//
// Every hook is installed only if its method exists, and every private method is
// checked before it is called: a wrong name here would crash SpringBoard.

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <AudioToolbox/AudioToolbox.h>
#import <AVFoundation/AVFoundation.h>
#import <objc/runtime.h>
#import "V15Preferences.h"
#import "V15HUD.h"

extern void AudioServicesPlaySystemSoundWithVibration(SystemSoundID sound, id unused, NSDictionary *pattern);

// iOS 15 calls the flag "locked"; iOS 13 and 14 called it "UILocked".
@interface SBVolumeControlState : NSObject <NSCopying>
- (void)setLocked:(BOOL)locked;
- (void)setUILocked:(BOOL)locked;
@end

@interface SBVolumeControl : NSObject
- (void)_dispatchAVSystemControllerAsync:(void (^)(void))block;
- (void)cancelVolumeEvent;
- (BOOL)isEUDevice;
- (BOOL)wouldShowAtLeastAYellowWarningForVolume:(float)volume;
@end

@interface SBRingerControl : NSObject
- (BOOL)isRingerMuted;
- (float)volume;
@end

@interface AVSystemController : NSObject
+ (instancetype)sharedAVSystemController;
- (BOOL)getActiveCategoryVolume:(float *)volume andName:(NSString **)name;
- (BOOL)setVolumeTo:(float)volume forCategory:(NSString *)category;
- (BOOL)getVolume:(float *)volume forCategory:(NSString *)category;
@end

@interface SBLockScreenManager : NSObject
+ (instancetype)sharedInstance;
- (BOOL)isUILocked;
@end

@interface SBBacklightController : NSObject
+ (instancetype)sharedInstance;
- (BOOL)screenIsOn;
@end

@interface UIApplication (V15)
- (void)_simulateLockButtonPress;
@end

static BOOL V15PhoneLocked(void) {
	Class cls = objc_getClass("SBLockScreenManager");
	if (![cls respondsToSelector:@selector(sharedInstance)]) return NO;
	SBLockScreenManager *manager = [cls sharedInstance];
	return [manager respondsToSelector:@selector(isUILocked)] && [manager isUILocked];
}

// One short tap for each volume step.
static void V15Tick(void) {
	static CFTimeInterval last = 0;
	CFTimeInterval now = CFAbsoluteTimeGetCurrent();
	if (now - last < 0.05) return;   // one step can pass through two hooks
	last = now;

	// 2 and up is a Taptic Engine (iPhone 7). Older phones, like the first SE,
	// only have a vibration motor, so give them a very short buzz.
	static int level = -1;
	if (level < 0) {
		UIDevice *device = [UIDevice currentDevice];
		level = [device respondsToSelector:NSSelectorFromString(@"_feedbackSupportLevel")]
			? [[device valueForKey:@"_feedbackSupportLevel"] intValue] : 0;
	}
	if (level >= 2) {
		AudioServicesPlaySystemSound(1519);
	} else {
		AudioServicesPlaySystemSoundWithVibration(kSystemSoundID_Vibrate, nil,
			@{ @"VibePattern": @[ @YES, @30 ], @"Intensity": @1 });
	}
}

static AVSystemController *V15AudioController(void) {
	Class cls = objc_getClass("AVSystemController");
	if (![cls respondsToSelector:@selector(sharedAVSystemController)]) return nil;
	AVSystemController *av = [cls sharedAVSystemController];
	if (![av respondsToSelector:@selector(getActiveCategoryVolume:andName:)]
		|| ![av respondsToSelector:@selector(setVolumeTo:forCategory:)]) return nil;
	return av;
}

// Top or bottom: one long buzz, nothing like the short step tick, and the
// held button stops repeating. A new press buzzes once more.
static int gLimit = 0;              // +1 top, -1 bottom, 0 not at a limit
static CFTimeInterval gLimitAt = 0;

static void V15StopRepeat(SBVolumeControl *control) {
	// Queued so it runs after SpringBoard has scheduled the next repeat.
	dispatch_async(dispatch_get_main_queue(), ^{
		if ([control respondsToSelector:@selector(cancelVolumeEvent)]) [control cancelVolumeEvent];
	});
}

static void V15HitLimit(SBVolumeControl *control, int direction) {
	CFTimeInterval now = CFAbsoluteTimeGetCurrent();
	BOOL sameHold = gLimit == direction && now - gLimitAt < 1.0;
	gLimit = direction;
	gLimitAt = now;
	if (!sameHold && V15Haptic()) {
		AudioServicesPlaySystemSoundWithVibration(kSystemSoundID_Vibrate, nil,
			@{ @"VibePattern": @[ @YES, @280 ], @"Intensity": @1 });
	}
	V15StopRepeat(control);
}

// One volume step on a locked phone. direction is +1 (up) or -1 (down).
static void V15Step(SBVolumeControl *control, int direction, void (^step)(void)) {
	static int depth = 0;          // one step can pass through two hooks
	float minimum = direction < 0 ? V15MinimumLevel() : 0;
	if (depth > 0 || (!V15Haptic() && minimum <= 0)) { step(); return; }

	// Still holding the button at a limit: ignore the repeats.
	if (gLimit == direction && CFAbsoluteTimeGetCurrent() - gLimitAt < 1.0) {
		V15HitLimit(control, direction);
		return;
	}
	gLimit = 0;

	AVSystemController *av = V15AudioController();
	float before = 0;
	NSString *category = nil;
	if (!av || ![av getActiveCategoryVolume:&before andName:&category] || !category) {
		if (V15Haptic()) V15Tick();
		step();
		return;
	}
	// At or under the chosen minimum: leave the volume alone (never raise it).
	if (minimum > 0 && before <= minimum + 0.001f) {
		V15HitLimit(control, direction);
		return;
	}

	depth++;
	step();
	depth--;

	if (![control respondsToSelector:@selector(_dispatchAVSystemControllerAsync:)]) {
		if (V15Haptic()) V15Tick();
		return;
	}
	// Runs after SpringBoard's own change, on the same queue.
	[control _dispatchAVSystemControllerAsync:^{
		float after = 0;
		NSString *name = nil;
		if (![av getActiveCategoryVolume:&after andName:&name] || ![name isEqualToString:category]) return;
		if (minimum > 0 && after < minimum) {
			[av setVolumeTo:minimum forCategory:name];
			after = minimum;
		}
		// Some categories stop one step above silent, so "did not move" counts too.
		BOOL stuck = fabsf(after - before) < 0.001f;
		BOOL atLimit = direction > 0
			? (after >= 0.999f || (stuck && after >= 0.937f))
			: (after <= minimum + 0.001f || (stuck && after <= 0.063f));
		dispatch_async(dispatch_get_main_queue(), ^{
			if (atLimit) V15HitLimit(control, direction);
			else if (V15Haptic()) V15Tick();
		});
	}];
}

static BOOL V15HUDOn(void) { return V15Enabled() && V15HUD(); }

// Is sound going to wired or Bluetooth headphones (or a Bluetooth speaker)?
static BOOL V15OnHeadphones(void) {
	for (AVAudioSessionPortDescription *output in [AVAudioSession sharedInstance].currentRoute.outputs) {
		NSString *type = output.portType;
		if ([type isEqualToString:AVAudioSessionPortHeadphones] || [type isEqualToString:AVAudioSessionPortBluetoothA2DP]
			|| [type isEqualToString:AVAudioSessionPortBluetoothHFP] || [type isEqualToString:AVAudioSessionPortBluetoothLE]) return YES;
	}
	return NO;
}

// Show whichever volume the buttons are changing. The read is queued behind
// SpringBoard's own change, so it sees the new value and delays nothing.
static void V15ShowCurrent(SBVolumeControl *control) {
	if (!V15HUDOn()) return;
	AVSystemController *av = V15AudioController();
	if (!av || ![control respondsToSelector:@selector(_dispatchAVSystemControllerAsync:)]) return;
	[control _dispatchAVSystemControllerAsync:^{
		float volume = 0;
		NSString *category = nil;
		if (![av getActiveCategoryVolume:&volume andName:&category] || !category) return;
		// The ringtone always gets the phone icon. Music and calls get headphones
		// when that is where they play; otherwise the note, or the phone for calls.
		V15Icon icon = V15IconMusic;
		if ([category isEqualToString:@"Ringtone"]) icon = V15IconPhone;
		else if (V15OnHeadphones()) icon = V15IconHeadphones;
		else if ([category isEqualToString:@"PhoneCall"] || [category isEqualToString:@"VoiceOverIP"]) icon = V15IconPhone;
		dispatch_async(dispatch_get_main_queue(), ^{ V15HUDShowVolume(volume, icon); });
	}];
}

static void V15WakeIfWanted(void) {
	if (!V15Enabled() || !V15WakeScreen() || !V15PhoneLocked()) return;
	Class cls = objc_getClass("SBBacklightController");
	if (![cls respondsToSelector:@selector(sharedInstance)]) return;
	SBBacklightController *backlight = [cls sharedInstance];
	if (![backlight respondsToSelector:@selector(screenIsOn)] || [backlight screenIsOn]) return;
	if (![[UIApplication sharedApplication] respondsToSelector:@selector(_simulateLockButtonPress)]) return;

	// A second press while the screen is still waking must not switch it off again.
	static CFTimeInterval last = 0;
	CFTimeInterval now = CFAbsoluteTimeGetCurrent();
	if (now - last < 1.5) return;
	last = now;

	// Same as pressing the side button: shows the lock screen, never unlocks.
	// Queued so that it cannot delay the volume change.
	dispatch_async(dispatch_get_main_queue(), ^{
		if (![backlight screenIsOn]) [[UIApplication sharedApplication] _simulateLockButtonPress];
	});
}

%group Gate
%hook SBVolumeControl

+ (BOOL)_isVolumeChangeAllowedForState:(SBVolumeControlState *)state error:(NSError **)error {
	if (!V15Enabled()) return %orig;

	SBVolumeControlState *unlocked = [state copy];
	if ([unlocked respondsToSelector:@selector(setLocked:)]) [unlocked setLocked:NO];
	else if ([unlocked respondsToSelector:@selector(setUILocked:)]) [unlocked setUILocked:NO];
	else return %orig;

	return %orig(unlocked, error);
}

%end
%end

%group Up
%hook SBVolumeControl

- (void)increaseVolume {
	if (V15Enabled() && V15PhoneLocked()) V15Step(self, 1, ^{ %orig; });
	else %orig;
	V15ShowCurrent(self);
}

%end
%end

%group Down
%hook SBVolumeControl

- (void)decreaseVolume {
	if (V15Enabled() && V15PhoneLocked()) V15Step(self, -1, ^{ %orig; });
	else %orig;
	V15ShowCurrent(self);
}

%end
%end

%group Delta
%hook SBVolumeControl

- (void)changeVolumeByDelta:(float)delta {
	if (delta == 0) { %orig; return; }
	if (V15Enabled() && V15PhoneLocked()) V15Step(self, delta > 0 ? 1 : -1, ^{ %orig; });
	else %orig;
	V15ShowCurrent(self);
}

%end
%end

%group Buttons
%hook SBVolumeHardwareButtonActions

- (void)volumeIncreasePressDownWithModifiers:(long long)modifiers {
	gLimit = 0;   // a new press
	%orig;
	V15WakeIfWanted();
}

- (void)volumeDecreasePressDownWithModifiers:(long long)modifiers {
	gLimit = 0;   // a new press
	%orig;
	V15WakeIfWanted();
}

%end
%end

// Replaces Apple's volume pop-up.
%group SystemHUD
%hook SBVolumeControl

- (void)_presentVolumeHUDWithVolume:(float)volume {
	if (!V15HUDOn() || !V15AudioController()) { %orig; return; }
	// Keep Apple's hearing warning on phones that have one.
	if ([self respondsToSelector:@selector(isEUDevice)] && [self isEUDevice]
		&& [self respondsToSelector:@selector(wouldShowAtLeastAYellowWarningForVolume:)]
		&& [self wouldShowAtLeastAYellowWarningForVolume:volume]) { %orig; return; }
	V15ShowCurrent(self);
}

%end
%end

// The ring/silent switch.
%group Switch
%hook SBRingerControl

- (void)activateRingerHUDFromMuteSwitch:(int)state {
	if (!V15HUDOn() || ![self respondsToSelector:@selector(isRingerMuted)]
		|| ![self respondsToSelector:@selector(volume)]) { %orig; return; }
	// Read on the next turn of the run loop, once the new state is stored.
	dispatch_async(dispatch_get_main_queue(), ^{
		if ([self isRingerMuted]) V15HUDShowSilent();
		else V15HUDShowVolume([self volume], V15IconPhone);
	});
}

%end
%end

// The buttons changing the ringtone volume.
%group Ringer
%hook SBRingerControl

- (void)activateRingerHUDForVolumeChangeWithInitialVolume:(float)initial {
	AVSystemController *av = V15AudioController();
	if (!V15HUDOn() || ![av respondsToSelector:@selector(getVolume:forCategory:)]) { %orig; return; }
	dispatch_async(dispatch_get_main_queue(), ^{
		float volume = 0;
		if ([av getVolume:&volume forCategory:@"Ringtone"]) V15HUDShowVolume(volume, V15IconPhone);
	});
}

%end
%end

%group RingerLevel
%hook SBRingerControl

- (void)setVolume:(float)volume {
	%orig;
	dispatch_async(dispatch_get_main_queue(), ^{ V15HUDUpdateRinger(volume); });
}

%end
%end

%group Wake
%hook SBBacklightController

- (void)_animateBacklightToFactor:(float)factor duration:(double)duration source:(long long)source silently:(BOOL)silently completion:(id)completion {
	if (factor > 0 && [NSThread isMainThread]) V15HUDScreenTurningOn();
	%orig;
}

%end
%end

%ctor {
	@autoreleasepool {
		V15LoadPreferences();

		Class control = objc_getClass("SBVolumeControl");
		Class buttons = objc_getClass("SBVolumeHardwareButtonActions");
		if (class_getClassMethod(control, @selector(_isVolumeChangeAllowedForState:error:))) %init(Gate);
		if (class_getInstanceMethod(control, @selector(increaseVolume))) %init(Up);
		if (class_getInstanceMethod(control, @selector(decreaseVolume))) %init(Down);
		if (class_getInstanceMethod(control, @selector(changeVolumeByDelta:))) %init(Delta);
		if (class_getInstanceMethod(buttons, @selector(volumeIncreasePressDownWithModifiers:))
			&& class_getInstanceMethod(buttons, @selector(volumeDecreasePressDownWithModifiers:))) %init(Buttons);
		if (class_getInstanceMethod(control, @selector(_presentVolumeHUDWithVolume:))) %init(SystemHUD);
		Class ringer = objc_getClass("SBRingerControl");
		if (class_getInstanceMethod(ringer, @selector(activateRingerHUDFromMuteSwitch:))) %init(Switch);
		if (class_getInstanceMethod(ringer, @selector(activateRingerHUDForVolumeChangeWithInitialVolume:))) %init(Ringer);
		if (class_getInstanceMethod(ringer, @selector(setVolume:))) %init(RingerLevel);
		Class backlight = objc_getClass("SBBacklightController");
		if (class_getInstanceMethod(backlight, @selector(_animateBacklightToFactor:duration:source:silently:completion:))) %init(Wake);
		NSLog(@"[Volume15] loaded");
	}
}
