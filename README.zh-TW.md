# macDIC

[English](README.md) · [한국어](README.ko.md) · [日本語](README.ja.md) · [简体中文](README.zh-CN.md) · **繁體中文** · [Español](README.es.md) · [Français](README.fr.md) · [Deutsch](README.de.md)

使用 macOS 內建的辭典查英文單字、比較相近的單字，並整理成單字本。主要為母語是韓語的英語學習者設計。Mac 內建的 Apple AI 會說明相近單字之間的差異，並選出適合你句子的單字。

<img src="docs/macdic-en.png" width="600" alt="macDIC 畫面：查單字、用 Apple AI 比較相近的單字、單字本">

**[⬇ 下載 macDIC](https://github.com/gncpro/macDIC/releases/latest)**

macDIC 是一款可獨立使用的**選單列 App**，不需安裝其他軟體。需要 macOS 14 或以上版本（AI 說明需 macOS 26 或以上版本以及搭載 Apple 晶片的 Mac），介面語言為韓文和英文。

## Apple AI

macDIC 使用 Mac 內建的 Apple AI 模型，也就是 Apple Intelligence 所用的模型。

- **說明差異：** 比較 2 至 4 個單字時，自動說明每個單字在什麼情況下使用，以及與其他單字有何不同。
- **推薦合適的單字：** 輸入你想寫的句子或情境，它會從正在比較的單字中選出最合適的一個，並說明理由。
- **推薦英文說法：** 查詢韓英辭典中沒有的韓文詞（如「완성도」，即「完成度」）時，會在快速搜尋中推薦英文說法。辭典中已有的韓文詞，也可以按 ⌘I 查看推薦。推薦結果標有「AI」，可能有誤，請核對一同顯示的釋義。
- **以辭典為依據：** 會把你 Mac 上辭典的釋義和例句提供給 AI。辭典釋義也顯示在同一畫面，方便核對。
- **在你的 Mac 上處理：** AI 在裝置上執行，不會把你輸入的單字和句子傳送到 AI 伺服器，也不需要帳號、API 金鑰或費用。
- **存入單字本：** 儲存比較結果時，AI 說明也會作為筆記一併儲存。

說明使用 App 的介面語言（韓文或英文）。

**使用條件：** macOS 26 或以上版本、搭載 Apple 晶片的 Mac（M1 或後續機型），並開啟 Apple Intelligence。不符合條件的 Mac 仍可使用其他所有功能，並可在 macDIC 的設定中查看原因。

**請注意：** AI 說明可能有誤。即使沒有合適的單字，它也會選出一個，因此請同時參考辭典釋義。

## 安裝

從 [Releases](https://github.com/gncpro/macDIC/releases/latest) 下載 `macDIC-<版本>.zip`，解壓縮後將 macDIC 移到「應用程式」檔案夾。

## 準備：下載辭典

在「辭典」App 的設定中勾選要用的辭典，macOS 就會自動下載。預設使用以下辭典：

- New Ace 英韓辭典 / 韓英辭典
- New Oxford American Dictionary
- Oxford American Writer's Thesaurus

本儲存庫不含任何辭典內容，macDIC 讀取的是你自己 Mac 上的辭典。

## 功能

- **快速查詢：** 按下你設定的快速鍵並開始輸入，釋義會立即顯示，英文和韓文都可以。按 Enter 查看完整釋義和例句，按 ⌘Enter 存入單字本，按 ⌥Enter 進行比較。
- **查詢與比較：** 輸入以逗號分隔的單字（最多 4 個），並排顯示釋義、例句和同義詞。輸入韓文時，會比較對應的英文單字。也可以一併顯示日文和法文單字：先在「辭典」App 中勾選日英或法英辭典，再到 macDIC 的設定中開啟該辭典。若只想重新隱藏某種語言，請在「Also Show for Korean Words」中將其關閉。macOS 沒有把韓文與這些語言直接對應的辭典，需要透過英文查詢，因此釋義可能有偏差。
- **聽發音：** 按 ⌘L 即可用美式英文朗讀單字。record 這類有兩種發音的單字，會依辭典標示的發音朗讀。在比較視窗中，會依序朗讀所有單字。可在設定中切換為韓文、日文或法文（一次一種語言），也可以選擇聲音。聲音來自 macOS。想要更自然的聲音，請打開「系統設定」→「輔助使用」→「閱讀與朗讀」，按一下「系統聲音」旁的 ⓘ 下載，推薦 Nathan 的高音質版本（約 120 MB）。
- **單字本：** 儲存釋義、例句和筆記，並可輸出成 CSV。刪除的單字可以從垃圾桶還原。可在設定中依語言分組顯示。
- **iCloud 同步：** 透過你自己的 iCloud 雲碟，在使用同一 Apple 帳號的 Mac 之間同步單字本。首次啟動時開啟，可在設定中關閉，關閉後只儲存在這部 Mac。新的 Mac 也會沿用你的語言、快速鍵和辭典選擇。也可以改用 Dropbox 檔案夾。
- **快速鍵：** 自行設定打開和關閉 App 的按鍵，一開始未設定。查詢視窗打開時會切換到 Mac 的英文鍵盤，關閉後恢復原本的鍵盤。也可以選擇其他鍵盤或關閉此功能。如果 Mac 上啟用了兩個以上的鍵盤，可在查詢視窗中按 ⌘K 或點按右側按鈕切換。
- **鍵盤：** 不用滑鼠即可使用所有功能。按 Tab 移到各個按鈕，用方向鍵選擇，按 Return 執行。在快速搜尋中按 → 可自動完成單字。在主視窗中，⌘1、⌘2、⌘3 切換畫面，⌘F 跳到搜尋欄。按 Esc 返回上一步：從比較畫面回到搜尋視窗，再按一次即可關閉。
- **語言：** 預設依照系統設定。系統語言不是韓文時顯示英文。
- **更新：** 每天檢查一次新版本，並在選單列安靜地提示，可在設定中關閉。

單字本儲存在 `~/Library/Application Support/macDIC/vocabulary.json`，每天在 `Backups` 檔案夾中備份一次。

## 注意事項

依辭典查詢使用了 Apple 未公開文件的 macOS 功能（DictionaryServices）。macOS 更新後可能失效，也無法在 App Store 上架。macDIC 是 General & Company 發布的免費開源專案，與 Apple 及各辭典出版社無關。

## 從原始碼建置

需要 Xcode 26 或以上版本。

```sh
./build.sh test            # 執行測試
./build.sh app install     # 建置 App 並安裝到 /Applications
```

如果沒有 Developer ID 憑證，App 的簽章僅供在自己的 Mac 上使用。

## 支持

macDIC 免費使用。如果覺得有幫助，歡迎請我喝杯咖啡 :)

[![Ko-fi](https://ko-fi.com/img/githubbutton_sm.svg)](https://ko-fi.com/beret21)

## 授權

macDIC 是採用 [MIT 授權條款](LICENSE.txt)的免費開源軟體。只要保留著作權聲明，任何人都可以使用、修改和再散布。此授權僅適用於 macDIC，辭典內容的權利屬於各出版社。更新功能使用 [Sparkle](https://sparkle-project.org)，它有自己的授權條款。
