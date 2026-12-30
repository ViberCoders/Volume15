export THEOS_PACKAGE_SCHEME = rootless
TARGET := iphone:clang:latest:15.0
ARCHS = arm64 arm64e
INSTALL_TARGET_PROCESSES = SpringBoard

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = Volume15
Volume15_FILES = Tweak.x V15Preferences.m V15HUD.m
Volume15_CFLAGS = -fobjc-arc
Volume15_FRAMEWORKS = UIKit AudioToolbox QuartzCore CoreGraphics AVFoundation

BUNDLE_NAME = Volume15Prefs
Volume15Prefs_FILES = Prefs/V15RootListController.m
Volume15Prefs_CFLAGS = -fobjc-arc -DV15_VERSION='"$(shell sed -n 's/^Version: //p' control)"'
Volume15Prefs_FRAMEWORKS = UIKit
Volume15Prefs_PRIVATE_FRAMEWORKS = Preferences
Volume15Prefs_INSTALL_PATH = /Library/PreferenceBundles
Volume15Prefs_RESOURCE_DIRS = Prefs/Resources

include $(THEOS_MAKE_PATH)/tweak.mk
include $(THEOS_MAKE_PATH)/bundle.mk

internal-stage::
	$(ECHO_NOTHING)mkdir -p "$(THEOS_STAGING_DIR)/Library/PreferenceLoader/Preferences"$(ECHO_END)
	$(ECHO_NOTHING)cp Prefs/entry.plist "$(THEOS_STAGING_DIR)/Library/PreferenceLoader/Preferences/Volume15.plist"$(ECHO_END)
