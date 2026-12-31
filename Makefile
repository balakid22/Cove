VERSION := $(shell plutil -extract CFBundleShortVersionString raw Resources/Info.plist)
APP := target/Cove 2.0 Preview.app
IMAGE := dist/Cove-Preview-$(VERSION)-arm64.dmg

.PHONY: app run test icon package release
app:
	bash build.sh

run: app
	open "$(APP)"

test:
	MACOSX_DEPLOYMENT_TARGET=14.0 cargo test --locked --release

icon:
	mkdir -p .build/branding
	swift Tools/RenderIcon.swift .build/branding/Cove.iconset
	iconutil -c icns .build/branding/Cove.iconset -o Resources/Cove.icns
	cp .build/branding/Cove.iconset/icon_256x256.png Docs/Cove.png

package: app
	mkdir -p .build dist
	bash Tools/Package.sh "$(APP)" "$(IMAGE)" arm64

.build/updates/sign-update: Tools/SignUpdate.swift
	mkdir -p .build/updates
	swiftc -Osize $< -o $@

# Only the maintainer's login Keychain holds the matching private key.
release: package .build/updates/sign-update
	.build/updates/sign-update "$(IMAGE)" "$$(plutil -extract CoveUpdatePublicKey raw Resources/Info.plist)"
