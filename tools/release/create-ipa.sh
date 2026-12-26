#!/bin/sh

set -eu

CLANG_PATH="$(xcrun --sdk iphoneos --find clang)"
SDK_PATH="$(xcrun --sdk iphoneos --show-sdk-path)"
SCRIPT_DIR="$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)"
ROOT_DIR="$(CDPATH= cd -- "$SCRIPT_DIR/../.." && pwd)"
ARCHIVE_DIR="$ROOT_DIR/dist/Reynard.xcarchive"
APP_DIR="$ARCHIVE_DIR/Products/Applications"
WORK_DIR="$ROOT_DIR/dist/Reynard"

BUILD_TYPE="${1:-normal}"
case "$BUILD_TYPE" in
	--trollstore)
		OUTPUT_NAME="${OUTPUT_PREFIX:-Reynard}-TrollStore.tipa"
		PTRACE_JIT_NAME="ts_ptrace_jit"
		;;
	--jailbroken)
		OUTPUT_NAME="Reynard-Jailbroken.ipa"
		PTRACE_JIT_NAME="jb_ptrace_jit"
		;;
	*)
		BUILD_TYPE="normal"
		# Sideload build (AltStore / SideStore / Sideloadly ...): no private entitlements, no ptrace JIT helper.
		if [ -n "${OUTPUT_PREFIX:-}" ]; then OUTPUT_NAME="$OUTPUT_PREFIX-Sideload.ipa"; else OUTPUT_NAME="Reynard.ipa"; fi
		;;
esac

cd "$ROOT_DIR"

if [ ! -d "$APP_DIR" ]; then
	echo "Missing archive output at $APP_DIR"
	echo "Run tools/release/build-app.sh first."
	exit 1
fi

APP_PATH="$(find "$APP_DIR" -maxdepth 1 -type d -name '*.app' | head -n 1)"
if [ -z "$APP_PATH" ]; then
	echo "No .app found in $APP_DIR"
	exit 1
fi

# I absolutely hate Apple for this
# Why is my bundle identifier just become unavailable for no reason?
# App-mode variant (ChatGPT / Claude): bundle id, display name and home URL are stamped here.
APP_ID="${APP_ID:-com.blingicey.ChatGPTGecko}"
APP_NAME="${APP_NAME:-ChatGPT Gecko}"
HOME_URL="${HOME_URL:-https://chatgpt.com/}"
plutil -replace CFBundleIdentifier -string "$APP_ID" "$APP_PATH/Info.plist"
plutil -replace CFBundleIdentifier -string "$APP_ID.Helper" "$APP_PATH/PlugIns/Reynard Helper.appex/Info.plist"
plutil -replace CFBundleIdentifier -string "$APP_ID.OpenIn" "$APP_PATH/PlugIns/OpenIn.appex/Info.plist"
plutil -replace CFBundleDisplayName -string "$APP_NAME" "$APP_PATH/Info.plist"
plutil -replace AppModeHomeURL -string "$HOME_URL" "$APP_PATH/Info.plist"
ENT_DIR="$(mktemp -d)"
sed "s/com\.blingicey\.ChatGPTGecko/$APP_ID/g" "$ROOT_DIR/browser/Reynard/Entitlements/Reynard.private.entitlements" > "$ENT_DIR/app.entitlements"
sed "s/com\.blingicey\.ChatGPTGecko/$APP_ID/g" "$ROOT_DIR/browser/Helper/Entitlements/Reynard-Helper.private.entitlements" > "$ENT_DIR/helper.entitlements"

rm -rf "$WORK_DIR" "$ROOT_DIR/dist/$OUTPUT_NAME"
mkdir -p "$WORK_DIR/Payload"
cp -R "$APP_PATH" "$WORK_DIR/Payload/"

cd "$WORK_DIR"

# Per-variant home-screen icon (official app icon + Firefox badge). Loose PNGs + CFBundleIconFiles,
# with CFBundleIconName dropped so iOS doesn't pick the stock icon from Assets.car.
if [ -n "${ICON_DIR:-}" ]; then
	PL="Payload/Reynard.app/Info.plist"
	cp "$ICON_DIR"/AppIcon*.png Payload/Reynard.app/
	plutil -remove CFBundleIcons "$PL" 2>/dev/null || true
	plutil -remove 'CFBundleIcons~ipad' "$PL" 2>/dev/null || true
	plutil -insert CFBundleIcons -json '{"CFBundlePrimaryIcon":{"CFBundleIconFiles":["AppIcon60x60"]}}' "$PL"
	plutil -insert 'CFBundleIcons~ipad' -json '{"CFBundlePrimaryIcon":{"CFBundleIconFiles":["AppIcon60x60","AppIcon76x76","AppIcon83.5x83.5"]}}' "$PL"
fi

if [ "$BUILD_TYPE" != "normal" ]; then
	PTRACE_JIT_SRC="$ROOT_DIR/browser/Reynard/JIT/Unsandboxed/ptrace_jit.c"
	PTRACE_JIT_OUT="Payload/Reynard.app/$PTRACE_JIT_NAME"

	"$CLANG_PATH" \
		-arch arm64 \
		-isysroot "$SDK_PATH" \
		-miphoneos-version-min=13.0 \
		-Os \
		"$PTRACE_JIT_SRC" \
		-o "$PTRACE_JIT_OUT"

	chmod 0755 "$PTRACE_JIT_OUT"
	ldid -S"$ROOT_DIR/browser/Reynard/JIT/Unsandboxed/ptrace_jit.entitlements" "$PTRACE_JIT_OUT"
	ldid -S"$ENT_DIR/app.entitlements" "Payload/Reynard.app/Reynard"
	ldid -S"$ENT_DIR/helper.entitlements" "Payload/Reynard.app/PlugIns/Reynard Helper.appex/Reynard Helper"
fi

if [ "$BUILD_TYPE" = "--jailbroken" ]; then
	# Since releases are now built on GitHub Actions, and it does not have proper signing yet (i believe it
	# requires a paid Apple developer account because of using the free one we would have to replace the
	# provisioning profile once every 7 days?). So this is a workaround for the issue where libhooker-based
	# jailbreaks just refuse to load the adhoc signed dylib and cause the app to crash.
	curl --location --output "Reynard-0.10.0.ipa" "https://github.com/minh-ton/reynard-browser/releases/download/0.10.0/Reynard.ipa" # 0.10.0 is the last one that is properly signed
	unzip -p "Reynard-0.10.0.ipa" "Payload/Reynard.app/Frameworks/libswift_Concurrency.dylib" > "Payload/Reynard.app/Frameworks/libswift_Concurrency.dylib"
fi

zip -r "../$OUTPUT_NAME" Payload -x "._*" -x ".DS_Store" -x "__MACOSX"
