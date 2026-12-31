# macDIC

[English](README.md) · [한국어](README.ko.md) · [日本語](README.ja.md) · **简体中文** · [繁體中文](README.zh-TW.md) · [Español](README.es.md) · [Français](README.fr.md) · [Deutsch](README.de.md)

使用 macOS 自带的词典查英语单词、比较近义词，并整理成单词本。主要面向母语为韩语的英语学习者。Mac 内置的 Apple AI 会讲解近义词之间的差异，并选出适合你句子的单词。

<img src="docs/macdic-en.png" width="600" alt="macDIC 界面：查单词、用 Apple AI 比较近义词、单词本">

**[⬇ 下载 macDIC](https://github.com/gncpro/macDIC/releases/latest)**

macDIC 是一款可独立使用的**菜单栏应用**，无需安装其他软件。需要 macOS 14 或更高版本（AI 讲解需 macOS 26 或更高版本以及搭载 Apple 芯片的 Mac），界面语言为韩语和英语。

## Apple AI

macDIC 使用 Mac 内置的 Apple AI 模型，也就是 Apple 智能所用的模型。

- **讲解差异：** 比较 2 至 4 个单词时，自动说明每个单词在什么情况下使用，以及与其他单词有何不同。
- **推荐合适的单词：** 输入你想写的句子或情境，它会从正在比较的单词中选出最合适的一个，并说明理由。
- **推荐英语表达：** 查找韩英词典中没有的韩语词（如“완성도”，即“完成度”）时，会在快速搜索中推荐英语表达。词典中已有的韩语词，也可以按 ⌘I 查看推荐。推荐结果标有“AI”，可能有误，请核对一同显示的释义。
- **以词典为依据：** 会把你 Mac 上词典的释义和例句提供给 AI。词典释义也显示在同一界面，方便核对。
- **在你的 Mac 上处理：** AI 在设备上运行，不会把你输入的单词和句子发送到 AI 服务器，也不需要账户、API 密钥或费用。
- **存入单词本：** 保存比较结果时，AI 讲解也会作为笔记一并保存。

讲解使用应用的界面语言（韩语或英语）。

**使用条件：** macOS 26 或更高版本、搭载 Apple 芯片的 Mac（M1 或更新机型），并开启 Apple 智能。不满足条件的 Mac 仍可使用其他全部功能，并可在 macDIC 的设置中查看原因。

**请注意：** AI 讲解可能出错。即使没有合适的单词，它也会选出一个，因此请同时参考词典释义。

## 安装

从 [Releases](https://github.com/gncpro/macDIC/releases/latest) 下载 `macDIC-<版本>.zip`，解压后将 macDIC 移到“应用程序”文件夹。

## 准备：下载词典

在“词典”应用的设置中勾选要用的词典，macOS 会自动下载。默认使用以下词典：

- New Ace 英韩词典 / 韩英词典
- New Oxford American Dictionary
- Oxford American Writer's Thesaurus

本仓库不包含任何词典内容，macDIC 读取的是你自己 Mac 上的词典。

## 功能

- **快速查词：** 按下你设定的快捷键并开始输入，释义会即时显示，英语和韩语均可。按 Enter 查看完整释义和例句，按 ⌘Enter 存入单词本，按 ⌥Enter 进行比较。
- **查词与比较：** 输入用逗号分隔的单词（最多 4 个），并排显示释义、例句和同义词。输入韩语时，会比较对应的英语单词。还可以一并显示日语和法语单词：先在“词典”应用中勾选日英或法英词典，再在 macDIC 的设置中打开该词典。如果只想重新隐藏某种语言，请在“Also Show for Korean Words”中将其关闭。macOS 没有把韩语与这些语言直接对应的词典，需要通过英语查找，因此释义可能有偏差。
- **听发音：** 按 ⌘L 即可用美式英语朗读单词。record 这类有两种发音的单词，会按词典标注的发音朗读。在比较窗口中，会依次朗读所有单词。可在设置中切换为韩语、日语或法语（一次一种语言），也可以选择声音。声音来自 macOS。想要更自然的声音，请打开“系统设置”→“无障碍”→“阅读与朗读”，点按“系统声音”旁的 ⓘ 下载，推荐 Nathan 的高音质版本（约 120 MB）。
- **单词本：** 保存释义、例句和笔记，并可导出为 CSV。删除的单词可以从废纸篓恢复。可在设置中按语言分组显示。
- **iCloud 同步：** 通过你自己的 iCloud 云盘，在使用同一 Apple 账户的 Mac 之间同步单词本。首次启动时开启，可在设置中关闭，关闭后只保存在这台 Mac 上。新的 Mac 还会沿用你的语言、快捷键和词典选择。也可以改用 Dropbox 文件夹。
- **快捷键：** 自行设定打开和关闭应用的按键，初始为空。查词窗口打开时会切换到 Mac 的英语键盘，关闭后恢复原来的键盘。也可以选择其他键盘或关闭此功能。如果 Mac 上启用了两个以上的键盘，可在查词窗口中按 ⌘K 或点按右侧按钮切换。
- **键盘：** 无需鼠标即可使用全部功能。按 Tab 移到各个按钮，用方向键选择，按回车执行。在快速搜索中按 → 可自动补全单词。在主窗口中，⌘1、⌘2、⌘3 切换界面，⌘F 跳到搜索栏。按 Esc 返回上一步：从比较界面回到搜索窗口，再按一次即可关闭。
- **语言：** 默认跟随系统设置。系统语言不是韩语时显示英语。
- **更新：** 每天检查一次新版本，并在菜单栏安静地提示，可在设置中关闭。

单词本保存在 `~/Library/Application Support/macDIC/vocabulary.json`，每天在 `Backups` 文件夹中备份一次。

## 注意事项

按词典查询使用了 Apple 未公开文档的 macOS 功能（DictionaryServices）。macOS 更新后可能失效，也无法在 App Store 上架。macDIC 是 General & Company 发布的免费开源项目，与 Apple 及各词典出版社无关。

## 从源代码构建

需要 Xcode 26 或更高版本。

```sh
./build.sh test            # 运行测试
./build.sh app install     # 构建应用并安装到 /Applications
```

如果没有 Developer ID 证书，应用的签名仅供在自己的 Mac 上使用。

## 支持

macDIC 免费使用。如果觉得有帮助，欢迎请我喝杯咖啡 :)

[![Ko-fi](https://ko-fi.com/img/githubbutton_sm.svg)](https://ko-fi.com/beret21)

## 许可

macDIC 是采用 [MIT 许可证](LICENSE.txt)的免费开源软件。只要保留版权声明，任何人都可以使用、修改和再分发。该许可证仅适用于 macDIC，词典内容的权利归各出版社所有。更新功能使用 [Sparkle](https://sparkle-project.org)，它有自己的许可证。
