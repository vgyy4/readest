#!/bin/bash
# Builds an UNSIGNED Readest .ipa on your Mac, the same way the "iOS unsigned IPA" GitHub workflow does.
# Double-click this file in Finder (or run ./build-ios.command in Terminal). The first run asks for
# your server details once and remembers them in ~/.readest-ios-build.env (only on this Mac).
# The result is ~/Desktop/Readest-unsigned.ipa: sideload it with Sideloadly / AltStore, which sign it
# with your own Apple ID. Works on both branches: the legacy-ios12 one is detected by itself.
set -euo pipefail

say() { printf '\n\033[1;34m==> %s\033[0m\n' "$*"; }
die() { printf '\n\033[1;31mERROR: %s\033[0m\n' "$*"; exit 1; }
# A double-click closes the Terminal window when the script ends; wait so the message can be read.
finish() { code=$?; [ "$code" -ne 0 ] && printf '\nThe build stopped (code %s). Scroll up for the first error.\n' "$code"; if [ -t 0 ]; then read -r -p "Press Enter to close. " _ || true; fi; }
trap finish EXIT

ROOT="$(cd "$(dirname "$0")" && pwd)"
APP="$ROOT/apps/readest-app"
cd "$ROOT"
[ "$(uname)" = "Darwin" ] || die "This builds an iOS app, so it has to run on a Mac."

LEGACY=0
[ -f "$APP/scripts/legacy-ios12.mjs" ] && LEGACY=1
if [ "$LEGACY" = 1 ]; then say "Legacy iOS 12 branch (iPad mini 2 / iPad Air 1)"; else say "Main branch (iOS 15+)"; fi

# ---------------------------------------------------------------------------------------------
say "Checking Xcode"
command -v xcodebuild >/dev/null || die "Xcode is not installed. Install it from the App Store, open it once, then run this again."
xcrun --sdk iphoneos --show-sdk-path >/dev/null 2>&1 || die "Xcode has no iOS SDK. Open Xcode once and let it finish installing its components (or run: sudo xcodebuild -runFirstLaunch)."
xcodebuild -version | sed -n 1p

say "Checking Node, xcodegen, pnpm, Rust"
# Tools are downloaded as ready-made binaries into ~/.readest-tools (no Homebrew, nothing compiled,
# nothing needing sudo; delete that folder to undo).
TOOLS="$HOME/.readest-tools"; mkdir -p "$TOOLS"
case "$(uname -m)" in arm64) NODE_ARCH=arm64 ;; *) NODE_ARCH=x64 ;; esac

need_node=1
if command -v node >/dev/null && [ "$(node -p 'process.versions.node.split(".")[0]')" -ge 22 ]; then need_node=0; fi
if [ "$need_node" = 1 ]; then
  if [ ! -x "$TOOLS/node/bin/node" ]; then
    echo "Downloading Node 24 (about 40 MB)..."
    NODE_FILE="$(curl -fsSL https://nodejs.org/dist/latest-v24.x/SHASUMS256.txt | awk -v a="darwin-$NODE_ARCH.tar.gz" '$2 ~ a"$" {print $2; exit}')"
    [ -n "$NODE_FILE" ] || die "Could not find a Node 24 download. Check your internet connection."
    rm -rf "$TOOLS/node" "$TOOLS/node.tgz"
    curl -fSL -o "$TOOLS/node.tgz" "https://nodejs.org/dist/latest-v24.x/$NODE_FILE"
    mkdir -p "$TOOLS/node" && tar -xzf "$TOOLS/node.tgz" -C "$TOOLS/node" --strip-components 1 && rm -f "$TOOLS/node.tgz"
  fi
  export PATH="$TOOLS/node/bin:$PATH"
fi

if ! command -v xcodegen >/dev/null; then
  if [ ! -x "$TOOLS/xcodegen/bin/xcodegen" ]; then
    echo "Downloading xcodegen..."
    rm -rf "$TOOLS/xcodegen" "$TOOLS/xcodegen.zip"
    curl -fSL -o "$TOOLS/xcodegen.zip" https://github.com/yonaskolb/XcodeGen/releases/latest/download/xcodegen.zip
    unzip -q -o "$TOOLS/xcodegen.zip" -d "$TOOLS" && rm -f "$TOOLS/xcodegen.zip"
  fi
  export PATH="$TOOLS/xcodegen/bin:$PATH"
fi
xcodegen --version >/dev/null 2>&1 || die "xcodegen did not start. Try: brew install xcodegen, then run this again."

# Tauri's "ios init" insists on CocoaPods, which cannot be installed without sudo here. This project
# has no CocoaPods dependencies (Swift Package Manager only), so a do-nothing stand-in is enough.
if ! command -v pod >/dev/null; then
  mkdir -p "$TOOLS/bin"
  printf '#!/bin/sh\n[ "$1" = "--version" ] && echo 1.16.2\nexit 0\n' > "$TOOLS/bin/pod"
  chmod +x "$TOOLS/bin/pod"
  export PATH="$TOOLS/bin:$PATH"
fi
if ! command -v pnpm >/dev/null; then
  PNPM_VERSION="$(node -p "require('./package.json').packageManager.split('@')[1]")"
  corepack enable 2>/dev/null || npm install -g "pnpm@$PNPM_VERSION"
  corepack prepare "pnpm@$PNPM_VERSION" --activate 2>/dev/null || true
fi
command -v pnpm >/dev/null || die "pnpm could not be set up."
if ! command -v cargo >/dev/null; then
  [ -f "$HOME/.cargo/env" ] && . "$HOME/.cargo/env"
fi
if ! command -v cargo >/dev/null; then
  curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh -s -- -y --profile minimal
  . "$HOME/.cargo/env"
fi
rustup target add aarch64-apple-ios
echo "node $(node -v), pnpm $(pnpm -v), $(cargo -V)"

# ---------------------------------------------------------------------------------------------
say "Your server settings"
ENV_FILE="$HOME/.readest-ios-build.env"
if [ ! -f "$ENV_FILE" ]; then
  echo "First run: asked once, kept only in $ENV_FILE (readable by you only)."
  echo "Tip: to skip typing, quit and run get-build-settings.command first; it brings them from GitHub."
  echo "Leave the server address empty to build against the app's default server."
  read -r -p "Server address (e.g. https://books.example.com): " API_BASE_URL
  SUPABASE_URL="$API_BASE_URL"
  SUPABASE_ANON_KEY=""
  CF_ACCESS_CLIENT_ID=""
  CF_ACCESS_CLIENT_SECRET=""
  if [ -n "$API_BASE_URL" ]; then
    read -r -p "Supabase address (Enter = same as the server address): " v; [ -n "$v" ] && SUPABASE_URL="$v"
    read -r -p "Supabase anon (public) key: " SUPABASE_ANON_KEY
    read -r -p "Cloudflare Access client ID (Enter if you do not use Cloudflare Access): " CF_ACCESS_CLIENT_ID
    if [ -n "$CF_ACCESS_CLIENT_ID" ]; then read -r -s -p "Cloudflare Access client secret (hidden): " CF_ACCESS_CLIENT_SECRET; echo; fi
  fi
  umask 077
  {
    printf 'API_BASE_URL=%q\n' "$API_BASE_URL"
    printf 'SUPABASE_URL=%q\n' "$SUPABASE_URL"
    printf 'SUPABASE_ANON_KEY=%q\n' "$SUPABASE_ANON_KEY"
    printf 'CF_ACCESS_CLIENT_ID=%q\n' "$CF_ACCESS_CLIENT_ID"
    printf 'CF_ACCESS_CLIENT_SECRET=%q\n' "$CF_ACCESS_CLIENT_SECRET"
  } > "$ENV_FILE"
  chmod 600 "$ENV_FILE"
fi
set -a; . "$ENV_FILE"; set +a
if [ -n "${API_BASE_URL:-}" ]; then
  export NEXT_PUBLIC_API_BASE_URL="$API_BASE_URL"
  export NEXT_PUBLIC_SUPABASE_URL="${SUPABASE_URL:-$API_BASE_URL}"
  export NEXT_PUBLIC_SUPABASE_ANON_KEY="${SUPABASE_ANON_KEY:-}"
  echo "Building against $API_BASE_URL (change it by deleting $ENV_FILE)"
  if [ -n "${CF_ACCESS_CLIENT_ID:-}" ]; then
    export NEXT_PUBLIC_CF_ACCESS_CLIENT_ID="$CF_ACCESS_CLIENT_ID"
    export NEXT_PUBLIC_CF_ACCESS_CLIENT_SECRET="${CF_ACCESS_CLIENT_SECRET:-}"
  fi
else
  echo "Building against the app's default server."
fi
export NEXT_PUBLIC_BUILD_LABEL="$(git rev-parse --short HEAD), local build"

# ---------------------------------------------------------------------------------------------
say "Fetching the parts of the repo that live in other repos (submodules)"
git config submodule.apps/readest-app/.claude/skills/gstack.update none
git submodule update --init --recursive --depth 1 || git submodule update --init --recursive

say "Installing dependencies (a few minutes the first time)"
cd "$APP"
pnpm install --frozen-lockfile
pnpm setup-vendors

# Code signing off, for everything xcodebuild builds: Sideloadly / AltStore sign the result.
NOSIGN="$(mktemp -t nosign).xcconfig"
cat > "$NOSIGN" <<'EOF'
CODE_SIGNING_ALLOWED = NO
CODE_SIGNING_REQUIRED = NO
CODE_SIGN_IDENTITY =
DEVELOPMENT_TEAM =
PROVISIONING_PROFILE_SPECIFIER =
# Xcode's script sandbox blocks the network, and the Rust build step has to download Swift packages.
ENABLE_USER_SCRIPT_SANDBOXING = NO
EOF
export XCODE_XCCONFIG_FILE="$NOSIGN"
git ls-remote https://github.com/Brendonovich/swift-rs HEAD >/dev/null 2>&1 \
  || echo "WARNING: this Mac cannot reach github.com right now; the Swift package download will fail."

if [ "$LEGACY" = 1 ]; then
  say "Lowering the minimum iOS of the Swift packages to 12"
  cargo fetch --manifest-path src-tauri/Cargo.toml --target aarch64-apple-ios
  for dir in "$ROOT" "$HOME/.cargo/registry/src" "$HOME/.cargo/git/checkouts"; do
    [ -d "$dir" ] || continue
    find "$dir" -name Package.swift -not -path '*/node_modules/*' -not -path '*/.build/*' | while read -r f; do
      sed -i '' -E \
        -e 's/\.iOS\(\.v(1[3-9])\)/.iOS("12.0")/' \
        -e 's/\.iOS\("1[3-9](\.0)?"\)/.iOS("12.0")/' "$f"
    done
  done
  # The dialog plugin sets a start folder on its pickers with an iOS 13 property.
  find "$HOME/.cargo/registry/src" -name DialogPlugin.swift -path '*tauri-plugin-dialog*' | while read -r f; do
    sed -i '' -E 's/^([[:space:]]*)picker\.directoryURL = (.*)$/\1if #available(iOS 13.0, *) { picker.directoryURL = \2 }/' "$f"
  done
  export IPHONEOS_DEPLOYMENT_TARGET=12.0
fi

say "Generating the iOS project"
rm -rf src-tauri/gen/apple
pnpm tauri ios init --ci
# Put back the tracked files of the generated folder (the repo's own settings win). Only that folder:
# nothing else of yours is touched.
git checkout -- src-tauri/gen
python3 - <<'PY'
import json, os, shutil
src = 'src-tauri/icons/ios'
dst = 'src-tauri/gen/apple/Assets.xcassets/AppIcon.appiconset'
shutil.rmtree(dst, ignore_errors=True)
os.makedirs(dst)
os.makedirs('src-tauri/gen/apple/Assets.xcassets', exist_ok=True)
json.dump({'info': {'version': 1, 'author': 'xcode'}}, open('src-tauri/gen/apple/Assets.xcassets/Contents.json', 'w'))
images = []
def add(idiom, size, scale, name):
    shutil.copy(os.path.join(src, name), os.path.join(dst, name))
    images.append({'idiom': idiom, 'size': size, 'scale': scale, 'filename': name})
for size, scale, name in [('20x20','2x','AppIcon-20x20@2x.png'),('20x20','3x','AppIcon-20x20@3x.png'),('29x29','2x','AppIcon-29x29@2x.png'),('29x29','3x','AppIcon-29x29@3x.png'),('40x40','2x','AppIcon-40x40@2x.png'),('40x40','3x','AppIcon-40x40@3x.png'),('60x60','2x','AppIcon-60x60@2x.png'),('60x60','3x','AppIcon-60x60@3x.png')]:
    add('iphone', size, scale, name)
for size, scale, name in [('20x20','1x','AppIcon-20x20@1x.png'),('20x20','2x','AppIcon-20x20@2x-1.png'),('29x29','1x','AppIcon-29x29@1x.png'),('29x29','2x','AppIcon-29x29@2x-1.png'),('40x40','1x','AppIcon-40x40@1x.png'),('40x40','2x','AppIcon-40x40@2x-1.png'),('76x76','1x','AppIcon-76x76@1x.png'),('76x76','2x','AppIcon-76x76@2x.png'),('83.5x83.5','2x','AppIcon-83.5x83.5@2x.png')]:
    add('ipad', size, scale, name)
add('ios-marketing', '1024x1024', '1x', 'AppIcon-512@2x.png')
json.dump({'images': images, 'info': {'version': 1, 'author': 'xcode'}}, open(os.path.join(dst, 'Contents.json'), 'w'), indent=2)
print('app icon files:', len(images))
PY
(cd src-tauri/gen/apple && xcodegen generate)
# The project hard-codes a signing team on each target; switch signing off in the project itself.
sed -i '' \
  -e 's/DEVELOPMENT_TEAM = [A-Z0-9]*;/DEVELOPMENT_TEAM = ""; CODE_SIGNING_ALLOWED = NO; CODE_SIGNING_REQUIRED = NO;/' \
  -e 's/CODE_SIGN_IDENTITY = "iPhone Developer";/CODE_SIGN_IDENTITY = "";/' \
  -e 's/DevelopmentTeam = [A-Z0-9]*;/DevelopmentTeam = "";/' \
  src-tauri/gen/apple/Readest.xcodeproj/project.pbxproj

say "Building the app (20 to 40 minutes the first time; later runs are faster)"
export NODE_OPTIONS="--max-old-space-size=6144"
# The last step of the tauri build wants a signing identity and fails: that is expected, the .app is
# already built by then.
BUILD_LOG="$HOME/Desktop/Readest-build.log"
RUST_BACKTRACE=0 pnpm tauri ios build --ci 2>&1 | tee "$BUILD_LOG" || echo "(the export step failed, as expected without signing)"

say "Packaging the IPA"
APP_BUNDLE="$(find src-tauri/gen/apple -type d -name 'Readest.app' -path '*Products/Applications*' | sed -n 1p)"
[ -n "$APP_BUNDLE" ] || APP_BUNDLE="$(find src-tauri/gen/apple -type d -name 'Readest.app' | sed -n 1p)"
if [ -z "$APP_BUNDLE" ]; then
  printf '\n\033[1;31mThe build did not produce Readest.app. The first errors, from the full log %s:\033[0m\n' "$BUILD_LOG"
  grep -n -m1 -B1 -A14 -E "panicked at|error(\[E[0-9]+\])?:|Error:" "$BUILD_LOG" | cut -c1-220 || true
  die "Build failed (see above). Send a photo of that part, or the file $BUILD_LOG."
fi
WORK="$(mktemp -d)"
mkdir -p "$WORK/Payload"
cp -R "$APP_BUNDLE" "$WORK/Payload/"
OUT="$HOME/Desktop/Readest-unsigned.ipa"
rm -f "$OUT"
(cd "$WORK" && zip -qry "$OUT" Payload)
rm -rf "$WORK"
ls -lh "$OUT"
/usr/libexec/PlistBuddy -c 'Print :MinimumOSVersion' "$APP_BUNDLE/Info.plist" | sed 's/^/Minimum iOS: /'

say "Done: $OUT"
echo "Open Sideloadly (or AltStore), drag the IPA in, and install it with your Apple ID."
open -R "$OUT" 2>/dev/null || true
