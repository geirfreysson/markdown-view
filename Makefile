CC = cc
CFLAGS = -O2 -Wall -Wextra -std=c11
CPPFLAGS = -Isrc -Ivendor/md4c
UNAME_S := $(shell uname -s)
COMMON = src/render.c vendor/md4c/md4c.c
BUILD = build

.PHONY: all test clean install test-native test-terminal package
ifeq ($(UNAME_S),Darwin)
APP = $(BUILD)/Markdown View.app
BIN = $(BUILD)/markdown-view
MAC_FLAGS = -fobjc-arc -mmacosx-version-min=13.0 $(ARCH_FLAGS)
MAC_COMMON = src/native.m $(COMMON)
all: $(BUILD)/macos.stamp
GHOSTTY_TARGET = $(if $(and $(findstring arm64,$(ARCH_FLAGS)),$(findstring x86_64,$(ARCH_FLAGS))),universal,native)
GHOSTTY_STAMP = $(BUILD)/ghostty/$(GHOSTTY_TARGET).stamp
$(GHOSTTY_STAMP): scripts/build-ghostty.sh patches/ghostty-runtime-metal.patch
	ARCH_FLAGS="$(ARCH_FLAGS)" ./scripts/build-ghostty.sh
PI_STAMP = $(BUILD)/pi/$(GHOSTTY_TARGET).stamp
PI_ARCHS = $(if $(filter arm64 x86_64,$(ARCH_FLAGS)),$(filter arm64 x86_64,$(ARCH_FLAGS)),$(shell uname -m))
$(PI_STAMP): scripts/vendor-pi.sh packaging/licenses/Pi.txt
	ARCH_FLAGS="$(ARCH_FLAGS)" ./scripts/vendor-pi.sh
	touch $@
MERMAID_STAMP = $(BUILD)/mermaid/mermaid.min.js
$(MERMAID_STAMP): scripts/vendor-mermaid.sh
	./scripts/vendor-mermaid.sh
$(BIN): Makefile src/macos.m src/terminal.m src/terminal.h src/diagram.m src/diagram.h $(MAC_COMMON) src/native.h src/render.h src/entities.h $(GHOSTTY_STAMP)
	mkdir -p $(BUILD)
	$(CC) $(CFLAGS) $(CPPFLAGS) $(MAC_FLAGS) src/macos.m src/terminal.m src/diagram.m $(MAC_COMMON) -I$(BUILD)/ghostty $(BUILD)/ghostty/libghostty.a -lc++ -framework Cocoa -framework UniformTypeIdentifiers -framework Carbon -framework Metal -framework QuartzCore -framework CoreText -framework CoreGraphics -framework IOSurface -framework IOKit -framework CoreVideo -o "$@"
	strip -S -x "$@"
$(BUILD)/markdown-preview: src/quicklook.m $(MAC_COMMON) src/native.h src/render.h src/entities.h
	mkdir -p $(BUILD)
	$(CC) $(CFLAGS) $(CPPFLAGS) $(MAC_FLAGS) -fapplication-extension src/quicklook.m $(MAC_COMMON) -framework Cocoa -framework QuickLookUI -o "$@"
$(BUILD)/test-quicklook: src/quicklook.m $(MAC_COMMON) src/native.h src/render.h src/entities.h
	mkdir -p $(BUILD)
	$(CC) $(CFLAGS) $(CPPFLAGS) $(MAC_FLAGS) -DMDV_QUICKLOOK_TEST src/quicklook.m $(MAC_COMMON) -framework Cocoa -framework QuickLookUI -o "$@"
$(BUILD)/mdv-integrate: src/integration.m
	mkdir -p $(BUILD)
	$(CC) $(CFLAGS) -Wno-deprecated-declarations $(MAC_FLAGS) src/integration.m -framework Cocoa -framework CoreServices -framework UniformTypeIdentifiers -o "$@"
$(BUILD)/macos.stamp: $(BUILD)/mdv-integrate $(BIN) $(BUILD)/markdown-preview packaging/Info.plist packaging/QuickLook-Info.plist packaging/QuickLook.entitlements packaging/terminal.conf $(PI_STAMP) $(MERMAID_STAMP)
	mkdir -p "$(APP)/Contents/MacOS"
	cp $(BIN) "$(APP)/Contents/MacOS/markdown-view"
	cp $(BUILD)/mdv-integrate "$(APP)/Contents/MacOS/mdv-integrate"
	codesign --force --sign - "$(APP)/Contents/MacOS/mdv-integrate"
	cp packaging/Info.plist "$(APP)/Contents/Info.plist"
	mkdir -p "$(APP)/Contents/Resources/ghostty" "$(APP)/Contents/Resources/licenses"
	ditto $(BUILD)/ghostty/resources/ghostty "$(APP)/Contents/Resources/ghostty"
	ditto $(BUILD)/ghostty/resources/terminfo "$(APP)/Contents/Resources/terminfo"
	ditto $(BUILD)/ghostty/licenses "$(APP)/Contents/Resources/licenses"
	cp packaging/terminal.conf "$(APP)/Contents/Resources/terminal.conf"
	cp vendor/md4c/LICENSE.md "$(APP)/Contents/Resources/licenses/MD4C.md"
	rm -rf "$(APP)/Contents/Resources/pi" "$(APP)/Contents/Resources/mermaid"
	cp $(BUILD)/mermaid/licenses/* "$(APP)/Contents/Resources/licenses/"
	mkdir -p "$(APP)/Contents/Resources/mermaid"
	cp $(MERMAID_STAMP) "$(APP)/Contents/Resources/mermaid/mermaid.min.js"
	for arch in $(PI_ARCHS); do ditto "$(BUILD)/pi/$$arch" "$(APP)/Contents/Resources/pi/$$arch" || exit 1; done
	mkdir -p "$(APP)/Contents/PlugIns/MarkdownPreview.appex/Contents/MacOS"
	cp $(BUILD)/markdown-preview "$(APP)/Contents/PlugIns/MarkdownPreview.appex/Contents/MacOS/markdown-preview"
	cp packaging/QuickLook-Info.plist "$(APP)/Contents/PlugIns/MarkdownPreview.appex/Contents/Info.plist"
	codesign --force --sign - --entitlements packaging/QuickLook.entitlements "$(APP)/Contents/PlugIns/MarkdownPreview.appex"
	codesign --force --sign - "$(APP)"
	touch $@
$(BUILD)/test-native: tests/test_native.m $(MAC_COMMON) src/native.h src/render.h src/entities.h
	mkdir -p $(BUILD)
	$(CC) $(CFLAGS) $(CPPFLAGS) $(MAC_FLAGS) tests/test_native.m $(MAC_COMMON) -framework Cocoa -o "$@"
$(BUILD)/test-terminal: tests/test_terminal.m tests/fake_agent.sh src/macos.m src/terminal.m src/terminal.h src/diagram.m src/diagram.h $(MAC_COMMON) src/native.h $(GHOSTTY_STAMP) $(PI_STAMP)
	$(CC) $(CFLAGS) $(CPPFLAGS) $(MAC_FLAGS) tests/test_terminal.m src/terminal.m src/diagram.m $(MAC_COMMON) -I$(BUILD)/ghostty $(BUILD)/ghostty/libghostty.a -lc++ -framework Cocoa -framework UniformTypeIdentifiers -framework Carbon -framework Metal -framework QuartzCore -framework CoreText -framework CoreGraphics -framework IOSurface -framework IOKit -framework CoreVideo -o "$@"
test-terminal: all $(BUILD)/test-terminal
	$(BUILD)/test-terminal
$(BUILD)/test-diagram: tests/test_diagram.m tests/diagrams.md src/diagram.m src/diagram.h $(MAC_COMMON) src/native.h src/render.h src/entities.h $(MERMAID_STAMP)
	$(CC) $(CFLAGS) $(CPPFLAGS) $(MAC_FLAGS) tests/test_diagram.m src/diagram.m $(MAC_COMMON) -framework Cocoa -o "$@"
test-native: all $(BUILD)/test-quicklook $(BUILD)/test-native $(BUILD)/test-diagram
	$(BIN) --smoke-test tests/sample.md
	$(BUILD)/test-quicklook tests/sample.md
	$(BUILD)/test-native
	$(BUILD)/test-diagram
install: all
	./scripts/install-macos.sh "$(APP)"
else
GTK_CFLAGS := $(shell pkg-config --cflags gtk+-3.0)
GTK_LIBS := $(shell pkg-config --libs gtk+-3.0)
BIN = $(BUILD)/markdown-view
PREFIX ?= /usr/local
all: $(BIN)
$(BIN): src/linux.c $(COMMON) src/render.h src/entities.h
	mkdir -p $(BUILD)
	$(CC) $(CFLAGS) $(CPPFLAGS) $(GTK_CFLAGS) src/linux.c $(COMMON) $(GTK_LIBS) -o $@
test-native: all
	xvfb-run -a $(BIN) --smoke-test tests/sample.md
	xvfb-run -a $(BIN) --smoke-test tests/tables.md
install: all
	install -Dm755 $(BIN) "$(DESTDIR)$(PREFIX)/bin/markdown-view"
	install -Dm644 packaging/markdown-view.desktop "$(DESTDIR)$(PREFIX)/share/applications/markdown-view.desktop"
endif
$(BUILD)/test-render: tests/test_render.c $(COMMON) src/render.h src/entities.h
	mkdir -p $(BUILD)
	$(CC) $(CFLAGS) $(CPPFLAGS) tests/test_render.c $(COMMON) -o $@
test: $(BUILD)/test-render
	$(BUILD)/test-render
clean:
	rm -rf $(BUILD)

package: all
	./scripts/package.sh
