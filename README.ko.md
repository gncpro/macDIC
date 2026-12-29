# macDIC

[English](README.md) · **한국어** · [日本語](README.ja.md) · [简体中文](README.zh-CN.md) · [繁體中文](README.zh-TW.md) · [Español](README.es.md) · [Français](README.fr.md) · [Deutsch](README.de.md)

macOS에 들어 있는 사전으로 영어 단어를 찾고, 비슷한 단어를 비교하고, 영어단어장을 만드는 도구입니다.

macDIC은 다른 프로그램 없이 단독으로 쓰는 **메뉴 막대 앱**입니다. macOS 14 이상에서 동작하고(AI 설명은 26 이상), 화면 언어는 한국어와 영어입니다.

## 설치

[Releases](https://github.com/General-n-Company/macDIC/releases/latest)에서 `macDIC-<버전>.zip`을 내려받아 압축을 풀고, macDIC을 응용 프로그램 폴더로 옮깁니다.

## 준비: 사전 내려받기

사전 앱의 설정에서 쓸 사전을 켜면 macOS가 내려받습니다. 기본으로 쓰는 사전은 다음과 같습니다.

- 뉴에이스 영한사전 / 한영사전
- New Oxford American Dictionary
- Oxford American Writer's Thesaurus

이 저장소에는 사전 내용이 들어 있지 않습니다. 각자의 Mac에 있는 사전을 읽습니다.

## 기능

- **빠른 검색:** 정해 둔 단축키를 누르고 단어를 입력하면 바로 뜻이 나옵니다. 영어와 한국어 모두 됩니다. Enter는 전체 뜻과 예문 보기, ⌘Enter는 단어장 저장, ⌥Enter는 비교입니다.
- **찾기·비교:** 단어를 쉼표로 나눠 입력하면(4개까지) 뜻, 예문, 유의어를 나란히 보여 줍니다. 한국어를 입력하면 알맞은 영어 단어를 골라 비교합니다.
- **차이 설명:** Mac에 들어 있는 Apple AI가 차이를 설명하고, 쓰려는 문장에 맞는 단어를 골라 줍니다. AI 설명은 틀릴 수 있으니 사전 뜻과 함께 보세요. macOS 26 이상, Apple Silicon Mac(M1 이상), 켜져 있는 Apple Intelligence가 필요합니다. Apple Intelligence를 쓸 수 없는 Mac에서도 나머지 기능은 모두 됩니다.
- **영어단어장:** 뜻, 예문, 메모를 저장하고 CSV로 내보냅니다. 지운 단어는 휴지통에서 되돌릴 수 있습니다. 설정에서 언어별로 나눠 볼 수 있습니다.
- **iCloud 동기화:** 같은 Apple 계정을 쓰는 Mac끼리 내 iCloud Drive로 단어장을 맞춥니다. 처음 실행할 때 켜지며, 설정에서 끄면 이 Mac에만 저장합니다. 새 Mac에서는 언어, 단축키, 사전 선택도 가져와 시작합니다. Dropbox 폴더를 대신 쓸 수도 있습니다.
- **단축키:** 검색창을 여닫는 단축키를 직접 정합니다. 처음에는 비어 있습니다. 검색창은 이 Mac의 영어 키보드로 열리고, 닫으면 원래 키보드로 돌아갑니다. 다른 키보드를 고르거나 끌 수 있습니다.
- **키보드:** 마우스 없이 모든 기능을 쓸 수 있습니다. Tab으로 단추를 옮겨 다니고, 화살표로 고르고, Enter로 누릅니다. 빠른 검색에서는 →로 단어를 자동완성합니다. 큰 창에서는 ⌘1, ⌘2, ⌘3으로 화면을 바꾸고 ⌘F로 찾기 칸에 갑니다. Esc는 한 단계 뒤로 갑니다. 비교 창에서 누르면 검색창으로 돌아가고, 한 번 더 누르면 닫힙니다.
- **언어:** 기본은 시스템 설정을 따르고, 설정에서 한국어나 영어로 바꿀 수 있습니다.
- **업데이트:** 하루에 한 번 새 버전을 확인해 메뉴 막대에 조용히 표시합니다. 설정에서 끌 수 있습니다.

단어장은 `~/Library/Application Support/macDIC/vocabulary.json`에 저장하고, 하루에 한 번 `Backups` 폴더에 이전 상태를 남깁니다.

## 알아 둘 점

사전별 조회에는 Apple이 문서로 공개하지 않은 macOS 기능(DictionaryServices)을 씁니다. macOS가 바뀌면 동작하지 않을 수 있고, App Store에는 올릴 수 없습니다. Apple, 각 사전 출판사와 관계없는 개인 프로젝트입니다.

## 직접 빌드하기

Xcode 26 이상이 필요합니다.

```sh
./build.sh test            # 시험 실행
./build.sh app install     # 앱을 빌드해 /Applications에 설치
```

Developer ID 인증서가 없으면 내 Mac에서만 쓸 수 있게 서명합니다.

## 라이선스

macDIC은 [MIT 라이선스](LICENSE.txt)를 따르는 무료 오픈소스입니다. 저작권 표시를 남기면 누구나 쓰고, 고치고, 다시 배포할 수 있습니다. 이 라이선스는 macDIC에만 적용되며, 사전 내용의 권리는 각 출판사에 있습니다. 업데이트에는 별도 라이선스가 적용되는 [Sparkle](https://sparkle-project.org)을 씁니다.
