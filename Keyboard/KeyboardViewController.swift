import UIKit
import AudioToolbox

final class KeyboardViewController: UIInputViewController {
    /// The text field being typed into: the system's proxy, or a stand-in field when the keyboard is driven by the
    /// in-app test bench (App/KeyboardTests.swift), which runs this same controller against a simulated field.
    var hostOverride: UITextDocumentProxy?
    private var host: UITextDocumentProxy { hostOverride ?? super.textDocumentProxy }
    /// Where the lexicon and the other engine files are (the keyboard's own bundle; the test bench points it at the
    /// keyboard extension inside the app) and whether learned words are kept on disk (not in tests).
    static var resourceBundle: Bundle = .main
    static var keepsLearnedWords = true
    // Engine: decoding and learned words on their own thread (EngineHost); the main thread only draws and types
    private let engine = EngineHost()
    private var scheme: PinyinScheme = .xiaohe
    private let spatial = SpatialModel.standard()

    // Views. Everything sits in `root`, whose light (日光 / 夜灯) is forced; the controller's own view keeps the
    // system's, so 自动 can always read the real light / dark mode.
    private let root = UIView()
    private let tintView = AmbientLightView()
    private let candidateBar = CandidateBarView(); private var lastEmojiInserted = ""
    private lazy var keyboard = KeyboardView(spatial: spatial)
    private var gridIfLoaded: CandidateGridView?
    private var grid: CandidateGridView {
        if let g = gridIfLoaded { return g }
        let g = makeGrid()
        gridIfLoaded = g
        return g
    }
    private var settingsPanelIfLoaded: SettingsPanelView?
    private var settingsPanel: SettingsPanelView {
        if let s = settingsPanelIfLoaded { return s }
        let s = makeSettingsPanel()
        settingsPanelIfLoaded = s
        return s
    }
    /// Made on first use and dropped again on a memory warning while hidden.
    private var emojiPanelIfLoaded: EmojiPanelView?
    private var emojiPanel: EmojiPanelView {
        if let p = emojiPanelIfLoaded { return p }
        let p = makeEmojiPanel()
        emojiPanelIfLoaded = p
        return p
    }
    private var symbolPanelIfLoaded: SymbolPanelView?
    private var symbolPanel: SymbolPanelView {
        if let p = symbolPanelIfLoaded { return p }
        let p = makeSymbolPanel()
        symbolPanelIfLoaded = p
        return p
    }
    private var symbolPanelShown = false
    private var lastEmojiOpenTime: CFTimeInterval = 0
    private var lastEmojiCloseTime: CFTimeInterval = 0
    private let syllablePicker = SyllablePickerView()
    private var syllableChoices: (start: Int, choices: [(text: String, keys: [Character], whole: Bool)]) = (0, [])
    private var heightConstraint: NSLayoutConstraint?
    private var didConfigureSelfSizing = false
    private var lastResolvedLandscape = false
    private var heightSyncMutations = 0
    private var lastContentFrame: CGRect = .zero
    private var pairAdjustGeneration = 0
    private var justInsertedPair: (open: Character, close: Character)?
    /// Stack of closing marks for active freshly inserted CJK bracket pairs (supports nested pairs with 0 XPC on ordinary pauses).
    private var pairCloseStack: [Character] = []
    private var cursorDragBefore: [Character] = []
    private var cursorDragAfterReversed: [Character] = []
    private var cursorDragHasContext = false
    /// Session-scoped undo respect: if a user undoes the same auto-corrected key sequence twice in one session,
    /// keep it literal for the rest of the session so autocorrect never fights intentional jargon/names.
    private var undoCountsByKeys: [String: Int] = [:]
    private var sessionLiteralKeys: Set<String> = []
    /// Session-scoped undo respect for English mode: undoing an autocorrected word twice keeps it literal in this session.
    private var enUndoCountsByWord: [String: Int] = [:]
    private var sessionLiteralEnglish: Set<String> = []

    // State
    private var chinese = true
    private var page: KeyboardPage = .letters
    private var shifted = false
    private var capsLock = false
    private var lastShiftTap: Date = .distantPast
    private var taps: [Tap] = []
    /// The candidates last received from the engine, and for which state of `taps` (see `generation`).
    private var result: Decoder.Result?
    private var resultGeneration = -1
    /// 用户点了候选但那一代解码还没回来：把点击存下来，等 show() 用它那一代的 result 执行。
    /// 这样点击路径上永远没有 queue.sync，不会因引擎忙而卡住主线程、丢掉触摸（"点首选没反应"）。
    private var pendingSelect: (index: Int, shown: Candidate)?
    /// Bumped whenever `taps` changes: a decode that comes back for an older generation is dropped.
    private var generation = 0
    /// The current keys are read as typed, without correction (right after an undone correction).
    private var literalGeneration = false
    private var committedParts: [(text: String, ids: [UInt16])] = []
    private var committedPartTaps: [[Tap]] = []
    private var lastInsertedSpace = false
    /// 联想: next-word suggestions shown after a Chinese or English commit, until the next key.
    private var predictions: [String] = []
    private var showingMathPrediction = false
    private var showingEnglishPrediction = false
    private var predictGeneration = 0
    private var lastLexiconRefreshTime: CFTimeInterval = 0
    /// The last auto-corrected commit made with the space bar, undone by an immediate delete (as on Gboard).
    private var undoable: (text: String, taps: [Tap], syllables: [UInt16])? {
        didSet { syncUndoChip() }
    }
    private var lastDocumentID: UUID?
    /// The text around the cursor as the last key left it: a change notice that finds something else means the user
    /// moved the cursor or the field changed under us, and what a delete would undo is no longer just before it.
    private var afterLastKey = ""
    /// The language last chosen for ordinary text (address, e-mail and search fields switch to English on their own).
    private var preferredChinese = true
    private var isNight = false
    /// Pinyin currently written into the host field as marked text.
    private var hasMarkedText = false
    /// The marked text last written, and how many times the host was seen to include it in the text before the
    /// cursor (see reconcileWithHost).
    private var markedString = ""
    private var hostEchoesMarked = 0
    private var lastEchoed = ""
    private var markedHistory: [String] = []
    private var lastMarkedTime: CFTimeInterval = 0
    private var lastHostWriteTime: CFTimeInterval = 0
    private var lastReconcileTime: CFTimeInterval = 0
    private var lastCommittedContext = ""
    private var lastCommittedWord = ""
    private var cachedFieldContext = ""
    /// Mainstream commercial preedit: show live input characters directly above Candidate #1 inside CandidateBarView
    /// with 0 setMarkedText XPC in real sessions; only MockHost unit tests mirror marked text to hostOverride.
    private var useInlineMarkedText: Bool { hostOverride != nil }
    private var lastStackedTopPreedit = false
    private var cachedReturnKeyType: UIReturnKeyType = .default
    private var cachedShowGlobe = false
    private var cachedKeyboardType: UIKeyboardType = .default
    private var cachedKeyboardAppearance: UIKeyboardAppearance = .default
    private var cachedAutoCapType: UITextAutocapitalizationType = .sentences
    private var cachedIsSecureField = false
    private var cachedIsUrlOrEmailField: Bool {
        cachedKeyboardType == .URL || cachedKeyboardType == .emailAddress
    }

    private func refreshCachedFieldTraits(from proxy: UITextDocumentProxy? = nil) {
        let p = proxy ?? host
        cachedReturnKeyType = p.returnKeyType ?? .default
        cachedKeyboardType = p.keyboardType ?? .default
        cachedKeyboardAppearance = p.keyboardAppearance ?? .default
        cachedAutoCapType = p.autocapitalizationType ?? .sentences
        cachedIsSecureField = p.isSecureTextEntry ?? false
    }
    private static let zhReturnTitles: [UIReturnKeyType: String] = [
        .go: "前往", .search: "搜索", .send: "发送", .done: "完成",
        .next: "下一项", .join: "加入", .route: "路线", .continue: "继续",
        .google: "搜索", .yahoo: "搜索", .emergencyCall: "紧急"
    ]
    private static let enReturnTitles: [UIReturnKeyType: String] = [
        .go: "go", .search: "search", .send: "send", .done: "done",
        .next: "next", .join: "join", .route: "route", .continue: "continue",
        .google: "search", .yahoo: "search", .emergencyCall: "SOS"
    ]

    // English mode: the word being typed (its taps and the characters inserted), its suggestions and the
    // autocorrection space would apply; the last applied correction, which a delete right after takes back.
    private var english: EnglishDecoder?
    private var enTaps: [Tap] = []
    private var enTyped = ""
    private var enSuggestions: [String] = []
    private var enCorrection: String?
    private var enUndo: (typed: String, taps: [Tap], corrected: String)? {
        didSet { syncUndoChip() }
    }
    /// What the ↩ undo chip can put back: a cleared Chinese composition, a cleared English word,
    /// or committed text removed by held word-delete.
    private enum ClearedSnapshot {
        case chinese(taps: [Tap], context: String, literal: Bool, text: String)
        case english(taps: [Tap], typed: String)
        case deletedText(String)

        var restorableKeys: String {
            switch self {
            case .chinese(let taps, _, _, _), .english(let taps, _):
                return String(taps.map { $0.key })
            case .deletedText(let text):
                return text
            }
        }

        var chipText: String {
            switch self {
            case .chinese(_, _, _, let text): return text
            case .english(_, let typed): return typed
            case .deletedText(let text):
                return text
                    .replacingOccurrences(of: "\r\n", with: "↵")
                    .replacingOccurrences(of: "\n", with: "↵")
                    .replacingOccurrences(of: "\r", with: "↵")
            }
        }

        var spokenLabel: String {
            switch self {
            case .chinese(_, _, _, let text), .english(_, let text):
                return "撤回清空，恢复为 \(text)"
            case .deletedText(let text):
                return "撤回删词，恢复为 \(text)"
            }
        }
    }

    /// The composition a swipe left off delete (or 重输) cleared, or words removed by held delete, until the next key:
    /// the ↩ chip puts it back as it was (rounds/R3.md, R60).
    private var cleared: ClearedSnapshot? {
        didSet { syncUndoChip() }
    }
    /// The keys as they were before the last delete took one (a swipe that clears restores the key its own landing
    /// deleted, too).
    private var beforeDelete: (taps: [Tap], literal: Bool)?
    private var beforeEnDelete: (taps: [Tap], typed: String)?
    /// The character removed by an idle delete key-down so a swipe-left word-delete includes it in the word & undo.
    private var beforeIdleDeleteChar: Character?
    /// Words removed during a single continuous held-delete clutch gesture; promoted to `cleared` on finger lift.
    private var deletedWordsBuffer = ""
    /// A clear that comes from the swipe on delete (not the 重输 key).
    private var clearingBySwipe = false
    /// The strip offers putting back what a correction replaced, while a delete would still do it; or what a swipe
    /// cleared / held delete removed, until the next key.
    private func syncUndoChip() {
        if let c = cleared {
            candidateBar.setUndo(Self.abbreviated(c.chipText, to: 12), spoken: c.spokenLabel)
            updatePlainLightButton()
            return
        }
        let typed = undoable.map { String($0.taps.map { $0.key }) } ?? enUndo?.typed
        candidateBar.setUndo(typed); updatePlainLightButton()
    }
    /// What is felt and heard (Keyboard/KeyFeedback.swift); the test bench swaps in a recorder.
    lazy var feedbackPlayer: FeedbackPlayer = SystemFeedbackPlayer(view: keyboard)
    /// The test bench: stand in for 允许完全访问 (nil: as the system says).
    var fullAccessOverride: Bool?
    /// Haptics and click sounds need 允许完全访问 in a keyboard extension; inside this app (上手) the keyboard runs in
    /// the app's own process, where they always work — there `hasFullAccess` says nothing about them.
    var diagnosticsForTests: String { buildDiagnosticsText() }
    var settingsPanelLoadedForTests: Bool { settingsPanelIfLoaded != nil }
    var gridLoadedForTests: Bool { gridIfLoaded != nil }
    var feedbackAllowed: Bool {
        if let o = fullAccessOverride { return o }
        return Self.inExtension ? hasFullAccess : true
    }
    static let inExtension = Bundle.main.bundleURL.pathExtension == "appex"

    private func resolvedIsLandscape(forWidth width: CGFloat? = nil) -> Bool {
        let screen = view.window?.windowScene?.screen.bounds ?? UIScreen.main.bounds
        let shortSide = min(screen.width, screen.height)
        let w = width ?? view.bounds.width
        if w > 0 {
            return w > max(shortSide, 460) + 1
        }
        if let orientation = view.window?.windowScene?.interfaceOrientation, orientation != .unknown {
            return orientation.isLandscape
        }
        return screen.width > screen.height
    }

    private var isLandscape: Bool { resolvedIsLandscape() }
    private var barHeight: CGFloat { Metrics.toolbarHeight(landscape: isLandscape) }
    var onSettingsApplied: (() -> Void)?

    // MARK: - Test bench

    /// What the test bench checks after every action.
    /// `restorable`: the keys the ↩ chip would put back after a clear (nil: none).
    struct TestState { let keys: String; let composing: Bool; let marked: String?; let candidates: [String]; let english: Bool; let page: KeyboardPage; let predictions: [String]; let restorable: String? }
    var testState: TestState {
        TestState(keys: String(taps.map { $0.key }), composing: !taps.isEmpty, marked: hasMarkedText ? markedString : nil,
                  candidates: (result?.candidates ?? []).map { $0.text }, english: !chinese, page: page, predictions: predictions,
                  restorable: cleared?.restorableKeys)
    }
    /// The keys being composed, with where each landed (a restore must give back exactly these).
    var tapsForTests: [String] { taps.map { "\($0.key)@\($0.x ?? -1),\($0.y ?? -1)" } }
    var keyboardViewForTests: KeyboardView { keyboard }
    /// Block until the engine has loaded (the bench drives keys straight after creating the controller).
    func waitForEngineForTests() -> Bool {
        for _ in 0..<600 {
            if engine.decodeNow([Tap.exact("a")]) != nil {
             if !safeMode, english == nil, let en = engine.englishLexicon { english = EnglishDecoder(lexicon: en) }   
             return true
        }    
            RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        }
        return false
    }
    var syllableChoiceCount: Int { syllableChoices.choices.count }
    var syllableChoiceTextsForTests: [String] { syllableChoices.choices.map { $0.text } }
    var t9LockedSyllablesForTests: [String] { t9LockedSegments().map { $0.text } }
    var syllablePickerForTests: SyllablePickerView { syllablePicker }
    var syllablePickerVisibleForTests: Bool { !syllablePicker.isHidden }
    /// The candidates shown are for the keys typed now (no decode still under way for them).
    var candidateBarForTests: CandidateBarView { candidateBar }
    var gridIfLoadedForTests: CandidateGridView? { gridIfLoaded }
    var emojiPanelIfLoadedForTests: EmojiPanelView? { emojiPanelIfLoaded }
    var symbolPanelIfLoadedForTests: SymbolPanelView? { symbolPanelIfLoaded }
    var symbolPanelShownForTests: Bool { symbolPanelShown }
    var settingsPanelIfLoadedForTests: SettingsPanelView? { settingsPanelIfLoaded }
    var emojiShownForTests: Bool { emojiShown }
    var preferredHeightForTests: CGFloat { preferredHeight() }
    func heightForTests(landscape: Bool) -> CGFloat { preferredHeight(landscape: landscape) }
    var heightConstraintConstantForTests: CGFloat? { heightConstraint?.constant }
    var heightSyncMutationsForTests: Int { heightSyncMutations }
    func resetHeightSyncMutationsForTests() { heightSyncMutations = 0 }
    func showSettingsForTests(_ on: Bool) { showSettings(on) }
    var plainLightHiddenForTests: Bool { candidateBar.idleLightHiddenForTests }
    var mostoHintHiddenForTests: Bool { candidateBar.idleKaomojiHiddenForTests }
    var heightConstraintTargetIsViewForTests: Bool { heightConstraint?.firstItem === view }
    var rootPinnedToViewForTests: Bool { !root.translatesAutoresizingMaskIntoConstraints && root.superview === view }
    var rootFrameForTests: CGRect { root.frame }
    var contentFrameForTests: CGRect { lastContentFrame.isEmpty ? root.bounds : lastContentFrame }
    var maxKeycapHeightForTests: CGFloat { keyboard.maxKeycapHeightForTests }
    var isNightForTests: Bool { isNight }
    var rootStyleForTests: UIUserInterfaceStyle { root.overrideUserInterfaceStyle }
    var keyboardStyleForTests: UIUserInterfaceStyle { keyboard.overrideUserInterfaceStyle }
    var ambientBackdropClearForTests: Bool { tintView.backgroundColor == nil || tintView.backgroundColor == .clear }
    var testSettled: Bool { taps.isEmpty || resultGeneration == generation }
    var onCandidatesUpdated: (() -> Void)?
    var activeFirstFixesForTests: [Fix] {
        guard !taps.isEmpty, resultGeneration == generation, let first = result?.candidates.first, first.corrected else { return [] }
        return first.fixes
    }

    // MARK: - Lifecycle

    override func viewDidLoad() {
        super.viewDidLoad()
        // Clear, so the system's Liquid Glass (or the classic keyboard backdrop in older apps) shows through;
        // 日光 / 夜灯 only tint it.
        view.backgroundColor = .clear
        root.backgroundColor = Theme.touchable   // never fully clear: iOS drops touches on transparent points
        view.clipsToBounds = true
        root.clipsToBounds = true
        if !didConfigureSelfSizing {
            inputView?.allowsSelfSizing = true
            didConfigureSelfSizing = true
        }
        root.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(root)
        NSLayoutConstraint.activate([
            root.topAnchor.constraint(equalTo: view.topAnchor),
            root.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            root.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            root.trailingAnchor.constraint(equalTo: view.trailingAnchor),
        ])
        let initialLand = resolvedIsLandscape()
        lastResolvedLandscape = initialLand
        let initialH = preferredHeight(landscape: initialLand)
        let hc = view.heightAnchor.constraint(equalToConstant: initialH)
        hc.priority = UILayoutPriority(999)
        hc.isActive = true
        heightConstraint = hc
        tintView.isUserInteractionEnabled = false
        root.addSubview(tintView)
        candidateBar.showsPreedit = true
        loadEngine()

        keyboard.inputController = self
        keyboard.onAction = { [weak self] action, tap in self?.handle(action, tap: tap) }
        keyboard.onOneHandedModeChange = { [weak self] mode in
            guard let self else { return }
            KeyboardSettings.shared.oneHandedMode = mode
            self.applySettings()
            self.feel(.candidate)
        }
        keyboard.onShiftChordEnded = { [weak self] in
            guard let self else { return }
            self.lastShiftTap = .distantPast
            if self.shifted && !self.capsLock {
                self.shifted = false
                self.reconfigure()
            }
        }
        keyboard.canMoveCursor = { [weak self] in self?.taps.isEmpty ?? false }
        keyboard.stripIsEmpty = { [weak self] in
            guard let self else { return true }
            return self.taps.isEmpty && self.enSuggestions.isEmpty && self.predictions.isEmpty
        }
        keyboard.reservedTop = { [weak self] in
            // while keys are being composed the strip belongs to the candidates: Mosto takes no touches from q / w
            guard let self, !self.candidateBar.isHidden else { return nil }; return self.keyboard.bounds
            // full candidateBar height is always reserved for toolbar controls and candidates
            // so Mosto, light pill, settings button, and candidates never trigger top-row keys
            // under any state
        }
        keyboard.onCursorBegin = { [weak self] in
            guard let self, self.taps.isEmpty else { return }
            self.undoable = nil
            self.enUndo = nil
            self.cleared = nil
            let hadPair = !self.pairCloseStack.isEmpty || self.justInsertedPair != nil
            self.pairCloseStack.removeAll(keepingCapacity: true)
            self.justInsertedPair = nil
            if hadPair { self.reconfigure() }
            self.lastCommittedContext = ""
            self.lastCommittedWord = ""
            self.endEnglishWord()
            let before = self.host.documentContextBeforeInput
            let after = self.host.documentContextAfterInput
            self.cursorDragHasContext = (before != nil || after != nil)
            self.cursorDragBefore = Array(before ?? "")
            self.cursorDragAfterReversed = Array((after ?? "").reversed())
        }
        keyboard.onCursorMove = { [weak self] d in
            guard let self, self.taps.isEmpty, d != 0 else { return .unavailable }
            let proxy = self.host
            guard self.cursorDragHasContext else {
                proxy.adjustTextPosition(byCharacterOffset: d)
                return .unavailable
            }
            if d < 0 {
                if self.cursorDragBefore.isEmpty, let fresh = proxy.documentContextBeforeInput, !fresh.isEmpty {
                    self.cursorDragBefore = Array(fresh)
                }
                guard let ch = self.cursorDragBefore.popLast() else { return .hitStart }
                self.cursorDragAfterReversed.append(ch)
                proxy.adjustTextPosition(byCharacterOffset: -ch.utf16.count)
                return .moved(crossedNewline: ch == "\n")
            } else {
                if self.cursorDragAfterReversed.isEmpty, let fresh = proxy.documentContextAfterInput, !fresh.isEmpty {
                    self.cursorDragAfterReversed = Array(fresh.reversed())
                }
                guard let ch = self.cursorDragAfterReversed.popLast() else { return .hitEnd }
                self.cursorDragBefore.append(ch)
                proxy.adjustTextPosition(byCharacterOffset: ch.utf16.count)
                return .moved(crossedNewline: ch == "\n")
            }
        }
        keyboard.onCursorEnd = { [weak self] in
            guard let self else { return }
            self.cursorDragBefore.removeAll(keepingCapacity: false)
            self.cursorDragAfterReversed.removeAll(keepingCapacity: false)
            self.cursorDragHasContext = false
            self.afterLastKey = self.contextSnapshot()
        }
        keyboard.onCursorTelemetry = { [weak self] active, delta, endStop, crossedNewline in
            guard let self else { return }
            self.candidateBar.setCursorTelemetry(active: active, delta: delta, endStop: endStop, crossedNewline: crossedNewline)
            self.updatePlainLightButton()
        }
        keyboard.onKeyDown = { [weak self] action, p in self?.feel(.key(action), at: p) }
        keyboard.onFeedback = { [weak self] event, p in self?.feel(event, at: p) }
        // swipe left off delete: clears the active composition or English word, or deletes a word when idle
        keyboard.isComposing = { [weak self] in
            guard let self else { return false }
            return !self.taps.isEmpty || !self.enTaps.isEmpty
        }
        keyboard.canIdleDeleteWord = { [weak self] in
            guard let self else { return false }
            guard self.taps.isEmpty && self.enTaps.isEmpty else { return false }
            if !self.lastCommittedContext.isEmpty || !self.cachedFieldContext.isEmpty { return true }
            return self.host.hasText
        }
        keyboard.onClearPreview = { [weak self] on in
            guard let self else { return }
            let isComposingSwipe = !self.taps.isEmpty || !self.enTaps.isEmpty || self.beforeDelete != nil || self.beforeEnDelete != nil
            let cue = isComposingSwipe ? "松手清空" : "松手删词"
            self.candidateBar.setClearPreview(on, cueTitle: cue)
            self.updatePlainLightButton()
        }
        keyboard.onClearProgress = { [weak self] progress, armed in
            guard let self else { return }
            let isComposingSwipe = !self.taps.isEmpty || !self.enTaps.isEmpty || self.beforeDelete != nil || self.beforeEnDelete != nil
            let cue = isComposingSwipe ? "松手清空" : "松手删词"
            self.candidateBar.setClearProgress(progress, armed: armed, dimContent: true, cueTitle: cue)
            self.updatePlainLightButton()
        }
        keyboard.onDeleteClutchProgress = { [weak self] progress, engaged in
            guard let self else { return }
            self.syncDeleteClutchTelemetry(progress: progress, engaged: engaged)
        }
        keyboard.onDeleteRepeatEnded = { [weak self] in
            self?.finalizeDeleteRepeatUndo()
        }
        keyboard.onClearSwipe = { [weak self] in
            guard let self else { return }
            self.clearingBySwipe = true
            self.handle(.clearInput, tap: nil)
            self.clearingBySwipe = false
        }

        candidateBar.onSelect = { [weak self] i in guard let self else { return }; self.feel(.candidate); if !(self.gridIfLoaded?.isHidden ?? true) { self.showGrid(false) }; self.candidateTapped(i) }
        candidateBar.onPreeditTap = { [weak self] in
            guard let self, !self.taps.isEmpty else { return }
            self.feel(.candidate)
            if !(self.gridIfLoaded?.isHidden ?? true) { self.showGrid(false) }
            self.commitRaw()
        }
        // the undo chip: after a clear, the keys it cleared; else the same as pressing delete right after the
        // corrected word went in
        candidateBar.onUndo = { [weak self] in
            guard let self else { return }
            self.feel(.undoChip); self.candidateBar.mosto.hop()
            if self.cleared != nil { self.restoreCleared() } else { self.handle(.delete, tap: nil) }
        }
        candidateBar.onMostoShown = { [weak self] on in self?.tintView.lampLit = on; self?.updatePlainLightButton() }
        syllablePicker.isHidden = true
        syllablePicker.onPick = { [weak self] i in self?.pickSyllable(i) }
        syllablePicker.onUnlock = { [weak self] i in self?.unlockSyllable(i) }
        candidateBar.onExpand = { [weak self] in guard let self else { return }; self.feel(.key(.page(.letters))); self.showGrid(self.gridIfLoaded?.isHidden ?? true) }
        candidateBar.onLongPress = { [weak self] i in self?.offerForget(i) }
        candidateBar.onSettings = { [weak self] in self?.showSettings(true) }
        candidateBar.onMostoTap = { [weak self] in
            guard let self else { return }
            self.feel(.mosto); self.candidateBar.mosto.hop()
            if !self.taps.isEmpty { self.commitAll() }   // as the emoji key does: nothing typed is left half-marked
            self.showEmoji(true, kaomoji: true)
        }
        candidateBar.onMostoDoubleTap = { [weak self] in
            // 日光 ⇄ 夜灯, from whatever light is showing now (自动 included); the settings page shows the choice
            guard let self else { return }
            self.feel(.mosto); self.candidateBar.mosto.hop()
            KeyboardSettings.shared.appearance = self.isNight ? 1 : 2
            self.applyAppearance(animated: false); self.settingsPanelIfLoaded?.load()
        }

        for v in [syllablePicker, candidateBar, keyboard] as [UIView] { root.addSubview(v) }
        candidateBar.onLightToggle = { [weak self] in self?.candidateBar.onMostoDoubleTap?() }
        candidateBar.onMostoLongPress = { [weak self] in self?.triggerMostoYawn() }
        refreshCachedFieldTraits()
        cachedShowGlobe = needsInputModeSwitchKey
        applySettings()
        let off = KeyboardSettings.shared.touchOffset
        spatial.offsetX = off.0
        spatial.offsetY = off.1
        spatial.keyOffsetsList = KeyboardSettings.shared.keyOffsets
        if #available(iOS 17.0, *) {
            registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (vc: KeyboardViewController, _) in
                vc.applyAppearance()
            }
        }
        reconfigure()
    }

    /// Ask iOS to let the keyboard have touches at the screen edges first (system edge gestures delay or cancel them).
    override var preferredScreenEdgesDeferringSystemGestures: UIRectEdge { .all }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        LaunchGuard.succeeded()
        applyAppearance()
        releaseOwnGestureDelays(in: view)
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.applyAppearance()
            self.feedbackPlayer.prepare()
            if !self.useInlineMarkedText, self.taps.isEmpty, self.cachedFieldContext.isEmpty {
                self.cachedFieldContext = self.host.documentContextBeforeInput ?? ""
            }
        }
        // R131: Defer cross-process supplementary lexicon XPC past Spotlight's tight cold-start window.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
            self?.refreshSupplementaryLexiconIfNeeded()
        }
    }

    /// Only adjust gesture recognizers owned by the keyboard's own view subtree — never mutate host/window recognizers.
    private func releaseOwnGestureDelays(in rootView: UIView) {
        rootView.gestureRecognizers?.forEach { $0.delaysTouchesBegan = false; $0.delaysTouchesEnded = false }
        for sub in rootView.subviews { releaseOwnGestureDelays(in: sub) }
    }

    override func updateViewConstraints() {
        super.updateViewConstraints()
        let targetH = preferredHeight()
        if let c = heightConstraint, abs(c.constant - targetH) > 0.5 {
            c.constant = targetH
            heightSyncMutations += 1
        }
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        if !didConfigureSelfSizing {
            inputView?.allowsSelfSizing = true
            didConfigureSelfSizing = true
        }
        syncHeightConstraint(allowImmediateLayout: false)
        if feedbackAllowed && hapticsOn { feedbackPlayer.prepare() }
        // R131: Refresh host keyboardAppearance & field traits on every appearance (prevents stale .dark from Spotlight
        // causing white-on-white when the extension process is reused in a Light-mode app).
        refreshCachedFieldTraits()
        lastDocumentID = host.documentIdentifier
        cachedShowGlobe = needsInputModeSwitchKey
        hostEchoesMarked = 0
        lastEchoed = ""
        lastCommittedContext = ""
        lastCommittedWord = ""
        cachedFieldContext = ""
        pairCloseStack.removeAll(keepingCapacity: true)
        candidateBar.showsPreedit = !reservesT9PinyinBar
        userToggledModeInField = false
        forgetLastWord()
        afterLastKey = ""   // 0 XPC on keyboard open; snapshotted only after real writes that need movement checks
        if let sp = settingsPanelIfLoaded, !sp.isHidden { showSettings(false) }
        if let g = gridIfLoaded, !g.isHidden { showGrid(false) }
        if emojiShown { showEmoji(false) }
        if symbolPanelShown { showSymbolPanel(false) }
        if !safeMode, english == nil, let en = engine.englishLexicon { english = EnglishDecoder(lexicon: en) }
        adaptToField()
        applyAppearance(force: true)
    }

    private func refreshSupplementaryLexiconIfNeeded(force: Bool = false) {
        guard Self.inExtension && hostOverride == nil else { return }
        let now = CACurrentMediaTime()
        guard force || lastLexiconRefreshTime == 0 || (now - lastLexiconRefreshTime) >= 60 else { return }
        lastLexiconRefreshTime = now
        requestSupplementaryLexicon { [weak self] lexicon in
            var map: [String: String] = [:]
            for entry in lexicon.entries {
                let key = entry.userInput.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                let val = entry.documentText
                if key.count >= 2, !val.isEmpty, val.lowercased() != key {
                    map[key] = val
                }
            }
            DispatchQueue.main.async { [weak self] in
                self?.supplementaryShortcuts = map
                self?.engine.setSupplementaryShortcuts(map)
            }
        }
    }

    override func traitCollectionDidChange(_ previous: UITraitCollection?) {
        super.traitCollectionDidChange(previous)
        if previous?.userInterfaceStyle != traitCollection.userInterfaceStyle {
            applyAppearance()
        }
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        LaunchGuard.succeeded()   // put away normally: not a launch that failed
        keyboard.cancelAllTouches()   // a key held as the keyboard goes: no repeat into the next field
        candidateBar.pauseTimers()
        peakFootprint = max(peakFootprint, memoryFootprintMB())
        if !taps.isEmpty || hasMarkedText {
            clearComposition(touchHost: false)
        }
        engine.save()
        let offset = (spatial.offsetX, spatial.offsetY); let keyOffsets = spatial.keyOffsetsList
        DispatchQueue.global(qos: .utility).async { KeyboardSettings.shared.touchOffset = offset; KeyboardSettings.shared.keyOffsets = keyOffsets }
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        candidateBar.pauseTimers()
        if !emojiShown, let p = emojiPanelIfLoaded {
            p.removeFromSuperview()
            emojiPanelIfLoaded = nil
        }
        if !symbolPanelShown, let p = symbolPanelIfLoaded {
            p.removeFromSuperview()
            symbolPanelIfLoaded = nil
        }
        if let g = gridIfLoaded, g.isHidden {
            g.removeFromSuperview()
            gridIfLoaded = nil
        }
        if let sp = settingsPanelIfLoaded, sp.isHidden {
            sp.removeFromSuperview()
            settingsPanelIfLoaded = nil
        }
    }

    override func viewWillTransition(to size: CGSize, with coordinator: UIViewControllerTransitionCoordinator) {
        super.viewWillTransition(to: size, with: coordinator)
        syncHeightConstraint(landscape: resolvedIsLandscape(forWidth: size.width), allowImmediateLayout: true)
    }

    private var reservesT9PinyinBar: Bool {
        pinyinGridOn && chinese
    }

    private var usesStackedTopPreeditHeader: Bool {
        candidateBar.showsPreedit && !reservesT9PinyinBar && chinese && page == .letters && !taps.isEmpty
            && !symbolPanelShown && !emojiShown && (settingsPanelIfLoaded?.isHidden ?? true) && (gridIfLoaded?.isHidden ?? true)
    }

    private func syncTopPreeditHeaderLayoutIfNeeded() {
        lastStackedTopPreedit = usesStackedTopPreeditHeader
    }

    private func preferredHeight(landscape: Bool? = nil) -> CGFloat {
        Metrics.totalHeight(landscape: landscape ?? resolvedIsLandscape())
    }

    private func maxAdaptiveHeight(landscape: Bool) -> CGFloat {
        Metrics.maxAdaptiveHeight(landscape: landscape)
    }

    @discardableResult
    private func syncHeightConstraint(landscape: Bool? = nil, allowImmediateLayout: Bool = true) -> CGFloat {
        let land = landscape ?? resolvedIsLandscape()
        lastResolvedLandscape = land
        let targetH = preferredHeight(landscape: land)
        var changed = false
        if let c = heightConstraint {
            if abs(c.constant - targetH) > 0.5 {
                c.constant = targetH
                heightSyncMutations += 1
                changed = true
            }
        } else {
            let hc = view.heightAnchor.constraint(equalToConstant: targetH)
            hc.priority = UILayoutPriority(999)
            hc.isActive = true
            heightConstraint = hc
            heightSyncMutations += 1
            changed = true
        }
        if changed {
            if allowImmediateLayout && view.window != nil {
                UIView.performWithoutAnimation {
                    self.view.layoutIfNeeded()
                }
            } else if view.window != nil {
                view.setNeedsUpdateConstraints()
            }
        }
        return targetH
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let vb = view.bounds
        guard vb.width > 0, vb.height > 0 else { return }
        applyAppearance()
        let b = CGRect(origin: .zero, size: vb.size)
        let actualLand = resolvedIsLandscape(forWidth: b.width)
        let explosionThreshold: CGFloat = actualLand ? 260 : 360
        let ceilingH = maxAdaptiveHeight(landscape: actualLand)
        // Normal host containers up to explosionThreshold fill flush from y = 0 with zero top blank glass gap;
        // catastrophic full-screen host bugs (> explosionThreshold) stay bottom-clamped within ceilingH.
        let isExploded = b.height > explosionThreshold
        let contentH = isExploded ? min(b.height, ceilingH) : b.height
        let originY = isExploded ? max(0, b.height - contentH) : 0
        let baseBarH = Metrics.toolbarHeight(landscape: actualLand)
        let isMainKeyDeck = !symbolPanelShown && !emojiShown && (settingsPanelIfLoaded?.isHidden ?? true)
        let isT9LetterPad = reservesT9PinyinBar && page == .letters && isMainKeyDeck
        let showT9Strip = isT9LetterPad && !syllablePicker.isHidden
        candidateBar.showsPreedit = !showT9Strip
        let showTopPreedit = !isT9LetterPad && usesStackedTopPreeditHeader
        lastStackedTopPreedit = showTopPreedit
        // R135/R136: Hold a rock-steady 52pt (48pt landscape) header across ALL key decks (idle, 26-key composing,
        // English, T9, and 123/symbols) so keycap height, candidateBar frame, and positions NEVER shift across states.
        let headerH: CGFloat = isMainKeyDeck ? (actualLand ? 48 : 52) : baseBarH
        let t9StripH: CGFloat = showT9Strip ? (actualLand ? 19 : 22) : 0
        let gridOpen = !(gridIfLoaded?.isHidden ?? true)
        let activeBarH: CGFloat = showT9Strip ? (headerH - t9StripH) : ((isMainKeyDeck && !gridOpen) ? headerH : baseBarH)
        let barOriginY: CGFloat = showT9Strip ? (originY + t9StripH)
            : ((isMainKeyDeck && !gridOpen) ? originY : (originY + (isMainKeyDeck ? floor((headerH - baseBarH) / 2) : (headerH - baseBarH))))
        let contentRect = CGRect(x: 0, y: originY, width: b.width, height: contentH)
        lastContentFrame = contentRect
        // landscape on a phone with rounded corners / the Dynamic Island: keys and candidates stay inside the safe
        // area (as on the system keyboard), the glass and tint still run edge to edge
        let insetL = view.safeAreaInsets.left, insetR = view.safeAreaInsets.right
        let w = max(0, b.width - insetL - insetR)
        // Cap top key reach to 4pt across key decks so keyboard.frame is 100% invariant and candidate taps never hit q/w.
        let reach: CGFloat = isMainKeyDeck ? min(4, activeBarH * 0.3) : min(14, activeBarH * 0.3)
        let ohSpan = keyboard.activeContentSpan(forWidth: w)
        let barX = insetL + ohSpan.originX
        let barW = ohSpan.width
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        tintView.frame = b
        syllablePicker.frame = showT9Strip ? CGRect(x: barX, y: originY, width: barW, height: t9StripH) : .zero
        candidateBar.frame = CGRect(x: barX, y: barOriginY, width: barW, height: activeBarH)
        updatePlainLightButton()
        // the keys reach up into the strip — 8 pt always, a little more right after a key (see KeyboardView.hitTest) —
        // never so far that a quick candidate pick lands on a key (the strip is shorter in landscape)
        keyboard.frame = CGRect(x: insetL, y: originY + headerH - reach, width: w, height: max(0, contentH - headerH + reach))
        keyboard.topReach = reach
        gridIfLoaded?.frame = CGRect(x: barX, y: originY + headerH, width: barW, height: max(0, contentH - headerH))
        let alignedPanelRect = CGRect(x: barX, y: originY, width: barW, height: contentH)
        settingsPanelIfLoaded?.frame = alignedPanelRect
        if emojiShown { emojiPanel.frame = alignedPanelRect }
        if symbolPanelShown { symbolPanel.frame = CGRect(x: barX, y: originY + baseBarH, width: barW, height: max(0, contentH - baseBarH)) }
        syncMostoAnchors()
        CATransaction.commit()
        if vb.width > 100 && vb.height > 100 && actualLand != lastResolvedLandscape {
            lastResolvedLandscape = actualLand
            DispatchQueue.main.async { [weak self] in
                self?.syncHeightConstraint(landscape: actualLand, allowImmediateLayout: true)
            }
        }
    }

    override func textWillChange(_ textInput: UITextInput?) {
        super.textWillChange(textInput)
        cachedKeyboardAppearance = host.keyboardAppearance ?? .default
        applyAppearance()
    }

    override func textDidChange(_ textInput: UITextInput?) {
        super.textDidChange(textInput)
        reconcileWithHost()
        leaveWordIfMoved()
        let id = host.documentIdentifier
        if id != lastDocumentID {
            // what was learned about the last field's echo of marked text says nothing about this one
            hostEchoesMarked = 0
            lastEchoed = ""
            lastCommittedContext = ""
            lastCommittedWord = ""
            cachedFieldContext = ""
            let traitsChanged = fieldTraits() != lastFieldTraits
            if !taps.isEmpty, traitsChanged {
                clearComposition(touchHost: false)
            }
            if taps.isEmpty { forgetLastWord() }
            // Another field (or a host that reports a new identifier whenever its text changes — this arrives
            // late, after the next keys may already be typed): never throw those keys away; adapt the layout only
            // when nothing is being composed and the field is actually of another kind.
            lastDocumentID = id
            cachedShowGlobe = needsInputModeSwitchKey
            refreshCachedFieldTraits()
            if taps.isEmpty {
                // a field of another kind gets its page and language; any field gets its shift and light
                if traitsChanged { adaptToField() } else if !chinese { updateAutoShift(); reconfigure() }
                applyAppearance()
                if !useInlineMarkedText {
                    DispatchQueue.main.async { [weak self] in
                        guard let self, self.taps.isEmpty, self.lastCommittedContext.isEmpty else { return }
                        self.cachedFieldContext = self.host.documentContextBeforeInput ?? ""
                    }
                }
            } else {
                applyAppearance()
            }
            return
        }
        cachedKeyboardAppearance = host.keyboardAppearance ?? .default
        applyAppearance()
        let wasSecure = lastFieldTraits.count >= 4 && lastFieldTraits[3] == 1
        let liveSecure = host.isSecureTextEntry ?? false
        if liveSecure != wasSecure {
            cachedIsSecureField = liveSecure
            adaptToField()
            return
        }
        if !chinese && !isSecureField { updateAutoShift(); reconfigure() }
    }

    override func selectionDidChange(_ textInput: UITextInput?) {
        super.selectionDidChange(textInput)
        if !useInlineMarkedText, !taps.isEmpty, CACurrentMediaTime() - lastHostWriteTime > 0.35 {
            lastCommittedContext = ""
            lastCommittedWord = ""
            cachedFieldContext = ""
            clearComposition(touchHost: false)
            return
        }
        reconcileWithHost()
        leaveWordIfMoved()
    }

    private func contextSnapshot() -> String {
        (host.documentContextBeforeInput ?? "") + "\u{1}" + (host.documentContextAfterInput ?? "")
    }

    /// The cursor is no longer where the last key left it (tapped elsewhere, text replaced, another field): the
    /// word just typed is behind us — no undoing its correction, no suggestions for it, no ". " from its space.
    private func leaveWordIfMoved() {
        guard taps.isEmpty,
              (undoable != nil || enUndo != nil || cleared != nil || !predictions.isEmpty || lastInsertedSpace || !enTaps.isEmpty || !pairCloseStack.isEmpty || justInsertedPair != nil) else { return }
        if Self.inExtension && hostOverride == nil {
            let now = CACurrentMediaTime()
            if now - lastHostWriteTime < 0.18 { return }
            if undoable == nil && enUndo == nil && cleared == nil && !lastInsertedSpace && enTaps.isEmpty && pairCloseStack.isEmpty && justInsertedPair == nil {
                // Only predictions active and user tapped elsewhere outside our own write echo: clear without XPC.
                clearPredictions()
                lastCommittedContext = ""
                lastCommittedWord = ""
                return
            }
        }
        guard contextSnapshot() != afterLastKey else { return }
        lastCommittedContext = ""
        lastCommittedWord = ""
        cachedFieldContext = ""
        forgetLastWord()
    }

    private func forgetLastWord() {
        clearPredictions()
        undoable = nil
        enUndo = nil
        cleared = nil
        beforeEnDelete = nil
        beforeIdleDeleteChar = nil
        deletedWordsBuffer = ""
        lastInsertedSpace = false
        lastEmojiInserted = ""
        lastCommittedWord = ""
        let hadPair = !pairCloseStack.isEmpty || justInsertedPair != nil
        pairCloseStack.removeAll(keepingCapacity: true)
        justInsertedPair = nil
        endEnglishWord()
        if hadPair { reconfigure() }
    }

    /// The host took the letters being composed out of our hands — the user tapped elsewhere in the text, sent the
    /// message, or the field was cleared: the field committed (or dropped) the marked text itself. The composition
    /// then ends here without touching the field again, or the next key would write the letters a second time.
    /// Only checked in hosts seen to include the marked text in the text before the cursor (confirmed twice), so a
    /// host that does not is never mistaken for one that moved on.
    private func reconcileWithHost() {
        guard useInlineMarkedText, !taps.isEmpty, hasMarkedText, markedString.count >= 2 else { return }
        let now = CACurrentMediaTime()
        // In .appex (Safari / WKWebView), skip XPC reads triggered by our own setMarkedText echoes.
        if Self.inExtension && hostOverride == nil {
            if now - lastMarkedTime < 0.25 || now - lastReconcileTime < 0.15 { return }
            lastReconcileTime = now
        } else if hostEchoesMarked >= 2, now - lastMarkedTime < 0.08 {
            return
        }
        guard let before = host.documentContextBeforeInput else { return }
        if before.hasSuffix(markedString) {
            // the host shows our marked text in its context: confirmed once per distinct composition string
            if markedString != lastEchoed { lastEchoed = markedString; hostEchoesMarked += 1 }
            return
        }
        // a late notice about an earlier state of this composition (fast typing) is not the host moving on
        // and only once the host has caught up with the latest marked text (it echoed the current string): callbacks
        // arrive in order, so a context without it after that is newer, never a stale one from before a commit
        guard hostEchoesMarked >= 1, lastEchoed == markedString,
              !markedHistory.contains(where: { before.hasSuffix($0) }) else { return }
        markedHistory.removeAll()
        hasMarkedText = false
        taps.removeAll()
        generation += 1
        pendingSelect = nil
        result = nil
        committedParts.removeAll()
        committedPartTaps.removeAll()
        let wasSyllableShown = !syllablePicker.isHidden
        syllablePicker.isHidden = true
        keyboard.setSideColumnHidden(false)
        candidateBar.update(preedit: "", candidates: [])
        showGrid(false)
        if wasSyllableShown {
            UIView.performWithoutAnimation { self.view.setNeedsLayout(); self.view.layoutIfNeeded() }
        }
        reconfigure()
        onCandidatesUpdated?()
    }

    private var isSecureField: Bool {
        (Self.inExtension && hostOverride == nil) ? cachedIsSecureField : (host.isSecureTextEntry ?? false)
    }

    /// What `adaptToField` looks at: a new identifier with the same traits is the same kind of field.
    private func fieldTraits() -> [Int] {
        let p = host
        return [p.keyboardType?.rawValue ?? -1, p.returnKeyType?.rawValue ?? -1, p.autocapitalizationType?.rawValue ?? -1, (p.isSecureTextEntry ?? false) ? 1 : 0]
    }
    private var lastFieldTraits: [Int] = []

    // MARK: - Engine

    /// The lexicon, learned words and English list are memory-mapped files, opened on the engine's thread: the
    /// keyboard appears at once, and keys typed in the first moments simply wait in the engine's queue.
    private func loadEngine() {
        let safe = LaunchGuard.begin()
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
        let b = Self.resourceBundle
        let ep = b.path(forResource: "english", ofType: "bin")
        if !safe, let cached = engine.englishLexicon { english = EnglishDecoder(lexicon: cached) }; engine.load(lexiconPath: b.path(forResource: "lexicon", ofType: "bin"), englishPath: ep,
                    grammarPath: b.path(forResource: "grammar", ofType: "gram"),
                    sentencePath: b.path(forResource: "sentence", ofType: "gram"),
                    userDictURL: Self.keepsLearnedWords ? dir?.appendingPathComponent("userdict.json") : nil, safe: safe,
                    emojiHintsPath: b.path(forResource: "emoji_hints", ofType: "txt"), onEnglishLoaded: safe ? nil : { [weak self] en in DispatchQueue.main.async { self?.english = EnglishDecoder(lexicon: en) } })
        // English mode reads the same file (read-only, safe to share between threads)
        // async english
        safeMode = safe
        // If we are still alive after 1.5s of real use, this launch succeeded.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { LaunchGuard.succeeded() }
    }
    private var safeMode = false
    private var commitsSinceSave = 0

    /// iOS is short of memory: everything the keyboard can rebuild goes (the emoji page when it is not showing, the
    /// decoder's last result), and the learned words are written out, so the keyboard is not the process iOS ends.
    override func didReceiveMemoryWarning() {
        super.didReceiveMemoryWarning()
        if !emojiShown, let p = emojiPanelIfLoaded {
            p.removeFromSuperview()
            emojiPanelIfLoaded = nil
        }
        if !symbolPanelShown, let p = symbolPanelIfLoaded {
            p.removeFromSuperview()
            symbolPanelIfLoaded = nil
        }
        if let g = gridIfLoaded, g.isHidden {
            g.removeFromSuperview()
            gridIfLoaded = nil
        }
        if let sp = settingsPanelIfLoaded, sp.isHidden {
            sp.removeFromSuperview()
            settingsPanelIfLoaded = nil
        }
        engine.trim()
        memoryWarnings += 1
    }
    private var memoryWarnings = 0
    private var peakFootprint = 0.0

    // MARK: - 日光 / 夜灯

    private struct AppearanceSignature: Equatable {
        let plain: Bool
        let sysDark: Bool
        let mode: Int
    }
    private var lastAppearanceSignature: AppearanceSignature?

    /// The system's own light: dark mode, or a host that asks for a dark keyboard (Spotlight, dark search bars).
    /// Check explicit `host.keyboardAppearance` first, then fall back to the controller's own view traits.
    private var systemIsDark: Bool {
        let appearance: UIKeyboardAppearance = (Self.inExtension && hostOverride == nil)
            ? cachedKeyboardAppearance
            : (host.keyboardAppearance ?? .default)
        switch appearance {
        case .dark:
            return true
        case .light:
            return false
        default:
            let style = view.traitCollection.userInterfaceStyle
            return (style == .unspecified ? traitCollection.userInterfaceStyle : style) == .dark
        }
    }

    /// The glass under the keyboard is always the system's (light or dark, as the system or the host asks), and it
    /// runs beyond the keyboard's view, so nothing can recolour it without leaving a box inside a grey frame. So the
    /// light is split: everything that sits on the glass — the candidate strip, the emoji page, settings — follows the
    /// glass and stays readable on it; the keys (and Mosto) follow the light chosen: 自动 the glass's, 日光 / 夜灯
    /// their own. Night on a light system is violet vinyl keys on pale glass; day on a dark one, cream keys on dark.
    private func applyAppearance(animated: Bool = false, force: Bool = false) {
        _ = animated
        // 风格: Mosto or 简洁 (无主题); every key and loaded panel follow
        let plain = KeyboardSettings.shared.style == 1
        let styleChanged = plain != Theme.plain
        if styleChanged {
            Theme.plain = plain
            keyboard.themeChanged()
            candidateBar.themeChanged()
            syllablePicker.themeChanged()
            settingsPanelIfLoaded?.themeChanged()
            gridIfLoaded?.themeChanged()
            emojiPanelIfLoaded?.themeChanged()
            symbolPanelIfLoaded?.themeChanged()
        }
        let sysDark = systemIsDark
        let mode = KeyboardSettings.shared.appearance
        let night = mode == 1 ? false : mode == 2 ? true : sysDark
        let forcedDay = sysDark && !night
        let forcedNight = !sysDark && night
        let glass: UIUserInterfaceStyle = sysDark ? .dark : .light   // strip, capsules, emoji and settings always match the host glass
        let keys: UIUserInterfaceStyle = mode == 0 ? glass : (night ? .dark : .light)
        let sig = AppearanceSignature(plain: plain, sysDark: sysDark, mode: mode)
        if !force, !styleChanged, lastAppearanceSignature == sig,
           root.overrideUserInterfaceStyle == glass,
           keyboard.overrideUserInterfaceStyle == keys {
            return
        }
        lastAppearanceSignature = sig
        isNight = night
        root.overrideUserInterfaceStyle = glass
        keyboard.overrideUserInterfaceStyle = keys
        keyboard.softenedForDarkGlass = forcedDay
        keyboard.softenedForLightGlass = forcedNight
        if #available(iOS 17.0, *) {
            root.updateTraitsIfNeeded()
            keyboard.updateTraitsIfNeeded()
        }
        tintView.night = night
        tintView.forcedNight = forcedNight
        tintView.forcedDay = forcedDay
        tintView.syncBackdrop()
        candidateBar.mosto.setNight(night)
        candidateBar.showsMosto = !Theme.plain
        tintView.isHidden = Theme.plain
        root.backgroundColor = Theme.touchable
        settingsPanelIfLoaded?.setNight(night)
        keyboard.refreshAppearance()
        candidateBar.themeChanged()
        syllablePicker.themeChanged()
        candidateBar.setNeedsLayout()
        emojiPanelIfLoaded?.refreshAppearance()
        updatePlainLightButton()
    }

    private func updatePlainLightButton() {
        let allowed = taps.isEmpty
            && predictions.isEmpty
            && enSuggestions.isEmpty
            && !emojiShown
            && !symbolPanelShown
            && (settingsPanelIfLoaded?.isHidden ?? true)
            && (gridIfLoaded?.isHidden ?? true)
        candidateBar.setIdleControls(enabled: allowed, night: isNight, forcedDayOnDarkGlass: systemIsDark && !isNight)
    }

    private func triggerMostoYawn() {
        feel(.mosto)
        yawnGeneration &+= 1
        let gen = yawnGeneration
        candidateBar.mosto.demoYawn()
        candidateBar.mosto.hop()
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.2) { [weak self] in
            guard let self, self.view.window != nil, self.yawnGeneration == gen, !self.candidateBar.mosto.isHidden else { return }
            self.candidateBar.mosto.setNight(self.isNight)
        }
    }

    private var yawnGeneration: Int = 0

    private func buildDiagnosticsText() -> String {
        let d = keyboard.stats
        let mem = memoryFootprintMB()
        peakFootprint = max(peakFootprint, mem)
        let access = feedbackAllowed ? "已开" : "未开", haptics = hapticsOn ? "开" : "关"
        let feelLine: String = "；震动：完全访问 \(access) · 开关 \(haptics) · 本次已发出 \(feedbackPlayer.played) 次"
        return "本次按键 \(d.began) 次：输入 \(d.emitted)，系统取消后保留 \(d.cancelKept)，丢弃 \(d.dropped)；"
            + String(format: "按键响应（主线程）平均 %.1f ms、最长 %.0f ms；候选出现 平均 %.1f ms、最长 %.0f ms；",
                     handleCount > 0 ? handleTotal / Double(handleCount) : 0, handleMax,
                     candCount > 0 ? candTotal / Double(candCount) : 0, candMax)
            + String(format: "内存 %.0f MB（本次最高 %.0f MB）· 引擎就绪 %.0f ms", mem, peakFootprint, engine.loadMs)
            + (memoryWarnings > 0 ? "，内存警告 \(memoryWarnings) 次" : "")
            + feelLine
            + (safeMode ? "；上次启动未完成，本次以精简模式运行（无语言模型与中英混输），下次自动恢复" : "")
    }

    func applySettings() {
        let s = KeyboardSettings.shared
        let newScheme = PinyinScheme(rawValue: s.scheme) ?? .xiaohe
        if newScheme != scheme, !taps.isEmpty { commitRaw() }     // keys typed under the other scheme mean something else
        scheme = newScheme
        engine.configure(scheme: newScheme, correction: s.autocorrect, english: s.english, fuzzy: s.fuzzyPinyin)
        hapticsOn = s.feedback
        (feedbackPlayer as? SystemFeedbackPlayer)?.profile = HapticProfile(rawValue: s.hapticProfile) ?? .crisp
        guideOn = s.xiaoheGuide
        soundOn = s.keySound
        numberPadOn = s.numberPad
        pinyinGridOn = s.pinyinGrid
        panguSpacingOn = s.panguSpacing
        topRowDigitsOn = s.topRowDigits
        doubleSpacePeriodOn = s.doubleSpacePeriod
        enAutoCapOn = s.enAutoCap
        enPredictionOn = s.enPrediction
        enPureLettersOn = s.enPureLetters
        if enPureLettersOn { endEnglishWord(); if showingEnglishPrediction { clearPredictions() } }
        let oneHandedChanged = oneHandedMode != s.oneHandedMode
        oneHandedMode = s.oneHandedMode
        keyboard.oneHandedMode = oneHandedMode
        if oneHandedChanged { view.setNeedsLayout() }
        if !chinese { updateAutoShift() }
        if let sp = settingsPanelIfLoaded, !sp.isHidden {
            let n = engine.counts()
            sp.setLearned("词库 \(n.lexicon) 条 · 已学习 \(n.learned) 个词")
            sp.setDiagnostics(buildDiagnosticsText())
            sp.setFeedbackAvailable(feedbackAllowed)
            sp.setNote((feedbackAllowed ? "" : "按键震动与按键音需在 设置 › 通用 › 键盘 › 键盘 › Mosto键盘 中开启“允许完全访问”。")
                + "各项开关、词库与学习记录独立保存在本机键盘内，随改随生效，全程离线工作。")
        }
        reconfigure()
        applyAppearance()
        onSettingsApplied?()
        if !taps.isEmpty { refresh() }
    }

    /// Haptics, sound and layout flags, read once per settings change rather than from UserDefaults on every key.
    private var hapticsOn = true
    private var guideOn = false
    private var soundOn = true
    private var numberPadOn = false
    private var pinyinGridOn = false
    private var panguSpacingOn = false
    private var topRowDigitsOn = false
    private var doubleSpacePeriodOn = true
    private var enAutoCapOn = true
    private var enPredictionOn = true
    private var enPureLettersOn = false
    private var oneHandedMode = 0
    private var supplementaryShortcuts: [String: String] = [:]
    /// Felt and heard as the table says (FeedbackModel), when the switches and 允许完全访问 allow it.
    func feel(_ event: FeedbackEvent, at point: CGPoint? = nil) {
        guard feedbackAllowed else { return }
        let r = FeedbackModel.response(for: event)
        if hapticsOn, let kind = r.kind { feedbackPlayer.play(kind, intensity: r.intensity, at: point) }
        if soundOn, let sound = r.sound { feedbackPlayer.play(sound: sound) }
    }

    // MARK: - Field adaptation

    private var userToggledModeInField = false
    private func adaptToField() {
        let prevKind = lastFieldTraits.first
        let wasSecure = lastFieldTraits.count >= 4 && lastFieldTraits[3] == 1
        lastFieldTraits = fieldTraits()
        if lastFieldTraits.first != prevKind || isSecureField != wasSecure { userToggledModeInField = false }
        let proxy = host
        refreshCachedFieldTraits(from: proxy)
        if isSecureField {
            endEnglishWord()
            clearPredictions()
            undoable = nil
            enUndo = nil
            cleared = nil
            if !taps.isEmpty { clearComposition(touchHost: false) }
            page = .letters
            chinese = false
            shifted = false
            capsLock = false
            reconfigure()
            return
        }
        if !userToggledModeInField {
                                    switch cachedKeyboardType {
        case .numberPad, .decimalPad, .phonePad, .asciiCapableNumberPad:
            page = .numpad   // digits-only fields (phone, code, amount) get the 九宫格 number pad
        case .numbersAndPunctuation:
            page = .numbers   // digits and punctuation: the full 123 page
        case .emailAddress, .URL, .asciiCapable, .twitter:
            page = .letters
            if taps.isEmpty { chinese = false }
        default:
            page = .letters
            // back in ordinary text: the language the user last chose there (an address bar switched to English)
            if taps.isEmpty { chinese = preferredChinese }
        }
        }
        if !chinese { updateAutoShift() }
        reconfigure()
    }

    /// nil = default return key, drawn as the ↵ icon like Gboard.
    private func returnLabel() -> (String?, Bool) {
        if !taps.isEmpty { return (chinese ? "确认" : "return", false) }   // commits the letters, as the system keyboard
        if cachedReturnKeyType == .default { return (nil, false) }
        return ((chinese ? Self.zhReturnTitles[cachedReturnKeyType] : Self.enReturnTitles[cachedReturnKeyType]), true)
    }

    private func spaceOverrideLabel() -> String? {
        guard taps.isEmpty, enTaps.isEmpty else { return nil }
        if showingMathPrediction, let ans = predictions.first, !ans.isEmpty {
            return "= " + Self.abbreviated(ans, to: 10)
        }
        if chinese, let closing = pairCloseStack.last {
            return "跳出 " + String(closing)
        }
        return nil
    }

    private var lastContext: LayoutContext?

    private var lastPanelReturnLabel: String? = "__unset__"
    private var lastPanelReturnChinese: Bool = true

    private func reconfigure() {
        candidateBar.typing = !taps.isEmpty || !enTaps.isEmpty
        candidateBar.xiaoheRhythm = chinese && scheme == .xiaohe && !pinyinGridOn && !taps.contains(where: { $0.group })
        updatePlainLightButton()
        let (label, accent) = returnLabel()
        if label != lastPanelReturnLabel || chinese != lastPanelReturnChinese {
            lastPanelReturnLabel = label
            lastPanelReturnChinese = chinese
            emojiPanelIfLoaded?.setReturnLabel(label, chinese: chinese)
            symbolPanelIfLoaded?.setReturnLabel(label, chinese: chinese)
        }
        let pendingInitial: Character? = (guideOn && scheme == .xiaohe && chinese && !pinyinGridOn && page == .letters && taps.count % 2 == 1)
            ? taps.last?.key
            : nil
        let spaceSchemeLabel: String? = isSecureField
            ? "password"
            : (!chinese ? (enPureLettersOn ? "ABC" : "English") : (pinyinGridOn ? (taps.isEmpty ? "九宫格" : "选定") : (scheme == .xiaohe ? "双拼" : "全拼")))
        let idleTitle: String = isSecureField
            ? "Mosto · 安全输入"
            : (page == .numbers || page == .numpad ? "Mosto · 数字" : (page == .symbols ? "Mosto · 符号" : (!chinese ? (enPureLettersOn ? "Mosto · ABC" : "Mosto · English") : (pinyinGridOn ? "Mosto · 九宫格" : (scheme == .xiaohe ? "Mosto · 双拼" : "Mosto · 全拼")))))
        candidateBar.setIdleStatusTitle(idleTitle)
        let ctx = LayoutContext(page: page, chinese: chinese, showGlobe: cachedShowGlobe,
                                         returnLabel: label, returnIsAccent: accent,
                                         shifted: shifted, capsLock: capsLock,
                                         keyBorders: true,
                                         numberGrid: numberPadOn,   // 123: the 九宫格 pad or the full page
                                         pinyinGrid: pinyinGridOn, composing: !taps.isEmpty,
                                         xiaoheGuide: guideOn && scheme == .xiaohe,
                                         xiaohePendingInitial: pendingInitial,
                                         spaceOverride: spaceOverrideLabel(),
                                         spaceSchemeLabel: spaceSchemeLabel,
                                         topRowDigits: topRowDigitsOn,
                                         urlOrEmailField: cachedIsUrlOrEmailField)
        // most keystrokes change nothing on the keys: skip the work entirely (it ran twice per keystroke before)
        if ctx == lastContext { return }
        lastContext = ctx
        keyboard.configure(ctx)
    }

    // MARK: - Key handling

    private var handleTotal = 0.0, handleMax = 0.0, handleCount = 0
    /// From a key to its candidates appearing (decoded on the engine's thread).
    private var candTotal = 0.0, candMax = 0.0, candCount = 0

    func handle(_ action: KeyAction, tap: Tap?) {
        let t0 = CACurrentMediaTime()
        switch action {
        case .page, .shift, .globe: break
        default: pairAdjustGeneration += 1
        }
        if action != .delete {
            justInsertedPair = nil
            lastEmojiInserted = ""
        }
        defer {
            // Only snapshot host context via XPC when idle with state that truly needs afterLastKey comparison.
            // Predictions alone do not need post-commit XPC in .appex (eliminates 2 XPC round-trips per committed word).
            let needsSnapshot = (undoable != nil || enUndo != nil || cleared != nil || !deletedWordsBuffer.isEmpty || lastInsertedSpace || !enTaps.isEmpty)
                || (!(Self.inExtension && hostOverride == nil) && !predictions.isEmpty)
            if taps.isEmpty && needsSnapshot {
                afterLastKey = contextSnapshot()
            }
            let ms = (CACurrentMediaTime() - t0) * 1000
            handleTotal += ms; handleCount += 1; handleMax = max(handleMax, ms)
            if handleCount % 40 == 0 { peakFootprint = max(peakFootprint, memoryFootprintMB()) }   // a few µs
        }
        candidateBar.dismissForget()
        let pendingMathResult: String? = (action == .space && taps.isEmpty && enTaps.isEmpty && showingMathPrediction) ? predictions.first : nil
        if action.endsSuggestions { clearPredictions() }
        // a clear can be taken back only until the next key
        cleared = nil
        if action != .deleteWord { deletedWordsBuffer = "" }
        let lastDelete = beforeDelete
        beforeDelete = nil
        let lastEnDelete = beforeEnDelete
        beforeEnDelete = nil
        let lastIdleDelete = beforeIdleDeleteChar
        beforeIdleDeleteChar = nil
        let undo = undoable
        undoable = nil
        if action == .delete, let undo, undoCorrection(undo) { return }
        let enUndoNow = enUndo
        enUndo = nil
        if action == .delete, let u = enUndoNow, undoEnglishCorrection(u) { return }
        // English word state ends with anything that is not part of typing a word
        switch action {
        case .char, .space, .delete, .shift, .clearInput: break
        default: endEnglishWord()
        }
        // any key ends the suggestions, as on Gboard
        switch action {
        case .char(let s):
            if let tap, page == .letters { letter(s, tap: tap) } else { symbol(s) }
        case .space:
            space(mathResult: pendingMathResult)
        case .delete:
            delete()
        case .ret:
            pairCloseStack.removeAll(keepingCapacity: true)
            if !taps.isEmpty { commitRaw() } else { lastHostWriteTime = CACurrentMediaTime(); host.insertText("\n"); lastCommittedContext = ""; lastCommittedWord = "" }
            lastInsertedSpace = false
            if !chinese { updateAutoShift() }
            reconfigure()
        case .shift:
            shiftTapped()
        case .page(let p):
            if p != .letters, !taps.isEmpty { commitAll() }
            page = p; userToggledModeInField = true
            reconfigure()
        case .toggleLanguage:
            guard !isSecureField else { return }
            if !taps.isEmpty { commitRaw() }
            pairCloseStack.removeAll(keepingCapacity: true)
            justInsertedPair = nil
            chinese.toggle(); userToggledModeInField = true
            switch cachedKeyboardType {
            case .emailAddress, .URL, .asciiCapable, .twitter: break
            default: preferredChinese = chinese
            }
            shifted = false
            capsLock = false
            if !chinese { updateAutoShift() }
            reconfigure()
        case .settings:
            if !taps.isEmpty { commitAll() }
            showSettings(true)
        case .globe:
            break
        case .t9(let d):
            // 九宫格: each key stands for its letters; 分词 only splits syllables inside a composition
            guard d != "'" || !taps.isEmpty else { return }
            if taps.isEmpty { engine.setContext(initialEngineContext()) }
            lastInsertedSpace = false
            taps.append(Tap.t9(d))
            refresh()
        case .clearInput:
            // 重输, or a swipe left off delete: the keys go, and the ↩ chip offers them back. The swipe's own landing
            // deleted a key first; it comes back too. Works for both Chinese composition and active English words.
            if clearingBySwipe, taps.isEmpty, lastDelete == nil,
               let wordTaps = lastEnDelete?.taps ?? (!enTaps.isEmpty ? enTaps : nil),
               let wordTyped = lastEnDelete?.typed ?? (!enTyped.isEmpty ? enTyped : nil),
               !wordTaps.isEmpty, !wordTyped.isEmpty {
                lastHostWriteTime = CACurrentMediaTime()
                for _ in enTyped { host.deleteBackward() }
                endEnglishWord()
                if !chinese { updateAutoShift(); reconfigure() }
                cleared = .english(taps: wordTaps, typed: wordTyped)
                break
            }
            endEnglishWord()
            let swiped = clearingBySwipe ? lastDelete : nil
            let keys = swiped?.taps ?? taps
            if keys.isEmpty {
                if clearingBySwipe {
                    deleteIdleSwipeWord(landingDeleted: lastIdleDelete)
                    finalizeDeleteRepeatUndo()
                }
                break
            }
            let literal = swiped?.literal ?? literalGeneration
            let text = restorableText(keys, literal: literal)
            if !taps.isEmpty { clearComposition() }
            let clearCtx = lastCommittedContext.isEmpty ? (host.documentContextBeforeInput ?? "") : lastCommittedContext
            cleared = .chinese(taps: keys, context: clearCtx, literal: literal, text: text)
        case .deleteWord:
            deleteWord()
        case .emoji:
            if !taps.isEmpty { commitAll() }
            let now = CACurrentMediaTime()
            let reopenAsKaomoji = (now - lastEmojiCloseTime) < 0.35
            lastEmojiOpenTime = now
            showEmoji(true, kaomoji: reopenAsKaomoji)
        case .symbolPanel:
            if !taps.isEmpty { commitAll() }
            showSymbolPanel(true)
        }
    }

    private func initialEngineContext() -> String {
        if !lastCommittedContext.isEmpty { return lastCommittedContext }
        if !useInlineMarkedText { return cachedFieldContext }
        return host.documentContextBeforeInput ?? ""
    }

    private func letter(_ s: String, tap: Tap) {
        lastInsertedSpace = false
        if let p = pendingSelect {
            pendingSelect = nil
            if resultGeneration == generation, let r = result, !r.candidates.isEmpty {
                let idx = min(p.index, r.candidates.count - 1)
                select(idx, shown: r.candidates[idx])
            }
        }
        if chinese && !isSecureField && !(shifted || capsLock) {
            // a new composition: reuse locally known committed/prefetched context (0 XPC) in .appex
            if taps.isEmpty { engine.setContext(initialEngineContext()) }
            taps.append(tap)
            refresh()
            return
        }
        // English, or Shift held in Chinese mode: direct letter.
        if !taps.isEmpty { commitAll() }
        lastCommittedWord = ""
        let typed = (shifted || capsLock) ? s.uppercased() : s
        let priorContext = !lastCommittedContext.isEmpty ? lastCommittedContext : (useInlineMarkedText ? (host.documentContextBeforeInput ?? "") : cachedFieldContext)
        if !chinese, enTaps.isEmpty, panguSpacingOn, !isSecureField,
           let ch = typed.first, ch.isASCII, ch.isLetter || ch.isNumber,
           let prev = priorContext.last, Self.isCJKHanzi(prev) {
            host.insertText(" " + typed)
            lastCommittedContext = String((lastCommittedContext + " " + typed).suffix(16))
        } else {
            host.insertText(typed)
            lastCommittedContext = String((lastCommittedContext + typed).suffix(16))
        }
        lastInsertedSpace = false
        if !chinese, !isSecureField, !enPureLettersOn, english != nil {
            enTaps.append(tap)
            enTyped += typed
            updateEnglishSuggestions()
        }
        if shifted && !capsLock && !keyboard.isShiftChordHeld {
            shifted = false
            lastShiftTap = .distantPast
            reconfigure()
        }
    }

    private func symbol(_ s: String) {
        if !taps.isEmpty { commitAll() }
        lastCommittedWord = ""
        // English: apostrophe inside an active word (don't, I'm, it's) stays part of the token; other marks end the word.
        if !chinese, !enTaps.isEmpty {
            if s == "'", !enPureLettersOn {
                lastHostWriteTime = CACurrentMediaTime()
                host.insertText(s)
                enTyped += s
                enCorrection = nil
                lastInsertedSpace = false
                return
            }
            if [".", ",", "!", "?", ";", ":"].contains(s) { applyEnglishAutocorrection() }
            endEnglishWord()
        }
        // Right after a digit, as the system Chinese keyboard: 。 is a decimal point and ： a time separator
        // (3.14, 12:30), never 3。14 or 12：30.
        var out = s
        if chinese, s == "。" || s == "：", let before = host.documentContextBeforeInput, let prev = before.last,
           prev.isASCII {
            let token = String(before.reversed().prefix(while: { !$0.isWhitespace && !$0.isNewline && $0 < "\u{3000}" }).reversed())
            let lower = token.lowercased()
            let looksLikeURLOrEmail = token.contains("@") || token.contains("://") || lower == "www" || lower.hasPrefix("www.") || (s == "。" && token.contains(".") && prev.isLetter)
            let isProtocolColon = (s == "：" && ["http", "https", "ftp"].contains(lower))
            if prev.isNumber || (s == "。" && looksLikeURLOrEmail) || isProtocolColon {
                out = s == "。" ? "." : ":"
            }
        }
        let pairs: [String: (full: String, closing: String)] = [
            "《": ("《》", "》"), "（": ("（）", "）"), "【": ("【】", "】"), "「": ("「」", "」"), "『": ("『』", "』"), "“": ("“”", "”")
        ]
        // Smart Pair Closing Overtype: typing the matching closing mark right before an auto-inserted closing bracket steps over it cleanly.
        if chinese, let expectedClose = pairCloseStack.last, out == String(expectedClose) {
            pairCloseStack.removeLast()
            if host.documentContextAfterInput?.hasPrefix(out) == true {
                lastHostWriteTime = CACurrentMediaTime()
                host.adjustTextPosition(byCharacterOffset: out.utf16.count)
                lastInsertedSpace = false
                afterLastKey = contextSnapshot()
                reconfigure()
                return
            }
            pairCloseStack.removeAll(keepingCapacity: true)
            reconfigure()
        }
        if let p = pairs[out] {
            host.insertText(p.full)
            lastCommittedContext = String((lastCommittedContext + out).suffix(16))
            let closing = p.closing
            if let openCh = out.first, let closeCh = closing.first {
                justInsertedPair = (openCh, closeCh)
                if pairCloseStack.count >= 6 { pairCloseStack.removeFirst() }
                pairCloseStack.append(closeCh)
            }
            if Bundle.main.bundlePath.hasSuffix(".appex") {
                let gen = pairAdjustGeneration
                reconfigure()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.018) { [weak self] in
                    guard let self, self.pairAdjustGeneration == gen, self.taps.isEmpty,
                          self.host.documentContextBeforeInput?.hasSuffix(closing) == true else {
                        self?.pairCloseStack.removeAll(keepingCapacity: true)
                        self?.justInsertedPair = nil
                        self?.reconfigure()
                        return
                    }
                    self.host.adjustTextPosition(byCharacterOffset: -closing.utf16.count)
                    self.afterLastKey = self.contextSnapshot()
                }
            } else {
                host.adjustTextPosition(byCharacterOffset: -closing.utf16.count)
                reconfigure()
            }
        } else {
            let calcInput = (out == "=" || out == "＝") ? host.documentContextBeforeInput : nil
            host.insertText(out)
            lastCommittedContext = String((lastCommittedContext + out).suffix(16))
            if let expr = calcInput, let ans = Self.evalTrailingArithmetic(expr) {
                predictGeneration += 1
                predictions = [ans]
                showingMathPrediction = true
                candidateBar.update(preedit: "", candidates: predictionCandidates(), prediction: true, mathResult: true)
                updatePlainLightButton()
                reconfigure()
            }
        }
        lastInsertedSpace = false
        if !chinese && [".", "!", "?"].contains(s) { updateAutoShift(); reconfigure() }
    }

    /// Pure-Swift offline trailing arithmetic evaluator (e.g. "AA每人 286/4" + "=" -> "71.5").
    /// Zero NSExpression / ObjC exception risk, zero network, stack-only recursive descent.
    private static func evalTrailingArithmetic(_ text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return nil }
        let allowed = Set("0123456789.+-*/×÷＋－＊／()（） ")
        var tailChars: [Character] = []
        for ch in trimmed.reversed() {
            if allowed.contains(ch) { tailChars.append(ch) } else { break }
        }
        let raw = String(tailChars.reversed()).trimmingCharacters(in: .whitespaces)
        guard raw.count >= 3, raw.count <= 48 else { return nil }
        let normalized = raw
            .replacingOccurrences(of: "×", with: "*").replacingOccurrences(of: "＊", with: "*")
            .replacingOccurrences(of: "÷", with: "/").replacingOccurrences(of: "／", with: "/")
            .replacingOccurrences(of: "＋", with: "+").replacingOccurrences(of: "－", with: "-")
            .replacingOccurrences(of: "（", with: "(").replacingOccurrences(of: "）", with: ")")
            .replacingOccurrences(of: " ", with: "")
        guard normalized.contains(where: { "+-*/".contains($0) }),
              normalized.contains(where: { $0.isNumber }) else { return nil }
        let chars = Array(normalized)
        var pos = 0
        func parseExpr() -> Double? {
            guard var val = parseTerm() else { return nil }
            while pos < chars.count, chars[pos] == "+" || chars[pos] == "-" {
                let op = chars[pos]; pos += 1
                guard let rhs = parseTerm() else { return nil }
                val = op == "+" ? val + rhs : val - rhs
            }
            return val
        }
        func parseTerm() -> Double? {
            guard var val = parseFactor() else { return nil }
            while pos < chars.count, chars[pos] == "*" || chars[pos] == "/" {
                let op = chars[pos]; pos += 1
                guard let rhs = parseFactor() else { return nil }
                if op == "/" {
                    guard abs(rhs) > 1e-12 else { return nil }
                    val /= rhs
                } else {
                    val *= rhs
                }
            }
            return val
        }
        func parseFactor() -> Double? {
            guard pos < chars.count else { return nil }
            if chars[pos] == "-" { pos += 1; return parseFactor().map { -$0 } }
            if chars[pos] == "+" { pos += 1; return parseFactor() }
            if chars[pos] == "(" {
                pos += 1
                guard let v = parseExpr(), pos < chars.count, chars[pos] == ")" else { return nil }
                pos += 1
                return v
            }
            let start = pos
            var hasDot = false
            while pos < chars.count, chars[pos].isNumber || (chars[pos] == "." && !hasDot) {
                if chars[pos] == "." { hasDot = true }
                pos += 1
            }
            guard pos > start else { return nil }
            return Double(String(chars[start..<pos]))
        }
        guard let value = parseExpr(), pos == chars.count, value.isFinite, abs(value) < 1e12 else { return nil }
        let rounded = (value * 10000).rounded() / 10000
        if rounded == rounded.rounded(), abs(rounded) < 1e12 {
            return String(Int64(rounded))
        }
        var s = String(format: "%.4f", rounded)
        while s.hasSuffix("0") { s.removeLast() }
        if s.hasSuffix(".") { s.removeLast() }
        return s
    }

    private func space(mathResult: String? = nil) {
        if let mathAns = mathResult {
            forgetLastWord()
            lastHostWriteTime = CACurrentMediaTime()
            host.insertText(mathAns)
            lastCommittedContext = String((lastCommittedContext + mathAns).suffix(8))
            engine.setContext(lastCommittedContext)
            reconfigure()
            return
        }
        var committedEnglishWord: String?
        if !chinese, !enPureLettersOn, !enTaps.isEmpty {
            if let expansion = supplementaryShortcuts[enTyped.lowercased()], !expansion.isEmpty,
               (host.documentContextBeforeInput ?? "").hasSuffix(enTyped) {
                lastHostWriteTime = CACurrentMediaTime()
                for _ in enTyped { host.deleteBackward() }
                host.insertText(expansion)
                endEnglishWord()
            } else {
                committedEnglishWord = enCorrection ?? enTyped
                applyEnglishAutocorrection()
                endEnglishWord()
            }
        }
        if !taps.isEmpty {
            if let c = currentResult()?.candidates.first, c.corrected, c.tapCount == taps.count, committedParts.isEmpty {
                let saved = taps
                select(0)
                if taps.isEmpty { undoable = (c.text, saved, c.syllables) }
                return
            }
            commitAll()
            return
        }
        let proxy = host
        if doubleSpacePeriodOn, !(!chinese && enPureLettersOn), lastInsertedSpace, let before = proxy.documentContextBeforeInput,
           before.hasSuffix(" "), let prev = before.dropLast().last {
            if !chinese, prev.isLetter || prev.isNumber {
                proxy.deleteBackward()
                proxy.insertText(". ")
                lastInsertedSpace = false
                updateAutoShift()
                reconfigure()
                return
            } else if chinese, Self.isCJKHanzi(prev) || prev.isLetter || prev.isNumber {
                proxy.deleteBackward()
                proxy.insertText("。")
                lastInsertedSpace = false
                reconfigure()
                return
            }
        }
        // Gate closing-bracket jump-out behind pairCloseStack so ordinary Chinese spacebar pauses do 0 XPC calls.
        if chinese, let expectedClose = pairCloseStack.last {
            pairCloseStack.removeLast()
            let closing = String(expectedClose)
            if let after = proxy.documentContextAfterInput, after.hasPrefix(closing) {
                proxy.adjustTextPosition(byCharacterOffset: closing.utf16.count)
                reconfigure()
                return
            }
            pairCloseStack.removeAll(keepingCapacity: true)
            reconfigure()
        }
        proxy.insertText(" ")
        lastCommittedContext = String((lastCommittedContext + " ").suffix(16))
        lastCommittedWord = ""
        lastInsertedSpace = true
        if !chinese {
            updateAutoShift()
            reconfigure()
            if let w = committedEnglishWord { requestEnglishPredictions(after: w) }
        }
    }

    private func delete() {
        lastInsertedSpace = false
        if !taps.isEmpty {
            beforeDelete = (taps, literalGeneration)
            // R132 九宫格: once every open key is gone, delete first un-picks the last picked syllable (its letters turn
            // back into keypad keys), then removes keys again — each step back is one press
            if taps.last?.locked == true, let seg = t9LockedSegments().last {
                unlock(seg.range)
                refresh()
                return
            }
            taps.removeLast()
            if taps.isEmpty { clearComposition() } else { refresh() }
            return
        }
        // Smart Pair Backspace: when cursor sits directly inside a freshly inserted CJK pair (e.g. 《|》, （|）, “|”),
        // one tap removes both halves cleanly. Gated on justInsertedPair so ordinary rapid Backspace does 0 XPC calls.
        if let pair = justInsertedPair {
            justInsertedPair = nil
            if chinese, enTaps.isEmpty,
               host.documentContextBeforeInput?.last == pair.open,
               host.documentContextAfterInput?.first == pair.close {
                if pairCloseStack.last == pair.close { pairCloseStack.removeLast() }
                host.adjustTextPosition(byCharacterOffset: pair.close.utf16.count)
                host.deleteBackward()
                host.deleteBackward()
                reconfigure()
                return
            }
        }
        if !enTaps.isEmpty {
            beforeEnDelete = (enTaps, enTyped)
        }
        // Kaomoji carry-over delete: pressing Backspace right after closing the Emoji/Kaomoji panel removes the whole multi-char kaomoji in one tap.
        if enTaps.isEmpty, !lastEmojiInserted.isEmpty {
            let emoji = lastEmojiInserted
            lastEmojiInserted = ""
            if host.documentContextBeforeInput?.hasSuffix(emoji) == true {
                lastHostWriteTime = CACurrentMediaTime()
                for _ in emoji { host.deleteBackward() }
                if !chinese { updateAutoShift(); reconfigure() }
                return
            }
        }
        if enTaps.isEmpty && !keyboard.isDeleteRepeating {
            if !useInlineMarkedText && !lastCommittedContext.isEmpty {
                beforeIdleDeleteChar = lastCommittedContext.removeLast()
            } else {
                beforeIdleDeleteChar = host.documentContextBeforeInput?.last
                if !lastCommittedContext.isEmpty { lastCommittedContext.removeLast() }
            }
        } else if !lastCommittedContext.isEmpty {
            lastCommittedContext.removeLast()
        }
        host.deleteBackward()
        lastCommittedWord = ""
        if !enTaps.isEmpty {
            enTaps.removeLast()
            if !enTyped.isEmpty { enTyped.removeLast() }
            if enTaps.isEmpty { endEnglishWord() } else { updateEnglishSuggestions() }
        }
        if !chinese { updateAutoShift(); reconfigure() }
    }

    private static let matchingClosingPair: [Character: Character] = [
        "《": "》", "（": "）", "【": "】", "「": "」", "『": "』", "“": "”"
    ]
    private static let closingPairs: Set<String> = ["》", "）", "】", "」", "』", "”"]

    // MARK: - English autocorrect

    /// The suggestions for the word being typed, shown in the strip: the autocorrection first (underlined, it is
    /// what space will type), then the word exactly as typed, then the other readings — written in the word's case.
    private func updateEnglishSuggestions() {
        guard !isSecureField, let english, !enTaps.isEmpty else { endEnglishWord(); return }
        let list = english.suggestions(enTaps)
        let typedLower = enTyped.lowercased()
        let fix = (KeyboardSettings.shared.autocorrect && !enTyped.contains("'") && !sessionLiteralEnglish.contains(typedLower))
            ? english.autocorrection(enTaps, suggestions: list)
            : nil
        enCorrection = fix.map { EnglishDecoder.cased($0.text, like: enTyped) }
        var texts: [String] = []
        if let c = enCorrection { texts.append(c) }
        texts.append(enTyped)
        for s in list where !s.text.isEmpty {
            let t = EnglishDecoder.cased(s.text, like: enTyped)
            if !texts.contains(t) { texts.append(t) }
        }
        enSuggestions = Array(texts.prefix(8))
        candidateBar.update(preedit: "", candidates: englishCandidates())
    }

    private func englishCandidates() -> [Candidate] {
        enSuggestions.enumerated().map { i, t in
            var c = Candidate(text: t, tapCount: 0, syllables: [], corrected: i == 0 && enCorrection != nil, score: 0)
            if c.corrected { c.fixes = [Fix(typed: enTyped, meant: t)] }
            return c
        }
    }

    /// Replace the word being typed (still in the field just before the cursor) with `text`.
    private func replaceEnglishWord(with text: String) {
        let before = host.documentContextBeforeInput ?? ""
        guard !enTyped.isEmpty, before.hasSuffix(enTyped) else { return }
        for _ in enTyped { host.deleteBackward() }
        host.insertText(text)
    }

    /// Space or a punctuation mark: put in the autocorrection, remembering it so a delete right after undoes it.
    private func applyEnglishAutocorrection() {
        guard !isSecureField, let c = enCorrection, c != enTyped else { return }
        let before = host.documentContextBeforeInput ?? ""
        guard before.hasSuffix(enTyped) else { return }
        let saved = (typed: enTyped, taps: enTaps, corrected: c)
        replaceEnglishWord(with: c)
        enUndo = saved
    }

    /// Delete right after an autocorrection (and the space or mark that applied it): the typed word comes back.
    private func undoEnglishCorrection(_ u: (typed: String, taps: [Tap], corrected: String)) -> Bool {
        let before = host.documentContextBeforeInput ?? ""
        guard !before.isEmpty, before.dropLast().hasSuffix(u.corrected) else { return false }
        host.deleteBackward()                       // the space / mark
        for _ in u.corrected { host.deleteBackward() }
        host.insertText(u.typed)
        let lower = u.typed.lowercased()
        if !lower.isEmpty {
            let count = (enUndoCountsByWord[lower] ?? 0) + 1
            enUndoCountsByWord[lower] = count
            if count >= 2 { sessionLiteralEnglish.insert(lower) }
        }
        enTaps = u.taps
        enTyped = u.typed
        enCorrection = nil
        // shown again, but this word is now left as typed
        updateEnglishSuggestions()
        enCorrection = nil
        lastInsertedSpace = false
        return true
    }

    private func endEnglishWord() {
        guard !enTaps.isEmpty || !enSuggestions.isEmpty else { return }
        enTaps = []
        enTyped = ""
        enSuggestions = []
        enCorrection = nil
        if taps.isEmpty { candidateBar.update(preedit: "", candidates: []) }
    }

    /// Held delete: the whole composition, else back over one word — two Chinese characters, or a Latin word with
    /// the spaces before it, or a run of punctuation. Removed text is buffered for `↩` recovery on finger lift.
    private func deleteWord() {
        lastInsertedSpace = false
        if !taps.isEmpty {
            let keys = taps
            let literal = literalGeneration
            let text = restorableText(keys, literal: literal)
            let clearCtx = lastCommittedContext.isEmpty ? (host.documentContextBeforeInput ?? "") : lastCommittedContext
            clearComposition()
            cleared = .chinese(taps: keys, context: clearCtx, literal: literal, text: text)
            return
        }
        endEnglishWord()
        lastCommittedWord = ""
        let before = host.documentContextBeforeInput ?? ""
        guard let last = before.last else { host.deleteBackward(); return }
        let snapshot = Array(before)
        var count = 0
        var chars = snapshot
        func isHan(_ c: Character) -> Bool { c.unicodeScalars.first.map { (0x3400...0x9FFF).contains($0.value) } ?? false }
        if isHan(last) {
            count = min(2, chars.count)
        } else {
            while let c = chars.last, c == " " { chars.removeLast(); count += 1 }
            let word: (Character) -> Bool = { $0.isLetter || $0.isNumber }
            if let c = chars.last, word(c), !isHan(c) {
                while let c = chars.last, word(c), !isHan(c) { chars.removeLast(); count += 1 }
            } else if !chars.isEmpty {
                chars.removeLast(); count += 1
            }
        }
        let actualCount = max(count, 1)
        let removed = String(snapshot.suffix(min(actualCount, snapshot.count)))
        lastHostWriteTime = CACurrentMediaTime()
        for _ in 0..<actualCount { host.deleteBackward() }
        if !lastCommittedContext.isEmpty {
            lastCommittedContext = String(lastCommittedContext.dropLast(min(actualCount, lastCommittedContext.count)))
        }
        if !removed.isEmpty, deletedWordsBuffer.count + removed.count <= 120 {
            deletedWordsBuffer = removed + deletedWordsBuffer
        }
        if candidateBar.isDeleteClutchEngaged {
            syncDeleteClutchTelemetry(progress: 1.0, engaged: true)
        }
        if !chinese { updateAutoShift(); reconfigure() }
    }

    private func syncDeleteClutchTelemetry(progress: CGFloat, engaged: Bool) {
        let sanitized = deletedWordsBuffer
            .replacingOccurrences(of: "\r\n", with: "↵")
            .replacingOccurrences(of: "\n", with: "↵")
            .replacingOccurrences(of: "\r", with: "↵")
        candidateBar.setClearProgress(
            progress,
            armed: engaged,
            dimContent: false,
            deletedText: sanitized,
            deletedCount: deletedWordsBuffer.count
        )
        updatePlainLightButton()
    }

    /// Completes an idle backspace swipe-left word-delete by removing the remainder of the word whose final
    /// character was already deleted on key-down, and buffers the full deleted word for `↩` undo.
    private func deleteIdleSwipeWord(landingDeleted: Character?) {
        lastInsertedSpace = false
        endEnglishWord()
        lastCommittedWord = ""
        guard let firstRemoved = landingDeleted else {
            deleteWord()
            return
        }
        func isHan(_ c: Character) -> Bool { c.unicodeScalars.first.map { (0x3400...0x9FFF).contains($0.value) } ?? false }
        let isLatin: (Character) -> Bool = { ($0.isLetter || $0.isNumber) && !isHan($0) }
        let before = host.documentContextBeforeInput ?? ""
        let snapshot = Array(before)
        var extraCount = 0
        if isHan(firstRemoved) {
            if let prev = snapshot.last, isHan(prev) { extraCount = 1 }
        } else if isLatin(firstRemoved) {
            var chars = snapshot
            while let c = chars.last, isLatin(c) { chars.removeLast(); extraCount += 1 }
        } else if firstRemoved == " " {
            var chars = snapshot
            while let c = chars.last, c == " " { chars.removeLast(); extraCount += 1 }
            if let c = chars.last, isLatin(c) {
                while let c = chars.last, isLatin(c) { chars.removeLast(); extraCount += 1 }
            } else if let c = chars.last, isHan(c) {
                extraCount += min(2, chars.count)
            } else if !chars.isEmpty {
                extraCount += 1
            }
        }
        let extraRemoved = extraCount > 0 ? String(snapshot.suffix(min(extraCount, snapshot.count))) : ""
        if extraCount > 0 {
            lastHostWriteTime = CACurrentMediaTime()
            for _ in 0..<extraCount { host.deleteBackward() }
        }
        let totalRemoved = extraRemoved + String(firstRemoved)
        if !totalRemoved.isEmpty, deletedWordsBuffer.count + totalRemoved.count <= 120 {
            deletedWordsBuffer = totalRemoved + deletedWordsBuffer
        }
        if !chinese { updateAutoShift(); reconfigure() }
    }

    /// Promotes any words removed by a held-delete clutch gesture into the `↩` undo chip once the finger lifts.
    private func finalizeDeleteRepeatUndo() {
        guard !deletedWordsBuffer.isEmpty else { return }
        let text = deletedWordsBuffer
        deletedWordsBuffer = ""
        guard taps.isEmpty, enTaps.isEmpty else { return }
        cleared = .deletedText(text)
    }

    private func shiftTapped() {
        let now = Date()
        let withinDoubleTap = now.timeIntervalSince(lastShiftTap) < 0.35
        if capsLock {
            capsLock = false
            shifted = false
            lastShiftTap = .distantPast
        } else if withinDoubleTap {
            // Match native iOS: double-tapping Shift locks Caps Lock even when starting from auto-capitalization.
            capsLock = true
            shifted = true
            lastShiftTap = .distantPast
        } else {
            shifted.toggle()
            lastShiftTap = now
        }
        reconfigure()
    }

    private func updateAutoShift() {
        guard !capsLock else { return }
        if isSecureField || enPureLettersOn {
            shifted = false
            return
        }
        let type: UITextAutocapitalizationType = (Self.inExtension && hostOverride == nil)
            ? cachedAutoCapType
            : (host.autocapitalizationType ?? .sentences)
        switch type {
        case .allCharacters:
            shifted = true
        case .none:
            shifted = false
        case .words:
            guard enAutoCapOn else { shifted = false; return }
            let before = host.documentContextBeforeInput ?? ""
            shifted = before.isEmpty || before.last?.isWhitespace == true || before.last?.isNewline == true
        case .sentences:
            guard enAutoCapOn else { shifted = false; return }
            shifted = Self.shouldAutoCapitalizeSentence(before: host.documentContextBeforeInput ?? "")
        @unknown default:
            shifted = false
        }
    }

    private static func shouldAutoCapitalizeSentence(before: String) -> Bool {
        let trimmed = before.trimmingCharacters(in: .whitespaces)
        if trimmed.isEmpty { return true }
        guard let last = trimmed.last else { return true }
        if last == "\n" || last == "\r" { return true }
        let hasTrailingSpace = before.last == " " || before.last == "\t"
        if [".", "!", "?", "。", "！", "？"].contains(last) {
            return hasTrailingSpace || last == "。" || last == "！" || last == "？"
        }
        return false
    }

    // MARK: - Composition

    /// The keys changed: their letters go into the field at once (marked text, underlined); the engine decodes in the
    /// background and the candidates are shown when they arrive — unless more keys came in meanwhile.
    private func refresh(literal: Bool = false) {
        generation += 1
        let rawKeys = String(taps.map { $0.key })
        let effectiveLiteral = literal || (!rawKeys.isEmpty && sessionLiteralKeys.contains(rawKeys))
        literalGeneration = effectiveLiteral
        let gen = generation
        let asked = CACurrentMediaTime()
        if !taps.contains(where: { $0.group }) { setMarked(rawKeys) }
        else if !engine.isLoaded {
            // 九宫格 before any pinyin has been read (engine still loading, or it failed): the digits, so a key
            // press is never invisible; the pinyin replaces them as soon as it is known
            setMarked(rawKeys)
        }
        reconfigure()
        engine.decode(taps, literal: effectiveLiteral, hasCommittedParts: !committedParts.isEmpty, generation: gen) { [weak self] out in
            guard let self, gen == self.generation, let out else { return }
            let ms = (CACurrentMediaTime() - asked) * 1000
            self.candTotal += ms; self.candCount += 1; self.candMax = max(self.candMax, ms)
            self.show(out, generation: gen)
        }
    }

    private func setMarked(_ marked: String) {
        lastMarkedTime = CACurrentMediaTime()
        candidateBar.setPreedit(marked)
        syncTopPreeditHeaderLayoutIfNeeded()
        if !useInlineMarkedText {
            markedString = marked
            return
        }
        lastHostWriteTime = lastMarkedTime
        host.setMarkedText(marked, selectedRange: NSRange(location: (marked as NSString).length, length: 0))
        hasMarkedText = true
        markedString = marked
        markedHistory.append(marked)
        if markedHistory.count > 12 { markedHistory.removeFirst() }
    }

    private func show(_ out: EngineHost.Output, generation gen: Int) {
        guard !taps.isEmpty else { return }
        let r = out.result
        result = r
        resultGeneration = gen
        // 九宫格 keys have no single letter: show compact pinyin; QWERTY always shows the exact raw keys typed.
        let isT9 = taps.contains(where: { $0.group })
        let displayPreedit: String
        if isT9 {
            let py = r.preedit.trimmingCharacters(in: .whitespaces)
            if !hasMarkedText || py != markedString { setMarked(py) }
            displayPreedit = py
        } else {
            displayPreedit = String(taps.map { $0.key })
        }
        candidateBar.update(preedit: displayPreedit, candidates: r.candidates)
        if let g = gridIfLoaded, !g.isHidden {
            g.setCompositionContext(committed: committedParts.map(\.text).joined(), remaining: displayPreedit, isT9: isT9)
            g.show(r.candidates, preserveFilter: true)
        }
        updateSyllablePicker(out.choices, preedit: displayPreedit)
        if let p = pendingSelect, gen == generation {
            pendingSelect = nil
            let s = p.index < r.candidates.count ? r.candidates[p.index] : p.shown
            select(p.index, shown: s)
        }
        onCandidatesUpdated?()
    }

    /// The candidates for exactly the keys typed now (a commit needs them): the last ones received when they are
    /// current, else decoded at once — this waits only for a decode already under way.
    private func currentResult() -> Decoder.Result? {
        if resultGeneration == generation, let r = result { return r }
        let startGen = generation
        guard !taps.isEmpty, let out = engine.decodeWithTimeout(taps, literal: literalGeneration, hasCommittedParts: !committedParts.isEmpty, generation: startGen, timeout: Bundle.main.bundlePath.hasSuffix(".appex") ? 0.18 : 0.5) else { return nil }
        show(out, generation: startGen)
        guard generation == startGen else { return nil }
        return out.result
    }

    /// `shown`: the candidate the user saw and tapped; if the keys changed since it was shown, the same word is
    /// looked up in the current candidates (an index into a list that has changed would pick something else).
    private func select(_ index: Int, shown: Candidate? = nil) {
        // 点击路径：candidateTapped 已保证 result 是用户看到的那一代（未就绪时排队到 show() 再进来）。
        // 这里只读缓存，绝不同步解码 —— queue.sync 会卡主线程、吞掉这次触摸。
        guard let r = result else { return }
        var i = index
        if index > 0, let shown, i >= r.candidates.count || r.candidates[i].text != shown.text || r.candidates[i].tapCount != shown.tapCount {
            guard let j = r.candidates.firstIndex(where: { $0.text == shown.text && $0.tapCount == shown.tapCount }) else { if i < r.candidates.count { select(i) }; return }
            i = j
        }
        guard i < r.candidates.count else { return }
        let c = r.candidates[i]
        guard c.tapCount > 0, c.tapCount <= taps.count else { return }
        let usedTaps = Array(taps.prefix(min(c.tapCount, taps.count)))
        insertCommitted(c.text)
        // Learn: the word itself and where this user's finger actually lands.
        if !isSecureField, !c.syllables.isEmpty {
            engine.learn(syllables: c.syllables, text: c.text)
            if committedParts.isEmpty, !lastCommittedWord.isEmpty { engine.learnBigram(prev: lastCommittedWord, next: c.text) }
            lastCommittedWord = c.text
            committedParts.append((c.text, c.syllables))
            committedPartTaps.append(usedTaps)
            // touch habits only from a reading that uses every key once (one with a key left out would pair the
            // taps after it with the wrong keys)
            if c.intendedKeys.count == c.tapCount {
                for (tap, key) in zip(taps.prefix(c.tapCount), c.intendedKeys) { spatial.observe(tap: tap, intended: key) }
            }
            // the touch habits are written out every so often too (iOS may end the keyboard without notice)
            commitsSinceSave += 1
            if commitsSinceSave >= 30 {
                commitsSinceSave = 0
                let offset = (spatial.offsetX, spatial.offsetY)
                let keyOffsets = spatial.keyOffsetsList
                DispatchQueue.global(qos: .utility).async {
                    KeyboardSettings.shared.touchOffset = offset
                    KeyboardSettings.shared.keyOffsets = keyOffsets
                }
            }
        } else {
            if !isSecureField, c.isEnglish { engine.learnEnglish(c.text) }
            lastCommittedWord = ""
        }
        taps.removeFirst(min(c.tapCount, taps.count))
        if !taps.isEmpty { engine.setContext(committedParts.map { $0.text }.joined().isEmpty ? c.text : committedParts.map { $0.text }.joined()) }
        if taps.isEmpty {
            let full = committedParts.map { $0.text }.joined()
            let committedText = full.isEmpty ? c.text : full
            let sleepy = ["困", "睡", "晚安", "累", "哈欠", "熬夜"].contains { full.contains($0) || c.text.contains($0) }
            let happy = c.text.count >= 4 || committedParts.count >= 2 || ["哈哈", "嘿嘿", "开心", "太好", "爱你", "恭喜", "谢谢", "棒", "可爱", "女儿", "宝宝"].contains { full.contains($0) || c.text.contains($0) }
            if !isSecureField { engine.learn(parts: committedParts) }
            if !Theme.plain {
                yawnGeneration &+= 1
                let gen = yawnGeneration
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.32) { [weak self] in
                    guard let self, self.view.window != nil, self.yawnGeneration == gen, self.taps.isEmpty else { return }
                    if sleepy {
                        self.candidateBar.mosto.demoYawn()
                        self.candidateBar.mosto.hop()
                        DispatchQueue.main.asyncAfter(deadline: .now() + 3.0) { [weak self] in
                            guard let self, self.view.window != nil, self.yawnGeneration == gen, !self.candidateBar.mosto.isHidden else { return }
                            self.candidateBar.mosto.setNight(self.isNight)
                        }
                    } else if happy {
                        self.candidateBar.mosto.hop()
                    }
                }
            }
            clearComposition()
            requestPredictions(after: committedText)
        } else {
            refresh()
        }
    }

    /// Delete right after an auto-corrected commit: take the word back out, put the typed keys back into the
    /// composition and show them uncorrected, so the next space types what was actually pressed.
    private func undoCorrection(_ u: (text: String, taps: [Tap], syllables: [UInt16])) -> Bool {
        guard taps.isEmpty, (host.documentContextBeforeInput ?? "").hasSuffix(u.text) else { return false }
        for _ in u.text { host.deleteBackward() }
        lastCommittedWord = ""
        if !isSecureField, !u.syllables.isEmpty { engine.unlearn(syllables: u.syllables, text: u.text) }
        let rawKeys = String(u.taps.map { $0.key })
        if !rawKeys.isEmpty {
            let count = (undoCountsByKeys[rawKeys] ?? 0) + 1
            undoCountsByKeys[rawKeys] = count
            if count >= 2 { sessionLiteralKeys.insert(rawKeys) }
        }
        taps = u.taps
        refresh(literal: true)
        return true
    }

    /// Long press on a candidate this user taught the keyboard: offer to remove it from what was learned.
    /// Words from the built-in lexicon cannot be removed, so nothing is offered for them.
    private func offerForget(_ i: Int) {
        guard let r = result, i < r.candidates.count else { return }
        let c = r.candidates[i]
        guard !c.syllables.isEmpty else { return }
        let gen = generation
        engine.knows(syllables: c.syllables, text: c.text) { [weak self] known in
                                                           guard let self, known, self.generation == gen else { return }
                                                            self.candidateBar.offerForget(c.text) { [weak self] in
            self?.engine.forget(syllables: c.syllables, text: c.text)
            if self?.taps.isEmpty == false { self?.refresh() }
        }
                                                           }
    }

    private func commitAll() {
        var guardCount = 0
        while !taps.isEmpty && guardCount < 32 {
            guardCount += 1
            if let c = currentResult()?.candidates.first, c.tapCount > 0, c.tapCount <= taps.count, !c.syllables.isEmpty || c.isEnglish {
                select(0)
            } else {
                commitRaw()
            }
        }
        if !taps.isEmpty { commitRaw() }   // a very long run: whatever is left goes in as typed, never lost
    }

    /// 九宫格: show the horizontal syllable strip above the candidate bar while keypad keys are being composed
    /// (fits inside the locked 258pt / 198pt height; left punctuation column ， 。 ？ stays permanently visible).
    private func updateSyllablePicker(_ choices: (start: Int, choices: [(text: String, keys: [Character], whole: Bool)]), preedit: String = "") {
        keyboard.setSideColumnHidden(false)
        let wasHidden = syllablePicker.isHidden
        guard reservesT9PinyinBar, taps.contains(where: { $0.group }) else {
            syllablePicker.isHidden = true
            if !wasHidden {
                UIView.performWithoutAnimation { self.view.setNeedsLayout(); self.view.layoutIfNeeded() }
            }
            return
        }
        syllableChoices = choices
        // R132: the picked syllables stay on the strip (and keep it up once every key is picked) until the word goes in
        let locked = t9LockedSegments().map { $0.text }
        guard !syllableChoices.choices.isEmpty || !locked.isEmpty else {
            syllablePicker.isHidden = true
            if !wasHidden {
                UIView.performWithoutAnimation { self.view.setNeedsLayout(); self.view.layoutIfNeeded() }
            }
            return
        }
        syllablePicker.show(syllableChoices.choices.map { $0.text }, locked: locked, preedit: preedit)
        syllablePicker.isHidden = false
        if wasHidden || syllablePicker.bounds.height < 1 {
            UIView.performWithoutAnimation { self.view.setNeedsLayout(); self.view.layoutIfNeeded() }
        }
    }

    /// The keypad keys of the chosen syllable become its exact letters; the rest decodes around them.
    /// R132: the picked keys stay keypad taps (`Tap.locked`), so the input keeps reading as 九宫格 全拼 whatever the
    /// full keyboard's scheme, the picked syllable is a boundary the decoder keeps, and it can be un-picked again.
    func pickSyllable(_ i: Int) {
        let (start, choices) = syllableChoices
        guard i < choices.count, start + choices[i].keys.count <= taps.count,
              taps[start..<(start + choices[i].keys.count)].allSatisfy({ $0.group && !$0.locked }) else { return }
        feel(.candidate)
        let keys = choices[i].keys
        let picked = keys.enumerated().map { k, ch in Tap.locked(ch, end: choices[i].whole && k == keys.count - 1) }
        taps.replaceSubrange(start..<(start + keys.count), with: picked)
        refresh()
    }

    /// Tapping a picked syllable on the strip: it and every syllable picked after it go back to keypad keys.
    func unlockSyllable(_ index: Int) {
        let segs = t9LockedSegments()
        guard index >= 0, index < segs.count else { return }
        feel(.candidate)
        unlock(segs[index].range.lowerBound..<segs[segs.count - 1].range.upperBound)
        refresh()
    }

    private func unlock(_ range: Range<Int>) {
        for j in range where j < taps.count && taps[j].locked { taps[j] = Tap.t9(Tap.t9Digit(taps[j].key)) }
    }

    /// The picked syllables at the front of the composition: runs of locked keys, each closed by its last letter
    /// (a single picked letter joins the syllable it starts); separators between them are skipped.
    private func t9LockedSegments() -> [(text: String, range: Range<Int>)] {
        var segs: [(text: String, range: Range<Int>)] = []
        var runStart: Int?
        var text = ""
        var end = 0
        for (i, t) in taps.enumerated() {
            if t.locked {
                if runStart == nil { runStart = i; text = "" }
                text.append(t.key)
                end = i + 1
                if t.lockEnd { segs.append((text, runStart!..<end)); runStart = nil }
            } else if t.key == "'" {
                continue
            } else {
                break
            }
        }
        if let r = runStart { segs.append((text, r..<end)) }
        return segs
    }

    private static func isCJKHanzi(_ ch: Character) -> Bool {
        ch.unicodeScalars.contains { s in
            (0x4E00...0x9FFF).contains(s.value) || (0x3400...0x4DBF).contains(s.value)
        }
    }

    /// Insert committed text; it replaces the marked pinyin when there is one.
    private func insertCommitted(_ text: String) {
        var finalText = text
        if panguSpacingOn, !isSecureField, let first = text.first {
            let rawBefore = host.documentContextBeforeInput ?? ""
            let baseBefore: Substring
            if hasMarkedText, !markedString.isEmpty, rawBefore.hasSuffix(markedString) {
                baseBefore = rawBefore.dropLast(markedString.count)
            } else {
                baseBefore = Substring(rawBefore)
            }
            if let prev = baseBefore.last {
                let firstIsASCII = first.isASCII && (first.isLetter || first.isNumber)
                let prevIsASCII = prev.isASCII && (prev.isLetter || prev.isNumber)
                if (Self.isCJKHanzi(prev) && firstIsASCII) || (prevIsASCII && Self.isCJKHanzi(first)) {
                    finalText = " " + text
                }
            }
        }
        lastHostWriteTime = CACurrentMediaTime()
        host.insertText(finalText)
        lastCommittedContext = String((lastCommittedContext + text).suffix(8))
        hasMarkedText = false
        markedString = ""
    }

    private func commitRaw() {
        // 九宫格 keys are digits: what "the letters" means there is the pinyin read from them
        // (with no engine — it failed to load — the keys themselves, so nothing typed is ever lost)
        let raw = taps.contains(where: { $0.group })
            ? (currentResult()?.preedit ?? String(taps.map { $0.key })).replacingOccurrences(of: " ", with: "")
            : String(taps.map { $0.key })
        insertCommitted(raw)
        lastCommittedWord = ""
        clearComposition()
    }

    /// What the ↩ chip says for cleared keys: the letters as typed, or on the 九宫格 the pinyin read from them (as
    /// return would type it).
    private func restorableText(_ keys: [Tap], literal: Bool) -> String {
        // the keypad's keys spell their pinyin only once the engine is there (no waiting on it here)
        if keys.contains(where: { $0.group }), engine.isLoaded, let py = engine.decodeWithTimeout(keys, literal: literal, timeout: Bundle.main.bundlePath.hasSuffix(".appex") ? 0.08 : 0.5)?.result.preedit {
            return py.replacingOccurrences(of: " ", with: "")
        }
        return String(keys.map { $0.key })
    }

    /// Longer than `limit` characters: the middle gives way to an ellipsis (the start and the end stay readable).
    static func abbreviated(_ s: String, to limit: Int) -> String {
        guard s.count > limit else { return s }
        return String(s.prefix(limit / 2)) + "…" + String(s.suffix(limit - limit / 2 - 1))
    }

    /// The ↩ chip after a clear or held word-delete: restores the cleared keys, English word, or deleted words.
    private func restoreCleared() {
        guard let c = cleared else { return }
        candidateBar.dismissForget()
        clearPredictions()
        undoable = nil
        enUndo = nil
        beforeDelete = nil
        beforeEnDelete = nil
        beforeIdleDeleteChar = nil
        deletedWordsBuffer = ""
        cleared = nil
        lastInsertedSpace = false
        switch c {
        case .chinese(let keys, let ctx, let literal, _):
            taps = keys
            engine.setContext(ctx)
            refresh(literal: literal)
        case .english(let wordTaps, let typed):
            lastHostWriteTime = CACurrentMediaTime()
            host.insertText(typed)
            enTaps = wordTaps
            enTyped = typed
            updateEnglishSuggestions()
            reconfigure()
        case .deletedText(let text):
            lastHostWriteTime = CACurrentMediaTime()
            host.insertText(text)
            lastCommittedContext = String((lastCommittedContext + text).suffix(8))
            if !chinese { updateAutoShift(); reconfigure() }
        }
        afterLastKey = contextSnapshot()
    }

    /// Drop whatever is being composed without offering it back (the app's 上手 page starting a lesson afresh).
    func discardComposition() {
        candidateBar.dismissForget()
        clearPredictions()
        undoable = nil
        enUndo = nil
        cleared = nil
        beforeDelete = nil
        beforeEnDelete = nil
        beforeIdleDeleteChar = nil
        deletedWordsBuffer = ""
        pairCloseStack.removeAll(keepingCapacity: true)
        justInsertedPair = nil
        endEnglishWord()
        if !taps.isEmpty { clearComposition() } else { reconfigure() }
        afterLastKey = contextSnapshot()
    }

    private func clearComposition(touchHost: Bool = true, discardMarked: Bool = true) {
        markedHistory.removeAll()
        if hasMarkedText {
            if touchHost {
                lastHostWriteTime = CACurrentMediaTime()
                // insertText("") already replaces & unmarks the marked range in both UIKit and WebKit;
                // avoid a redundant unmarkText() that fires a second compositionend and shifts contenteditable cursors.
                if discardMarked { host.insertText("") } else { host.unmarkText() }
            }
            hasMarkedText = false
            markedString = ""
        }
        taps.removeAll()
        generation += 1          // a decode still under way for these keys is dropped when it comes back
        pendingSelect = nil
        let wasSyllableShown = !syllablePicker.isHidden
        syllablePicker.isHidden = true
        keyboard.setSideColumnHidden(false)
        result = nil
        committedParts.removeAll()
        committedPartTaps.removeAll()
        gridIfLoaded?.setCompositionContext(committed: "", remaining: "")
        candidateBar.update(preedit: "", candidates: [])
        showGrid(false)
        syncTopPreeditHeaderLayoutIfNeeded()
        if wasSyllableShown {
            UIView.performWithoutAnimation { self.view.setNeedsLayout(); self.view.layoutIfNeeded() }
        }
        reconfigure()
        onCandidatesUpdated?()
    }

    // MARK: - Candidates

    func candidateTapped(_ i: Int) {
        lastEmojiInserted = ""
        if taps.isEmpty, enTaps.isEmpty, i < predictions.count {
            // a next-word suggestion (or math result) goes straight in; follow-up predictions only for language words
            let text = predictions[i]
            let wasMath = showingMathPrediction
            let wasEnglish = showingEnglishPrediction
            clearPredictions()
            forgetLastWord()
            lastHostWriteTime = CACurrentMediaTime()
            if wasEnglish {
                let inserted = (shifted || capsLock) ? (text.prefix(1).uppercased() + text.dropFirst()) : text
                host.insertText(inserted + " ")
                lastInsertedSpace = true
                if shifted && !capsLock { shifted = false }
                updateAutoShift()
                reconfigure()
                requestEnglishPredictions(after: text)
                afterLastKey = contextSnapshot()
            } else {
                host.insertText(text)
                lastCommittedContext = String((lastCommittedContext + text).suffix(8))
                engine.setContext(lastCommittedContext)
                if !wasMath { requestPredictions(after: lastCommittedContext) }
            }
            return
        }
        if taps.isEmpty, !enTaps.isEmpty, i < enSuggestions.count {
            // an English suggestion replaces the word being typed, followed by a space
            let chosen = enSuggestions[i]
            replaceEnglishWord(with: chosen)
            host.insertText(" ")
            lastInsertedSpace = true
            endEnglishWord()
            updateAutoShift(); reconfigure()
            requestEnglishPredictions(after: chosen)
            afterLastKey = contextSnapshot()
            return
        }
        // the word the user saw: the strip shows `result`
        let shown = result.flatMap { i < $0.candidates.count ? $0.candidates[i] : nil }
        if resultGeneration != generation || result == nil {
            // 解码还在飞：绝不在这里同步等引擎（queue.sync 会卡主线程、吞掉这次触摸）。
            // 存下这一次点击，等 show() 把这一代的候选显示出来后立刻执行。
            let wasNil = pendingSelect == nil
            pendingSelect = (i, shown ?? Candidate(text: "", tapCount: 0, syllables: [], corrected: false, score: 0))
            if wasNil {
                let targetGen = generation
                let fallbackDelay: TimeInterval = Bundle.main.bundlePath.hasSuffix(".appex") ? 0.45 : 1.5
                DispatchQueue.main.asyncAfter(deadline: .now() + fallbackDelay) { [weak self] in
                    guard let self, self.generation == targetGen, let p = self.pendingSelect else { return }
                    self.pendingSelect = nil
                    if let r = self.result, !r.candidates.isEmpty {
                        let s = p.index < r.candidates.count ? r.candidates[p.index] : p.shown
                        self.select(p.index, shown: s)
                    } else if !self.taps.isEmpty {
                        self.commitRaw()
                    }
                }
            }
            return
        }
        select(i, shown: shown)
    }

    // MARK: - 联想

    private var lastEnglishPredictedWord = ""

    private static let enNextWords: [String: [String]] = [
        // Pronouns & subjects
        "i": ["am", "will", "have", "think", "can", "was", "need", "just"],
        "you": ["are", "can", "have", "know", "want", "need", "should"],
        "he": ["is", "was", "will", "has", "said", "can", "just"],
        "she": ["is", "was", "will", "has", "said", "can", "just"],
        "we": ["are", "can", "will", "have", "need", "should", "just"],
        "they": ["are", "were", "have", "will", "can", "said"],
        "it": ["is", "was", "will", "works", "looks", "sounds", "seems"],
        "this": ["is", "was", "will", "one", "week", "morning", "time"],
        "that": ["is", "was", "would", "sounds", "looks", "makes", "works"],
        "these": ["are", "were", "days", "two", "items"],
        "those": ["are", "were", "days", "two", "people"],
        "there": ["is", "are", "was", "were", "will"],
        "here": ["is", "are", "we", "you", "now"],
        // Contractions
        "i'm": ["on", "in", "not", "good", "ready", "sorry", "going", "here"],
        "i've": ["been", "got", "already", "never", "just", "sent"],
        "i'll": ["be", "send", "check", "let", "call", "do", "see"],
        "i'd": ["like", "love", "prefer", "rather", "be"],
        "you're": ["welcome", "right", "the", "so", "very", "all"],
        "you've": ["got", "been", "already", "never"],
        "you'll": ["be", "get", "see", "need", "find"],
        "we're": ["going", "on", "ready", "all", "still", "good"],
        "we've": ["got", "been", "already", "just"],
        "we'll": ["be", "see", "do", "check", "let"],
        "they're": ["not", "going", "all", "here", "coming"],
        "it's": ["a", "not", "going", "been", "ok", "fine", "great"],
        "that's": ["a", "great", "good", "true", "fine", "why", "what"],
        "what's": ["up", "the", "going", "new", "your"],
        "there's": ["a", "no", "nothing", "something"],
        "don't": ["know", "worry", "think", "forget", "have", "mind"],
        "doesn't": ["matter", "work", "make", "seem", "have"],
        "didn't": ["know", "get", "see", "have", "mean"],
        "can't": ["wait", "believe", "make", "find", "do", "see"],
        "won't": ["be", "have", "work", "take", "happen"],
        "isn't": ["it", "that", "this", "there", "working"],
        "aren't": ["you", "we", "they", "there"],
        "haven't": ["seen", "heard", "had", "been", "tried"],
        "wouldn't": ["be", "mind", "want", "recommend"],
        "couldn't": ["be", "find", "get", "make"],
        "shouldn't": ["be", "have", "take", "worry"],
        "let's": ["go", "do", "see", "meet", "check", "talk", "get"],
        // Greetings & polite expressions
        "hi": ["there", "everyone", "all", "team"],
        "hello": ["there", "everyone", "world", "team"],
        "hey": ["there", "everyone", "guys", "how"],
        "good": ["morning", "afternoon", "evening", "night", "idea", "luck", "point"],
        "morning": ["everyone", "all", "team", "how"],
        "great": ["idea", "work", "job", "news", "thanks", "point"],
        "awesome": ["thanks", "work", "job", "news"],
        "nice": ["to", "work", "job", "one", "meeting"],
        "happy": ["to", "birthday", "new", "friday", "weekend"],
        "glad": ["to", "you", "we", "it"],
        "sorry": ["for", "about", "to", "i", "missed"],
        "please": ["let", "check", "send", "share", "confirm", "find", "see"],
        "thank": ["you", "you!", "you,"],
        "thanks": ["for", "so", "a", "again", "everyone", "all"],
        "welcome": ["to", "back", "home", "anytime"],
        "sure": ["thing", "i", "we", "no", "that"],
        "no": ["problem", "worries", "way", "rush", "need"],
        "ok": ["sounds", "great", "got", "thanks", "will"],
        "okay": ["sounds", "great", "got", "thanks", "will"],
        "yes": ["please", "i", "that", "sure", "we"],
        // Questions & connectors
        "what": ["is", "are", "do", "about", "time", "a"],
        "how": ["are", "about", "much", "many", "long", "is", "do"],
        "when": ["is", "are", "do", "can", "will", "you"],
        "where": ["is", "are", "do", "can", "we"],
        "why": ["is", "are", "do", "not", "did"],
        "who": ["is", "are", "will", "can", "was"],
        "which": ["one", "is", "way", "version"],
        "if": ["you", "we", "it", "there", "possible", "needed"],
        "and": ["i", "we", "the", "then", "also", "please"],
        "but": ["i", "it", "we", "not", "still", "also"],
        "or": ["we", "you", "not", "maybe", "later"],
        "because": ["of", "it", "i", "we", "the"],
        "so": ["much", "good", "far", "sorry", "we", "i"],
        // Auxiliaries & modals
        "can": ["you", "we", "i", "be", "do", "help"],
        "could": ["you", "we", "be", "have", "please"],
        "would": ["you", "be", "like", "love", "appreciate"],
        "should": ["be", "we", "i", "have", "work"],
        "will": ["be", "do", "have", "check", "send", "let"],
        "do": ["you", "not", "it", "this", "we"],
        "does": ["it", "this", "that", "anyone"],
        "did": ["you", "we", "it", "not"],
        "are": ["you", "we", "they", "there", "all", "still"],
        "is": ["it", "this", "that", "the", "a", "not", "ready"],
        "am": ["on", "in", "not", "good", "ready", "working"],
        "was": ["a", "the", "not", "just", "very"],
        "were": ["you", "we", "they", "not", "just"],
        "be": ["there", "back", "able", "sure", "great", "good"],
        "been": ["a", "very", "busy", "working", "great"],
        "have": ["a", "to", "the", "been", "any", "you"],
        "has": ["been", "a", "the", "to"],
        "had": ["a", "to", "the", "been"],
        // Prepositions & articles
        "the": ["same", "best", "new", "next", "first", "last", "only"],
        "in": ["the", "a", "this", "my", "time", "touch", "case"],
        "on": ["the", "my", "it", "this", "time", "your", "our"],
        "at": ["the", "all", "least", "home", "work", "this"],
        "of": ["the", "course", "my", "this", "us", "them"],
        "for": ["the", "you", "me", "now", "sure", "your", "all"],
        "to": ["be", "do", "go", "see", "get", "the", "you", "me"],
        "with": ["you", "me", "the", "this", "us", "my"],
        "from": ["the", "my", "here", "now", "you"],
        "about": ["the", "it", "this", "that", "to", "you"],
        "by": ["the", "now", "tomorrow", "today", "email"],
        "after": ["the", "work", "lunch", "dinner", "that"],
        "before": ["the", "we", "you", "lunch", "friday"],
        "as": ["well", "soon", "always", "usual", "a"],
        "out": ["of", "the", "for", "there", "now"],
        "up": ["to", "for", "with", "the", "now"],
        // Common verbs & daily work/life
        "see": ["you", "the", "if", "what", "below", "attached"],
        "talk": ["to", "soon", "later", "about", "tomorrow"],
        "call": ["you", "me", "back", "later", "tomorrow"],
        "send": ["me", "you", "the", "it", "over", "back"],
        "check": ["the", "out", "it", "this", "with", "again"],
        "need": ["to", "a", "the", "more", "some", "help"],
        "want": ["to", "a", "the", "more", "some"],
        "like": ["to", "a", "the", "this", "that", "it"],
        "love": ["to", "it", "this", "that", "the"],
        "know": ["if", "what", "how", "when", "where", "that"],
        "think": ["it", "we", "so", "that", "this", "about"],
        "hope": ["you", "this", "it", "we", "so"],
        "make": ["sure", "it", "a", "the", "sense"],
        "take": ["care", "a", "the", "it", "your"],
        "get": ["back", "it", "the", "a", "some", "ready"],
        "got": ["it", "a", "the", "your", "back"],
        "go": ["to", "ahead", "home", "out", "back"],
        "going": ["to", "home", "out", "well", "on"],
        "come": ["back", "over", "to", "in", "with"],
        "coming": ["over", "back", "soon", "home", "in"],
        "keep": ["in", "me", "it", "up", "the"],
        "let": ["me", "us", "you", "know", "it"],
        "give": ["me", "you", "it", "a", "the"],
        "help": ["you", "me", "with", "us", "out"],
        "try": ["to", "again", "it", "this", "the"],
        "wait": ["a", "for", "until", "to"],
        "looks": ["good", "great", "like", "nice"],
        "sounds": ["good", "great", "like", "awesome", "fair"],
        "seems": ["like", "to", "good", "fine"],
        "looking": ["forward", "for", "at", "good"],
        "forward": ["to"],
        "just": ["a", "in", "let", "wanted", "finished", "got", "sent"],
        "very": ["good", "much", "nice", "well", "happy"],
        "really": ["good", "appreciate", "nice", "like", "great"],
        "all": ["good", "set", "the", "right", "done", "best"],
        "not": ["sure", "yet", "a", "at", "now", "bad"],
        "never": ["mind", "been", "had", "seen"],
        "still": ["working", "waiting", "here", "need", "have"],
        "already": ["done", "sent", "have", "got", "did"],
        "almost": ["done", "there", "ready", "finished"],
        "maybe": ["we", "later", "tomorrow", "next"],
        // Time & work nouns
        "today": ["is", "at", "or", "and", "afternoon"],
        "tomorrow": ["morning", "afternoon", "at", "is", "works"],
        "tonight": ["at", "is", "or", "if"],
        "next": ["week", "time", "month", "step", "friday"],
        "last": ["week", "night", "time", "month", "one"],
        "time": ["to", "for", "is", "works", "today"],
        "work": ["on", "with", "for", "today", "well"],
        "meeting": ["at", "with", "today", "tomorrow", "notes", "link"],
        "my": ["pleasure", "way", "side", "phone", "bad", "best"],
        "your": ["time", "help", "message", "reply", "email", "feedback"],
        "our": ["team", "meeting", "plan", "next", "best"]
    ]

    private func requestEnglishPredictions(after word: String) {
        predictGeneration += 1
        guard !isSecureField, !chinese, enPredictionOn, !enPureLettersOn, taps.isEmpty, enTaps.isEmpty, !emojiShown else { return }
        let key = word.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard let rawList = Self.enNextWords[key], !rawList.isEmpty else { lastEnglishPredictedWord = key; return }
        let prev = lastEnglishPredictedWord
        let filtered = rawList.filter { $0.lowercased() != prev && $0.lowercased() != key }
        let list = filtered.isEmpty ? rawList : filtered
        lastEnglishPredictedWord = key
        predictions = Array(list.prefix(8))
        showingEnglishPrediction = true
        candidateBar.update(preedit: "", candidates: predictionCandidates(), prediction: true)
        updatePlainLightButton()
    }

    private func requestPredictions(after knownContext: String? = nil) {
        predictGeneration += 1
        guard !isSecureField, chinese, taps.isEmpty, enTaps.isEmpty, !emojiShown else { return }
        let gen = predictGeneration
        let ctx = knownContext ?? (host.documentContextBeforeInput ?? "")
        engine.predict(after: ctx) { [weak self] list in
            guard let self, gen == self.predictGeneration, self.taps.isEmpty, self.enTaps.isEmpty, self.chinese,
                  !list.isEmpty else { return }
            self.predictions = list
            self.showingEnglishPrediction = false
            self.candidateBar.update(preedit: "", candidates: self.predictionCandidates(), prediction: true); self.updatePlainLightButton()
            // 联想只由用户下一个动作结束（打字/换语言/换字段），不再由键盘自己的 12 秒计时器清掉。
        }
    }

    private func predictionCandidates() -> [Candidate] {
        predictions.map { Candidate(text: $0, tapCount: 0, syllables: [], corrected: false, score: 0) }
    }

    /// Any key ends the suggestions (a late answer for them is dropped too).
    private func clearPredictions() {
        predictGeneration += 1
        let wasMath = showingMathPrediction
        showingMathPrediction = false
        showingEnglishPrediction = false
        guard !predictions.isEmpty else {
            if wasMath { reconfigure() }
            return
        }
        predictions = []
        if taps.isEmpty, enSuggestions.isEmpty { candidateBar.update(preedit: "", candidates: []) }; updatePlainLightButton()
        if let g = gridIfLoaded, !g.isHidden, taps.isEmpty { showGrid(false) }
        if wasMath { reconfigure() }
    }

    // MARK: - Panels

    /// Undoes the last selected segment during multi-step composition so the user can re-pick without restarting.
    func undoLastCommittedSegment() {
        guard let lastPart = committedParts.popLast(), let restoredTaps = committedPartTaps.popLast() else { return }
        if hasMarkedText {
            lastHostWriteTime = CACurrentMediaTime()
            host.insertText("")
            hasMarkedText = false
            markedString = ""
        }
        lastHostWriteTime = CACurrentMediaTime()
        for _ in lastPart.text { host.deleteBackward() }
        if lastCommittedContext.hasSuffix(lastPart.text) {
            lastCommittedContext.removeLast(lastPart.text.count)
        } else if !lastCommittedContext.isEmpty {
            lastCommittedContext = String(lastCommittedContext.dropLast(min(lastPart.text.count, lastCommittedContext.count)))
        }
        if !isSecureField, !lastPart.ids.isEmpty { engine.unlearn(syllables: lastPart.ids, text: lastPart.text) }
        taps.insert(contentsOf: restoredTaps, at: 0)
        let ctx = committedParts.map(\.text).joined()
        engine.setContext(ctx.isEmpty ? lastCommittedContext : ctx)
        refresh()
    }

    private func makeGrid() -> CandidateGridView {
        let g = CandidateGridView()
        g.isHidden = true
        g.onSelect = { [weak self] i in
            guard let self else { return }
            self.feel(.candidate)
            let wasComposing = !self.taps.isEmpty
            self.candidateTapped(i)
            if !wasComposing || self.taps.isEmpty {
                self.showGrid(false)
            }
        }
        g.onLongPress = { [weak self] i in self?.offerForget(i) }
        g.onSelectExtractedChar = { [weak self] ch, consumedTaps in
            guard let self else { return }
            self.feel(.candidate)
            let count = consumedTaps > 0 ? min(consumedTaps, self.taps.count) : self.taps.count
            let usedTaps = count > 0 ? Array(self.taps.prefix(count)) : []
            self.insertCommitted(ch)
            if count > 0 {
                self.taps.removeFirst(count)
            }
            if !self.taps.isEmpty {
                self.committedParts.append((text: ch, ids: []))
                self.committedPartTaps.append(usedTaps)
                self.lastCommittedWord = ch
                self.engine.setContext(self.lastCommittedContext)
                self.refresh()
            } else {
                self.lastCommittedWord = ch
                self.clearComposition()
                self.requestPredictions(after: self.lastCommittedContext)
            }
        }
        g.onClose = { [weak self] in self?.showGrid(false) }
        g.onUndoSegment = { [weak self] in self?.feel(.candidate); self?.undoLastCommittedSegment() }
        g.onFilterToggle = { [weak self] in self?.feel(.candidate) }
        g.onDelete = { [weak self] in
            guard let self else { return }
            self.feel(.key(.delete))
            self.handle(.delete, tap: nil)
            if self.taps.isEmpty { self.showGrid(false) }
        }
        root.addSubview(g)
        return g
    }

    private func makeSettingsPanel() -> SettingsPanelView {
        let sp = SettingsPanelView()
        sp.isHidden = true
        sp.onClose = { [weak self] in self?.showSettings(false) }
        sp.onChange = { [weak self] in self?.applySettings() }
        sp.onResetLearning = { [weak self] in
            self?.lastCommittedWord = ""
            self?.engine.resetLearning()
            self?.spatial.offsetX = 0
            self?.spatial.offsetY = 0
            self?.spatial.keyOffsets = [:]
            KeyboardSettings.shared.touchOffset = (0, 0)
            KeyboardSettings.shared.keyOffsets = [:]
            self?.settingsPanelIfLoaded?.setLearned("已清空。")
        }
        root.addSubview(sp)
        return sp
    }

    private func currentContentBounds() -> CGRect {
        if lastContentFrame.height > 0 { return lastContentFrame }
        let vb = view.bounds
        let actualLand = resolvedIsLandscape(forWidth: vb.width > 0 ? vb.width : nil)
        let threshold: CGFloat = actualLand ? 260 : 360
        let ceilingH = maxAdaptiveHeight(landscape: actualLand)
        let h = vb.height > threshold ? min(vb.height, ceilingH) : vb.height
        let y = vb.height > threshold ? max(0, vb.height - h) : 0
        return CGRect(x: 0, y: y, width: vb.width, height: h)
    }

    private func showGrid(_ on: Bool) {
        if on {
            let g = grid
            let insetL = view.safeAreaInsets.left, insetR = view.safeAreaInsets.right
            let cb = currentContentBounds()
            let gridTop = candidateBar.frame.maxY > cb.minY ? candidateBar.frame.maxY : (cb.minY + barHeight)
            let availW = max(0, cb.width - insetL - insetR)
            let ohSpan = keyboard.activeContentSpan(forWidth: availW)
            g.frame = CGRect(x: insetL + ohSpan.originX, y: gridTop, width: ohSpan.width, height: max(0, cb.maxY - gridTop))
            let isT9 = taps.contains(where: { $0.group })
            let remain = isT9 ? (result?.preedit.trimmingCharacters(in: .whitespaces) ?? "") : String(taps.map(\.key))
            g.setCompositionContext(committed: committedParts.map(\.text).joined(), remaining: remain, isT9: isT9)
            if taps.isEmpty, !enSuggestions.isEmpty { g.show(englishCandidates()) }
            else if taps.isEmpty, !predictions.isEmpty { g.show(predictionCandidates()) }
            else if let r = result { g.show(r.candidates) }
            else { g.show([]) }
            g.isHidden = false
            root.bringSubviewToFront(g)
        } else {
            gridIfLoaded?.isHidden = true
        }
        candidateBar.gridExpanded = on; updatePlainLightButton()
        syncTopPreeditHeaderLayoutIfNeeded()
        keyboard.isHidden = on || !(settingsPanelIfLoaded?.isHidden ?? true) || emojiShown || symbolPanelShown
    }

    private func syncMostoAnchors() {
        let cap: CGRect
        if !keyboard.isHidden, let live = keyboard.keyRectsForTests(.emoji)?.cap, live.width > 10 {
            cap = live
        } else {
            let w = max(1, view.bounds.width - view.safeAreaInsets.left - view.safeAreaInsets.right)
            let sideInset: CGFloat = w > 500 ? Metrics.sideInsetLandscape : Metrics.sideInset
            let unit = max(1, w - sideInset * 2) / 10
            let leftUnits: CGFloat = cachedShowGlobe ? 2.2 : 1.4
            let x0 = sideInset + leftUnits * unit + Metrics.gapX / 2
            let width = max(32, unit - Metrics.gapX)
            cap = CGRect(x: x0, y: 0, width: width, height: 40)
        }
        let availW = max(1, view.bounds.width - view.safeAreaInsets.left - view.safeAreaInsets.right)
        let ohSpan = keyboard.activeContentSpan(forWidth: availW)
        let localAnchorX = max(0, cap.minX - ohSpan.originX)
        emojiPanelIfLoaded?.mostoAnchorX = localAnchorX
        emojiPanelIfLoaded?.mostoAnchorWidth = cap.width
        settingsPanelIfLoaded?.mostoAnchorX = localAnchorX
        settingsPanelIfLoaded?.mostoAnchorWidth = cap.width
    }

    private func showSettings(_ on: Bool) {
        if on {
            showEmoji(false)
            showSymbolPanel(false)
            let sp = settingsPanel
            syncMostoAnchors()
            let insetL = view.safeAreaInsets.left, insetR = view.safeAreaInsets.right
            let cb = currentContentBounds()
            let availW = max(0, cb.width - insetL - insetR)
            let ohSpan = keyboard.activeContentSpan(forWidth: availW)
            sp.frame = CGRect(x: insetL + ohSpan.originX, y: cb.minY, width: ohSpan.width, height: cb.height)
            sp.isHidden = false
            sp.setNight(isNight)
            sp.load()
            applySettings()
            root.bringSubviewToFront(sp)
        } else if let sp = settingsPanelIfLoaded {
            sp.isHidden = true
            sp.removeFromSuperview()
            settingsPanelIfLoaded = nil
        }
        candidateBar.isHidden = on
        keyboard.isHidden = on || !(gridIfLoaded?.isHidden ?? true) || emojiShown || symbolPanelShown
        updatePlainLightButton()
        if !on {
            candidateBar.setNeedsLayout()
            keyboard.setNeedsLayout()
        }
    }

    // MARK: - 表情

    private var emojiShown = false

    /// Built on first use (the emoji list is read then), on the same glass as the keys.
    private func makeEmojiPanel() -> EmojiPanelView {
        let p = EmojiPanelView()
        p.isHidden = true
        root.addSubview(p)
        p.onEmoji = { [weak self] e in
            guard let self else { return }
            self.feel(.key(.char(e)))
            self.host.insertText(e); self.lastEmojiInserted = e.count > 1 && !e.unicodeScalars.contains(where: { $0.properties.isEmojiPresentation }) ? e : ""
            self.lastCommittedContext = String((self.lastCommittedContext + e).suffix(16))
            self.lastInsertedSpace = false
        }
        p.onDelete = { [weak self] in
            guard let self else { return }
            self.feel(.key(.delete))
            if !self.lastEmojiInserted.isEmpty, (self.host.documentContextBeforeInput ?? "").hasSuffix(self.lastEmojiInserted) { for _ in self.lastEmojiInserted { self.host.deleteBackward() }; self.lastEmojiInserted = "" } else { self.lastEmojiInserted = ""; self.host.deleteBackward() }
        }
        // R95 0ms instant-open + 350ms double-tap upgrade to Kaomoji + same-spot close
        p.onBack = { [weak self] in
            guard let self else { return }
            let dt = CACurrentMediaTime() - self.lastEmojiOpenTime
            if !p.kaomojiModeForTests && dt < 0.35 {
                self.feel(.mosto)
                p.load(kaomoji: true)
            } else {
                self.lastEmojiCloseTime = CACurrentMediaTime()
                self.feel(.key(.page(.letters)))
                self.showEmoji(false)
            }
        }
        p.onNumbers = { [weak self] in
            guard let self else { return }
            self.feel(.key(.page(self.numberPadOn ? .numpad : .numbers)))
            self.showEmoji(false)
            self.handle(.page(self.numberPadOn ? .numpad : .numbers), tap: nil)
        }
        p.onReturn = { [weak self] in
            guard let self else { return }
            self.feel(.key(.ret))
            self.handle(.ret, tap: nil)
        }
        p.onSettings = { [weak self] in self?.showSettings(true) }
        p.onFeedback = { [weak self] ev in self?.feel(ev) }
        return p
    }

    /// The emoji page covers the keys and the candidate strip, as the system emoji keyboard does.
    private func showEmoji(_ on: Bool, kaomoji: Bool = false) {
        guard on != emojiShown else { return }
        emojiShown = on
        if on {
            showGrid(false)
            showSymbolPanel(false)
            endEnglishWord()
            syncMostoAnchors()
            emojiPanel.setChinese(chinese)
            emojiPanel.setReturnLabel(returnLabel().0, chinese: chinese)
            let insetL = view.safeAreaInsets.left, insetR = view.safeAreaInsets.right
            let cb = currentContentBounds()
            let availW = max(0, cb.width - insetL - insetR)
            let ohSpan = keyboard.activeContentSpan(forWidth: availW)
            emojiPanel.frame = CGRect(x: insetL + ohSpan.originX, y: cb.minY, width: ohSpan.width, height: cb.height)
            emojiPanel.load(kaomoji: kaomoji)
            lastEmojiInserted = ""
            root.bringSubviewToFront(emojiPanel)
        } else if !chinese {
            updateAutoShift()
            reconfigure()
        }
        if on { emojiPanel.isHidden = false } else { emojiPanelIfLoaded?.isHidden = true }
        candidateBar.isHidden = on || !(settingsPanelIfLoaded?.isHidden ?? true); updatePlainLightButton()
        keyboard.isHidden = on || symbolPanelShown || !(gridIfLoaded?.isHidden ?? true) || !(settingsPanelIfLoaded?.isHidden ?? true)
    }

    // MARK: - 九宫格分类符号面板

    private func makeSymbolPanel() -> SymbolPanelView {
        let p = SymbolPanelView()
        p.isHidden = true
        root.addSubview(p)
        p.onSymbol = { [weak self] s in self?.handle(.char(s), tap: nil) }
        p.onDelete = { [weak self] in
            guard let self else { return }
            self.feel(.key(.delete))
            self.handle(.delete, tap: nil)
        }
        p.onSpace = { [weak self] in
            guard let self else { return }
            self.feel(.key(.space))
            self.handle(.space, tap: nil)
        }
        p.onReturn = { [weak self] in
            guard let self else { return }
            self.feel(.key(.ret))
            self.handle(.ret, tap: nil)
        }
        p.onClose = { [weak self] in
            guard let self else { return }
            self.feel(.key(.page(.letters)))
            self.showSymbolPanel(false)
        }
        p.onFeedback = { [weak self] ev in self?.feel(ev) }
        return p
    }

    private func showSymbolPanel(_ on: Bool) {
        guard on != symbolPanelShown else { return }
        symbolPanelShown = on
        if on {
            showGrid(false)
            showEmoji(false)
            endEnglishWord()
            symbolPanel.setReturnLabel(returnLabel().0, chinese: chinese)
            let insetL = view.safeAreaInsets.left, insetR = view.safeAreaInsets.right
            let cb = currentContentBounds()
            let topBarH = candidateBar.bounds.height > 0 ? candidateBar.bounds.height : barHeight
            let availW = max(0, cb.width - insetL - insetR)
            let ohSpan = keyboard.activeContentSpan(forWidth: availW)
            symbolPanel.frame = CGRect(x: insetL + ohSpan.originX, y: cb.minY + topBarH, width: ohSpan.width, height: max(0, cb.height - topBarH))
            symbolPanel.prepareForOpen(chinese: chinese)
            symbolPanel.isHidden = false
            root.bringSubviewToFront(symbolPanel)
        } else {
            symbolPanelIfLoaded?.isHidden = true
        }
        updatePlainLightButton()
        keyboard.isHidden = on || emojiShown || !(gridIfLoaded?.isHidden ?? true) || !(settingsPanelIfLoaded?.isHidden ?? true)
    }
}
