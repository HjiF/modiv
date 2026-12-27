#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

# main 브랜치에서만 공식 릴리스 DMG를 생성한다.
branch="$(git rev-parse --abbrev-ref HEAD)"
if [[ "$branch" != "main" ]]; then
  echo "오류: 공식 릴리스 빌드는 main 브랜치에서만 실행할 수 있습니다 (현재: $branch)." >&2
  echo "develop에서 검증 완료 후 main에 머지한 뒤 다시 실행하세요." >&2
  exit 2
fi

if [[ -n "$(git status --porcelain)" ]]; then
  echo "오류: 커밋되지 않은 변경 사항이 있습니다. main을 깨끗한 상태로 만든 뒤 실행하세요." >&2
  exit 2
fi

if [[ $# -ne 2 || "$1" != "--developer-id" || "$2" != "Developer ID Application: "* ]]; then
  echo "사용법: bash scripts/release-dmg.sh --developer-id 'Developer ID Application: 이름 (팀 ID)'" >&2
  exit 2
fi
identity="$2"

version="$(plutil -extract CFBundleShortVersionString raw Resources/Info.plist)"
arch_name="$(uname -m)"
out_dir=".ai/tmp/release-v${version}"
mkdir -p "$out_dir"

echo "[1/4] main 기반 Developer ID 서명 앱 빌드 (v${version})"
build_log="$out_dir/build.log"
bash scripts/build.sh --developer-id "$identity" | tee "$build_log"
built_app="$(tail -n 1 "$build_log")"
if [[ ! -d "$built_app" ]]; then
  echo "오류: 빌드 산출물 Modiv.app을 찾을 수 없습니다 ($built_app)" >&2
  exit 1
fi

echo "[2/4] DMG 스테이징 및 이미지 생성"
stage_dir="$out_dir/dmg-stage"
rm -rf "$stage_dir"
mkdir -p "$stage_dir"
ditto "$built_app" "$stage_dir/Modiv.app"
ln -s /Applications "$stage_dir/Applications"

dmg_name="Modiv-${version}-${arch_name}.dmg"
dmg_path="$out_dir/${dmg_name}"
rm -f "$dmg_path" "${dmg_path}.sha256"

hdiutil create \
  -volname "Modiv ${version}" \
  -srcfolder "$stage_dir" \
  -ov \
  -format UDZO \
  "$dmg_path"

echo "[3/4] DMG 코드 서명 및 SHA-256 생성"
codesign --force --sign "$identity" --timestamp "$dmg_path"
codesign --verify --verbose=2 "$dmg_path"
(cd "$out_dir" && shasum -a 256 "$dmg_name" > "${dmg_name}.sha256")
cat "${dmg_path}.sha256"

echo "[4/4] 완료"
echo "APP=${built_app}"
echo "DMG=${dmg_path}"
echo "SHA=${dmg_path}.sha256"
