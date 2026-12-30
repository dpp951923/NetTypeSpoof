TARGET := iphone:clang:latest:15.0

# 现代越狱（Dopamine / TrollStore-based rootless）默认 rootless；
# 老越狱（unc0ver / checkra1n）改为 rootful，同时把 control 里的
# Architecture 改成 iphoneos-arm。
THEOS_PACKAGE_SCHEME ?= rootless

# 如需 arm64e（A12+），改成 arm64 arm64e
ARCHS := arm64

INSTALL_TARGET_PROCESSES := Twitter

include $(THEOS)/makefiles/common.mk

TWEAK_NAME := NetTypeSpoof
NetTypeSpoof_FILES := Tweak.x
NetTypeSpoof_CFLAGS := -fobjc-arc
NetTypeSpoof_FRAMEWORKS := Foundation Network
NetTypeSpoof_LIBRARIES := substrate
# 打印命中日志：加 -DNTS_LOG=1
# NetTypeSpoof_CFLAGS += -DNTS_LOG=1

include $(THEOS_MAKE_PATH)/tweak.mk

after-install::
	install.exec "killall -9 Twitter"
