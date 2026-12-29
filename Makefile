VERSION := $(shell plutil -extract CFBundleShortVersionString raw Resources/Info.plist)
APP ?= dist/$(VERSION)/Cove.app
CONTENTS := $(APP)/Contents
ARCH := $(shell uname -m)
IMAGE := dist/Cove-$(VERSION)-$(ARCH).dmg

.PHONY: app run test icon package release
app:
	swift build -c release -Xswiftc -Osize
	mkdir -p "$(CONTENTS)/MacOS" "$(CONTENTS)/Resources"
	cp "$$(swift build -c release --show-bin-path)/Cove" "$(CONTENTS)/MacOS/Cove"
	strip -x "$(CONTENTS)/MacOS/Cove"
	cp Resources/Info.plist "$(CONTENTS)/Info.plist"
	cp Resources/Cove.icns "$(CONTENTS)/Resources/Cove.icns"
	plutil -lint "$(CONTENTS)/Info.plist"
	codesign --force --sign - --options runtime --entitlements Resources/Cove.entitlements "$(APP)"
	codesign --verify --strict "$(APP)"

icon:
	swift Tools/RenderIcon.swift .build/branding/Cove.iconset
	iconutil -c icns .build/branding/Cove.iconset -o Resources/Cove.icns
	cp .build/branding/Cove.iconset/icon_256x256.png Docs/Cove.png

package: app
	bash Tools/Package.sh "$(APP)" "$(IMAGE)" "$(ARCH)"

.build/updates/sign-update: Tools/SignUpdate.swift
	mkdir -p .build/updates
	swiftc -Osize $< -o $@

# Only the maintainer's login Keychain holds the matching private key.
release: package .build/updates/sign-update
	test "$(ARCH)" = arm64
	.build/updates/sign-update "$(IMAGE)" "$$(plutil -extract CoveUpdatePublicKey raw Resources/Info.plist)"

run: app
	open "$(APP)"

test:
	swift test
