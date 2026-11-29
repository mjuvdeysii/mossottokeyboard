# Mosto键盘 R112 全景盲审报告与下一代旗舰重构方案

> 审计日期：2026-11-29 · 审计基线：本地仓库 `/Users/someone/Projects/mossottokeyboard`（HEAD `f25cac4` / R111.4 / CI Run `#344`）  
> 审计方法：四路盲测组（HIG / App Review / ADA / 竞品冷测）× 创意炼金术 × 五组虚拟评审团 × 五维决策委员会

---

## 一、总裁决与 ADA 实测评分（零水分）

**发布闸门裁决：`BLOCKED（仅可发 TestFlight，禁止送审 App Store 1.0）`**

核心结论：R111.4 把引擎回归门禁拉回 75/75 全绿，并补回了 5 万+ 日常 2/3 字词与现代高频词，但**本地实测仍存在 3 项 P0 硬伤（含 1 处 R111 新功能的不可达死代码、2 处高频日常盲打首选翻车、以及官网未上线）**，同时单手模式入口埋得过深，尚未达到「要求苛刻的 iOS 用户愿意卸载原生/微信输入法/Gboard 长期驻留」的日用标准。

| ADA 评选维度 | 当前评分 (/10) | 最强实证 | 最大短板（不留情面） |
| :--- | :---: | :--- | :--- |
| **Interaction（交互）** | **6.2** | 空格游标刻度尺、长按退格逐词删离合器、标点上滑副符号、双指 Shift/123 和弦 | R111「空闲态退格左滑删词」实为死代码；竖屏单手模式埋在二级抽屉 4 级深处，违背单手触发直觉 |
| **Visuals & Graphics（视觉）** | **7.8** | 雕塑渐变键帽、CoreText 2D 标点光学居中、日光/夜灯双材质与强光柔化 | 单手模式下仅键盘区缩窄 84%，候选栏/网格/表情面板仍全宽，视觉与触控割裂 |
| **Delight & Fun（愉悦感）** | **7.6** | 行内四则心算、Mosto 眨眼/打哈欠/彩蛋与 229+ 颜文字心情带 | 伴侣 App「使用指南」未同步 R111 任何新能力，惊喜功能被埋没 |
| **Innovation（创新）** | **7.4** | 48.3 MB 本机双段量化语言模型 `Mosto::GramV2` + 触点几何自学习 + 0 联网离线边界 | 仍停留在「离线追平大厂」阶段，尚未把「离线个人词库与触点习惯」转化为用户可感知、可掌控的独有资产 |
| **Inclusivity（无障碍）** | **7.5** | 40+ 处 VoiceOver `accessibilityLabel`、24 处 `ReduceMotion` 适配、暗色模式高对比度 | 未做 Dynamic Type 动态字体缩放边界验证；伴侣 App 规格条与多处文档词库数字自相矛盾 |
| **Social Impact（社会价值）** | **8.5** | 零联网、零读剪贴板、不开「允许完全访问」照常完整打字、零 GPL 纯净开源语料 | 官网 `mosto-keyboard.pages.dev` 尚未解析（HTTP 000），隐私承诺缺少公开可核验落脚页 |

---

## 二、四路盲测组硬核缺陷清单（证据驱动）

### P0 阻断项（必须先解决，否则不达日用 / 送审标准）

1. **P0-1 · App Review 2.1 必拒：官网域名未解析（HTTP 000）**
   - **证据**：`docs/APP_STORE_1.0.md` 必填的 Privacy Policy、Support URL、Marketing URL 均指向 `https://mosto-keyboard.pages.dev`，实测 `curl` exit 6。
   - **后果**：App Store 审核员点开任意支持或隐私链接直接报错，触发 2.1 App Completeness 秒拒。
   - **修法**：上线 `https://mosto-keyboard.pages.dev` 并验证首页、`/privacy.html`、`/#support` 全部返回 HTTP 200 后再提交 1.0。

2. **P0-2 · R111「空闲态退格左滑按词快删 + 撤销」是完全不可达的死代码**
   - **证据**：
     - `Keyboard/KeyboardView.swift:1503`：`let composing = clearSwipeEnabled && (isComposing?() ?? false)`，只有 `composing == true` 才初始化 `tr.clearSwipe`。
     - `Keyboard/KeyboardViewController.swift:380-383`：`isComposing` 返回 `!taps.isEmpty || !enTaps.isEmpty`。
     - 因此在**空闲态**按下退格左滑，`tr.clearSwipe` 恒为 `nil`，`KeyboardViewController.swift:1203` 的 `if clearingBySwipe { deleteWord() }` **永远无法被执行**！
     - 且即便放行，`deleteWord()` 仅写入 `deletedWordsBuffer`，而 `finalizeDeleteRepeatUndo()` 只挂在 `onDeleteRepeatEnded`（长按重复路径），左滑路径根本不会弹出 `↩` 撤销胶囊。
   - **后果**：Release Note 写了功能，真机划一百次只删 1 个字，且无撤销。
   - **修法**：空闲态按下退格也挂载 `ClearSwipe`（区分 `mode: .clearComposition` vs `.deleteWordIdle`），左滑越线触发 `deleteWord()` 后立即调用 `finalizeDeleteRepeatUndo()` 展示 `↩ 撤回删词` 胶囊；同步更新 `KeyboardTests.swift` 旧用例 `clearSwipe.nothing composed` 并新增真机手势端到端断言。

3. **P0-3 · 核心高频输入在竞品盲测中首选翻车**
   - **证据**（本机 `/tmp/engine-cli` 实测 `f25cac4` 词库）：
     - 九宫格 T9 `943943`（谢谢）→ 首选输出 **`这些`**，`谢谢` 被挤到第 2 位。
     - 全拼整句 `zhegejiageyoumeiyouyouhui` → 首选输出 **`这个加个有没有优惠`**，`这个价格有没有优惠` 被挤到第 2 位。
   - **后果**：九宫格打「谢谢」直接按空格发出「这些」，属于日用级劝退事故。
   - **修法**：在 `Tools/apply_colloquial_boost.py` / `Tools/upgrade_lexicon_r111.py` 中对高频礼貌词（`谢谢 / 价格 / ...`）与 `Grammar` 上下文搭配做定向诊断校准，并把这批真机高频口语与九宫格盲测句纳入 CI 永久红队回归集。

### P1 商业打磨与架构债项

4. **P1-1 · 竖屏单手模式「双手才能开单手」交互悖论 + 面板未联动**
   - **证据**：`Keyboard/CandidateViews.swift:2623` 埋在 `齿轮 → 更多设置 → 手感与单手`（4 步，且齿轮在右上角远端）；`Keyboard/KeyboardView.swift:1279-1341` 仅缩窄键盘本体，候选栏、展开网格、表情与符号面板仍保持全宽。
   - **修法**：增加拇指原位快捷入口（如长按底栏 `中/英` 或键盘控制台主面板 6 瓷砖区一键循环 `全宽/左手/右手`）；单手开启时同步将 `CandidateBarView` 与展开面板对齐至 `contentOriginX / contentW`，让拇指全程不出舒适弧线。

5. **P1-2 · 全项目词库数字 3 处口径打架 + `TESTFLIGHT.md` 残留旧版说明**
   - **证据**：
     - `App/MossOttoKeyboardApp.swift:167` 与 `README.md:22` 仍写 **`41.3 万`**；
     - `docs/APP_STORE_1.0.md` 写 **`42.6 万`**；
     - 实际 `lexicon.bin` 为 **`424,818` 条（`42.4 万+`）**；
     - `TESTFLIGHT.md` 下半部仍粘着 R109.1 旧文案，`asc.py whats-new` 会整段上传到 TestFlight。
   - **修法**：全项目统一口径为 **`42.4 万+`**（或统一写 `42 万+` 避免每次微调词库都漂移），清理 `TESTFLIGHT.md` 历史冗余段，删除 `origin/main` 误追踪的 `Keyboard/Resources/lexicon.bin.codes.txt`。

6. **P1-3 · 伴侣 App「使用指南」缺失 R111 全部新能力**
   - **证据**：`App/MossOttoKeyboardApp.swift:617-670` 的 `GestureAtlasContent` 未收录单手模式、首行上滑数字 `1–0`、双击空格句号、URL `.com`、`rq/sj/xq` 快捷日期与 iOS 系统短语。
   - **修法**：在 `GestureAtlasContent` 与首页 4 场景试打实验室中增补 R111/R112 关键体验卡。

7. **P1-4 · `UILexicon` 刷新时机单一 + 英文短语替换安全校验缺口**
   - **证据**：`KeyboardViewController.swift:344` 仅在 `viewDidLoad` 请求一次系统短语；L1301 英文短语替换前未校验 `documentContextBeforeInput?.hasSuffix(enTyped)`。
   - **修法**：`viewWillAppear` 加节流刷新（如每 60s 最多 1 次，0 阻塞）；英文替换前校验上下文后缀防止误删正文。

8. **P1-5 · 单文件膨胀警戒线（架构技术债）**
   - **证据**：`CandidateViews.swift` 182 KB、`KeyboardViewController.swift` 121 KB、`KeyboardView.swift` 109 KB、`Decoder.swift` 97 KB、`KeyboardTests.swift` 307 KB。
   - **修法**：本轮 R112 先稳住 1.0 上架，1.0 过审后在 R113 启动纯结构拆分（将 `SettingsPanelView`、`CandidateGridView`、`CandidateBarView` 从 `CandidateViews.swift` 拆为独立文件，零行为改动）。

---

## 三、创意炼金术：R112 三个极化方向与五维决策裁决

### 暴露的两条隐形前提
1. **隐形前提 A**：「对标 Gboard = 把功能开关堆进设置抽屉」。结果抽屉撑破 `794pt`，高频功能（单手模式）被埋死。
2. **隐形前提 B**：「75/75 引擎门禁全绿 = 真机输入零翻车」。结果 T9 `谢谢` 变 `这些`、空闲态左滑删词成死代码，全从测试网眼里漏过。

### 三个极化方向
- **方向 A · 极简仪器派（Iconic Minimalism）**：砍掉二级抽屉膨胀，高频切换全部「原位手势化」（底栏/主控台 1 步触达），把键盘做成零学习成本的精密打字机。
- **方向 B · 触觉与真机闭环派（Tactile Daily-Driver Lock）**：以「7 天不切回原生/微信输入法」为唯一北极星，彻底修通空闲态左滑删词+撤销、全联动单手模式、T9/全拼真机红队 50 句 100% 命中，并把所有文案/指南/官网同步到 1.0 可送审状态。
- **方向 C · 离线资产差异化钩子（Offline Personal Vault）**：在严格零联网前提下，把「本机自学习词库 + 触点偏移模型」做成用户可见、可管理的隐私资产（键盘内一键查看/置顶/忘词，伴侣 App 展示离线的触点热区校准试打），建立苹果原生和云端大厂都没有的差异化护城河。

### 五维决策委员会表决（Operator / Skeptic / Visionary / Customer / Finance-ROI）
- **投票结果**：**4 票支持「方向 B 为主干 + 吸收方向 A 原位单手入口 + 方向 C 轻量红队验证」**，1 票（Visionary）建议 1.1 再做方向 C 完整版。
- **核心判断**：1.0 上架前最值钱的不是再加新花样，而是把已经做出来的 R111 旗舰能力**从「纸面有」变成「真机 100% 顺手」**，并清零所有 1.0 送审阻断点。

---

## 四、R112 旗舰收口执行方案（可直接交由开发落地）

| 优先级 | 改动项 | 负责维度 | 精确改动范围 | 硬性验收标准（Pass/Fail） |
| :---: | :--- | :--- | :--- | :--- |
| **P0** | 打通空闲态退格左滑删词 + `↩` 撤销胶囊 | 交互 + 工程 | `KeyboardView.swift`、`KeyboardViewController.swift`、`KeyboardTests.swift` | 模拟器端到端实测：空闲态输入「今天天气不错」后退格左滑，一次删 2 字且顶栏弹出 `↩ 不错`，点击 `↩` 精确恢复 |
| **P0** | 修复 T9 `943943→谢谢` 与全拼 `zhegejiage...→这个价格...` | 引擎 | `Tools/upgrade_lexicon_r111.py` / `EngineCLI` 新增 `realworld_redteam.tsv`（50 句高频真机盲测集） | 50 句真机高频盲测集 Top-1 ≥ 96%，`943943→谢谢`、`zhegejiageyoumeiyouyouhui→这个价格有没有优惠` 必中 Top-1，同时 75/75 原门禁 0 回归 |
| **P0** | 恢复官网 `https://mosto-keyboard.pages.dev` HTTP 200 | 合规 + 运维 | Cloudflare Pages 部署 `docs/` | `curl -I` 首页、`/privacy.html`、`/#support` 全返回 `200` |
| **P1** | 单手模式原位快捷切换 + 候选栏/面板联动缩窄 | 设计 + 交互 | `KeyboardViewController.swift`、`CandidateBarView`、`KeyboardView.swift` | 1 步（主控制台瓷砖或长按底栏快捷键）切换 `全宽/左手/右手`；单手态下候选栏与键盘区左右边界对齐 |
| **P1** | 统一全项目词库口径（`42 万+`）+ 清理 `TESTFLIGHT.md` 与 `codes.txt` | 内容 + 发布 | `MossOttoKeyboardApp.swift`、`README.md`、`TESTFLIGHT.md`、`docs/APP_STORE_1.0.md`、`git rm lexicon.bin.codes.txt` | 全仓 grep `41.3` / `42.6` 清零；`TESTFLIGHT.md` 仅保留当前版本精炼说明 |
| **P1** | 伴侣 App「使用指南」同步 R111/R112 新能力 + `UILexicon` 节流刷新与安全替换 | 内容 + 工程 | `MossOttoKeyboardApp.swift`、`KeyboardViewController.swift` | `GestureAtlasContent` 完整覆盖单手/上滑数字/双击句号/`rq` 日期/系统短语；英文短语替换校验上下文后缀 |

### 明确不做的事（Non-Goals，保护 1.0 发版节奏）
- **不做**跨进程同步 / App Group（坚守既有架构与隐私边界）。
- **不做**滑行输入、云端联想或 AI 联网。
- **本轮不拆** `CandidateViews.swift` / `KeyboardViewController.swift` 大文件（留到 1.0 过审后的 R113 纯重构轮，避免上架前引入无谓回归风险）。
