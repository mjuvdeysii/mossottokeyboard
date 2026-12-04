import UIKit

/// The scrolling row of the candidate strip: the strip reads its touches (tap, slide, hold — StripGesture) and the
/// system's scrolling gives the swipe its inertia and bounce.
final class CandidateStrip: UIScrollView {
    weak var owner: CandidateBarView?
    /// Whether the row was still gliding when the finger came down — read before any recogniser stops it, so that
    /// touch only stops the glide and never types the candidate under it.
    private(set) var glidingAtDown = false
    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        if event?.type == .touches { glidingAtDown = isDecelerating }
        return super.hitTest(point, with: event)
    }
    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesBegan(touches, with: event)
        guard let t = touches.first, let o = owner else { return }
        o.stripTouch(.began, at: t.location(in: o), time: CACurrentMediaTime())
    }
    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesMoved(touches, with: event)
        guard let t = touches.first, let o = owner else { return }
        o.stripTouch(.moved, at: t.location(in: o), time: CACurrentMediaTime())
    }
    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesEnded(touches, with: event)
        guard let t = touches.first, let o = owner else { return }
        o.stripTouch(.ended, at: t.location(in: o), time: CACurrentMediaTime())
    }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesCancelled(touches, with: event)
        guard let t = touches.first, let o = owner else { return }
        o.stripTouch(.cancelled, at: t.location(in: o), time: CACurrentMediaTime())
    }
}

/// Top strip, as on the system keyboard: every candidate in one row that scrolls sideways (the first screen full,
/// the last one cut at the edge where more follow), and a chevron that opens the full grid. Idle it stays empty —
/// only Mosto sits at its left. The pinyin is written into the text field as marked text; with that turned off it
/// shows above the candidates.
final class CandidateBarView: UIView, UIScrollViewDelegate, UIGestureRecognizerDelegate {
    var onSelect: ((Int) -> Void)?
    var onExpand: (() -> Void)?
    var onSettings: (() -> Void)?
    /// Mosto: a tap opens his 颜文字, a double tap switches 日光 / 夜灯.
    var onMostoTap: (() -> Void)?
    var onMostoDoubleTap: (() -> Void)?
    /// Long press on free-standing Mosto triggers his signature yawn demo.
    var onMostoLongPress: (() -> Void)?
    /// Dedicated icon-only day/night light toggle inside the idle bar.
    var onLightToggle: (() -> Void)?
    /// Long press on a candidate (to offer removing a learned word).
    var onLongPress: ((Int) -> Void)?
    /// Tap on the leading raw-key preview pill: commits the literal typed letters immediately.
    var onPreeditTap: (() -> Void)?

    private var idleControlsEnabled = true
    private var isNightLight = false
    private var isForcedDayOnDarkGlass = false
    private let kaomojiButton = UIButton(type: .system)
    private let lightToggleButton = UIButton(type: .system)
    private static var idleSymbolCache: [String: UIImage] = [:]
    private static func idleSymbol(_ name: String) -> UIImage? {
        if let img = idleSymbolCache[name] { return img }
        let cfg = UIImage.SymbolConfiguration(pointSize: 13.5, weight: .medium)
        let img = UIImage(systemName: name, withConfiguration: cfg)?.withRenderingMode(.alwaysTemplate)
        if let img { idleSymbolCache[name] = img }
        return img
    }

    private let idleStatusLabel = UILabel()
    private let idleBottomHairline = CALayer()
    private let preeditDock = UIView()
    private let preeditClip = UIView()
    private let preedit = UILabel()
    private let preeditFade = CAGradientLayer()
    private let preeditCaret = CALayer()
    /// After a corrected word went in: "↩ nihap" at the start of the strip puts the keys back as typed (the same
    /// as pressing delete right away). After a swipe that cleared the composition: the keys it cleared.
    private let undoChip = UIButton(type: .system)
    var onUndo: (() -> Void)?
    private var undoText: String?
    private var longPressTimer: Timer?
    private var forgetTimer: Timer?
    var idleAccessibilityViews: [UIView] = []
    /// The candidates, in a row that scrolls; inside a box whose mask fades the edges where more candidates are.
    private let stripBox = UIView()
    private let strip = CandidateStrip()
    private let fade = CAGradientLayer()
    private let expandButton = UIButton(type: .system)
    let mosto = MostoView()
    private var labels: [UILabel] = []
    private var pool: [UILabel] = []
    private var dividerPool: [CALayer] = []
    /// Zero-width 2pt focus glow bar beneath slot 0 when autocorrect engaged (replaces noisy jr->ke text).
    private let correctionBar = CALayer()
    private let clearFilamentTrack = CALayer()
    private let cursorCenterTick = CALayer()
    private let clearFilament = CALayer()
    private let clearArmedPill = UILabel()
    private let deletePreviewPill = UILabel()
    private var clearSwipeProgress: CGFloat = 0
    private var clearSwipeArmed = false
    private var clearSwipeDimContent = true
    private var clearSwipeCueTitle: String = "松手清空"
    private var deleteClutchText: String = ""
    private var deleteClutchCount: Int = 0
    private var cursorScrubActive = false
    private var cursorScrubDelta = 0
    private var cursorScrubEndStop = 0
    private var cursorScrubCrossedNewline = false
    /// What each pooled label shows now (so a label is only redrawn when it changes).
    private struct PoolSlotKey: Equatable {
        let text: String
        let caption: String
        let isFirst: Bool
        let inline: Bool
        let plain: Bool
        let dark: Bool
        var compact = false
    }
    private struct PoolVisualKey: Equatable {
        let bgKind: UInt8   // 0=clear, 1=pressed, 2=firstRegular, 3=firstAccent
        let plain: Bool
        let dark: Bool
    }
    private struct WidthKey: Hashable {
        let text: String
        let caption: String
        let isFirst: Bool
        let inline: Bool
        var compact = false
    }
    private struct FontMetricsTable {
        let cjk: CGFloat
        let middot: CGFloat
        let ascii: [CGFloat]
    }
    private var poolSlots: [PoolSlotKey?] = []
    private var poolVisuals: [PoolVisualKey?] = []
    private var lastDivPlain = false
    private var lastDivDark = false
    private var cachedDivColorCG: CGColor?
    private var activeFixes: [Fix] = []
    private var activePinpoint = CorrectionPinpoint(slipped: [], missingAnchors: [])
    private var isPrediction = false
    private var isMathResult = false
    var gridExpanded = false {
        didSet {
            if gridExpanded != oldValue {
                updateIdleControlsVisibility()
                setNeedsLayout()
                layoutIfNeeded()
            }
        }
    }
    private var candidates: [Candidate] = []
    /// Candidates laid out so far (the row is laid out a screen or two ahead of what is shown), their widths, and
    /// measured widths by text and caption, kept through a composition.
    private(set) var visibleCount = 0
    private var widths: [CGFloat] = []
    private var widthCache: [WidthKey: CGFloat] = [:]
    private static var fontAttrCache: [Int: [NSAttributedString.Key: Any]] = [:]
    private static var widthTables: [Int: FontMetricsTable] = [:]
    private var gesture = StripGesture()
    /// The test bench drives touches with its own clock: the hold is checked against it, no timer runs.
    private var benchTouches = false
    /// Mosto in the idle corner, by day and at night alike (only his light changes with the keyboard's).
    var showsMosto = false { didSet { if showsMosto != oldValue { update(preedit: preeditRaw, candidates: candidates, prediction: isPrediction) } } }
    private var mostoWanted = false
    private var mostoTimer: Timer?
    private var lastExpandSym: String = ""
    private var lastExpandExpanded = false
    private static var expandImages: [String: UIImage] = [:]
    /// Raw typed-key pill at the start of the candidate row (when not writing inline marked text).
    var showsPreedit = false { didSet { setNeedsLayout() } }
    /// Xiaohe 2-key rhythm kerning in the raw-letter pill (adds subtle 2.5pt gap every 2 keys & accents odd trailing key).
    var xiaoheRhythm = false { didSet { if xiaoheRhythm != oldValue { applyPreeditText(preeditRaw) } } }
    private var preeditRaw = ""

    static var font: UIFont { Theme.font(Theme.scaledSize(20.5, maxDelta: 2.5), .regular) }
    static var firstFont: UIFont { Theme.font(Theme.scaledSize(20.5, maxDelta: 2.5), .medium) }
    static var fixFont: UIFont { Theme.font(11.0, .semibold) }
    /// Elder-friendly sizing: 26-key composing gets a 33pt candidate row using full 20.5pt type; T9 30pt composing
    /// uses 19.0pt type (up from 17.5pt) centred cleanly inside a 26pt label.
    static let compactHeight: CGFloat = 32
    static var compactFont: UIFont { Theme.font(min(19.0, Theme.scaledSize(19.0, maxDelta: 0)), .regular) }
    static var compactFirstFont: UIFont { Theme.font(min(19.0, Theme.scaledSize(19.0, maxDelta: 0)), .medium) }
    private(set) var isStackedTopPreedit = false
    var isStackedTopPreeditForTests: Bool { isStackedTopPreedit }
    /// Whether the candidate row is in its compact height (九宫格 <= 32 pt composing row).
    private var compactStrip: Bool { bounds.height > 1 && bounds.height <= Self.compactHeight }
    private var lastCompactStrip = false
    var compactStripForTests: Bool { compactStrip }
    var firstLabelFrameForTests: CGRect? { labels.first?.frame }
    var firstLabelFontSizeForTests: CGFloat? { labels.first?.font.pointSize }
    /// Below this height (landscape) a caption sits beside its candidate, not under it.
    static let twoLineHeight: CGFloat = 44

    /// Under an auto-corrected first choice, what was corrected: the keys as typed → the spelling read (hap → hao),
    /// at most two syllables, else how many; English: the word as typed, struck through.
    static func caption(for c: Candidate) -> NSAttributedString? {
        guard c.corrected else { return nil }
        let out = NSMutableAttributedString()
        let typedAttrs: [NSAttributedString.Key: Any] = [.font: fixFont, .foregroundColor: Theme.captionTyped]
        let meantAttrs: [NSAttributedString.Key: Any] = [.font: fixFont, .foregroundColor: Theme.captionMeant]
        // more than two in a long sentence: the one nearest the cursor (the last), and how many more
        let shown = c.fixes.count > 2 ? [c.fixes[c.fixes.count - 1]] : c.fixes
        for (k, f) in shown.enumerated() {
            if k > 0 { out.append(NSAttributedString(string: "  ", attributes: typedAttrs)) }
            out.append(NSAttributedString(string: f.typed, attributes: typedAttrs))
            out.append(NSAttributedString(string: "→", attributes: typedAttrs))
            out.append(NSAttributedString(string: f.meant, attributes: meantAttrs))
        }
        if c.fixes.count > 2 { out.append(NSAttributedString(string: " 等 \(c.fixes.count) 处", attributes: typedAttrs)) }
        return out.length > 0 ? out : NSAttributedString(string: "已纠错", attributes: meantAttrs)
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear   // root provides single uniform hit-test backing
        idleStatusLabel.font = Theme.font(12.5, .medium)
        idleStatusLabel.textColor = Theme.secondaryText
        idleStatusLabel.alpha = 0.72
        idleStatusLabel.isUserInteractionEnabled = false
        idleStatusLabel.isAccessibilityElement = false
        idleStatusLabel.isHidden = true
        addSubview(idleStatusLabel)
        idleBottomHairline.isHidden = true
        layer.addSublayer(idleBottomHairline)
        preeditDock.backgroundColor = Theme.preeditPillBg
        preeditDock.layer.borderWidth = 0
        preeditDock.layer.cornerCurve = .continuous
        preeditDock.clipsToBounds = true
        preeditDock.isHidden = true
        preeditDock.isAccessibilityElement = true
        preeditDock.accessibilityTraits = .button
        preeditDock.accessibilityHint = "轻点直接上屏原字母"
        let preeditTap = UITapGestureRecognizer(target: self, action: #selector(preeditTapped))
        preeditTap.delaysTouchesBegan = false
        preeditTap.delaysTouchesEnded = false
        preeditDock.addGestureRecognizer(preeditTap)
        preeditClip.isUserInteractionEnabled = false
        preeditClip.clipsToBounds = true
        preeditDock.addSubview(preeditClip)
        preedit.font = Theme.font(12.5, .medium)
        preedit.textColor = Theme.secondaryText
        preedit.textAlignment = .left
        preedit.lineBreakMode = .byClipping
        preedit.isUserInteractionEnabled = false
        preeditClip.addSubview(preedit)
        preeditFade.startPoint = CGPoint(x: 0, y: 0.5)
        preeditFade.endPoint = CGPoint(x: 1, y: 0.5)
        preeditFade.colors = [UIColor.clear.cgColor, UIColor.black.cgColor, UIColor.black.cgColor]
        preeditCaret.cornerRadius = 0.75
        preeditCaret.backgroundColor = Theme.correctedMark.resolvedColor(with: traitCollection).withAlphaComponent(0.78).cgColor
        preeditDock.layer.addSublayer(preeditCaret)
        addSubview(preeditDock)
        // the row scrolls with the system's own inertia and bounce; no scroll bar; a finger that lands highlights
        // at once, and the scrolling takes the touch over (no selection) once it starts
        strip.owner = self
        strip.delegate = self
        strip.showsHorizontalScrollIndicator = false
        strip.showsVerticalScrollIndicator = false
        strip.alwaysBounceHorizontal = false; strip.bounces = false
        strip.alwaysBounceVertical = false
        strip.decelerationRate = .normal
        strip.delaysContentTouches = false
        strip.canCancelContentTouches = false; strip.panGestureRecognizer.cancelsTouchesInView = false; strip.panGestureRecognizer.delaysTouchesBegan = false; strip.panGestureRecognizer.delaysTouchesEnded = false
        strip.scrollsToTop = false
        strip.disableAllEdgeEffects()
        strip.backgroundColor = .clear
        strip.panGestureRecognizer.addTarget(self, action: #selector(stripPanned(_:)))
        let pullDownPan = UIPanGestureRecognizer(target: self, action: #selector(stripPanned(_:)))
        pullDownPan.cancelsTouchesInView = false
        pullDownPan.delaysTouchesBegan = false
        pullDownPan.delaysTouchesEnded = false
        pullDownPan.delegate = self
        stripBox.addGestureRecognizer(pullDownPan)
        correctionBar.cornerRadius = 1
        correctionBar.zPosition = 10
        correctionBar.isHidden = true
        strip.layer.addSublayer(correctionBar)
        stripBox.backgroundColor = .clear
        stripBox.addSubview(strip)
        fade.startPoint = CGPoint(x: 0, y: 0.5)
        fade.endPoint = CGPoint(x: 1, y: 0.5)
        fade.colors = [UIColor.clear.cgColor, UIColor.black.cgColor, UIColor.black.cgColor, UIColor.clear.cgColor]
        addSubview(stripBox)
        bringSubviewToFront(preeditDock)
        clearFilamentTrack.cornerRadius = 0.75
        clearFilamentTrack.zPosition = 18
        clearFilamentTrack.isHidden = true
        layer.addSublayer(clearFilamentTrack)
        cursorCenterTick.cornerRadius = 0.5
        cursorCenterTick.zPosition = 19
        cursorCenterTick.isHidden = true
        layer.addSublayer(cursorCenterTick)
        clearFilament.cornerRadius = 1
        clearFilament.zPosition = 20
        clearFilament.isHidden = true
        layer.addSublayer(clearFilament)
        clearArmedPill.text = "松手清空"
        clearArmedPill.font = Theme.font(11.5, .semibold)
        clearArmedPill.textAlignment = .center
        clearArmedPill.layer.cornerRadius = 11
        clearArmedPill.layer.cornerCurve = .continuous
        clearArmedPill.layer.borderWidth = 0
        clearArmedPill.clipsToBounds = true
        clearArmedPill.isUserInteractionEnabled = false
        clearArmedPill.isHidden = true
        addSubview(clearArmedPill)
        deletePreviewPill.font = Theme.font(11.5, .medium)
        deletePreviewPill.textAlignment = .center
        deletePreviewPill.lineBreakMode = .byTruncatingMiddle
        deletePreviewPill.layer.cornerRadius = 11
        deletePreviewPill.layer.cornerCurve = .continuous
        deletePreviewPill.layer.borderWidth = 0
        deletePreviewPill.clipsToBounds = true
        deletePreviewPill.isUserInteractionEnabled = false
        deletePreviewPill.isHidden = true
        addSubview(deletePreviewPill)
        let cfg = UIImage.SymbolConfiguration(pointSize: 16, weight: .regular)
        expandButton.setImage(UIImage(systemName: "gearshape", withConfiguration: cfg), for: .normal)
        expandButton.tintColor = Theme.secondaryText
        addSubview(expandButton)
        expandButton.addTarget(self, action: #selector(expandTapped), for: .touchUpInside)
        let gearLP = UILongPressGestureRecognizer(target: self, action: #selector(expandHeld(_:)))
        gearLP.minimumPressDuration = 0.40
        expandButton.addGestureRecognizer(gearLP)
        var uc = UIButton.Configuration.filled()
        uc.cornerStyle = .capsule
        uc.baseBackgroundColor = Theme.correctedTint
        uc.baseForegroundColor = Theme.correctedMark
        uc.image = UIImage(systemName: "arrow.uturn.backward", withConfiguration: UIImage.SymbolConfiguration(pointSize: 11, weight: .semibold))
        uc.imagePadding = 4
        uc.contentInsets = NSDirectionalEdgeInsets(top: 5, leading: 10, bottom: 5, trailing: 11)
        undoChip.configuration = uc
        undoChip.isHidden = true
        undoChip.addAction(UIAction { [weak self] _ in self?.onUndo?() }, for: .touchUpInside)
        addSubview(undoChip)
        // Mosto sits in the idle corner; a tap opens settings (also reachable from the ⚙︎ key)
        addSubview(mosto)
        let double = UITapGestureRecognizer(target: self, action: #selector(mostoDoubleTapped))
        double.numberOfTapsRequired = 2
        let single = UITapGestureRecognizer(target: self, action: #selector(mostoTapped))
        single.require(toFail: double)
        mosto.addGestureRecognizer(double)
        mosto.addGestureRecognizer(single)
        mosto.onActivate = { [weak self] in self?.onMostoTap?() }
        mosto.onToggleLight = { [weak self] in self?.onMostoDoubleTap?() }
        mosto.isUserInteractionEnabled = false

        kaomojiButton.layer.cornerCurve = .continuous
        kaomojiButton.addAction(UIAction { [weak self] _ in self?.onMostoTap?() }, for: .touchUpInside)
        let kaomojiLP = UILongPressGestureRecognizer(target: self, action: #selector(kaomojiHeld(_:)))
        kaomojiLP.minimumPressDuration = 0.42
        kaomojiButton.addGestureRecognizer(kaomojiLP)
        addSubview(kaomojiButton)

        lightToggleButton.layer.cornerCurve = .continuous
        lightToggleButton.addAction(UIAction { [weak self] _ in self?.onLightToggle?() }, for: .touchUpInside)
        addSubview(lightToggleButton)

        update(preedit: "", candidates: [])
    }

    required init?(coder: NSCoder) { fatalError() }

    @objc private func preeditTapped() {
        preeditDock.alpha = 0.55
        UIView.animate(withDuration: 0.14) { self.preeditDock.alpha = 1 }
        onPreeditTap?()
    }

    @objc private func expandTapped() { if gridExpanded || !candidates.isEmpty { onExpand?() } else { onSettings?() } }
    @objc private func expandHeld(_ g: UILongPressGestureRecognizer) {
        guard g.state == .began, candidates.isEmpty, !gridExpanded else { return }
        onLightToggle?()
    }

    /// Exact character indices in the raw typed preedit string highlighted by active autocorrection `fixes`.
    struct CorrectionPinpoint: Equatable {
        let slipped: Set<Int>
        let missingAnchors: Set<Int>
        var isEmpty: Bool { slipped.isEmpty && missingAnchors.isEmpty }
    }

    /// Maps decoder `Fix` syllables back onto the live raw keystroke string so slipped, extra, or omitted keys
    /// light up in place inside `preeditDock` and `StudioTextPaper`.
    static func correctionPinpoint(in raw: String, fixes: [Fix]) -> CorrectionPinpoint {
        guard !raw.isEmpty, !fixes.isEmpty, raw.allSatisfy({ $0.isASCII && $0.isLetter }) else {
            return CorrectionPinpoint(slipped: [], missingAnchors: [])
        }
        let rawChars = Array(raw)
        var cursor = 0
        var slipped: Set<Int> = []
        var missingAnchors: Set<Int> = []

        for (fixIdx, fix) in fixes.enumerated() {
            let typed = Array(fix.typed)
            let meant = Array(fix.meant)
            guard !typed.isEmpty, !meant.isEmpty, typed != meant, cursor < rawChars.count else { continue }
            var matchStart: Int?
            if let exact = fix.offset, exact >= cursor, exact + typed.count <= rawChars.count,
               Array(rawChars[exact..<(exact + typed.count)]) == typed {
                matchStart = exact
            } else if typed.count == 1 {
                let matches = (cursor..<rawChars.count).filter { rawChars[$0] == typed[0] }
                if matches.count == 1 {
                    matchStart = matches[0]
                } else if fixIdx == fixes.count - 1, let last = matches.last, last == rawChars.count - 1 {
                    matchStart = last
                }
            } else if typed.count <= rawChars.count - cursor {
                let limit = rawChars.count - typed.count
                for s in cursor...limit {
                    var ok = true
                    for k in 0..<typed.count where rawChars[s + k] != typed[k] {
                        ok = false; break
                    }
                    guard ok else { continue }
                    // Avoid mistaking an earlier complete syllable (e.g. "tia" inside "jintian") for an omitted syllable.
                    if meant.count > typed.count, s + meant.count <= rawChars.count,
                       Array(rawChars[s..<(s + meant.count)]) == meant {
                        continue
                    }
                    matchStart = s
                    break
                }
            }
            guard let start = matchStart else { continue }
            let n = typed.count, m = meant.count
            var dp = Array(repeating: Array(repeating: 0, count: m + 1), count: n + 1)
            for i in 0...n { dp[i][0] = i }
            for j in 0...m { dp[0][j] = j }
            for i in 1...n {
                for j in 1...m {
                    let sub = dp[i - 1][j - 1] + (typed[i - 1] == meant[j - 1] ? 0 : 1)
                    dp[i][j] = min(sub, dp[i - 1][j] + 1, dp[i][j - 1] + 1)
                }
            }
            var i = n, j = m
            var hadOmission = false
            var hadTapEdit = false
            while i > 0 || j > 0 {
                if i > 0, j > 0, dp[i][j] == dp[i - 1][j - 1] + (typed[i - 1] == meant[j - 1] ? 0 : 1) {
                    if typed[i - 1] != meant[j - 1] {
                        slipped.insert(start + i - 1)
                        hadTapEdit = true
                    }
                    i -= 1; j -= 1
                } else if i > 0, dp[i][j] == dp[i - 1][j] + 1 {
                    slipped.insert(start + i - 1)
                    hadTapEdit = true
                    i -= 1
                } else {
                    hadOmission = true
                    j -= 1
                }
            }
            if hadOmission && !hadTapEdit {
                missingAnchors.insert(start + n - 1)
            }
            cursor = start + n
        }
        return CorrectionPinpoint(slipped: slipped, missingAnchors: missingAnchors)
    }

    private func updatePreeditChrome() {
        let resolvedMark = Theme.correctedMark.resolvedColor(with: traitCollection)
        if isStackedTopPreedit {
            preeditDock.backgroundColor = .clear
            preeditCaret.backgroundColor = resolvedMark.withAlphaComponent(!activePinpoint.isEmpty ? 0.95 : 0.82).cgColor
            return
        }
        if !activePinpoint.isEmpty {
            preeditDock.backgroundColor = Theme.correctedTint
            preeditCaret.backgroundColor = resolvedMark.withAlphaComponent(0.95).cgColor
        } else {
            preeditDock.backgroundColor = Theme.preeditPillBg
            preeditCaret.backgroundColor = resolvedMark.withAlphaComponent(0.78).cgColor
        }
    }

    private static let preeditFont = Theme.font(12.5, .medium)
    private static let preeditBoldFont = Theme.font(12.5, .semibold)
    private var lastPreeditRhythm = false
    private var lastPreeditDark = false

    /// Formats the raw-key live dock: exact keys typed, 2-key breathing kerning in Xiaohe mode, and live
    /// autocorrection pinpoint highlights on slipped/omitted characters.
    private func applyPreeditText(_ text: String, fixes: [Fix] = []) {
        let isDark = traitCollection.userInterfaceStyle == .dark
        if text == preeditRaw && fixes == activeFixes && xiaoheRhythm == lastPreeditRhythm && isDark == lastPreeditDark && (text.isEmpty || preedit.text == text || preedit.attributedText?.string == text) {
            return
        }
        preeditRaw = text
        activeFixes = fixes
        lastPreeditRhythm = xiaoheRhythm
        lastPreeditDark = isDark
        let pinpoint = Self.correctionPinpoint(in: text, fixes: fixes)
        activePinpoint = pinpoint
        preeditDock.accessibilityLabel = text.isEmpty ? nil : "输入原字母 \(text)"
        if !pinpoint.isEmpty, !fixes.isEmpty {
            preeditDock.accessibilityValue = "已自动纠正：" + fixes.map { "\($0.typed) 改为 \($0.meant)" }.joined(separator: "，")
        } else {
            preeditDock.accessibilityValue = nil
        }
        updatePreeditChrome()
        guard !text.isEmpty else {
            preedit.attributedText = nil
            preedit.text = ""
            return
        }
        let font = Self.preeditFont
        let boldFont = Self.preeditBoldFont
        let baseColor = Theme.secondaryText.resolvedColor(with: traitCollection)
        let markColor = Theme.correctedMark.resolvedColor(with: traitCollection)
        let asciiLetters = text.allSatisfy { $0.isASCII && $0.isLetter }
        guard (xiaoheRhythm && asciiLetters) || !pinpoint.isEmpty else {
            preedit.attributedText = nil
            preedit.font = font
            preedit.textColor = baseColor
            preedit.text = text
            return
        }
        let attr = NSMutableAttributedString(string: text, attributes: [.font: font, .foregroundColor: baseColor])
        let len = attr.length
        if xiaoheRhythm && asciiLetters && len >= 3 {
            var i = 1
            while i < len - 1 {
                attr.addAttribute(.kern, value: 2.5, range: NSRange(location: i, length: 1))
                i += 2
            }
        }
        // Highlight an odd trailing key (mid-syllable in 2-key Xiaohe) so key parity is legible at a glance.
        if xiaoheRhythm && asciiLetters && len % 2 == 1 && !pinpoint.slipped.contains(len - 1) && !pinpoint.missingAnchors.contains(len - 1) {
            attr.addAttribute(.foregroundColor, value: markColor, range: NSRange(location: len - 1, length: 1))
        }
        for idx in pinpoint.slipped where idx >= 0 && idx < len {
            attr.addAttributes([
                .foregroundColor: markColor,
                .font: boldFont,
                .underlineStyle: NSUnderlineStyle.single.rawValue,
                .underlineColor: markColor,
            ], range: NSRange(location: idx, length: 1))
        }
        for idx in pinpoint.missingAnchors where idx >= 0 && idx < len {
            attr.addAttributes([
                .foregroundColor: markColor,
                .underlineStyle: NSUnderlineStyle.single.rawValue | NSUnderlineStyle.patternDot.rawValue,
                .underlineColor: markColor,
            ], range: NSRange(location: idx, length: 1))
        }
        preedit.attributedText = attr
    }

    override func traitCollectionDidChange(_ previous: UITraitCollection?) {
        super.traitCollectionDidChange(previous)
        if previous?.userInterfaceStyle != traitCollection.userInterfaceStyle {
            applyPreeditText(preeditRaw, fixes: activeFixes)
            updatePreeditChrome()
            let divColor = Theme.candidateDivider.resolvedColor(with: traitCollection).cgColor
            for d in dividerPool { d.backgroundColor = divColor }
            correctionBar.backgroundColor = Theme.correctedMark.resolvedColor(with: traitCollection).cgColor
            if let cancelBtn = forgetCancelButton {
                var c = cancelBtn.configuration
                c?.baseBackgroundColor = Theme.functionKey
                c?.baseForegroundColor = Theme.functionText
                cancelBtn.configuration = c
            }
            layoutClearFilament()
            cachedDivColorCG = divColor
            lastDivDark = traitCollection.userInterfaceStyle == .dark
            poolSlots = poolSlots.map { _ in nil }
            poolVisuals = poolVisuals.map { _ in nil }
            setNeedsLayout()
        }
    }

    /// The style changed (Mosto / 简洁): the colours set once at creation follow.
    func themeChanged() {
        expandButton.tintColor = Theme.secondaryText
        idleStatusLabel.textColor = Theme.secondaryText
        idleStatusLabel.font = Theme.font(12.5, .medium)
        preedit.textColor = Theme.secondaryText
        preedit.font = Theme.font(12.5, .medium)
        applyPreeditText(preeditRaw, fixes: activeFixes)
        updatePreeditChrome()
        correctionBar.backgroundColor = Theme.correctedMark.resolvedColor(with: traitCollection).cgColor
        if let cancelBtn = forgetCancelButton {
            var c = cancelBtn.configuration
            c?.baseBackgroundColor = Theme.functionKey
            c?.baseForegroundColor = Theme.functionText
            cancelBtn.configuration = c
        }
        layoutClearFilament()
        var uc = undoChip.configuration
        uc?.baseBackgroundColor = Theme.correctedTint
        uc?.baseForegroundColor = Theme.correctedMark
        undoChip.configuration = uc
        let t = undoText, spoken = undoChip.accessibilityLabel
        undoText = nil; setUndo(t, spoken: spoken)
        updateIdleControlsVisibility()
        widthCache.removeAll(keepingCapacity: true)
        cachedDivColorCG = Theme.candidateDivider.resolvedColor(with: traitCollection).cgColor
        lastDivPlain = Theme.plain
        lastDivDark = traitCollection.userInterfaceStyle == .dark
        poolSlots = poolSlots.map { _ in nil }
        poolVisuals = poolVisuals.map { _ in nil }
        setNeedsLayout()
    }

    /// 只读测试钩子：第 0 个候选当前的 caption 文本（联想态应为「联想」，候选态为纠错说明或 nil）。
    var firstCaptionForTests: String? { captionFor(0)?.string }
    /// 只读测试钩子：当前是否处于联想态。
    var predictionMarkForTests: Bool { isPrediction }
    var undoTextForTests: String? { undoText }
    func undoTapForTests() { onUndo?() }
    var correctionBarShownForTests: Bool { !correctionBar.isHidden }
    var preeditShownForTests: Bool { !preeditDock.isHidden }
    var preeditAttributedForTests: NSAttributedString? { preedit.attributedText }
    var preeditPinpointForTests: CorrectionPinpoint { activePinpoint }
    var preeditDockFrameForTests: CGRect { preeditDock.frame }
    var preeditOverflowFadeForTests: Bool { preeditClip.layer.mask === preeditFade }
    var widthCacheCountForTests: Int { widthCache.count }

    /// Offer (or withdraw, with nil) putting back keys: the ones a correction replaced, or the ones a swipe cleared.
    /// `spoken`: what VoiceOver says for it (by default, that it takes back a correction).
    func setUndo(_ typed: String?, spoken: String? = nil) {
        guard typed != undoText else { return }
        undoText = typed
        if let typed {
            var c = undoChip.configuration
            c?.attributedTitle = AttributedString(typed, attributes: AttributeContainer([.font: Theme.font(14, .semibold)]))
            undoChip.configuration = c
            undoChip.accessibilityLabel = spoken ?? "撤回纠错，恢复为 \(typed)"
            // the chip belongs to the strip's left corner: Mosto stays away while it is there
            setMosto(false)
        } else {
            setMosto(candidates.isEmpty && !typing && showsMosto)
        }
        undoChip.isHidden = typed == nil
        updateIdleControlsVisibility()
        setNeedsLayout()
    }

    var isDeleteActionActive: Bool { clearSwipeProgress > 0.005 || clearSwipeArmed }
    var isDeleteClutchEngaged: Bool { clearSwipeArmed && !clearSwipeDimContent }
    var isCursorScrubActive: Bool { cursorScrubActive }
    var isTelemetryOverlayActive: Bool { isDeleteActionActive || cursorScrubActive }

    /// Continuous delete-left swipe or held-delete clutch progress (`0...1`) drives the strip's bottom warm-amber filament
    /// and right/left ceramic HUD pills synchronously.
    func setClearProgress(_ progress: CGFloat, armed: Bool, dimContent: Bool = true,
                          deletedText: String = "", deletedCount: Int = 0, cueTitle: String = "松手清空") {
        let p = armed ? 1.0 : min(1, max(0, progress))
        let oldArmed = clearSwipeArmed
        let oldProgress = clearSwipeProgress
        let oldCount = deleteClutchCount
        let oldTitle = clearSwipeCueTitle
        clearSwipeProgress = p
        clearSwipeArmed = armed
        clearSwipeDimContent = dimContent
        clearSwipeCueTitle = cueTitle
        deleteClutchText = (armed && !dimContent) ? deletedText : ""
        deleteClutchCount = (armed && !dimContent) ? deletedCount : 0
        let a: CGFloat = dimContent ? (armed ? 0.35 : (p > 0.01 ? (1.0 - p * 0.40) : 1.0)) : 1.0
        stripBox.alpha = a
        expandButton.alpha = (armed || cursorScrubActive) ? 0 : a
        preeditDock.alpha = a
        updateIdleControlsVisibility()
        if armed != oldArmed || (p == 0 && oldProgress > 0) || deleteClutchCount != oldCount || cueTitle != oldTitle {
            setNeedsLayout()
            layoutIfNeeded()
        } else if abs(p - oldProgress) > 0.001 {
            layoutClearFilament()
        }
    }

    /// A swipe left off delete is armed: the candidates fade to show they are about to go (no animation: it follows
    /// the finger).
    func setClearPreview(_ on: Bool, cueTitle: String = "松手清空") {
        setClearProgress(on ? 1 : 0, armed: on, cueTitle: cueTitle)
    }

    /// Spacebar cursor trackpad telemetry drives the top bar ceramic HUD (left mode tag + right step/boundary readout
    /// plus bottom tracking rail) while hiding idle pills and expand affordances without layout jumps.
    func setCursorTelemetry(active: Bool, delta: Int, endStop: Int, crossedNewline: Bool) {
        let nextDelta = active ? delta : 0
        let nextStop = active ? endStop : 0
        let nextNewline = active ? crossedNewline : false
        if cursorScrubActive == active,
           cursorScrubDelta == nextDelta,
           cursorScrubEndStop == nextStop,
           cursorScrubCrossedNewline == nextNewline {
            return
        }
        cursorScrubActive = active
        cursorScrubDelta = nextDelta
        cursorScrubEndStop = nextStop
        cursorScrubCrossedNewline = nextNewline
        if !clearSwipeArmed && clearSwipeProgress <= 0.01 {
            expandButton.alpha = active ? 0 : 1
        }
        updateIdleControlsVisibility()
        setNeedsLayout()
        layoutIfNeeded()
    }

    private func layoutClearFilament() {
        let clutchEngaged = clearSwipeArmed && !clearSwipeDimContent
        let showClearOrClutch = clearSwipeArmed && forgetOverlay == nil && bounds.width > 120
        let showCursorHud = !showClearOrClutch && cursorScrubActive && forgetOverlay == nil && bounds.width > 120
        let showCue = showClearOrClutch || showCursorHud
        clearArmedPill.isHidden = !showCue
        if showCue {
            let cueText: String
            let pillFont: UIFont
            let pillW: CGFloat
            if showClearOrClutch {
                if clutchEngaged {
                    cueText = deleteClutchCount > 0 ? "逐词删 · \(deleteClutchCount)字" : "逐词删"
                    pillFont = UIFont.monospacedDigitSystemFont(ofSize: 11.5, weight: .semibold)
                } else {
                    cueText = clearSwipeCueTitle
                    pillFont = Theme.font(11.5, .semibold)
                }
                clearArmedPill.text = cueText
                clearArmedPill.font = pillFont
                let textW = ceil((cueText as NSString).size(withAttributes: [.font: pillFont]).width)
                pillW = clutchEngaged ? min(116, max(58, textW + 18)) : 66
            } else {
                if cursorScrubEndStop < 0 {
                    cueText = "已到文首"
                } else if cursorScrubEndStop > 0 {
                    cueText = "已到文末"
                } else if cursorScrubDelta < 0 {
                    cueText = "左移 \(-cursorScrubDelta) 字"
                } else if cursorScrubDelta > 0 {
                    cueText = "右移 \(cursorScrubDelta) 字"
                } else {
                    cueText = "滑移定位"
                }
                pillFont = UIFont.monospacedDigitSystemFont(ofSize: 11.5, weight: .semibold)
                clearArmedPill.text = cueText
                clearArmedPill.font = pillFont
                let textW = ceil((cueText as NSString).size(withAttributes: [.font: pillFont]).width)
                pillW = min(116, max(62, textW + 18))
            }
            let pillH = min(22, max(18, bounds.height - 16))
            clearArmedPill.frame = CGRect(
                x: bounds.width - 10 - pillW,
                y: floor((bounds.height - 2.5 - pillH) / 2),
                width: pillW,
                height: pillH
            )
            clearArmedPill.layer.cornerRadius = pillH / 2
            let useAmberHighlight = showClearOrClutch || cursorScrubEndStop != 0
            if Theme.plain {
                clearArmedPill.backgroundColor = useAmberHighlight
                    ? Theme.dyn(Theme.hex(0xE3F0FF), Theme.hex(0x162942))
                    : Theme.preeditPillBg
                clearArmedPill.textColor = useAmberHighlight ? Theme.correctedMark : Theme.keyText
            } else if useAmberHighlight {
                clearArmedPill.backgroundColor = Theme.dyn(
                    UIColor(red: 0.96, green: 0.91, blue: 0.78, alpha: 1),
                    UIColor(red: 0.28, green: 0.22, blue: 0.13, alpha: 1)
                )
                clearArmedPill.textColor = Theme.dyn(
                    UIColor(red: 0.45, green: 0.28, blue: 0.04, alpha: 1),
                    Theme.goldGlow
                )
            } else {
                clearArmedPill.backgroundColor = Theme.dyn(
                    UIColor(red: 0.92, green: 0.95, blue: 0.91, alpha: 1),
                    UIColor(red: 0.16, green: 0.21, blue: 0.17, alpha: 1)
                )
                clearArmedPill.textColor = Theme.keyText
            }
            bringSubviewToFront(clearArmedPill)
        }

        let maxPreviewW = showCue ? (clearArmedPill.frame.minX - 18) : 0
        let showPreview = showCue && (clutchEngaged || showCursorHud) && maxPreviewW >= 68
        deletePreviewPill.isHidden = !showPreview
        if showPreview {
            let previewFont = Theme.font(11.5, .medium)
            let previewString: String
            if showClearOrClutch {
                if !deleteClutchText.isEmpty {
                    let snippet = Self.abbreviated(deleteClutchText, to: 10)
                    previewString = maxPreviewW >= 172 ? "已删「\(snippet)」· 松手撤回" : "已删「\(snippet)」"
                } else {
                    previewString = "已进入逐词快删"
                }
            } else {
                if cursorScrubCrossedNewline {
                    previewString = maxPreviewW >= 120 ? "游标微调 · 换行" : "游标 · 换行"
                } else {
                    previewString = "游标微调"
                }
            }
            deletePreviewPill.text = previewString
            deletePreviewPill.font = previewFont
            let textW = ceil((previewString as NSString).size(withAttributes: [.font: previewFont]).width)
            let pillW = min(maxPreviewW, max(68, textW + 18))
            let pillH = min(22, max(18, bounds.height - 16))
            deletePreviewPill.frame = CGRect(
                x: 10,
                y: floor((bounds.height - 2.5 - pillH) / 2),
                width: pillW,
                height: pillH
            )
            deletePreviewPill.layer.cornerRadius = pillH / 2
            deletePreviewPill.backgroundColor = Theme.preeditPillBg
            deletePreviewPill.textColor = showCursorHud ? Theme.secondaryText : Theme.keyText
            bringSubviewToFront(deletePreviewPill)
        }

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if clearSwipeProgress > 0.005, bounds.width > 20 {
            let span = max(0, bounds.width - 20)
            clearFilamentTrack.isHidden = false
            clearFilamentTrack.frame = CGRect(x: 10, y: bounds.height - 1.75, width: span, height: 1.5)
            clearFilamentTrack.backgroundColor = Theme.separator.resolvedColor(with: traitCollection).withAlphaComponent(0.55).cgColor
            cursorCenterTick.isHidden = true
            clearFilament.isHidden = false
            let w = span * clearSwipeProgress
            let h: CGFloat = clearSwipeArmed ? 2.5 : 2.0
            clearFilament.frame = CGRect(x: bounds.width - 10 - w, y: bounds.height - h, width: w, height: h)
            let baseColor = Theme.plain ? Theme.correctedMark : Theme.dyn(Theme.gold, Theme.goldGlow)
            clearFilament.backgroundColor = baseColor.resolvedColor(with: traitCollection)
                .withAlphaComponent(clearSwipeArmed ? 1.0 : (0.55 + 0.45 * clearSwipeProgress)).cgColor
        } else if showCursorHud, bounds.width > 40 {
            let span = max(0, bounds.width - 20)
            clearFilamentTrack.isHidden = false
            clearFilamentTrack.frame = CGRect(x: 10, y: bounds.height - 1.75, width: span, height: 1.5)
            clearFilamentTrack.backgroundColor = Theme.separator.resolvedColor(with: traitCollection).withAlphaComponent(0.55).cgColor
            cursorCenterTick.isHidden = false
            cursorCenterTick.frame = CGRect(x: floor(bounds.width / 2 - 0.5), y: bounds.height - 4.5, width: 1.0, height: 4.5)
            cursorCenterTick.backgroundColor = Theme.secondaryText.resolvedColor(with: traitCollection).withAlphaComponent(0.45).cgColor
            clearFilament.isHidden = false
            let indW = min(44, max(24, span * 0.14))
            let indX: CGFloat
            if cursorScrubEndStop < 0 {
                indX = 10
            } else if cursorScrubEndStop > 0 {
                indX = bounds.width - 10 - indW
            } else {
                let ratio = max(-1.0, min(1.0, CGFloat(cursorScrubDelta) / 14.0))
                indX = bounds.width / 2 + ratio * ((span - indW) / 2) - indW / 2
            }
            let h: CGFloat = 2.0
            clearFilament.frame = CGRect(x: indX, y: bounds.height - h, width: indW, height: h)
            let clamped = cursorScrubEndStop != 0
            let railColor: UIColor = clamped
                ? (Theme.plain ? Theme.correctedMark : Theme.dyn(Theme.gold, Theme.goldGlow))
                : Theme.statusLedActive
            clearFilament.backgroundColor = railColor.resolvedColor(with: traitCollection)
                .withAlphaComponent(clamped ? 0.95 : 0.85).cgColor
        } else {
            clearFilament.isHidden = true
            clearFilamentTrack.isHidden = true
            cursorCenterTick.isHidden = true
        }
        CATransaction.commit()
    }

    private static func abbreviated(_ s: String, to limit: Int) -> String {
        guard s.count > limit else { return s }
        return String(s.prefix(limit / 2)) + "…" + String(s.suffix(limit - limit / 2 - 1))
    }

    var clearPreviewForTests: Bool { stripBox.alpha < 1 }
    var clearFilamentProgressForTests: CGFloat { clearSwipeProgress }
    var clearArmedCueShownForTests: Bool { clearSwipeArmed && clearSwipeDimContent && !clearArmedPill.isHidden }
    var deleteClutchCueShownForTests: Bool { clearSwipeArmed && !clearSwipeDimContent && !clearArmedPill.isHidden }
    var cursorTelemetryShownForTests: Bool { cursorScrubActive && !clearArmedPill.isHidden }
    var cursorTelemetryBoundaryForTests: Bool { cursorScrubActive && cursorScrubEndStop != 0 }
    var cursorTelemetryTextForTests: String? { (cursorScrubActive && !clearArmedPill.isHidden) ? clearArmedPill.text : nil }
    var clearArmedCueTextForTests: String? { clearArmedPill.isHidden ? nil : clearArmedPill.text }
    var clearArmedPillFrameForTests: CGRect { clearArmedPill.frame }
    var deletePreviewShownForTests: Bool { !deletePreviewPill.isHidden }
    var deletePreviewTextForTests: String? { deletePreviewPill.isHidden ? nil : deletePreviewPill.text }
    var deletePreviewPillFrameForTests: CGRect { deletePreviewPill.frame }
    var cursorModePillTextForTests: String? { (cursorScrubActive && !deletePreviewPill.isHidden) ? deletePreviewPill.text : nil }
    var stripVisibleForTests: Bool { !stripBox.isHidden }
    var clearArmedOpaqueForTests: Bool { (clearArmedPill.backgroundColor?.cgColor.alpha ?? 0) >= 0.99 }
    var idleLightHiddenForTests: Bool { lightToggleButton.isHidden }
    var idleKaomojiHiddenForTests: Bool { kaomojiButton.isHidden }
    var idleLightFrameForTests: CGRect { lightToggleButton.frame }
    var idleKaomojiFrameForTests: CGRect { kaomojiButton.frame }
    var expandButtonFrameForTests: CGRect { expandButton.frame }
    var idleLightTitleForTests: String? { lightToggleButton.title(for: .normal) }
    var idleKaomojiTitleForTests: String? { kaomojiButton.title(for: .normal) }
    var idleKaomojiHasImageForTests: Bool { kaomojiButton.image(for: .normal) != nil }
    var clearFilamentTrackShownForTests: Bool { !clearFilamentTrack.isHidden }
    var cursorCenterTickShownForTests: Bool { !cursorCenterTick.isHidden }
    var idleLightTintColorForTests: UIColor { lightToggleButton.tintColor }
    var idleHasNoQuickGridPillForTests: Bool {
        !subviews.contains { ($0 as? UIButton)?.title(for: .normal) == "9键" || ($0 as? UIButton)?.title(for: .normal) == "26键" }
    }
    var barPillsBorderlessForTests: Bool {
        preeditDock.layer.borderWidth == 0
            && clearArmedPill.layer.borderWidth == 0
            && deletePreviewPill.layer.borderWidth == 0
            && kaomojiButton.layer.borderWidth == 0
            && lightToggleButton.layer.borderWidth == 0
    }

    // MARK: VoiceOver: each laid-out candidate is a button (the strip draws plain labels and reads raw touches)

    private final class CandidateElement: UIAccessibilityElement {
        var activate: (() -> Void)?
        override func accessibilityActivate() -> Bool { activate?(); return true }
    }

    func setIdleStatusTitle(_ title: String) {
        guard idleStatusLabel.text != title else { return }
        idleStatusLabel.text = title
        if !idleStatusLabel.isHidden { setNeedsLayout() }
    }

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        if isStackedTopPreedit, !stripBox.isHidden, point.y >= 0, point.y < stripBox.frame.minY,
           point.x >= stripBox.frame.minX - 12, point.x <= stripBox.frame.maxX {
            return strip
        }
        if let hit = super.hitTest(point, with: event), hit !== self { return hit }
        if !lightToggleButton.isHidden, lightToggleButton.isUserInteractionEnabled, lightToggleButton.frame.width > 0 {
            let expanded = CGRect(x: lightToggleButton.frame.minX - 2, y: 0, width: lightToggleButton.frame.width + 4, height: bounds.height)
            if expanded.contains(point) { return lightToggleButton }
        }
        if !kaomojiButton.isHidden, kaomojiButton.isUserInteractionEnabled, kaomojiButton.frame.width > 0 {
            let expanded = CGRect(x: kaomojiButton.frame.minX - 4, y: 0, width: kaomojiButton.frame.width + 8, height: bounds.height)
            if expanded.contains(point) { return kaomojiButton }
        }
        if !isStackedTopPreedit, preeditDock.isUserInteractionEnabled, !preeditDock.isHidden, !preeditRaw.isEmpty, preeditDock.frame.width > 0 {
            let expanded = CGRect(x: preeditDock.frame.minX, y: 0, width: preeditDock.frame.width, height: bounds.height)
            if expanded.contains(point) { return preeditDock }
        }
        return super.hitTest(point, with: event)
    }

    override var accessibilityElements: [Any]? {
        get {
            if forgetOverlay != nil {
                return [forgetConfirmButton, forgetCancelButton].compactMap { $0 }
            }
            if isDeleteClutchEngaged || cursorScrubActive {
                return [deletePreviewPill, clearArmedPill].filter { !$0.isHidden }
            }
            var out: [Any] = []
            if shouldShowIdleControls {
                if !kaomojiButton.isHidden { out.append(kaomojiButton) }
                if !lightToggleButton.isHidden { out.append(lightToggleButton) }
            } else {
                let visibleIdle = idleAccessibilityViews.filter { !$0.isHidden }
                if !visibleIdle.isEmpty {
                    out.append(contentsOf: visibleIdle)
                } else if !mosto.isHidden {
                    out.append(mosto)
                }
            }
            if !undoChip.isHidden { out.append(undoChip) }
            if !preeditDock.isHidden && !preeditRaw.isEmpty { out.append(preeditDock) }
            for (i, l) in labels.enumerated() where !l.isHidden {
                let e = CandidateElement(accessibilityContainer: self)
                e.accessibilityLabel = i < candidates.count ? candidates[i].text : l.text
                if i < candidates.count, !isPrediction, let cap = Self.caption(for: candidates[i]) {
                    e.accessibilityValue = cap.string == "已纠错" ? "已纠错"
                        : "已纠错：" + candidates[i].fixes.map { "\($0.typed) 改为 \($0.meant)" }.joined(separator: "，")
                } else if isMathResult {
                    e.accessibilityValue = "心算结果"
                    e.accessibilityHint = "轻点或按空格插入"
                } else if isPrediction {
                    e.accessibilityValue = "联想，键盘猜的下一个词"
                    e.accessibilityHint = "轻点插入"
                }
                e.accessibilityTraits = .button
                if i == 0, !isPrediction { e.accessibilityHint = "首选，空格上屏" }
                e.accessibilityFrameInContainerSpace = strip.convert(l.frame, to: self)
                e.activate = { [weak self] in self?.onSelect?(i) }
                out.append(e)
            }
            if !expandButton.isHidden {
                expandButton.accessibilityLabel = (candidates.isEmpty && !gridExpanded) ? "键盘设置" : (gridExpanded ? "收起候选" : "全部候选")
                out.append(expandButton)
            }
            return out
        }
        set { }
    }

    /// VoiceOver's three-finger swipe: a screen of candidates at a time.
    override func accessibilityScroll(_ direction: UIAccessibilityScrollDirection) -> Bool {
        let page = strip.bounds.width
        guard page > 0, !stripBox.isHidden else { return false }
        let maxX = max(0, strip.contentSize.width - page)
        var x = strip.contentOffset.x
        switch direction {
        case .right, .next: x = min(maxX, x + page)
        case .left, .previous: x = max(0, x - page)
        default: return false
        }
        guard x != strip.contentOffset.x else { return false }
        strip.setContentOffset(CGPoint(x: x, y: 0), animated: false)
        UIAccessibility.post(notification: .pageScrolled, argument: nil)
        return true
    }

    @objc private func mostoTapped() { onMostoTap?() }
    @objc private func mostoDoubleTapped() { mosto.hop(); onMostoDoubleTap?() }
    @objc private func kaomojiHeld(_ g: UILongPressGestureRecognizer) {
        guard g.state == .began, !Theme.plain else { return }
        onMostoLongPress?()
    }

    func setIdleControls(enabled: Bool, night: Bool, forcedDayOnDarkGlass: Bool = false) {
        let changed = idleControlsEnabled != enabled || isNightLight != night || isForcedDayOnDarkGlass != forcedDayOnDarkGlass
        idleControlsEnabled = enabled
        isNightLight = night
        isForcedDayOnDarkGlass = forcedDayOnDarkGlass
        let fg = Theme.secondaryText.resolvedColor(with: traitCollection)
        if isNightLight {
            lightToggleButton.tintColor = Theme.plain ? fg : Theme.dyn(Theme.hex(0x784F0A), Theme.hex(0xE0BE74))
        } else {
            lightToggleButton.tintColor = isForcedDayOnDarkGlass ? Theme.hex(0xEFECE6, 0.92) : fg
        }
        updateIdleControlsVisibility()
        if changed { setNeedsLayout() }
    }

    /// R95 minimalist top bar: idle bar stays pure glass with only the far-right classic gear (`expandButton`).
    /// Mosto lives on the bottom row as the unified Emoji / Kaomoji / Settings super-key.
    private var shouldShowIdleControls: Bool { false }

    private func updateIdleControlsVisibility() {
        let show = shouldShowIdleControls
        kaomojiButton.isHidden = !show
        kaomojiButton.isUserInteractionEnabled = show
        lightToggleButton.isHidden = !show
        lightToggleButton.isUserInteractionEnabled = show
    }

    private func layoutIdleControls(height h: CGFloat, edgeAlign: CGFloat) {
        updateIdleControlsVisibility()
        guard shouldShowIdleControls else { return }

        let pillH = min(28, max(24, h - 12))
        let pillY = floor((h - pillH) / 2)
        let fg = Theme.secondaryText.resolvedColor(with: traitCollection)

        let kaomojiSlotW: CGFloat = 38
        let kaomojiSlotX = expandButton.frame.minX - 6 - kaomojiSlotW

        if Theme.plain {
            kaomojiButton.configuration = nil
            kaomojiButton.setImage(nil, for: .normal)
            kaomojiButton.setTitle("^_^", for: .normal)
            kaomojiButton.titleLabel?.font = Theme.font(12.5, .medium)
            kaomojiButton.setTitleColor(fg, for: .normal)
            kaomojiButton.backgroundColor = Theme.preeditPillBg
            kaomojiButton.layer.cornerRadius = pillH / 2
            kaomojiButton.layer.borderWidth = 0
            kaomojiButton.frame = CGRect(x: kaomojiSlotX, y: pillY, width: kaomojiSlotW, height: pillH)
            kaomojiButton.accessibilityLabel = "颜文字"
            kaomojiButton.accessibilityHint = "轻点打开颜文字"
            bringSubviewToFront(kaomojiButton)
        } else {
            kaomojiButton.configuration = nil
            kaomojiButton.setTitle(nil, for: .normal)
            kaomojiButton.setImage(nil, for: .normal)
            kaomojiButton.backgroundColor = .clear
            kaomojiButton.layer.borderWidth = 0
            kaomojiButton.frame = CGRect(x: kaomojiSlotX, y: 0, width: kaomojiSlotW, height: h)
            kaomojiButton.accessibilityLabel = "Mosto 颜文字"
            kaomojiButton.accessibilityHint = "轻点选颜文字，按住让 Mosto 打哈欠"
            bringSubviewToFront(mosto)
            bringSubviewToFront(kaomojiButton)
        }

        let lightW: CGFloat = 34
        let lightX = kaomojiSlotX - 6 - lightW
        lightToggleButton.configuration = nil
        lightToggleButton.setTitle(nil, for: .normal)
        lightToggleButton.setImage(Self.idleSymbol(isNightLight ? "moon.fill" : "sun.max.fill"), for: .normal)
        if isNightLight {
            lightToggleButton.tintColor = Theme.plain ? fg : Theme.dyn(Theme.hex(0x784F0A), Theme.hex(0xE0BE74))
        } else {
            lightToggleButton.tintColor = isForcedDayOnDarkGlass ? Theme.hex(0xEFECE6, 0.92) : fg
        }
        lightToggleButton.backgroundColor = Theme.preeditPillBg
        lightToggleButton.layer.cornerRadius = pillH / 2
        lightToggleButton.layer.borderWidth = 0
        lightToggleButton.frame = CGRect(x: lightX, y: pillY, width: lightW, height: pillH)
        lightToggleButton.accessibilityLabel = "切换日光与夜灯"
        lightToggleButton.accessibilityValue = isNightLight ? "当前夜灯" : "当前日光"
        lightToggleButton.accessibilityHint = "轻点切换键盘光线"
        bringSubviewToFront(lightToggleButton)
    }

    private var preeditDockWanted: Bool {
        !preeditRaw.isEmpty && !isPrediction && (showsPreedit || gridExpanded)
    }

    /// Immediately show typed keys in the leading single-row live keystroke dock (0 ms, 0 XPC).
    func setPreedit(_ text: String) {
        let changed = preeditRaw != text || !activeFixes.isEmpty
        if changed { applyPreeditText(text, fixes: []) }
        let show = preeditDockWanted
        if preeditDock.isHidden != !show || changed {
            preeditDock.isHidden = !show
            setNeedsLayout()
        }
    }

    /// `prediction`: the row shows next-word suggestions (联想) rather than candidates for typed keys.
    func update(preedit text: String, candidates: [Candidate], prediction: Bool = false, mathResult: Bool = false) {
        let firstFixes = (!prediction && !mathResult && candidates.first?.corrected == true) ? candidates[0].fixes : []
        if preeditRaw != text || activeFixes != firstFixes {
            applyPreeditText(text, fixes: firstFixes)
        }
        // another list (a new key, a commit): the row starts from the beginning again; the same list (the same keys
        // decoded once more) leaves it where the finger put it
        let changed = prediction != isPrediction || mathResult != isMathResult || candidates.count != self.candidates.count
            || !zip(candidates, self.candidates).allSatisfy { $0.text == $1.text }
        self.candidates = candidates
        isPrediction = prediction
        isMathResult = mathResult
        // widths are measured again from the cache (captions can change with the same words)
        widths = []
        if widthCache.count > 1500 { widthCache.removeAll(keepingCapacity: true) }
        if changed, strip.contentOffset != .zero {
            inUpdate = true
            strip.setContentOffset(.zero, animated: false)
            inUpdate = false
        }
        let busy = !candidates.isEmpty
        if !busy && forgetOverlay != nil { dismissForget() }
        setMosto(!busy && !typing && showsMosto && undoText == nil)
        preeditDock.isHidden = !preeditDockWanted
        updateIdleControlsVisibility()
        setNeedsLayout()
        layoutIfNeeded()
    }

    /// Mosto steps aside the moment typing starts (the strip is for candidates) and comes back only when the
    /// keyboard has been idle a moment, fading in rather than popping up — never flickering between words.
    /// Keys are being composed (the candidates may not have arrived yet): Mosto stays out of the way.
    var typing = false {
        didSet {
            if typing != oldValue {
                setMosto(!typing && candidates.isEmpty && showsMosto && undoText == nil)
                updateIdleControlsVisibility()
                setNeedsLayout()
            }
        }
    }

    /// Mosto is (about to be) shown or put away — his night light follows him.
    var onMostoShown: ((Bool) -> Void)?

    /// Stop every timer owned by the candidate strip and Mosto when the keyboard is dismissed.
    func pauseTimers() {
        mostoTimer?.invalidate(); mostoTimer = nil
        longPressTimer?.invalidate(); longPressTimer = nil
        forgetTimer?.invalidate(); forgetTimer = nil
        mosto.pauseTimers()
    }

    private func setMosto(_ on: Bool) {
        // R95: Mosto moved to the bottom-row super-key; top bar stays clean and never shows a duplicate Mosto icon.
        mostoWanted = false
        mostoTimer?.invalidate(); mostoTimer = nil
        mosto.layer.removeAllAnimations()
        mosto.isHidden = true
        updateIdleControlsVisibility()
        onMostoShown?(on)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let h = bounds.height
        let sidePad: CGFloat = bounds.width > 500 ? Metrics.sideInsetLandscape : Metrics.sideInset
        let edgeAlign = sidePad + Metrics.gapX / 2
        if let overlay = forgetOverlay {
            isStackedTopPreedit = false
            overlay.frame = bounds
            stripBox.isHidden = true
            preeditDock.isHidden = true
            expandButton.isHidden = true
            undoChip.isHidden = true
            mosto.isHidden = true
            clearArmedPill.isHidden = true
            deletePreviewPill.isHidden = true
            idleStatusLabel.isHidden = true
            CATransaction.begin(); CATransaction.setDisableActions(true)
            idleBottomHairline.isHidden = true
            CATransaction.commit()
            layoutIdleControls(height: h, edgeAlign: edgeAlign)
            let pillH = min(30, max(24, h - 10))
            let y = floor((h - pillH) / 2)
            if let cancelBtn = forgetCancelButton {
                let cFit = cancelBtn.sizeThatFits(CGSize(width: 100, height: pillH))
                let cancelW = min(68, max(52, ceil(cFit.width)))
                cancelBtn.frame = CGRect(x: max(10, bounds.width - 10 - cancelW), y: y, width: cancelW, height: pillH)
                if let confirmBtn = forgetConfirmButton {
                    let maxConfirmW = max(80, cancelBtn.frame.minX - 18)
                    let mFit = confirmBtn.sizeThatFits(CGSize(width: maxConfirmW, height: pillH))
                    let confirmW = min(maxConfirmW, ceil(mFit.width))
                    confirmBtn.frame = CGRect(x: 10, y: y, width: confirmW, height: pillH)
                }
            }
            bringSubviewToFront(overlay)
            layoutClearFilament()
            return
        }
        let hideChromeForHud = isDeleteClutchEngaged || cursorScrubActive
        undoChip.isHidden = undoText == nil || hideChromeForHud
        preeditDock.isHidden = !preeditDockWanted || !undoChip.isHidden || hideChromeForHud
        mosto.isHidden = !mostoWanted || hideChromeForHud
        let stackedTopPreedit = !preeditDock.isHidden && !preeditRaw.isEmpty && !gridExpanded && undoChip.isHidden && !hideChromeForHud && h >= 46
        isStackedTopPreedit = stackedTopPreedit
        preeditDock.isUserInteractionEnabled = !stackedTopPreedit
        preeditDock.isAccessibilityElement = !stackedTopPreedit
        let stripY: CGFloat = stackedTopPreedit ? (h >= 50 ? 19 : 17) : 0
        let expandW: CGFloat = 34
        expandButton.frame = CGRect(x: bounds.width - edgeAlign - expandW, y: stripY, width: expandW, height: max(0, h - stripY))
        let showIdleAnchor = window != nil && candidates.isEmpty && !typing && undoChip.isHidden && !gridExpanded && !isTelemetryOverlayActive && forgetOverlay == nil && bounds.width > 200 && !(idleStatusLabel.text ?? "").isEmpty
        idleStatusLabel.isHidden = !showIdleAnchor
        if showIdleAnchor {
            idleStatusLabel.textColor = Theme.secondaryText
            idleStatusLabel.frame = CGRect(x: 18, y: floor((h - 18) / 2), width: max(0, expandButton.frame.minX - 26), height: 18)
        }
        CATransaction.begin(); CATransaction.setDisableActions(true)
        idleBottomHairline.isHidden = !showIdleAnchor
        if showIdleAnchor {
            idleBottomHairline.backgroundColor = Theme.candidateDivider.resolvedColor(with: traitCollection).withAlphaComponent(0.55).cgColor
            idleBottomHairline.frame = CGRect(x: 16, y: max(0, h - 0.5), width: max(0, bounds.width - 32), height: 0.5)
        }
        CATransaction.commit()
        let mSize = min(28, max(24, h - 12))
        let mostoSlotW: CGFloat = 38
        let mostoSlotX = expandButton.frame.minX - 6 - mostoSlotW
        mosto.frame = CGRect(x: floor(mostoSlotX + (mostoSlotW - mSize) / 2), y: floor((h - mSize) / 2), width: mSize, height: mSize)
        layoutIdleControls(height: h, edgeAlign: edgeAlign)
        // Start at 12pt so Candidate #1 cleanly clears iOS 26/27 Liquid Glass rounded corners.
        var lead: CGFloat = 12
        if !undoChip.isHidden {
            let sz = undoChip.sizeThatFits(CGSize(width: 200, height: h))
            undoChip.frame = CGRect(x: 12, y: (h - sz.height) / 2, width: sz.width, height: sz.height)
            lead = undoChip.frame.maxX + 6
            preeditDock.frame = .zero
        } else if !preeditDock.isHidden, !preeditRaw.isEmpty {
            let measuredW: CGFloat
            if let attr = preedit.attributedText, attr.length > 0 {
                measuredW = ceil(attr.size().width) + 2
            } else {
                measuredW = ceil((preeditRaw as NSString).size(withAttributes: [.font: preedit.font ?? Theme.font(12.5, .medium)]).width) + 2
            }
            let textW = measuredW
            if stackedTopPreedit {
                // Mainstream commercial borderless top preedit: clears iOS 26 28pt top-left Liquid Glass bezel
                // at (x = 18, y = 3), aligning first letter optically with Candidate #1 text directly below.
                let dockH: CGFloat = h >= 50 ? 16 : 15
                let dockY: CGFloat = h >= 50 ? 3 : 2
                let caretW: CGFloat = 1.5, caretGap: CGFloat = 2.5, padH: CGFloat = 2
                let caretH: CGFloat = 10
                let maxPillW = max(80, bounds.width - edgeAlign - 38)
                let neededW = textW + padH * 2 + caretW + caretGap + 4
                let pillW = min(max(36, neededW), maxPillW)
                preeditDock.layer.cornerRadius = 0
                preeditDock.frame = CGRect(x: 18, y: dockY, width: pillW, height: dockH)
                let maxInner = max(12, pillW - padH * 2 - caretW - caretGap)
                CATransaction.begin(); CATransaction.setDisableActions(true)
                if textW > maxInner {
                    preeditClip.frame = CGRect(x: padH, y: 0, width: maxInner, height: dockH)
                    preedit.frame = CGRect(x: maxInner - textW, y: 0, width: textW, height: dockH)
                    preeditFade.frame = preeditClip.bounds
                    preeditFade.locations = [0, NSNumber(value: Double(min(0.22, 16 / maxInner))), 1]
                    if preeditClip.layer.mask !== preeditFade { preeditClip.layer.mask = preeditFade }
                    preeditCaret.frame = CGRect(x: preeditClip.frame.maxX + caretGap, y: (dockH - caretH) / 2, width: caretW, height: caretH)
                } else {
                    if preeditClip.layer.mask != nil { preeditClip.layer.mask = nil }
                    let startX = padH
                    preeditClip.frame = CGRect(x: startX, y: 0, width: textW, height: dockH)
                    preedit.frame = CGRect(x: 0, y: 0, width: textW, height: dockH)
                    preeditCaret.frame = CGRect(x: startX + textW + caretGap, y: (dockH - caretH) / 2, width: caretW, height: caretH)
                }
                updatePreeditChrome()
                CATransaction.commit()
            } else {
                let pillH = min(26, max(20, h - 14))
                let pillW: CGFloat
                if gridExpanded {
                    pillW = max(60, expandButton.frame.minX - 16)
                } else {
                    let maxPillW = min(110, floor(bounds.width * 0.28))
                    pillW = min(max(30, textW + 18), maxPillW)
                }
                preeditDock.layer.cornerRadius = pillH / 2
                preeditDock.frame = CGRect(x: 10, y: (h - pillH) / 2, width: pillW, height: pillH)
                lead = preeditDock.frame.maxX + 6

                let caretW: CGFloat = 1.5, caretGap: CGFloat = 2.0, padH: CGFloat = 7
                let maxInner = max(8, pillW - padH * 2 - caretW - caretGap)
                CATransaction.begin(); CATransaction.setDisableActions(true)
                if textW > maxInner {
                    preeditClip.frame = CGRect(x: padH, y: 0, width: maxInner, height: pillH)
                    preedit.frame = CGRect(x: maxInner - textW, y: 0, width: textW, height: pillH)
                    preeditFade.frame = preeditClip.bounds
                    preeditFade.locations = [0, NSNumber(value: Double(min(0.30, 12 / maxInner))), 1]
                    if preeditClip.layer.mask !== preeditFade { preeditClip.layer.mask = preeditFade }
                    preeditCaret.frame = CGRect(x: preeditClip.frame.maxX + caretGap, y: (pillH - 12) / 2, width: caretW, height: 12)
                } else {
                    if preeditClip.layer.mask != nil { preeditClip.layer.mask = nil }
                    let startX = gridExpanded ? (padH + 3) : floor((pillW - (textW + caretGap + caretW)) / 2)
                    preeditClip.frame = CGRect(x: startX, y: 0, width: textW, height: pillH)
                    preedit.frame = CGRect(x: 0, y: 0, width: textW, height: pillH)
                    preeditCaret.frame = CGRect(x: startX + textW + caretGap, y: (pillH - 12) / 2, width: caretW, height: 12)
                }
                updatePreeditChrome()
                CATransaction.commit()
            }
        } else {
            preeditDock.frame = .zero
        }
        layoutClearFilament()
        let expandMinX = expandButton.isHidden ? (bounds.width - edgeAlign) : (expandButton.frame.minX - 4)
        let rightLimit = clearArmedPill.isHidden ? expandMinX : min(expandMinX, clearArmedPill.frame.minX - 6)
        let box = CGRect(x: lead, y: stripY, width: max(0, rightLimit - lead), height: max(0, h - stripY))
        if stripBox.frame != box { stripBox.frame = box }
        let inner = CGRect(origin: .zero, size: box.size)
        if strip.frame != inner { strip.frame = inner }
        // nothing to show: the strip takes no touches (or when grid is open and live preedit dock replaces duplicate row-1 strip)
        let hideStripForGridDock = gridExpanded && !preeditDock.isHidden && !preeditRaw.isEmpty
        stripBox.isHidden = (candidates.isEmpty && !typing) || hideStripForGridDock || hideChromeForHud
        layoutCandidates()
    }

    /// Keep the candidate strip pure and high-density while composing (zero jr->ke / 原键 clutter).
    /// Only prediction mode keeps the subtle "联想" marker on slot 0 (or "心算" for trailing arithmetic).
    private func captionFor(_ i: Int) -> NSAttributedString? {
        if isMathResult {
            return i == 0 ? NSAttributedString(string: "心算", attributes: [.font: Self.fixFont, .foregroundColor: Theme.correctedMark]) : nil
        }
        if isPrediction {
            return i == 0 ? NSAttributedString(string: "联想", attributes: [.font: Self.fixFont, .foregroundColor: Theme.secondaryText]) : nil
        }
        return nil
    }

    /// The candidate's text as the label draws it: with its caption under it (portrait), or beside it on the same
    /// baseline, 4 pt after it (landscape, where the strip has no room for two lines).
    private func labelText(_ c: Candidate, caption cap: NSAttributedString, inline: Bool) -> NSAttributedString {
        let para = NSMutableParagraphStyle()
        para.alignment = .center
        let capm = NSMutableAttributedString(attributedString: cap)
        if inline {
            let t = NSMutableAttributedString(string: c.text, attributes: [.font: Self.font, .foregroundColor: Theme.candidateText, .paragraphStyle: para])
            if t.length > 0 { t.addAttribute(.kern, value: 4, range: NSRange(location: t.length - 1, length: 1)) }
            capm.addAttribute(.paragraphStyle, value: para, range: NSRange(location: 0, length: capm.length))
            t.append(capm)
            return t
        }
        para.lineSpacing = -1
        let t = NSMutableAttributedString(string: c.text + "\n", attributes: [.font: Self.font, .foregroundColor: Theme.candidateText, .paragraphStyle: para])
        capm.addAttribute(.paragraphStyle, value: para, range: NSRange(location: 0, length: capm.length))
        t.append(capm)
        return t
    }

    private static func attrs(isFirst: Bool, compact: Bool = false) -> [NSAttributedString.Key: Any] {
        let key = (Theme.plain ? 2 : 0) + (isFirst ? 1 : 0) + (compact ? 4 : 0)
        if let cached = fontAttrCache[key] { return cached }
        let built: [NSAttributedString.Key: Any] = [.font: compact ? (isFirst ? compactFirstFont : compactFont) : (isFirst ? firstFont : font)]
        fontAttrCache[key] = built
        return built
    }

    private static func fastTextWidth(_ text: String, isFirst: Bool, plain: Bool, compact: Bool = false) -> CGFloat? {
        let tableKey = (plain ? 2 : 0) + (isFirst ? 1 : 0) + (compact ? 4 : 0)
        let table: FontMetricsTable
        if let cached = widthTables[tableKey] {
            table = cached
        } else {
            let a = attrs(isFirst: isFirst, compact: compact)
            let cjk = ("汉" as NSString).size(withAttributes: a).width
            let mid = ("·" as NSString).size(withAttributes: a).width
            var ascii = [CGFloat](repeating: 0, count: 95)
            for code in 0x20...0x7E {
                let s = String(UnicodeScalar(code)!) as NSString
                ascii[code - 0x20] = s.size(withAttributes: a).width
            }
            table = FontMetricsTable(cjk: cjk, middot: mid, ascii: ascii)
            widthTables[tableKey] = table
        }
        var sum: CGFloat = 0
        for scalar in text.unicodeScalars {
            let v = scalar.value
            if v >= 0x4E00 && v <= 0x9FFF {
                sum += table.cjk
            } else if v >= 0x20 && v <= 0x7E {
                sum += table.ascii[Int(v - 0x20)]
            } else if v == 0x00B7 {
                sum += table.middot
            } else {
                return nil
            }
        }
        return sum
    }

    /// Width of candidate `i` (cached by text, slot-0 weight, and caption): compact 14pt padding for 4-6 visible candidates.
    private func measure(_ i: Int, caption cap: NSAttributedString?, inline: Bool) -> CGFloat {
        let c = candidates[i]
        let isFirst = i == 0 && !isPrediction
        let capStr = cap?.string ?? ""
        let compact = compactStrip && cap == nil
        let key = WidthKey(text: c.text, caption: capStr, isFirst: isFirst, inline: inline, compact: compact)
        if let w = widthCache[key] { return w }
        let textW = Self.fastTextWidth(c.text, isFirst: isFirst, plain: Theme.plain, compact: compact)
            ?? (c.text as NSString).size(withAttributes: Self.attrs(isFirst: isFirst, compact: compact)).width
        let w: CGFloat
        if let cap {
            let capW = cap.size().width
            w = inline ? max(38, ceil(textW + 4 + capW) + 16) : max(38, ceil(max(textW, capW)) + 16)
        } else {
            w = max(38, ceil(textW) + (isFirst ? 16 : 14))
        }
        widthCache[key] = w
        return w
    }

    /// Lay the row out from its start to 1.6 screens past what is shown (the rest only as the finger gets there:
    /// a single syllable can have hundreds of candidates). Labels & dividers are pooled and reused.
    private func layoutCandidates() {
        let viewW = strip.bounds.width
        let rowH = strip.bounds.height
        let compact = compactStrip
        if compact != lastCompactStrip { lastCompactStrip = compact; widths = [] }   // measured in the other size
        let tightVertical = compact || isStackedTopPreedit
        let topY: CGFloat = tightVertical ? 2 : 4
        let labelH: CGFloat = tightVertical ? max(18, rowH - 4) : max(18, rowH - 8)
        let inline = rowH < Self.twoLineHeight
        let need = strip.contentOffset.x + max(viewW, 1) * 1.6
        let pressed = gesture.highlighted
        let plain = Theme.plain
        let dark = traitCollection.userInterfaceStyle == .dark
        let refreshDivColor = cachedDivColorCG == nil || plain != lastDivPlain || dark != lastDivDark
        let divColor: CGColor
        if refreshDivColor {
            divColor = Theme.candidateDivider.resolvedColor(with: traitCollection).cgColor
            cachedDivColorCG = divColor
            lastDivPlain = plain
            lastDivDark = dark
        } else {
            divColor = cachedDivColorCG!
        }
        let divH: CGFloat = min(15, max(10, labelH * 0.45))
        let divY: CGFloat = (rowH - divH) / 2
        var x: CGFloat = 0
        var n = 0
        var showCorrectionBar = false
        var correctionFrame = CGRect.zero
        CATransaction.begin(); CATransaction.setDisableActions(true)
        while n < candidates.count && (x < need || n == 0) {
            let cap = captionFor(n)
            let w: CGFloat
            if n < widths.count { w = widths[n] } else { w = measure(n, caption: cap, inline: inline); widths.append(w) }
            if pool.count <= n {
                let l = UILabel()
                l.font = Self.font
                l.textAlignment = .center
                l.lineBreakMode = .byTruncatingTail
                l.layer.cornerRadius = 9
                l.layer.cornerCurve = .continuous
                l.clipsToBounds = true
                strip.addSubview(l)
                pool.append(l)
                poolSlots.append(nil)
                poolVisuals.append(nil)
            }
            let l = pool[n]
            if l.isHidden { l.isHidden = false }
            let frame = CGRect(x: x, y: topY, width: w, height: labelH)
            if l.frame != frame { l.frame = frame }
            let c = candidates[n]
            let isFirst = n == 0 && !isPrediction
            let slotKey = PoolSlotKey(text: c.text, caption: cap?.string ?? "", isFirst: isFirst, inline: inline, plain: plain, dark: dark, compact: compact)
            if poolSlots[n] != slotKey {
                poolSlots[n] = slotKey
                l.textColor = Theme.candidateText
                l.font = compact && cap == nil ? (isFirst ? Self.compactFirstFont : Self.compactFont) : (isFirst ? Self.firstFont : Self.font)
                if let cap {
                    l.numberOfLines = inline ? 1 : 2
                    l.attributedText = labelText(c, caption: cap, inline: inline)
                } else {
                    l.numberOfLines = 1
                    l.attributedText = nil
                    l.text = c.text
                }
            }
            // Clean, restrained focus highlight on slot 0 (spacebar target); zero text noise.
            let isFirstAccent = isFirst && (c.corrected || isMathResult)
            let bgKind: UInt8 = n == pressed ? 1 : (isFirstAccent ? 3 : ((isFirst || (isMathResult && n == 0)) ? 2 : 0))
            let visKey = PoolVisualKey(bgKind: bgKind, plain: plain, dark: dark)
            if poolVisuals[n] != visKey {
                poolVisuals[n] = visKey
                switch bgKind {
                case 1: l.backgroundColor = Theme.plain ? Theme.keyPressed : Theme.functionKey
                case 3: l.backgroundColor = Theme.correctedTint
                case 2: l.backgroundColor = Theme.firstCandidateTint
                default: l.backgroundColor = .clear
                }
            }
            if isFirst && c.corrected {
                let barW: CGFloat = min(14, max(8, w - 16))
                showCorrectionBar = true
                correctionFrame = CGRect(x: x + (w - barW) / 2, y: topY + labelH - 3, width: barW, height: 2)
            }
            if n > 0 {
                let di = n - 1
                let d: CALayer
                var divCreated = false
                if dividerPool.count <= di {
                    let layer = CALayer()
                    layer.backgroundColor = divColor
                    strip.layer.addSublayer(layer)
                    dividerPool.append(layer)
                    d = layer
                    divCreated = true
                } else {
                    d = dividerPool[di]
                }
                let hideDiv = (n == 1 && !isPrediction) || n == pressed || (n - 1) == pressed
                if d.isHidden != hideDiv { d.isHidden = hideDiv }
                if !hideDiv {
                    if refreshDivColor && !divCreated { d.backgroundColor = divColor }
                    let dFrame = CGRect(x: x - 0.25, y: divY, width: 0.5, height: divH)
                    if d.frame != dFrame { d.frame = dFrame }
                }
            }
            x += w
            n += 1
        }
        let usedDivs = max(0, n - 1)
        if dividerPool.count > usedDivs {
            for d in dividerPool.dropFirst(usedDivs) where !d.isHidden { d.isHidden = true }
        }
        if correctionBar.isHidden != !showCorrectionBar { correctionBar.isHidden = !showCorrectionBar }
        if showCorrectionBar {
            correctionBar.backgroundColor = Theme.correctedMark.resolvedColor(with: traitCollection).cgColor
            correctionBar.frame = correctionFrame
        }
        CATransaction.commit()
        if visibleCount != n || labels.count != n {
            for l in pool.dropFirst(n) where !l.isHidden { l.isHidden = true }
            labels = Array(pool.prefix(n))
        }
        visibleCount = n
        // the rest is still to be laid out: the row is as long as they would make it on average; exact once laid out
        let total = n == candidates.count || n == 0 ? x : x + CGFloat(candidates.count - n) * (x / CGFloat(n))
        let size = CGSize(width: total, height: rowH)
        if strip.contentSize != size { strip.contentSize = size }
        // ⌄: there are candidates past the edge (the full grid shows them all)
        let idleGear = candidates.isEmpty && !typing && undoText == nil && !gridExpanded && window != nil
        let sym = idleGear ? "gearshape" : (gridExpanded ? "chevron.up" : "chevron.down")
        let symKey = "\(sym)_\(idleGear ? 1 : 0)_\(gridExpanded ? 1 : 0)"
        if symKey != lastExpandSym {
            lastExpandSym = symKey
            let img = Self.expandImages[symKey] ?? {
                let cfg = UIImage.SymbolConfiguration(pointSize: idleGear ? 15 : 16, weight: gridExpanded ? .semibold : .regular)
                let rendered = UIImage(systemName: sym, withConfiguration: cfg)
                if let rendered { Self.expandImages[symKey] = rendered }
                return rendered
            }()
            expandButton.setImage(img, for: .normal)
        }
        if gridExpanded != lastExpandExpanded {
            lastExpandExpanded = gridExpanded
            expandButton.tintColor = gridExpanded ? Theme.candidateText : Theme.secondaryText
            expandButton.backgroundColor = gridExpanded ? Theme.functionKey.withAlphaComponent(0.45) : .clear
            expandButton.layer.cornerRadius = 14
        }
        let hideExpand = isDeleteClutchEngaged || cursorScrubActive || !((total > viewW + 0.5 && !isPrediction) || gridExpanded || idleGear)
        if expandButton.isHidden != hideExpand { expandButton.isHidden = hideExpand }
        updateFade()
    }

    /// 12 pt fades at the edges where the row goes on (the right edge while more follow, the left once scrolled):
    /// the candidates thin out into the strip's own background — no colour, no shadow.
    private func updateFade() {
        let w = stripBox.bounds.width
        let x = strip.contentOffset.x
        let left = x > 0.5
        let right = x + w < strip.contentSize.width - 0.5
        guard w > 24, left || right, !stripBox.isHidden else {
            if stripBox.layer.mask != nil { stripBox.layer.mask = nil }
            return
        }
        CATransaction.begin(); CATransaction.setDisableActions(true)
        fade.frame = stripBox.bounds
        let eLeft = Double(min(0.16, 14 / w))
        let eRight = Double(min(0.22, 22 / w))
        fade.locations = [0, NSNumber(value: left ? eLeft : 0), NSNumber(value: right ? 1 - eRight : 1), 1]
        if stripBox.layer.mask !== fade { stripBox.layer.mask = fade }
        CATransaction.commit()
    }

    // MARK: Scrolling

    private var inUpdate = false

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        guard !inUpdate else { return }
        // less than a screen laid out ahead of what is shown: lay out the next
        let laidEnd = widths.prefix(visibleCount).reduce(0, +)
        if visibleCount < candidates.count, laidEnd - (scrollView.contentOffset.x + scrollView.bounds.width) < scrollView.bounds.width {
            layoutCandidates()
        } else {
            updateFade()
        }
    }

    private var didTriggerPullDown = false

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool {
        true
    }

    @objc private func stripPanned(_ g: UIPanGestureRecognizer) {
        if g.state == .began || g.state == .ended || g.state == .cancelled {
            didTriggerPullDown = false
        }
        let tr = g.translation(in: stripBox)
        if g.state == .changed,
           !didTriggerPullDown,
           !candidates.isEmpty,
           !gridExpanded,
           !isTelemetryOverlayActive,
           forgetOverlay == nil,
           tr.y > 22,
           tr.y > abs(tr.x) * 1.45 {
            didTriggerPullDown = true
            stripScrollBegan()
            onExpand?()
            return
        }
        if abs(tr.x) > 22 { stripScrollBegan() }
    }

    /// Deterministic pull-down gesture check for CI tests: returns true when downward drag opens the grid.
    func triggerPullDownForTests(dx: CGFloat, dy: CGFloat) -> Bool {
        guard !candidates.isEmpty, !gridExpanded, !isTelemetryOverlayActive, forgetOverlay == nil else { return false }
        if dy > 22 && dy > abs(dx) * 1.45 {
            onExpand?()
            return true
        }
        return false
    }

    /// The strip began to scroll under the finger: no tap, no hold.
    private func stripScrollBegan() {
        if gesture.scrollBegan() {
            longPressTimer?.invalidate()
            setNeedsLayout()
        }
    }

    // MARK: Touches (tap, slide, hold: StripGesture)

    /// The candidate under a point of this view (an index into the full list), where the row shows it.
    private func candidateIndex(at p: CGPoint) -> Int? {
        let q = convert(p, to: strip)
        let leftSlop: CGFloat = (showsPreedit && !preeditDock.isHidden && !isStackedTopPreedit) ? 4 : 12
        let minY: CGFloat = isStackedTopPreedit ? -(stripBox.frame.minY + 2) : -16
        guard q.y >= minY, q.x >= strip.bounds.minX - leftSlop, q.x < strip.bounds.maxX else { return nil }
        if let exact = labels.firstIndex(where: { ($0.frame.minX - 6) <= q.x && q.x < ($0.frame.maxX + 6) }) {
            return exact
        }
        if !labels.isEmpty {
            if q.x <= labels[0].frame.maxX + 10 { return 0 }
            // Fallback to nearest visible candidate within 12 pt gap so taps on inter-item spacing never miss.
            var best: (idx: Int, dist: CGFloat)?
            for (i, l) in labels.enumerated() where !l.isHidden {
                let d = q.x < l.frame.minX ? (l.frame.minX - q.x) : (q.x > l.frame.maxX ? (q.x - l.frame.maxX) : 0)
                if d <= 12, best == nil || d < best!.dist { best = (i, d) }
            }
            if let best { return best.idx }
        }
        return typing && labels.isEmpty && p.x < 180 ? 0 : nil
    }

    func stripTouch(_ phase: TouchSample.Phase, at p: CGPoint, time: CFTimeInterval) {
        switch phase {
        case .began:
            let idx = candidateIndex(at: p)
            let text = idx.flatMap { $0 < candidates.count ? candidates[$0].text : "" }
            // a finger that lands while the row is still gliding only stops it
            let gliding = benchGliding || ((strip.glidingAtDown || strip.isDecelerating) && strip.contentOffset.x > 24 && abs(strip.panGestureRecognizer.velocity(in: strip).x) > 120)
            gesture.begin(index: idx, text: text, at: p, time: time, stoppingScroll: gliding, canHold: !isPrediction)
            longPressTimer?.invalidate()
            if idx != nil, !isPrediction, !gliding, !benchTouches {
                // in the common run-loop modes: it fires while the scroll view tracks the finger too
                let t = Timer(timeInterval: StripGesture.holdTime, repeats: false) { [weak self] _ in
                    guard let self else { return }
                    self.holdDue(at: self.gesture.began + StripGesture.holdTime)
                }
                RunLoop.main.add(t, forMode: .common)
                longPressTimer = t
            }
            setNeedsLayout()
        case .moved:
            if hypot(p.x - gesture.start.x, p.y - gesture.start.y) > 22, gesture.move(to: p) {
                longPressTimer?.invalidate()
                setNeedsLayout()
            }
        case .ended:
            longPressTimer?.invalidate()
            let idx = candidateIndex(at: p)
            let wasDown = gesture.down, wasSlid = gesture.slid, wasHeld = gesture.held
            var chosen = gesture.end(index: gesture.index, currentText: gesture.text).map { idx ?? $0 }
            // If candidates finished laying out between .began and .ended (ultra-fast tap right after typing),
            // commit the candidate now under the finger instead of dropping the tap.
            if chosen == nil, !benchTouches, wasDown, !wasSlid, !wasHeld, let endIdx = idx, endIdx < candidates.count {
                chosen = endIdx
            }
            setNeedsLayout()
            if let chosen { onSelect?(chosen) }
        case .cancelled:
            longPressTimer?.invalidate()
            if !benchTouches, !gesture.slid, !gesture.held, time - gesture.began < 0.35, let c = gesture.end(index: gesture.index, currentText: gesture.text).map({ candidateIndex(at: p) ?? $0 }) { onSelect?(c) } else { gesture.cancel() }
            setNeedsLayout()
        }
    }

    private func holdDue(at t: CFTimeInterval) {
        guard let i = gesture.hold(at: t) else { return }
        setNeedsLayout()
        onLongPress?(i)
    }

    // MARK: Test bench

    /// The bench's "the row is still gliding" (it cannot fling a real scroll view).
    private var benchGliding = false

    /// Recorded touches in this view's coordinates, through the same tap / slide / hold judgement as real ones; the
    /// hold is checked against the samples' clock. `gliding`: the row was still moving as the finger landed.
    func touchForTests(_ samples: [TouchSample], gliding: Bool = false) {
        benchTouches = true
        benchGliding = gliding
        defer { benchGliding = false }
        for s in samples {
            if gesture.down { holdDue(at: s.time) }
            stripTouch(s.phase, at: s.point, time: s.time)
            layoutIfNeeded()
        }
    }

    /// A tap (finger down and up again within 0.1 s, not moving) at a point of this view.
    func tapForTests(at p: CGPoint, time: CFTimeInterval) {
        touchForTests([TouchSample(id: 0, phase: .began, point: p, time: time),
                       TouchSample(id: 0, phase: .ended, point: p, time: time + 0.1)])
    }

    /// The row scrolls by a finger moving `dx` (negative: to the left, showing later candidates), through the same
    /// entry the system's scrolling uses.
    func stripPanForTests(dx: CGFloat) {
        stripScrollBegan()
        let maxX = max(0, strip.contentSize.width - strip.bounds.width)
        strip.setContentOffset(CGPoint(x: min(maxX, max(0, strip.contentOffset.x - dx)), y: 0), animated: false)
        layoutIfNeeded()
    }

    /// Snapshot support: the row scrolled to `x`.
    func scrollStrip(to x: CGFloat) {
        layoutIfNeeded()
        for _ in 0..<8 {
            let maxX = max(0, strip.contentSize.width - strip.bounds.width)
            strip.setContentOffset(CGPoint(x: min(maxX, max(0, x)), y: 0), animated: false)
            layoutIfNeeded()
            if strip.contentOffset.x >= min(x, maxX) - 0.5 { break }
        }
    }

    var stripOffsetForTests: CGFloat { strip.contentOffset.x }
    /// The scrolling row's viewport, in this view's coordinates.
    var stripFrameForTests: CGRect { stripBox.frame }
    var stripContentWidthForTests: CGFloat { strip.contentSize.width }
    var stripWidthForTests: CGFloat { strip.bounds.width }
    var laidOutForTests: Int { visibleCount }
    var laidOutWidthForTests: CGFloat { widths.prefix(visibleCount).reduce(0, +) }
    var lastLaidTextForTests: String? { visibleCount > 0 ? labels[visibleCount - 1].text ?? labels[visibleCount - 1].attributedText?.string : nil }
    var expandShownForTests: Bool { !expandButton.isHidden }
    /// Where candidate `i` is drawn, in this view's coordinates (nil: not laid out yet).
    func candidateFrameForTests(_ i: Int) -> CGRect? {
        guard i < visibleCount else { return nil }
        return strip.convert(labels[i].frame, to: self)
    }
    /// Lay out a candidate list and return how long it took (ms).
    func timedUpdateForTests(_ list: [Candidate]) -> Double {
        let t0 = CACurrentMediaTime()
        update(preedit: "", candidates: list)
        return (CACurrentMediaTime() - t0) * 1000
    }

    // MARK: - Remove a learned word

    private var forgetOverlay: UIView?
    private var forgetConfirmButton: UIButton?
    private var forgetCancelButton: UIButton?

    var forgetOverlayActiveForTests: Bool { forgetOverlay != nil }
    var forgetOverlayHidesStripForTests: Bool { forgetOverlay != nil && stripBox.isHidden && expandButton.isHidden }
    var forgetButtonsNonOverlappingForTests: Bool {
        guard let c = forgetConfirmButton, let x = forgetCancelButton else { return false }
        return !c.frame.intersects(x.frame) && c.frame.minX >= 8 && x.frame.maxX <= bounds.width - 8
    }
    func tapForgetCancelForTests() { dismissForget() }

    /// An exclusive staged confirmation replacing the strip momentarily: "删除「…」" + "取消".
    func offerForget(_ text: String, confirm: @escaping () -> Void) {
        dismissForget()
        let overlay = UIView(frame: bounds)
        overlay.backgroundColor = .clear

        var cfg = UIButton.Configuration.filled()
        cfg.title = "删除「\(text)」"
        cfg.titleLineBreakMode = .byTruncatingMiddle
        cfg.image = UIImage(systemName: "trash", withConfiguration: UIImage.SymbolConfiguration(pointSize: 12, weight: .semibold))
        cfg.imagePadding = 5
        cfg.baseBackgroundColor = Theme.dyn(
            UIColor(red: 0.80, green: 0.20, blue: 0.22, alpha: 1),
            UIColor(red: 0.80, green: 0.20, blue: 0.20, alpha: 1)
        )
        cfg.baseForegroundColor = .white
        cfg.cornerStyle = .capsule
        cfg.contentInsets = NSDirectionalEdgeInsets(top: 5, leading: 12, bottom: 5, trailing: 13)
        let confirmBtn = UIButton(configuration: cfg, primaryAction: UIAction { [weak self] _ in
            confirm()
            self?.dismissForget()
        })
        confirmBtn.accessibilityLabel = "确认删除已学词语 \(text)"

        var cancelCfg = UIButton.Configuration.filled()
        cancelCfg.title = "取消"
        cancelCfg.baseBackgroundColor = Theme.functionKey
        cancelCfg.baseForegroundColor = Theme.functionText
        cancelCfg.cornerStyle = .capsule
        cancelCfg.contentInsets = NSDirectionalEdgeInsets(top: 5, leading: 12, bottom: 5, trailing: 12)
        let cancelBtn = UIButton(configuration: cancelCfg, primaryAction: UIAction { [weak self] _ in
            self?.dismissForget()
        })
        cancelBtn.accessibilityLabel = "取消删除"

        overlay.addSubview(confirmBtn)
        overlay.addSubview(cancelBtn)
        addSubview(overlay)
        forgetOverlay = overlay
        forgetConfirmButton = confirmBtn
        forgetCancelButton = cancelBtn
        updateIdleControlsVisibility()
        setNeedsLayout()
        layoutIfNeeded()

        forgetTimer = Timer.scheduledTimer(withTimeInterval: 4, repeats: false) { [weak self, weak overlay] _ in
            if let overlay, self?.forgetOverlay === overlay { self?.dismissForget() }
        }
    }

    func dismissForget() {
        forgetTimer?.invalidate()
        forgetTimer = nil
        forgetOverlay?.removeFromSuperview()
        forgetOverlay = nil
        forgetConfirmButton = nil
        forgetCancelButton = nil
        updateIdleControlsVisibility()
        setNeedsLayout()
    }
}

/// Full candidate list as a wrapping grid (vertical scroll only) with a 3-mode scope rail (`全部 / 词组 / 单字`),
/// live count badge, and smooth bottom overflow fade into the thumb dock.
final class CandidateGridView: UIView, UICollectionViewDataSource, UICollectionViewDelegateFlowLayout, UIScrollViewDelegate {
    enum FilterMode: Int, CaseIterable {
        case all = 0
        case phrases = 1
        case singleChar = 2

        var title: String {
            switch self {
            case .all: return "全部"
            case .phrases: return "词组"
            case .singleChar: return "单字"
            }
        }
    }

    var onSelect: ((Int) -> Void)?
    var onSelectExtractedChar: ((String, Int) -> Void)?
    var onClose: (() -> Void)?
    var onDelete: (() -> Void)?
    var onFilterToggle: (() -> Void)?
    var onLongPress: ((Int) -> Void)?
    var onUndoSegment: (() -> Void)?

    private var allCandidates: [Candidate] = []
    private var displayedIndices: [Int] = []
    private var filterMode: FilterMode = .all
    /// Syllable-prefix filter (nil = all prefix lengths; otherwise exact `tapCount`).
    private var prefixOptions: [(label: String, tapCount: Int)] = []
    private var selectedPrefixTapCount: Int? = nil
    /// Inline「以词定字」single-character extractor triggered by long-pressing any multi-char Chinese candidate.
    private var extractChars: [String] = []
    private var extractSourceTapCount: Int = 0
    private var committedSummary: String = ""
    private var remainingSummary: String = ""
    private var isT9Context: Bool = false
    private let compositionBar = UIView()
    private let compositionHairline = CALayer()
    private let compositionLabel = UILabel()
    private let undoSegmentButton = UIButton(type: .custom)
    private let prefixBar = PillScrollView()
    private let prefixHairline = CALayer()
    private var prefixButtons: [UIButton] = []
    private let extractBar = UIView()
    private let extractHairline = CALayer()
    private let extractTitleLabel = UILabel()
    private let extractScroll = PillScrollView()
    private var extractButtons: [UIButton] = []
    private let extractCloseButton = UIButton(type: .system)
    private let collectionBox = UIView()
    private let collectionFade = CAGradientLayer()
    private let collection: UICollectionView
    private let dockBar = UIView()
    private let dockHairline = CALayer()
    private let closeButton = UIButton(type: .system)
    private let deleteButton = UIButton(type: .system)
    private let closeSurface = CAGradientLayer()
    private let deleteSurface = CAGradientLayer()
    private let filterRail = UIView()
    private var filterButtons: [UIButton] = []
    private let countBadge = UILabel()
    private var deleteTimer: Timer?

    private func updateFilterRailStyle() {
        let t = traitCollection
        filterRail.backgroundColor = Theme.settingsGroup.resolvedColor(with: t)
        for (i, b) in filterButtons.enumerated() {
            let active = i == filterMode.rawValue
            b.backgroundColor = (active ? Theme.selection : .clear).resolvedColor(with: t)
            b.setTitleColor((active ? Theme.selectionText : Theme.keyText).resolvedColor(with: t), for: .normal)
            b.titleLabel?.font = Theme.font(12, active ? .bold : .semibold)
            b.accessibilityTraits = active ? [.button, .selected] : .button
        }
        countBadge.backgroundColor = Theme.settingsGroup.resolvedColor(with: t)
        countBadge.textColor = Theme.secondaryText.resolvedColor(with: t)
        compositionLabel.textColor = Theme.secondaryText.resolvedColor(with: t)
        compositionHairline.backgroundColor = Theme.separator.resolvedColor(with: t).cgColor
        undoSegmentButton.backgroundColor = Theme.preeditPillBg.resolvedColor(with: t)
        undoSegmentButton.setTitleColor((Theme.plain ? Theme.keyText : Theme.correctedMark).resolvedColor(with: t), for: .normal)
        prefixHairline.backgroundColor = Theme.separator.resolvedColor(with: t).cgColor
        for b in prefixButtons {
            let active = selectedPrefixTapCount == b.tag
            b.backgroundColor = (active ? Theme.selection : Theme.preeditPillBg).resolvedColor(with: t)
            b.setTitleColor((active ? Theme.selectionText : Theme.keyText).resolvedColor(with: t), for: .normal)
            b.titleLabel?.font = Theme.font(11.5, active ? .bold : .medium)
            b.accessibilityTraits = active ? [.button, .selected] : .button
        }
        extractHairline.backgroundColor = Theme.separator.resolvedColor(with: t).cgColor
        extractTitleLabel.textColor = (Theme.plain ? Theme.keyText : Theme.correctedMark).resolvedColor(with: t)
        extractCloseButton.tintColor = Theme.secondaryText.resolvedColor(with: t)
        for b in extractButtons {
            b.backgroundColor = Theme.key.resolvedColor(with: t)
            b.setTitleColor(Theme.keyText.resolvedColor(with: t), for: .normal)
        }
    }

    /// Updates the top multi-step composition context strip when composing segmented phrases inside the grid.
    func setCompositionContext(committed: String, remaining: String, isT9: Bool = false) {
        let contextChanged = remainingSummary != remaining || isT9Context != isT9
        committedSummary = committed
        remainingSummary = remaining
        isT9Context = isT9
        let showBar = !committed.isEmpty
        let changed = compositionBar.isHidden == showBar
        compositionBar.isHidden = !showBar
        if showBar {
            compositionLabel.text = remaining.isEmpty ? "已选「\(committed)」" : "已选「\(committed)」· \(remaining)"
        } else {
            compositionLabel.text = nil
        }
        if contextChanged && !allCandidates.isEmpty {
            selectedPrefixTapCount = nil
            rebuildPrefixOptions()
            rebuildDisplayed()
            updateFilterRailStyle()
            collection.reloadData()
            setNeedsLayout()
        } else if changed {
            setNeedsLayout()
        }
    }

    /// Builds syllable prefix filter chips from active candidates (e.g. `nihao · 2字`, `ni · 单字`),
    /// falling back cleanly to non-repeating length labels (`前2字`, `单字`) in T9 or when raw ASCII prefixes are unavailable.
    private func rebuildPrefixOptions() {
        var seenTapCounts = Set<Int>()
        for c in allCandidates where c.tapCount > 0 && !c.syllables.isEmpty {
            seenTapCounts.insert(c.tapCount)
        }
        let sortedTapCounts = seenTapCounts.sorted(by: >)
        guard sortedTapCounts.count >= 2 else {
            prefixOptions = []
            selectedPrefixTapCount = nil
            prefixBar.isHidden = true
            return
        }
        // Keep up to 4 prefix chips while guaranteeing the shortest (single-char) tapCount is never dropped.
        let pickedTapCounts: [Int]
        if sortedTapCounts.count <= 4 {
            pickedTapCounts = sortedTapCounts
        } else {
            pickedTapCounts = Array(sortedTapCounts.prefix(3)) + [sortedTapCounts.last!]
        }
        let raw = remainingSummary.replacingOccurrences(of: " ", with: "")
        let isAscii = !isT9Context && !raw.isEmpty && raw.allSatisfy { $0.isASCII && ($0.isLetter || $0 == "'") }
        var usedLabels = Set<String>()
        prefixOptions = pickedTapCounts.map { tc in
            let charLen = allCandidates.first(where: { $0.tapCount == tc && !$0.syllables.isEmpty })?.text.count ?? 0
            let rawPrefix: String? = (isAscii && tc <= raw.count)
                ? String(raw.prefix(tc)).trimmingCharacters(in: CharacterSet(charactersIn: "'"))
                : nil
            var label: String
            if let py = rawPrefix, !py.isEmpty {
                if charLen == 1 {
                    label = "\(py) · 单字"
                } else if charLen > 1 {
                    label = "\(py) · \(charLen)字"
                } else {
                    label = py
                }
            } else {
                if charLen == 1 {
                    label = "单字"
                } else if charLen > 1 {
                    label = "前\(charLen)字"
                } else {
                    label = "前\(tc)键"
                }
            }
            if !usedLabels.insert(label).inserted {
                label = charLen == 1 ? "单字(\(tc)键)" : "前\(charLen)字(\(tc)键)"
                usedLabels.insert(label)
            }
            return (label: label, tapCount: tc)
        }
        if let sel = selectedPrefixTapCount, !prefixOptions.contains(where: { $0.tapCount == sel }) {
            selectedPrefixTapCount = nil
        }
        prefixBar.isHidden = false
        while prefixButtons.count < prefixOptions.count {
            let b = UIButton(type: .custom)
            b.layer.cornerRadius = 11
            b.layer.cornerCurve = .continuous
            b.addTarget(self, action: #selector(prefixButtonTapped(_:)), for: .touchUpInside)
            prefixBar.addSubview(b)
            prefixButtons.append(b)
        }
        for (i, b) in prefixButtons.enumerated() {
            if i < prefixOptions.count {
                let opt = prefixOptions[i]
                b.isHidden = false
                b.tag = opt.tapCount
                b.setTitle(opt.label, for: .normal)
                b.accessibilityLabel = "按音节筛选 \(opt.label)"
            } else {
                b.isHidden = true
            }
        }
    }

    /// Opens the inline「以词定字」bar for any multi-character Chinese candidate to pick a single character directly.
    func showExtractChars(for word: String, tapCount: Int = 0) {
        let chars = Array(word).map(String.init)
        guard chars.count >= 2 else { dismissExtractChars(); return }
        extractChars = chars
        extractSourceTapCount = tapCount
        extractBar.isHidden = false
        prefixBar.accessibilityElementsHidden = true
        while extractButtons.count < chars.count {
            let b = UIButton(type: .custom)
            b.titleLabel?.font = Theme.font(17, .semibold)
            b.layer.cornerRadius = 8
            b.layer.cornerCurve = .continuous
            b.addTarget(self, action: #selector(extractCharTapped(_:)), for: .touchUpInside)
            extractScroll.addSubview(b)
            extractButtons.append(b)
        }
        for (i, b) in extractButtons.enumerated() {
            if i < chars.count {
                b.isHidden = false
                b.tag = i
                b.setTitle(chars[i], for: .normal)
                b.accessibilityLabel = "以词定字：选「\(chars[i])」"
            } else {
                b.isHidden = true
            }
        }
        updateFilterRailStyle()
        setNeedsLayout()
        UIAccessibility.post(notification: .layoutChanged, argument: extractBar)
    }

    func dismissExtractChars() {
        guard !extractBar.isHidden || !extractChars.isEmpty else { return }
        extractChars = []
        extractSourceTapCount = 0
        extractBar.isHidden = true
        prefixBar.accessibilityElementsHidden = false
        setNeedsLayout()
    }

    private func rebuildDisplayed() {
        let baseIndices: [Int]
        if let tc = selectedPrefixTapCount {
            baseIndices = allCandidates.indices.filter { allCandidates[$0].tapCount == tc }
        } else {
            baseIndices = Array(allCandidates.indices)
        }
        switch filterMode {
        case .all:
            displayedIndices = baseIndices
        case .phrases:
            displayedIndices = baseIndices.filter { allCandidates[$0].text.count > 1 }
        case .singleChar:
            // Exact-pinyin single characters precede neighbour-key corrected homophones for clean character hunting.
            let singles = baseIndices.filter { allCandidates[$0].text.count == 1 }
            let exact = singles.filter { !allCandidates[$0].corrected }
            let corrected = singles.filter { allCandidates[$0].corrected }
            displayedIndices = exact + corrected
        }
        let hasSingle = allCandidates.contains(where: { $0.text.count == 1 })
        let hasMulti = allCandidates.contains(where: { $0.text.count > 1 })
        filterRail.isHidden = !(hasSingle && hasMulti)

        let total = displayedIndices.count
        switch filterMode {
        case .all:
            countBadge.text = total > 0 ? "\(total)" : ""
        case .phrases:
            countBadge.text = "\(total) 词"
        case .singleChar:
            countBadge.text = "\(total) 字"
        }
        countBadge.isHidden = allCandidates.isEmpty
    }

    private func updateCollectionBottomFade() {
        let h = collectionBox.bounds.height
        let hasMoreBelow = collection.contentSize.height > h + 2
            && (collection.contentOffset.y + h < collection.contentSize.height - 2)
        guard h > 40, hasMoreBelow else {
            if collectionBox.layer.mask != nil { collectionBox.layer.mask = nil }
            return
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        collectionFade.frame = collectionBox.bounds
        let frac = Double(min(0.14, 12.0 / h))
        collectionFade.locations = [0, NSNumber(value: 1.0 - frac), 1]
        if collectionBox.layer.mask !== collectionFade { collectionBox.layer.mask = collectionFade }
        CATransaction.commit()
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        if scrollView === collection { updateCollectionBottomFade() }
    }

    func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool) {
        if scrollView === collection, scrollView.contentOffset.y < -38 {
            onClose?()
        }
    }

    private func applyDockGradients() {
        let t = traitCollection
        let colors = [Theme.functionTop.resolvedColor(with: t).cgColor, Theme.functionKey.resolvedColor(with: t).cgColor]
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for surface in [closeSurface, deleteSurface] {
            surface.colors = colors
            surface.cornerRadius = Metrics.cornerRadius
        }
        CATransaction.commit()
    }

    func themeChanged() {
        dockHairline.backgroundColor = Theme.separator.resolvedColor(with: traitCollection).cgColor
        for b in [closeButton, deleteButton] {
            b.tintColor = Theme.functionText
            b.backgroundColor = .clear
            b.layer.cornerRadius = Metrics.cornerRadius
            b.layer.shadowRadius = Theme.plain ? 0 : Metrics.shadowBlur
            b.layer.shadowOpacity = Theme.plain ? 0 : 1
            b.layer.shadowOffset = CGSize(width: 0, height: Metrics.lip)
            b.layer.shadowColor = Theme.plain ? nil : Theme.functionLip.resolvedColor(with: traitCollection).cgColor
        }
        applyDockGradients()
        updateFilterRailStyle()
        collection.reloadData()
        setNeedsLayout()
    }
    final class Cell: UICollectionViewCell {
        let label = UILabel()
        let correctionBar = CALayer()
        var baseBackground: UIColor = .clear
        override init(frame: CGRect) {
            super.init(frame: frame)
            label.font = CandidateBarView.font
            label.textAlignment = .center
            label.textColor = Theme.candidateText
            contentView.addSubview(label)
            correctionBar.cornerRadius = 1
            correctionBar.isHidden = true
            contentView.layer.addSublayer(correctionBar)
            contentView.backgroundColor = .clear
            contentView.layer.cornerRadius = 10
            contentView.layer.cornerCurve = .continuous
            contentView.layer.borderWidth = 0
            isAccessibilityElement = true
            accessibilityTraits = .button
        }
        required init?(coder: NSCoder) { fatalError() }
        override var accessibilityLabel: String? { get { label.text } set { } }
        override func traitCollectionDidChange(_ previous: UITraitCollection?) {
            super.traitCollectionDidChange(previous)
            correctionBar.backgroundColor = Theme.correctedMark.resolvedColor(with: traitCollection).cgColor
        }
        override func layoutSubviews() {
            super.layoutSubviews()
            label.frame = contentView.bounds.insetBy(dx: 4, dy: 0)
            let barW = min(14, max(8, contentView.bounds.width - 18))
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            correctionBar.frame = CGRect(x: (contentView.bounds.width - barW) / 2, y: contentView.bounds.height - 4, width: barW, height: 2)
            CATransaction.commit()
        }
        override var isHighlighted: Bool {
            didSet {
                contentView.backgroundColor = isHighlighted ? (Theme.plain ? Theme.keyPressed : Theme.functionKey) : baseBackground
                if !UIAccessibility.isReduceMotionEnabled {
                    contentView.transform = isHighlighted ? CGAffineTransform(scaleX: 0.96, y: 0.96) : .identity
                }
            }
        }
    }

    override init(frame: CGRect) {
        let layout = UICollectionViewFlowLayout()
        layout.minimumInteritemSpacing = 4
        layout.minimumLineSpacing = 4
        layout.sectionInset = UIEdgeInsets(top: 6, left: 8, bottom: 6, right: 8)
        collection = UICollectionView(frame: .zero, collectionViewLayout: layout)
        super.init(frame: frame)
        backgroundColor = Theme.touchable   // on the system glass, like the keys (never fully clear: see Theme.touchable)
        collectionFade.startPoint = CGPoint(x: 0.5, y: 0)
        collectionFade.endPoint = CGPoint(x: 0.5, y: 1)
        collectionFade.colors = [UIColor.black.cgColor, UIColor.black.cgColor, UIColor.clear.cgColor]
        compositionBar.backgroundColor = .clear
        compositionBar.isHidden = true
        compositionBar.layer.addSublayer(compositionHairline)
        compositionLabel.font = Theme.font(12, .medium)
        compositionLabel.lineBreakMode = .byTruncatingHead
        compositionBar.addSubview(compositionLabel)
        undoSegmentButton.setTitle("撤回上段", for: .normal)
        undoSegmentButton.titleLabel?.font = Theme.font(11.5, .semibold)
        undoSegmentButton.layer.cornerRadius = 11
        undoSegmentButton.layer.cornerCurve = .continuous
        undoSegmentButton.accessibilityLabel = "撤回上一段已选词语"
        undoSegmentButton.addTarget(self, action: #selector(undoSegmentTapped), for: .touchUpInside)
        compositionBar.addSubview(undoSegmentButton)
        addSubview(compositionBar)

        prefixBar.backgroundColor = .clear
        prefixBar.showsHorizontalScrollIndicator = false
        prefixBar.showsVerticalScrollIndicator = false
        prefixBar.alwaysBounceVertical = false
        prefixBar.disableAllEdgeEffects()
        prefixBar.isHidden = true
        prefixBar.layer.addSublayer(prefixHairline)
        addSubview(prefixBar)

        extractBar.backgroundColor = .clear
        extractBar.isHidden = true
        extractBar.layer.addSublayer(extractHairline)
        extractTitleLabel.text = "以词定字"
        extractTitleLabel.font = Theme.font(11, .semibold)
        extractBar.addSubview(extractTitleLabel)
        extractScroll.backgroundColor = .clear
        extractScroll.showsHorizontalScrollIndicator = false
        extractScroll.showsVerticalScrollIndicator = false
        extractScroll.alwaysBounceVertical = false
        extractScroll.disableAllEdgeEffects()
        extractBar.addSubview(extractScroll)
        let xCfg = UIImage.SymbolConfiguration(pointSize: 12, weight: .semibold)
        extractCloseButton.setImage(UIImage(systemName: "xmark", withConfiguration: xCfg), for: .normal)
        extractCloseButton.accessibilityLabel = "关闭以词定字"
        extractCloseButton.addTarget(self, action: #selector(closeExtractTapped), for: .touchUpInside)
        extractBar.addSubview(extractCloseButton)
        addSubview(extractBar)

        collectionBox.backgroundColor = .clear
        collectionBox.clipsToBounds = true
        addSubview(collectionBox)

        collection.backgroundColor = .clear
        collection.clipsToBounds = true
        collection.disableAllEdgeEffects()
        collection.alwaysBounceHorizontal = false
        collection.alwaysBounceVertical = true
        collection.showsHorizontalScrollIndicator = false
        collection.dataSource = self
        collection.delegate = self
        collection.register(Cell.self, forCellWithReuseIdentifier: "c")
        collectionBox.addSubview(collection)

        dockHairline.backgroundColor = Theme.separator.resolvedColor(with: traitCollection).cgColor
        dockBar.backgroundColor = .clear
        dockBar.layer.addSublayer(dockHairline)
        addSubview(dockBar)
        let cfg = UIImage.SymbolConfiguration(pointSize: 18, weight: .regular)
        closeButton.setImage(nil, for: .normal)
        closeButton.setTitle("收起", for: .normal)
        closeButton.titleLabel?.font = Theme.font(13, .semibold)
        closeButton.setTitleColor(Theme.functionText, for: .normal)
        deleteButton.setImage(UIImage(systemName: "delete.left", withConfiguration: cfg), for: .normal)
        for (b, surface) in [(closeButton, closeSurface), (deleteButton, deleteSurface)] {
            b.tintColor = Theme.functionText
            b.backgroundColor = .clear
            b.layer.masksToBounds = false
            b.layer.cornerRadius = Metrics.cornerRadius
            b.layer.cornerCurve = .continuous
            surface.masksToBounds = true
            surface.cornerRadius = Metrics.cornerRadius
            surface.cornerCurve = .continuous
            surface.startPoint = CGPoint(x: 0.5, y: 0)
            surface.endPoint = CGPoint(x: 0.5, y: 1)
            surface.zPosition = -1
            b.layer.insertSublayer(surface, at: 0)
            // Match keycap sculpted contact shadow without offscreen rasterization (explicit shadowPath set in layoutSubviews).
            b.layer.shadowOpacity = 1
            b.layer.shadowRadius = Metrics.shadowBlur
            b.layer.shadowOffset = CGSize(width: 0, height: Metrics.lip)
            b.layer.shadowColor = Theme.functionLip.resolvedColor(with: traitCollection).cgColor
            dockBar.addSubview(b)
        }
        applyDockGradients()

        filterRail.layer.cornerRadius = 15
        filterRail.layer.cornerCurve = .continuous
        filterRail.layer.borderWidth = 0
        filterRail.clipsToBounds = true
        for mode in FilterMode.allCases {
            let b = UIButton(type: .custom)
            b.tag = mode.rawValue
            b.setTitle(mode.title, for: .normal)
            b.layer.cornerRadius = 12
            b.layer.cornerCurve = .continuous
            b.accessibilityLabel = "候选筛选：\(mode.title)"
            b.addTarget(self, action: #selector(filterButtonTapped(_:)), for: .touchUpInside)
            filterRail.addSubview(b)
            filterButtons.append(b)
        }
        filterRail.isHidden = true
        dockBar.addSubview(filterRail)

        countBadge.font = Theme.font(11.5, .semibold)
        countBadge.textAlignment = .center
        countBadge.layer.cornerRadius = 11
        countBadge.layer.cornerCurve = .continuous
        countBadge.layer.borderWidth = 0
        countBadge.clipsToBounds = true
        countBadge.isAccessibilityElement = false
        countBadge.isHidden = true
        dockBar.addSubview(countBadge)

        updateFilterRailStyle()
        closeButton.accessibilityLabel = "收起候选"
        deleteButton.accessibilityLabel = "删除"
        closeButton.addTarget(self, action: #selector(closeTapped), for: .touchUpInside)
        deleteButton.addTarget(self, action: #selector(deleteDown), for: .touchDown)
        for ev: UIControl.Event in [.touchUpInside, .touchUpOutside, .touchCancel] {
            deleteButton.addTarget(self, action: #selector(deleteUp), for: ev)
        }
        let lp = UILongPressGestureRecognizer(target: self, action: #selector(handleLongPress(_:)))
        lp.minimumPressDuration = StripGesture.holdTime
        collection.addGestureRecognizer(lp)
    }

    override var isHidden: Bool { didSet { if isHidden { deleteUp() } } }
    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window == nil { deleteUp() }
    }

    override func traitCollectionDidChange(_ previous: UITraitCollection?) {
        super.traitCollectionDidChange(previous)
        dockHairline.backgroundColor = Theme.separator.resolvedColor(with: traitCollection).cgColor
        for b in [closeButton, deleteButton] { b.layer.shadowColor = Theme.functionLip.resolvedColor(with: traitCollection).cgColor }
        closeButton.setTitleColor(Theme.functionText, for: .normal)
        applyDockGradients()
        updateFilterRailStyle()
    }

    required init?(coder: NSCoder) { fatalError() }

    @objc private func closeTapped() { onClose?() }
    @objc private func undoSegmentTapped() { onUndoSegment?() }
    @objc private func deleteDown() {
        deleteTimer?.invalidate()
        deleteTimer = nil
        onDelete?()
        guard !isHidden, window != nil else { return }
        let t = Timer(timeInterval: 0.45, repeats: false) { [weak self] _ in
            guard let self, !self.isHidden, self.window != nil else { return }
            let r = Timer(timeInterval: 0.09, repeats: true) { [weak self] timer in
                guard let self, !self.isHidden, self.window != nil else {
                    timer.invalidate()
                    return
                }
                self.onDelete?()
            }
            RunLoop.main.add(r, forMode: .common)
            self.deleteTimer = r
        }
        RunLoop.main.add(t, forMode: .common)
        deleteTimer = t
    }
    @objc private func deleteUp() {
        deleteTimer?.invalidate()
        deleteTimer = nil
    }
    @objc private func handleLongPress(_ g: UILongPressGestureRecognizer) {
        guard g.state == .began else { return }
        let p = g.location(in: collection)
        guard let ip = collection.indexPathForItem(at: p), ip.item < displayedIndices.count else { return }
        let realIdx = displayedIndices[ip.item]
        let c = allCandidates[realIdx]
        if c.text.count >= 2 && !c.isEnglish && !c.syllables.isEmpty {
            showExtractChars(for: c.text, tapCount: c.tapCount)
            onFilterToggle?()
        } else {
            onLongPress?(realIdx)
        }
    }
    @objc private func prefixButtonTapped(_ sender: UIButton) {
        let tc = sender.tag
        selectedPrefixTapCount = (selectedPrefixTapCount == tc) ? nil : tc
        if selectedPrefixTapCount != nil { filterMode = .all }
        rebuildDisplayed()
        updateFilterRailStyle()
        setNeedsLayout()
        onFilterToggle?()
        collection.reloadData()
        collection.setContentOffset(.zero, animated: false)
        collection.layoutIfNeeded()
        updateCollectionBottomFade()
    }
    @objc private func extractCharTapped(_ sender: UIButton) {
        guard sender.tag >= 0 && sender.tag < extractChars.count else { return }
        let ch = extractChars[sender.tag]
        let consumed = extractSourceTapCount
        dismissExtractChars()
        onSelectExtractedChar?(ch, consumed)
    }
    @objc private func closeExtractTapped() { dismissExtractChars() }
    @objc private func filterButtonTapped(_ sender: UIButton) {
        setFilterMode(FilterMode(rawValue: sender.tag) ?? .all)
    }
    @objc private func toggleSingleChar() {
        setFilterMode(filterMode == .singleChar ? .all : .singleChar)
    }

    private func setFilterMode(_ next: FilterMode) {
        if next == filterMode {
            // Allow tapping "全部" to clear an active syllable-prefix filter.
            if next == .all && selectedPrefixTapCount != nil {
                selectedPrefixTapCount = nil
                rebuildDisplayed()
                updateFilterRailStyle()
                setNeedsLayout()
                onFilterToggle?()
                collection.reloadData()
                collection.setContentOffset(.zero, animated: false)
                collection.layoutIfNeeded()
                updateCollectionBottomFade()
            }
            return
        }
        filterMode = next
        if next != .all { selectedPrefixTapCount = nil }
        rebuildDisplayed()
        updateFilterRailStyle()
        setNeedsLayout()
        onFilterToggle?()
        collection.reloadData()
        collection.setContentOffset(.zero, animated: false)
        collection.layoutIfNeeded()
        updateCollectionBottomFade()
    }

    func show(_ candidates: [Candidate], preserveFilter: Bool = false) {
        allCandidates = candidates
        dismissExtractChars()
        selectedPrefixTapCount = nil
        if !preserveFilter {
            filterMode = .all
        } else {
            switch filterMode {
            case .all: break
            case .phrases:
                if !candidates.contains(where: { $0.text.count > 1 }) { filterMode = .all }
            case .singleChar:
                if !candidates.contains(where: { $0.text.count == 1 }) { filterMode = .all }
            }
        }
        rebuildPrefixOptions()
        rebuildDisplayed()
        updateFilterRailStyle()
        setNeedsLayout()
        collection.reloadData()
        collection.setContentOffset(.zero, animated: false)
        layoutIfNeeded()
        updateCollectionBottomFade()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let side: CGFloat = 54
        let dockH: CGFloat = 50
        let pxLine = 1 / UIScreen.main.scale
        var topY: CGFloat = 0
        if !compositionBar.isHidden {
            let compH: CGFloat = 32
            compositionBar.frame = CGRect(x: 0, y: topY, width: bounds.width, height: compH)
            compositionHairline.frame = CGRect(x: 10, y: compH - pxLine, width: max(0, bounds.width - 20), height: pxLine)
            let undoW: CGFloat = 62
            undoSegmentButton.frame = CGRect(x: bounds.width - 10 - undoW, y: (compH - 22) / 2, width: undoW, height: 22)
            compositionLabel.frame = CGRect(x: 12, y: 0, width: max(0, undoSegmentButton.frame.minX - 18), height: compH)
            topY += compH
        } else {
            compositionBar.frame = .zero
        }
        if !extractBar.isHidden {
            let extH: CGFloat = 36
            extractBar.frame = CGRect(x: 0, y: topY, width: bounds.width, height: extH)
            extractHairline.frame = CGRect(x: 10, y: extH - pxLine, width: max(0, bounds.width - 20), height: pxLine)
            extractTitleLabel.frame = CGRect(x: 10, y: 0, width: 48, height: extH)
            extractCloseButton.frame = CGRect(x: bounds.width - 34, y: 0, width: 28, height: extH)
            extractScroll.frame = CGRect(x: 60, y: 0, width: max(0, extractCloseButton.frame.minX - 64), height: extH)
            var ex: CGFloat = 0
            for b in extractButtons where !b.isHidden {
                b.frame = CGRect(x: ex, y: 4, width: 32, height: extH - 8)
                ex += 36
            }
            extractScroll.contentSize = CGSize(width: ex, height: extH)
            topY += extH
        } else {
            extractBar.frame = .zero
        }
        if !prefixBar.isHidden && extractBar.isHidden {
            let preH: CGFloat = 30
            prefixBar.frame = CGRect(x: 0, y: topY, width: bounds.width, height: preH)
            prefixHairline.frame = CGRect(x: 10, y: preH - pxLine, width: max(0, bounds.width - 20), height: pxLine)
            var pxX: CGFloat = 10
            for b in prefixButtons where !b.isHidden {
                let title = b.title(for: .normal) ?? ""
                let tw = ceil((title as NSString).size(withAttributes: [.font: Theme.font(11.5, .bold)]).width)
                let bw = max(46, tw + 18)
                b.frame = CGRect(x: pxX, y: 4, width: bw, height: preH - 8)
                pxX += bw + 6
            }
            prefixBar.contentSize = CGSize(width: pxX + 4, height: preH)
            topY += preH
        } else {
            prefixBar.frame = .zero
        }
        collectionBox.frame = CGRect(x: 0, y: topY, width: bounds.width, height: max(0, bounds.height - dockH - topY))
        collection.frame = collectionBox.bounds
        collection.contentInset = UIEdgeInsets(top: 2, left: 0, bottom: 8, right: 0)
        dockBar.frame = CGRect(x: 0, y: bounds.height - dockH, width: bounds.width, height: dockH)
        dockHairline.frame = CGRect(x: 10, y: 0, width: max(0, bounds.width - 20), height: 1 / UIScreen.main.scale)

        let bh: CGFloat = 38
        let by = (dockH - bh) / 2
        deleteButton.frame = CGRect(x: bounds.width - side + 2, y: by, width: side - 10, height: bh)
        let delShadow = CGRect(x: 0.75, y: 0.5, width: max(0, deleteButton.bounds.width - 1.5), height: max(0, deleteButton.bounds.height - 0.5))
        deleteButton.layer.shadowPath = UIBezierPath(roundedRect: delShadow, cornerRadius: max(1, Metrics.cornerRadius - 0.5)).cgPath
        let closeW: CGFloat = 46
        closeButton.isHidden = false
        closeButton.frame = CGRect(x: deleteButton.frame.minX - 6 - closeW, y: by, width: closeW, height: bh)
        let closeShadow = CGRect(x: 0.75, y: 0.5, width: max(0, closeButton.bounds.width - 1.5), height: max(0, closeButton.bounds.height - 0.5))
        closeButton.layer.shadowPath = UIBezierPath(roundedRect: closeShadow, cornerRadius: max(1, Metrics.cornerRadius - 0.5)).cgPath
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        deleteSurface.frame = deleteButton.bounds
        deleteSurface.cornerRadius = Metrics.cornerRadius
        closeSurface.frame = closeButton.bounds
        closeSurface.cornerRadius = Metrics.cornerRadius
        CATransaction.commit()

        let rightLimit = closeButton.frame.minX - 6
        let badgeW: CGFloat = countBadge.isHidden ? 0 : min(48, max(30, ceil((countBadge.text as NSString? ?? "").size(withAttributes: [.font: countBadge.font as Any]).width) + 14))
        if filterRail.isHidden {
            filterRail.frame = .zero
            if !countBadge.isHidden {
                countBadge.frame = CGRect(x: 8, y: (dockH - 24) / 2, width: badgeW, height: 24)
            }
        } else {
            let railH: CGFloat = 32
            let railY = (dockH - railH) / 2
            let railMaxW = max(116, rightLimit - 8 - (badgeW > 0 ? badgeW + 6 : 0))
            let railW = min(156, railMaxW)
            filterRail.frame = CGRect(x: 8, y: railY, width: railW, height: railH)
            let pad: CGFloat = 2.5
            let gap: CGFloat = 2
            let segW = max(24, (railW - pad * 2 - gap * CGFloat(max(1, filterButtons.count - 1))) / CGFloat(max(1, filterButtons.count)))
            for (i, b) in filterButtons.enumerated() {
                b.frame = CGRect(x: pad + CGFloat(i) * (segW + gap), y: pad, width: segW, height: railH - pad * 2)
            }
            if !countBadge.isHidden {
                let badgeX = filterRail.frame.maxX + 6
                let availBadge = max(0, rightLimit - badgeX)
                countBadge.frame = availBadge >= 26
                    ? CGRect(x: badgeX, y: (dockH - 22) / 2, width: min(badgeW, availBadge), height: 22)
                    : .zero
                countBadge.isHidden = availBadge < 26
            }
        }
        collection.layoutIfNeeded()
        updateCollectionBottomFade()
    }

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int { displayedIndices.count }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(withReuseIdentifier: "c", for: indexPath) as! Cell
        let realIndex = displayedIndices[indexPath.item]
        let c = allCandidates[realIndex]
        let isFirst = realIndex == 0
        let isAsciiFallback = !isFirst && c.syllables.isEmpty && !c.isEnglish && !c.text.isEmpty && c.text.allSatisfy(\.isASCII)
        let bg: UIColor = isFirst
            ? (c.corrected ? Theme.correctedTint : Theme.firstCandidateTint)
            : (isAsciiFallback ? Theme.preeditPillBg : .clear)
        cell.label.text = c.text
        cell.label.font = isFirst ? CandidateBarView.firstFont : (isAsciiFallback ? Theme.font(14, .medium) : CandidateBarView.font)
        cell.label.textColor = (isFirst && c.corrected) ? Theme.correctedMark : (isAsciiFallback ? Theme.secondaryText : Theme.candidateText)
        cell.baseBackground = bg
        cell.contentView.backgroundColor = bg
        cell.contentView.layer.cornerRadius = isAsciiFallback ? 13 : 10
        cell.correctionBar.backgroundColor = Theme.correctedMark.resolvedColor(with: traitCollection).cgColor
        cell.correctionBar.isHidden = !(isFirst && c.corrected)
        return cell
    }

    private var usesUniformSingleCharGrid: Bool {
        guard !displayedIndices.isEmpty else { return false }
        if filterMode == .singleChar { return true }
        return displayedIndices.count >= 4 && displayedIndices.allSatisfy { allCandidates[$0].text.count == 1 }
    }

    func collectionView(_ collectionView: UICollectionView, layout l: UICollectionViewLayout, sizeForItemAt indexPath: IndexPath) -> CGSize {
        let availW = max(120, collectionView.bounds.width - 16)
        if usesUniformSingleCharGrid {
            let cols: CGFloat = availW > 500 ? 10 : (availW >= 300 ? 7 : 6)
            let cellW = floor((availW - 4 * (cols - 1)) / cols)
            return CGSize(width: max(38, cellW), height: 42)
        }
        let realIndex = displayedIndices[indexPath.item]
        let f = realIndex == 0 ? CandidateBarView.firstFont : CandidateBarView.font
        let w = ceil((allCandidates[realIndex].text as NSString).size(withAttributes: [.font: f]).width) + 18
        return CGSize(width: min(availW, max(42, w)), height: 40)
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        onSelect?(displayedIndices[indexPath.item])
    }

    var collectionForTests: UICollectionView { collection }
    var displayedCountForTests: Int { displayedIndices.count }
    var singleCharButtonHiddenForTests: Bool { filterRail.isHidden }
    var closeButtonHiddenForTests: Bool { closeButton.isHidden }
    var filterModeForTests: Int { filterMode.rawValue }
    func selectFilterForTests(_ mode: Int) { setFilterMode(FilterMode(rawValue: mode) ?? .all) }
    var countBadgeTextForTests: String { countBadge.text ?? "" }
    var collectionBottomFadeActiveForTests: Bool { collectionBox.layer.mask === collectionFade }
    var gridSurfacesSculptedAndBorderlessForTests: Bool {
        let cellsBorderless = collection.visibleCells.allSatisfy { $0.contentView.layer.borderWidth == 0 }
        return filterRail.layer.borderWidth == 0
            && countBadge.layer.borderWidth == 0
            && (closeSurface.colors?.count ?? 0) == 2
            && (deleteSurface.colors?.count ?? 0) == 2
            && closeButton.layer.shadowRadius >= 1.2
            && deleteButton.layer.shadowRadius >= 1.2
            && cellsBorderless
    }
    var dockControlsNonOverlappingForTests: Bool {
        let railOk = filterRail.isHidden || (!filterRail.frame.intersects(closeButton.frame) && !filterRail.frame.intersects(deleteButton.frame) && filterRail.frame.minX >= 0)
        let badgeOk = countBadge.isHidden || (!countBadge.frame.intersects(filterRail.frame) && !countBadge.frame.intersects(closeButton.frame))
        return railOk && badgeOk && !closeButton.frame.intersects(deleteButton.frame) && deleteButton.frame.maxX <= dockBar.bounds.width + 0.5
    }
    var compositionBarHiddenForTests: Bool { compositionBar.isHidden }
    var compositionTextForTests: String? { compositionLabel.text }
    var prefixBarHiddenForTests: Bool { prefixBar.isHidden }
    var prefixOptionLabelsForTests: [String] { prefixOptions.map(\.label) }
    func selectPrefixTapCountForTests(_ tapCount: Int?) {
        selectedPrefixTapCount = tapCount
        if tapCount != nil { filterMode = .all }
        rebuildDisplayed()
        updateFilterRailStyle()
        collection.reloadData()
    }
    var extractBarHiddenForTests: Bool { extractBar.isHidden }
    var extractCharsForTests: [String] { extractChars }
    var usesUniformSingleCharGridForTests: Bool { usesUniformSingleCharGrid }
    func tapCloseForTests() { closeTapped() }
    func tapUndoSegmentForTests() { undoSegmentTapped() }
    func toggleSingleCharForTests() { toggleSingleChar() }
    func selectDisplayedForTests(_ i: Int) { if i < displayedIndices.count { onSelect?(displayedIndices[i]) } }
    func longPressDisplayedForTests(_ i: Int) { if i < displayedIndices.count { onLongPress?(displayedIndices[i]) } }
    func deleteTapForTests() { onDelete?() }
}

/// R93 sculpted OTTOSSOM physical toggle tile with vertical keycap shading, glowing hardware LED halo & feathered shadowPath.
private final class HardwareTileButton: UIControl {
    private let surfaceLayer = CAGradientLayer()
    private let iconView = UIImageView()
    private let eyebrowLabel = UILabel()
    private let valueLabel = UILabel()
    private let ledHalo = CALayer()
    private let ledDot = CALayer()
    private var activeTint: Bool = false
    private var isModeSelector: Bool = false
    private var locked: Bool = false
    private var lastShadowSize: CGSize = .zero
    private var lastShadowCornerRadius: CGFloat = -1
    private static var symbolCache: [String: UIImage] = [:]

    private static func cachedSymbol(_ name: String) -> UIImage? {
        if let img = symbolCache[name] { return img }
        let cfg = UIImage.SymbolConfiguration(pointSize: 12.5, weight: .semibold)
        let img = UIImage(systemName: name, withConfiguration: cfg)?.withRenderingMode(.alwaysTemplate)
        if let img { symbolCache[name] = img }
        return img
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        layer.masksToBounds = false
        layer.cornerRadius = Metrics.cornerRadius
        layer.cornerCurve = .continuous
        layer.borderWidth = 0
        layer.backgroundColor = nil
        layer.shadowRadius = Metrics.shadowBlur
        layer.shadowOffset = CGSize(width: 0, height: Metrics.lip)
        layer.shadowOpacity = 1

        surfaceLayer.masksToBounds = true
        surfaceLayer.cornerRadius = Metrics.cornerRadius
        surfaceLayer.cornerCurve = .continuous
        surfaceLayer.startPoint = CGPoint(x: 0.5, y: 0)
        surfaceLayer.endPoint = CGPoint(x: 0.5, y: 1)
        layer.insertSublayer(surfaceLayer, at: 0)

        iconView.contentMode = .scaleAspectFit
        iconView.isUserInteractionEnabled = false
        addSubview(iconView)

        eyebrowLabel.font = Theme.font(10.5, .medium)
        eyebrowLabel.isUserInteractionEnabled = false
        addSubview(eyebrowLabel)

        valueLabel.font = Theme.font(14.5, .semibold)
        valueLabel.adjustsFontSizeToFitWidth = true
        valueLabel.minimumScaleFactor = 0.72
        valueLabel.isUserInteractionEnabled = false
        addSubview(valueLabel)

        ledHalo.cornerRadius = 5.25
        ledHalo.isHidden = true
        layer.addSublayer(ledHalo)

        ledDot.cornerRadius = 2.25
        layer.addSublayer(ledDot)

        isAccessibilityElement = true
        accessibilityTraits = .button
        refreshAppearance()
    }

    required init?(coder: NSCoder) { fatalError() }

    var hasSymbolForTests: Bool { iconView.image != nil }
    var hasSculptedSurfaceForTests: Bool {
        (surfaceLayer.colors?.count ?? 0) == 2 && surfaceLayer.superlayer === layer && surfaceLayer.masksToBounds
    }
    var borderWidthForTests: CGFloat { layer.borderWidth + surfaceLayer.borderWidth }
    var shadowRadiusForTests: CGFloat { layer.shadowRadius }
    var activeLedHaloVisibleForTests: Bool { !ledHalo.isHidden }

    func configure(icon: String, eyebrow: String, value: String, active: Bool, locked: Bool = false, isModeSelector: Bool = false, spoken: String? = nil) {
        iconView.image = Self.cachedSymbol(icon)
        eyebrowLabel.text = eyebrow
        valueLabel.text = value
        self.activeTint = active
        self.isModeSelector = isModeSelector
        self.locked = locked
        accessibilityLabel = spoken ?? "\(eyebrow)：\(value)"
        refreshAppearance()
    }

    func refreshAppearance() {
        let t = traitCollection
        let dark = t.userInterfaceStyle == .dark
        let pressed = isHighlighted && !locked
        let isPlain = Theme.plain
        let topColor = (isPlain ? Theme.key : Theme.keyTop).resolvedColor(with: t)
        let botColor = Theme.key.resolvedColor(with: t)
        let down = Theme.keyPressed.resolvedColor(with: t)
        let downWell = isPlain ? down : Theme.mix(down, dark ? .black : Theme.deepViolet, dark ? 0.14 : 0.06)
        let surfaceColors = pressed ? [downWell.cgColor, down.cgColor] : [topColor.cgColor, botColor.cgColor]
        let ledColor: UIColor = locked
            ? Theme.statusLedMuted.withAlphaComponent(0.35)
            : (isModeSelector ? Theme.selection.withAlphaComponent(activeTint ? 0.95 : 0.55) : (activeTint ? Theme.statusLedActive : Theme.statusLedMuted))
        let showHalo = !isPlain && activeTint && !locked
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        surfaceLayer.colors = surfaceColors
        surfaceLayer.cornerRadius = Metrics.cornerRadius
        layer.backgroundColor = nil
        layer.borderWidth = 0
        layer.shadowRadius = isPlain ? 0 : Metrics.shadowBlur
        layer.shadowOffset = isPlain ? .zero : CGSize(width: 0, height: Metrics.lip)
        layer.shadowColor = isPlain ? nil : Theme.keyLip.resolvedColor(with: t).cgColor
        layer.shadowOpacity = (pressed || isPlain) ? 0 : 1
        ledDot.backgroundColor = ledColor.resolvedColor(with: t).cgColor
        ledHalo.isHidden = !showHalo
        ledHalo.backgroundColor = Theme.statusLedActive.resolvedColor(with: t).withAlphaComponent(dark ? 0.34 : 0.24).cgColor
        CATransaction.commit()
        let activeFg = isPlain ? Theme.keyText : Theme.selection
        let tint: UIColor = locked ? Theme.secondaryText.withAlphaComponent(0.6) : (isModeSelector ? (activeTint ? activeFg : Theme.keyText.withAlphaComponent(0.76)) : (activeTint ? activeFg : Theme.secondaryText))
        iconView.tintColor = tint.resolvedColor(with: t)
        eyebrowLabel.textColor = Theme.secondaryText
        eyebrowLabel.font = Theme.font(10.5, .medium)
        valueLabel.textColor = locked ? Theme.secondaryText : Theme.keyText
        valueLabel.font = Theme.font(14.5, .semibold)
    }

    override var isHighlighted: Bool {
        didSet { if isHighlighted != oldValue { refreshAppearance() } }
    }

    override func traitCollectionDidChange(_ previous: UITraitCollection?) {
        super.traitCollectionDidChange(previous)
        refreshAppearance()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let b = bounds
        guard b.width > 0, b.height > 0 else { return }
        if b.size != lastShadowSize || Metrics.cornerRadius != lastShadowCornerRadius {
            lastShadowSize = b.size
            lastShadowCornerRadius = Metrics.cornerRadius
            let sr = CGRect(x: 0.75, y: 0.5, width: max(0, b.width - 1.5), height: max(0, b.height - 0.5))
            layer.shadowPath = UIBezierPath(roundedRect: sr, cornerRadius: max(1, Metrics.cornerRadius - 0.5)).cgPath
        }
        let compact = b.height < 52
        let narrow = b.width < 92
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        surfaceLayer.frame = b
        surfaceLayer.cornerRadius = Metrics.cornerRadius
        let ledInsetX: CGFloat = narrow ? 10 : 12
        let ledY: CGFloat = compact ? 7.0 : 8.5
        ledDot.frame = CGRect(x: b.width - ledInsetX, y: ledY, width: 4.5, height: 4.5)
        ledHalo.frame = CGRect(x: b.width - ledInsetX - 3, y: ledY - 3, width: 10.5, height: 10.5)
        CATransaction.commit()
        let padX: CGFloat = narrow ? 7.5 : 9.5
        let topPad: CGFloat = compact ? 5.5 : 8.5
        let iconSide: CGFloat = narrow ? 12 : (compact ? 13 : 14)
        eyebrowLabel.font = Theme.font(narrow ? 9.8 : 10.5, .medium)
        valueLabel.font = Theme.font(narrow ? 13.5 : 14.5, .semibold)
        iconView.frame = CGRect(x: padX, y: topPad, width: iconSide, height: iconSide)
        let eyeX = padX + iconSide + (narrow ? 3 : 4)
        eyebrowLabel.frame = CGRect(x: eyeX, y: topPad, width: max(0, b.width - eyeX - (narrow ? 14 : 18)), height: iconSide)
        valueLabel.frame = CGRect(x: padX, y: eyebrowLabel.frame.maxY + (compact ? 1 : 3), width: max(0, b.width - padX * 2), height: max(18, b.height - eyebrowLabel.frame.maxY - (compact ? 5 : 8)))
    }
}

/// OTTOSSOM miniature ceramic telemetry badge inside the secondary preferences drawer.
private final class TelemetryChipView: UIView {
    private let valueLabel = UILabel()
    private let captionLabel = UILabel()

    override init(frame: CGRect) {
        super.init(frame: frame)
        layer.cornerRadius = 10
        layer.cornerCurve = .continuous
        layer.borderWidth = 0
        valueLabel.font = Theme.font(14.5, .bold)
        valueLabel.textAlignment = .center
        valueLabel.adjustsFontSizeToFitWidth = true
        valueLabel.minimumScaleFactor = 0.72
        captionLabel.font = Theme.font(10.5, .medium)
        captionLabel.textAlignment = .center
        captionLabel.adjustsFontSizeToFitWidth = true
        captionLabel.minimumScaleFactor = 0.75

        addSubview(valueLabel)
        addSubview(captionLabel)
        refreshAppearance()
    }

    required init?(coder: NSCoder) { fatalError() }

    override func layoutSubviews() {
        super.layoutSubviews()
        let b = bounds.insetBy(dx: 6, dy: 6)
        guard b.width > 0, b.height > 0 else { return }
        let valH: CGFloat = 18
        let capH: CGFloat = 14
        let topY = b.minY + floor(max(0, b.height - (valH + 1.5 + capH)) / 2)
        valueLabel.frame = CGRect(x: b.minX, y: topY, width: b.width, height: valH)
        captionLabel.frame = CGRect(x: b.minX, y: valueLabel.frame.maxY + 1.5, width: b.width, height: capH)
    }

    var valueTextForTests: String { valueLabel.text ?? "" }
    var borderWidthForTests: CGFloat { layer.borderWidth }

    func configure(value: String, caption: String) {
        valueLabel.text = value
        captionLabel.text = caption
        isAccessibilityElement = true
        accessibilityLabel = "\(caption)：\(value)"
    }

    func refreshAppearance() {
        let t = traitCollection
        backgroundColor = Theme.functionKey.resolvedColor(with: t)
        valueLabel.textColor = Theme.keyText.resolvedColor(with: t)
        captionLabel.textColor = Theme.secondaryText.resolvedColor(with: t)
    }

    override func traitCollectionDidChange(_ previous: UITraitCollection?) {
        super.traitCollectionDidChange(previous)
        refreshAppearance()
    }
}

/// OTTOSSOM zero-scroll hardware control deck (2x3 tactile tiles + contextual Xiaohe guide pill) with a pure-frame
/// secondary telemetry drawer (`更多 ›`) for low-frequency toggles, learned lexicon stats & diagnostics.
final class SettingsPanelView: UIView {
    var onClose: (() -> Void)?
    var onChange: (() -> Void)?
    var onResetLearning: (() -> Void)?

    private enum DrawerRowKind {
        case control(icon: UIImageView, label: UILabel, control: UIView)
        case chips(views: [TelemetryChipView], detail: UILabel)
        case toggleChips(button: UIButton, views: [TelemetryChipView], detail: UILabel)
        case reset(icon: UIImageView, button: UIButton)
    }

    private struct DrawerSection {
        let headerLabel: UILabel
        let groupView: UIView
        let dividers: [UIView]
        let rows: [DrawerRowKind]
    }

    private let header = UIView()
    private let headerHairline = CALayer()
    private let statusLabel = UILabel()
    private let titleLabel = UILabel()
    private let mostoImage = UIImageView()
    private let doneButton = UIButton(type: .system)

    // Primary zero-scroll 2x4 hardware control deck (8 tactile tiles)
    private let deckContainer = UIView()
    private let schemeTile = HardwareTileButton()
    private let layoutTile = HardwareTileButton()
    private let oneHandedTile = HardwareTileButton()
    private let fuzzyTile = HardwareTileButton()
    private let correctTile = HardwareTileButton()
    private let hapticTile = HardwareTileButton()
    private let pureLetterTile = HardwareTileButton()
    private let lightTile = HardwareTileButton()
    private var hardwareTiles: [HardwareTileButton] { [schemeTile, layoutTile, oneHandedTile, fuzzyTile, correctTile, hapticTile, pureLetterTile, lightTile] }

    private let accessBanner = UILabel()
    private let utilityRow = UIView()
    private let mostoReturnButton = UIButton(type: .custom)
    private let guidePill = UIButton(type: .custom)
    private let guideLed = CALayer()
    private let offlineStatusLabel = UILabel()
    private let moreButton = UIButton(type: .system)
    /// Exact X origin & width of the main keyboard's bottom-row Mosto key (for 0pt-drift return).
    var mostoAnchorX: CGFloat?
    var mostoAnchorWidth: CGFloat?

    // Secondary low-frequency preferences drawer (pure frame layout — 0 Auto Layout constraints)
    private let moreScroll = UIScrollView()
    private let backDeckButton = UIButton(type: .system)
    private var drawerSections: [DrawerSection] = []

    private let numberControl = UISegmentedControl(items: ["跟随", "九宫格", "全宽"])
    private let englishSwitch = UISwitch()
    private let panguSwitch = UISwitch()
    private let enAutoCapSwitch = UISwitch()
    private let enPredictionSwitch = UISwitch()
    private let topRowDigitsSwitch = UISwitch()
    private let doubleSpacePeriodSwitch = UISwitch()
    private let soundSwitch = UISwitch()
    private let appearance = UISegmentedControl(items: ["自动", "日光", "夜灯"])
    private let styleControl = UISegmentedControl(items: ["Mosto", "简洁"])
    private let lexiconChip = TelemetryChipView()
    private let learnedChip = TelemetryChipView()
    private let learnedLabel = UILabel()
    private let tapsChip = TelemetryChipView()
    private let memChip = TelemetryChipView()
    private let readyChip = TelemetryChipView()
    private let diagLabel = UILabel()
    private let diagToggleButton = UIButton(type: .system)
    private var diagExpanded = false
    private let notePill = UIView()
    private let noteIcon = UIImageView()
    private let note = UILabel()
    private var telemetryChips: [TelemetryChipView] { [lexiconChip, learnedChip, tapsChip, memChip, readyChip] }
    private let resetTrashIcon = UIImageView()
    private var rawDiagnostics = ""
    private var cachedLexiconDisplay = "--"
    private var cachedLearnedDisplay = "0 词"
    private var groups: [UIView] = []
    private var feedbackAvailable = true

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = Theme.touchable
        tintColor = Theme.selection
        for sw in [englishSwitch, panguSwitch, enAutoCapSwitch, enPredictionSwitch, topRowDigitsSwitch, doubleSpacePeriodSwitch, soundSwitch] {
            sw.onTintColor = Theme.selection
        }
        for i in 0..<numberControl.numberOfSegments { numberControl.setWidth(52, forSegmentAt: i) }
        for sc in [numberControl, appearance, styleControl] {
            sc.selectedSegmentTintColor = Theme.selection
            sc.setTitleTextAttributes([.foregroundColor: Theme.selectionText, .font: Theme.font(13, .semibold)], for: .selected)
            sc.setTitleTextAttributes([.foregroundColor: Theme.keyText, .font: Theme.font(13, .medium)], for: .normal)
        }

        // Header: [backDeck capsule when in secondary drawer] / Mosto + title/status + Done pill (pure frame layout)
        backDeckButton.setImage(UIImage(systemName: "chevron.backward", withConfiguration: UIImage.SymbolConfiguration(pointSize: 10.5, weight: .bold)), for: .normal)
        backDeckButton.setTitle(" 概览", for: .normal)
        backDeckButton.titleLabel?.font = Theme.font(12, .semibold)
        backDeckButton.layer.cornerRadius = 14
        backDeckButton.layer.cornerCurve = .continuous
        backDeckButton.layer.borderWidth = 0
        backDeckButton.accessibilityLabel = "返回控制台概览"
        backDeckButton.isHidden = true
        backDeckButton.addTarget(self, action: #selector(closeMore), for: .touchUpInside)

        mostoImage.contentMode = .scaleAspectFit
        mostoImage.image = UIImage(named: "mosto_day", in: Bundle(for: SettingsPanelView.self), with: nil)
        titleLabel.text = "Mosto 控制台"
        titleLabel.font = Theme.font(16, .bold)
        titleLabel.textColor = Theme.keyText
        titleLabel.tag = Self.tagPrimary
        statusLabel.font = Theme.font(11.5, .medium)
        statusLabel.textColor = Theme.secondaryText
        statusLabel.tag = Self.tagSecondary

        let closeCfg = UIImage.SymbolConfiguration(pointSize: 15, weight: .semibold)
        doneButton.setImage(UIImage(systemName: "xmark", withConfiguration: closeCfg), for: .normal)
        doneButton.setTitle(nil, for: .normal)
        doneButton.accessibilityLabel = "关闭设置返回键盘"
        doneButton.layer.cornerRadius = 14
        doneButton.layer.cornerCurve = .continuous
        doneButton.addTarget(self, action: #selector(closeTapped), for: .touchUpInside)

        for v in [backDeckButton, mostoImage, titleLabel, statusLabel, doneButton] as [UIView] {
            header.addSubview(v)
        }
        headerHairline.backgroundColor = Theme.separator.resolvedColor(with: traitCollection).cgColor
        header.layer.addSublayer(headerHairline)
        addSubview(header)

        // Primary 2x4 Hardware Tile Deck
        addSubview(deckContainer)
        schemeTile.addTarget(self, action: #selector(toggleScheme), for: .touchUpInside)
        layoutTile.addTarget(self, action: #selector(toggleLayout), for: .touchUpInside)
        oneHandedTile.addTarget(self, action: #selector(cycleOneHanded), for: .touchUpInside)
        fuzzyTile.addTarget(self, action: #selector(toggleFuzzy), for: .touchUpInside)
        correctTile.addTarget(self, action: #selector(toggleAutocorrect), for: .touchUpInside)
        hapticTile.addTarget(self, action: #selector(toggleHaptic), for: .touchUpInside)
        pureLetterTile.addTarget(self, action: #selector(togglePureLetters), for: .touchUpInside)
        lightTile.addTarget(self, action: #selector(cycleLight), for: .touchUpInside)
        for t in hardwareTiles { deckContainer.addSubview(t) }

        accessBanner.text = "震动与声效需在系统设置开启「允许完全访问」"
        accessBanner.font = Theme.font(11.5, .medium)
        accessBanner.textColor = Theme.correctedMark
        accessBanner.textAlignment = .center
        accessBanner.numberOfLines = 1
        accessBanner.adjustsFontSizeToFitWidth = true
        accessBanner.minimumScaleFactor = 0.78
        accessBanner.isHidden = true
        deckContainer.addSubview(accessBanner)

        deckContainer.addSubview(utilityRow)
        mostoReturnButton.layer.cornerRadius = Metrics.cornerRadius
        mostoReturnButton.layer.cornerCurve = .continuous
        mostoReturnButton.accessibilityLabel = "返回键盘输入"
        mostoReturnButton.addTarget(self, action: #selector(closeTapped), for: .touchUpInside)
        utilityRow.addSubview(mostoReturnButton)
        guidePill.setTitle("   键位提示", for: .normal)
        guidePill.titleLabel?.font = Theme.font(11.5, .semibold)
        guidePill.titleLabel?.adjustsFontSizeToFitWidth = true
        guidePill.titleLabel?.minimumScaleFactor = 0.85
        guidePill.layer.cornerRadius = 15
        guidePill.layer.cornerCurve = .continuous
        guidePill.layer.borderWidth = 0
        guideLed.cornerRadius = 2.25
        guidePill.layer.addSublayer(guideLed)
        guidePill.addTarget(self, action: #selector(toggleGuide), for: .touchUpInside)
        utilityRow.addSubview(guidePill)

        offlineStatusLabel.text = "纯离线 · 偏好独立保存于键盘内"
        offlineStatusLabel.font = Theme.font(11.5, .medium)
        offlineStatusLabel.textColor = Theme.secondaryText
        offlineStatusLabel.adjustsFontSizeToFitWidth = true
        offlineStatusLabel.minimumScaleFactor = 0.85
        utilityRow.addSubview(offlineStatusLabel)

        moreButton.setTitle("更多 ›", for: .normal)
        moreButton.titleLabel?.font = Theme.font(12, .semibold)
        moreButton.titleLabel?.adjustsFontSizeToFitWidth = true
        moreButton.titleLabel?.minimumScaleFactor = 0.85
        moreButton.layer.cornerRadius = 15
        moreButton.layer.cornerCurve = .continuous
        moreButton.addTarget(self, action: #selector(openMore), for: .touchUpInside)
        utilityRow.addSubview(moreButton)

        // Secondary OTTOSSOM Instrument Drawer (`moreScroll`)
        moreScroll.isHidden = true
        moreScroll.alwaysBounceHorizontal = false
        moreScroll.showsHorizontalScrollIndicator = false
        moreScroll.disableAllEdgeEffects()
        addSubview(moreScroll)

        addSection("输入与英文", rows: [
            makeControlRow("中英混输", icon: "globe", control: englishSwitch),
            makeControlRow("中英自动留白", icon: "space", control: panguSwitch),
            makeControlRow("英文句首大写", icon: "textformat.size", control: enAutoCapSwitch),
            makeControlRow("英文联想", icon: "text.bubble", control: enPredictionSwitch),
        ])

        addSection("按键与手感", rows: [
            makeControlRow("123 数字键", icon: "number.square", control: numberControl),
            makeControlRow("首行上滑数字", icon: "123.rectangle", control: topRowDigitsSwitch),
            makeControlRow("双击空格句号", icon: "text.cursor", control: doubleSpacePeriodSwitch),
            makeControlRow("按键声效", icon: "speaker.wave.2", control: soundSwitch),
        ])

        addSection("外观", rows: [
            makeControlRow("风格", icon: "paintpalette", control: styleControl),
            makeControlRow("光线", icon: "sun.max", control: appearance),
        ])

        lexiconChip.configure(value: "--", caption: "内置词库")
        learnedChip.configure(value: "0 词", caption: "已学习")
        learnedLabel.font = Theme.font(12, .medium)
        learnedLabel.textColor = Theme.secondaryText
        learnedLabel.tag = Self.tagSecondary
        learnedLabel.numberOfLines = 0
        learnedLabel.isHidden = true

        resetTrashIcon.contentMode = .scaleAspectFit
        resetTrashIcon.image = UIImage(systemName: "trash", withConfiguration: UIImage.SymbolConfiguration(pointSize: 13.5, weight: .semibold))
        resetButton.setTitle("清空已学习的词语与触点习惯", for: .normal)
        resetButton.titleLabel?.font = Theme.font(14, .semibold)
        resetButton.titleLabel?.adjustsFontSizeToFitWidth = true
        resetButton.titleLabel?.minimumScaleFactor = 0.85
        resetButton.contentHorizontalAlignment = .leading
        resetButton.addTarget(self, action: #selector(resetTapped), for: .touchUpInside)

        addSection("本机词库", rows: [
            .chips(views: [lexiconChip, learnedChip], detail: learnedLabel),
            .reset(icon: resetTrashIcon, button: resetButton),
        ])

        tapsChip.configure(value: "--", caption: "本次按键")
        memChip.configure(value: "--", caption: "内存占用")
        readyChip.configure(value: "--", caption: "引擎就绪")
        diagLabel.font = .monospacedDigitSystemFont(ofSize: 11.5, weight: .regular)
        diagLabel.textColor = Theme.secondaryText
        diagLabel.tag = Self.tagSecondary
        diagLabel.numberOfLines = 0
        diagLabel.isHidden = true
        diagToggleButton.setTitle("本机诊断 ▾", for: .normal)
        diagToggleButton.titleLabel?.font = Theme.font(13.5, .medium)
        diagToggleButton.contentHorizontalAlignment = .leading
        diagToggleButton.addTarget(self, action: #selector(toggleDiagSection), for: .touchUpInside)
        if Self.isTestFlight {
            addSection("测试诊断", rows: [
                .toggleChips(button: diagToggleButton, views: [tapsChip, memChip, readyChip], detail: diagLabel),
            ])
        }

        notePill.backgroundColor = Theme.settingsGroup
        notePill.tag = Self.tagGroup
        notePill.layer.cornerRadius = 11
        notePill.layer.cornerCurve = .continuous
        noteIcon.contentMode = .scaleAspectFit
        noteIcon.image = UIImage(systemName: "lock.shield.fill", withConfiguration: UIImage.SymbolConfiguration(pointSize: 12.5, weight: .semibold))
        noteIcon.tintColor = Theme.secondaryText
        note.numberOfLines = 0
        note.font = Theme.font(11.5, .medium)
        note.textColor = Theme.secondaryText
        note.tag = Self.tagSecondary
        note.text = "磨石工坊 · Mosto Works · 纯离线本机运算"
        notePill.addSubview(noteIcon)
        notePill.addSubview(note)
        moreScroll.addSubview(notePill)

        numberControl.addTarget(self, action: #selector(numberChanged), for: .valueChanged)
        for c in [appearance, styleControl] { c.addTarget(self, action: #selector(drawerChanged), for: .valueChanged) }
        for sw in [englishSwitch, panguSwitch, enAutoCapSwitch, enPredictionSwitch, topRowDigitsSwitch, doubleSpacePeriodSwitch, soundSwitch] {
            sw.addTarget(self, action: #selector(drawerChanged), for: .valueChanged)
        }

        styleChrome()
        load()
    }

    required init?(coder: NSCoder) { fatalError() }

    private func destructiveRedColor(for t: UITraitCollection) -> UIColor {
        t.userInterfaceStyle == .dark
            ? UIColor(red: 1.0, green: 0.45, blue: 0.45, alpha: 1)
            : UIColor(red: 0.80, green: 0.16, blue: 0.18, alpha: 1)
    }

    private func styleChrome() {
        let t = traitCollection
        tintColor = Theme.selection
        headerHairline.backgroundColor = Theme.separator.resolvedColor(with: t).cgColor
        let inMore = !moreScroll.isHidden
        mostoImage.isHidden = Theme.plain || inMore
        backDeckButton.isHidden = !inMore
        backDeckButton.backgroundColor = Theme.functionKey
        backDeckButton.setTitleColor(Theme.keyText, for: .normal)
        backDeckButton.tintColor = Theme.keyText
        doneButton.backgroundColor = Theme.plain ? Theme.key : Theme.correctedTint
        let doneFg = Theme.plain ? Theme.keyText : Theme.correctedMark
        doneButton.tintColor = doneFg
        doneButton.setTitleColor(doneFg, for: .normal)
        moreButton.backgroundColor = Theme.functionKey
        moreButton.setTitleColor(Theme.functionText, for: .normal)
        accessBanner.textColor = Theme.correctedMark
        for sc in [numberControl, appearance, styleControl] {
            sc.selectedSegmentTintColor = Theme.selection
            sc.setTitleTextAttributes([.foregroundColor: Theme.selectionText, .font: Theme.font(13, .semibold)], for: .selected)
            sc.setTitleTextAttributes([.foregroundColor: Theme.keyText, .font: Theme.font(13, .medium)], for: .normal)
        }
        for sw in [englishSwitch, panguSwitch, enAutoCapSwitch, enPredictionSwitch, topRowDigitsSwitch, doubleSpacePeriodSwitch, soundSwitch] {
            sw.onTintColor = Theme.selection
        }
        let red = destructiveRedColor(for: t)
        resetButton.setTitleColor(red, for: .normal)
        resetTrashIcon.tintColor = red
        noteIcon.tintColor = (feedbackAvailable ? Theme.secondaryText : Theme.correctedMark).resolvedColor(with: t)
        for tile in hardwareTiles { tile.refreshAppearance() }
        for chip in telemetryChips { chip.refreshAppearance() }
        diagToggleButton.setTitleColor(Theme.secondaryText, for: .normal)
        refreshGuidePill()
    }

    var tileIconsLoadedForTests: Bool { hardwareTiles.allSatisfy(\.hasSymbolForTests) }
    var isResetConfirmingForTests: Bool { resetConfirming }
    var telemetrySummaryForTests: (lexicon: String, learned: String, mem: String, ready: String) {
        (lexiconChip.valueTextForTests, learnedChip.valueTextForTests, memChip.valueTextForTests, readyChip.valueTextForTests)
    }
    var preferredFullHeightForTests: CGFloat {
        let headH: CGFloat = (bounds.height > 60 && bounds.height < 205) ? 36 : 42
        let w = bounds.width > 60 ? bounds.width : 375
        return headH + layoutMoreDrawer(width: w, apply: false) + 2
    }
    var constraintCountForTests: Int {
        func count(_ v: UIView) -> Int {
            let own = (v is UISwitch || v is UISegmentedControl) ? 0 : v.constraints.count
            return own + v.subviews.reduce(0) { $0 + count($1) }
        }
        return count(self)
    }

    private func refreshGuidePill() {
        let s = KeyboardSettings.shared
        let on = s.xiaoheGuide
        let t = traitCollection
        guidePill.isHidden = s.scheme != 0
        offlineStatusLabel.isHidden = !guidePill.isHidden
        guidePill.backgroundColor = (on ? Theme.key : Theme.functionKey)
        guidePill.setTitleColor(on ? Theme.keyText : Theme.functionText, for: .normal)
        guidePill.accessibilityLabel = "键位提示"
        guidePill.accessibilityValue = on ? "开" : "关"
        guidePill.accessibilityTraits = on ? [.button, .selected] : .button
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        guideLed.backgroundColor = (on ? Theme.statusLedActive : Theme.statusLedMuted).resolvedColor(with: t).cgColor
        CATransaction.commit()
    }

    private func makeControlRow(_ text: String, icon: String, control: UIView) -> DrawerRowKind {
        let iv = UIImageView(image: UIImage(systemName: icon, withConfiguration: UIImage.SymbolConfiguration(pointSize: 13.5, weight: .medium)))
        iv.contentMode = .scaleAspectFit
        iv.tintColor = Theme.secondaryText
        iv.tag = Self.tagIcon

        let l = UILabel()
        l.text = text
        l.font = .systemFont(ofSize: 14.5, weight: .medium)
        l.textColor = Theme.keyText
        l.tag = Self.tagPrimary
        l.numberOfLines = 1
        control.accessibilityLabel = text
        return .control(icon: iv, label: l, control: control)
    }

    private func addSection(_ title: String, rows: [DrawerRowKind]) {
        let cap = UILabel()
        cap.text = title
        cap.font = .systemFont(ofSize: 12)
        cap.textColor = Theme.secondaryText
        cap.tag = Self.tagSecondary
        moreScroll.addSubview(cap)

        let group = UIView()
        group.backgroundColor = Theme.settingsGroup
        group.tag = Self.tagGroup
        group.layer.cornerRadius = 12
        group.layer.cornerCurve = .continuous
        moreScroll.addSubview(group)
        groups.append(group)

        var dividers: [UIView] = []
        for (i, r) in rows.enumerated() {
            if i > 0 {
                let line = UIView()
                line.backgroundColor = Theme.separator
                line.tag = Self.tagLine
                group.addSubview(line)
                dividers.append(line)
            }
            switch r {
            case .control(let iv, let lbl, let ctrl):
                group.addSubview(iv)
                group.addSubview(lbl)
                group.addSubview(ctrl)
            case .chips(let views, let detail):
                for chip in views { group.addSubview(chip) }
                group.addSubview(detail)
            case .toggleChips(let btn, let views, let detail):
                group.addSubview(btn)
                for chip in views { group.addSubview(chip) }
                group.addSubview(detail)
            case .reset(let iv, let btn):
                group.addSubview(iv)
                group.addSubview(btn)
            }
        }
        drawerSections.append(DrawerSection(headerLabel: cap, groupView: group, dividers: dividers, rows: rows))
    }

    @discardableResult
    private func layoutMoreDrawer(width w: CGFloat, apply: Bool) -> CGFloat {
        guard w > 60 else { return 0 }
        var y: CGFloat = 10
        let groupW = max(40, w - 24)
        let pxScale = 1 / UIScreen.main.scale
        for sec in drawerSections {
            if apply { sec.headerLabel.frame = CGRect(x: 16, y: y, width: max(0, w - 32), height: 16) }
            y += 22
            var gy: CGFloat = 0
            for (idx, row) in sec.rows.enumerated() {
                if idx > 0 {
                    if apply { sec.dividers[idx - 1].frame = CGRect(x: 0, y: gy, width: groupW, height: pxScale) }
                    gy += pxScale
                }
                switch row {
                case .control(let iv, let lbl, let ctrl):
                    let fit = ctrl.sizeThatFits(CGSize(width: max(80, groupW * 0.60), height: 34))
                    let maxCtrlW = max(44, groupW - 14 - 17 - 7 - 56 - 8 - 12)
                    let preferredW = (ctrl === numberControl) ? max(156, fit.width) : fit.width
                    let ctrlW = min(max(44, ceil(preferredW)), maxCtrlW)
                    let ctrlH = min(31, max(27, ceil(fit.height)))
                    let rowH: CGFloat = max(38, ctrlH + 8)
                    if apply {
                        iv.frame = CGRect(x: 14, y: gy + floor((rowH - 17) / 2), width: 17, height: 17)
                        let ctrlX = groupW - 12 - ctrlW
                        ctrl.frame = CGRect(x: ctrlX, y: gy + floor((rowH - ctrlH) / 2), width: ctrlW, height: ctrlH)
                        let lblX: CGFloat = 14 + 17 + 7
                        lbl.frame = CGRect(x: lblX, y: gy + 6, width: max(20, ctrlX - lblX - 8), height: rowH - 12)
                    }
                    gy += rowH
                case .chips(let chips, let detail):
                    let topPad: CGFloat = 8
                    let chipH: CGFloat = 50
                    let botPad: CGFloat = 8
                    let innerW = max(40, groupW - 26)
                    let gap: CGFloat = 8
                    let count = CGFloat(max(1, chips.count))
                    let chipW = max(20, (innerW - gap * (count - 1)) / count)
                    if apply {
                        for (ci, chip) in chips.enumerated() {
                            chip.frame = CGRect(x: 14 + CGFloat(ci) * (chipW + gap), y: gy + topPad, width: chipW, height: chipH)
                        }
                    }
                    gy += topPad + chipH
                    if !detail.isHidden, let txt = detail.text, !txt.isEmpty {
                        let dH = max(16, ceil(detail.sizeThatFits(CGSize(width: innerW, height: 400)).height))
                        gy += 6
                        if apply { detail.frame = CGRect(x: 14, y: gy, width: innerW, height: dH) }
                        gy += dH
                    }
                    gy += botPad
                case .toggleChips(let btn, let chips, let detail):
                    let toggleH: CGFloat = 38
                    if apply {
                        btn.frame = CGRect(x: 14, y: gy + 2, width: max(40, groupW - 28), height: toggleH - 4)
                    }
                    gy += toggleH
                    if diagExpanded {
                        let topPad: CGFloat = 4
                        let chipH: CGFloat = 50
                        let botPad: CGFloat = 8
                        let innerW = max(40, groupW - 26)
                        let gap: CGFloat = 8
                        let count = CGFloat(max(1, chips.count))
                        let chipW = max(20, (innerW - gap * (count - 1)) / count)
                        if apply {
                            for (ci, chip) in chips.enumerated() {
                                chip.isHidden = false
                                chip.frame = CGRect(x: 14 + CGFloat(ci) * (chipW + gap), y: gy + topPad, width: chipW, height: chipH)
                            }
                        }
                        gy += topPad + chipH
                        if !detail.isHidden, let txt = detail.text, !txt.isEmpty {
                            let dH = max(16, ceil(detail.sizeThatFits(CGSize(width: innerW, height: 400)).height))
                            gy += 6
                            if apply { detail.frame = CGRect(x: 14, y: gy, width: innerW, height: dH) }
                            gy += dH
                        }
                        gy += botPad
                    } else if apply {
                        for chip in chips { chip.isHidden = true }
                    }
                case .reset(let iv, let btn):
                    let rowH: CGFloat = 42
                    if apply {
                        iv.frame = CGRect(x: 14, y: gy + floor((rowH - 16) / 2), width: 16, height: 16)
                        let bx: CGFloat = 14 + 16 + 7
                        btn.frame = CGRect(x: bx, y: gy + 4, width: max(40, groupW - bx - 12), height: rowH - 8)
                    }
                    gy += rowH
                }
            }
            if apply { sec.groupView.frame = CGRect(x: 12, y: y, width: groupW, height: gy) }
            y += gy + 10
        }
        let noteTextW = max(40, groupW - 24 - 15 - 7)
        let noteH = max(16, ceil(note.sizeThatFits(CGSize(width: noteTextW, height: 240)).height))
        let pillH = noteH + 16
        if apply {
            notePill.frame = CGRect(x: 12, y: y, width: groupW, height: pillH)
            noteIcon.frame = CGRect(x: 12, y: floor((pillH - 15) / 2), width: 15, height: 15)
            note.frame = CGRect(x: 12 + 15 + 7, y: 8, width: noteTextW, height: noteH)
        }
        return y + pillH + 12
    }

    static let isTestFlight: Bool = {
        #if DEBUG
        return true
        #else
        return false
        #endif
    }()

    private static let tagPrimary = 9_701, tagSecondary = 9_702, tagGroup = 9_703, tagLine = 9_704, tagIcon = 9_705

    func themeChanged() {
        styleChrome()
        func walk(_ v: UIView) {
            switch v.tag {
            case Self.tagPrimary: (v as? UILabel)?.textColor = Theme.keyText
            case Self.tagSecondary: (v as? UILabel)?.textColor = Theme.secondaryText
            case Self.tagGroup: v.backgroundColor = Theme.settingsGroup
            case Self.tagLine: v.backgroundColor = Theme.separator
            case Self.tagIcon: (v as? UIImageView)?.tintColor = Theme.secondaryText
            default: break
            }
            v.subviews.forEach(walk)
        }
        walk(self)
        load()
    }

    func setNight(_ night: Bool) {
        let name = night ? "mosto_night" : "mosto_day"
        mostoImage.image = UIImage(named: name, in: Bundle(for: SettingsPanelView.self), with: nil)
        updateMostoReturnArtwork(night: night)
        updateStatus(night: night)
    }

    private func updateMostoReturnArtwork(night: Bool? = nil) {
        _ = night
        mostoReturnButton.backgroundColor = Theme.functionKey
        mostoReturnButton.layer.shadowColor = Theme.functionLip.resolvedColor(with: traitCollection).cgColor
        mostoReturnButton.layer.shadowOpacity = 1
        mostoReturnButton.layer.shadowRadius = Metrics.shadowBlur
        mostoReturnButton.layer.shadowOffset = CGSize(width: 0, height: Metrics.lip)
        let cfg = UIImage.SymbolConfiguration(pointSize: 16, weight: .semibold)
        mostoReturnButton.setImage(UIImage(systemName: "keyboard.chevron.compact.down", withConfiguration: cfg), for: .normal)
        mostoReturnButton.tintColor = Theme.keyText
    }

    override func traitCollectionDidChange(_ previous: UITraitCollection?) {
        super.traitCollectionDidChange(previous)
        styleChrome()
    }

    private func updateStatus(night: Bool? = nil) {
        let s = KeyboardSettings.shared
        let light = night.map { $0 ? "夜灯" : "日光" } ?? (["自动", "日光", "夜灯"][s.appearance])
        statusLabel.text = "\(s.style == 1 ? "简洁 · \(light)" : light) · \(s.scheme == 0 ? "双拼" : "全拼") · \(s.pinyinGrid ? "九宫格" : "全键盘")"
    }

    func load() {
        let s = KeyboardSettings.shared
        updateMostoReturnArtwork()
        updateStatus()

        schemeTile.configure(
            icon: "character.textbox",
            eyebrow: "方案",
            value: s.scheme == 0 ? "双拼" : "全拼",
            active: s.scheme == 0,
            isModeSelector: true,
            spoken: "输入方案：\(s.scheme == 0 ? "双拼" : "全拼")"
        )
        layoutTile.configure(
            icon: s.pinyinGrid ? "square.grid.3x3" : "keyboard",
            eyebrow: "布局",
            value: s.pinyinGrid ? "九宫格" : "全键盘",
            active: s.pinyinGrid,
            isModeSelector: true,
            spoken: "键盘布局：\(s.pinyinGrid ? "九宫格" : "全键盘")"
        )
        let oneHandedTitles = ["全宽", "左手", "右手"]
        let oneHandedIcons = ["rectangle.split.1x2", "hand.point.left", "hand.point.right"]
        oneHandedTile.configure(
            icon: oneHandedIcons[s.oneHandedMode],
            eyebrow: "单手",
            value: oneHandedTitles[s.oneHandedMode],
            active: s.oneHandedMode != 0,
            isModeSelector: true,
            spoken: "竖屏单手：\(oneHandedTitles[s.oneHandedMode])"
        )
        fuzzyTile.configure(
            icon: "waveform",
            eyebrow: "模糊音",
            value: s.fuzzyPinyin ? "开启" : "关闭",
            active: s.fuzzyPinyin,
            spoken: "模糊音：\(s.fuzzyPinyin ? "开启" : "关闭")"
        )
        correctTile.configure(
            icon: "wand.and.stars",
            eyebrow: "纠错",
            value: s.autocorrect ? "开启" : "关闭",
            active: s.autocorrect,
            spoken: "触点纠错：\(s.autocorrect ? "智能开启" : "已关闭")"
        )
        let prof = HapticProfile(rawValue: s.hapticProfile) ?? .crisp
        hapticTile.configure(
            icon: "iphone.radiowaves.left.and.right",
            eyebrow: "震动",
            value: feedbackAvailable ? (s.feedback ? prof.title : "关闭") : "需访问",
            active: feedbackAvailable && s.feedback,
            locked: !feedbackAvailable,
            spoken: "按键震动：\(feedbackAvailable ? (s.feedback ? prof.deckValue : "已关闭") : "需允许完全访问")"
        )
        pureLetterTile.configure(
            icon: "a.square",
            eyebrow: "纯字母",
            value: s.enPureLetters ? "开启" : "关闭",
            active: s.enPureLetters,
            spoken: "英文纯字母模式：\(s.enPureLetters ? "开启" : "关闭")"
        )
        let lightIcon: String
        let lightTitle: String
        if s.style == 1 {
            lightIcon = "keyboard"
            lightTitle = "简洁"
        } else {
            lightIcon = ["circle.lefthalf.filled", "sun.max.fill", "moon.stars.fill"][s.appearance]
            lightTitle = ["自动", "日光", "夜灯"][s.appearance]
        }
        lightTile.configure(
            icon: lightIcon,
            eyebrow: "皮肤",
            value: lightTitle,
            active: true,
            spoken: "键盘皮肤：\(s.style == 1 ? "简洁模式" : "Mosto \(lightTitle)")"
        )

        numberControl.selectedSegmentIndex = s.numberPadMode
        englishSwitch.isOn = s.english
        panguSwitch.isOn = s.panguSpacing
        enAutoCapSwitch.isOn = s.enAutoCap
        enPredictionSwitch.isOn = s.enPrediction
        topRowDigitsSwitch.isOn = s.topRowDigits
        doubleSpacePeriodSwitch.isOn = s.doubleSpacePeriod
        soundSwitch.isOn = feedbackAvailable && s.keySound
        soundSwitch.isEnabled = feedbackAvailable
        appearance.selectedSegmentIndex = s.appearance
        styleControl.selectedSegmentIndex = s.style
        refreshGuidePill()
        setNeedsLayout()
    }

    func setNote(_ text: String) {
        let needsAccess = !feedbackAvailable || text.contains("允许完全访问")
        noteIcon.image = UIImage(
            systemName: needsAccess ? "exclamationmark.shield.fill" : "lock.shield.fill",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 12.5, weight: .semibold)
        )
        noteIcon.tintColor = (needsAccess ? Theme.correctedMark : Theme.secondaryText).resolvedColor(with: traitCollection)
        note.text = needsAccess
            ? "需在「设置 › Mosto键盘」开启完全访问以启用震动与声音 · 词库全程离线"
            : "磨石工坊 · Mosto Works · 纯离线本机运算"
        setNeedsLayout()
    }

    func setFeedbackAvailable(_ ok: Bool) {
        feedbackAvailable = ok
        accessBanner.isHidden = ok
        hapticTile.isEnabled = ok
        soundSwitch.isEnabled = ok
        setNote("")
        load()
    }

    private static func extractInt(after marker: String, in text: String) -> Int? {
        guard let r = text.range(of: marker) else { return nil }
        var rest = text[r.upperBound...]
        while let ch = rest.first, !ch.isNumber {
            if !ch.isWhitespace { break }
            rest.removeFirst()
        }
        let digits = rest.prefix(while: \.isNumber)
        return digits.isEmpty ? nil : Int(digits)
    }

    func setLearned(_ text: String) {
        learnedLabel.text = text
        if text.contains("已清空") {
            cachedLearnedDisplay = "已清空"
            learnedChip.configure(value: cachedLearnedDisplay, caption: "已学习")
            lexiconChip.configure(value: cachedLexiconDisplay, caption: "内置词库")
            learnedLabel.isHidden = true
            return
        }
        if let lex = Self.extractInt(after: "词库 ", in: text),
           let learned = Self.extractInt(after: "已学习 ", in: text) {
            cachedLexiconDisplay = lex >= 10_000 ? "\(lex / 10_000)万+" : "\(lex)"
            cachedLearnedDisplay = "\(learned) 词"
            lexiconChip.configure(value: cachedLexiconDisplay, caption: "内置词库")
            learnedChip.configure(value: cachedLearnedDisplay, caption: "已学习")
            learnedLabel.isHidden = true
        } else {
            learnedLabel.isHidden = text.isEmpty
        }
        setNeedsLayout()
    }

    func setDiagnostics(_ text: String) {
        rawDiagnostics = text
        diagLabel.text = text
        let tapsVal = Self.extractInt(after: "本次按键 ", in: text).map { "\($0) 次" } ?? "--"
        let memVal = Self.extractInt(after: "内存 ", in: text).map { "\($0) MB" } ?? "--"
        let readyVal = Self.extractInt(after: "引擎就绪 ", in: text).map { "\($0) ms" } ?? "--"
        tapsChip.configure(value: tapsVal, caption: "本次按键")
        memChip.configure(value: memVal, caption: "内存占用")
        readyChip.configure(value: readyVal, caption: "引擎就绪")
        let alertOnly = text.contains("精简模式") || text.contains("内存警告")
        diagLabel.isHidden = !alertOnly
        setNeedsLayout()
    }

    /// Snapshot & compatibility helper: keeps the primary zero-scroll Hardware Deck focused.
    func demoScrollToFeedback() {
        moreScroll.isHidden = true
        deckContainer.isHidden = false
        styleChrome()
        setNeedsLayout()
    }

    var diagnosticsText: String { rawDiagnostics }

    // MARK: - Actions & Test Hooks

    private let resetButton = UIButton(type: .system)
    private var resetConfirming = false

    private var canProvideHaptic: Bool { feedbackAvailable && KeyboardSettings.shared.feedback }

    private func notifyTileChange() {
        if canProvideHaptic { UISelectionFeedbackGenerator().selectionChanged() }
        load()
        onChange?()
    }

    @objc private func toggleScheme() {
        let s = KeyboardSettings.shared
        s.scheme = s.scheme == 0 ? 1 : 0
        notifyTileChange()
    }

    @objc private func toggleLayout() {
        let s = KeyboardSettings.shared
        s.pinyinGrid.toggle()
        notifyTileChange()
    }

    @objc private func cycleLight() {
        let s = KeyboardSettings.shared
        if s.style == 1 {
            s.style = 0; s.appearance = 0
        } else if s.appearance == 0 {
            s.appearance = 1
        } else if s.appearance == 1 {
            s.appearance = 2
        } else {
            s.style = 1; s.appearance = 0
        }
        notifyTileChange()
    }

    @objc private func toggleHaptic() {
        guard feedbackAvailable else { return }
        let s = KeyboardSettings.shared
        if !s.feedback {
            s.feedback = true
            s.hapticProfile = 0
        } else if s.hapticProfile < 2 {
            s.hapticProfile += 1
        } else {
            s.feedback = false
            s.hapticProfile = 0
        }
        if s.feedback {
            let prof = HapticProfile(rawValue: s.hapticProfile) ?? .crisp
            let t = SystemFeedbackPlayer.tunedImpact(for: prof, firm: false)
            UIImpactFeedbackGenerator(style: t.style).impactOccurred(intensity: t.intensity)
        }
        load()
        onChange?()
    }

    @objc private func cycleOneHanded() {
        let s = KeyboardSettings.shared
        s.oneHandedMode = (s.oneHandedMode + 1) % 3
        notifyTileChange()
    }

    @objc private func toggleFuzzy() {
        KeyboardSettings.shared.fuzzyPinyin.toggle()
        notifyTileChange()
    }

    @objc private func togglePureLetters() {
        KeyboardSettings.shared.enPureLetters.toggle()
        notifyTileChange()
    }

    @objc private func toggleAutocorrect() {
        KeyboardSettings.shared.autocorrect.toggle()
        notifyTileChange()
    }

    @objc private func toggleGuide() {
        KeyboardSettings.shared.xiaoheGuide.toggle()
        notifyTileChange()
    }

    @objc private func toggleDiagSection() {
        diagExpanded.toggle()
        diagToggleButton.setTitle(diagExpanded ? "本机诊断 ▴" : "本机诊断 ▾", for: .normal)
        setNeedsLayout()
    }

    @objc private func openMore() {
        if canProvideHaptic { UISelectionFeedbackGenerator().selectionChanged() }
        deckContainer.isHidden = true
        moreScroll.isHidden = false
        moreScroll.setContentOffset(.zero, animated: false)
        styleChrome()
        setNeedsLayout()
    }

    private func resetConfirmationPrompt() {
        resetConfirming = false
        resetButton.setTitle("清空已学习的词语与触点习惯", for: .normal)
    }

    @objc private func closeMore() {
        if canProvideHaptic { UISelectionFeedbackGenerator().selectionChanged() }
        resetConfirmationPrompt()
        moreScroll.isHidden = true
        deckContainer.isHidden = false
        styleChrome()
        setNeedsLayout()
    }

    @objc private func drawerChanged() {
        if canProvideHaptic { UISelectionFeedbackGenerator().selectionChanged() }
        let s = KeyboardSettings.shared
        s.english = englishSwitch.isOn
        s.panguSpacing = panguSwitch.isOn
        s.enAutoCap = enAutoCapSwitch.isOn
        s.enPrediction = enPredictionSwitch.isOn
        s.topRowDigits = topRowDigitsSwitch.isOn
        s.doubleSpacePeriod = doubleSpacePeriodSwitch.isOn
        if feedbackAvailable { s.keySound = soundSwitch.isOn }
        if appearance.selectedSegmentIndex >= 0 {
            s.appearance = appearance.selectedSegmentIndex
        }
        if styleControl.selectedSegmentIndex >= 0 {
            s.style = styleControl.selectedSegmentIndex
        }
        load()
        onChange?()
    }

    @objc private func numberChanged() {
        if canProvideHaptic { UISelectionFeedbackGenerator().selectionChanged() }
        KeyboardSettings.shared.numberPadMode = max(0, min(2, numberControl.selectedSegmentIndex))
        onChange?()
    }

    @objc private func closeTapped() {
        if canProvideHaptic { UISelectionFeedbackGenerator().selectionChanged() }
        resetConfirmationPrompt()
        moreScroll.isHidden = true
        deckContainer.isHidden = false
        styleChrome()
        onClose?()
    }

    @objc private func resetTapped() {
        if !resetConfirming {
            resetConfirming = true
            if canProvideHaptic { UINotificationFeedbackGenerator().notificationOccurred(.warning) }
            resetButton.setTitle("确认清空？再点一次立即清空", for: .normal)
            DispatchQueue.main.asyncAfter(deadline: .now() + 3.0) { [weak self] in
                guard let self, self.resetConfirming else { return }
                self.resetConfirmationPrompt()
            }
        } else {
            resetConfirmationPrompt()
            if canProvideHaptic { UINotificationFeedbackGenerator().notificationOccurred(.success) }
            onResetLearning?()
        }
    }

    var hardwareTileCountForTests: Int { hardwareTiles.count }
    var numberControlSegmentCountForTests: Int { numberControl.numberOfSegments }
    var numberControlSelectedIndexForTests: Int { numberControl.selectedSegmentIndex }
    var showingMoreForTests: Bool { !moreScroll.isHidden }
    var allTilesSculptedBorderlessForTests: Bool {
        hardwareTiles.allSatisfy { $0.hasSculptedSurfaceForTests && $0.borderWidthForTests == 0 && $0.shadowRadiusForTests >= 1.2 }
    }
    var hardwareTileShadowsZeroForTests: Bool {
        hardwareTiles.allSatisfy { $0.layer.shadowOpacity == 0 && $0.shadowRadiusForTests == 0 && $0.borderWidthForTests == 0 }
    }
    var activeLedHaloCountForTests: Int { hardwareTiles.filter(\.activeLedHaloVisibleForTests).count }
    var chromePillsBorderlessForTests: Bool {
        backDeckButton.layer.borderWidth == 0 && guidePill.layer.borderWidth == 0 && telemetryChips.allSatisfy { $0.borderWidthForTests == 0 }
    }
    var backDeckButtonInHeaderForTests: Bool { backDeckButton.isDescendant(of: header) && !backDeckButton.isHidden && mostoImage.isHidden }
    func toggleMoreForTests() { if moreScroll.isHidden { openMore() } else { closeMore() } }
    func tapSchemeTileForTests() { toggleScheme() }
    func tapHapticTileForTests() { toggleHaptic() }
    func tapOneHandedTileForTests() { cycleOneHanded() }
    func tapPureLetterTileForTests() { togglePureLetters() }
    var maxTileHeightForTests: CGFloat { hardwareTiles.map(\.frame.height).max() ?? 0 }
    var doneButtonUsesGearForTests: Bool { doneButton.image(for: .normal) != nil && doneButton.title(for: .normal) == nil }
    var mostoReturnFrameInSelfForTests: CGRect { utilityRow.convert(mostoReturnButton.frame, to: self) }
    var utilityRowNonOverlappingForTests: Bool {
        let guideOk = guidePill.isHidden || (!guidePill.frame.intersects(moreButton.frame) && guidePill.frame.minX >= 0 && guidePill.frame.maxX <= utilityRow.bounds.width + 0.5)
        let offlineOk = offlineStatusLabel.isHidden || (!offlineStatusLabel.frame.intersects(moreButton.frame) && offlineStatusLabel.frame.minX >= 0 && offlineStatusLabel.frame.maxX <= utilityRow.bounds.width + 0.5)
        return guideOk && offlineOk
            && moreButton.frame.minX >= 0
            && moreButton.frame.maxX <= utilityRow.bounds.width + 0.5
    }
    var bannerNonOverlappingForTests: Bool {
        accessBanner.isHidden || (!accessBanner.frame.intersects(utilityRow.frame) && !accessBanner.frame.intersects(hapticTile.frame))
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let w = bounds.width, h = bounds.height
        guard w > 60, h > 60 else { return }
        let headH: CGFloat = h < 205 ? 36 : 42
        header.frame = CGRect(x: 0, y: 0, width: w, height: headH)
        let sidePad: CGFloat = w > 500 ? Metrics.sideInsetLandscape : Metrics.sideInset
        let edgeAlign = sidePad + Metrics.gapX / 2
        let doneW: CGFloat = 34, doneH: CGFloat = 28
        doneButton.frame = CGRect(x: w - edgeAlign - doneW + 3, y: floor((headH - doneH) / 2), width: doneW, height: doneH)
        var textLeadX: CGFloat = 12
        if !backDeckButton.isHidden {
            let backW: CGFloat = 64, backH: CGFloat = 28
            backDeckButton.frame = CGRect(x: 12, y: floor((headH - backH) / 2), width: backW, height: backH)
            textLeadX = 12 + backW + 8
        } else if !mostoImage.isHidden {
            let imgSide: CGFloat = 28
            mostoImage.frame = CGRect(x: 12, y: floor((headH - imgSide) / 2), width: imgSide, height: imgSide)
            textLeadX = 12 + imgSide + 8
        }
        let titleW = max(40, doneButton.frame.minX - 8 - textLeadX)
        let titleH: CGFloat = 19, statusH: CGFloat = 14
        let titlesTop = floor((headH - (titleH + 1 + statusH)) / 2)
        titleLabel.frame = CGRect(x: textLeadX, y: titlesTop, width: titleW, height: titleH)
        statusLabel.frame = CGRect(x: textLeadX, y: titleLabel.frame.maxY + 1, width: titleW, height: statusH)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        headerHairline.frame = CGRect(x: 12, y: headH - 0.5, width: max(0, w - 24), height: 1 / UIScreen.main.scale)
        CATransaction.commit()

        let bodyFrame = CGRect(x: 0, y: headH, width: w, height: max(0, h - headH))
        deckContainer.frame = bodyFrame
        moreScroll.frame = bodyFrame

        // Layout 2x4 Hardware Tile Matrix inside `deckContainer` (8 tiles, 0 scroll in portrait & landscape)
        let compactH = h < 205
        let padX: CGFloat = 8
        let gapX: CGFloat = 6
        let gapY: CGFloat = compactH ? 4 : 8
        let bannerH: CGFloat = accessBanner.isHidden ? 0 : (compactH ? 16 : 18)
        let utilH: CGFloat = compactH ? 28 : 34
        let padTop: CGFloat = compactH ? 4 : 10
        let padBot: CGFloat = compactH ? 4 : 10
        let availH = bodyFrame.height - padTop - padBot - utilH - bannerH - gapY * (accessBanner.isHidden ? 2 : 3)
        let rowH = min(84, max(compactH ? 38 : 42, floor(availH / 2)))
        let colW = max(36, (w - padX * 2 - gapX * 3) / 4)
        let row1 = [schemeTile, layoutTile, oneHandedTile, fuzzyTile]
        let row2 = [correctTile, hapticTile, pureLetterTile, lightTile]
        for (i, tile) in row1.enumerated() {
            tile.frame = CGRect(x: padX + CGFloat(i) * (colW + gapX), y: padTop, width: colW, height: rowH)
        }
        let y2 = padTop + rowH + gapY
        for (i, tile) in row2.enumerated() {
            tile.frame = CGRect(x: padX + CGFloat(i) * (colW + gapX), y: y2, width: colW, height: rowH)
        }
        var nextY = y2 + rowH + gapY
        if !accessBanner.isHidden {
            accessBanner.frame = CGRect(x: padX, y: nextY, width: w - padX * 2, height: bannerH)
            nextY += bannerH + gapY
        }
        utilityRow.frame = CGRect(x: padX, y: min(nextY, max(nextY, bodyFrame.height - utilH - padBot)), width: w - padX * 2, height: utilH)
        let uw = utilityRow.bounds.width
        let gapUtil: CGFloat = 6
        let moreW = min(76, max(64, (uw * 0.20).rounded()))
        moreButton.frame = CGRect(x: uw - moreW, y: 0, width: moreW, height: utilH)
        let mrW = max(34, min(44, mostoAnchorWidth ?? 36))
        let desiredMrX = (mostoAnchorX ?? (padX + 48)) - padX
        let mrX = max(0, min(desiredMrX, max(0, uw - moreW - gapUtil - mrW)))
        mostoReturnButton.frame = CGRect(x: mrX, y: 0, width: mrW, height: utilH)
        let afterMostoX = mostoReturnButton.frame.maxX + gapUtil
        let midAvail = max(40, moreButton.frame.minX - gapUtil - afterMostoX)
        let guideW = min(100, max(80, (uw * 0.26).rounded()))
        guidePill.frame = CGRect(x: afterMostoX, y: 0, width: min(guideW, midAvail), height: utilH)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        guideLed.frame = CGRect(x: 9, y: (utilH - 4.5) / 2, width: 4.5, height: 4.5)
        CATransaction.commit()
        offlineStatusLabel.frame = CGRect(x: afterMostoX, y: 0, width: midAvail, height: utilH)

        // Layout secondary `moreScroll` purely with frames
        let drawerH = layoutMoreDrawer(width: w, apply: true)
        moreScroll.contentSize = CGSize(width: w, height: drawerH)
    }
}

extension Notification.Name {
    static let mostoSettingsDidChange = Notification.Name("app.mossling.keyboard.settingsDidChange")
}

final class KeyboardSettings {
    static let shared = KeyboardSettings()
    private let d: UserDefaults

    /// Every choice is stored the moment it is made and only ever changed by the user: an update never resets it
    /// (the keyboard's defaults live strictly in its own standard container, which iOS keeps across updates).
    /// A first install starts in 全拼. Earlier versions started in 小鹤双拼 without storing it: a keyboard that has
    /// been used before (it stored touch habits or any setting) keeps 小鹤双拼, written down now so it stays.
    private init() {
        d = UserDefaults.standard
        if d.object(forKey: "scheme") == nil {
            let usedBefore = ["offsetX", "keyOffsets", "appearance", "autocorrect", "english", "pinyinGrid", "feedback", "keySound"]
                .contains { d.object(forKey: $0) != nil }
            d.set(usedBefore ? 0 : 1, forKey: "scheme")
        }
    }

    var usesStandardDefaultsForTests: Bool { d === UserDefaults.standard }

    private func notify() {
        NotificationCenter.default.post(name: .mostoSettingsDidChange, object: nil)
    }

    /// 0 小鹤双拼, 1 全拼 (PinyinScheme raw value). First install: 全拼 (see init).
    var scheme: Int {
        get { d.object(forKey: "scheme") as? Int ?? 1 }
        set { d.set(newValue, forKey: "scheme"); notify() }
    }
    var autocorrect: Bool {
        get { d.object(forKey: "autocorrect") as? Bool ?? true }
        set { d.set(newValue, forKey: "autocorrect"); notify() }
    }
    /// 小鹤键位提示 (learning mode): letter keys show the initials and finals they stand for.
    var xiaoheGuide: Bool {
        get { d.object(forKey: "xiaoheGuide") as? Bool ?? false }
        set { d.set(newValue, forKey: "xiaoheGuide"); notify() }
    }
    /// 中英混输: English words offered among the Chinese candidates.
    var english: Bool {
        get { d.object(forKey: "english") as? Bool ?? true }
        set { d.set(newValue, forKey: "english"); notify() }
    }
    /// 模糊音（平翘舌 z/zh, c/ch, s/sh, n/l 与前后鼻音 an/ang, en/eng, in/ing，默认关闭）.
    var fuzzyPinyin: Bool {
        get { d.object(forKey: "fuzzyPinyin") as? Bool ?? false }
        set { d.set(newValue, forKey: "fuzzyPinyin"); notify() }
    }
    /// 中英混排自动留白（Pangu spacing，默认关闭，开启后在中英文边界自动加空格）.
    var panguSpacing: Bool {
        get { d.object(forKey: "panguSpacing") as? Bool ?? false }
        set { d.set(newValue, forKey: "panguSpacing"); notify() }
    }
    /// 26 键首行 q–p 上滑/长按直出数字 1–0（默认关闭）.
    var topRowDigits: Bool {
        get { d.object(forKey: "topRowDigits") as? Bool ?? false }
        set { d.set(newValue, forKey: "topRowDigits"); notify() }
    }
    /// 竖屏单手模式：0 全宽, 1 左手, 2 右手（默认 0）.
    var oneHandedMode: Int {
        get { max(0, min(2, d.object(forKey: "oneHandedMode") as? Int ?? 0)) }
        set { d.set(max(0, min(2, newValue)), forKey: "oneHandedMode"); notify() }
    }
    /// 中英文双击空格智能句号（默认开启）.
    var doubleSpacePeriod: Bool {
        get { d.object(forKey: "doubleSpacePeriod") as? Bool ?? true }
        set { d.set(newValue, forKey: "doubleSpacePeriod"); notify() }
    }
    /// 英文句首字母自动大写（默认开启）.
    var enAutoCap: Bool {
        get { d.object(forKey: "enAutoCap") as? Bool ?? true }
        set { d.set(newValue, forKey: "enAutoCap"); notify() }
    }
    /// 英文离线词后联想（默认开启）.
    var enPrediction: Bool {
        get { d.object(forKey: "enPrediction") as? Bool ?? true }
        set { d.set(newValue, forKey: "enPrediction"); notify() }
    }
    /// 英文纯字母模式（关闭英文纠错/联想/句首大写/双击空格句号，直出原生 ASCII 字母，默认关闭）.
    var enPureLetters: Bool {
        get { d.object(forKey: "enPureLetters") as? Bool ?? false }
        set { d.set(newValue, forKey: "enPureLetters"); notify() }
    }
    /// Chinese typed on the 九宫格 pinyin keypad (on) or the full keyboard (off).
    var pinyinGrid: Bool {
        get { d.object(forKey: "pinyinGrid") as? Bool ?? false }
        set { d.set(newValue, forKey: "pinyinGrid"); notify() }
    }
    /// 0 跟随布局 (default: 九宫格布局用九宫格数字盘，全键盘布局用全宽数字页), 1 始终九宫格, 2 始终全宽页.
    var numberPadMode: Int {
        get { max(0, min(2, d.object(forKey: "numberPadMode") as? Int ?? 0)) }
        set { d.set(max(0, min(2, newValue)), forKey: "numberPadMode"); notify() }
    }
    /// 123 opens the 九宫格 number pad (on) or the full numbers-and-symbols page (off).
    /// Mode 0 follows the active Chinese layout (`pinyinGrid`); explicit overrides use 1 (always numpad) or 2 (always full page).
    var numberPad: Bool {
        get {
            switch numberPadMode {
            case 1: return true
            case 2: return false
            default: return pinyinGrid
            }
        }
        set {
            if newValue == pinyinGrid {
                d.removeObject(forKey: "numberPadMode")
            } else {
                d.set(newValue ? 1 : 2, forKey: "numberPadMode")
            }
            notify()
        }
    }
    /// 0 自动 (follows the system's light / dark mode), 1 日光, 2 夜灯. (The old 3 "晚上" reads as 自动.)
    /// 0 Mosto, 1 简洁 (无主题).
    var style: Int {
        get { d.object(forKey: "style") as? Int ?? 0 }
        set { d.set(newValue, forKey: "style"); notify() }
    }
    var appearance: Int {
        get { min(d.object(forKey: "appearance") as? Int ?? 0, 3) % 3 }
        set { d.set(newValue, forKey: "appearance"); notify() }
    }

    /// Haptic tap on key down (the key kept its old name: it used to switch sound and haptics together).
    var feedback: Bool {
        get { d.object(forKey: "feedback") as? Bool ?? true }
        set { d.set(newValue, forKey: "feedback"); notify() }
    }
    /// 0 轻脆 (default), 1 机械, 2 静谧.
    var hapticProfile: Int {
        get { max(0, min(2, d.object(forKey: "hapticProfile") as? Int ?? 0)) }
        set { d.set(max(0, min(2, newValue)), forKey: "hapticProfile"); notify() }
    }
    /// The system keyboard's click sounds on key down (follow the ring / silent switch). Until set on its own it
    /// follows the old combined switch.
    var keySound: Bool {
        get { d.object(forKey: "keySound") as? Bool ?? feedback }
        set { d.set(newValue, forKey: "keySound"); notify() }
    }
    /// Learned per-key touch offsets (SpatialModel.keyOffsetsList).
    var keyOffsets: [String: [Double]] {
        get { d.dictionary(forKey: "keyOffsets") as? [String: [Double]] ?? [:] }
        set { d.set(newValue, forKey: "keyOffsets") }
    }
    var touchOffset: (Double, Double) {
        get { (d.double(forKey: "offsetX"), d.double(forKey: "offsetY")) }
        set { d.set(newValue.0, forKey: "offsetX"); d.set(newValue.1, forKey: "offsetY") }
    }
}

/// 九宫格 拼音选择: iOS 26 native-aligned horizontal top pinyin disambiguation strip right above the candidate bar
/// (with a clean vertical fallback when laid out in a tall narrow frame). Tapping any syllable fixes those keypad
/// keys to its exact letters. Scrolls horizontally with a soft right-edge overflow fade and zero text overlap.
final class SyllablePickerView: UIView, UIScrollViewDelegate {
    var onPick: ((Int) -> Void)?
    /// R132: a picked syllable's chip was tapped (its index among the picked ones): un-pick it and those after it.
    var onUnlock: ((Int) -> Void)?
    /// R132: the syllables picked so far, shown first as quiet chips (ni ›) before the choices still open.
    private var lockedButtons: [UIButton] = []
    private var lockedShown = 0
    private let lockSeparator = CALayer()
    /// R134: Full-sentence T9 pinyin preview on the left of the horizontal strip when typing 2+ syllables,
    /// auto-anchored to the latest typed tail so users immediately spot any mistyped key.
    private var fullPreedit = ""
    private let preeditClip = UIView()
    private let preeditLabel = UILabel()
    private let preeditLeftFade = CAGradientLayer()
    private let preeditDivider = CALayer()
    private let scrollBox = UIView()
    private let scroll = PillScrollView()
    private let bottomFade = CAGradientLayer()
    private let rightFade = CAGradientLayer()
    private let bottomHairline = CALayer()
    private let activeBar = UIView()
    private var buttons: [UIButton] = []
    private var dividers: [CALayer] = []
    private var shown = 0
    private var isHorizontal: Bool { bounds.width > bounds.height }
    private var showsFullPreedit: Bool { isHorizontal && fullPreedit.contains(" ") }

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        layer.cornerCurve = .continuous
        clipsToBounds = true

        preeditClip.backgroundColor = .clear
        preeditClip.clipsToBounds = true
        preeditClip.isUserInteractionEnabled = false
        preeditClip.isHidden = true
        addSubview(preeditClip)

        preeditLabel.font = Theme.font(12.5, .medium)
        preeditLabel.textColor = Theme.keyText
        preeditLabel.textAlignment = .left
        preeditLabel.lineBreakMode = .byClipping
        preeditLabel.isUserInteractionEnabled = false
        preeditClip.addSubview(preeditLabel)

        preeditLeftFade.startPoint = CGPoint(x: 0, y: 0.5)
        preeditLeftFade.endPoint = CGPoint(x: 1, y: 0.5)
        preeditLeftFade.colors = [UIColor.clear.cgColor, UIColor.black.cgColor, UIColor.black.cgColor]

        preeditDivider.isHidden = true
        layer.addSublayer(preeditDivider)

        scrollBox.backgroundColor = .clear
        addSubview(scrollBox)

        scroll.showsHorizontalScrollIndicator = false
        scroll.showsVerticalScrollIndicator = false
        scroll.alwaysBounceHorizontal = false
        scroll.alwaysBounceVertical = false
        scroll.delegate = self
        scroll.disableAllEdgeEffects()
        scrollBox.addSubview(scroll)

        bottomFade.startPoint = CGPoint(x: 0.5, y: 0)
        bottomFade.endPoint = CGPoint(x: 0.5, y: 1)
        bottomFade.colors = [UIColor.black.cgColor, UIColor.black.cgColor, UIColor.clear.cgColor]

        rightFade.startPoint = CGPoint(x: 0, y: 0.5)
        rightFade.endPoint = CGPoint(x: 1, y: 0.5)
        rightFade.colors = [UIColor.black.cgColor, UIColor.black.cgColor, UIColor.clear.cgColor]

        bottomHairline.isHidden = true
        layer.addSublayer(bottomHairline)

        activeBar.isUserInteractionEnabled = false
        activeBar.layer.cornerRadius = 1.1
        activeBar.layer.cornerCurve = .continuous
        activeBar.isHidden = true
        scroll.addSubview(activeBar)

        lockSeparator.isHidden = true
        scroll.layer.addSublayer(lockSeparator)

        isAccessibilityElement = false
    }
    required init?(coder: NSCoder) { fatalError() }

    override func traitCollectionDidChange(_ previous: UITraitCollection?) {
        super.traitCollectionDidChange(previous)
        if previous?.userInterfaceStyle != traitCollection.userInterfaceStyle {
            refreshAppearance()
        }
    }

    func themeChanged() {
        refreshAppearance()
        setNeedsLayout()
    }

    private func refreshAppearance() {
        let t = traitCollection
        let horiz = isHorizontal
        if horiz {
            backgroundColor = .clear
            layer.borderWidth = 0
            layer.cornerRadius = 0
        } else {
            backgroundColor = Theme.functionKey
            layer.cornerRadius = Metrics.cornerRadius
            layer.borderWidth = 0.6
            layer.borderColor = Theme.keyBorder.resolvedColor(with: t).cgColor
        }
        activeBar.backgroundColor = Theme.selection
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let divCG = Theme.candidateDivider.resolvedColor(with: t).cgColor
        bottomHairline.backgroundColor = divCG
        bottomHairline.isHidden = !horiz
        preeditDivider.backgroundColor = divCG
        for d in dividers { d.backgroundColor = divCG }
        CATransaction.commit()
        preeditLabel.textColor = Theme.keyText
        for (i, b) in buttons.enumerated() {
            styleButton(b, active: i == 0)
        }
        for b in lockedButtons { styleLocked(b) }
        lockSeparator.backgroundColor = divCG
    }

    /// A picked syllable: a soft pill in the strip's own tint, the text at full strength (it is decided).
    private func styleLocked(_ b: UIButton) {
        let sz: CGFloat = bounds.height <= 24 ? 13.5 : 15
        b.titleLabel?.font = Theme.font(sz, .semibold)
        b.backgroundColor = Theme.firstCandidateTint
        b.layer.cornerCurve = .continuous
        b.tintColor = Theme.keyText
        b.setTitleColor(Theme.keyText, for: .normal)
        b.accessibilityTraits = [.button, .selected]
    }

    private func styleButton(_ b: UIButton, active: Bool) {
        if isHorizontal {
            let sz: CGFloat = bounds.height <= 24 ? (active ? 15.0 : 14.5) : (active ? 16.5 : 16.0)
            b.titleLabel?.font = Theme.font(sz, active ? .semibold : .regular)
            b.backgroundColor = .clear
            b.layer.cornerRadius = 0
            let fg = active ? Theme.keyText : Theme.secondaryText
            b.tintColor = fg
            b.setTitleColor(fg, for: .normal)
            b.accessibilityTraits = active ? [.button, .selected] : .button
            return
        }
        b.titleLabel?.font = Theme.font(active ? 16.5 : 16, active ? .bold : .semibold)
        if active {
            b.backgroundColor = Theme.plain ? Theme.keyPressed : Theme.key
            b.layer.cornerRadius = 7
            b.layer.cornerCurve = .continuous
            let fg = Theme.keyText
            b.tintColor = fg
            b.setTitleColor(fg, for: .normal)
            b.accessibilityTraits = [.button, .selected]
        } else {
            b.backgroundColor = .clear
            b.layer.cornerRadius = 6
            b.layer.cornerCurve = .continuous
            b.tintColor = Theme.keyText
            b.setTitleColor(Theme.keyText, for: .normal)
            b.accessibilityTraits = .button
        }
    }

    /// Buttons are kept and relabelled (this runs on every keypad key), never rebuilt. `locked`: the syllables picked
    /// so far (R132), shown first; `preedit`: full decoded T9 sentence pinyin (R134), displayed on the left when 2+ syllables.
    func show(_ choices: [String], locked: [String] = [], preedit: String = "") {
        fullPreedit = preedit.trimmingCharacters(in: .whitespaces)
        preeditLabel.text = fullPreedit
        while lockedButtons.count < locked.count {
            let b = UIButton(type: .system)
            b.titleLabel?.adjustsFontSizeToFitWidth = true
            b.titleLabel?.minimumScaleFactor = 0.72
            b.tag = lockedButtons.count
            styleLocked(b)
            b.addTarget(self, action: #selector(unlockTapped(_:)), for: .touchUpInside)
            scroll.addSubview(b)
            lockedButtons.append(b)
        }
        for (i, b) in lockedButtons.enumerated() {
            let on = i < locked.count
            b.isHidden = !on
            if on {
                styleLocked(b)
                UIView.performWithoutAnimation {
                    b.setTitle(locked[i], for: .normal)
                    b.layoutIfNeeded()
                }
                b.accessibilityLabel = "已选拼音 \(locked[i])"
                b.accessibilityHint = "点按撤销选择"
            }
        }
        lockedShown = locked.count
        while buttons.count < choices.count {
            let b = UIButton(type: .system)
            b.titleLabel?.adjustsFontSizeToFitWidth = true
            b.titleLabel?.minimumScaleFactor = 0.72
            b.tag = buttons.count
            styleButton(b, active: b.tag == 0)
            b.addTarget(self, action: #selector(tapped(_:)), for: .touchUpInside)
            scroll.addSubview(b)
            buttons.append(b)
        }
        for (i, b) in buttons.enumerated() {
            let on = i < choices.count
            b.isHidden = !on
            if on {
                styleButton(b, active: i == 0)
                UIView.performWithoutAnimation {
                    b.setTitle(choices[i], for: .normal)
                    b.layoutIfNeeded()
                }
                b.accessibilityLabel = "拼音 \(choices[i])"
            }
        }
        shown = choices.count
        refreshAppearance()
        scroll.setContentOffset(.zero, animated: false)
        setNeedsLayout()
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        updateOverflowFade()
    }

    private func updateOverflowFade() {
        if isHorizontal {
            let w = scrollBox.bounds.width
            let hasMore = w > 40 && scroll.contentSize.width > w + 2 && (scroll.contentOffset.x + w < scroll.contentSize.width - 2)
            guard hasMore else {
                if scrollBox.layer.mask != nil { scrollBox.layer.mask = nil }
                return
            }
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            rightFade.frame = scrollBox.bounds
            let frac = Double(min(0.14, 22.0 / w))
            rightFade.locations = [0, NSNumber(value: 1.0 - frac), 1]
            if scrollBox.layer.mask !== rightFade { scrollBox.layer.mask = rightFade }
            CATransaction.commit()
            return
        }
        let h = scrollBox.bounds.height
        let hasMore = h > 32 && scroll.contentSize.height > h + 2 && (scroll.contentOffset.y + h < scroll.contentSize.height - 2)
        guard hasMore else {
            if scrollBox.layer.mask != nil { scrollBox.layer.mask = nil }
            return
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        bottomFade.frame = scrollBox.bounds
        let frac = Double(min(0.20, 14.0 / h))
        bottomFade.locations = [0, NSNumber(value: 1.0 - frac), 1]
        if scrollBox.layer.mask !== bottomFade { scrollBox.layer.mask = bottomFade }
        CATransaction.commit()
    }

    var shownCountForTests: Int { shown }
    var lockedCountForTests: Int { lockedShown }
    var lockedTitlesForTests: [String] { lockedButtons.prefix(lockedShown).map { $0.title(for: .normal) ?? "" } }
    /// Frames of the open choices (in this view's space), for touch-target checks.
    var choiceFramesForTests: [CGRect] { buttons.prefix(shown).map { scroll.convert($0.frame, to: self) } }
    func tapChoiceForTests(_ i: Int) { onPick?(i) }
    func tapLockedForTests(_ i: Int) { onUnlock?(i) }

    @objc private func unlockTapped(_ b: UIButton) { onUnlock?(b.tag) }

    /// R132: horizontal touch slack — a tap in the strip that falls between two pinyin (or on the short ones: a, e, g)
    /// goes to the nearest one within 10 pt, so a quick thumb never lands on nothing.
    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        guard isHorizontal, !isHidden, alpha > 0.01, isUserInteractionEnabled, bounds.contains(point) else {
            return super.hitTest(point, with: event)
        }
        if showsFullPreedit && point.x < scrollBox.frame.minX {
            return self
        }
        let p = convert(point, to: scroll)
        var best: UIButton?
        var bestD = CGFloat.greatestFiniteMagnitude
        for b in lockedButtons.prefix(lockedShown) + buttons.prefix(shown) where !b.isHidden {
            let f = b.frame
            let d = p.x < f.minX ? f.minX - p.x : (p.x > f.maxX ? p.x - f.maxX : 0)
            if d < bestD { bestD = d; best = b }
        }
        if let best, bestD <= 10 { return best }
        return super.hitTest(point, with: event)
    }
    func hitTargetForTests(_ point: CGPoint) -> (locked: Bool, index: Int)? {
        guard let b = hitTest(point, with: nil) as? UIButton else { return nil }
        if let i = lockedButtons.firstIndex(of: b) { return (true, i) }
        if let i = buttons.firstIndex(of: b) { return (false, i) }
        return nil
    }
    var activeBarVisibleForTests: Bool { !activeBar.isHidden && shown > 0 }
    var dividerCountForTests: Int { dividers.filter { !$0.isHidden }.count }
    var isHorizontalForTests: Bool { isHorizontal }
    var fullPreeditTextForTests: String { preeditClip.isHidden ? "" : (preeditLabel.text ?? "") }

    @objc private func tapped(_ b: UIButton) { onPick?(b.tag) }

    override func layoutSubviews() {
        super.layoutSubviews()
        let horiz = isHorizontal
        refreshAppearance()
        if horiz {
            // Clear iOS 26/27 curved top-left & top-right Liquid Glass corners (R ~ 26-28pt) with symmetrical 18pt horizontal & 3pt top inset.
            let cornerInset: CGFloat = bounds.width >= 300 ? 18 : 10
            let rightSafeInset: CGFloat = bounds.width >= 300 ? 18 : 6
            let topPad: CGFloat = bounds.height >= 22 ? 2.5 : 1
            let rowContentH = max(0, bounds.height - topPad - 1.5)
            let showPreedit = showsFullPreedit && bounds.width >= 180
            if showPreedit {
                let font = Theme.font(bounds.height <= 20 ? 12.0 : 13.0, .medium)
                preeditLabel.font = font
                let textW = ceil((fullPreedit as NSString).size(withAttributes: [.font: font]).width) + 2
                let maxPreW = max(96, floor(bounds.width * 0.52))
                let clipW = min(maxPreW, max(44, textW + 6))
                preeditClip.isHidden = false
                preeditClip.frame = CGRect(x: cornerInset, y: topPad, width: clipW, height: rowContentH)
                if textW > clipW {
                    preeditLabel.frame = CGRect(x: clipW - textW, y: 0, width: textW, height: preeditClip.bounds.height)
                    CATransaction.begin()
                    CATransaction.setDisableActions(true)
                    preeditLeftFade.frame = preeditClip.bounds
                    let frac = Double(min(0.18, 16.0 / max(1, clipW)))
                    preeditLeftFade.locations = [0, NSNumber(value: frac), 1]
                    if preeditClip.layer.mask !== preeditLeftFade { preeditClip.layer.mask = preeditLeftFade }
                    CATransaction.commit()
                } else {
                    preeditLabel.frame = CGRect(x: 0, y: 0, width: clipW, height: preeditClip.bounds.height)
                    if preeditClip.layer.mask != nil { preeditClip.layer.mask = nil }
                }
                let divX = preeditClip.frame.maxX + 6
                let sepH = min(12, max(8, rowContentH * 0.56))
                CATransaction.begin()
                CATransaction.setDisableActions(true)
                preeditDivider.isHidden = false
                preeditDivider.frame = CGRect(x: divX, y: topPad + (rowContentH - sepH) / 2, width: 0.5, height: sepH)
                CATransaction.commit()
                let rightX = divX + 2
                scrollBox.frame = CGRect(x: rightX, y: 0, width: max(0, bounds.width - rightX - rightSafeInset), height: bounds.height)
            } else {
                preeditClip.isHidden = true
                preeditDivider.isHidden = true
                let leftIn: CGFloat = bounds.width >= 300 ? 12 : 0
                scrollBox.frame = CGRect(x: leftIn, y: 0, width: max(0, bounds.width - leftIn - rightSafeInset), height: bounds.height)
            }
            scroll.frame = scrollBox.bounds
            scroll.alwaysBounceHorizontal = true
            scroll.alwaysBounceVertical = false
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            for d in dividers { d.isHidden = true }
            bottomHairline.isHidden = false
            bottomHairline.frame = CGRect(x: 12, y: bounds.height - 0.5, width: max(0, bounds.width - 24), height: 0.5)
            var x: CGFloat = 8
            // R132: the picked syllables first, as chips (tap one to un-pick it), then a hairline, then the choices
            let chipH = max(0, rowContentH - 3)
            for i in 0..<lockedShown {
                let b = lockedButtons[i]
                let title = b.title(for: .normal) ?? ""
                let font = b.titleLabel?.font ?? Theme.font(13.5, .semibold)
                let textW = ceil((title as NSString).size(withAttributes: [.font: font]).width)
                let chipW = max(30, textW + 16)
                b.frame = CGRect(x: x, y: topPad + floor((rowContentH - chipH) / 2), width: chipW, height: chipH)
                b.layer.cornerRadius = chipH / 2
                x += chipW + 4
            }
            if lockedShown > 0 && shown > 0 {
                let sepH = min(12, max(8, rowContentH * 0.56))
                lockSeparator.isHidden = false
                lockSeparator.frame = CGRect(x: x + 2, y: topPad + (rowContentH - sepH) / 2, width: 0.5, height: sepH)
                x += 7
            } else {
                lockSeparator.isHidden = true
            }
            var firstTextW: CGFloat = 0
            for i in 0..<shown {
                let b = buttons[i]
                let title = b.title(for: .normal) ?? ""
                let font = b.titleLabel?.font ?? Theme.font(15.5, .regular)
                let textW = ceil((title as NSString).size(withAttributes: [.font: font]).width)
                let btnW = max(40, textW + 22)
                b.frame = CGRect(x: x, y: topPad, width: btnW, height: rowContentH)
                if i == 0 { firstTextW = textW }
                x += btnW + 2
            }
            if shown > 0, let first = buttons.first {
                activeBar.isHidden = false
                activeBar.backgroundColor = Theme.selection
                let barW = max(14, min(first.frame.width - 10, firstTextW))
                activeBar.frame = CGRect(x: first.frame.midX - barW / 2, y: max(0, bounds.height - 2.8), width: barW, height: 2.2)
                scroll.bringSubviewToFront(activeBar)
            } else {
                activeBar.isHidden = true
            }
            CATransaction.commit()
            scroll.contentSize = CGSize(width: max(scrollBox.bounds.width, x + 8), height: bounds.height)
            updateOverflowFade()
            return
        }

        preeditClip.isHidden = true
        preeditDivider.isHidden = true
        scrollBox.frame = bounds.insetBy(dx: 0, dy: 1)
        scroll.frame = scrollBox.bounds
        scroll.alwaysBounceHorizontal = false
        scroll.alwaysBounceVertical = true
        for b in lockedButtons { b.frame = .zero }   // picked chips live in the horizontal strip only
        lockSeparator.isHidden = true
        let rowH: CGFloat = bounds.height < 135 ? 34 : 44
        let insetX: CGFloat = 3.5
        let btnW = max(0, bounds.width - insetX * 2)
        let neededDivs = max(0, shown - 2)
        while dividers.count < neededDivs {
            let d = CALayer()
            d.backgroundColor = Theme.candidateDivider.resolvedColor(with: traitCollection).cgColor
            scroll.layer.addSublayer(d)
            dividers.append(d)
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for (i, b) in buttons.enumerated() {
            let y = 2 + CGFloat(i) * rowH
            b.frame = CGRect(x: insetX, y: y, width: btnW, height: rowH - 2)
        }
        if shown > 0, let first = buttons.first {
            activeBar.isHidden = false
            activeBar.backgroundColor = Theme.selection
            let barW: CGFloat = min(24, max(12, first.frame.width - 20))
            activeBar.frame = CGRect(x: first.frame.midX - barW / 2, y: first.frame.maxY - 4.5, width: barW, height: 2.2)
            scroll.bringSubviewToFront(activeBar)
        } else {
            activeBar.isHidden = true
        }
        let divW = max(0, bounds.width - 16)
        for (di, d) in dividers.enumerated() {
            let visible = di < neededDivs && bounds.width > 20
            d.isHidden = !visible
            if visible {
                let slotIdx = di + 2
                d.frame = CGRect(x: 8, y: 1 + CGFloat(slotIdx) * rowH, width: divW, height: 0.5)
            }
        }
        CATransaction.commit()
        scroll.contentSize = CGSize(width: bounds.width, height: 4 + CGFloat(shown) * rowH)
        updateOverflowFade()
    }
}
