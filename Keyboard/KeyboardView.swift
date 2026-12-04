import UIKit
import CoreText

final class KeyView: UIView {
    private(set) var spec: KeySpec
    private(set) var borders = false
    private let label = UILabel()
    private var hintLabel: UILabel?
    private var hintLit = false
    /// 小鹤键位提示: lazily created only when guide is enabled.
    private var guideLabel: UILabel?
    private let icon = UIImageView()

    /// Mosto studio micro-craft: hardware status indicator on 中/英 and Shift, homing bar on Space.
    private var statusDot: CALayer?
    private var spaceNotch: CALayer?
    private let surfaceLayer = CAGradientLayer()

    var pressed = false {
        didSet {
            if !pressed { setHintLit(false) }
            if pressed != oldValue { applyPressState() }
        }
    }
    var softenedForDarkGlass = false {
        didSet {
            if softenedForDarkGlass != oldValue { updateColors() }
        }
    }
    var softenedForLightGlass = false {
        didSet {
            if softenedForLightGlass != oldValue { updateColors() }
        }
    }
    private var hasApplied = false
    private var lastResolvedStyle: UIUserInterfaceStyle = .unspecified
    private(set) var applyRunsForTests = 0
    /// While the space bar drives the cursor the other caps go blank, as in the iOS trackpad mode.
    var blanked = false {
        didSet {
            guard blanked != oldValue else { return }
            UIView.animate(withDuration: 0.15) {
                let a: CGFloat = self.blanked ? 0 : 1
                self.label.alpha = a; self.hintLabel?.alpha = a; self.icon.alpha = a; self.guideLabel?.alpha = a
            }
            statusDot?.isHidden = blanked || Theme.plain || !spec.isSmartSpace
            spaceNotch?.isHidden = blanked || Theme.plain || spec.action != .space || spec.isSmartSpace || bounds.width <= 96
        }
    }

    private var currentStyle: KeyStyle = .normal
    private var restColors: [CGColor] = [UIColor.white.cgColor, UIColor.white.cgColor]
    private var pressedColors: [CGColor] = [UIColor.lightGray.cgColor, UIColor.lightGray.cgColor]
    private var restFg: UIColor = Theme.keyText
    private var pressedFg: UIColor = Theme.keyText
    private static var symbolCache: [String: UIImage] = [:]
    private static let opticalPunctuation: Set<String> = ["，", "。", "？", "！", "、", "；", "：", "（", "）", "「", "」", "『", "』", "【", "】", "《", "》", "｛", "｝", "“", "”"]
    private static let balancedBrackets: Set<String> = ["【", "】", "｛", "｝", "《", "》", "「", "」", "『", "』", "（", "）"]
    /// The 九宫格 space bar's label while composing (it commits the first candidate).
    static let t9ConfirmSpaceLabel = "选定"
    private static let lowBaselinePunctuation: Set<String> = ["。", "，", "、", "．"]
    private static var opticalOffsetCache: [String: CGPoint] = [:]

    /// Measures true 2D glyph ink bounds vs typographic advance & ascent/descent so asymmetric fullwidth CJK
    /// punctuation optically centers both horizontally and vertically inside keycaps and previews.
    static func opticalOffset(for text: String, font: UIFont) -> CGPoint {
        guard text.count == 1, opticalPunctuation.contains(text) else { return .zero }
        let key = "\(text)|\(Int((font.pointSize * 10).rounded()))"
        if let cached = opticalOffsetCache[key] { return cached }
        let attr = NSAttributedString(string: text, attributes: [.font: font])
        let line = CTLineCreateWithAttributedString(attr)
        var ascent: CGFloat = 0, descent: CGFloat = 0
        let adv = CGFloat(CTLineGetTypographicBounds(line, &ascent, &descent, nil))
        let img = CTLineGetImageBounds(line, nil)
        var dx: CGFloat = 0
        var dy: CGFloat = 0
        if adv > 0, !img.isNull, img.width > 0 {
            dx = min(4.0, max(-4.0, adv * 0.5 - (img.minX + img.width * 0.5)))
        }
        if lowBaselinePunctuation.contains(text), !img.isNull, img.height > 0, ascent + descent > 0 {
            let typoMidY = (ascent - descent) * 0.5
            let inkMidY = img.minY + img.height * 0.5
            // CoreText is Y-up while UIKit is Y-down: moving a low mark upward needs a negative UIKit dy.
            dy = min(2.0, max(-5.5, inkMidY - typoMidY))
        }
        let pt = CGPoint(x: dx, y: dy)
        opticalOffsetCache[key] = pt
        return pt
    }

    static func opticalHorizontalOffset(for text: String, font: UIFont) -> CGFloat {
        opticalOffset(for: text, font: font).x
    }

    private static func cachedSymbol(_ name: String) -> UIImage? {
        let k = name + (Theme.plain ? "_p" : "_m")
        if let img = symbolCache[k] { return img }
        let ptSize: CGFloat = name == "face.smiling" ? Metrics.emojiIconSize : Metrics.iconSize
        let weight: UIImage.SymbolWeight = name == "face.smiling" ? .regular : (Theme.plain ? .regular : .medium)
        let cfg = UIImage.SymbolConfiguration(pointSize: ptSize, weight: weight)
        guard let img = UIImage(systemName: name, withConfiguration: cfg)?.withRenderingMode(.alwaysTemplate) else { return nil }
        symbolCache[k] = img
        return img
    }

    private static func cachedMostoCap(_ imgName: String) -> UIImage? {
        let k = "cap_" + imgName
        if let img = symbolCache[k] { return img }
        guard let raw = UIImage(named: imgName, in: Bundle(for: KeyView.self), with: nil) else { return nil }
        let side: CGFloat = 28
        let r = UIGraphicsImageRenderer(size: CGSize(width: side, height: side))
        let scaled = r.image { _ in raw.draw(in: CGRect(x: 0, y: 0, width: side, height: side)) }.withRenderingMode(.alwaysOriginal)
        symbolCache[k] = scaled
        return scaled
    }

    init(spec: KeySpec, borders: Bool) {
        self.spec = spec
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        layer.masksToBounds = false
        layer.shadowRadius = Theme.plain ? 0 : Metrics.shadowBlur
        layer.shadowOffset = Theme.plain ? .zero : CGSize(width: 0, height: Metrics.lip)
        layer.shadowOpacity = Theme.plain ? 0 : 1
        surfaceLayer.masksToBounds = true
        surfaceLayer.cornerRadius = Metrics.cornerRadius
        surfaceLayer.cornerCurve = .continuous
        surfaceLayer.startPoint = CGPoint(x: 0.5, y: 0)
        surfaceLayer.endPoint = CGPoint(x: 0.5, y: 1)
        layer.insertSublayer(surfaceLayer, at: 0)
        label.textAlignment = .center
        label.adjustsFontSizeToFitWidth = true
        label.minimumScaleFactor = 0.5
        icon.contentMode = .center
        addSubview(label)
        addSubview(icon)
        if #available(iOS 17.0, *) {
            registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (view: KeyView, _) in
                view.refreshAppearance()
            }
        }
        apply(spec, borders: borders, force: true)
    }

    /// Update label / icon / style without recreating the view (keeps touches alive).
    func apply(_ spec: KeySpec, borders: Bool, force: Bool = false) {
        if !force && hasApplied && borders == self.borders && spec == self.spec { return }
        hasApplied = true
        applyRunsForTests += 1
        self.spec = spec
        self.borders = borders
        hintLit = false
        label.text = spec.label
        if let hint = spec.hint {
            let h = hintLabel ?? {
                let l = UILabel()
                addSubview(l)
                hintLabel = l
                return l
            }()
            h.font = Theme.font(bounds.height > 0 && bounds.height < 34 ? 8.5 : 9.5, .semibold)
            h.textAlignment = .right
            h.adjustsFontSizeToFitWidth = true
            h.minimumScaleFactor = 0.65
            h.text = hint
            h.isHidden = false
        } else {
            hintLabel?.isHidden = true
        }
        let hasGuide = !spec.guideFinals.isEmpty || spec.guideInitial != nil
        if hasGuide && guideLabel == nil {
            let g = UILabel()
            g.numberOfLines = 0
            g.textAlignment = .center
            addSubview(g)
            guideLabel = g
        }
        guideLabel?.isHidden = !hasGuide
        switch spec.action {
        case .char where spec.isLetter: label.font = Theme.font(Metrics.letterFont, .regular)
        case .char where ["“", "”", "‘", "’"].contains(spec.label):
            label.font = UIFont(name: "PingFangSC-Medium", size: Metrics.symbolFont) ?? Theme.font(Metrics.symbolFont, .medium)
        case .char where Self.balancedBrackets.contains(spec.label):
            let bracketSize: CGFloat = ["【", "】", "（", "）"].contains(spec.label) ? 20.5 : Metrics.symbolFont
            label.font = UIFont(name: "PingFangSC-Regular", size: bracketSize) ?? Theme.font(bracketSize, .regular)
        case .char where spec.label.count >= 3:
            label.font = Theme.font(18.5, .medium)
        case .char: label.font = Theme.font(Metrics.symbolFont, .medium)
        case .t9(let d):
            // R132: four-letter keys (pqrs / wxyz) one point smaller, so the 3×3 grid reads as even blocks of type
            // rather than two heavier keys (and still clear at the 84 % one-handed width)
            label.font = d == "'"
                ? Theme.font(Metrics.functionFont, Theme.plain ? .medium : .semibold)
                : Theme.font(spec.label.count >= 4 ? 20.5 : 21.5, Theme.plain ? .regular : .medium)
        case .space where spec.label == Self.t9ConfirmSpaceLabel:
            // R132: composing on the 九宫格 the space bar commits the first candidate: 选定 in the key's own ink
            label.font = Theme.font(13.5, .semibold)
        case .space: label.font = spec.isSmartSpace ? Theme.font(13.5, .semibold) : Theme.font(12, .medium)
        default: label.font = Theme.font(Metrics.functionFont, Theme.plain ? .medium : .semibold)
        }
        if spec.action == .emoji && !Theme.plain {
            icon.overrideUserInterfaceStyle = .unspecified
            let night = traitCollection.userInterfaceStyle == .dark
            let imgName = night ? "mosto_night" : "mosto_day"
            if let img = Self.cachedMostoCap(imgName) {
                icon.image = img
            } else if let name = spec.symbol {
                icon.image = Self.cachedSymbol(name)
            }
            icon.isHidden = false
        } else if let name = spec.symbol {
            // Keep face.smiling in its crisp outline variant in dark mode so it harmonizes with shift & delete.
            icon.overrideUserInterfaceStyle = (name == "face.smiling") ? .light : .unspecified
            icon.image = Self.cachedSymbol(name)
            icon.isHidden = false
        } else {
            icon.overrideUserInterfaceStyle = .unspecified
            icon.image = nil
            icon.isHidden = true
        }
        updateColors()
        setNeedsLayout()
        isAccessibilityElement = true
        accessibilityTraits = .keyboardKey
        accessibilityLabel = Self.spokenName(spec)
        accessibilityHint = spec.alt.map { "上滑或长按输入 \($0)" }
    }

    /// What VoiceOver reads for a key (icons have no text of their own).
    private static func spokenName(_ spec: KeySpec) -> String {
        switch spec.action {
        case .char(let s): return s
        case .shift: return "上档"
        case .delete: return "删除"
        case .space: return spec.isSmartSpace ? "空格，\(spec.label)" : "空格"
        case .ret: return spec.label.isEmpty ? "换行" : spec.label
        case .globe: return "下一个键盘"
        case .settings: return "键盘设置"
        case .emoji: return "Mosto 表情，双击颜文字，按住打开设置"
        case .symbolPanel: return "符号"
        case .toggleLanguage: return spec.label == "中" ? "中文，轻点切换到英文" : "英文，轻点切换到中文"
        case .t9(let d): return d == "'" ? "分词" : "\(d)，\(spec.label)"
        case .deleteWord: return "删除词"
        case .clearInput: return "重输"
        case .page(let p):
            switch p {
            case .letters: return "字母"
            case .numbers: return "数字与符号"
            case .symbols: return "更多符号"
            case .numpad: return "数字键盘"
            }
        }
    }

    required init?(coder: NSCoder) { fatalError() }

    private func applyPressState() {
        CATransaction.begin(); CATransaction.setDisableActions(true)
        surfaceLayer.colors = pressed ? pressedColors : restColors
        layer.shadowOpacity = (pressed || Theme.plain) ? 0 : 1
        CATransaction.commit()
        if currentStyle == .function {
            let fg = pressed ? pressedFg : restFg
            label.textColor = fg
            icon.tintColor = fg
        }
    }

    private func updateColors() {
        let t = traitCollection
        lastResolvedStyle = t.userInterfaceStyle
        let softDay = softenedForDarkGlass && t.userInterfaceStyle != .dark
        let softNight = softenedForLightGlass && t.userInterfaceStyle == .dark
        let isPlain = Theme.plain
        let topColor: UIColor, bottomColor: UIColor, downColor: UIColor, under: UIColor, fg: UIColor, downFg: UIColor
        currentStyle = spec.action == .shift && spec.style == .normal ? .normal : spec.style
        switch currentStyle {
        case .normal:
            if softDay {
                topColor = Theme.forcedDayKeyTop; bottomColor = Theme.forcedDayKey
                downColor = Theme.forcedDayKeyPressed; under = Theme.forcedDayKeyLip
            } else if softNight {
                topColor = Theme.forcedNightKeyTop; bottomColor = Theme.forcedNightKey
                downColor = Theme.forcedNightKeyPressed; under = Theme.forcedNightKeyLip
            } else {
                topColor = Theme.keyTop; bottomColor = Theme.key
                downColor = Theme.keyPressed; under = Theme.keyLip
            }
            fg = Theme.keyText; downFg = Theme.keyText
        case .function:
            if isPlain && spec.action == .ret {
                topColor = Theme.plainReturnInactive; bottomColor = Theme.plainReturnInactive
                downColor = Theme.functionPressed; under = .clear
                fg = Theme.plainReturnInactiveText; downFg = Theme.keyText
            } else if softDay {
                topColor = Theme.forcedDayFunctionTop; bottomColor = Theme.forcedDayFunctionKey
                downColor = Theme.forcedDayFunctionPressed; under = Theme.forcedDayFunctionLip
                fg = Theme.functionText; downFg = Theme.keyText
            } else if softNight {
                topColor = Theme.forcedNightFunctionTop; bottomColor = Theme.forcedNightFunctionKey
                downColor = Theme.forcedNightFunctionPressed; under = Theme.forcedNightFunctionLip
                fg = Theme.functionText; downFg = Theme.keyText
            } else {
                topColor = Theme.functionTop; bottomColor = Theme.functionKey
                downColor = Theme.functionPressed; under = Theme.functionLip
                fg = Theme.functionText; downFg = Theme.keyText
            }
        case .accent:
            topColor = Theme.accentTop; bottomColor = Theme.accentKey
            downColor = Theme.accentPressed; under = Theme.accentLip
            fg = Theme.accentText; downFg = Theme.accentText
        }
        let topResolved = topColor.resolvedColor(with: t)
        let bottomResolved = bottomColor.resolvedColor(with: t)
        let downResolved = downColor.resolvedColor(with: t)
        let downWellResolved = isPlain ? downResolved : Theme.mix(downResolved, .black, t.userInterfaceStyle == .dark ? 0.14 : 0.05)
        let topCG = isPlain ? bottomResolved.cgColor : topResolved.cgColor
        let bottomCG = bottomResolved.cgColor
        let downCG = downResolved.cgColor
        restColors = [topCG, bottomCG]
        pressedColors = [downWellResolved.cgColor, downCG]
        restFg = fg.resolvedColor(with: t)
        pressedFg = downFg.resolvedColor(with: t)
        CATransaction.begin(); CATransaction.setDisableActions(true)
        layer.shadowRadius = isPlain ? 0 : Metrics.shadowBlur
        layer.shadowOffset = isPlain ? .zero : CGSize(width: 0, height: Metrics.lip)
        layer.shadowColor = isPlain ? nil : under.resolvedColor(with: t).cgColor
        let smartSpaceRim = spec.action == .space && spec.isSmartSpace && !isPlain
        surfaceLayer.borderWidth = smartSpaceRim ? 1.0 : 0
        surfaceLayer.borderColor = smartSpaceRim
            ? Theme.correctedMark.withAlphaComponent(0.55).resolvedColor(with: t).cgColor
            : nil
        if let dot = statusDot {
            dot.backgroundColor = Theme.correctedMark.resolvedColor(with: t).cgColor
            dot.isHidden = blanked || isPlain || !spec.isSmartSpace
        }
        if let notch = spaceNotch {
            notch.backgroundColor = Theme.spaceNotch.resolvedColor(with: t).cgColor
            notch.isHidden = blanked || isPlain || spec.action != .space || spec.isSmartSpace || bounds.width <= 96
        }
        CATransaction.commit()
        if currentStyle != .function {
            if spec.action == .space && spec.isSmartSpace {
                label.textColor = (isPlain ? Theme.keyText : Theme.correctedMark).resolvedColor(with: t)
            } else {
                let spaceAlpha: CGFloat = UIAccessibility.isDarkerSystemColorsEnabled ? 0.96 : 0.90
                label.textColor = spec.action == .space && spec.label != Self.t9ConfirmSpaceLabel
                    ? Theme.secondaryText.withAlphaComponent(spaceAlpha).resolvedColor(with: t) : restFg
            }
            icon.tintColor = restFg
        }
        if let h = hintLabel, !h.isHidden {
            let baseAlpha: CGFloat = {
                if case .t9 = spec.action { return UIAccessibility.isDarkerSystemColorsEnabled ? 0.78 : 0.58 }
                return UIAccessibility.isDarkerSystemColorsEnabled ? 0.86 : 0.68
            }()
            let color = hintLit ? Theme.correctedMark : Theme.secondaryText.withAlphaComponent(baseAlpha)
            h.textColor = color.resolvedColor(with: t)
        }
        if let g = guideLabel, !g.isHidden {
            let box: CGSize? = bounds.height >= 34 ? CGSize(width: bounds.width - 2, height: bounds.height - bounds.height * 0.40 - 2) : nil
            g.attributedText = guideText(fitting: box)
        }
        applyPressState()
        if bounds.width > 0 && (bounds.size != lastCapSize || lastPlainMode != Theme.plain) { layoutCap() }
    }

    func setHintLit(_ lit: Bool) {
        guard lit != hintLit else { return }
        hintLit = lit
        guard let h = hintLabel, !h.isHidden else { return }
        let baseAlpha: CGFloat = {
            if case .t9 = spec.action { return UIAccessibility.isDarkerSystemColorsEnabled ? 0.78 : 0.58 }
            return UIAccessibility.isDarkerSystemColorsEnabled ? 0.86 : 0.68
        }()
        let color = lit ? Theme.correctedMark : Theme.secondaryText.withAlphaComponent(baseAlpha)
        h.textColor = color.resolvedColor(with: traitCollection)
    }

    var hintTextForTests: String? { (hintLabel?.isHidden == false) ? hintLabel?.text : nil }
    var hintFrameForTests: CGRect { (hintLabel?.isHidden == false) ? (hintLabel?.frame ?? .zero) : .zero }
    var hintLitForTests: Bool { hintLit }
    var hasTopHighlightForTests: Bool { false }
    var borderWidthForTests: CGFloat { surfaceLayer.borderWidth }
    var shadowOpacityForTests: Float { layer.shadowOpacity }
    var shadowRadiusForTests: CGFloat { layer.shadowRadius }
    var cornerRadiusForTests: CGFloat { surfaceLayer.cornerRadius }
    var hasSculptedGradientForTests: Bool { (surfaceLayer.colors?.count ?? 0) == 2 }
    var isFlatSolidSurfaceForTests: Bool {
        guard let cols = surfaceLayer.colors as? [CGColor], cols.count == 2 else { return false }
        return cols[0] == cols[1]
    }
    var labelFontSizeForTests: CGFloat { label.font.pointSize }
    var labelFontNameForTests: String { label.font.fontName }
    var labelMinYForTests: CGFloat { label.frame.minY }
    var guideChordHintForTests: XiaoheScheme.ChordHint? { spec.guideChordHint }
    var guideTextForTests: String? { (guideLabel?.isHidden == false) ? guideLabel?.attributedText?.string : nil }
    var isSmartSpaceShownForTests: Bool { spec.isSmartSpace && !label.isHidden }
    var smartSpaceRimActiveForTests: Bool { spec.isSmartSpace && surfaceLayer.borderWidth >= 0.9 }
    var visibleLabelTextForTests: String? { label.isHidden ? nil : label.text }
    var isSoftenedForDarkGlassForTests: Bool { softenedForDarkGlass }
    var isSoftenedForLightGlassForTests: Bool { softenedForLightGlass }
    var resolvedStyleForTests: UIUserInterfaceStyle { lastResolvedStyle }
    var iconPointSizeForTests: CGFloat {
        if spec.action == .emoji { return Metrics.emojiIconSize }
        return icon.image?.size.height ?? 0
    }

    func refreshAppearance() {
        if spec.action == .emoji && !Theme.plain {
            icon.overrideUserInterfaceStyle = .unspecified
            let night = traitCollection.userInterfaceStyle == .dark
            let imgName = night ? "mosto_night" : "mosto_day"
            if let img = Self.cachedMostoCap(imgName) {
                icon.image = img
            } else if let name = spec.symbol {
                icon.image = Self.cachedSymbol(name)
            }
            icon.isHidden = false
        }
        updateColors()
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil { refreshAppearance() }
    }

    override func traitCollectionDidChange(_ previous: UITraitCollection?) {
        super.traitCollectionDidChange(previous)
        if previous?.userInterfaceStyle != traitCollection.userInterfaceStyle {
            refreshAppearance()
        }
    }

    /// The style changed (Mosto / 简洁): colours, type and the cap's shape follow.
    func themeChanged() {
        hasApplied = false
        lastCapSize = .zero
        apply(spec, borders: borders, force: true)
    }

    private var lastCapSize: CGSize = .zero
    private var lastPlainMode: Bool = false

    private func layoutCap() {
        let f = bounds
        guard f.width > 0, f.height > 0 else { return }
        let cr: CGFloat = Metrics.cornerRadius
        let sizeChanged = f.size != lastCapSize || lastPlainMode != Theme.plain
        CATransaction.begin(); CATransaction.setDisableActions(true)
        if sizeChanged {
            lastCapSize = f.size
            lastPlainMode = Theme.plain
            surfaceLayer.frame = f
            surfaceLayer.cornerRadius = cr
            let shadowRect = CGRect(x: 0.75, y: 0.5, width: max(0, f.width - 1.5), height: max(0, f.height - 0.5))
            layer.shadowPath = UIBezierPath(roundedRect: shadowRect, cornerRadius: max(1, cr - 0.5)).cgPath
        }

        let wantsDot = !Theme.plain && spec.isSmartSpace
        if wantsDot {
            let dot = statusDot ?? {
                let d = CALayer()
                d.cornerRadius = 2.25
                layer.addSublayer(d)
                statusDot = d
                return d
            }()
            dot.frame = CGRect(x: f.width - 9.5, y: 5.5, width: 4.5, height: 4.5)
            dot.backgroundColor = Theme.correctedMark.resolvedColor(with: traitCollection).cgColor
            dot.isHidden = blanked
        } else {
            statusDot?.isHidden = true
        }
        let wantsNotch = spec.action == .space && !spec.isSmartSpace && !Theme.plain && f.width > 96
        if wantsNotch {
            let notch = spaceNotch ?? {
                let n = CALayer()
                n.cornerRadius = 1.0
                layer.addSublayer(n)
                spaceNotch = n
                return n
            }()
            notch.frame = CGRect(x: (f.width - 22) / 2, y: f.height - 6.5, width: 22, height: 2.0)
            notch.backgroundColor = Theme.spaceNotch.resolvedColor(with: traitCollection).cgColor
            notch.isHidden = blanked
        } else {
            spaceNotch?.isHidden = true
        }
        label.isHidden = false
        CATransaction.commit()

        let hasHint = !(hintLabel?.isHidden ?? true)
        let isBracket = Self.balancedBrackets.contains(spec.label)
        let isT9Letters: Bool = { if case .t9(let d) = spec.action, d != "'" { return true }; return false }()
        let o = cjkPunctuationOffset(label.text, fontSize: label.font.pointSize, font: label.font)
        let hintDrop: CGFloat = hasHint ? (isT9Letters ? 1.5 : (spec.label.count >= 3 ? 4.0 : (isBracket ? 3.5 : 1.5))) : 0
        let spaceLift: CGFloat = wantsNotch ? -2.5 : 0
        label.frame = f.insetBy(dx: 2, dy: 0).offsetBy(dx: o.x, dy: o.y + hintDrop + spaceLift)
        icon.frame = f
        // 键位提示: the letter moves up and smaller; the initial and finals sit under it (portrait only).
        let guided = !(spec.guideFinals.isEmpty && spec.guideInitial == nil) && f.height >= 34
        guideLabel?.isHidden = !guided
        if guided {
            let g = guideLabel ?? {
                let l = UILabel()
                l.numberOfLines = 0
                l.textAlignment = .center
                addSubview(l)
                guideLabel = l
                return l
            }()
            let top = f.height * 0.40
            label.font = Theme.font(min(Metrics.letterFont, top * 0.95), .regular)
            label.frame = CGRect(x: f.minX + 2, y: f.minY + 1, width: f.width - 4, height: top)
            g.attributedText = guideText(fitting: CGSize(width: f.width - 2, height: f.height - top - 2))
            g.frame = CGRect(x: f.minX + 1, y: f.minY + top, width: f.width - 2, height: f.height - top - 2)
        } else if spec.isLetter {
            let capH = f.height > 0 ? f.height : 40
            let lf = Theme.font(Metrics.letterFontSize(forCapHeight: capH), .regular)
            if label.font !== lf { label.font = lf }
        }
        if let h = hintLabel, !h.isHidden {
            let compact = f.height < 34
            let ht = h.text ?? ""
            let tinyMark = ["。", "、", "·", ",", "'", "_"].contains(ht)
            let bracketHint = ["【", "】", "「", "」", "『", "』"].contains(ht)
            h.font = Theme.font((compact ? 8.5 : 9.5) + (tinyMark ? 1.0 : 0), .semibold)
            h.textAlignment = bracketHint ? .center : .right
            let hw = min(isBracket || bracketHint ? 14 : 16, max(10, f.width * (isBracket || bracketHint ? 0.32 : 0.36)))
            let hh: CGFloat = compact ? 11 : 13
            let hy: CGFloat = (compact ? 1.5 : 2.5) + (ht == "_" ? 1.5 : 0)
            let ho = bracketHint ? cjkPunctuationOffset(ht, fontSize: h.font.pointSize, font: h.font) : .zero
            h.frame = CGRect(x: f.width - hw - (isBracket || bracketHint ? 3.0 : 3.5) + ho.x, y: hy + ho.y, width: hw, height: hh)
        }
    }

    /// The guide's lines: the initial in the accent colour, then each final; during an odd-beat chord,
    /// only phonetically valid finals illuminate in accent weight while impossible choices gently recede.
    private func guideText(fitting box: CGSize? = nil) -> NSAttributedString {
        let t = traitCollection
        let accentColor = Theme.correctedMark.resolvedColor(with: t)
        let normalColor = Theme.guideText.resolvedColor(with: t)
        let dimmedColor = Theme.guideText.withAlphaComponent(0.24).resolvedColor(with: t)

        struct Segment {
            let text: String
            let color: UIColor
            let bold: Bool
        }
        var lines: [[Segment]] = []
        switch spec.guideChordHint {
        case nil:
            if let i = spec.guideInitial { lines.append([Segment(text: i, color: accentColor, bold: false)]) }
            if spec.guideInitial != nil, spec.guideFinals.count > 1 {
                lines.append([Segment(text: spec.guideFinals.joined(separator: " "), color: normalColor, bold: false)])
            } else {
                for f in spec.guideFinals { lines.append([Segment(text: f, color: normalColor, bold: false)]) }
            }
        case .inactive:
            if let i = spec.guideInitial { lines.append([Segment(text: i, color: dimmedColor, bold: false)]) }
            if spec.guideInitial != nil, spec.guideFinals.count > 1 {
                lines.append([Segment(text: spec.guideFinals.joined(separator: " "), color: dimmedColor, bold: false)])
            } else {
                for f in spec.guideFinals { lines.append([Segment(text: f, color: dimmedColor, bold: false)]) }
            }
        case .match(let matchedIndices, let overrideFinal):
            if let i = spec.guideInitial { lines.append([Segment(text: i, color: dimmedColor, bold: false)]) }
            if let overrideFinal {
                lines.append([Segment(text: overrideFinal, color: accentColor, bold: true)])
            } else if spec.guideInitial != nil, spec.guideFinals.count > 1 {
                var row: [Segment] = []
                for (idx, f) in spec.guideFinals.enumerated() {
                    if idx > 0 { row.append(Segment(text: " ", color: dimmedColor, bold: false)) }
                    let lit = matchedIndices.contains(idx)
                    row.append(Segment(text: f, color: lit ? accentColor : dimmedColor, bold: lit))
                }
                lines.append(row)
            } else {
                for (idx, f) in spec.guideFinals.enumerated() {
                    let lit = matchedIndices.contains(idx)
                    lines.append([Segment(text: f, color: lit ? accentColor : dimmedColor, bold: lit)])
                }
            }
        }
        guard !lines.isEmpty else { return NSAttributedString() }
        let lineStrings = lines.map { $0.map(\.text).joined() }
        let hasBold = lines.contains { $0.contains { $0.bold } }
        var size: CGFloat = 10
        if let box {
            while size > 6.5 {
                let font = Theme.font(size, hasBold ? .bold : .semibold)
                let widest = lineStrings.map { ($0 as NSString).size(withAttributes: [.font: font]).width }.max() ?? 0
                if widest <= box.width && font.lineHeight * CGFloat(lines.count) <= box.height { break }
                size -= 0.5
            }
        }
        let regularFont = Theme.font(size, .semibold)
        let boldFont = Theme.font(size, .bold)
        let para = NSMutableParagraphStyle()
        para.alignment = .center
        para.lineSpacing = lines.count >= 3 ? -1.5 : 0
        para.maximumLineHeight = lines.count >= 3
            ? max(8, (hasBold ? boldFont : regularFont).lineHeight - 1.5)
            : (hasBold ? boldFont : regularFont).lineHeight
        let out = NSMutableAttributedString()
        for (lineIdx, segments) in lines.enumerated() {
            if lineIdx > 0 {
                out.append(NSAttributedString(string: "\n", attributes: [.font: regularFont, .paragraphStyle: para]))
            }
            for seg in segments {
                out.append(NSAttributedString(string: seg.text, attributes: [
                    .font: seg.bold ? boldFont : regularFont,
                    .foregroundColor: seg.color,
                    .paragraphStyle: para,
                ]))
            }
        }
        return out
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        if traitCollection.userInterfaceStyle != lastResolvedStyle {
            refreshAppearance()
        }
        layoutCap()
    }

    var spaceNotchVisibleForTests: Bool {
        !(spaceNotch?.isHidden ?? true)
    }
}

/// Key popup shown above a pressed character key.
/// Optical centring for full-width CJK punctuation using CoreText ink bounds, keeping asymmetric marks visually centered.
func cjkPunctuationOffset(_ text: String?, fontSize: CGFloat, font: UIFont? = nil) -> CGPoint {
    guard let t = text else { return .zero }
    let resolved = font ?? Theme.font(fontSize, .medium)
    let measured = KeyView.opticalOffset(for: t, font: resolved)
    if ["。", "，", "、", "．"].contains(t) {
        let dx = abs(measured.x) > 0.1 ? measured.x : fontSize * 0.22
        let dy = abs(measured.y) > 0.1 ? measured.y : -fontSize * 0.2
        return CGPoint(x: dx, y: dy)
    }
    if abs(measured.x) > 0.1 || abs(measured.y) > 0.1 { return measured }
    // Fallback for symmetric/bracket cases without non-zero CoreText bounds delta
    if ["（", "「", "『", "《", "〈", "【", "〔", "｛"].contains(t) { return CGPoint(x: -fontSize * 0.25, y: 0) }
    if ["）", "」", "』", "》", "〉", "】", "〕", "｝"].contains(t) { return CGPoint(x: fontSize * 0.25, y: 0) }
    return .zero
}

/// Clean, horn-free, neck-free floating key pill shown above a pressed key when slow-tapped, held, or flicked.
final class KeyPreview: UIView {
    let label = UILabel()
    private let surfaceLayer = CAGradientLayer()
    private var lastRadiusBounds: CGRect = .zero
    private var lastStyleSig: (UIUserInterfaceStyle, Bool, Bool)?
    private(set) var isFlicked = false

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        backgroundColor = .clear
        layer.shadowRadius = 5.5
        layer.shadowOffset = CGSize(width: 0, height: 3.0)
        surfaceLayer.masksToBounds = true
        surfaceLayer.cornerRadius = 11
        surfaceLayer.cornerCurve = .continuous
        surfaceLayer.startPoint = CGPoint(x: 0.5, y: 0)
        surfaceLayer.endPoint = CGPoint(x: 0.5, y: 1)
        layer.insertSublayer(surfaceLayer, at: 0)
        label.textAlignment = .center
        label.adjustsFontSizeToFitWidth = true
        label.minimumScaleFactor = 0.5
        addSubview(label)
        refreshStyle()
    }
    required init?(coder: NSCoder) { fatalError() }

    func refreshStyle(force: Bool = true) {
        let t = traitCollection
        let sig = (t.userInterfaceStyle, isFlicked, Theme.plain)
        if !force, let last = lastStyleSig, last == sig { return }
        lastStyleSig = sig
        let bubbleResolved = Theme.bubble.resolvedColor(with: t)
        let fnResolved = Theme.functionKey.resolvedColor(with: t)
        let top = bubbleResolved.cgColor
        let bottom = Theme.plain ? top : Theme.mix(bubbleResolved, fnResolved, 0.22).cgColor
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        surfaceLayer.colors = [top, bottom]
        surfaceLayer.borderWidth = isFlicked ? 1.0 : 0
        surfaceLayer.borderColor = isFlicked ? Theme.correctedMark.resolvedColor(with: t).cgColor : nil
        CATransaction.commit()
        layer.shadowOpacity = t.userInterfaceStyle == .dark ? (Theme.plain ? 0.26 : 0.36) : (Theme.plain ? 0.11 : 0.16)
        layer.shadowColor = (Theme.plain ? UIColor.black : Theme.deepViolet).cgColor
        label.font = Theme.font(28, .medium)
        label.textColor = isFlicked ? Theme.correctedMark : Theme.keyText
    }

    var surfaceBorderWidthForTests: CGFloat { surfaceLayer.borderWidth }

    func setFlicked(_ on: Bool) {
        guard isFlicked != on else { return }
        isFlicked = on
        refreshStyle()
    }

    /// `key`: the key's frame; `limit`: the horizontal room available (container bounds), both in container space.
    func place(over key: CGRect, within limit: CGRect, upwardLift: CGFloat = 0) {
        let capW = max(key.width + 16, 46)
        let availAbove = max(30, key.minY - limit.minY - 4)
        let minCapH: CGFloat = availAbove < 38 ? 30 : 36
        let capH = min(max(minCapH, key.height * 1.04), availAbove)
        var capX = key.midX - capW / 2
        capX = min(max(limit.minX + 2, capX), limit.maxX - capW - 2)
        let top = max(limit.minY + 1, key.minY - capH - 4 - upwardLift)
        frame = CGRect(x: capX, y: top, width: capW, height: capH)
        refreshStyle(force: false)
        if bounds != lastRadiusBounds {
            lastRadiusBounds = bounds
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            surfaceLayer.frame = bounds
            CATransaction.commit()
            layer.shadowPath = UIBezierPath(roundedRect: bounds, cornerRadius: 11).cgPath
        }
        layoutPreviewLabel()
    }

    private func layoutPreviewLabel() {
        let o = cjkPunctuationOffset(label.text, fontSize: label.font.pointSize, font: label.font)
        label.frame = bounds.insetBy(dx: 3, dy: 0).offsetBy(dx: o.x, dy: o.y)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        if bounds != lastRadiusBounds {
            lastRadiusBounds = bounds
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            surfaceLayer.frame = bounds
            CATransaction.commit()
            layer.shadowPath = UIBezierPath(roundedRect: bounds, cornerRadius: 11).cgPath
        }
        layoutPreviewLabel()
    }

    override func traitCollectionDidChange(_ previous: UITraitCollection?) {
        super.traitCollectionDidChange(previous)
        refreshStyle()
    }
}

/// Long-press row of alternates (Gboard style): slide to choose, release to type the highlighted one.
final class AltPopup: UIView {
    private var slots: [UIView] = []
    private var labels: [UILabel] = []
    private let surfaceLayer = CAGradientLayer()
    private let activeIndicator = CALayer()
    private var lastSurfaceBounds: CGRect = .zero
    let cell: CGFloat
    var selected = 0 { didSet { if selected != oldValue { refresh() } } }

    /// `reversed`: near the right edge the row runs leftwards, so the first choice still sits over the key.
    let reversed: Bool

    init(options: [String], cell: CGFloat, height: CGFloat, reversed: Bool = false) {
        self.cell = cell
        self.reversed = reversed
        super.init(frame: CGRect(x: 0, y: 0, width: cell * CGFloat(options.count) + 8, height: height))
        isUserInteractionEnabled = false
        backgroundColor = .clear
        layer.masksToBounds = false
        layer.borderWidth = 0
        layer.shadowRadius = 5.5
        layer.shadowOffset = CGSize(width: 0, height: 3.0)
        surfaceLayer.masksToBounds = true
        surfaceLayer.cornerRadius = 11
        surfaceLayer.cornerCurve = .continuous
        surfaceLayer.startPoint = CGPoint(x: 0.5, y: 0)
        surfaceLayer.endPoint = CGPoint(x: 0.5, y: 1)
        surfaceLayer.frame = bounds
        layer.insertSublayer(surfaceLayer, at: 0)
        lastSurfaceBounds = bounds
        layer.shadowPath = UIBezierPath(roundedRect: bounds, cornerRadius: 11).cgPath

        activeIndicator.cornerRadius = 1
        activeIndicator.zPosition = 5
        layer.addSublayer(activeIndicator)

        let optFont = Theme.font(24, .medium)
        for (i, o) in options.enumerated() {
            let slot = reversed ? options.count - 1 - i : i
            let shift = cjkPunctuationOffset(o, fontSize: 24, font: optFont)
            let box = UIView(frame: CGRect(x: 4 + CGFloat(slot) * cell, y: 4, width: cell, height: height - 8))
            box.layer.cornerRadius = 8
            box.layer.cornerCurve = .continuous
            box.clipsToBounds = true
            let l = UILabel(frame: box.bounds.offsetBy(dx: shift.x, dy: shift.y))
            l.text = o
            l.textAlignment = .center
            l.font = optFont
            l.adjustsFontSizeToFitWidth = true
            l.minimumScaleFactor = 0.5
            box.addSubview(l)
            addSubview(box)
            slots.append(box)
            labels.append(l)
        }
        refresh()
    }
    required init?(coder: NSCoder) { fatalError() }

    override func layoutSubviews() {
        super.layoutSubviews()
        if bounds != lastSurfaceBounds {
            lastSurfaceBounds = bounds
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            surfaceLayer.frame = bounds
            CATransaction.commit()
            layer.shadowPath = UIBezierPath(roundedRect: bounds, cornerRadius: 11).cgPath
        }
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil { refresh() }
    }

    override func traitCollectionDidChange(_ previous: UITraitCollection?) {
        super.traitCollectionDidChange(previous)
        refresh()
    }

    var hasSculptedSurfaceForTests: Bool {
        (surfaceLayer.colors?.count ?? 0) == 2 && surfaceLayer.superlayer === layer && surfaceLayer.masksToBounds
    }
    var borderWidthForTests: CGFloat { layer.borderWidth + surfaceLayer.borderWidth }
    var shadowOpacityForTests: Float { layer.shadowOpacity }
    var selectedSlotCenterOffsetForTests: CGFloat {
        guard slots.indices.contains(selected) else { return 99 }
        let slot = reversed ? slots.count - 1 - selected : selected
        let expectedMidX = 4 + (CGFloat(slot) + 0.5) * cell
        return abs(slots[selected].center.x - expectedMidX)
    }

    func refresh() {
        let t = traitCollection
        let bubbleResolved = Theme.bubble.resolvedColor(with: t)
        let fnResolved = Theme.functionKey.resolvedColor(with: t)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        surfaceLayer.colors = Theme.plain
            ? [bubbleResolved.cgColor, bubbleResolved.cgColor]
            : [bubbleResolved.cgColor, Theme.mix(bubbleResolved, fnResolved, 0.22).cgColor]
        CATransaction.commit()
        layer.shadowOpacity = t.userInterfaceStyle == .dark ? (Theme.plain ? 0.26 : 0.36) : (Theme.plain ? 0.11 : 0.16)
        layer.shadowColor = (Theme.plain ? UIColor.black : Theme.deepViolet).cgColor
        let reduceMotion = UIAccessibility.isReduceMotionEnabled
        let indicatorColor = (Theme.plain ? Theme.selectionText : Theme.correctedMark).resolvedColor(with: t).cgColor

        for (i, box) in slots.enumerated() {
            let l = labels[i]
            let active = i == selected
            box.backgroundColor = active ? Theme.selection : .clear
            l.textColor = active ? Theme.selectionText : Theme.keyText
            if active && !reduceMotion {
                box.transform = CGAffineTransform(translationX: 0, y: -1.5).scaledBy(x: 1.07, y: 1.07)
            } else {
                box.transform = .identity
            }
            if active {
                let indW = min(14, max(8, box.frame.width - 14))
                CATransaction.begin()
                CATransaction.setDisableActions(true)
                activeIndicator.backgroundColor = indicatorColor
                activeIndicator.frame = CGRect(x: box.frame.midX - indW / 2, y: bounds.height - 6.5, width: indW, height: 2)
                CATransaction.commit()
            }
        }
        bringSubviewToFront(slots.indices.contains(selected) ? slots[selected] : self)
    }

    func index(at x: CGFloat) -> Int {
        let slot = max(0, min(labels.count - 1, Int((x - frame.minX - 4) / cell)))
        return reversed ? labels.count - 1 - slot : slot
    }
}

/// Result of moving the host cursor by one step during spacebar trackpad drag.
enum CursorMoveOutcome: Equatable {
    case moved(crossedNewline: Bool)
    case hitStart, hitEnd
    case unavailable
}

/// Draws the keys and handles every touch itself (no UIButton per key), so a key
/// reacts on the first touch event, gaps between keys still hit the nearest key,
/// and fast two-thumb typing rolls over instead of dropping letters.
final class KeyboardView: UIView {
    var onAction: ((KeyAction, Tap?) -> Void)?
    /// Called when a two-finger Shift chord finishes and the held Shift finger lifts.
    var onShiftChordEnded: (() -> Void)?
    /// The space bar drags the cursor one character (+1 right, −1 left). Returns whether it passed a visible
    /// character (and whether it crossed a newline or hit a confirmed start/end boundary).
    var onCursorBegin: (() -> Void)?
    var onCursorMove: ((Int) -> CursorMoveOutcome)?
    var onCursorEnd: (() -> Void)?
    /// Live cursor trackpad telemetry for CandidateBarView HUD: `(active, deltaSteps, endStop, crossedNewline)`.
    var onCursorTelemetry: ((Bool, Int, Int, Bool) -> Void)?
    /// Whether a drag on the space bar may move the cursor now (not while a pinyin is being composed).
    var canMoveCursor: (() -> Bool)?
    /// A finger lands on a key (where, for the haptic).
    var onKeyDown: ((KeyAction, CGPoint) -> Void)?
    /// Something felt that is not a key landing: other characters shown or changed, cursor mode, word deletes.
    var onFeedback: ((FeedbackEvent, CGPoint?) -> Void)?
    /// Whether something is being composed now (a swipe left off delete clears it).
    var isComposing: (() -> Bool)?
    /// Whether idle text before the cursor can be word-deleted by a swipe left off delete.
    var canIdleDeleteWord: (() -> Bool)?
    /// A swipe left off delete is armed (true) or no longer (false): the strip shows what lifting would do.
    var onClearPreview: ((Bool) -> Void)?
    /// Continuous normalized delete-left swipe progress in 0...1 and armed state for the bar's warm filament.
    var onClearProgress: ((CGFloat, Bool) -> Void)?
    /// Continuous held-delete clutch ramp-up (`0...1`) before & during word-level deletion.
    var onDeleteClutchProgress: ((CGFloat, Bool) -> Void)?
    /// Called when a held-delete repeat gesture finishes on finger lift so any deleted words can offer undo.
    var onDeleteRepeatEnded: (() -> Void)?
    /// A swipe left off delete was let go while armed: clear the composition.
    var onClearSwipe: (() -> Void)?
    /// The test bench's stand-in for the version before the swipe existed (the same touches, no swipe to clear).
    var clearSwipeEnabled = true
    weak var inputController: UIInputViewController?

    let spatial: SpatialModel
    private(set) var context: LayoutContext?
    private var rows: [[KeySpec]] = []
    private var keyViews: [KeyView] = []
    var softenedForDarkGlass = false {
        didSet {
            guard softenedForDarkGlass != oldValue else { return }
            keyViews.forEach { $0.softenedForDarkGlass = softenedForDarkGlass }
        }
    }
    var softenedForLightGlass = false {
        didSet {
            guard softenedForLightGlass != oldValue else { return }
            keyViews.forEach { $0.softenedForLightGlass = softenedForLightGlass }
        }
    }
    var softenedForDarkGlassForTests: Bool { softenedForDarkGlass }
    var softenedForLightGlassForTests: Bool { softenedForLightGlass }
    var maxKeycapHeightForTests: CGFloat { keyViews.map(\.frame.height).max() ?? 0 }
    /// The style changed: every key redraws in it.
    func themeChanged() {
        keyViews.forEach { $0.themeChanged() }
        previewPool.forEach { $0.refreshStyle() }
        for tr in tracked.values { tr.preview?.refreshStyle() }
        updateTrackpadRulerColors()
        setNeedsLayout()
    }
    private var hitRects: [CGRect] = []
    private var globeButton: UIButton?
    private var previewPool: [KeyPreview] = []
    private let trackpadRuler = CALayer()
    private let trackpadAxis = CALayer()
    private let trackpadTicks = CAShapeLayer()
    private let trackpadReticle = CALayer()
    private let trackpadPip = CALayer()
    private let trackpadBadge = UILabel()
    private var trackpadRulerOffset: CGFloat = 0
    private var trackpadEndStop = 0
    private var trackpadRawOverdrag: CGFloat = 0
    private var trackpadStepsDelta = 0
    private var trackpadJustCrossedNewline = false
    private var trackpadBadgeLastText = ""
    private var trackpadBadgeLastStop = 0
    private struct CursorTelemetryState: Equatable {
        let active: Bool
        let delta: Int
        let endStop: Int
        let crossedNewline: Bool
    }
    private var lastEmittedCursorTelemetry: CursorTelemetryState?

    private func emitCursorTelemetry(active: Bool) {
        let state = CursorTelemetryState(
            active: active,
            delta: active ? trackpadStepsDelta : 0,
            endStop: active ? trackpadEndStop : 0,
            crossedNewline: active ? trackpadJustCrossedNewline : false
        )
        guard state != lastEmittedCursorTelemetry else { return }
        lastEmittedCursorTelemetry = state
        onCursorTelemetry?(state.active, state.delta, state.endStop, state.crossedNewline)
    }
    private var lastTrackpadSize: CGSize = .zero
    var trackpadRulerVisibleForTests: Bool { !trackpadRuler.isHidden }
    var trackpadRulerAboveKeysForTests: Bool {
        guard let subs = layer.sublayers, let rIdx = subs.firstIndex(of: trackpadRuler) else { return false }
        let maxKeyIdx = keyViews.compactMap { subs.firstIndex(of: $0.layer) }.max() ?? -1
        return rIdx > maxKeyIdx
    }
    var blankedKeyMinAlphaForTests: CGFloat {
        keyViews.filter { $0.blanked }.map(\.alpha).min() ?? 1.0
    }
    var trackpadRulerOffsetForTests: CGFloat { trackpadRulerOffset }
    var trackpadEndStopForTests: Int { trackpadEndStop }
    var trackpadOverdragForTests: CGFloat { trackpadRubberBandOffset }
    var trackpadBadgeTextForTests: String? { trackpadBadge.isHidden ? nil : trackpadBadge.text }
    private var lastCharDownTime: CFTimeInterval = -1
    static let rapidPreviewThreshold: CFTimeInterval = 0.13
    var adaptivePreviewEnabled = true
    private(set) var lastPreviewShownForTests = false

    private final class Tracked {
        var keyIndex: Int
        var start: CGPoint
        var location: CGPoint
        var altShown = false
        var altOptions: [String] = []
        var altPopup: AltPopup?
        var altAnchorX: CGFloat = 0
        var longPressTimer: KeyTimer?
        var repeatTimer: KeyTimer?
        var dragAccum: CGFloat = 0
        var dragging = false
        /// The ticks of a cursor drag (rounds/R4.md): by the finger's distance, not by the characters.
        var rhythm = CursorRhythm()
        var lastMove: CFTimeInterval
        let began: CFTimeInterval
        var repeatCount = 0
        var deleteRepeating = false
        var preview: KeyPreview?
        /// Finished (emitted or abandoned): never finished again.
        var finished = false
        /// Typed the moment the finger landed (keys with no long-press choices): nothing more to type on release.
        var typedOnDown = false
        /// On delete, while something is being composed: the swipe left that clears it (rounds/R3.md).
        var clearSwipe: ClearSwipe?
        /// Upward flick off a key (e.g. `，` -> `。` or T9 `2`–`9` -> digits) without waiting for long-press.
        var flickedAlt: String?
        /// Spring-loaded Shift glide / two-finger Shift chord tracking.
        var shiftOriginIndex: Int?
        var shiftGlided = false
        var shiftEverGlided = false
        var shiftChordUsed = false
        /// Spring-loaded 123 / #+= page glide / two-finger page chord tracking.
        var pageGlideReturn: KeyboardPage?
        var pageGlideVisitedChar = false
        var pageGlideChordUsed = false
        var pageGlideBlocked = false
        init(keyIndex: Int, start: CGPoint, time: CFTimeInterval) {
            self.keyIndex = keyIndex; self.start = start; self.location = start; self.began = time; self.lastMove = time
        }
    }
    /// A finger on the keys: a real touch, or one the test bench feeds.
    private enum TouchKey: Hashable { case touch(ObjectIdentifier), sample(Int) }
    private var tracked: [TouchKey: Tracked] = [:]
    private var touchOrder: [TouchKey] = []
    /// Touch ID currently switching pages via spring-loaded glide (preserved across `rebuild()`).
    private var activePageGlideID: TouchKey?

    /// True while a finger is holding Shift down without having glided onto a character key.
    var isShiftChordHeld: Bool {
        tracked.values.contains { !$0.finished && $0.shiftOriginIndex != nil && !$0.shiftGlided }
    }
    /// True while a held-delete repeat gesture is actively firing.
    var isDeleteRepeating: Bool {
        tracked.values.contains { !$0.finished && $0.deleteRepeating }
    }

    init(spatial: SpatialModel) {
        self.spatial = spatial
        super.init(frame: .zero)
        isMultipleTouchEnabled = true
        clipsToBounds = false
        backgroundColor = .clear   // root provides single uniform hit-test backing (avoids stacked translucent band)

        trackpadRuler.masksToBounds = true
        trackpadRuler.isHidden = true
        trackpadRuler.zPosition = 30
        trackpadTicks.fillColor = nil
        trackpadTicks.lineCap = .round
        trackpadReticle.cornerRadius = 1.0
        trackpadPip.cornerRadius = 2.5
        trackpadRuler.addSublayer(trackpadAxis)
        trackpadRuler.addSublayer(trackpadTicks)
        trackpadRuler.addSublayer(trackpadReticle)
        trackpadRuler.addSublayer(trackpadPip)
        layer.addSublayer(trackpadRuler)

        trackpadBadge.font = Theme.font(10.5, .semibold)
        trackpadBadge.textAlignment = .center
        trackpadBadge.layer.cornerRadius = 8.5
        trackpadBadge.layer.cornerCurve = .continuous
        trackpadBadge.layer.borderWidth = 0.5
        trackpadBadge.layer.zPosition = 31
        trackpadBadge.clipsToBounds = true
        trackpadBadge.isUserInteractionEnabled = false
        trackpadBadge.isAccessibilityElement = false
        trackpadBadge.isHidden = true
        addSubview(trackpadBadge)
        if #available(iOS 17.0, *) {
            registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (kb: KeyboardView, _) in
                kb.refreshAppearance()
            }
        }
        updateTrackpadRulerColors()
    }

    required init?(coder: NSCoder) { fatalError() }

    func refreshAppearance() {
        if #available(iOS 17.0, *) {
            keyViews.forEach { $0.updateTraitsIfNeeded() }
        }
        keyViews.forEach { $0.refreshAppearance() }
        previewPool.forEach { $0.refreshStyle() }
        for tr in tracked.values { tr.preview?.refreshStyle() }
        updateTrackpadRulerColors()
    }

    override func traitCollectionDidChange(_ previous: UITraitCollection?) {
        super.traitCollectionDidChange(previous)
        if previous?.userInterfaceStyle != traitCollection.userInterfaceStyle {
            refreshAppearance()
        }
    }

    private var trackpadRubberBandOffset: CGFloat {
        guard trackpadEndStop != 0 else { return 0 }
        let limit: CGFloat = 10
        let mag = abs(trackpadRawOverdrag)
        let damped = limit * (1 - exp(-mag / 22))
        return trackpadRawOverdrag >= 0 ? damped : -damped
    }

    private func updateTrackpadRulerColors() {
        let t = traitCollection
        let clamped = trackpadEndStop != 0
        let stopColor = Theme.plain ? Theme.correctedMark : Theme.dyn(Theme.gold, Theme.goldGlow)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        trackpadAxis.backgroundColor = Theme.separator.resolvedColor(with: t).withAlphaComponent(0.55).cgColor
        trackpadTicks.strokeColor = Theme.secondaryText.resolvedColor(with: t).withAlphaComponent(0.38).cgColor
        trackpadReticle.backgroundColor = (clamped ? stopColor : Theme.correctedMark).resolvedColor(with: t).cgColor
        trackpadPip.backgroundColor = (clamped ? stopColor : Theme.statusLedActive).resolvedColor(with: t).cgColor
        trackpadBadge.backgroundColor = (clamped ? Theme.correctedTint : Theme.key.withAlphaComponent(0.92)).resolvedColor(with: t)
        trackpadBadge.textColor = (clamped ? stopColor : Theme.keyText).resolvedColor(with: t)
        trackpadBadge.layer.borderColor = (clamped ? stopColor.withAlphaComponent(0.45) : Theme.keyBorder).resolvedColor(with: t).cgColor
        CATransaction.commit()
    }

    private func layoutTrackpadRuler(rowH: CGFloat) {
        let trackH: CGFloat = 40
        let topAreaH = max(0, bounds.height - topReach - rowH)
        let rFrame = CGRect(x: 14, y: topReach + floor((topAreaH - trackH) / 2), width: max(0, bounds.width - 28), height: trackH)
        let baseY = floor(trackH * 0.56)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        trackpadRuler.frame = rFrame
        trackpadAxis.frame = CGRect(x: 0, y: baseY, width: rFrame.width, height: 0.5)
        let reticleW: CGFloat = trackpadEndStop != 0 ? 2.5 : 2
        trackpadReticle.frame = CGRect(x: floor(rFrame.width / 2 - reticleW / 2), y: baseY - 13, width: reticleW, height: 24)
        let pipShift = CGFloat(trackpadEndStop) * 3.5
        trackpadPip.frame = CGRect(x: floor(rFrame.width / 2 - 2.5 + pipShift), y: baseY - 20, width: 5, height: 5)
        if rFrame.size != lastTrackpadSize && rFrame.width > 20 {
            lastTrackpadSize = rFrame.size
            let path = UIBezierPath()
            let halfCount = Int(ceil((rFrame.width * 0.5 + 90) / 9.0))
            let midX = floor(rFrame.width * 0.5)
            for idx in -halfCount...halfCount {
                let x = midX + CGFloat(idx) * 9
                let major = idx % 5 == 0
                path.move(to: CGPoint(x: x, y: baseY - (major ? 9 : 4)))
                path.addLine(to: CGPoint(x: x, y: baseY + (major ? 7 : 4)))
            }
            trackpadTicks.path = path.cgPath
            trackpadTicks.lineWidth = 1.2
            trackpadTicks.frame = trackpadRuler.bounds
        }
        CATransaction.commit()
        layoutTrackpadBadge()
    }

    private func layoutTrackpadBadge() {
        guard !trackpadRuler.isHidden else {
            trackpadBadge.isHidden = true
            return
        }
        let text: String
        if trackpadEndStop < 0 {
            text = "文首"
        } else if trackpadEndStop > 0 {
            text = "文末"
        } else if trackpadStepsDelta < 0 {
            text = trackpadJustCrossedNewline ? "↵ ← \(-trackpadStepsDelta)" : "← \(-trackpadStepsDelta)"
        } else if trackpadStepsDelta > 0 {
            text = trackpadJustCrossedNewline ? "→ \(trackpadStepsDelta) ↵" : "→ \(trackpadStepsDelta)"
        } else {
            trackpadBadge.isHidden = true
            return
        }
        trackpadBadge.isHidden = false
        if text != trackpadBadgeLastText || trackpadBadge.bounds.height == 0 {
            trackpadBadgeLastText = text
            trackpadBadge.text = text
            let size = (text as NSString).size(withAttributes: [.font: trackpadBadge.font ?? Theme.font(10.5, .semibold)])
            let w = max(36, ceil(size.width) + 14)
            let h: CGFloat = 17
            let y = max(topReach + 4, trackpadRuler.frame.minY - h - 4)
            trackpadBadge.frame = CGRect(x: floor((bounds.width - w) / 2), y: y, width: w, height: h)
        }
        if trackpadEndStop != trackpadBadgeLastStop {
            trackpadBadgeLastStop = trackpadEndStop
            updateTrackpadRulerColors()
        }
    }

    private func advanceTrackpadRuler(dx: CGFloat) {
        if trackpadEndStop == 0 {
            trackpadRulerOffset = (trackpadRulerOffset + dx).truncatingRemainder(dividingBy: 45)
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        trackpadTicks.transform = CATransform3DMakeTranslation(trackpadRulerOffset + trackpadRubberBandOffset, 0, 0)
        if trackpadEndStop != trackpadBadgeLastStop {
            let reticleW: CGFloat = trackpadEndStop != 0 ? 2.5 : 2
            let baseY = floor(trackpadRuler.bounds.height * 0.56)
            let midX = trackpadRuler.bounds.width / 2
            trackpadReticle.frame = CGRect(x: floor(midX - reticleW / 2), y: baseY - 13, width: reticleW, height: 24)
            let pipShift = CGFloat(trackpadEndStop) * 3.5
            trackpadPip.frame = CGRect(x: floor(midX - 2.5 + pipShift), y: baseY - 20, width: 5, height: 5)
        }
        CATransaction.commit()
        layoutTrackpadBadge()
    }

    /// Extra height at the top (overlapping the bottom of the candidate strip) that still belongs to the top
    /// row: a fast finger landing a little high types the key instead of hitting the strip and getting lost.
    var topReach: CGFloat = 0 { didSet { setNeedsLayout() } }

    /// Touch accounting for this session, shown in settings (诊断) to find where keystrokes go missing.
    struct Stats { var began = 0, emitted = 0, cancelKept = 0, dropped = 0 }
    private(set) var stats = Stats()

    func configure(_ ctx: LayoutContext) {
        let newRows = Layouts.rows(ctx)
        // a held key that rolls over is emitted while the keys it belongs to are still the ones laid out (emitting
        // it can lay the view out again; with the new rows and the old key views that read past the end)
        if !(newRows.count == rows.count && zip(newRows, rows).allSatisfy({ $0.count == $1.count })) { flushHeldKeys() }
        let sameShape = newRows.count == rows.count && zip(newRows, rows).allSatisfy { a, b in
            a.count == b.count && zip(a, b).allSatisfy { $0.width == $1.width && ($0.action == .globe) == ($1.action == .globe) }
        }
        context = ctx
        rows = newRows
        if sameShape && keyViews.count == newRows.reduce(0, { $0 + $1.count }) {
            // Labels / in-place actions (shift, return title, T9 composing 分词/重输): update in place so in-flight touches survive.
            for (kv, spec) in zip(keyViews, newRows.flatMap { $0 }) { kv.apply(spec, borders: ctx.keyBorders) }
            setNeedsLayout()
        } else {
            rebuild()
        }
    }

    private func rebuild() {
        // a key that changes the layout (123, 中/英, 符号) was released while another finger still held a key:
        // that keystroke counts — emit it before the keys are rebuilt, rather than dropping it
        flushHeldKeys()
        let preservedIDs = Set(tracked.compactMap { id, tr in
            (!tr.finished && (id == activePageGlideID || tr.pageGlideReturn != nil)) ? id : nil
        })
        cancelTouches(except: preservedIDs)
        keyViews.forEach { $0.removeFromSuperview() }
        globeButton?.removeFromSuperview()
        globeButton = nil
        let borders = context?.keyBorders ?? false
        keyViews = rows.flatMap { $0 }.map { KeyView(spec: $0, borders: borders) }
        for kv in keyViews {
            kv.softenedForDarkGlass = softenedForDarkGlass
            kv.softenedForLightGlass = softenedForLightGlass
        }
        keyViews.forEach { addSubview($0) }
        if let idx = keyViews.firstIndex(where: { $0.spec.action == .globe }), let ic = inputController {
            // The system input-mode menu needs a real UIControl wired to handleInputModeList.
            let b = UIButton(type: .custom)
            b.addTarget(ic, action: #selector(UIInputViewController.handleInputModeList(from:with:)), for: .allTouchEvents)
            b.tag = idx
            addSubview(b)
            globeButton = b
        }
        setNeedsLayout()
        if !preservedIDs.isEmpty {
            layoutIfNeeded()
            for id in preservedIDs {
                guard let tr = tracked[id], let newIdx = keyIndex(at: tr.location), newIdx < keyViews.count else { continue }
                tr.keyIndex = newIdx
                if case .page = keyViews[newIdx].spec.action {
                    keyViews[newIdx].pressed = true
                }
            }
        }
    }

    private var isGridPad: Bool {
        (context?.page == .numpad) || (context?.page == .letters && context?.pinyinGrid == true && context?.chinese == true)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard !rows.isEmpty, bounds.width > 0, keyViews.count == rows.reduce(0, { $0 + $1.count }) else { return }
        let gridPad = isGridPad
        let availH = max(0, bounds.height - topReach)
        let rawRowH = availH / CGFloat(rows.count)
        let rowH = min(68, rawRowH)
        let baseTop = topReach + max(0, availH - rowH * CGFloat(rows.count))
        let sideInset: CGFloat = bounds.width > 500 ? Metrics.sideInsetLandscape : Metrics.sideInset
        let fullW = max(1, bounds.width - sideInset * 2)
        let activeOneHanded = bounds.width <= 500 ? oneHandedMode : 0
        let contentW = activeOneHanded == 0 ? fullW : (fullW * 0.84)
        let contentOriginX: CGFloat = activeOneHanded == 2 ? (bounds.width - sideInset - contentW) : sideInset
        let unit = contentW / 10
        let gapX: CGFloat = Metrics.gapX
        let gapY: CGFloat = gridPad
            ? (bounds.width > 500 ? 4.0 : 5.5)
            : (rowH <= 60 ? min(12, max(8, (rowH * 0.20).rounded())) : min(14, max(12, (rowH * 0.22).rounded())))
        hitRects = []
        var i = 0
        var spatialKeys: [SpatialModel.Key] = []
        let px = max(1.0, traitCollection.displayScale > 0 ? traitCollection.displayScale : UIScreen.main.scale)
        func snap(_ v: CGFloat) -> CGFloat { (v * px).rounded() / px }
        for (r, row) in rows.enumerated() {
            let fixed = row.reduce(CGFloat(0)) { $0 + $1.width }
            let flexCount = CGFloat(row.filter { $0.width == 0 }.count)
            let flexW = flexCount > 0 ? max(1, (10 - fixed) / flexCount) : 0
            let total = fixed + flexW * flexCount
            var x = (10 - total) / 2
            for (j, spec) in row.enumerated() {
                let w = spec.width == 0 ? flexW : spec.width
                let originX = contentOriginX + x * unit
                let y = baseTop + CGFloat(r) * rowH
                let x0 = snap(originX + gapX / 2)
                let x1 = snap(originX + w * unit - gapX / 2)
                let y0 = snap(y + gapY / 2)
                let capH = max(1, min(rowH - gapY, snap(rowH - gapY)))
                let frame = CGRect(x: x0, y: y0, width: max(1, x1 - x0), height: capH)
                keyViews[i].frame = frame
                var hit = CGRect(x: originX, y: y, width: w * unit, height: rowH)
                if r == 0 { hit = CGRect(x: hit.minX, y: 0, width: hit.width, height: baseTop + rowH) }
                if j == 0, activeOneHanded != 2 { hit = CGRect(x: 0, y: hit.minY, width: hit.maxX, height: hit.height) }
                if j == row.count - 1, activeOneHanded != 1 { hit.size.width = bounds.width - hit.minX }
                hitRects.append(hit)
                if spec.isLetter, case .char(let s) = spec.action, let c = s.first {
                    spatialKeys.append(.init(char: c, cx: Double(frame.midX), cy: Double(frame.midY)))
                }
                if let g = globeButton, g.tag == i { g.frame = frame }
                x += w
                i += 1
            }
        }
        if spatialKeys.count == 26 {
            spatial.update(keys: spatialKeys, keyWidth: Double(unit), keyHeight: Double(rowH))
        }
        // the 九宫格 syllable column follows the keys it covers (rotation lays them out anew)
        if let o = overlay, !o.isHidden, let f = keypadSideColumn() { o.frame = f }
        if activeOneHanded != 0 {
            let gutterX: CGFloat = activeOneHanded == 1 ? (contentOriginX + contentW + 2) : sideInset
            let gutterW = max(34, fullW - contentW - 4)
            oneHandedDock.isHidden = false
            oneHandedDock.frame = CGRect(x: gutterX, y: baseTop, width: gutterW, height: rowH * CGFloat(rows.count))
            let tint = Theme.secondaryText
            if let expand = oneHandedDock.viewWithTag(9101) as? UIButton {
                expand.tintColor = tint
                expand.frame = CGRect(x: 0, y: oneHandedDock.bounds.height * 0.22, width: gutterW, height: 44)
            }
            if let flip = oneHandedDock.viewWithTag(9102) as? UIButton {
                flip.tintColor = tint
                let sym = activeOneHanded == 1 ? "chevron.right" : "chevron.left"
                flip.setImage(UIImage(systemName: sym, withConfiguration: UIImage.SymbolConfiguration(pointSize: 17, weight: .medium)), for: .normal)
                flip.frame = CGRect(x: 0, y: oneHandedDock.bounds.height * 0.56, width: gutterW, height: 44)
            }
            bringSubviewToFront(oneHandedDock)
        } else if oneHandedMode == 0 || bounds.width > 500 {
            if let dock = subviews.first(where: { $0.viewWithTag(9101) != nil }) {
                dock.isHidden = true
            }
        }
        layoutTrackpadRuler(rowH: rowH)
    }

    // MARK: - Hit testing

    private func keyIndex(at p: CGPoint) -> Int? {
        // keys hidden under the syllable column type nothing, however close the touch lands
        func usable(_ i: Int) -> Bool { i >= keyViews.count || !keyViews[i].isHidden }
        if let i = hitRects.indices.first(where: { hitRects[$0].contains(p) }) { return usable(i) ? i : nil }
        // Outside every row band (e.g. dragged off the edge): nearest key.
        var best: Int?
        var bestD = CGFloat.infinity
        for (i, r) in hitRects.enumerated() where usable(i) {
            let dx = max(r.minX - p.x, 0, p.x - r.maxX), dy = max(r.minY - p.y, 0, p.y - r.maxY)
            let d = dx * dx + dy * dy
            if d < bestD { bestD = d; best = i }
        }
        return best
    }

    /// A view laid over some keys that takes its own touches (the 九宫格 syllable column).
    var overlay: UIView?
    /// Portrait one-handed mode: 0 full-width, 1 left-aligned, 2 right-aligned (narrowed 16% with spatial recalibration).
    var oneHandedMode: Int = 0 {
        didSet {
            if oneHandedMode != oldValue { setNeedsLayout() }
        }
    }
    /// Active horizontal content band `(originX, width)` in local bounds (matches narrowed 84% portrait one-handed deck).
    func activeContentSpan(forWidth w: CGFloat) -> (originX: CGFloat, width: CGFloat) {
        let sideInset: CGFloat = w > 500 ? Metrics.sideInsetLandscape : Metrics.sideInset
        let fullW = max(1, w - sideInset * 2)
        let activeOneHanded = w <= 500 ? oneHandedMode : 0
        guard activeOneHanded != 0 else { return (0, w) }
        let contentW = fullW * 0.84
        let originX: CGFloat = activeOneHanded == 2 ? (w - sideInset - contentW) : sideInset
        return (originX, contentW)
    }
    var onOneHandedModeChange: ((Int) -> Void)?
    private lazy var oneHandedDock: UIView = {
        let v = UIView()
        v.backgroundColor = .clear
        v.isHidden = true
        let expand = UIButton(type: .system)
        expand.setImage(UIImage(systemName: "arrow.left.and.right", withConfiguration: UIImage.SymbolConfiguration(pointSize: 17, weight: .medium)), for: .normal)
        expand.accessibilityLabel = "恢复全宽键盘"
        expand.addTarget(self, action: #selector(oneHandedExpandTapped), for: .touchUpInside)
        let flip = UIButton(type: .system)
        flip.setImage(UIImage(systemName: "chevron.right", withConfiguration: UIImage.SymbolConfiguration(pointSize: 17, weight: .medium)), for: .normal)
        flip.accessibilityLabel = "切换单手方向"
        flip.addTarget(self, action: #selector(oneHandedFlipTapped), for: .touchUpInside)
        expand.tag = 9101
        flip.tag = 9102
        v.addSubview(expand)
        v.addSubview(flip)
        addSubview(v)
        return v
    }()
    @objc private func oneHandedExpandTapped() { onOneHandedModeChange?(0) }
    @objc private func oneHandedFlipTapped() { onOneHandedModeChange?(oneHandedMode == 1 ? 2 : 1) }

    /// The 九宫格 keypad's left column (the punctuation keys of its first three rows), in this view's coordinates.
    func keypadSideColumn() -> CGRect? {
        guard context?.pinyinGrid == true, context?.chinese == true, context?.page == .letters, rows.count >= 3 else { return nil }
        var idx = 0, rect = CGRect.null
        for r in 0..<3 {
            if idx < keyViews.count { rect = rect.union(keyViews[idx].frame) }
            idx += rows[r].count
        }
        return rect.isNull ? nil : rect
    }

    /// Hide the keypad's ， 。 ？ while the syllable column covers them (so they never show through it).
    func setSideColumnHidden(_ hidden: Bool) {
        guard context?.pinyinGrid == true, rows.count >= 3 else { return }
        var idx = 0
        for r in 0..<3 {
            if idx < keyViews.count { keyViews[idx].isHidden = hidden }
            idx += rows[r].count
        }
    }

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        if let dock = subviews.first(where: { $0.viewWithTag(9101) != nil }), !dock.isHidden, dock.frame.contains(point) {
            return dock.hitTest(convert(point, to: dock), with: event)
        }
        if let o = overlay, !o.isHidden, o.frame.contains(point) {
            return o.hitTest(convert(point, to: o), with: event)
        }
        if let g = globeButton, g.frame.contains(point) { return g }
        guard bounds.contains(point) else { return nil }
        // Mosto sits in the strip right above q: the band over the top row gives way to him where he stands, so a
        // tap or double tap on him never types a q
        if point.y < topReach, let r = reservedTop?(), r.contains(point) { return nil }
        // The band above the top row overlaps the bottom of the candidate strip. Its lower 8 pt always types; the
        // rest types while the user is typing (a key went down in the last 0.25 s — a fast finger landing high) or
        // when the strip has nothing to tap; otherwise the touch goes to the candidate under it.
        if point.y < topReach - 8, CACurrentMediaTime() - lastKeyDown > 0.25, !(stripIsEmpty?() ?? true) { return nil }
        return self
    }

    /// When the last key went down (see hitTest).
    private var lastKeyDown: CFTimeInterval = 0
    /// Whether the candidate strip above has nothing to tap.
    var stripIsEmpty: (() -> Bool)?
    /// Part of the band above the top row that belongs to the strip (Mosto, when he is there), in this view's space.
    var reservedTop: (() -> CGRect?)?

    // MARK: - Touches

    // UIKit's touches only read where and when; everything else is in began / moved / ended / cancelled below,
    // which the test bench drives with recorded samples (feedForTests) — the same code either way.

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        for t in touches { began(.touch(ObjectIdentifier(t)), at: t.location(in: self), time: CACurrentMediaTime()) }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        for t in touches { moved(.touch(ObjectIdentifier(t)), at: t.location(in: self), time: CACurrentMediaTime()) }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        // in the order the keys went down (a Set has none): two keys lifted together come out as typed
        let ordered = touches.sorted { a, b in
            (touchOrder.firstIndex(of: .touch(ObjectIdentifier(a))) ?? .max) < (touchOrder.firstIndex(of: .touch(ObjectIdentifier(b))) ?? .max)
        }
        for t in ordered { ended(.touch(ObjectIdentifier(t)), at: t.location(in: self), time: CACurrentMediaTime()) }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        for t in touches { cancelled(.touch(ObjectIdentifier(t)), at: t.location(in: self), time: CACurrentMediaTime()) }
    }

    private func began(_ id: TouchKey, at p: CGPoint, time: CFTimeInterval) {
        // Roll-over: a new finger finalises any key still held down that types (characters, 九宫格 keys, a space
        // tap, return), so fast two-thumb typing keeps the order the keys went down in.
        flushHeldKeys()
        if hitRects.count != keyViews.count { layoutIfNeeded() }
        guard let idx = keyIndex(at: p), idx < keyViews.count else { return }

        let tr = Tracked(keyIndex: idx, start: p, time: time)
        stats.began += 1
        tracked[id] = tr
        touchOrder.append(id)
        let kv = keyViews[idx]
        kv.pressed = true
        lastKeyDown = time
        onKeyDown?(kv.spec.action, p)
        // Mark any held modifier/page key as having participated in a two-finger chord when another key is tapped.
        switch kv.spec.action {
        case .char, .space, .t9, .delete:
            for (otherID, otherTr) in tracked where otherID != id && !otherTr.finished {
                if otherTr.shiftOriginIndex != nil && !otherTr.shiftGlided {
                    otherTr.shiftChordUsed = true
                }
                if otherTr.pageGlideReturn != nil && !otherTr.pageGlideVisitedChar {
                    otherTr.pageGlideChordUsed = true
                }
            }
        default:
            break
        }
        let immediateLetterWhileComposing = kv.spec.isLetter && (isComposing?() ?? false) && !tr.shiftGlided && tr.pageGlideReturn == nil
        switch kv.spec.action {
        case .char(let s) where kv.spec.alt == nil || immediateLetterWhileComposing:
            // Velocity-adaptive zero-ghost feedback: suppress occluding popup during rapid burst typing (<130ms).
            // While actively composing Pinyin, top-row letter keys (even with topRowDigits `1..0` hints) emit immediately on touch-down (0ms).
            let rapid = adaptivePreviewEnabled && lastCharDownTime > 0 && (time - lastCharDownTime) < Self.rapidPreviewThreshold
            lastCharDownTime = time
            if !rapid {
                showPreview(tr, text: kv.spec.label)
                lastPreviewShownForTests = (tr.preview != nil && tr.preview?.isHidden == false)
            } else {
                lastPreviewShownForTests = false
            }
            tr.typedOnDown = true
            stats.emitted += 1
            if kv.spec.isLetter, let c = s.first {
                onAction?(.char(s), spatial.tap(x: Double(p.x), y: Double(p.y), hitKey: c))
            } else {
                onAction?(.char(s), nil)
            }
        case .t9(let d):
            if d == "'" || kv.spec.alt == nil {
                tr.typedOnDown = true
                stats.emitted += 1
                onAction?(kv.spec.action, nil)
            } else {
                // R132 (iOS native 九宫格): a plain press shows the key going down only — no bubble with its 3–4
                // letters over the strip. A light pop appears only for the flicked digit or the long-press row.
                lastCharDownTime = time
                lastPreviewShownForTests = false
                tr.longPressTimer = schedule(after: 0.38, from: time) { [weak self, weak tr] _ in
                    guard let self, let tr else { return }
                    self.showAlt(tr)
                }
            }
        case .char:
            // Preserve rapid burst (<130ms) popup suppression even when topRowDigits adds alt hints to q–p.
            let rapid = adaptivePreviewEnabled && lastCharDownTime > 0 && (time - lastCharDownTime) < Self.rapidPreviewThreshold
            lastCharDownTime = time
            if !rapid {
                showPreview(tr, text: kv.spec.label)
                lastPreviewShownForTests = (tr.preview != nil && tr.preview?.isHidden == false)
            } else {
                lastPreviewShownForTests = false
            }
            tr.longPressTimer = schedule(after: 0.38, from: time) { [weak self, weak tr] _ in
                guard let self, let tr else { return }
                self.showAlt(tr)
            }
        case .delete:
            // a swipe left from here clears the active composition, or deletes a word when idle with text before cursor
            let composing = clearSwipeEnabled && (isComposing?() ?? false)
            let idleDeletable = clearSwipeEnabled && !composing && (canIdleDeleteWord?() ?? false)
            onAction?(.delete, nil)
            if composing || idleDeletable { tr.clearSwipe = ClearSwipe(start: p, keyLeft: kv.frame.minX, time: time) }
            // a second finger on a delete already held deletes once; one repeat at a time
            if tracked.values.contains(where: { $0 !== tr && $0.keyIndex == idx && !$0.finished }) { break }
            tr.repeatTimer = schedule(after: 0.42, from: time) { [weak self, weak tr] _ in
                guard let self, let tr else { return }
                self.startDeleteRepeat(tr)
            }
        case .shift:
            tr.shiftOriginIndex = idx
            onAction?(.shift, nil)
        case .page(let target) where target != .letters:
            tr.pageGlideReturn = context?.page ?? .letters
            activePageGlideID = id
            onAction?(.page(target), nil)
            activePageGlideID = nil
        case .emoji:
            // held: the keyboard settings (and the tap that follows is not an emoji tap)
            tr.longPressTimer = schedule(after: 0.45, from: time) { [weak self, weak tr] _ in
                guard let self, let tr else { return }
                tr.altShown = true
                self.onAction?(.settings, nil)
            }
        default:
            break
        }
    }

    private func moved(_ id: TouchKey, at p: CGPoint, time: CFTimeInterval) {
        guard let tr = tracked[id], tr.keyIndex < keyViews.count else { return }
        let prev = tr.location
        tr.location = p
        let kv = keyViews[tr.keyIndex]
        if tr.pageGlideReturn != nil && !tr.altShown {
            followPageGlide(id: id, tr: tr, to: p, at: time)
            return
        }
        switch kv.spec.action {
        case .space:
            // Drag on the space bar moves the cursor (Gboard / iOS trackpad): the caps go blank, one character
            // per ~9 pt when slow, finer steps when the finger moves fast, so a long jump needs no second swipe.
            let dx = p.x - prev.x
            let now = time
            let speed = abs(dx) / CGFloat(max(now - tr.lastMove, 1.0 / 120))
            tr.lastMove = now
            // a quick tap on space while typing fast may slide a little: only a clear drag (22 pt), or a shorter
            // one after holding for a moment, moves the cursor — otherwise it is a space
            let held = now - tr.began
            let threshold: CGFloat = held > 0.3 ? 12 : 22
            if !tr.dragging && abs(p.x - tr.start.x) > threshold && (canMoveCursor?() ?? true) {
                tr.dragging = true
                tr.dragAccum = 0
                tr.rhythm.begin(at: now)
                setCursorMode(true, except: tr.keyIndex)
                onCursorBegin?()
                onFeedback?(.cursorMode, p)
            }
            if tr.dragging {
                tr.dragAccum += dx
                let step: CGFloat = speed > 900 ? 3.5 : speed > 450 ? 5.5 : 9
                var steps = 0, passed = 0
                var hitBoundary = 0
                var crossedNewline = false
                while abs(tr.dragAccum) >= step {
                    let dir = tr.dragAccum > 0 ? 1 : -1
                    switch onCursorMove?(dir) ?? .unavailable {
                    case .moved(let nl):
                        passed += 1
                        trackpadStepsDelta += dir
                        if nl { crossedNewline = true }
                        hitBoundary = 0
                        trackpadEndStop = 0
                        trackpadRawOverdrag = 0
                    case .hitStart:
                        hitBoundary = -1
                    case .hitEnd:
                        hitBoundary = 1
                    case .unavailable:
                        trackpadStepsDelta += dir
                        hitBoundary = 0
                        trackpadEndStop = 0
                        trackpadRawOverdrag = 0
                    }
                    steps += dir
                    tr.dragAccum -= CGFloat(dir) * step
                }
                if passed > 0 {
                    trackpadJustCrossedNewline = crossedNewline
                }
                if hitBoundary != 0 {
                    let newlyClamped = trackpadEndStop != hitBoundary
                    trackpadEndStop = hitBoundary
                    trackpadJustCrossedNewline = false
                    if (hitBoundary < 0 && dx < 0) || (hitBoundary > 0 && dx > 0) {
                        trackpadRawOverdrag += dx
                    } else if hitBoundary > 0 && dx < 0 {
                        trackpadRawOverdrag = max(0, trackpadRawOverdrag + dx)
                    } else if hitBoundary < 0 && dx > 0 {
                        trackpadRawOverdrag = min(0, trackpadRawOverdrag + dx)
                    }
                    if newlyClamped { onFeedback?(.cursorBoundary, p) }
                } else if trackpadEndStop != 0 {
                    if trackpadEndStop > 0 {
                        trackpadRawOverdrag = max(0, trackpadRawOverdrag + dx)
                    } else {
                        trackpadRawOverdrag = min(0, trackpadRawOverdrag + dx)
                    }
                } else if crossedNewline {
                    onFeedback?(.cursorBoundary, p)
                }
                advanceTrackpadRuler(dx: dx)
                emitCursorTelemetry(active: true)
                // felt by the finger's distance (every 27 pt, ≥ 100 ms apart), not once per character
                if tr.rhythm.feed(dx: dx, steps: steps, passed: passed, at: now) { onFeedback?(.cursorStep, p) }
            }
        case .delete:
            followClearSwipe(tr, to: p, at: time)
        case .char where tr.altShown:
            // the first choice stays selected until the finger actually slides
            if let popup = tr.altPopup, abs(p.x - tr.altAnchorX) > 6 {
                let i = popup.index(at: p.x)
                if i != popup.selected { popup.selected = i; onFeedback?(.altMoved, p) }
            }
        case .char where !tr.altShown && !tr.typedOnDown:
            if !tr.shiftGlided, tr.pageGlideReturn == nil, let alt = kv.spec.alt {
                let rise = tr.start.y - p.y
                let driftX = abs(p.x - tr.start.x)
                let coneX = min(32.0, max(10.0, rise * 0.55))
                if rise >= 16 && driftX <= coneX {
                    kv.setHintLit(true)
                    if tr.flickedAlt == nil {
                        tr.flickedAlt = alt
                        tr.longPressTimer?.invalidate()
                        showPreview(tr, text: alt, flicked: true)
                        lastPreviewShownForTests = (tr.preview != nil && tr.preview?.isHidden == false)
                        onFeedback?(.altMoved, p)
                    }
                    break
                } else if tr.flickedAlt != nil && rise < 8 {
                    tr.flickedAlt = nil
                    kv.setHintLit(false)
                    onFeedback?(.altMoved, p)
                    if kv.spec.style == .normal || kv.spec.action == .char("，") || kv.spec.action == .char("。") {
                        showPreview(tr, text: kv.spec.label, flicked: false)
                    } else {
                        recyclePreview(tr.preview); tr.preview = nil
                    }
                    break
                } else if rise >= 6 && driftX <= coneX {
                    kv.setHintLit(true)
                    break
                } else if tr.flickedAlt == nil {
                    kv.setHintLit(false)
                    if rise > 6 && driftX <= coneX { break }
                }
            }
            // Slide to a neighbouring character key before release (or back to Shift to cancel a Shift-glide).
            if let idx = keyIndex(at: p), idx < keyViews.count, idx != tr.keyIndex {
                if tr.shiftGlided, idx == tr.shiftOriginIndex {
                    if !tracked.values.contains(where: { $0 !== tr && $0.keyIndex == tr.keyIndex && !$0.finished }) { kv.pressed = false }
                    tr.longPressTimer?.invalidate()
                    tr.flickedAlt = nil
                    tr.keyIndex = idx
                    keyViews[idx].pressed = true
                    recyclePreview(tr.preview); tr.preview = nil
                    tr.shiftGlided = false
                } else if case .char = keyViews[idx].spec.action {
                    if !tracked.values.contains(where: { $0 !== tr && $0.keyIndex == tr.keyIndex && !$0.finished }) { kv.pressed = false }
                    tr.longPressTimer?.invalidate()
                    tr.flickedAlt = nil
                    tr.keyIndex = idx
                    keyViews[idx].pressed = true
                    recyclePreview(tr.preview); tr.preview = nil   // never the old key's pill over the new key
                    showPreview(tr, text: keyViews[idx].spec.label)
                    lastPreviewShownForTests = (tr.preview != nil && tr.preview?.isHidden == false)
                    if tr.shiftGlided { onFeedback?(.altMoved, p) }
                    if keyViews[idx].spec.alt != nil {
                        tr.longPressTimer = schedule(after: 0.38, from: time) { [weak self, weak tr] _ in
                            guard let self, let tr else { return }
                            self.showAlt(tr)
                        }
                    }
                }
            }
        case .t9 where tr.altShown:
            if let popup = tr.altPopup, abs(p.x - tr.altAnchorX) > 6 {
                let i = popup.index(at: p.x)
                if i != popup.selected { popup.selected = i; onFeedback?(.altMoved, p) }
            }
        case .t9(let d) where d != "'" && !tr.typedOnDown:
            // R128: Never trigger accidental quick-flick digits while actively composing Chinese pinyin.
            // Idle vertical flick requires deliberate >= 22pt rise in a tight cone; long-press (0.38s) always offers [digit, letters...].
            let composingNow = isComposing?() ?? false
            if !composingNow, let alt = kv.spec.alt {
                let rise = tr.start.y - p.y
                let driftX = abs(p.x - tr.start.x)
                let coneX = min(20.0, max(8.0, rise * 0.40))
                if rise >= 22 && driftX <= coneX {
                    kv.setHintLit(true)
                    if tr.flickedAlt == nil {
                        tr.flickedAlt = alt
                        tr.longPressTimer?.invalidate()
                        showPreview(tr, text: alt, flicked: true, allowFunction: true)
                        onFeedback?(.altMoved, p)
                    }
                    break
                } else if tr.flickedAlt != nil && rise < 8 {
                    tr.flickedAlt = nil
                    kv.setHintLit(false)
                    // back down from the flicked digit: the pop goes (no letter bubble on the keypad, R132)
                    recyclePreview(tr.preview); tr.preview = nil
                    onFeedback?(.altMoved, p)
                    break
                } else if rise >= 8 && driftX <= coneX {
                    kv.setHintLit(true)
                    break
                } else if tr.flickedAlt == nil {
                    kv.setHintLit(false)
                }
            }
            // Forgiving slide-to-neighbor across T9 cells before lift. R132: with hysteresis — the finger must be well
            // inside the other key (6 pt past its edge) and have travelled 14 pt, so a fast thumb that lands on a
            // key's edge and rolls a little never types the neighbour instead.
            if tr.flickedAlt == nil, let idx = keyIndex(at: p), idx < keyViews.count, idx != tr.keyIndex,
               case .t9(let targetD) = keyViews[idx].spec.action, targetD != "'",
               keyViews[idx].frame.insetBy(dx: 6, dy: 6).contains(p),
               hypot(p.x - tr.start.x, p.y - tr.start.y) >= 14 {
                if !tracked.values.contains(where: { $0 !== tr && $0.keyIndex == tr.keyIndex && !$0.finished }) { kv.pressed = false }
                tr.longPressTimer?.invalidate()
                tr.keyIndex = idx
                keyViews[idx].pressed = true
                recyclePreview(tr.preview); tr.preview = nil
                lastPreviewShownForTests = false
                if keyViews[idx].spec.alt != nil {
                    tr.longPressTimer = schedule(after: 0.38, from: time) { [weak self, weak tr] _ in
                        guard let self, let tr else { return }
                        self.showAlt(tr)
                    }
                }
            }
        case .shift:
            if let idx = keyIndex(at: p), idx < keyViews.count, idx != tr.keyIndex, case .char = keyViews[idx].spec.action {
                tr.shiftGlided = true
                tr.shiftEverGlided = true
                if !tracked.values.contains(where: { $0 !== tr && $0.keyIndex == tr.keyIndex && !$0.finished }) { kv.pressed = false }
                tr.keyIndex = idx
                keyViews[idx].pressed = true
                showPreview(tr, text: keyViews[idx].spec.label)
                lastPreviewShownForTests = (tr.preview != nil && tr.preview?.isHidden == false)
                onFeedback?(.altMoved, p)
                if keyViews[idx].spec.alt != nil {
                    tr.longPressTimer = schedule(after: 0.38, from: time) { [weak self, weak tr] _ in
                        guard let self, let tr else { return }
                        self.showAlt(tr)
                    }
                }
            }
        default:
            break
        }
    }

    /// Track finger sliding across numbers/symbols during a spring-loaded 123 / #+= page glide.
    private func followPageGlide(id: TouchKey, tr: Tracked, to p: CGPoint, at time: CFTimeInterval) {
        guard let idx = keyIndex(at: p), idx < keyViews.count else { return }
        if idx == tr.keyIndex && !tr.pageGlideBlocked { return }
        if tr.keyIndex < keyViews.count,
           !tracked.values.contains(where: { $0 !== tr && $0.keyIndex == tr.keyIndex && !$0.finished }) {
            keyViews[tr.keyIndex].pressed = false
        }
        tr.longPressTimer?.invalidate()
        tr.flickedAlt = nil
        let targetKv = keyViews[idx]
        switch targetKv.spec.action {
        case .char:
            tr.pageGlideBlocked = false
            tr.pageGlideVisitedChar = true
            tr.keyIndex = idx
            targetKv.pressed = true
            recyclePreview(tr.preview); tr.preview = nil
            showPreview(tr, text: targetKv.spec.label, allowFunction: true)
            lastPreviewShownForTests = (tr.preview != nil && tr.preview?.isHidden == false)
            if targetKv.spec.alt != nil {
                tr.longPressTimer = schedule(after: 0.38, from: time) { [weak self, weak tr] _ in
                    guard let self, let tr else { return }
                    self.showAlt(tr)
                }
            }
            onFeedback?(.altMoved, p)
        case .space:
            tr.pageGlideBlocked = false
            tr.pageGlideVisitedChar = true
            tr.keyIndex = idx
            targetKv.pressed = true
            recyclePreview(tr.preview); tr.preview = nil
            onFeedback?(.altMoved, p)
        case .page(let nextPage):
            tr.pageGlideBlocked = false
            tr.keyIndex = idx
            targetKv.pressed = true
            recyclePreview(tr.preview); tr.preview = nil
            if nextPage != .letters && nextPage != context?.page {
                tr.longPressTimer = schedule(after: 0.28, from: time) { [weak self, weak tr] _ in
                    guard let self, let tr, !tr.finished else { return }
                    self.activePageGlideID = id
                    self.onAction?(.page(nextPage), nil)
                    self.activePageGlideID = nil
                    self.onFeedback?(.altShown, tr.location)
                }
            }
        default:
            tr.pageGlideBlocked = true
            tr.keyIndex = idx
            recyclePreview(tr.preview); tr.preview = nil
        }
    }

    /// The finger on delete moved: arm or disarm the swipe that clears. Armed, the strip fades and held delete will
    /// not start repeating (the press ends as a clear, or as the one delete it already was).
    private func followClearSwipe(_ tr: Tracked, to p: CGPoint, at time: CFTimeInterval) {
        guard var swipe = tr.clearSwipe else { return }
        let changed = swipe.move(to: p, at: time)
        tr.clearSwipe = swipe
        onClearProgress?(swipe.progress(at: p, time: time), swipe.armed)
        guard changed else { return }
        if swipe.armed { tr.repeatTimer?.invalidate(); tr.repeatTimer = nil }
        onFeedback?(.clearArmed, p)
        onClearPreview?(swipe.armed)
    }

    private func ended(_ id: TouchKey, at p: CGPoint, time: CFTimeInterval) {
        guard let tr = tracked[id] else { return }
        tr.location = p
        // where the finger came up decides a swipe on delete (armed there or not)
        if tr.keyIndex < keyViews.count, keyViews[tr.keyIndex].spec.action == .delete { followClearSwipe(tr, to: p, at: time) }
        finish(tr, emit: true)
        tracked[id] = nil
        touchOrder.removeAll { $0 == id }
    }

    /// Keys a new finger finalises, so fast typing keeps the order it was typed in: characters, 九宫格 keys, return,
    /// and a space that is a tap (not a cursor drag).
    private func rollsOver(_ tr: Tracked) -> Bool {
        guard tr.keyIndex < keyViews.count, !tr.altShown, !tr.finished, tr.pageGlideReturn == nil else { return false }
        switch keyViews[tr.keyIndex].spec.action {
        case .char, .t9, .ret: return true
        case .space: return !tr.dragging
        default: return false
        }
    }

    /// Emit every held key that rolls over (in the order they went down).
    private func flushHeldKeys() {
        for id in touchOrder {
            if let tr = tracked[id], rollsOver(tr) {
                tracked[id] = nil
                finish(tr, emit: true)
            }
        }
        touchOrder.removeAll { tracked[$0] == nil }
    }

    private func cancelled(_ id: TouchKey, at p: CGPoint, time: CFTimeInterval) {
        // iOS cancels keyboard touches it suspects belong to a system gesture (screen edges, the bottom bar, a
        // fast stroke). A press on a character key or a tap on space that was cancelled is still a keystroke:
        // dropping it is what makes fast typing lose letters. Only a long-press menu or a cursor drag is abandoned
        // (and a swipe on delete: it never clears when cancelled).
        guard let tr = tracked[id] else { return }
        var keep = false
        if tr.keyIndex < keyViews.count {
            switch keyViews[tr.keyIndex].spec.action {
            case .char, .t9: keep = !tr.altShown
            case .space: keep = !tr.dragging
            default: keep = false
            }
        }
        let already = tr.typedOnDown
        finish(tr, emit: keep)
        if already { } else if keep { stats.cancelKept += 1 } else { stats.dropped += 1 }
        tracked[id] = nil
        touchOrder.removeAll { $0 == id }
    }

    // MARK: - Test bench: recorded touches

    /// The bench's clock: set once samples are fed; the keys' timers then fire as the samples' time passes them.
    private var benchClock: CFTimeInterval?
    private var benchTimers: [KeyTimer] = []
    /// Swipes on delete let go while armed (cleared), this session.
    private(set) var clearSwipes = 0

    /// A timer for a held key: a run-loop timer, or on the bench one that the fed samples' clock fires.
    private func schedule(after delay: CFTimeInterval, from time: CFTimeInterval, repeating: CFTimeInterval? = nil,
                          commonModes: Bool = false, _ action: @escaping (KeyTimer) -> Void) -> KeyTimer {
        guard benchClock != nil else {
            return KeyTimer.scheduled(after: delay, repeating: repeating, commonModes: commonModes, action)
        }
        let kt = KeyTimer(fireAt: time + delay, interval: repeating, action: action)
        benchTimers.append(kt)
        return kt
    }

    private func advanceBenchClock(to t: CFTimeInterval) {
        guard benchClock != nil else { return }
        while true {
            benchTimers.removeAll { !$0.isValid }
            guard let next = benchTimers.filter({ $0.fireAt <= t }).min(by: { $0.fireAt < $1.fireAt }) else { break }
            benchClock = next.fireAt
            next.fire()
        }
        benchClock = t
    }

    /// Feed recorded touches (in this view's coordinates): the same began / moved / ended / cancelled as real ones.
    func feedForTests(_ samples: [TouchSample]) {
        if benchClock == nil { benchClock = samples.first?.time ?? 0 }
        for s in samples {
            advanceBenchClock(to: s.time)
            switch s.phase {
            case .began: began(.sample(s.id), at: s.point, time: s.time)
            case .moved: moved(.sample(s.id), at: s.point, time: s.time)
            case .ended: ended(.sample(s.id), at: s.point, time: s.time)
            case .cancelled: cancelled(.sample(s.id), at: s.point, time: s.time)
            }
        }
    }

    /// Time passes on the bench with no finger moving (a key held still).
    func advanceForTests(to t: CFTimeInterval) { advanceBenchClock(to: t) }

    /// Where a key is (its cap, and the area that types it), for the bench to aim at.
    func keyRectsForTests(_ action: KeyAction) -> (cap: CGRect, hit: CGRect)? {
        layoutIfNeeded()
        guard let i = keyViews.firstIndex(where: { $0.spec.action == action }), i < hitRects.count else { return nil }
        return (keyViews[i].frame, hitRects[i])
    }
    func keyViewIdentityForTests(_ action: KeyAction) -> ObjectIdentifier? {
        keyViews.first(where: { $0.spec.action == action }).map(ObjectIdentifier.init)
    }

    override var isHidden: Bool { didSet { if isHidden && !oldValue { cancelAllTouches() } } }
    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window == nil { cancelAllTouches() }
    }

    /// Put away (a panel over the keys, the keyboard dismissed): held keys let go, repeats stop, caps redrawn.
    func cancelAllTouches() {
        cancelTouches(except: [])
    }

    private func cancelTouches(except preserved: Set<TouchKey>) {
        for (id, tr) in tracked where !preserved.contains(id) && !tr.finished {
            finish(tr, emit: false)
            if !tr.typedOnDown { stats.dropped += 1 }
        }
        if preserved.isEmpty {
            tracked.removeAll()
            touchOrder.removeAll()
        } else {
            tracked = tracked.filter { preserved.contains($0.key) }
            touchOrder.removeAll { !preserved.contains($0) }
        }
    }

    private func setCursorMode(_ on: Bool, except index: Int) {
        for (i, kv) in keyViews.enumerated() where i != index {
            kv.blanked = on
            kv.alpha = on ? 0.42 : 1.0
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        trackpadRuler.isHidden = !on
        trackpadRulerOffset = 0
        trackpadEndStop = 0
        trackpadRawOverdrag = 0
        trackpadStepsDelta = 0
        trackpadJustCrossedNewline = false
        trackpadBadgeLastText = ""
        trackpadBadgeLastStop = 0
        trackpadBadge.isHidden = true
        trackpadTicks.transform = CATransform3DIdentity
        CATransaction.commit()
        if on {
            bringSubviewToFront(trackpadBadge)
            layer.insertSublayer(trackpadRuler, below: trackpadBadge.layer)
            updateTrackpadRulerColors()
        }
        emitCursorTelemetry(active: on)
    }

    private func finish(_ tr: Tracked, emit: Bool) {
        guard !tr.finished else { return }
        tr.finished = true
        if tr.dragging { setCursorMode(false, except: -1); onCursorEnd?() }
        tr.longPressTimer?.invalidate()
        tr.repeatTimer?.invalidate()
        recyclePreview(tr.preview)
        tr.preview = nil
        // a swipe on delete: lifted while armed, it clears; cancelled or put away, it never does
        let clears = emit && tr.clearSwipe?.armed == true
        if tr.clearSwipe != nil { onClearProgress?(0, false) }
        if tr.clearSwipe?.armed == true { onClearPreview?(false) }
        tr.clearSwipe = nil
        if tr.deleteRepeating {
            onDeleteClutchProgress?(0, false)
            if emit { onDeleteRepeatEnded?() }
        }
        tr.deleteRepeating = false
        let chosen = tr.altPopup?.selected ?? 0
        tr.altPopup?.removeFromSuperview()
        tr.altPopup = nil
        guard tr.keyIndex < keyViews.count else { return }
        let kv = keyViews[tr.keyIndex]
        // still held by another finger: it stays down
        if !tracked.values.contains(where: { $0 !== tr && $0.keyIndex == tr.keyIndex && !$0.finished }) { kv.pressed = false }
        let springBackIfNeeded = {
            if let returnPage = tr.pageGlideReturn,
               (tr.pageGlideVisitedChar || tr.pageGlideChordUsed || tr.pageGlideBlocked),
               self.context?.page != returnPage,
               !self.tracked.values.contains(where: { $0 !== tr && !$0.finished && $0.pageGlideReturn == nil }) {
                self.onAction?(.page(returnPage), nil)
            }
        }
        if tr.pageGlideBlocked {
            springBackIfNeeded()
            return
        }
        guard emit, !tr.typedOnDown else {
            springBackIfNeeded()
            return
        }
        stats.emitted += 1
        if clears {
            clearSwipes += 1
            onFeedback?(.key(.clearInput), tr.location)
            onClearSwipe?()
            return
        }
        // A touch that started on a page-switch key (123 / 符号 / #+=) already switched pages on touch-down.
        // If it never glided onto a character/space key, releasing it must NEVER fire whatever unrelated key
        // (such as .toggleLanguage or .ret) now occupies the same coordinate on the newly built page.
        if tr.pageGlideReturn != nil && !tr.pageGlideVisitedChar {
            if tr.pageGlideChordUsed { springBackIfNeeded() }
            return
        }
        switch kv.spec.action {
        case .char(let s):
            if tr.altShown, chosen < tr.altOptions.count {
                onAction?(.char(tr.altOptions[chosen]), nil)
            } else if let flick = tr.flickedAlt {
                onAction?(.char(flick), nil)
            } else if kv.spec.isLetter, let c = s.first {
                let tap = spatial.tap(x: Double(tr.location.x), y: Double(tr.location.y), hitKey: c)
                onAction?(.char(s), tap)
            } else {
                onAction?(.char(s), nil)
            }
            springBackIfNeeded()
        case .space:
            if !tr.dragging { onAction?(.space, nil) }
            springBackIfNeeded()
        case .delete, .globe:
            break
        case .shift:
            if (tr.shiftChordUsed || tr.shiftEverGlided) && !tr.shiftGlided {
                onShiftChordEnded?()
            }
        case .page(let p):
            if tr.pageGlideReturn == nil {
                onAction?(.page(p), nil)
            } else if (tr.pageGlideVisitedChar || tr.pageGlideChordUsed),
                      let returnPage = tr.pageGlideReturn, context?.page != returnPage {
                onAction?(.page(returnPage), nil)
            }
        case .t9:
            if tr.altShown, chosen < tr.altOptions.count {
                onAction?(.char(tr.altOptions[chosen]), nil)
            } else if let flick = tr.flickedAlt {
                onAction?(.char(flick), nil)
            } else {
                onAction?(kv.spec.action, nil)
            }
        case .emoji:
            if !tr.altShown { onAction?(.emoji, nil) }
        default:
            onAction?(kv.spec.action, nil)
        }
    }

    /// As the system keyboard: a character every 70 ms, then after ~1.4 s a word at a time (slower ticks, so it
    /// stays controllable). Timers run in the common run-loop modes so they keep firing while a finger moves.
    private func startDeleteRepeat(_ tr: Tracked) {
        tr.repeatCount = 0
        tr.deleteRepeating = true
        // held delete has started: this press no longer swipes to clear
        if tr.clearSwipe != nil { onClearProgress?(0, false) }
        tr.clearSwipe = nil
        tr.repeatTimer = schedule(after: 0.07, from: benchClock ?? CACurrentMediaTime(), repeating: 0.07, commonModes: true) { [weak self, weak tr] timer in
            guard let self, let tr else { timer.invalidate(); return }
            tr.repeatCount += 1
            if tr.repeatCount < 20 {
                self.onAction?(.delete, nil)
                if tr.repeatCount >= 8 {
                    let clutch = CGFloat(tr.repeatCount - 7) / 13.0
                    self.onDeleteClutchProgress?(clutch, false)
                }
            } else {
                if tr.repeatCount == 20 {
                    self.onFeedback?(.clearArmed, nil)
                    self.onDeleteClutchProgress?(1.0, true)
                }
                if tr.repeatCount % 3 == 0 {
                    self.onAction?(.deleteWord, nil)
                    self.onFeedback?(.deleteWord, nil)
                }
            }
        }
    }

    /// Snapshot support: the space bar held and dragged — cursor mode, every other cap blank + Leica vernier ruler.
    func demoCursorMode() {
        guard let idx = keyViews.firstIndex(where: { $0.spec.action == .space }) else { return }
        UIView.performWithoutAnimation {
            keyViews[idx].pressed = true
            setCursorMode(true, except: idx)
            trackpadStepsDelta = 6
            advanceTrackpadRuler(dx: 14)
            emitCursorTelemetry(active: true)
        }
    }

    /// Snapshot support: show the floating pill for a character key as if it were held.
    func demoPress(_ char: String) {
        guard let idx = keyViews.firstIndex(where: { $0.spec.action == .char(char) }) else { return }
        let tr = Tracked(keyIndex: idx, start: keyViews[idx].center, time: CACurrentMediaTime())
        keyViews[idx].pressed = true
        showPreview(tr, text: keyViews[idx].spec.label)
        lastPreviewShownForTests = (tr.preview != nil && tr.preview?.isHidden == false)
    }

    /// Snapshot support: a key drawn held down (delete, during a swipe that clears).
    func demoHold(_ action: KeyAction) {
        guard let idx = keyViews.firstIndex(where: { $0.spec.action == action }) else { return }
        UIView.performWithoutAnimation { keyViews[idx].pressed = true }
    }

    // MARK: - Popups

    private func acquirePreview() -> KeyPreview {
        if let reused = previewPool.popLast() {
            reused.isHidden = false
            return reused
        }
        let p = KeyPreview(frame: .zero)
        addSubview(p)
        return p
    }

    private func recyclePreview(_ p: KeyPreview?) {
        guard let p else { return }
        p.setFlicked(false)
        p.isHidden = true
        if !previewPool.contains(where: { $0 === p }) {
            if previewPool.count < 2 {
                previewPool.append(p)
            } else {
                p.removeFromSuperview()
            }
        }
    }

    private func showPreview(_ tr: Tracked, text: String, flicked: Bool = false, allowFunction: Bool = false) {
        guard tr.keyIndex < keyViews.count else { return }
        let kv = keyViews[tr.keyIndex]
        guard allowFunction || kv.spec.style == .normal || kv.spec.action == .char("，") || kv.spec.action == .char("。") || tr.flickedAlt != nil || tr.altShown || flicked else { return }
        let p = tr.preview ?? acquirePreview()
        p.setFlicked(flicked)
        p.label.text = text
        if p.superview == nil { addSubview(p) } else { bringSubviewToFront(p) }
        p.isHidden = false
        let composingInStrip = !(stripIsEmpty?() ?? true)
        let rawTopY = superview.map { convert(CGPoint.zero, from: $0).y } ?? bounds.minY
        let isTopRow = kv.frame.minY < 20
        let limitTopY = (composingInStrip && isTopRow) ? (bounds.minY - 8) : (rawTopY + 1)
        p.place(over: kv.frame, within: CGRect(x: bounds.minX, y: limitTopY, width: bounds.width, height: bounds.maxY - limitTopY), upwardLift: flicked ? 3 : 0)
        tr.preview = p
    }

    func keyHintTextForTests(_ action: KeyAction) -> String? {
        layoutIfNeeded()
        return keyViews.first(where: { $0.spec.action == action })?.hintTextForTests
    }

    func keyHintLitForTests(_ action: KeyAction) -> Bool {
        keyViews.first(where: { $0.spec.action == action })?.hintLitForTests ?? false
    }

    func keyLabelFontSizeForTests(_ action: KeyAction) -> CGFloat? {
        layoutIfNeeded()
        return keyViews.first(where: { $0.spec.action == action })?.labelFontSizeForTests
    }

    func guideChordHintForTests(_ action: KeyAction) -> XiaoheScheme.ChordHint? {
        keyViews.first(where: { $0.spec.action == action })?.guideChordHintForTests
    }

    func guideTextForTests(_ action: KeyAction) -> String? {
        layoutIfNeeded()
        return keyViews.first(where: { $0.spec.action == action })?.guideTextForTests
    }

    func keyFontAndHintForTests(_ action: KeyAction) -> (fontName: String, hintFrame: CGRect)? {
        layoutIfNeeded()
        guard let kv = keyViews.first(where: { $0.spec.action == action }) else { return nil }
        return (kv.labelFontNameForTests, kv.hintFrameForTests)
    }

    func keyOpticalMetricsForTests(_ action: KeyAction) -> (fontName: String, fontSize: CGFloat, labelMinY: CGFloat, hintFrame: CGRect)? {
        layoutIfNeeded()
        guard let kv = keyViews.first(where: { $0.spec.action == action }) else { return nil }
        return (kv.labelFontNameForTests, kv.labelFontSizeForTests, kv.labelMinYForTests, kv.hintFrameForTests)
    }

    func keyViewForTests(_ action: KeyAction) -> KeyView? {
        layoutIfNeeded()
        return keyViews.first(where: { $0.spec.action == action })
    }

    var activePreviewFlickedForTests: Bool {
        tracked.values.contains { $0.preview?.isHidden == false && $0.preview?.isFlicked == true }
    }

    var activeAltPopupFrameForTests: CGRect? {
        tracked.values.compactMap { $0.altPopup?.frame }.first
    }

    var activeAltPopupSelectedForTests: Int? {
        tracked.values.compactMap { $0.altPopup?.selected }.first
    }

    var activeAltPopupSculptedBorderlessForTests: Bool {
        tracked.values.compactMap(\.altPopup).first.map { $0.hasSculptedSurfaceForTests && $0.borderWidthForTests == 0 } ?? false
    }

    var activeAltOptionsForTests: [String] {
        tracked.values.first(where: { $0.altPopup != nil })?.altOptions ?? []
    }

    var spaceNotchVisibleForTests: Bool {
        keyViews.first(where: { $0.spec.action == .space })?.spaceNotchVisibleForTests ?? false
    }

    private func showAlt(_ tr: Tracked) {
        guard tr.keyIndex < keyViews.count, !tr.finished else { return }   // a long-press timer after the keys changed
        let kv = keyViews[tr.keyIndex]
        guard let alt = kv.spec.alt else { return }
        tr.altShown = true
        tr.altOptions = [alt] + kv.spec.moreAlts
        if tr.altOptions.count == 1 {
            showPreview(tr, text: alt)
            tr.preview?.setFlicked(true)
            lastPreviewShownForTests = (tr.preview != nil && tr.preview?.isHidden == false)
        } else {
            recyclePreview(tr.preview); tr.preview = nil
            let f = kv.frame
            // R132: a 九宫格 key is ~88 pt wide; five slots that wide (7 → 7 p q r s) ran ~450 pt, off the screen. A
            // slot is a finger wide at most (48 pt on the keypad), and never so wide that the row leaves the view.
            let isKeypadKey: Bool = { if case .t9 = kv.spec.action { return true }; return false }()
            let fitCell = floor((bounds.width - 12) / CGFloat(tr.altOptions.count))
            let cell = max(28, min(isKeypadKey ? min(max(f.width, 36), 48) : max(f.width, 34), fitCell))
            let popupH = min(46, max(36, f.height * 1.08))
            let rowWidth = cell * CGFloat(tr.altOptions.count) + 8
            // the first option sits over the key; the rest run right, or left when the key is near the right edge
            let reversed = f.midX - cell / 2 - 4 + rowWidth > bounds.width - 2
            let popup = AltPopup(options: tr.altOptions, cell: cell, height: popupH, reversed: reversed)
            var x = reversed ? f.midX + cell / 2 + 4 - rowWidth : f.midX - cell / 2 - 4
            x = min(max(2, x), bounds.width - popup.frame.width - 2)
            let topY = superview.map { convert(CGPoint.zero, from: $0).y } ?? bounds.minY
            let y = max(topY + 2, f.minY - popup.frame.height - 4)
            popup.frame.origin = CGPoint(x: x, y: y)
            popup.selected = 0
            tr.altAnchorX = tr.location.x
            addSubview(popup)
            tr.altPopup = popup
        }
        // the finger already felt the key landing: the choices appearing are a tick, with no second click
        onFeedback?(.altShown, tr.location)
    }
}
