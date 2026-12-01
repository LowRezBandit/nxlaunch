APP_NAME = nxLaunch
BUILD_DIR = build
APP_BUNDLE = $(BUILD_DIR)/$(APP_NAME).app
CONTENTS = $(APP_BUNDLE)/Contents
MACOS_DIR = $(CONTENTS)/MacOS
RES_DIR = $(CONTENTS)/Resources

SRCS = \
	src/main.swift \
	src/AppDelegate.swift \
	src/Config.swift \
	src/State.swift \
	src/SoundFX.swift \
	src/Haptics.swift \
	src/GameScanner.swift \
	src/ControllerInput.swift \
	src/GameLauncher.swift \
	src/SettingsView.swift \
	src/OnboardingView.swift \
	src/FolderPickerView.swift \
	src/LauncherView.swift

SWIFTC = swiftc
SDK = $(shell xcrun --show-sdk-path)
ARCH = arm64
MIN_OS = 14.0

SWIFT_FLAGS = \
	-sdk $(SDK) \
	-target $(ARCH)-apple-macos$(MIN_OS) \
	-O \
	-swift-version 5 \
	-parse-as-library \
	-framework AppKit \
	-framework QuartzCore \
	-framework GameController \
	-framework CoreHaptics \
	-framework IOKit \
	-framework Network

SOUNDS = $(wildcard assets/sounds/zen/*.mp3)

.PHONY: all clean run install

all: $(APP_BUNDLE)

ICON_SVGS = assets/nxLaunch.svg assets/nxLaunch-dark.svg assets/nxLaunch-tinted.svg
ICONSET_DIR = assets/Assets.xcassets/AppIcon.appiconset

assets/nxLaunch.icns: $(ICON_SVGS) $(ICONSET_DIR)/Contents.json
	@mkdir -p $(BUILD_DIR)/icon-tmp $(BUILD_DIR)/nxLaunch.iconset
	@for variant in "" "-dark" "-tinted"; do \
		svg="assets/nxLaunch$$variant.svg"; \
		base="$(BUILD_DIR)/icon-tmp/nxLaunch$$variant.png"; \
		swift -e "import AppKit; let img = NSImage(contentsOfFile: \"$$svg\")!; let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 1024, pixelsHigh: 1024, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!; NSGraphicsContext.saveGraphicsState(); NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep); img.draw(in: NSRect(x: 0, y: 0, width: 1024, height: 1024)); NSGraphicsContext.restoreGraphicsState(); let data = rep.representation(using: .png, properties: [:])!; try data.write(to: URL(fileURLWithPath: \"$$base\"))"; \
		sips -z 16 16     "$$base" --out "$(ICONSET_DIR)/icon_16x16$$variant.png" >/dev/null; \
		sips -z 32 32     "$$base" --out "$(ICONSET_DIR)/icon_16x16@2x$$variant.png" >/dev/null; \
		sips -z 32 32     "$$base" --out "$(ICONSET_DIR)/icon_32x32$$variant.png" >/dev/null; \
		sips -z 64 64     "$$base" --out "$(ICONSET_DIR)/icon_32x32@2x$$variant.png" >/dev/null; \
		sips -z 128 128   "$$base" --out "$(ICONSET_DIR)/icon_128x128$$variant.png" >/dev/null; \
		sips -z 256 256   "$$base" --out "$(ICONSET_DIR)/icon_128x128@2x$$variant.png" >/dev/null; \
		sips -z 256 256   "$$base" --out "$(ICONSET_DIR)/icon_256x256$$variant.png" >/dev/null; \
		sips -z 512 512   "$$base" --out "$(ICONSET_DIR)/icon_256x256@2x$$variant.png" >/dev/null; \
		sips -z 512 512   "$$base" --out "$(ICONSET_DIR)/icon_512x512$$variant.png" >/dev/null; \
		cp "$$base" "$(ICONSET_DIR)/icon_512x512@2x$$variant.png"; \
	done
	@cp $(ICONSET_DIR)/icon_*.png $(BUILD_DIR)/nxLaunch.iconset/
	@rm -f $(BUILD_DIR)/nxLaunch.iconset/*-dark.png $(BUILD_DIR)/nxLaunch.iconset/*-tinted.png
	@iconutil -c icns $(BUILD_DIR)/nxLaunch.iconset -o assets/nxLaunch.icns
	@rm -rf $(BUILD_DIR)/icon-tmp $(BUILD_DIR)/nxLaunch.iconset

$(APP_BUNDLE): $(SRCS) Info.plist assets/nxLaunch.icns $(SOUNDS)
	@mkdir -p $(MACOS_DIR) $(RES_DIR)/sounds/zen
	$(SWIFTC) $(SWIFT_FLAGS) -o $(MACOS_DIR)/$(APP_NAME) $(SRCS)
	@cp Info.plist $(CONTENTS)/Info.plist
	@xcrun actool assets/Assets.xcassets --compile $(RES_DIR) --platform macosx --minimum-deployment-target $(MIN_OS) --app-icon AppIcon --output-partial-info-plist $(BUILD_DIR)/assetcatalog_generated_info.plist >/dev/null
	@cp $(SOUNDS) $(RES_DIR)/sounds/zen/
	@codesign --force --sign - $(APP_BUNDLE)
	@touch $(APP_BUNDLE)
	@echo "Built $(APP_BUNDLE)"

run: $(APP_BUNDLE)
	open $(APP_BUNDLE)

install: $(APP_BUNDLE)
	@rm -rf /Applications/$(APP_NAME).app
	@cp -R $(APP_BUNDLE) /Applications/$(APP_NAME).app
	@codesign --force --sign - /Applications/$(APP_NAME).app
	@echo "Installed /Applications/$(APP_NAME).app"

clean:
	@rm -rf $(BUILD_DIR)
