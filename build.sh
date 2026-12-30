#!/bin/zsh
# 사용법: ./build.sh                    앱 빌드 (dist 폴더)
#         ./build.sh app install        앱을 빌드하고 /Applications에 설치
#         ./build.sh app dmg            다른 Mac에 설치할 dmg 만들기 (dist 폴더)
#         ./build.sh test               단어장, 입력 해석, 단축키, 키보드, 공유, 번역 시험
#         ./build.sh release [프로필]    공증까지 마친 배포 파일과 appcast.xml 만들기 (올리지는 않음)
# 설치할 때 이전 설치본은 dist/backup에 보관한다. 버전은 app/Info.plist 한 곳에 적는다.
set -euo pipefail
cd "${0:a:h}"
mkdir -p dist
what="${1:-app}" action="${2:-}"
version=$(plutil -extract CFBundleShortVersionString raw app/Info.plist)
stamp=$(date +%Y%m%d-%H%M%S)

# compile <출력> <최소 macOS> <소스…> : Apple Silicon과 Intel을 함께 지원하는 실행 파일
compile() {
  local out="$1" os="$2"; shift 2
  local tmp; tmp=$(mktemp -d)
  swiftc -O -target "arm64-apple-macosx$os" "$@" -o "$tmp/arm64" & local a=$!
  swiftc -O -target "x86_64-apple-macosx$os" "$@" -o "$tmp/x86_64" & local b=$!
  wait $a; wait $b
  lipo -create "$tmp/arm64" "$tmp/x86_64" -output "$out"
}

# Developer ID 인증서가 있으면 쓰고, 없으면 이 Mac에서만 쓰는 임시 서명을 한다.
identity=$(security find-identity -v -p codesigning | awk '/Developer ID Application/ {print $2; exit}')
sign() { if [[ -n "$identity" ]]; then codesign --force --options runtime --timestamp -s "$identity" "$1"; else codesign --force -s - "$1"; fi }

# 자동 업데이트에 쓰는 Sparkle. 동기화 폴더 밖에 한 번만 받아 두고, 공개된 해시와 다르면 멈춘다.
sparkle_version=2.11.1 sparkle_hash=d1ab0b72bb04127d1bc3c530a65521a69399149c772d18937e4b5a18a73ade98
sparkle="$HOME/Library/Caches/com.beret21.macdic.build/Sparkle-$sparkle_version"
fetch_sparkle() {
  [[ -d "$sparkle/Sparkle.framework" ]] && return
  local tmp; tmp=$(mktemp -d)
  curl -fsSL -o "$tmp/sparkle.tar.xz" "https://github.com/sparkle-project/Sparkle/releases/download/$sparkle_version/Sparkle-$sparkle_version.tar.xz"
  echo "$sparkle_hash  $tmp/sparkle.tar.xz" | shasum -a 256 -c
  mkdir -p "$sparkle"
  tar -xf "$tmp/sparkle.tar.xz" -C "$sparkle"
}

# 바뀐 점은 CHANGELOG.md에 버전마다 영어와 한국어로 적는다. changes <버전> : 그 버전의 내용만
changes() { awk -v v="## $1" '$0 ~ /^## / { on = ($0 == v); next } on' CHANGELOG.md }

if [[ "$what" == release ]]; then
  for language in English 한국어; do
    changes "$version" | awk -v l="### $language" '/^### / { on = ($0 == l); next } on && /^- / { found = 1 } END { exit !found }' || { echo "CHANGELOG.md에 $version 의 바뀐 점($language)을 먼저 적으세요."; exit 1 }
  done
  profile="${action:-notary}" action=""
  [[ -n "$identity" ]] || { echo "Developer ID Application 인증서가 필요합니다."; exit 1 }
  xcrun notarytool history --keychain-profile "$profile" >/dev/null || {
    echo "공증 정보가 없습니다. 터미널에서 한 번만 실행하세요 (앱 암호는 account.apple.com에서 만듭니다):"
    echo "  xcrun notarytool store-credentials $profile --apple-id <Apple 계정> --team-id <팀 ID>"
    exit 1
  }
fi

if [[ "$what" == test ]]; then
  tmp=$(mktemp -d)
  swiftc -enable-bare-slash-regex -target "$(uname -m)-apple-macosx14.0" src/Core/*.swift src/App/Notebook.swift src/App/HotKey.swift src/App/Language.swift src/App/Keyboard.swift src/App/Share.swift src/App/KeyStops.swift src/App/ReleaseNotes.swift src/App/Speech.swift tests/main.swift -o "$tmp/test"
  "$tmp/test"; exit
fi

if [[ "$what" == (app|release) ]]; then
  # Dropbox 같은 동기화 폴더는 서명을 깨는 속성을 붙이므로 임시 폴더에서 만들고 압축본만 dist에 둔다.
  work=$(mktemp -d); bundle="$work/macDIC.app"
  mkdir -p "$bundle/Contents/MacOS" "$bundle/Contents/Resources" "$bundle/Contents/Frameworks"
  fetch_sparkle
  compile "$bundle/Contents/MacOS/macDIC" 14.0 -F "$sparkle" -framework Sparkle -Xlinker -rpath -Xlinker @executable_path/../Frameworks src/Core/*.swift src/App/*.swift
  # 샌드박스를 쓰지 않는 앱에는 Sparkle의 XPC 서비스가 필요 없다.
  framework="$bundle/Contents/Frameworks/Sparkle.framework"
  ditto "$sparkle/Sparkle.framework" "$framework"
  mkdir "$work/unused"
  mv "$framework/XPCServices" "$work/unused/link"
  mv "$framework/Versions/B/XPCServices" "$work/unused/"
  cp LICENSE.txt CHANGELOG.md "$bundle/Contents/Resources/"
  cp "$sparkle/LICENSE" "$bundle/Contents/Resources/Sparkle-LICENSE.txt"
  cp -R app/ko.lproj app/en.lproj "$bundle/Contents/Resources/"
  cp app/Info.plist "$bundle/Contents/Info.plist"
  cp app/AppIcon.icns "$bundle/Contents/Resources/"
  plutil -insert CFBundleVersion -string "$version" "$bundle/Contents/Info.plist"
  xattr -cr "$bundle"
  # 안쪽부터 차례로 서명한다.
  for item in "$framework/Versions/B/Autoupdate" "$framework/Versions/B/Updater.app" "$framework" "$bundle"; do sign "$item"; done
  codesign --verify --deep --strict "$bundle"
  ditto -c -k --keepParent "$bundle" dist/macDIC-app.zip
  echo "생성: dist/macDIC-app.zip ($version)"
  if [[ "$action" == dmg ]]; then
    stage="$work/dmg"; mkdir "$stage"
    ditto "$bundle" "$stage/macDIC.app"
    ln -s /Applications "$stage/Applications"
    hdiutil create -quiet -volname "macDIC $version" -srcfolder "$stage" -format UDZO "$work/macDIC.dmg"
    if [[ -n "$identity" ]]; then codesign --timestamp -s "$identity" "$work/macDIC.dmg"; fi
    cp "$work/macDIC.dmg" "dist/macDIC-$version.dmg"
    echo "생성: dist/macDIC-$version.dmg"
  fi
  if [[ "$action" == install ]]; then
    osascript -e 'if application id "com.beret21.macdic" is running then tell application id "com.beret21.macdic" to quit' 2>/dev/null || true
    if [[ -d /Applications/macDIC.app ]]; then
      mkdir -p "dist/backup/$stamp-app"
      mv /Applications/macDIC.app "dist/backup/$stamp-app/"
      echo "이전 설치본 보관: dist/backup/$stamp-app"
    fi
    ditto "$bundle" /Applications/macDIC.app
    open -g /Applications/macDIC.app
    echo "설치: /Applications/macDIC.app"
  fi
fi

if [[ "$what" == release ]]; then
  # 공증표는 압축 파일이 아니라 앱에 붙인 뒤 다시 압축한다.
  out="dist/release-$version-$stamp"; mkdir -p "$out"
  xcrun notarytool submit dist/macDIC-app.zip --keychain-profile "$profile" --wait 2>&1 | tee "$work/notary.txt" || true
  grep -q "status: Accepted" "$work/notary.txt" || { echo "공증 실패: xcrun notarytool log <id> --keychain-profile $profile 로 이유를 확인하세요."; exit 1 }
  xcrun stapler staple "$bundle"
  spctl -a -vv "$bundle"
  feed="$work/feed"; mkdir "$feed"
  ditto -c -k --sequesterRsrc --keepParent "$bundle" "$feed/macDIC-$version.zip"
  if [[ -f appcast.xml ]]; then cp appcast.xml "$feed/"; fi
  # 업데이트 창에 보일 바뀐 점. 몇 버전을 건너뛴 사람도 볼 수 있게, 그러나 길지 않게 최근 세 버전만 넣는다.
  awk '/^## / { n++ } n > 0 && n <= 3' CHANGELOG.md > "$feed/macDIC-$version.md"
  "$sparkle/bin/generate_appcast" --embed-release-notes --maximum-deltas 0 --download-url-prefix "https://github.com/gncpro/macDIC/releases/download/v$version/" "$feed"
  cp "$feed/macDIC-$version.zip" "$out/"
  cp "$feed/appcast.xml" appcast.xml
  changes "$version" | awk '/^### English/ { next } /^### 한국어/ { print "---"; next } { print }' > "$out/notes.md"   # GitHub 릴리스 설명
  echo "배포 파일: $out"
  echo "GitHub 릴리스 v${version}에 앱 파일을 먼저 올린 뒤 appcast.xml을 올리세요. 순서가 바뀌면 업데이트가 실패합니다."
fi
