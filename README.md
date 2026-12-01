<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/brand/mosto-works-lockup-dark.svg">
    <img src="docs/brand/mosto-works-lockup.svg" alt="磨石工坊 · Mosto Works" height="40">
  </picture>
</p>

# Mosto键盘 · Mosto Keyboard（iOS）

![Mosto](docs/images/mosto_sheet.png)

由 **磨石工坊 · Mosto Works** 出品的纯离线 iOS 中英文自定义输入法：以 **标准全拼（26 键）与单手九宫格（T9）** 为主角、内置可选双拼方案，核心是 **按触点几何位置的整句自动纠错** —— 点偏到相邻键、漏按、多按或换位时，结合手指落点概率与本机双段语言模型，把首选自然扶正为最可能想打的词句。

## 核心能力与工程基线（v1.0 / R124）

| 项目 | 说明 |
|---|---|
| 主角方案 | 开箱即用标准 **26 键全拼**（含简拼、半截音节、中英混输）与 **单手九宫格（T9）**；设置内提供可选双拼方案（兼容小鹤键位规则）及伴侣 App 键位练习；所有方案均共享触点自动纠错 |
| 触点自动纠错 | 高斯触点模型 + 本机词库与语言模型联合解码；支持邻键误触、句中/句末多按、漏按与相邻键换位自动扶正；纠错生效时首选呈现轻量底色与 2pt 微光条，空格上屏后候选栏左侧保留 `↩` 一键撤回芯片（点它或立刻按退格即可还原原字母） |
| 离线词库与语言模型 | 全部离线资源共 **64 MB**（`Keyboard/Resources`），基于 [rime-wanxiang-data](https://github.com/amzxyz/rime-wanxiang-data)（CC BY 4.0）、[chinese-xinhua](https://github.com/pwxcoo/chinese-xinhua)（MIT）与 [mozillazg pinyin-data / phrase-pinyin-data](https://github.com/mozillazg/phrase-pinyin-data)（MIT）离线整理、去碎话净化与蒸馏：`lexicon.bin` **11.08 MiB**（414 音节 / **402,692** 条真词库，含 **19,003** 新华字典级唯一单字、**30,304** 条完整汉语成语与成年职场/大学/生活高频词组）、`grammar.gram` **48.20 MiB** 8-bit 量化双段内存映射语言模型 `Mosto::GramV2`、`english.bin` **3.70 MiB** 英文词表；全拼 35/35、双拼 40/40 质量门禁全绿 |
| 候选栏与展开网格 | 42pt 高密度单行候选条，支持原生惯性横滑、向下轻拉展开完整网格；展开态内置顶部音节前缀筛选条（如 `nihao · 2字`、`ni · 单字`，无上下文时回退为 `前2字` / `单字`）、底部「全部 / 词组 / 单字」三态切换、等宽 7 列单字网格（精准同音单字优先）、多段组合「撤回上段」以及长按多字词组「以词定字」 |
| 个人习惯与衰减 | 本机记录选过的词组、多段句子衔接与每键独立触点偏移，配合 30 天时间衰减防止旧词长期霸榜；支持自造词完整拼写与声母简拼直出；长按候选词即可一键忘词 |
| 8 格主控台与单手模式 | 顶栏齿轮直达 8 格（2x4）硬件主控台，一键切换输入方案、26/9 键、单手模式（84% 竖屏左右贴边，候选栏与面板同步对齐）、纯字母 ABC 零干预模式、模糊音、触感反馈与外观 |
| 成熟英文与中英混输 | 中文模式下直接输入完整英文词（如 `ok -> OK`、`ios -> iOS`、`iphone -> iPhone`、`github -> GitHub`）；英文模式支持 4.4 万词触点纠错、句首自动大写、离线下一词联想与纯字母 ABC 模式 |
| 超扁平简洁皮肤与伴侣 App | 键盘提供 **原生超扁平简洁皮肤**（去立体投影与渐变，日间纯白/深空灰平直键帽 + 柔和浅灰底板 `#E4E6EB` + 克制单一强调色）与 **Mosto 双材质**（日光暖瓷 / 夜灯炭紫微扁平雕塑键帽）一键切换；伴侣 App 采用克制工业精工商务风格（日间阳极氧化铝灰 / 夜间深空石墨黑与拉丝钛银），提供双皮肤试触、真机验通、手势图谱、隐私说明与磨石工坊同门作品导流 |
| 手势、心算与短语 | 标点轻上滑直出副符号、首行 `q–p` 上滑直出数字、按住空格左右拖动移光标（其余键帽暗化并显示游标标尺）、智能括号跳出；组字左划退格一键清空、空闲左划退格整词删除并支持 `↩` 撤回；内置纯 Swift 四则心算（如 `286/4=`）、相对日期联想与本机系统文本替换（`UILexicon` 60 秒轻节流） |
| 表情与颜文字 | 横滑切页的 Emoji 面板（常用 + 8 大标准分类，仅展示当前系统可渲染表情，来自 [Emojibase](https://github.com/milesj/emojibase) MIT 与 [Unicode CLDR](https://github.com/unicode-org/cldr) Unicode-3.0）与宽度自适应 200+ 颜文字面板 |
| 极速架构与零抖动 | 真实键盘扩展（`.appex`）采用零 `setMarkedText` XPC 架构，杜绝 Safari / WKWebView 组合态卡顿与光标漂移；两阶段启动、面板懒加载、纯 Frame 布局锁定高度零弹跳、连打 `<130ms` 自动抑制遮挡气泡 |
| 纯离线与零 AI 边界 | 键盘扩展零联网、零读取剪贴板、零广告与统计 SDK、不含生成式 AI 或云端大模型；不开启「允许完全访问」照常完整打字，开启后仅用于按键震动与系统按键音 |

## 常用键位与手势

- **空格**：上屏首选；按住左右拖动精确移光标；成对括号内智能显示 `跳出 》`；算式末尾预览并上屏结果。
- **回车**：组字时上屏原字母；空闲态执行宿主操作（发送 / 搜索 / 换行）。
- **退格**：逐键回退；组字态左划一键清空并保留 `↩` 撤回；空闲态左划删除整词并保留 `↩` 撤回；长按加速逐词快删。
- **候选栏**：横滑浏览更多候选；轻下滑或点右侧箭头展开完整网格，支持音节前缀筛选、等宽单字网格与长按多字词组「以词定字」。
- **底行**：`123` · 表情键（单击开表情、双击开颜文字、按住直达键盘设置）· 空格（双拼模式显示 `双拼`）· `，`（轻上滑直出 `。`，长按更多标点）· `中/英` · 换行。

## 小鹤双拼的名称与权利

“小鹤双拼”“小鹤音形”是小鹤（[flypy.cc](https://flypy.cc)）发布的输入方案名称，相关名称、标识及商标等权利归其权利人所有。本项目与小鹤及其权利人没有隶属、合作、授权或背书关系。本项目中的“小鹤双拼”只指与该方案兼容的键位规则（每个声母、韵母对应的按键），依据公开的汉语拼音规则独立实现；不包含、不分发小鹤音形码表、小鹤官方软件或其词库，也不使用小鹤的标识。如权利人认为使用方式不妥，请在 Issues 或通过官方支持渠道联系。

## 许可

Mosto键盘应用代码、解码算法与视觉资产为 **磨石工坊 · Mosto Works** 原创专有作品，见 `LICENSE`。

内置离线数据全部采用宽松开放许可或署名许可（零 Copyleft / GPL），完整许可文本见 `ThirdParty/`、官网 [notices.html](https://mostoworks.com/keyboard/notices.html) 与 App「关于 › 第三方致谢与合规声明」：

- 中文词库与语言模型（整句解码 + 上下文联想）：来自 [万象开放语料 rime-wanxiang-data](https://github.com/amzxyz/rime-wanxiang-data)（作者 amzxyz，CC BY 4.0），经 `Tools/build_lexicon.py` 与 `Tools/distill_grammar.py` 离线整理与量化蒸馏；
- 新华字典单字全集、成语词库与标准拼音校核：[chinese-xinhua](https://github.com/pwxcoo/chinese-xinhua)（MIT）及 [mozillazg pinyin-data / phrase-pinyin-data](https://github.com/mozillazg/phrase-pinyin-data)（MIT），由 `Tools/upgrade_lexicon_r124_foundation.py` 离线合成与去碎话净化；
- 英文词表（中英混输与英文纠错）：来自 SymSpell `frequency_dictionary_en_82_765`（MIT，基于 Google Books Ngram CC BY 3.0 与 SCOWL）与万象英文词表（CC BY 4.0），生成脚本见 `Tools/build_english.py` 与 `Tools/build_english_bin.py`；
- 表情与检索词元数据：[Emojibase](https://github.com/milesj/emojibase)（MIT）与 [Unicode CLDR](https://github.com/unicode-org/cldr)（Unicode-3.0）。

## 隐私

键盘全程不联网，不含任何统计、广告或崩溃上报代码。打字内容、学过的词和触点习惯只保存在设备上的键盘扩展本机容器内。“允许完全访问”仅用于按键震动与系统按键音。官网隐私政策：[https://mostoworks.com/keyboard/privacy.html](https://mostoworks.com/keyboard/privacy.html)。
