#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

export RUSTUP_HOME="${RUSTUP_HOME:-$HOME/.rustup}"
export CARGO_HOME="${CARGO_HOME:-$HOME/.cargo}"
export PATH="$CARGO_HOME/bin:/opt/homebrew/bin:$PATH"

config=debug
identity=-
if [[ $# -ne 0 ]]; then
  if [[ $# -ne 2 || $1 != --developer-id || $2 != "Developer ID Application: "* ]]; then
    echo "사용법: bash scripts/build.sh [--developer-id 'Developer ID Application: 이름 (팀 ID)']" >&2
    exit 2
  fi
  config=release
  identity=$2
fi

echo "[1/5] Rust Wasm 런타임 및 modiv.clipboard 플러그인 빌드"
cargo build --manifest-path rust/Cargo.toml --release -p modiv-runtime
cargo build --manifest-path rust/Cargo.toml --release --target wasm32-unknown-unknown -p modiv-clipboard

echo "[2/5] BundledPlugins 동기화 및 SHA-256 핀 갱신"
bundle_dir="Resources/BundledPlugins/modiv.clipboard"
mkdir -p "$bundle_dir"
wasm_src="rust/target/wasm32-unknown-unknown/release/modiv_clipboard.wasm"
manifest_src="rust/plugins/modiv-clipboard/modiv.manifest.json"
cp "$wasm_src" "$bundle_dir/modiv_clipboard.wasm"
if [[ -f "$manifest_src" ]]; then
  cp "$manifest_src" "$bundle_dir/modiv.manifest.json"
fi
wasm_sha="$(shasum -a 256 "$bundle_dir/modiv_clipboard.wasm" | awk '{print $1}')"
if [[ -f "$bundle_dir/modiv.manifest.json" ]]; then
  python3 - "$bundle_dir/modiv.manifest.json" "$wasm_sha" <<'PY'
import json, sys
path, sha = sys.argv[1], sys.argv[2]
with open(path, "r", encoding="utf-8") as f:
    data = json.load(f)
data["sha256_pin"] = sha
with open(path, "w", encoding="utf-8") as f:
    json.dump(data, f, ensure_ascii=False, indent=2)
    f.write("\n")
PY
fi

echo "[3/5] Swift 빌드 ($config)"
swift build -c "$config" -j 4
binary="$(swift build -c "$config" --show-bin-path)/Modiv"

echo "[4/5] Modiv 앱 번들 조립 및 코드 서명"
mkdir -p .ai/tmp
temp="$(mktemp -d "$PWD/.ai/tmp/modiv.XXXXXX")"
trap 'rm -rf "$temp"' EXIT
app="$temp/Modiv.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources/BundledPlugins" "$app/Contents/Library/LaunchAgents" "$temp/Modiv.iconset"

cp "$binary" "$app/Contents/MacOS/Modiv"
cp Resources/Info.plist "$app/Contents/Info.plist"
cp -R Resources/BundledPlugins/. "$app/Contents/Resources/BundledPlugins/"
if [[ -f catalog/announcements.json ]]; then
  cp catalog/announcements.json "$app/Contents/Resources/announcements.json"
fi
if [[ -f Resources/app.ezbuilder.modiv.core.plist ]]; then
  cp Resources/app.ezbuilder.modiv.core.plist "$app/Contents/Library/LaunchAgents/app.ezbuilder.modiv.core.plist"
  plutil -lint "$app/Contents/Library/LaunchAgents/app.ezbuilder.modiv.core.plist"
fi

if [[ "$identity" == - ]]; then
  plutil -replace CFBundleIdentifier -string app.ezbuilder.modiv.dev "$app/Contents/Info.plist"
  plutil -replace CFBundleName -string "Modiv Dev" "$app/Contents/Info.plist"
  plutil -replace CFBundleDisplayName -string "Modiv 개발용" "$app/Contents/Info.plist"
fi

"$binary" --icon "$temp/Modiv.iconset"
iconutil --convert icns "$temp/Modiv.iconset" -o "$app/Contents/Resources/Modiv.icns"
plutil -lint "$app/Contents/Info.plist"

if [[ "$identity" == - ]]; then
  codesign --force --sign - --entitlements Resources/Modiv.entitlements --identifier app.ezbuilder.modiv.dev "$app"
else
  codesign --force --sign "$identity" --timestamp --options runtime --entitlements Resources/Modiv.entitlements --identifier app.ezbuilder.modiv "$app"
  details="$(codesign --display --verbose=4 "$app" 2>&1)"
  grep -Fxq "Authority=$identity" <<< "$details"
  grep -Eq '^Timestamp=.+$' <<< "$details"
  grep -Eq '^CodeDirectory .*flags=.*runtime' <<< "$details"
fi
codesign --verify --strict --verbose=2 "$app"

echo "[5/5] 스모크 검증 실행"
"$app/Contents/MacOS/Modiv" --smoke

if [[ "$identity" != - ]]; then
  out="$(mktemp -d "$PWD/.ai/tmp/Modiv-install.XXXXXX")"
  mv "$app" "$out/Modiv.app"
  echo "$out/Modiv.app"
  exit 0
fi

if [[ -e Modiv-Dev.app ]]; then
  [[ ! -L Modiv-Dev.app && -f Modiv-Dev.app/Contents/Info.plist && "$(plutil -extract CFBundleIdentifier raw Modiv-Dev.app/Contents/Info.plist)" = app.ezbuilder.modiv.dev ]] || { echo "기존 Modiv-Dev.app 확인 필요" >&2; exit 2; }
  mv Modiv-Dev.app "$temp/previous.app"
fi
mv "$app" Modiv-Dev.app || { if [[ -e "$temp/previous.app" ]]; then mv "$temp/previous.app" Modiv-Dev.app; fi; exit 1; }
echo "$PWD/Modiv-Dev.app"
