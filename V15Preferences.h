// All settings live here. Values are cached in memory, so reading them on a
// button press costs nothing.

#import <UIKit/UIKit.h>

// Reads the settings, carries over old UnlockVol values, and reloads whenever
// the Settings app changes them.
void V15LoadPreferences(void);

BOOL V15Enabled(void);
BOOL V15Haptic(void);          // off by default
BOOL V15WakeScreen(void);      // off by default
float V15MinimumLevel(void);   // 0 means no minimum

BOOL V15HUD(void);                    // status bar pop-up, on by default
NSTimeInterval V15Duration(void);     // seconds on screen
UIColor *V15BackgroundColor(void);    // black unless chosen
UIColor *V15DotColor(void);           // white unless chosen
