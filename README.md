# macDIC

**English** · [한국어](README.ko.md) · [日本語](README.ja.md) · [简体中文](README.zh-CN.md) · [繁體中文](README.zh-TW.md) · [Español](README.es.md) · [Français](README.fr.md) · [Deutsch](README.de.md)

Look up, compare, and collect English words using the dictionaries built into macOS. Made mainly for Korean learners of English. Apple's on-device AI explains how similar words differ and picks the one that fits your sentence.

<img src="docs/macdic-en.png" width="600" alt="macDIC in three steps: look up a word, compare similar words with Apple AI, and save words to your list">

**[⬇ Download macDIC](https://github.com/gncpro/macDIC/releases/latest)**

macDIC is a **menu bar app** that works on its own. It needs macOS 14 or later (AI explanations need macOS 26 or later and a Mac with Apple silicon) and is available in English and Korean.

## Apple AI

macDIC uses the Apple AI model built into your Mac, the one behind Apple Intelligence.

- **Explains the difference:** Compare two to four words, and it tells you when to use each one and what sets it apart. The explanation appears automatically.
- **Picks the right word:** Type the sentence or situation you have in mind, and it chooses the best of the words you are comparing and tells you why.
- **Suggests English for Korean words:** If the dictionaries have no English for a Korean word, such as 완성도, it suggests some in Quick Search. For other Korean words, press ⌘I. Suggestions are marked “AI”. They can be wrong, so check the meaning shown with each one.
- **Starts from the dictionary:** It is given the definitions and examples from the dictionaries on your Mac, which stay on screen so you can check them.
- **Stays on your Mac:** The model runs on the device. Your words and sentences are not sent to an AI server, and there is no account, API key, or fee.
- **Goes into your word list:** Save a comparison, and the explanation is saved with it as a note.

Explanations are in English or Korean, following the app's language.

**Requirements:** macOS 26 or later, a Mac with Apple silicon (M1 or later), and Apple Intelligence turned on. Without it, everything else still works, and macDIC shows the reason in Settings.

**Keep in mind:** The AI can be wrong, and it always picks one of your words even if none of them fits. Check the definitions too.

## Install

Download `macDIC-<version>.zip` from [Releases](https://github.com/gncpro/macDIC/releases/latest), unzip it, and move macDIC to your Applications folder.

## First, download the dictionaries

Turn on the dictionaries you want in the Dictionary app's settings, and macOS downloads them. macDIC uses these by default:

- New Ace English–Korean / Korean–English Dictionary
- New Oxford American Dictionary
- Oxford American Writer's Thesaurus

This repository contains no dictionary content. macDIC reads the dictionaries on your own Mac.

## Features

- **Quick Search:** Press your shortcut and start typing. Meanings appear as you type, in English or Korean. Press Enter to see the full meaning and examples, ⌘Enter to save the word, or ⌥Enter to compare it.
- **Look Up & Compare:** Enter up to four words separated by commas to see meanings, examples, and synonyms side by side. Enter a Korean word to compare the English words that match it. Japanese and French matches can appear too: select a Japanese–English or French–English dictionary in the Dictionary app, then turn it on in macDIC's Settings. To hide a language again, turn it off under **Also Show for Korean Words**. macOS has no dictionary that links Korean directly to these languages, so macDIC goes through English, and some matches may be off.
- **Listen:** Press ⌘L to hear a word in American English. Words with two pronunciations, such as *record*, are read as the dictionary shows. In the comparison window, ⌘L reads every word in turn. In Settings, you can switch to Korean, Japanese, or French (one language at a time) and choose a voice. macDIC uses the voices in macOS. For a more natural one, open System Settings > Accessibility > Read & Speak, click ⓘ next to System voice, and download a voice such as Nathan (Enhanced).
- **Word List:** Save meanings, examples, and notes, and export them as CSV. Deleted words can be restored from the Trash. You can group words by language in Settings.
- **iCloud Sync:** Your word list is kept in sync, through your own iCloud Drive, on Macs with the same Apple Account. It is on from the first launch, and you can turn it off in Settings to keep words only on this Mac. A new Mac also starts with your language, shortcut, and dictionary choices. You can use a Dropbox folder instead.
- **Shortcut:** Choose your own keys to show or hide the app. None is set at first. Quick Search opens with your Mac's English keyboard, and your original keyboard returns when it closes. You can pick another keyboard or turn this off. If your Mac has two or more keyboards, press ⌘K or the button in Quick Search to switch between them.
- **Keyboard:** Every function works without a mouse. Press Tab to reach the buttons, the arrow keys to choose, and Return to press. In the quick search, → completes the word. In the main window, ⌘1, ⌘2 and ⌘3 switch views, and ⌘F goes to the search field. Esc goes back one step: from a comparison to the search popup, then out of it.
- **Language:** Follows your system by default. You can switch to Korean or English in Settings.
- **Updates:** Checks for a new version once a day and shows it quietly in the menu bar. You can turn this off.

Your word list is stored in `~/Library/Application Support/macDIC/vocabulary.json`, with one backup per day in the `Backups` folder.

## Good to know

macDIC reads individual dictionaries through DictionaryServices features that Apple does not document. A macOS update could break them, and the app can't be offered on the App Store. macDIC is a free, open source project by General & Company. It is not affiliated with Apple or the dictionary publishers.

## Build from source

You need Xcode 26 or later.

```sh
./build.sh test            # run the tests
./build.sh app install     # build the app and install it in /Applications
```

Without a Developer ID certificate, the app is signed for use on your own Mac only.

## Support

macDIC is free. If you find it useful, consider buying me a coffee :)

[![Ko-fi](https://ko-fi.com/img/githubbutton_sm.svg)](https://ko-fi.com/beret21)

## License

macDIC is free and open source under the [MIT License](LICENSE.txt). You may use, modify and redistribute it as long as you keep the copyright notice. The license covers macDIC only. Dictionary content belongs to its publishers. Updates are handled by [Sparkle](https://sparkle-project.org), which has its own license.
