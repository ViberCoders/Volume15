<p align="center"><img src="assets/icon.png" width="128" alt="Volume15 icon"></p>

# Volume15

Change the volume with the side buttons while your iPhone is locked, without waking the screen.
See volume and silent mode in the status bar, on the lock screen, Home Screen and in apps.

For iOS 15, rootless (Dopamine). Inspired by UnlockVol by PoomSmart.

## Settings

- Enabled
- Minimum level for lock screen presses, or none
- Haptic feedback for each step, with a long buzz at the top or bottom (off by default)
- Wake screen on a volume press (off by default)
- Status bar volume: ♫ for media, headphones for wired or Bluetooth audio, or ☎ for ringer, with 16 dots, and "Silent" for the switch
- Time on screen, background color and dot color, with a preview

## How it works

SpringBoard refuses volume changes on a locked phone with nothing playing. Volume15 answers
that one check as if the phone were unlocked. See `Tweak.x`.

## Build

With [Theos](https://theos.dev): `make package FINALPACKAGE=1`

## License

MIT. See `LICENSE`.
