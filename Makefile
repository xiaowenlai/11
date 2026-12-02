TARGET := iphone:clang:latest:15.0
ARCHS = arm64 arm64e
INSTALL_TARGET_PROCESSES = DarkSword DS

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = DSGate
DSGate_FILES = Tweak.x
DSGate_CFLAGS = -fobjc-arc
DSGate_FRAMEWORKS = Foundation UIKit Security

include $(THEOS_MAKE_PATH)/tweak.mk
