// The status bar pop-up. Call everything here on the main thread.

#import <Foundation/Foundation.h>

typedef NS_ENUM(NSInteger, V15Icon) { V15IconMusic, V15IconPhone, V15IconHeadphones };

BOOL V15HUDShowVolume(float volume, V15Icon icon);   // icon and 16 dots
BOOL V15HUDShowSilent(void);
void V15HUDUpdateRinger(float volume);              // only if the ringer is showing
void V15HUDScreenTurningOn(void);                   // drop it if its time ran out
