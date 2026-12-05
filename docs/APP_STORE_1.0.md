# Mosto键盘 v1.0 App Store Connect 上架资料包（R136 正式候选基线）

## 一、App 信息（App Information）

| App Store Connect 字段 | 字符上限 | 简体中文（zh-Hans，主语言） | English (U.S.) | 字符数核验 |
| ----- | ----- | ----- | ----- | ----- |
| **名称（Name）** | 30 字符 | `Mosto键盘` | `Mosto Keyboard` | 7 / 14 字符 |
| **副标题（Subtitle）** | 30 字符 | `纯离线全拼九宫格精准中文输入法` | `Offline Pinyin & T9 Keyboard` | 15 / 28 字符 |
| **套装 ID（Bundle ID）** | — | `app.mossling.keyboard`（扩展：`app.mossling.keyboard.ext`） | `app.mossling.keyboard` | 与工程一致 |
| **SKU** | — | `mosto-keyboard-ios-1` | `mosto-keyboard-ios-1` | 内部唯一标识 |
| **主要类别（Primary Category）** | 必选 | `效率`（Productivity） | `Productivity` | 推荐主类 |
| **次要类别（Secondary Category）** | 可选 | `工具`（Utilities） | `Utilities` | 推荐副类 |
| **内容版权（Content Rights）** | 必选 | 选「是，且我拥有必要的使用权利」（基于《通用规范汉字表》公开标准与 MIT / CC-BY-3.0 / Unicode-3.0 宽松开放数据，完整署名已内置于 App 与官网） | Yes, and I have the necessary rights | 零传染性开源协议 |
| **年龄分级（Age Rating）** | 必选 | `4+`（问卷全部勾选「无 / 否」） | `4+` | 与系统输入法一致 |
| **隐私政策网址（Privacy Policy URL）** | 必填 | `https://mostoworks.com/keyboard/privacy.html` | `https://mostoworks.com/keyboard/privacy.html` | 在线可访问 |

## 二、iOS 1.0 版本页信息（Version Information）

### 1. 简体中文（zh-Hans）— 直接复制粘贴

**宣传文本（Promotional Text，上限 170 字符，当前 133 字符）**

```text
每天触碰最多次的键盘，值得安静与准确。开箱即用标准全拼与单手九宫格，内置 2.79 万字全量可渲染汉字字库（含国标 8,105 字三级分级）、31.6 万+ 十年精校词典与 16.0 MB 双段语言模型本机运算；适老化清晰大字候选与原生超扁平简洁皮肤，零联网零广告。
```

**关键词（Keywords，上限 100 字符，当前 84 字符，半角逗号分隔无空格，已剔除名称与副标题重复词）**

```text
拼音,自动纠错,中英混输,双拼,生僻字,隐私保护,无广告,手势,颜文字,单手模式,以词定字,方言,九键,全键盘,多音字,大字候选,纯本地,不联网,粤语,成语,触感,简洁
```

**应用描述（Description，上限 4000 字符，纯文本）**

```text
每天被触碰最多次的交互面，值得与硬件同等级的准度、手势节奏与隐私边界。Mosto键盘由磨石工坊 · Mosto Works 打造，是一款 100% 纯离线的 iOS 中英文输入法——安静、克制，所有解码、纠错与联想计算都在你的设备本机完成。

【全拼与九宫格开箱即用】
原生支持标准 26 键全拼、单手九宫格（T9）与可选双拼方案，深度打磨日常整句连打、高频简拼（如 bzd、nh）与中英免切混输；支持 84% 竖屏单手左右贴边布局与 8 格硬件主控台一键切换常用设置。

【27,940 字全量可渲染汉字库与 31.6 万+ 十年精校词典】
内置 28.5 MB 精炼离线语言资源包（MAP_SHARED 只读映射，0 KB 脏内存占用）：
- 单字全量覆盖：以国家标准《通用规范汉字表》8,105 字三级分级字表为底座，全量收录 iOS 苹方字体原生可渲染的 27,940 个汉字，户籍姓名生僻字（淼、犇、龘等）、粤语/吴语/川渝方言字（嘅、哋、咗、冇、嫑等）及化学元素新字一应俱全，单音节输入可完整翻出全部同音字，零缺字方框；
- 十年沉淀与商用词库：内置 316,688 条精校 1-4 字词条，系统覆盖常用成语、2016-2026 近十年沉淀流行语、全国省市县景与机场高铁站、家庭常备药与体检化验指标、国民应用与八大菜系地域美食、政务财税与高校医院，以及多音地名姓氏（如六安、单县、番禺、大栅栏）正音与俗读双通，配合 16.0 MB 双段量化语言模型与 3.7 MB 英文词表毫秒级本机响应。

【适老化清晰大字候选、下拉单字网格与长按以词定字】
采用 20.5pt 清晰大字号候选与顶部实时拼音双层布局，四行按键区高度恒定零跳动；轻下滑候选栏展开完整面板，顶部按音节前缀速筛，底部一键切换「全部 / 词组 / 单字」等宽网格；长按任意多字词组即可唤出「以词定字」直接选取单字，分步选词可随时撤回上段。

【0ms 按下响应与触点几何自动纠错】
按键触达即刻响应并匹配清脆触感调校；结合手指落点偏移与上下文语言统计，自动扶正邻键误触、漏按、多按与相邻换位，空格上屏后保留一键撤回，且内置防误触护栏避免邻键滑擦产生不雅词；英文模式支持句首自动大写、词频记忆、离线下一词联想与纯字母 ABC 模式。

【不开「完全访问」也能完整打字】
iOS 的「允许完全访问」仅用于播放按键震动与系统按键音。即使保持关闭，全拼、九宫格、可选双拼方案、触点纠错、生僻字检索、词语联想与表情颜文字面板仍可 100% 完整使用。键盘扩展零联网、零读取剪贴板、零广告与第三方追踪 SDK。

【顺手手势与双风格外观】
- 标点轻上滑直出副符号、首行 q-p 上滑直出数字、空格左右滑移逐字精准定位游标、成对括号智能跳出；
- 组字态左划退格一键清空、空闲态左划退格整词删除并支持一键恢复，内置等号四则心算与日期时间快捷候选；
- 原生超扁平简洁皮肤与磨石工坊标志性 Mosto 双材质（日光暖瓷 / 夜灯炭紫）一键切换，随系统深浅色自动适配；
- 伴侣应用提供双皮肤实时试触、三步启用验通、手势图谱与可选双拼键位练习。

【隐私承诺】
你输入的每一个字都只停留在你自己的设备上。Mosto键盘绝不联网、绝不读取剪贴板，也不会向任何服务器上传个人数据。
```

### 2. English (U.S.) — 直接复制粘贴

**Promotional Text（上限 170 字符，当前 164 字符）**

```text
A quiet, 100% offline Chinese iOS keyboard for Full Pinyin and 9-key T9. 27,940 Hanzi, 316k+ 10-year lexicon, touch autocorrect, single-char grid, zero Full Access.
```

**Keywords（上限 100 字符，当前 97 字符）**

```text
chinese,input,autocorrect,privacy,shuangpin,unihan,rare hanzi,one handed,kaomoji,no ads,bilingual
```

**Description（上限 4000 字符，纯文本）**

```text
The surface you touch most often every day deserves hardware-grade precision, calm rhythm, and strict privacy boundaries. Crafted by Mosto Works, Mosto Keyboard is a 100% offline Chinese and English iOS keyboard built around Full Pinyin (QWERTY) and ergonomic 9-key T9, with an optional Shuangpin layout in Settings.

Key Features
- Full Pinyin & 9-Key T9 Ready Out of the Box: Fast whole-sentence Pinyin decoding, initials shorthand, inline mixed Chinese-English typing, 84% portrait one-handed alignment, and an 8-tile hardware control deck.
- 27,940 Renderable Hanzi & 316k+ Curated Lexicon: Powered by a 28.5 MB zero-dirty-page MAP_SHARED on-device asset pack - covering all 8,105 graded National Standard Chinese characters plus 19,835 extended iOS PingFang-renderable characters (rare personal-name, regional dialect, and chemical characters with zero missing-glyph boxes), 316,688 curated 1-to-4-character dictionary entries, idioms, 2016-2026 vocabulary, nationwide geography, healthcare, cuisine, and dual-reading polyphone place names, paired with a 16.0 MB dual-section quantized language model and a 3.7 MB English lexicon.
- Clear 20.5pt Candidates, Pull-Down Grid & Char Extraction: Readable 20.5pt candidate typography with a rock-steady 4-row key frame. Pull down the candidate bar to filter by syllable prefix, browse the equal-width single-character grid, undo multi-step segment picks, or long-press any phrase to extract individual characters.
- 0ms Touch-Down Response & Spatial Autocorrect: Instant touch-down responsiveness combined with spatial touch-offset modeling to fix adjacent-key slips, missed or extra taps, and transpositions, with one-tap undo after Space. English mode includes sentence-start auto-capitalization, pick-frequency learning, offline next-word prediction, and Pure Letter ABC mode.
- 100% Offline, No Full Access Required: All typing, autocorrect, rare-character lookup, prediction, and Emoji/Kaomoji decks work completely without enabling "Allow Full Access". Enabling Full Access is strictly optional and only activates haptics and system key clicks. Zero network requests, zero clipboard reads, zero tracking SDKs.
- Expressive Gestures & Dual Skins: Switch between an iOS-native ultra-flat Plain skin and sculpted Day Ceramic / Night Charcoal Mosto materials, slide Space to scrub the cursor, flick punctuation or top-row keys for symbols and digits, and swipe left from Delete to clear or undo whole words.

Privacy Promise
Every character you type stays strictly on your device. Mosto Keyboard never connects to the internet, never reads your clipboard, and never collects personal data.
```

### 3. 版本页其他必填链接与属性

| 字段 | 填写内容 |
| ----- | ----- |
| **技术支持网址（Support URL）** | `https://mostoworks.com/keyboard/#support` |
| **营销网址（Marketing URL）** | `https://mostoworks.com/keyboard/` |
| **版权（Copyright）** | `© 2026 磨石工坊 · Mosto Works` |
| **版本号（Version）** | `1.0` |
| **构建版本（Build）** | 选择 GitHub Actions 最新通过并上传至 TestFlight 的 R136 构建号（如 `100 + run_number`） |
| **出口合规（Export Compliance）** | 工程已配置 `ITSAppUsesNonExemptEncryption = NO`，无需额外加密备案 |
| **发布选项（Version Release）** | 建议选「手动发布此版本（Manually release this version）」 |

## 三、App 隐私（App Privacy）与年龄分级问卷

- **隐私政策网址**：`https://mostoworks.com/keyboard/privacy.html`
- **数据收集问卷（Data Collection）**：选择 **「不，我们不从此 App 中收集数据（No, we do not collect data from this app）」**。
  - 代码核验依据：主应用 `App/PrivacyInfo.xcprivacy` 与键盘扩展 `Keyboard/Resources/PrivacyInfo.xcprivacy` 均声明 `NSPrivacyTracking = false`、`NSPrivacyCollectedDataTypes = []`，且仅声明合规的本机 Required Reason API（`CA92.1` UserDefaults、`C617.1` FileTimestamp、`35F9.1` SystemBootTime、主应用 `3EC4.1` ActiveKeyboards）。
- **年龄分级（Age Rating）**：全部项目选 **「无 / 否（None / No）」**，最终评级 **`4+`**（与 iOS 系统自带键盘及主流输入法一致；内置词库已实现邻键纠错与词后主动联想双层防误触过滤，界面与主动推荐中零不雅内容）。
- **价格与销售范围**：免费（无内购、无订阅、无广告）。未填写中国大陆 ICP/App 备案号前，先取消勾选「中国大陆」店面，正常勾选中国香港、中国澳门、中国台湾、新加坡、马来西亚、澳大利亚、新西兰、美国、加拿大、英国、日本等地区先行上架。

## 四、App Review 审核信息（App Review Information）

| 字段 | 填写内容 |
| ----- | ----- |
| **需要登录（Sign-in required）** | **不勾选**（无需账号登录） |
| **联系信息（Contact Information）** | 填写开发者真实姓名、带国际区号手机号、官方邮箱 `support@mostoworks.com` |

**审核备注（Notes，直接复制英文）**

```text
Thank you for reviewing Mosto Keyboard (Mosto键盘) v1.0.

1. No Account & 100% Offline Architecture:
   Neither the companion app nor the keyboard extension (.appex) requires an account or internet connection. The keyboard extension uses a 28.5 MB read-only MAP_SHARED on-device asset pack (27,940 iOS-renderable Chinese characters built on the 8,105-character National Standard graded inventory, 316,688 curated 1-4 char dictionary entries and idioms, a 16.0 MB quantized language model, and a 3.7 MB English lexicon), makes zero network requests, performs zero clipboard reads, and contains zero third-party analytics or advertising SDKs.

2. No "Allow Full Access" Required:
   All core features - Full Pinyin (QWERTY), 9-key T9, optional Shuangpin layout, spatial touch-offset autocorrect, pull-down candidate grid with syllable-prefix filter and long-press character extraction, 8-tile control deck, one-handed mode, and Emoji/Kaomoji panels - work 100% without enabling "Allow Full Access". Enabling Full Access is strictly optional and is used solely to play tactile haptics and system key click sounds.

3. Quick Testing Steps:
   - Open iOS Settings - General - Keyboard - Keyboards - Add New Keyboard, and select "Mosto键盘".
   - Return to the Mosto键盘 companion app's Home tab (or open Apple Notes) and switch to Mosto键盘 using the globe key.
   - Type Full Pinyin (e.g., "nihao" for "你好", mistyped "jintina" for "今天", or rare character "da" for "龘" and "biang" in the candidate bar).
   - Pull down the candidate bar (or tap the right chevron) to test syllable-prefix filtering, the equal-width single-character grid, and long-press word-to-character extraction.
   - Tap the top-right gear icon on the keyboard to open the 8-tile control deck and switch between 26-key / 9-key T9, one-handed mode, Plain / Mosto skins, and optional Shuangpin.

4. Permissive Open-Data Licensing:
   All bundled offline dictionaries and language models are built strictly from public national standards and permissive open datasets (Public Standard GF 0011-2013, MIT, CC-BY-3.0, Unicode-3.0) with zero copyleft/GPL dependencies. Full verbatim attributions are available inside the companion app (About - 第三方致谢与合规声明) and at https://mostoworks.com/keyboard/notices.html.
```

## 五、商店顶格截屏与创意素材（题图 / 搜索图）清单

- **App 截屏必填栏位（iPhone 6.1" / 6.3" 显示屏，顶格尺寸 `1206 x 2622 px`，24-bit 不透明 sRGB PNG，无 Alpha）**：
  - 路径：`/Users/someone/Projects/mossottokeyboard/docs/store-assets/iphone-6.3-1206x2622/`（按 `01` 至 `06` 拖入默认的 6.1"/6.3" 截屏上传框即可）：
    1. `01_plain_native_autocorrect_1206x2622.png` — 顺手就准，偏键自动扶正（2.79 万字全量字库 · 31.6 万+ 十年词典 · 16.0 MB 模型）
    2. `02_candidate_grid_extract_1206x2622.png` — 按音节速筛，选字不费眼（等宽单字网格精准读音前置 · 多段组合随时撤回）
    3. `03_t9_onehand_deck_1206x2622.png` — 九宫格顺手切，8 格一键控（顶部实时拼音筛选 · 84% 单手贴边与纯字母 ABC）
    4. `04_dual_materials_craft_1206x2622.png` — 日光暖瓷与夜灯炭紫双材质（随系统自动切换日夜外观 · 细腻微扁平触感）
    5. `05_offline_privacy_zero_access_1206x2622.png` — 不开完全访问，照常完整打字（28.5 MB 纯本机离线 · 零数据收集）
    6. `06_industrial_companion_1206x2622.png` — 工业质感伴侣，三步开箱验通（含 2.79 万字 / 31.6 万+ / 0 KB 参数条与双皮肤实时试触）
- **App 截屏可选大屏栏位（iPhone 6.9" 显示屏，顶格尺寸 `1320 x 2868 px`）**：
  - 路径：`/Users/someone/Projects/mossottokeyboard/docs/store-assets/iphone-6.9-1320x2868/`（同名 `01` 至 `06`，供切换至 6.9" 标签页时补传）。
- **App Store 创意素材（产品页面标题「题图」& 搜索结果「搜索图」，顶格尺寸 24-bit 不透明 sRGB PNG，严格对齐官方安全区域）**：
  - 路径：`/Users/someone/Projects/mossottokeyboard/docs/store-assets/creative-assets/`
    1. `01_header_21x9_3840x1646.png` — 专属题图（产品页面标题，21:9 顶格尺寸 `3840 x 1646 px`，核心元素严格居中于 `1646 x 661` 官方安全区）
    2. `02_search_results_3x2_3840x2560.png` — 专属搜索图（搜索结果，3:2 顶格尺寸 `3840 x 2560 px`，双实机键盘特写严格落于 `2168 x 1030` 官方安全区）
    3. `03_universal_16x9_5244x2950.png` — 通用二合一顶格素材（16:9 顶格尺寸 `5244 x 2950 px`，勾选「在搜索结果中使用标题素材」时可单张通吃两个版位）
