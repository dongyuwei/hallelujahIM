![Platform:macOS](https://img.shields.io/badge/platform-macOS-blue)
![Platform:windows](https://img.shields.io/badge/platform-windows-blue)
![Platform:linux](https://img.shields.io/badge/platform-linux-blue)
![github actions](https://github.com/dongyuwei/hallelujahIM/actions/workflows/ci.yml/badge.svg)
[![License: GPL v3](https://img.shields.io/badge/License-GPL%20v3-blue.svg)](http://www.gnu.org/licenses/gpl-3.0)
[![GitHub downloads](https://img.shields.io/github/downloads/dongyuwei/hallelujahIM/total?label=Downloads&labelColor=27303D&color=0D1117&logo=github&logoColor=FFFFFF&style=flat)](https://github.com/dongyuwei/hallelujahIM/releases)

**中文版** | [English Version](README-En.md)

# 哈利路亚英文输入法

哈利路亚英文输入法是一款智能英语输入法（macOS 当前版本要求 macOS 13.5+，另有独立移植的 Windows 版本）。其特性如下：

1. 离线词库较大较全，词频精准。参见 Google's [1/3 million most frequent English words](http://norvig.com/ngrams/count_1w.txt).
2. 内置拼写校正功能。不用担心拼写错误，能记住大概字形、发音，本输入法就会自动显示最可能的候选词。
3. 具备 Text-Expander 功能(可在偏好设置窗口中添加/删除)。 用户可以定义自己常用的词组，比如 `{"yem":"you expand me"}`，那么当输入 `yem` 时会显示 `you expand me`。
4. 即时翻译功能(显示音标，及英文单词的中文释义)。
5. 支持按拼音来输出对应英文。如输入`suanfa`，输入法会候选词中会显示 `algorithm`。
6. 支持按英文单词的模糊音来输入。 如输入 `cerrage` 或者 `kerrage` 可以得到 `courage` 候选词，也可以输入 `aosome` 或者 `ausome` 来得到 `awesome` 候选词。
7. 按键盘右侧`Command` 键可在 **智能英语**、**拼音**、**传统英语** 三种输入模式间循环切换（智能英语 → 拼音 → 传统英语 → 智能英语）。在偏好设置中开启 `Use left Shift to switch input modes` 后，轻按左侧 `Shift` 键也可以循环切换（该选项默认关闭，右侧 `Command` 键始终可用）；按住 `Shift` 输入大写字母或快捷键时不会触发切换。传统英语模式下按键直接透传给系统；智能英语模式提供英文候选与翻译；拼音模式下输入拼音即可打出中文。拼音模式默认关闭（在偏好设置中开启 `Enable pinyin (Rime) input`），关闭时循环切换会跳过拼音模式。
8. 选词方式：数字键 1~9 及 `Enter` 回车键和 `Space` 空格键均可选词提交。`Space` 空格键选词默认会自动附加一个空格在单词后面，可以在配置页面关闭自动附加空格功能。`Enter` 回车键选词则不会附加空格。
9. **拼音输入中文(Pinyin to Chinese)**：按`右Command` 键循环到拼音输入模式，输入拼音即可打出中文汉字，`空格` 或数字键提交高亮候选，`Enter` 回车键提交高亮候选（不附加空格）。用户当前输入的拼音会固定出现在候选列表的靠前位置（默认第 2 个，可在偏好设置中配置为第 1~5 个），按对应的数字键即可原样上屏（空格提交时同样遵循「自动附加空格」偏好）。当输入的字母串不可能是完整拼音时（如 `star`、`conside`，长度需 ≥4），面板默认显示前 3 个英文补全候选，且输入本身是词典词时排英文候选第 1 位（如 `book` 不会变成 `books`）；若完整拼音前缀至少有 3 个字母、覆盖输入的 70% 以上、尾部可视为简拼，且 Rime 有多个多字中文候选，则前 3 个中文候选排在英文补全之前，例如 `wend` 会优先显示“稳定、温度、文档”，英文补全仍保留在中文之后；`book`、`star`、`hello` 等仍保持英文优先。输入达 5 个字母且无前缀命中时退化为拼写纠正（如 `conectivity` → `connectivity`）；仍是合法拼音时（如 `zhongwen`、`women`）行为不变。再次按`右Command` 循环到智能英语模式。
10. **自绘网格候选面板**：候选面板由输入法自身实现（`CandidatePanel` + `CandidatePanelState`），候选以网格显示，Rime 每页提供 50 个中文候选，列数可配置（5–9 列，默认 7 列）；面板最多同时显示 5 行，方向键移出可见区域时会自动滚动候选窗口，但目前不显示滚动条。网格布局参考了 [SwiftType](https://github.com/mgxv/SwiftType/) 输入法的 Grid Panel 实现：方向键导航，首次按 `↓` 展开网格，之后上下左右均可导航，在第一行再按 `↑` 收起；`←`/`→` 在当前行内循环移动；空格/回车/数字键提交高亮候选。
11. **翻译集成到候选面板（取代独立翻译窗口）**：高亮词的音标与翻译直接绘制在候选面板底部一行（无翻译时自动隐藏），不再使用独立的悬浮窗口。选中不同候选即时刷新。
12. **候选面板皮肤**：内置 6 套候选面板皮肤 —— Matrix 矩阵（默认）、Verdant 青葱、Carbon 碳黑、Graphite 石墨、Tangerine 橘色、Classic 暗色，在偏好设置窗口的 `Skin` 下拉框中切换，即时生效。五套彩色皮肤的设计来自 [Remix-Design/Sogou-Input-Skin](https://github.com/Remix-Design/Sogou-Input-Skin) 的开源效果图。

# 下载与安装

1. 下载编译好的输入法应用（注意：不要点击 "Clone or download"，要从下面的链接下载 pkg 文件或者 exe 文件）

- macOS 26.6.2(Tahoe) 及以上版本：https://github.com/dongyuwei/hallelujahIM/releases/latest 下载 pkg 自动安装文件
- 旧版本 v1.7.2（适用于较老 macOS，不含新版功能）：https://github.com/dongyuwei/hallelujahIM/releases/tag/v1.7.2 下载 pkg 自动安装文件
- macOS 10.9 ~ 10.11 老版本（Deprecated version）: https://github.com/dongyuwei/hallelujahIM/releases/tag/v1.1.1 需要手动安装 app 文件
- **Windows 版本**: 基于 PIME 移植到 Windows 平台，https://github.com/dongyuwei/Hallelujah-Windows 下载 exe 安装文件
- Linux：https://github.com/fcitx-contrib/fcitx5-hallelujah 感谢[Qijia Liu](https://github.com/eagleoflqj)！
- Android: https://github.com/dongyuwei/Hallelujah-Android 测试版
- iOS: https://github.com/my-private-code/Luckey-SimpleKeyboard 测试版

2. 打开下载后的 hallelujah .pkg 文件，会按“仅当前用户”方式安装到 `~/Library/Input Methods/`（无需 root，也不会安装到系统目录），安装后会尝试自动注册、启用。注意：macOS 26 及以上对**未做 Developer ID 公证**的第三方输入法限制自动持久注册/启用——若安装后未自动出现在输入法菜单中，请**退出当前用户重新登录**（登录扫描会持久化注册），或按下方提示在 Input Sources 中手动 `+` 添加 Hallelujah。

> **⚠️ Attention:** 当前版本没有做 **Developer ID 开发者签名和 Apple 公证（notarization）**，macOS（尤其是 macOS 14+ 以及 macOS 26 及以上）因此限制第三方输入法的静默自动注册与启用持久化。所以目前**首次安装或更新后，如果输入法不能正常使用或切换不出来，通常需要退出当前用户重新登录一次，并在 Input Sources 中手动 `-` 删除再 `+` 添加一次 Hallelujah**（让系统重新写入持久启用列表）。后续如果采用 Developer ID 签名并通过 Apple 公证，这类手动干预的限制才能消除。

> **⚠️ 老用户迁移说明：** 早期版本默认装在系统目录 `/Library/Input Methods/hallelujah.app`，现在改为装到当前用户目录 `~/Library/Input Methods/`。安装脚本会自动尝试清理 `/Library` 下的旧副本并从 LaunchServices 注销旧路径；如果旧副本属主是 root 导致脚本无法删除（脚本不会为此弹出 sudo 提权），终端或安装日志会给出提示，请执行一次 `sudo rm -rf "/Library/Input Methods/hallelujah.app"` 清掉旧包，避免菜单里出现两个 Hallelujah 或切到旧版本。

> **⚠️ Attention:** macOS 14 以上系统用户需要在 Input source 中手动添加 Hallelujah 输入法（同样源于上述未做 Developer ID 公证的系统限制）：
<img width="651" alt="image" src="https://github.com/user-attachments/assets/f68fbe99-f62b-496d-9233-3de6f1ad2f87" />
<img width="550" height="373" alt="image" src="https://github.com/user-attachments/assets/0f5bb3d1-82f5-4759-a8e7-b91e5f3865d7" />

> **⚠️ Attention:** 重启之后如果输入法没有自动添加，请前往 设置 → 键盘 → 文字输入 手动添加。





注意：因为本程序不是通过 App Store 发布的，也没有做 Developer ID 签名和公证（notarization），macOS 会有下面的安全警告。不同系统版本的绕过方式不同：

- macOS 14 及更早版本：选中 hallelujah pkg 安装程序，右键点击 `Open` 来打开，即可开始安装输入法。
- macOS 15 (Sequoia) 及以上版本：右键 `Open` 已不再生效。需要打开 `系统设置` → `隐私与安全性`（Privacy & Security），向下滚动找到被拦截的提示，点击 `仍要打开`（Open Anyway）。
- 也可以在终端中移除隔离属性后直接双击安装：`xattr -d com.apple.quarantine ~/Downloads/hallelujah-*.pkg`

![unidentified](https://github.com/dongyuwei/hallelujahIM/blob/master/snapshots/unidentified.png?raw=true)

# 为什么叫 hallelujah 这个名字?

主要是受这篇文章启发： [hallelujah_autocompletion](https://daringfireball.net/2006/10/hallelujah_autocompletion).

# 少数派网友（@北堂岚舞）测评

[英文拼写心里「没底」？这个输入法能把拼音补全为英文：哈利路亚输入法](https://sspai.com/post/56572)

# 偏好设置

点击输入法菜单中的 `Preferences` 打开偏好设置窗口。
![preference](https://github.com/dongyuwei/hallelujahIM/blob/master/snapshots/preference.png)


- **Enable pinyin (Rime) input（拼音输入）**：默认关闭。开启后按 `右Command` 循环切换时会经过拼音模式，输入拼音即可打出中文；关闭时切换直接在智能英语和传统英语之间往返。
- **Use left Shift to switch input modes（左 Shift 切换输入模式）**：默认关闭。开启后轻按左侧 `Shift` 键即可像 `右Command` 键一样在三种输入模式间循环切换；按住 `Shift` 输入大写字母或快捷键时不会触发切换。`右Command` 键始终可用。
- **Pinyin raw input candidate position（拼音原始输入候选位置）**：默认第 2 个。拼音模式下用户当前输入的拼音固定占据该候选位置（可配置为第 1~5 个），按对应数字键即可原样上屏；设为第 1 个时空格/回车提交的就是原始输入本身。
- **Grid columns（网格列数）**：候选面板以网格显示，列数可配置（5–9 列，默认 7 列；数字键只能选到 9，故上限为 9，少于 5 列就没有网格的意义）。列宽按「当前屏幕上的行」自适应：收起时只按首行排版（保持紧凑），展开时按可见的那几行排版（不会为滚出屏幕的词预留宽度）；因此展开/收起是一次有意的重排，滚动到下一屏时列宽会重新适配，而同一屏内导航列不会移动；每列都预留等宽的数字槽位，所以有数字的行和没数字的行单词左边缘对齐。首次按 `↓` 展开全部行列，之后方向键导航（`←`/`→` 在行内循环，行首再按 `↑` 收起），空格/回车/数字键提交高亮候选。高亮词的音标与翻译显示在面板底部一行，无翻译时自动隐藏。
- **Substitutions（自定义短语）**：在原生偏好设置窗口中添加/删除短语替换规则；快捷键按大小写不敏感处理（如 `YEM` 与 `yem` 等价），输入快捷键时对应扩展文本会作为候选出现。
- **注**：Caps Lock 开启状态不影响 `右 Command`（或开启后的左 `Shift`）释放切换输入模式。
- **Skin（皮肤）**：候选面板配色，默认 `Matrix 矩阵`（深蓝黑底、青绿高亮）。另有 `Verdant 青葱`（白底圆角、绿色高亮）、`Carbon 碳黑`（深灰黑底、白色文字）、`Graphite 石墨`（纯白、黑色文字）、`Tangerine 橘色`（白底橙框、橙色高亮）、`Classic 暗色`（早期默认配色）。切换即时生效，无需重启输入法。五套彩色皮肤的设计来自 [Remix-Design/Sogou-Input-Skin](https://github.com/Remix-Design/Sogou-Input-Skin)。

# 开发指南

构建、调试、测试、打包、数据存储与内部实现等开发相关内容，见 [dev-guide.md](dev-guide.md)（英文）。

## 开源协议

GPL3(GNU GENERAL PUBLIC LICENSE Version 3)

## AI 使用政策 / AI Usage Policy

本项目作者**未授权 Anthropic, PBC 及其关联公司——包括 Claude 系列模型、ClaudeBot / Claude-Web 等爬虫与训练管线——对本仓库内容进行访问、采集、抓取、索引、用于模型训练 / 微调 / 蒸馏、评测或基准测试**。作者明确反对 Anthropic 的所作所为；本声明同时构成对文本与数据挖掘（TDM）的保留声明（机器可读版本见根目录 [ai.txt](ai.txt)）。

本项目以 GPL-3.0 发布：依据 GPL-3.0 已获得的复制、修改与再分发权利不因本声明而改变；本声明表达作者立场，并就作者原创部分构成"未授予相关同意"的意思表示。

The author of this project has **NOT granted Anthropic, PBC or its affiliates—including Claude models, ClaudeBot / Claude-Web crawlers, and training pipelines—any right to access, crawl, index, ingest, train / fine-tune / distill on, evaluate, or benchmark this repository**. The author objects to Anthropic's practices; this statement also constitutes a text-and-data-mining (TDM) reservation (machine-readable version in [ai.txt](ai.txt) at the repo root).

This project is released under GPL-3.0: rights already granted under GPL-3.0 are not affected by this statement. It expresses the author's position and records the author's non-consent with respect to the author's own contributions.

## 感谢以下开源项目:

1. [FMDB](https://github.com/ccgus/fmdb)，SQLite 数据库封装库，用于高效的前缀匹配查询。
2. [cc-cedict](https://cc-cedict.org/wiki/)：`dictionary/cedict.json` 由它转换而来，是拼音-英语词库，用于生成数据库中的 `cedict_pinyin` 表。
3. [librime](https://github.com/rime/librime)，中州韵输入法引擎，拼音输入模式的核心；配套的 [rime-prelude](https://github.com/rime/rime-prelude)、[rime-luna-pinyin](https://github.com/rime/rime-luna-pinyin)（朙月拼音方案与词典）、[rime-stroke](https://github.com/rime/rime-stroke)（笔画反查）、[rime-essay](https://github.com/rime/rime-essay)（八股文词频）与 [OpenCC](https://github.com/BYVoid/OpenCC)（简繁转换）一同构成了拼音模式的基础数据。扩展术语词典 `rime-data/cs_ai.dict.yaml` 来自 [mizorewww/rime-qwen-freq](https://github.com/mizorewww/rime-qwen-freq) 的 [v0.4.0 发布文件](https://github.com/mizorewww/rime-qwen-freq/releases/tag/v0.4.0)（MIT 协议），其中的计算机与 AI 术语词频由 Qwen3-14B-Base 离线校准。
4. [cmudict](http://www.speech.cs.cmu.edu/cgi-bin/cmudict) and https://github.com/mphilli/English-to-IPA， 国际音标。
5. [talisman](https://github.com/Yomguithereal/talisman)，使用其中的 phonex 算法，实现模糊近似音输入。
6. [MDCDamerauLevenshtein](https://github.com/modocache/MDCDamerauLevenshtein)，配合 talisman 的 phonex 算法，在音似词中按 Damerau Levenshtein 编辑距离筛选最接近的候选词。
7. [鼠鬚管 squirrel 输入法](https://github.com/rime/squirrel) 哈利路亚输入法安装包 pkg 的制作 copy/参考了 squirrel 的实现。
8. [SwiftType](https://github.com/mgxv/SwiftType/)，网格候选面板的导航语义（首次按下展开、四向导航、行内循环）参考了其 Grid Panel 实现，感谢 [mgxv](https://github.com/mgxv)！
9.  [Sogou-Input-Skin](https://github.com/Remix-Design/Sogou-Input-Skin)，五套彩色候选面板皮肤（Matrix、Verdant、Carbon、Graphite、Tangerine）来自其开源设计效果图，感谢 [xiaochun](https://github.com/xiaochunjimmy)！

## 问题反馈，意见和建议

请提交问题单到 https://github.com/dongyuwei/hallelujahIM/issues

## 咨询服务

提供输入法功能定制开发。联系方式：

- 微信: dongyuwei
- gmail: newdongyuwei

## 一些截图

![english-grid-h-closed](https://github.com/dongyuwei/hallelujahIM/blob/master/snapshots/english-grid-h-closed.png)
![english-grid-h](https://github.com/dongyuwei/hallelujahIM/blob/master/snapshots/english-grid-h.png)
![pinyin-grid-h](https://github.com/dongyuwei/hallelujahIM/blob/master/snapshots/pinyin-grid-h.png)

## Star History

[![Star History Chart](https://star-history.dera.page/svg?repos=dongyuwei/hallelujahIM)](https://star-history.dera.page/dongyuwei/hallelujahIM)
