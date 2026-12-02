import UIKit

/// numbers / symbols: Gboard's full-width 123 and #+= pages; numpad: the 九宫格 number pad.
enum KeyboardPage { case letters, numbers, symbols, numpad }

enum KeyAction: Equatable {
    case char(String)
    case shift
    case delete
    case space
    case ret
    case globe
    case settings
    case page(KeyboardPage)
    case toggleLanguage
    /// A 九宫格 pinyin key: its digit 2–9, or ' for 分词.
    case t9(Character)
    /// 重输: drop what is being composed.
    case clearInput
    /// Held delete, after a while: a word at a time (two Chinese characters, or a Latin word with its space).
    case deleteWord
    /// Mosto 超级键: tap opens/closes emoji, double-tap upgrades to kaomoji, hold opens settings.
    case emoji
    /// 九宫格/数字键盘专属分类符号面板（右侧第3行同位返回，不跳全键盘符号页）.
    case symbolPanel
}

extension KeyAction {
    /// 只有真正写/删字、改语言或换页面的动作才该让联想条消失。
    /// .shift / .globe / 空 composition 下的 .page 与 .settings 不改变文本，
    /// 不该让一条刚出现的联想凭空空掉（Krug：别让我想；Norman：状态变化要可归因）。
    var endsSuggestions: Bool {
        switch self {
        case .char, .delete, .space, .ret, .t9, .clearInput, .deleteWord, .emoji, .symbolPanel, .toggleLanguage, .page, .settings:
            return true
        case .shift, .globe:
            return false
        }
    }
}

enum KeyStyle: Equatable { case normal, function, accent }

struct KeySpec: Equatable {
    var action: KeyAction
    var label: String
    var symbol: String? = nil        // SF Symbol name
    var width: CGFloat = 1           // in letter-key units (1 = screen width / 10); 0 = flexible
    var alt: String? = nil           // long-press alternate
    var style: KeyStyle = .normal
    var isLetter: Bool = false
    var hint: String? = nil          // small corner label (top-row digits, like Gboard)
    /// 小鹤键位提示: the initial (zh / ch / sh) and finals this letter stands for, drawn under the letter
    var guideInitial: String? = nil
    var guideFinals: [String] = []
    var guideChordHint: XiaoheScheme.ChordHint? = nil
    var moreAlts: [String] = []      // further long-press choices after `alt`, shown as a row
    /// Contextual smart action shown directly on the spacebar (e.g. `跳出 》` or `= 383`).
    var isSmartSpace: Bool = false
}

struct LayoutContext: Equatable {
    var page: KeyboardPage
    var chinese: Bool
    var showGlobe: Bool
    /// nil = default return key (drawn as the ↵ icon); otherwise the host's action title.
    var returnLabel: String?
    var returnIsAccent: Bool
    var shifted: Bool
    var capsLock: Bool
    var keyBorders: Bool
    /// 123 opens the 九宫格 number pad (on) or Gboard's full 123 page (off).
    var numberGrid: Bool = true
    /// Chinese letters on the 九宫格 pinyin keypad instead of the full keyboard.
    var pinyinGrid: Bool = false
    /// Something is being composed (重输 and 分词 apply).
    var composing: Bool = false
    /// 小鹤键位提示: the letter keys show the initials and finals of 小鹤双拼 (learning mode)
    var xiaoheGuide: Bool = false
    /// Pending odd-beat first key when `xiaoheGuide` is active, illuminating only valid final keys.
    var xiaohePendingInitial: Character? = nil
    /// Contextual spacebar label override (`跳出 》` for smart CJK pairs or `= 383` for trailing math).
    var spaceOverride: String? = nil
    /// Subtle current-scheme label centered on Space when idle or composing (`小鹤`, `全拼`, `九宫格`, `English`).
    var spaceSchemeLabel: String? = nil
    /// Top-row qwertyuiop flick/long-press digits 1–0 (auto-yields when 小鹤键位提示 is active).
    var topRowDigits: Bool = false
    /// URL / email field: English period key offers .com / .cn / .org / .net alternates.
    var urlOrEmailField: Bool = false
}

/// Geometry aligned with Gboard iOS & native Apple Chinese keyboard (42 pt bar + 4×54 pt = 258 pt portrait,
/// 38 pt bar + 4×40 pt = 198 pt landscape). Locked to a single calibrated height so host containers never bounce.
/// Bottom rows: letters 1.25 | 1.125 | 1.125 | space 4 | 1 | 1.5; symbol pages 1.25 | 1.125 | 1.125 | 4 | 2.5.
/// Symbol third rows: 1.5 | 6 × 7/6 | 1.5. Every page fits on screen, nothing scrolls.
enum Metrics {
    /// The system keyboard's candidate / prediction strip (no separate pinyin line: the pinyin goes into the field).
    static let toolbarHeight: CGFloat = 42
    static let rowPitch: CGFloat = 54
    static let rowPitchLandscape: CGFloat = 40
    static let toolbarHeightLandscape: CGFloat = 38
    /// iOS 26 native-aligned horizontal T9 pinyin disambiguation strip (fits inside the locked 258pt / 198pt height).
    static let t9PinyinBarHeight: CGFloat = 24
    static let t9PinyinBarHeightLandscape: CGFloat = 20
    static let gapX: CGFloat = 5.5
    static let gapY: CGFloat = 11
    /// Outer horizontal breathing inset so edge keys (q/p, 123/return) sit cleanly inside iOS 26/27 rounded Liquid Glass.
    static let sideInset: CGFloat = 4.5
    static let sideInsetLandscape: CGFloat = 4.0
    /// Precision 1.0 pt vertical drop for Mosto sculpted caps; zero drop for ultra-flat iOS-native 简洁 caps.
    static var lip: CGFloat { Theme.plain ? 0.0 : 1.0 }
    static let shadowBlur: CGFloat = 1.4
    /// Apple continuous squircle cap corners (softer iOS 26 pill radius in 简洁 mode).
    static var cornerRadius: CGFloat { Theme.plain ? 10.0 : 9.0 }
    static let letterFont: CGFloat = 24
    static let symbolFont: CGFloat = 24
    static let functionFont: CGFloat = 15.5
    static let hintFont: CGFloat = 11
    static let iconSize: CGFloat = 18.5
    static let emojiIconSize: CGFloat = 16.0

    static func toolbarHeight(landscape: Bool) -> CGFloat {
        landscape ? toolbarHeightLandscape : toolbarHeight
    }

    static func t9PinyinBarHeight(landscape: Bool) -> CGFloat {
        landscape ? t9PinyinBarHeightLandscape : t9PinyinBarHeight
    }

    static func totalHeight(landscape: Bool) -> CGFloat {
        landscape ? (toolbarHeightLandscape + 4 * rowPitchLandscape) : (toolbarHeight + 4 * rowPitch)
    }

    static func maxAdaptiveHeight(landscape: Bool) -> CGFloat {
        landscape ? 224 : 308
    }

    /// Optical letter font size anchored at baseline 40 pt cap height -> 24 pt, scaled in 0.5 pt steps with bounded Dynamic Type support.
    static func letterFontSize(forCapHeight capHeight: CGFloat) -> CGFloat {
        let base = letterFont + (capHeight - 40) * 0.25
        let scaled = Theme.scaledSize(base, maxDelta: 2.0)
        let clamped = min(28.0, max(20.5, scaled))
        return (clamped * 2).rounded() / 2
    }
}

enum Layouts {
    static let letterRows = ["qwertyuiop", "asdfghjkl", "zxcvbnm"]
    static let topRowDigits = Array("1234567890").map(String.init)
    static let sixth: CGFloat = 7.0 / 6.0

    static func rows(_ ctx: LayoutContext) -> [[KeySpec]] {
        switch ctx.page {
        case .letters: return ctx.pinyinGrid && ctx.chinese ? pinyinPad(ctx) : letters(ctx)
        case .numbers: return numbers(ctx)
        case .symbols: return symbols(ctx)
        case .numpad: return numpad(ctx)
        }
    }

    /// The emoji key: 表情 on a tap, the keyboard settings on a long press (as on Gboard).
    static let emojiKey = KeySpec(action: .emoji, label: "", symbol: "face.smiling", width: 1, style: .function)

    /// Left utility keys after 123 / 拼音: 表情 (preceded by the system globe on Home-button devices).
    private static func leftUtilityKeys(_ ctx: LayoutContext) -> [KeySpec] {
        let globe = KeySpec(action: .globe, label: "", symbol: "globe", width: 1, style: .function)
        return ctx.showGlobe ? [globe, emojiKey] : [emojiKey]
    }

    /// Unified right-thumb language toggle anchored directly left of Return across T9, QWERTY, and symbol pages.
    private static func languageKey(_ ctx: LayoutContext, width: CGFloat) -> KeySpec {
        KeySpec(action: .toggleLanguage, label: ctx.chinese ? "中" : "英", width: width, style: .function)
    }

    /// As on the system keyboard: 换行 / return uses calm function keycaps; only explicit host actions (搜索, 发送…) glow accent.
    private static func returnKey(_ ctx: LayoutContext, width: CGFloat, wide: Bool) -> KeySpec {
        let style: KeyStyle = ctx.returnIsAccent ? .accent : .function
        if let l = ctx.returnLabel {
            return KeySpec(action: .ret, label: l, width: width, style: style)
        }
        return KeySpec(action: .ret, label: ctx.chinese ? "换行" : "return", width: width, style: style)
    }

    private static func spaceKey(_ ctx: LayoutContext) -> KeySpec {
        if let label = ctx.spaceOverride {
            return KeySpec(action: .space, label: label, width: 0, isSmartSpace: true)
        }
        return KeySpec(action: .space, label: ctx.spaceSchemeLabel ?? (ctx.chinese ? "空格" : "space"), width: 0)
    }

    private static func letters(_ ctx: LayoutContext) -> [[KeySpec]] {
        var rows: [[KeySpec]] = []
        for (r, row) in letterRows.enumerated() {
            var specs: [KeySpec] = []
            for (col, c) in row.enumerated() {
                let upper = ctx.shifted || ctx.capsLock
                let label = upper ? String(c).uppercased() : String(c)
                var spec = KeySpec(action: .char(String(c)), label: label, isLetter: true)
                if r == 0, ctx.topRowDigits, !(ctx.xiaoheGuide && ctx.chinese), col < topRowDigits.count {
                    let digit = topRowDigits[col]
                    spec.alt = digit
                    spec.hint = digit
                }
                if ctx.xiaoheGuide, ctx.chinese, let g = XiaoheScheme.keyGuide[c] {
                    spec.guideInitial = g.initial
                    spec.guideFinals = g.finals
                    spec.guideChordHint = XiaoheScheme.chordHint(forKey: c, after: ctx.xiaohePendingInitial)
                }
                specs.append(spec)
            }
            if r == 2 {
                let shiftSymbol = ctx.capsLock ? "capslock.fill" : (ctx.shifted ? "shift.fill" : "shift")
                // engaged shift reads as a white cap with a solid arrow, as on the iOS keyboard
                let engaged = ctx.shifted || ctx.capsLock
                specs.insert(KeySpec(action: .shift, label: "", symbol: shiftSymbol, width: 1.5, style: engaged ? .normal : .function), at: 0)
                specs.append(KeySpec(action: .delete, label: "", symbol: "delete.left", width: 1.5, style: .function))
            }
            rows.append(specs)
        }
        let leftW: CGFloat = ctx.showGlobe ? 1.2 : 1.4
        let langW: CGFloat = ctx.showGlobe ? 1.1 : 1.2
        let retW: CGFloat = ctx.showGlobe ? 1.7 : 1.8
        var bottom: [KeySpec] = [KeySpec(action: .page(ctx.numberGrid ? .numpad : .numbers), label: "123", width: leftW, style: .function)]
        bottom += leftUtilityKeys(ctx)
        bottom.append(spaceKey(ctx))
        bottom.append(ctx.chinese
            ? KeySpec(action: .char("，"), label: "，", width: 1, alt: "。", style: .function, hint: "。", moreAlts: ["？", "！", "、", "…", "《", "（"])
            : (ctx.urlOrEmailField
                ? KeySpec(action: .char("."), label: ".", width: 1, alt: ".com", style: .function, hint: ".com", moreAlts: [".cn", ".org", ".net", "/", "-"])
                : KeySpec(action: .char("."), label: ".", width: 1, alt: ",", style: .function, hint: ",", moreAlts: ["?", "!", "'", "\"", "-"])))
        bottom.append(languageKey(ctx, width: langW))
        bottom.append(returnKey(ctx, width: retW, wide: false))
        rows.append(bottom)
        return rows
    }

    private static func charRow(_ s: [String], width: CGFloat = 1, alts: [String: String] = [:], hints: [String: String] = [:]) -> [KeySpec] {
        s.map { KeySpec(action: .char($0), label: $0, width: width, alt: alts[$0], hint: hints[$0] ?? alts[$0]) }
    }

    private static func bottomRow(_ ctx: LayoutContext) -> [KeySpec] {
        var bottom: [KeySpec] = [KeySpec(action: .page(.letters), label: ctx.chinese ? "拼音" : "ABC", width: ctx.showGlobe ? 1.2 : 1.4, style: .function)]
        bottom += leftUtilityKeys(ctx)
        bottom.append(spaceKey(ctx))
        bottom.append(languageKey(ctx, width: 1.4))
        bottom.append(returnKey(ctx, width: 1.8, wide: true))
        return bottom
    }

    private static func numbers(_ ctx: LayoutContext) -> [[KeySpec]] {
        let row1 = charRow(topRowDigits)
        let row2 = ctx.chinese
            ? charRow(["-", "/", "：", "；", "（", "）", "¥", "@", "“", "”"], alts: ["-": "—", "/": "、", "：": ":", "；": ";", "（": "【", "）": "】", "¥": "$", "@": "#", "“": "「", "”": "」"])
            : charRow(["-", "/", ":", ";", "(", ")", "$", "&", "@", "\""])
        var row3: [KeySpec] = [KeySpec(action: .page(.symbols), label: "#+=", width: 1.5, style: .function)]
        row3 += ctx.chinese
            ? charRow(["。", "，", "、", "？", "！", "."], width: sixth, alts: ["。": "…", "，": "；", "、": "·", "？": "?", "！": "!", ".": "…"])
            : charRow([".", ",", "?", "!", "'", "%"], width: sixth)
        row3.append(KeySpec(action: .delete, label: "", symbol: "delete.left", width: 1.5, style: .function))
        return [row1, row2, row3, bottomRow(ctx)]
    }

    /// 九宫格 pinyin keypad aligned with QWERTY's four-corner & right-thumb spine:
    /// ， 。 ？ on the left; ⌫ / 重输(idle: ！) / 符号 on the right; 123, 表情, space, 中/英 and Return below.
    /// R128: Plump full-bodied central 3×3 tiles (`side = 1.44`, `mid = 2.373`), crisp lowercase `abc`..`wxyz` labels
    /// (avoiding English Caps-Lock confusion), and `[digit, individual letters...]` long-press menus.
    private static func pinyinPad(_ ctx: LayoutContext) -> [[KeySpec]] {
        let side: CGFloat = 1.44, mid: CGFloat = (10.0 - 2.0 * side) / 3.0
        func k(_ d: Character, _ label: String) -> KeySpec {
            let letters = d == "'" ? [] : label.map(String.init)
            return KeySpec(action: .t9(d), label: label, width: mid,
                           alt: d == "'" ? nil : String(d),
                           hint: d == "'" ? nil : String(d),
                           moreAlts: letters)
        }
        func p(_ s: String, _ alt: String?, more: [String] = []) -> KeySpec {
            KeySpec(action: .char(s), label: s, width: side, alt: alt, style: .function, hint: alt, moreAlts: more)
        }
        let row1Key1: KeySpec = ctx.composing
            ? k("'", "分词")
            : KeySpec(action: .char("："), label: "：", width: mid, alt: "1", style: .normal, hint: "1", moreAlts: ["@", "、", "；", "·", "—"])
        let row1 = [p("，", "、", more: ["：", "；", "（", "《", "“"]), row1Key1, k("2", "abc"), k("3", "def"),
                    KeySpec(action: .delete, label: "", symbol: "delete.left", width: side, style: .function)]
        let row2Right: KeySpec = ctx.composing
            ? KeySpec(action: .clearInput, label: "重输", width: side, style: .function)
            : p("！", "～", more: ["：", "；", "—", "…"])
        let row2 = [p("。", "…", more: ["·", "—", "）", "》", "”"]), k("4", "ghi"), k("5", "jkl"), k("6", "mno"), row2Right]
        let row3 = [p("？", "！", more: ["～", "【", "】", "「", "」"]), k("7", "pqrs"), k("8", "tuv"), k("9", "wxyz"),
                    KeySpec(action: .symbolPanel, label: "符号", width: side, style: .function)]
        let leftW: CGFloat = ctx.showGlobe ? 1.2 : 1.4
        let row4 = [KeySpec(action: .page(ctx.numberGrid ? .numpad : .numbers), label: "123", width: leftW, style: .function)]
                    + leftUtilityKeys(ctx)
                    + [spaceKey(ctx),
                       languageKey(ctx, width: 1.4),
                       returnKey(ctx, width: 1.8, wide: true)]
        return [row1, row2, row3, row4]
    }

    /// 九宫格 number pad: a phone keypad in the middle (1–9, 0 below 8), common number punctuation on the left,
    /// delete / space / return on the right. Harmonized R128 proportions (`side = 1.56`, `digit = 2.293`) with
    /// flush column alignment for `.`, `0`, `:` directly beneath `7`, `8`, `9`.
    private static func numpad(_ ctx: LayoutContext) -> [[KeySpec]] {
        let side: CGFloat = 1.56, digit: CGFloat = (10.0 - 2.0 * side) / 3.0
        func d(_ s: String) -> KeySpec { KeySpec(action: .char(s), label: s, width: digit) }
        func p(_ s: String, _ alt: String? = nil, more: [String] = []) -> KeySpec {
            KeySpec(action: .char(s), label: s, width: side, alt: alt, style: .function, hint: alt, moreAlts: more)
        }
        let row1 = [p("+", "=", more: ["=", "×", "÷", "±"]), d("1"), d("2"), d("3"),
                    KeySpec(action: .delete, label: "", symbol: "delete.left", width: side, style: .function)]
        let row2 = [p("-", "_", more: ["_", "—", "~"]), d("4"), d("5"), d("6"),
                    KeySpec(action: .space, label: ctx.chinese ? "空格" : "space", width: side)]
        let row3 = [p("/", "*", more: ["*", "@", "#", "\\"]), d("7"), d("8"), d("9"),
                    KeySpec(action: .symbolPanel, label: "符号", width: side, style: .function)]
        let back = KeySpec(action: .page(.letters), label: ctx.chinese ? "拼音" : "ABC", width: ctx.showGlobe ? 1.38 : side, style: .function)
        var row4: [KeySpec] = ctx.showGlobe ? [back, KeySpec(action: .globe, label: "", symbol: "globe", width: 1.12, style: .function)] : [back]
        let dotW: CGFloat = ctx.showGlobe ? (side + digit - 2.50) : digit
        let colonW: CGFloat = digit
        row4 += [KeySpec(action: .char("."), label: ".", width: dotW, alt: ",", style: .function, hint: ",", moreAlts: [",", "@", "/"]), d("0"),
                 KeySpec(action: .char(":"), label: ":", width: colonW, alt: "%", style: .function, hint: "%", moreAlts: ["%", "¥", "$", "‰"]),
                 returnKey(ctx, width: side, wide: true)]
        return [row1, row2, row3, row4]
    }

    private static func symbols(_ ctx: LayoutContext) -> [[KeySpec]] {
        let row1 = ctx.chinese
            ? charRow(["【", "】", "｛", "｝", "#", "%", "^", "*", "+", "="], alts: ["【": "「", "】": "」", "｛": "『", "｝": "』"])
            : charRow(["[", "]", "{", "}", "#", "%", "^", "*", "+", "="])
        let row2 = ctx.chinese
            ? charRow(["_", "—", "\\", "|", "～", "《", "》", "$", "&", "·"], alts: ["《": "〈", "》": "〉", "～": "°", "$": "€", "·": "•"])
            : charRow(["_", "\\", "|", "~", "<", ">", "€", "£", "¥", "•"], alts: ["~": "°"])
        var row3: [KeySpec] = [KeySpec(action: .page(.numbers), label: "123", width: 1.5, style: .function)]
        row3 += ctx.chinese
            ? charRow(["…", "，", "×", "？", "！", "'"], width: sixth, alts: ["…": "——", "×": "÷", "'": "’"], hints: ["…": "—", "×": "÷"])
            : charRow([".", ",", "?", "!", "'", "`"], width: sixth)
        row3.append(KeySpec(action: .delete, label: "", symbol: "delete.left", width: 1.5, style: .function))
        return [row1, row2, row3, bottomRow(ctx)]
    }
}

/// Mosto 潮玩: the keyboard is made of the same stuff as Mosto — matte soft vinyl in his colours. Every key is a
/// little toy cap: a face over a darker lip (it sinks when pressed), rounded type, a matte-gold action key like his
/// crown, his bat wings on the space bar. Two lights, as in Moss & Otto: 日光 (cream and lavender vinyl on a lavender
/// tint) and 夜灯 (violet vinyl under the gold glow of his tail). They map onto the light / dark trait, so every
/// colour below resolves by itself; the keyboard forces the trait when the user picks 日光 or 夜灯.
/// The keyboard's own background is a tint over the system's Liquid Glass (an opaque one shows up as a band).
enum Theme {
    static func dyn(_ day: UIColor, _ night: UIColor) -> UIColor {
        UIColor { $0.userInterfaceStyle == .dark ? night : day }
    }
    static func hex(_ v: UInt32, _ a: CGFloat = 1) -> UIColor {
        UIColor(red: CGFloat((v >> 16) & 0xFF) / 255, green: CGFloat((v >> 8) & 0xFF) / 255, blue: CGFloat(v & 0xFF) / 255, alpha: a)
    }
    /// Mosto's colours (Tools/ip/mosto3d.py, palette lilac).
    static let violet = hex(0x633EBF), deepViolet = hex(0x2B1961), cream = hex(0xFFE4A8), gold = hex(0xD69A34)
    static let goldGlow = hex(0xFFC45A)

    /// 简洁模式（接近 iOS 原生键盘日光 / 深色）：无吉祥物、系统字体、纯净中性灰白与系统蓝点缀。
    static var plain = false

    /// Bounded Dynamic Type helper so keys and candidates adapt subtly without breaking compact strips.
    static func scaledSize(_ base: CGFloat, maxDelta: CGFloat = 2.5) -> CGFloat {
        min(base + maxDelta, max(base, UIFontMetrics.default.scaledValue(for: base)))
    }

    private struct FontKey: Hashable { let plain: Bool; let size10: Int; let weight: CGFloat }
    private static var fontCache: [FontKey: UIFont] = [:]

    /// The toy's type: SF Rounded (Chinese falls back to the system face); the system face when plain. Cached per (style, size, weight).
    static func font(_ size: CGFloat, _ weight: UIFont.Weight = .medium) -> UIFont {
        let key = FontKey(plain: plain, size10: Int((size * 10).rounded()), weight: weight.rawValue)
        if let cached = fontCache[key] { return cached }
        let f = UIFont.systemFont(ofSize: size, weight: weight)
        let resolved: UIFont
        if plain {
            resolved = f
        } else if let d = f.fontDescriptor.withDesign(.rounded) {
            resolved = UIFont(descriptor: d, size: size)
        } else {
            resolved = f
        }
        fontCache[key] = resolved
        return resolved
    }

    static let glassTint = UIColor.clear
    static let forcedNightTint = UIColor.clear
    static let forcedDayTint = UIColor.clear
    /// Uniform touch-hit backing on root (invisible 1.2% grey prevents iOS extension gap drops without dark banding).
    static let touchable = UIColor(white: 0.5, alpha: 0.012)
    /// Opaque panels over the keys (candidate grid, settings).
    static var panel: UIColor { plain ? plain_panel : mosto_panel }
    private static let mosto_panel: UIColor = dyn(hex(0xF0EDF6), hex(0x191625))
    private static let plain_panel: UIColor = dyn(hex(0xE4E6EB), hex(0x1A1A1C))
    /// Settings: grouped background, rounded groups, hairline separators.
    static var settingsGroup: UIColor { plain ? plain_settingsGroup : mosto_settingsGroup }
    private static let mosto_settingsGroup: UIColor = dyn(UIColor(white: 1, alpha: 0.88), hex(0x2E2942, 0.72))
    private static let plain_settingsGroup: UIColor = dyn(hex(0xFFFFFF), hex(0x28282B))
    static var separator: UIColor {
        if UIAccessibility.isDarkerSystemColorsEnabled {
            return dyn(UIColor(white: 0, alpha: 0.24), UIColor(white: 1, alpha: 0.26))
        }
        return plain ? plain_separator : mosto_separator
    }

    // Sculpted vs ultra-flat caps:
    // - Mosto: warm milk-ceramic ivory + lavender + matte gold sculpted caps.
    // - 简洁模式: true flat iOS-native neutral white/charcoal caps (zero gradient, zero 3D lip, minimal single accent).
    private static let mosto_separator: UIColor = dyn(hex(0x22193D, 0.12), UIColor(white: 1, alpha: 0.12))
    private static let plain_separator: UIColor = dyn(UIColor(white: 0, alpha: 0.09), UIColor(white: 1, alpha: 0.12))
    static var key: UIColor { plain ? plain_key : mosto_key }
    private static let mosto_key: UIColor = dyn(hex(0xF6F3ED), hex(0x2A253C))
    private static let plain_key: UIColor = dyn(hex(0xFFFFFF), hex(0x3B3B3E))
    static var keyTop: UIColor { plain ? plain_keyTop : mosto_keyTop }
    private static let mosto_keyTop: UIColor = dyn(hex(0xFFFEFC), hex(0x37314B))
    private static let plain_keyTop: UIColor = dyn(hex(0xFFFFFF), hex(0x3B3B3E))
    static var keyLip: UIColor { plain ? plain_keyLip : mosto_keyLip }
    private static let mosto_keyLip: UIColor = dyn(hex(0x2B1961, 0.16), UIColor(white: 0, alpha: 0.36))
    private static let plain_keyLip: UIColor = .clear
    static var keyPressed: UIColor { plain ? plain_keyPressed : mosto_keyPressed }
    private static let mosto_keyPressed: UIColor = dyn(hex(0xE8E2F4), hex(0x403958))
    private static let plain_keyPressed: UIColor = dyn(hex(0xD5D8DF), hex(0x525256))
    static var functionKey: UIColor { plain ? plain_functionKey : mosto_functionKey }
    private static let mosto_functionKey: UIColor = dyn(hex(0xDFD9EC), hex(0x1E1B2B))
    private static let plain_functionKey: UIColor = dyn(hex(0xFFFFFF), hex(0x323235))
    static var functionTop: UIColor { plain ? plain_functionTop : mosto_functionTop }
    private static let mosto_functionTop: UIColor = dyn(hex(0xECE8F6), hex(0x282438))
    private static let plain_functionTop: UIColor = dyn(hex(0xFFFFFF), hex(0x323235))
    static var functionLip: UIColor { plain ? plain_functionLip : mosto_functionLip }
    private static let mosto_functionLip: UIColor = dyn(hex(0x2B1961, 0.19), UIColor(white: 0, alpha: 0.40))
    private static let plain_functionLip: UIColor = .clear
    static var functionPressed: UIColor { plain ? plain_functionPressed : mosto_functionPressed }
    private static let mosto_functionPressed: UIColor = dyn(hex(0xD5CCE8), hex(0x342F49))
    private static let plain_functionPressed: UIColor = dyn(hex(0xD5D8DF), hex(0x4E4E52))
    /// Calm neutral fill for inactive Return (`换行` / `return`) in 简洁 mode, matching iOS 26 flat native keyboard.
    static let plainReturnInactive: UIColor = dyn(hex(0xC9CCD2), hex(0x2A2A2D))
    static let plainReturnInactiveText: UIColor = dyn(hex(0x2C2E33), hex(0xE5E5EA))
    static var accentKey: UIColor { plain ? plain_accentKey : mosto_accentKey }
    private static let mosto_accentKey: UIColor = dyn(hex(0xD49C31), hex(0xCA932C))
    private static let plain_accentKey: UIColor = dyn(hex(0x0066CC), hex(0x0066CC))
    static var accentTop: UIColor { plain ? plain_accentTop : mosto_accentTop }
    private static let mosto_accentTop: UIColor = dyn(hex(0xE7B54D), hex(0xE0AB45))
    private static let plain_accentTop: UIColor = dyn(hex(0x0066CC), hex(0x0066CC))
    static var accentPressed: UIColor { plain ? plain_accentPressed : mosto_accentPressed }
    private static let mosto_accentPressed: UIColor = dyn(hex(0xC9922C), hex(0xBE8828))
    private static let plain_accentPressed: UIColor = dyn(hex(0x0052A8), hex(0x0052A8))
    static var accentLip: UIColor { plain ? plain_accentLip : mosto_accentLip }
    private static let mosto_accentLip: UIColor = dyn(hex(0x6E4808, 0.28), UIColor(white: 0, alpha: 0.40))
    private static let plain_accentLip: UIColor = .clear
    static var accentText: UIColor { plain ? plain_accentText : mosto_accentText }
    private static let mosto_accentText: UIColor = hex(0x241748)
    private static let plain_accentText: UIColor = .white
    static var keyBorder: UIColor {
        if UIAccessibility.isDarkerSystemColorsEnabled {
            return dyn(hex(0x22193D, 0.22), UIColor(white: 1, alpha: 0.24))
        }
        return plain ? plain_keyBorder : mosto_keyBorder
    }
    private static let mosto_keyBorder: UIColor = dyn(hex(0x22193D, 0.08), UIColor(white: 1, alpha: 0.09))
    private static let plain_keyBorder: UIColor = dyn(UIColor(white: 0, alpha: 0.06), UIColor(white: 1, alpha: 0.08))
    static var statusLedActive: UIColor { plain ? plain_statusLedActive : mosto_statusLedActive }
    private static let mosto_statusLedActive: UIColor = dyn(hex(0x6B47C8), hex(0xE8B752))
    private static let plain_statusLedActive: UIColor = dyn(hex(0x1C1C1E), hex(0xF2F2F7))
    static var statusLedMuted: UIColor { dyn(UIColor(white: 0, alpha: 0.16), UIColor(white: 1, alpha: 0.22)) }
    static var spaceNotch: UIColor { plain ? plain_spaceNotch : mosto_spaceNotch }
    private static let mosto_spaceNotch: UIColor = dyn(hex(0x22193D, 0.22), hex(0xF3EDE2, 0.26))
    private static let plain_spaceNotch: UIColor = dyn(UIColor(white: 0, alpha: 0.18), UIColor(white: 1, alpha: 0.24))
    /// Softened key tones when 日光 keys sit over Dark system Liquid Glass (Spotlight / dark apps).
    static var forcedDayKeyTop: UIColor { plain ? hex(0xF4F5F7) : hex(0xF7F4FA) }
    static var forcedDayKey: UIColor { plain ? hex(0xF4F5F7) : hex(0xECE7F3) }
    static var forcedDayKeyPressed: UIColor { plain ? hex(0xD5D8DF) : hex(0xE1DAE9) }
    static var forcedDayKeyLip: UIColor { plain ? .clear : UIColor(white: 0, alpha: 0.32) }
    static var forcedDayFunctionTop: UIColor { plain ? hex(0xF4F5F7) : hex(0xE4DFF0) }
    static var forcedDayFunctionKey: UIColor { plain ? hex(0xF4F5F7) : hex(0xD7D0E6) }
    static var forcedDayFunctionPressed: UIColor { plain ? hex(0xD5D8DF) : hex(0xCCC4E0) }
    static var forcedDayFunctionLip: UIColor { plain ? .clear : UIColor(white: 0, alpha: 0.35) }
    /// Softened translucent night key tones when 夜灯 keys sit over Light system Liquid Glass (WeChat Light Mode / Notes).
    static var forcedNightKeyTop: UIColor { plain ? hex(0x3B3B3E, 0.96) : hex(0x38324C, 0.94) }
    static var forcedNightKey: UIColor { plain ? hex(0x3B3B3E, 0.96) : hex(0x2A253C, 0.94) }
    static var forcedNightKeyPressed: UIColor { plain ? hex(0x525256, 0.98) : hex(0x443D5D, 0.96) }
    static var forcedNightKeyLip: UIColor { plain ? .clear : UIColor(white: 0, alpha: 0.24) }
    static var forcedNightFunctionTop: UIColor { plain ? hex(0x323235, 0.95) : hex(0x29253A, 0.93) }
    static var forcedNightFunctionKey: UIColor { plain ? hex(0x323235, 0.95) : hex(0x1F1C2D, 0.93) }
    static var forcedNightFunctionPressed: UIColor { plain ? hex(0x4E4E52, 0.97) : hex(0x36314C, 0.95) }
    static var forcedNightFunctionLip: UIColor { plain ? .clear : UIColor(white: 0, alpha: 0.26) }
    static var bubble: UIColor { plain ? plain_bubble : mosto_bubble }
    private static let mosto_bubble: UIColor = dyn(hex(0xFFFFFF), hex(0x3A3450))
    private static let plain_bubble: UIColor = dyn(hex(0xFFFFFF), hex(0x444447))
    static var bubbleLip: UIColor { plain ? plain_bubbleLip : mosto_bubbleLip }
    private static let mosto_bubbleLip: UIColor = dyn(hex(0x2B1961, 0.14), UIColor(white: 1, alpha: 0.12))
    private static let plain_bubbleLip: UIColor = dyn(UIColor(white: 0, alpha: 0.10), UIColor(white: 1, alpha: 0.10))
    static var wing: UIColor { plain ? plain_wing : mosto_wing }
    private static let mosto_wing: UIColor = dyn(hex(0xAE99E8), hex(0x6E59C9))
    private static let plain_wing: UIColor = UIColor.clear
    static var keyText: UIColor { plain ? plain_keyText : mosto_keyText }
    private static let mosto_keyText: UIColor = dyn(hex(0x22193D), hex(0xF3EDE2))
    private static let plain_keyText: UIColor = dyn(hex(0x000000), hex(0xFFFFFF))
    static var functionText: UIColor { plain ? plain_functionText : mosto_functionText }
    private static let mosto_functionText: UIColor = dyn(hex(0x372B5C), hex(0xD4CCE8))
    private static let plain_functionText: UIColor = dyn(hex(0x111113), hex(0xF2F2F7))
    static var keyShadow: UIColor { plain ? plain_keyShadow : mosto_keyShadow }
    /// `a` moved `k` of the way towards `b` (opaque colours).
    private static let mosto_keyShadow = dyn(hex(0x2B1961, 0.09), UIColor(white: 0, alpha: 0.22))
    private static let plain_keyShadow: UIColor = .clear
    static func mix(_ a: UIColor, _ b: UIColor, _ k: CGFloat) -> UIColor {
        var r1: CGFloat = 0, g1: CGFloat = 0, b1: CGFloat = 0, a1: CGFloat = 0, r2: CGFloat = 0, g2: CGFloat = 0, b2: CGFloat = 0, a2: CGFloat = 0
        a.getRed(&r1, green: &g1, blue: &b1, alpha: &a1); b.getRed(&r2, green: &g2, blue: &b2, alpha: &a2)
        return UIColor(red: r1 + (r2 - r1) * k, green: g1 + (g2 - g1) * k, blue: b1 + (b2 - b1) * k, alpha: a1 + (a2 - a1) * k)
    }
    static var candidateText: UIColor { keyText }
    static var secondaryText: UIColor {
        if UIAccessibility.isDarkerSystemColorsEnabled {
            return plain ? dyn(hex(0x3A3A3C), hex(0xE5E5EA)) : dyn(hex(0x43366E), hex(0xD8CFF2))
        }
        return plain ? plain_secondaryText : mosto_secondaryText
    }
    /// 键位提示 finals on the letter caps: ≥ 4.5:1 on the face by day and at night
    private static let mosto_secondaryText: UIColor = dyn(hex(0x6A5C96), hex(0xB4A8DC))
    private static let plain_secondaryText: UIColor = dyn(hex(0x5A5C62), hex(0xB8B8BE))
    static var preeditPillBg: UIColor { plain ? dyn(UIColor(white: 0, alpha: 0.06), UIColor(white: 1, alpha: 0.12)) : dyn(hex(0x633EBF, 0.10), UIColor(white: 1, alpha: 0.14)) }
    static var preeditPillBorder: UIColor { dyn(UIColor(white: 0, alpha: 0.05), UIColor(white: 1, alpha: 0.10)) }
    static var candidateDivider: UIColor { dyn(UIColor(white: 0, alpha: 0.10), UIColor(white: 1, alpha: 0.14)) }
    static var firstCandidateTint: UIColor { plain ? dyn(UIColor(white: 0, alpha: 0.065), UIColor(white: 1, alpha: 0.13)) : dyn(hex(0x633EBF, 0.09), hex(0xFFE4A8, 0.13)) }
    static var guideText: UIColor { plain ? plain_guideText : mosto_guideText }
    /// The correction mark, selected alternates: Mosto's violet/gold or restrained single accent in 简洁 mode.
    private static let mosto_guideText: UIColor = dyn(hex(0x5B4D8C), hex(0xDCD5F7))
    private static let plain_guideText: UIColor = dyn(hex(0x55575C), hex(0xC7C7CC))
    static var correctedMark: UIColor { plain ? plain_correctedMark : mosto_correctedMark }
    /// The correction caption under the first candidate (typed → meant), small type on the tinted pill: both halves
    /// at least 4.5 : 1 against the pill in every style and light.
    static var captionTyped: UIColor { plain ? dyn(hex(0x48484A), hex(0xC7C7CC)) : dyn(hex(0x55488A), hex(0xC8BEEA)) }
    static var captionMeant: UIColor { correctedMark }
    /// Behind the corrected first choice and the undo chip: soft neutral wash in 简洁 mode, warm accent wash in Mosto.
    private static let mosto_correctedMark: UIColor = dyn(hex(0x633EBF), hex(0xFFC45A))
    private static let plain_correctedMark: UIColor = dyn(hex(0x0055B3), hex(0x7AB8FF))
    static var correctedTint: UIColor { plain ? plain_correctedTint : mosto_correctedTint }
    private static let mosto_correctedTint: UIColor = dyn(hex(0x633EBF, 0.14), hex(0xFFC45A, 0.20))
    private static let plain_correctedTint: UIColor = dyn(UIColor(white: 0, alpha: 0.075), UIColor(white: 1, alpha: 0.14))
    static var selection: UIColor { plain ? plain_selection : mosto_selection }
    private static let mosto_selection: UIColor = dyn(hex(0x633EBF), hex(0xE3B04F))
    private static let plain_selection: UIColor = dyn(hex(0x1C1C1E), hex(0xE5E5EA))
    static var selectionText: UIColor { plain ? plain_selectionText : mosto_selectionText }
    private static let mosto_selectionText: UIColor = dyn(.white, hex(0x2B1961))
    private static let plain_selectionText: UIColor = dyn(.white, hex(0x111113))
}

extension UIScrollView {
    /// Disables all four iOS 26+ Liquid Glass scroll-edge blur curtains so compact ribbons & panels stay razor-sharp.
    func disableAllEdgeEffects() {
        contentInsetAdjustmentBehavior = .never
        if #available(iOS 26.0, *) {
            topEdgeEffect.isHidden = true
            bottomEdgeEffect.isHidden = true
            leftEdgeEffect.isHidden = true
            rightEdgeEffect.isHidden = true
        }
    }
}

/// Scroll view whose pan gesture always cancels touches in child UIButtons so pill ribbons scroll smoothly.
final class PillScrollView: UIScrollView {
    override init(frame: CGRect) {
        super.init(frame: frame)
        canCancelContentTouches = true
        delaysContentTouches = false
    }
    required init?(coder: NSCoder) { fatalError() }
    override func touchesShouldCancel(in view: UIView) -> Bool { true }
}
