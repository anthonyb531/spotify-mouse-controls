APP := build/Spotify Mouse Controls.app
SOURCES := src/main.m src/spotify-command.m

.PHONY: all clean
all: build/.built

build/.built: $(SOURCES) Info.plist Makefile
	mkdir -p "$(APP)/Contents/MacOS"
	cp Info.plist "$(APP)/Contents/Info.plist"
	xcrun clang -Wall -Wextra -Werror -Wno-unused-parameter -fobjc-arc $(SOURCES) -framework AppKit -framework IOKit -framework CoreServices -o "$(APP)/Contents/MacOS/spotify-mouse"
	xattr -cr "$(APP)"
	codesign -f -s - "$(APP)"
	codesign -v --strict "$(APP)"
	touch "$@"

clean:
	rm -rf build
