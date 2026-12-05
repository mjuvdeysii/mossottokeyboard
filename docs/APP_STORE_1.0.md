# Mosto键盘 v1.0 App Store Connect 逐项合规上架资料包

> 核对日期：2026-12-04 · 适用版本：iOS 1.0 RC（R136 商用全字词库基线） · 开发者：磨石工坊 · Mosto Works（独立开发者：温树垚）
> 规范依据：[Apple App Store Connect App Information](https://developer.apple.com/help/app-store-connect/reference/app-information/app-information/)、[Platform Version Information](https://developer.apple.com/help/app-store-connect/reference/app-information/platform-version-information/)、[Screenshot Specifications](https://developer.apple.com/help/app-store-connect/reference/app-information/screenshot-specifications/)。
> 商业法务原则：严格遵循商用收敛规范，应用名、副标题、宣传文本、关键词、应用描述、审核备注与商店截图均**不出现**第三方方案商标词，仅以「可选双拼方案」中性呈现。

## 一、App 信息（App Information）

| App Store Connect 字段 | 限制 | 简体中文（主语言） | English (U.S.) | 校验状态 |
| ----- | ----- | ----- | ----- | ----- |
| **名称（Name）** | 2–30 字符 | `Mosto键盘` | `Mosto Keyboard` | 7 / 14 字符（通过） |
| **副标题（Subtitle）** | <= 30 字符 | `纯离线全拼九宫格精准中文输入法` | `Offline Pinyin & T9 Keyboard` | 15 / 28 字符（通过） |
| **套装 ID（Bundle ID）** | — | `app.mossling.keyboard` | `app.mossling.keyboard` | 与 Xcode 工程一致 |
| **主要类别（Primary Category）** | 必选 | `效率`（Productivity） | `Productivity` | 推荐主类 |
| **次要类别（Secondary Category）** | 可选 | `工具`（Utilities） | `Utilities` | 推荐副类 |
| **内容版权（Content Rights）** | 必选 | 选「是，且我拥有必要的使用权利」（基于《通用规范汉字表》公开标准与 MIT / CC-BY-3.0 / Unicode-3.0 完整署名原文） | Yes, and I have the necessary rights | 零 Copyleft / 完整署名原文已内置于 App 与官网 |
| **年龄分级（Age Rating）** | 必选 | `4+`（全部内容问卷均选「无 / 否」） | `4+` | 预计 4+ |
| **隐私政策网址（Privacy Policy URL）** | 必填 | `https://mostoworks.com/keyboard/privacy.html` | 同左 | 实测 HTTP 200 |
| **中国大陆 App 备案号** | 中国区必填 | 取得后填写；未取得前先不勾选中国大陆店面 | — | 不阻断海外首发 |

## 二、版本页元数据（iOS 1.0 Version Information）

### 1. 简体中文（zh-Hans）— 直接粘贴

**宣传文本（Promotional Text，上限 170 字符）**

```
每天触碰最多次的键盘，值得安静与准确。开箱即用标准全拼与单手九宫格，内置 2.79 万字全量可渲染汉字字库（含国标 8,105 字三级分级）、31.6 万+ 十年精校词典与 16.0 MB 双段语言模型本机运算；原生超扁平简洁皮肤，零联网零广告。
```

**关键词（Keywords，上限 100 字符，英文逗号分隔无空格，不重复名称与副标题词）**

```
拼音键盘,自动纠错,中英混输,双拼,隐私保护,无广告,手势输入,颜文字,单手模式,以词定字,T9,离线键盘
```

**应用描述（Description，上限 4000 字符，纯文本无 HTML/Emoji）**

```
每天被触碰最多次的交互面，值得与硬件同等级的准度、手势节奏与隐私边界。Mosto键盘由磨石工坊 · Mosto Works 打造，是一款 100% 纯离线的 iOS 中英文输入法——安静、克制，所有解码、纠错与联想计算都在你的设备本机完成。

【全拼与九宫格主角体验】
开箱即用标准 26 键全拼与单手九宫格（T9），深度优化日常整句输入、高频简拼（如 bzd、nh）与中英自然混输；支持 84% 竖屏单手左右贴边布局与 8 格硬件主控台一键切换常用开关。

【候选下拉、等宽单字网格与长按以词定字】
候选栏支持轻下滑展开完整列表，顶部提供按音节前缀快速筛选，底部一键切换「全部 / 词组 / 单字」；进入单字态自动排布为等宽网格并优先呈现精准同音单字；长按任意多字词组即可唤出「以词定字」条直接选取其中单字，分步选词亦支持一键撤回上段。

【触点几何自动纠错与成熟英文】
结合手指在屏幕上的落点偏移与中文上下文统计模型，自动扶正邻键误触、漏按、多按与顺手换位，空格上屏后提供一键撤回；英文模式支持句首自动大写、离线下一词联想与纯字母 ABC 零干预模式。

【28.5 MB 零脏页本机离线全字库与语言引擎】
内置 28.5 MB 精炼离线资源包（MAP_SHARED 零脏页映射），以国家标准《通用规范汉字表》8,105 字三级字表为分级底座，全量收录 27,940 个 iOS 原生可渲染汉字（生僻人名字、方言字一应俱全），配备 31.6 万+ 精校 1–4 字现代词典、成语与 2016–2026 十年沉淀词汇，配合 16.0 MB 双段量化语言模型与 3.7 MB 英文词表，毫秒级本机响应，不依赖云端，也不接入第三方大模型。

【不开「完全访问」也能完整打字】
iOS 的「允许完全访问」仅用于启用按键震动与系统按键音。即使保持关闭，全拼、九宫格、可选双拼方案、触点纠错、词语联想与符号表情仍可完整使用。键盘扩展零联网、零读取剪贴板、零广告与追踪 SDK。

【顺手手势与双风格外观】
- 标点轻上滑直出副符号、首行 q–p 上滑直出数字、空格左右滑移游标与括号智能跳出；
- 组字左划退格一键清空、空闲态左划退格整词删除并支持撤回，内置四则心算与相对日期联想；
- 原生超扁平简洁皮肤（去立体投影与渐变，日/夜纯净中性灰白键帽与克制单强调色）与 Mosto 双材质（日光暖瓷 / 夜灯炭紫）一键切换；
- 伴侣应用采用克制工业精工界面，提供双皮肤试触、真机验通、手势图谱与可选双拼键位练习。

【隐私承诺】
你输入的每一个字都只停留在你自己的设备上。Mosto键盘绝不联网、绝不读取剪贴板，也不会向任何服务器上传个人数据。
```

### 2. English (U.S.) — 直接粘贴

**Promotional Text（上限 170 字符）**

```
A quiet, 100% offline Chinese iOS keyboard for Full Pinyin and 9-key T9. Touch autocorrect, pull-down char grid, long-press char extraction, and zero Full Access needed.
```

**Keywords（上限 100 字符）**

```
pinyin,chinese keyboard,t9,offline keyboard,autocorrect,privacy,shuangpin,one handed,kaomoji,no ads
```

**Description（上限 4000 字符）**

```
The surface you touch most often every day deserves hardware-grade precision, calm rhythm, and strict privacy boundaries. Crafted by Mosto Works, Mosto Keyboard is a 100% offline Chinese and English iOS keyboard built around Full Pinyin (QWERTY) and ergonomic 9-key T9, with an optional Shuangpin layout in Settings.

Key Features
- Full Pinyin & 9-Key T9 First: Fast whole-sentence Full Pinyin decoding, initials shorthand, inline mixed Chinese-English typing, 84% portrait one-handed alignment, and an 8-tile hardware control deck.
- Pull-Down Candidate Grid & Char Extraction: Pull down the candidate strip to browse all matches with syllable-prefix filtering, an equal-width single-character grid (exact readings first), multi-step segment undo, and long-press word-to-character extraction.
- Touch-Geometry Autocorrect & Mature English: Combines spatial touch-offset modeling with a 28.5 MB zero-dirty-page on-device asset pack (27,940 iOS-renderable Chinese characters built on the 8,105-character National Standard Table of General Standard Chinese Characters, 316k+ curated 1-to-4-character dictionary entries, idioms, and 2016–2026 vocabulary, a 16.0 MB dual-section quantized language model, and a 3.7 MB English lexicon) to correct adjacent-key slips, missed or extra taps, and transpositions, with one-tap undo right after Space. English mode adds sentence-start auto-capitalization, offline next-word prediction, and Pure Letter ABC mode.
- 100% Offline, No Full Access Required: All typing, autocorrect, prediction, candidate lookup, and emoji/kaomoji decks work completely without enabling "Allow Full Access". Enabling Full Access is strictly optional and only activates haptics and key clicks. Zero network requests, zero clipboard reads, zero tracking SDKs.
- Tactile Craft & Expressive Gestures: Switch between a crisp iOS-native ultra-flat Plain skin (zero drop shadow, pure flat keycaps, restrained accent) and sculpted Day Ceramic / Night Charcoal Mosto materials, slide Space to move the cursor, flick punctuation or top-row keys for symbols and digits, and swipe left from Delete to clear or remove whole words with undo.

Privacy Promise
Every character you type stays strictly on your device. Mosto Keyboard never connects to the internet, never reads your clipboard, and never collects personal data.
```

### 3. 版本页其他必填项

| 字段 | 填写内容 |
| ----- | ----- |
| **技术支持网址（Support URL）** | `https://mostoworks.com/keyboard/#support` |
| **营销网址（Marketing URL）** | `https://mostoworks.com/keyboard/` |
| **版权（Copyright）** | `© 2026 磨石工坊 · Mosto Works` |
| **版本号（Version）** | `1.0`（与 `MARKETING_VERSION = 1.0` 一致） |
| **出口合规（Export Compliance）** | `ITSAppUsesNonExemptEncryption = NO`（已在工程配置，免交加密文档） |
| **发布方式** | 手动发布此版本（Manual Release） |

## 三、App 隐私（App Privacy）与销售范围

- **隐私营养标签**：选择 **「不，我们不从此 App 中收集数据」（Data Not Collected）**，与 `App/PrivacyInfo.xcprivacy` 及 `Keyboard/Resources/PrivacyInfo.xcprivacy` 完全一致。
- **价格**：免费，无应用内购买，无订阅，无广告。
- **销售范围建议**：
  - 首发（中国大陆备案前）：勾选中国香港、中国澳门、中国台湾、新加坡、马来西亚、澳大利亚、新西兰、美国、加拿大、英国、日本等主要海外地区；同时开启 TestFlight 外部公开链接供中国大陆用户抢先体验。
  - 欧盟地区：需在 App Store Connect 完成《数字服务法》（DSA）身份声明；个人免费非商业应用可声明为「非交易者（Non-Trader）」，或暂不勾选欧盟店面。
  - 中国大陆地区：完成备案或纯离线免备案确认后勾选上线。

## 四、App Review 审核信息（可直接粘贴）

| 字段 | 填写内容 |
| ----- | ----- |
| **登录要求** | 取消勾选「需要登录」（无需账号） |
| **联系人** | 温树垚（磨石工坊 · Mosto Works） |
| **电话** | 填写负责人有效手机号（含国家区号，如 `+61 ...`） |
| **电子邮件** | `support@mostoworks.com` |

**审核备注（Review Notes，英文直贴）**

```
Thank you for reviewing Mosto Keyboard (Mosto键盘).

1. No Account & 100% Offline Architecture:
   Neither the companion app nor the keyboard extension requires an account or internet connection. The keyboard extension (.appex) uses a 28.5 MB read-only MAP_SHARED on-device asset pack (27,940 iOS-renderable Chinese characters built on the 8,105-character National Standard graded inventory, 316k+ curated 1–4 char dictionary entries and idioms, 16.0 MB quantized language model, 3.7 MB English lexicon), makes zero network requests, performs zero clipboard reads, and contains zero third-party analytics or advertising SDKs.

2. No "Allow Full Access" Required:
   All core features—Full Pinyin (QWERTY), 9-key T9, optional Shuangpin layout, touch-offset autocorrect, pull-down candidate grid with syllable-prefix filter and long-press character extraction, 8-tile control deck, one-handed mode, and Emoji/Kaomoji panels—work completely without enabling "Allow Full Access". Enabling Full Access is strictly optional and only enables tactile haptics and system key click sounds.

3. How to Test:
   - Go to iOS Settings > General > Keyboard > Keyboards > Add New Keyboard > select "Mosto键盘".
   - Open Apple Notes or tap the native verification field on the companion app's Home tab, then switch to Mosto键盘 via the globe key.
   - Type Full Pinyin sentences (e.g., "nihao" -> "你好", or mistyped "jintina" -> "今天").
   - Pull down the candidate bar (or tap the chevron) to test the syllable-prefix filter, equal-width single-character grid, and long-press character extraction.
   - Tap the top-right gear icon inside the keyboard to open the 8-tile control deck and toggle 9-key T9, one-handed mode, Plain/Mosto skins, and optional Shuangpin.

4. Open-Data Licensing:
   All bundled offline dictionaries and language models are derived strictly from public national standards and permissive open datasets (Public Standard TGHZ-2013, MIT, CC-BY-3.0, Unicode-3.0) with zero copyleft/GPL dependencies. Full attributions are visible in the companion app's About tab and at https://mostoworks.com/keyboard/notices.html.
```

## 五、苹果官方最大尺寸市场宣传图规范（Apple Official Maximum Specs）

依据 [Apple Developer Screenshot Specifications](https://developer.apple.com/help/app-store-connect/reference/app-information/screenshot-specifications/)，全部按苹果官方允许的最高像素上限制作（App Store Connect 自动向下高质量适配其余 iPhone 尺寸）：

| 平台类别 | 苹果官方最大尺寸（竖屏） | 苹果官方最大尺寸（横屏） | 格式与硬性合规要求 | 本项目是否必填 |
| ----- | ----- | ----- | ----- | ----- |
| **iPhone 6.9"（配备灵动岛大屏）** | **`1320 x 2868 px`** | `2868 x 1320 px` | PNG（不透明扁平 `RGB`），**严禁 Alpha 透明通道**，sRGB | **必填（R135 RC 已更新 6 张存于 `docs/store-assets/iphone-6.9-1320x2868/`）** |
| iPhone 6.5" / 6.3" | `1284 x 2778` / `1206 x 2622` | 横屏同比例 | 上传 6.9" `1320 x 2868` 后自动适配，无需重复上传 | 可选 |
| iPad 13" 显示屏 | `2064 x 2752 px` | `2752 x 2064 px` | 仅当 `TARGETED_DEVICE_FAMILY` 包含 iPad 时必填（当前为 `1` 即纯 iPhone） | 无需 |

### R135 RC 最新 6 张 `1320 x 2868 px` 纯 RGB 市场图清单（`docs/store-assets/iphone-6.9-1320x2868/`）

| 序号 | 文件名 | 尺寸与色彩模式 | 主标题 | 副标题 | 实机渲染依据（R135 RC 基线） |
| ----- | ----- | ----- | ----- | ----- | ----- |
| 1 | `01_plain_native_autocorrect_1320x2868.png` | `1320x2868` RGB sRGB | 顺手就准，偏键自动扶正 | 国标 8,105 字 · 29.6 万+ 规范词典与 16.0 MB 模型 | `day_plain_composing.png` + `night_plain_composing.png` |
| 2 | `02_candidate_grid_extract_1320x2868.png` | `1320x2868` RGB sRGB | 按音节速筛，选字不费眼 | 等宽单字网格精准读音前置 · 多段组合随时撤回 | `day_grid.png` + `night_grid.png` |
| 3 | `03_t9_onehand_deck_1320x2868.png` | `1320x2868` RGB sRGB | 九宫格顺手切，8 格一键控 | 顶部实时拼音筛选 · 84% 单手贴边与纯字母 ABC | `day_t9_composing.png` + `day_settings.png` |
| 4 | `04_dual_materials_craft_1320x2868.png` | `1320x2868` RGB sRGB | 日光暖瓷与夜灯炭紫双材质 | 随系统自动切换日夜外观 · 细腻微扁平触感 | `day_letters_composing.png` + `night_letters_composing.png` |
| 5 | `05_offline_privacy_zero_access_1320x2868.png` | `1320x2868` RGB sRGB | 不开完全访问，照常完整打字 | 28 MB 纯本机离线 · 零联网零读取剪贴板 | `day_app_privacy.png` + `day_settings_noaccess.png` |
| 6 | `06_industrial_companion_1320x2868.png` | `1320x2868` RGB sRGB | 工业质感伴侣，三步开箱验通 | 双皮肤实时试触 · 手势图谱与可选双拼键位练习 | `day_app_home0.png` + `night_app_home0.png` |
