import Foundation

public struct Candidate: Equatable {
    public let text: String
    /// Number of taps this candidate consumes from the start of the input.
    public let tapCount: Int
    public let syllables: [UInt16]
    /// True when at least one key was auto-corrected to produce this candidate.
    public let corrected: Bool
    public let score: Double
    /// The keys this candidate stands for, one per consumed tap (empty when it used an abbreviation or a
    /// half-typed syllable). Used to learn the personal touch offset.
    public var intendedKeys: [Character] = []
    /// An English word offered in Chinese mode (中英混输); committed as written, never learned as pinyin.
    public var isEnglish = false
    /// What the correction changed, syllable by syllable, as shown under the candidate: the keys as typed and the
    /// spelling they were read as (hap → hao, tia → tian, ttian → tian). Empty when nothing was corrected or the
    /// change is not a few plain key edits.
    public var fixes: [Fix] = []
    /// Characters in the last word of the reading (a key read as a slip at the end is no word); 0 when unknown.
    public var lastWordLength = 0
}

/// One corrected syllable: the keys typed for it and the spelling they were read as.
public struct Fix: Equatable {
    public let typed: String
    public let meant: String
    public let offset: Int?
    public init(typed: String, meant: String, offset: Int? = nil) {
        self.typed = typed
        self.meant = meant
        self.offset = offset
    }
}

/// The two ways of spelling a syllable this keyboard accepts.
public enum PinyinScheme: Int, CaseIterable {
    /// 小鹤双拼: every syllable is exactly two keys.
    case xiaohe = 0
    /// 全拼: syllables spelled out (1–6 keys), with initials-only abbreviations (简拼) and a half-typed last syllable.
    case quanpin = 1
}

/// Pinyin decoder with touch-position-aware auto-correction, for 小鹤双拼 and 全拼.
///
/// The taps are first cut into syllable *spans* — every way a run of taps can spell a syllable, given the touch
/// model's plausible keys for each tap. Words from the lexicon are then matched over chains of spans and scored:
///   score = ln(freq) − wordPenalty + Σ spatial log-prob − correctionPenalty·(#corrected syllables) − abbreviation cost
/// so a key is only changed when the touch geometry *and* the language agree. For 小鹤 the spans are fixed two-tap
/// pairs; for 全拼 a syllable trie walks the taps and the same tap run may be cut several ways (xian / xi'an).
public final class Decoder {
    public let lexicon: Lexicon
    public var user: UserDictionary?
    public var scheme: PinyinScheme = .xiaohe

    public var correctionEnabled = true
    public var spatialWeight = 1.8
    public var correctionPenalty = 1.5
    public var wordPenalty = 26.0   // R105 calibrated for pure Wanxiang CC-BY-4.0 lexicon + dual-section grammar.gram (each word also pays its non-collocation cost)
    /// What learning adds. A word the lexicon has gets its own frequency plus  userWeight·ln(1 + times picked),
    /// at most `userCap` (a single character at most a quarter of it) — so picking 得 once in 过得 lifts 得 a little
    /// without pushing 的 out of every other sentence. A phrase of the user's own (not in the lexicon) starts from
    /// `userPhraseScore`, an ordinary word's frequency.
    public var userWeight = 2.0
    public var userCap = 8.0
    /// A word of two or more syllables the user picked starts this much ahead (a picked word should come first next
    /// time; homophone words rarely collide the way single characters do).
    public var userWordBoost = 3.0
    public var userPhraseScore = 11.0
    public var userBigramWeight = 2.6
    public var userBigramCap = 10.5
    /// 中英混输: English words for the typed letters, ranked against the Chinese readings by frequency.
    public var english: EnglishLexicon?
    public var englishEnabled = true
    /// Which words go together (on-device n-gram language model): each word of a sentence is scored against the text
    /// before it — inside the sentence, and for its first word the text already in the field (`leftContext`).
    public var grammar: Grammar?
    /// 联想 reads its own model when set (the sentence model's scores are not counts of what follows a context).
    public var predictionGrammar: Grammar?
    public var grammarWeight = 0.78
    /// The language model weighs less on a word whose keys were corrected: it chooses between words the keys spell,
    /// it does not talk the keyboard into changing keys to make a likelier phrase. R4 grid (×correctionPenalty 1.5 /
    /// 2.5 / 3.5): 0.6 with 1.5 — 0.7 and above lose two 中英混输 sentences (小鹤), 1.0 also sentences typed with
    /// touch noise (88.85 → 87.54).
    public var grammarCorrectedFactor = 0.45
    /// 小鹤每音节两键，合法误按更需上下文辅助纠偏，与全拼区分设置以免误伤全拼精确读法。
    public var xiaoheGrammarCorrectedFactor = 0.50
    /// 小鹤双拼为严格两键一字，奇键长输入必然存在单键漏按或多按，此时保留较高上下文语法权重辅助结构恢复。
    public var xiaoheOddLengthGrammarFactor = 0.60
    /// The text just before the cursor (a few characters), so the first word is also read in context.
    public var leftContext: [Character] = []
    /// Cost of reading the letters as English in Chinese mode (English is the less likely intent there).
    public var englishPenalty = 3.0
    /// Extra cost of a completion (the word is longer than what was typed).
    public var englishCompletionPenalty = 3.0
    /// Offer a longer word for a prefix (iph → iPhone). Off: a plain input method shows only what was typed.
    public var englishCompletions = false
    /// Words usually written with capitals in Chinese text (iOS, iPhone, OK…) are typed on purpose: a bonus.
    public var englishCasedBonus = 3.0
    /// 中英混输 inside a sentence (an English word among Chinese ones): on/off, and how an English word's frequency
    /// (English Zipf frequency) maps onto the lexicon's ln-frequency scale (fitted over words both lists have), what being
    /// English in Chinese mode costs, the bonus for a word written with capitals, the least zipf for a plain word.
    public var mixedEnglish = true
    public var mixedA = 4.67
    public var mixedB = 1.58
    public var mixedPenalty = -3.0
    public var mixedCasedBonus = 5.0
    public var mixedMinZipf = 4.0
    public var mixedPinyinPenalty = 4.0
    public var mixedRarePenalty = 5.0
    /// A common word whose letters no pinyin spells (bug, email): reading it as Chinese needs a correction, so the
    /// word as typed is the likelier meaning.
    public var mixedForeignBonus = 3.0
    /// 简拼 of one syllable between others typed in full, on the full keyboard. A lone initial there is far more often
    /// a slip or a key left out (开心 for kaixn, 火锅吧 for huoguobna) than a syllable abbreviated mid-sentence
    /// (R1: 全拼 one key too many 81.0 → 85.6%, left out 48.5 → 49.2%, sentences as typed unchanged). Higher still helps
    /// slips but pushes deliberate mixes like woxhni (我喜欢你) to second.
    public var midAbbreviationPenalty = 4.0
    public var abbreviationOverlapPenalty = 8.0
    public var mixedSlipPenalty = 6.0

    /// How many pinyin syllables spell `word` exactly (fewest), 0 when it is not pinyin at all.
    private var pinyinCache: [String: Int] = [:]
    func pinyinSyllables(_ word: String) -> Int {
        if let v = pinyinCache[word] { return v }
        let chars = Array(word)
        var best = [Int](repeating: Int.max, count: chars.count + 1)
        best[0] = 0
        for i in 0..<chars.count where best[i] != Int.max {
            var node = trie
            var j = i
            while j < chars.count, let next = node.children[chars[j]] {
                node = next; j += 1
                if !node.ids.isEmpty { best[j] = min(best[j], best[i] + 1) }
            }
        }
        let v = best[chars.count] == Int.max ? 0 : best[chars.count]
        if pinyinCache.count > 5000 { pinyinCache.removeAll() }
        pinyinCache[word] = v
        return v
    }
    public var maxSyllableAlternatives = 6
    public var pruneMargin = 7.0
    /// When the keys as typed lead, a corrected whole reading at most this far below comes second (0: off).
    public var alternateMargin = 8.0
    public var beam = 4
    /// Long sentences (≥ 6 taps) widen the beam so early ambiguities and multi-error paths survive for later context.
    public var longBeam = 12
    /// 九宫格 keeps more partial sentences per position (each key reads several ways; R134 raised to 24).
    public var t9Beam = 24
    /// 九宫格: trie walk states kept per key (all equal-scored, ties broken by the syllables' commonest character).
    public var t9StatePrune = 96
    /// R133 九宫格独立纯首字母简拼通道开关: 2–6 键全未锁定时单独查词库高频整词，绝不混入主全拼 Lattice，绝不抢占全拼首选。
    public var t9InitialAcronymsEnabled = true
    /// 模糊音 (全拼 & 九宫格): z/zh, c/ch, s/sh, n/l, f/h, r/l, an/ang, en/eng, in/ing (default off).
    public var fuzzyPinyin = false
    public var fuzzyPenalty = 1.15
    /// iOS System Text Replacements (`UILexicon`, e.g. userInput -> documentText), loaded offline via `requestSupplementaryLexicon`.
    public var supplementaryShortcuts: [String: String] = [:] {
        didSet {
            // 九宫格: the same shortcuts by the digits of their letters (only shortcuts made of a–z, two or more keys;
            // when two shortcuts share their keys the first in sorted order is kept, so the choice is stable)
            var idx: [String: String] = [:]
            for (k, v) in supplementaryShortcuts.sorted(by: { $0.key < $1.key }) {
                let key = k.lowercased()
                guard key.count >= 2, key.allSatisfy({ ("a"..."z").contains($0) }), !v.isEmpty, v.lowercased() != key else { continue }
                let code = Self.t9Code(key)
                if idx[code] == nil { idx[code] = v }
            }
            t9ShortcutIndex = idx
        }
    }
    private var t9ShortcutIndex: [String: String] = [:]
    /// The 九宫格 digits that spell `letters` (2 abc … 9 wxyz).
    static func t9Code(_ letters: String) -> String { String(letters.map { Tap.t9Digit($0) }) }
    /// First readings whose fully spelled keys bring the live date / time / weekday (九宫格).
    static let t9LiveWords: [String: String] = ["日期": "riqi", "时间": "shijian", "星期": "xingqi"]
    /// Explicit adult profanity & vulgar slang: unlocked on exact typing (`!corrected`),
    /// strictly isolated from spatial/typo auto-correction (`corrected == true`) and proactive next-word predictions.
    static let adultUncensoredWords: Set<String> = [
        "卧槽", "我操", "我草", "牛逼", "傻逼", "煞笔", "妈的", "他妈的", "你妈的", "去你的",
        "滚蛋", "滚犊子", "操蛋", "狗屁", "放屁", "放狗屁", "装逼", "苦逼", "撕逼", "二逼", "懵逼", "一脸懵逼",
        "草泥马", "尼玛", "王八蛋", "混蛋", "混账", "畜生", "人渣", "贱人", "绿茶婊", "心机婊", "婊子",
        "傻叉", "傻缺", "憨批", "妈蛋", "去死", "找死", "脑残", "智障",
    ]
    static let adultTabooChars: Set<String> = [
        "屌", "屄", "肏", "婊", "娼", "妓", "尻", "𨳒", "𨳊",
    ]
    /// 全拼: cost of a syllable typed as its initial only (简拼), and of a half-typed last syllable.
    public var abbreviationPenalty = 6.0
    public var prefixPenalty = 0.4
    /// 九宫格: extra cost of reading a keypad key as a whole syllable's initial (every key holds several initials,
    /// so abbreviations there are far more often a misreading than on the full keyboard).
    public var t9AbbreviationExtra = 3.4
    /// 九宫格: the least lexicon score (ln of its frequency) a word of two or more syllables needs to be offered.
    public var t9MinWordScore = -Double.infinity
    /// 九宫格: extra cost of reading the last keys as the start of a longer syllable (on the keypad a half-typed
    /// syllable matches far more spellings, so a reading that ends on whole syllables should usually win).
    public var t9PrefixExtra = 3.0
    /// How much of a word's own frequency the language model takes back when it scores the word in context.
    public var unigramDiscount = 0.5
    public var unigramCenter = 11.0
    /// The model's counts are read against how much it has seen after the context (P(word | context) rather than
    /// a joint count): a common context no longer lends its own frequency to whatever follows it.
    public var contextNormalisation = 0.35

    public init(lexicon: Lexicon, user: UserDictionary? = nil) {
        self.lexicon = lexicon
        self.user = user
    }

    public struct Result {
        public var candidates: [Candidate]
        /// Pinyin of the first candidate, e.g. "ni hao d".
        public var preedit: String
    }

    /// One way a run of taps [start, end) spells a syllable.
    struct Span {
        let end: Int
        let id: UInt16
        let spatial: Double       // includes correction / abbreviation / prefix costs
        let corrected: Bool
        let kind: UInt8           // 0 full spelling, 1 half-typed last syllable, 2 abbreviation (initial only),
                                  // 3 full spelling with one key read as typed by mistake
        /// 小鹤: exactly one of its keys read as another (not a key typed by mistake).
        var oneEdit = false
    }

    struct Edge {
        let start: Int
        let end: Int
        let score: Double
        let corrected: Bool
        let entry: Int            // >= 0 lexicon entry, < 0 user item
        let userText: String?
        let ids: [UInt16]
        let cuts: [Int]           // end tap of each syllable
        let kinds: [UInt8]
        var swapOut: UInt16 = 0   // coupled cross-syllable boundary swap tag emitted by this edge
        var swapIn: UInt16 = 0    // coupled cross-syllable boundary swap tag required from previous edge
    }

    // MARK: - Spans

    /// spans[i] = every syllable that can start at tap i.
    func spans(_ taps: [Tap]) -> [[Span]] {
        // the corrected class is for slips on the full keyboard; input with 九宫格 keys is pruned in one pool as before
        // (there every key already reads all its letters, and the extra paths through it cost 2–4× the time)
        classes = correctionClasses && correctionEnabled && !taps.contains { $0.group }
        return scheme == .xiaohe ? xiaoheSpans(taps) : quanpinSpans(taps)
    }
    /// Whether this decode keeps corrected syllables in their own class (set by `spans`).
    private var classes = false

    /// General span-level minimum log-probability (ln 0.005 ≈ -5.30) so single-character and noisy-sentence spans
    /// stay clean and fast while `wideAlternatives` exposes deeper physical neighbours exclusively for word-driven 1-edit matching.
    public var spanMinLogP = -5.30

    private func alternatives(_ t: Tap) -> [(key: Character, logp: Double)] {
        if t.group { return t.alternatives }
        guard correctionEnabled else { return [(t.key, 0.0)] }
        var out: [(key: Character, logp: Double)] = []
        for a in t.alternatives {
            if a.key == t.key || (a.logp >= spanMinLogP && out.count < 4) { out.append(a) }
        }
        return out
    }
    private func wideAlternatives(_ t: Tap) -> [(key: Character, logp: Double)] {
        t.group ? t.alternatives : correctionEnabled ? t.alternatives : [(t.key, 0.0)]
    }
    /// Whether reading tap `t` as key `k` is a correction (never for a 九宫格 key: all its letters are meant).
    @inline(__always) private func isCorrection(_ k: Character, _ t: Tap) -> Bool { !t.group && k != t.key }

    /// 全拼 syllable boundaries set with 分词 ('): no syllable may run across one (positions in the filtered taps).
    private var boundaries = Set<Int>()

    private func pruned(_ best: [UInt16: Span], limit: Int) -> [Span] {
        var list = best.values.sorted { $0.spatial > $1.spatial }
        if let top = list.first?.spatial { list = list.filter { $0.spatial >= top - pruneMargin } }
        return Array(list.prefix(limit))
    }

    /// 小鹤, full keyboard: the syllables of one position, kept in two classes. A syllable read from the keys as typed
    /// is judged against the best such syllable (`pruneMargin`, at most `maxSyllableAlternatives`). A syllable read with
    /// a key changed, or with one key typed by mistake, is its own class: judged against the best syllable here with
    /// `correctionMargin`, at most `correctionAlternatives`, and the best `correctionKeep` with one key changed always
    /// stay (when some word uses them) — the lexicon and the language model decide between them, not the touch alone.
    /// R4: when the two keys as typed spell a syllable too (kw 剋 for ke 颗), the corrected syllable used to be cut
    /// here before any word was looked at, whenever the touch gave its key less than ~5 %.
    private func prunedByClass(_ best: [UInt16: Span]) -> [Span] {
        // with correction off the keys are read as typed: the one pool as before (also with 九宫格 keys, see `spans`)
        guard classes else { return pruned(best, limit: maxSyllableAlternatives + (skipEnabled ? 4 : 0)) }
        var plain: [Span] = [], fixed: [Span] = []
        var top = -Double.infinity
        for s in best.values {
            if s.corrected { fixed.append(s) } else { plain.append(s) }
            top = max(top, s.spatial)
        }
        plain.sort { $0.spatial > $1.spatial }
        var out: [Span] = []
        if let ptop = plain.first?.spatial {
            for s in plain where s.spatial >= ptop - pruneMargin && out.count < maxSyllableAlternatives { out.append(s) }
        }
        guard !fixed.isEmpty else { return out }
        fixed.sort { $0.spatial > $1.spatial }
        var kept: [Span] = []
        if correctionKeep > 0 {
            for s in fixed where s.oneEdit && syllableUsable[Int(s.id)] {
                kept.append(s)
                if kept.count >= correctionKeep { break }
            }
        }
        // among themselves the corrected syllables are judged as before (`pruneMargin` from the best of them), so
        // where the keys as typed spell nothing (no syllable as typed here) this is the old rule unchanged
        let floor = max(fixed[0].spatial - pruneMargin, top - correctionMargin)
        // a key typed by mistake: as far below the best as a slip path in 全拼 (`pruneMargin` + `slipMargin`)
        let slipFloor = max(fixed[0].spatial - pruneMargin, top - min(correctionMargin, pruneMargin + slipMargin))
        for s in fixed where kept.count < correctionAlternatives && s.spatial >= (s.kind == 3 ? slipFloor : floor) {
            if !kept.contains(where: { $0.id == s.id }) { kept.append(s) }
        }
        return out + kept
    }
    /// Keep corrected syllables in a class of their own (`prunedByClass`); off: one pool, as before R4 (measurement).
    public var correctionClasses = true
    /// How far below the best syllable of a position a corrected syllable may score and still be kept (R4).
    public var correctionMargin = 12.0
    /// How many corrected syllables (one key changed) each position keeps whatever their score (R4).
    /// 漏按（小鹤）：一个键可以当作哪些音节的两键编码之一，以及是否为该音节首键；按该音节最常用单字分数降序。
    /// 只遍历 414 个音节，不碰 187 万条词条——上一轮「点首选打空」的 P0 正是全词库懒加载。
    private lazy var keyToSyllables: [Character: [(id: UInt16, isFirst: Bool)]] = {
        var out: [Character: [(id: UInt16, isFirst: Bool)]] = [:]
        for id in 0..<UInt16(lexicon.syllables.count) {
            let code = spelling(of: id)
            guard code.count == 2, let c0 = code.first, let c1 = code.last else { continue }
            out[c0, default: []].append((id, true))
            if c1 != c0 { out[c1, default: []].append((id, false)) }
        }
        let score = { (id: UInt16) -> Int in
            self.lexicon.singles(id).map { Int(self.lexicon.entry($0).score) }.max() ?? Int(Int16.min)
        }
        for ch in out.keys { out[ch]?.sort { score($0.id) > score($1.id) } }
        return out
    }()
    /// 小鹤漏按一键：由词驱动，只在组词时生成（kind 4）。关掉它门禁里的漏按门槛必须变红。
    public var missingKeyEnabled = true
    public var xiaoheMissingPenalty   = 2.7
    public var missingKeyAlternatives = 40

    public var correctionKeep = 2  /// At most this many corrected syllables per position (R4).
    public var correctionAlternatives = 6
    /// Whether some lexicon word starts with the syllable (built on first use).
    private lazy var syllableUsable: [Bool] = (0..<lexicon.syllables.count).map { !lexicon.range(firstSyllable: UInt16($0)).isEmpty }

    private func xiaoheSpans(_ taps: [Tap]) -> [[Span]] {
        let n = taps.count
        var out = [[Span]](repeating: [], count: n)
        /// The syllables two keys spell, scored, into `best` (ending at `end`, `extra` = cost of a key left out).
        func pair(_ a: Tap, _ b: Tap, end: Int, extra: Double, into best: inout [UInt16: Span]) {
            for (ka, la) in alternatives(a) {
                for (kb, lb) in alternatives(b) {
                    let ids = lexicon.syllables(forCode: ka, kb)
                    guard !ids.isEmpty else { continue }
                    let ca = isCorrection(ka, a), cb = isCorrection(kb, b)
                    let corrected = extra > 0 || ca || cb
                    let s = spatialWeight * (la + lb) - (corrected ? correctionPenalty : 0) - extra
                    for id in ids where (best[id]?.spatial ?? -.infinity) < s {
                        best[id] = Span(end: end, id: id, spatial: s, corrected: corrected, kind: extra > 0 ? 3 : 0,
                                        oneEdit: extra == 0 && ca != cb)
                    }
                }
            }
        }
        // Every position may start a syllable: a key typed by mistake (one too many) shifts the pairs after it, and
        // the reading carries on from there instead of falling apart for the rest of the sentence.
        for i in 0..<max(0, n - 1) {
            let a = taps[i], b = taps[i + 1]
            var best: [UInt16: Span] = [:]
            pair(a, b, end: i + 2, extra: 0, into: &best)
            // 相邻换位 (小鹤): 两个键顺序打反 (inhc → nihc), literal keys only
            if transposeEnabled, !a.group, !b.group, a.key != b.key {
                let ids = lexicon.syllables(forCode: b.key, a.key)
                if !ids.isEmpty {
                    let s = -correctionPenalty - xiaoheTransposePenalty
                    for id in ids where (best[id]?.spatial ?? -.infinity) < s {
                        best[id] = Span(end: i + 2, id: id, spatial: s, corrected: true, kind: 3, oneEdit: false)
                    }
                }
            }
            // one key too many: inside the syllable (a x b), or just before it (x a b) — full keyboard only
            if skipEnabled, i + 2 < n, !a.group, !b.group, !taps[i + 2].group {
                pair(a, taps[i + 2], end: i + 3, extra: skipCost(taps, i + 1), into: &best)
                pair(b, taps[i + 2], end: i + 3, extra: skipCost(taps, i), into: &best)
            }
            // 九宫格: every syllable on the two keys is equally likely here; the words decide, so keep them all
            out[i] = a.group || b.group ? pruned(best, limit: 96) : prunedByClass(best)
        }
        // An even number of keys ends on half a syllable only after a key read as typed by mistake: with the corrected
        // syllables kept (R4) that reading — a slip and an unfinished syllable at once — would outbid one key read as
        // its neighbour (uzjg as 闪光 for 收成, 4 keys), so the dangling key is read only on an odd number of keys.
        let dangling = n % 2 == 1 || !classes
        if dangling, let t = taps.last, !t.group {
            // a dangling first key: any syllable whose code starts with it (reached when the keys before it pair up)
            var best: [UInt16: Span] = [:]
            for (k, l) in alternatives(t) {
                let corrected = isCorrection(k, t)
                let s = spatialWeight * l - (corrected ? correctionPenalty : 0)
                for id in lexicon.firstKeyToSyllables[k] ?? [] where (best[id]?.spatial ?? -.infinity) < s {
                    best[id] = Span(end: n, id: id, spatial: s, corrected: corrected, kind: 1)
                }
            }
            out[n - 1] += pruned(best, limit: 400)
        }
        return out
    }

    /// 多按了一个键: whether a key may be read as typed by mistake, and what that costs (less for a key pressed
    /// twice — the commonest slip — than for a stray one).
    /// Measured per scheme (a sentence with one key too many read right: 全拼 0 → 74–76%, 小鹤 0 → 47–54%; clean
    /// sentences unchanged, noisy ones within a sentence or two): 小鹤's pairs need the cheaper slip to realign.
    public var skipEnabled = true
    public var skipPenalty = 9.0
    public var skipDoublePenalty = 8.0
    public var xiaoheSkipPenalty = 7.0
    /// 漏按了一个键 (全拼): a letter the keys left out — don for dong, tia for tian.
    public var missingPenalty = 7.0
    /// 相邻换位: two neighbouring keys typed in reverse order (全拼 nihoa → nihao, womne → women; 小鹤 inhc → nihc).
    public var transposeEnabled = true
    public var transposePenalty = 6.0
    public var xiaoheTransposePenalty = 7.0
    /// 句末多按 (全拼): the last key read as one pressed by mistake after the words before it (gongyuann → 公园,
    /// fageiwoo → 发给我), at the cost of a slip (`skipCost`) plus a correction, weighed by the language model against
    /// reading that key as the initial of one more character (公园内, 方案吗). Inside a sentence a key is still never
    /// read as a slip in place of a syllable's first key. 小鹤 and 九宫格 unchanged.
    /// R2, tuning set (305 sentences, last key pressed twice or a neighbour brushed after it): top1 42.0 → 73.1%,
    /// top3 64.9 → 91.8%; every other sentence measure unchanged. Cheaper (tailSlipExtra −2…−6) reads more of them
    /// but costs sentences typed with touch noise (89.5 → 88.9%) and one key left out (49.2 → 47.5%): kept at 0.
    public var tailSlipEnabled = true
    public var tailSlipExtra = 0.0
    /// Candidates: of whole readings that differ only in their last one-character word (开心那 / 开心年 / 开心你), the
    /// first is kept and the next different reading takes the place of the others. Readings of different lengths
    /// (开心 with the last key read as a slip, 开心那 with it read as a character) both stay. Readings whose last word is
    /// longer (门口 / 门扣, 见他 / 见她) are different words and stay. `dedupeKeep`: how many readings per such group.
    public var dedupeLastCharacter = true
    /// Two: a question ending typed as its initial (…fanganm → 方案吗) stays beside the slip reading (方案没), which the
    /// language model ranks almost level with it (R2).
    public var dedupeKeep = 2
    /// How far below the best clean path a slip / left-out-key path may start and still be kept.
    public var slipMargin = 2.0
    public var xiaoheSkipDoublePenalty = 5.0
    @inline(__always) private func skipCost(_ taps: [Tap], _ k: Int) -> Double {
        let doubled = k > 0 && taps[k - 1].key == taps[k].key || k + 1 < taps.count && taps[k + 1].key == taps[k].key
        if scheme == .xiaohe {
            let evenSentenceExtra = (taps.count >= 6 && taps.count % 2 == 0) ? 2.5 : 0.0
            return (doubled ? xiaoheSkipDoublePenalty : xiaoheSkipPenalty) + evenSentenceExtra
        }
        return doubled ? skipDoublePenalty : skipPenalty
    }

    // 全拼: a trie of syllable spellings
    private final class TrieNode {
        var children: [Character: TrieNode] = [:]
        var ids: [UInt16] = []          // syllables spelled exactly by this path
        var below: [UInt16] = []        // every syllable spelled through this node (for a half-typed syllable)
        var maxWeight: Int = Int(Int16.min) // highest single-char score among syllables under this node (for deterministic T9 tie-breaking)
    }
    private lazy var trie: TrieNode = {
        let root = TrieNode()
        for (i, s) in lexicon.syllables.enumerated() {
            let sid = UInt16(i)
            let w = lexicon.singles(sid).map { Int(lexicon.entry($0).score) }.max() ?? Int(Int16.min)
            var node = root
            if w > node.maxWeight { node.maxWeight = w }
            for c in s {
                let next = node.children[c] ?? TrieNode()
                node.children[c] = next
                node = next
                node.below.append(sid)
                if w > node.maxWeight { node.maxWeight = w }
            }
            node.ids.append(sid)
        }
        return root
    }()

    /// For a missing initial followed immediately by literal tap `c`, all grandchild TrieNodes reachable as `trie -> initial -> c`.
    private lazy var missingInitialAfterFirstTap: [Character: [TrieNode]] = {
        var map: [Character: [TrieNode]] = [:]
        for (_, initNode) in trie.children {
            for (c, secondNode) in initNode.children {
                map[c, default: []].append(secondNode)
            }
        }
        return map
    }()

    /// Precomputed O(1) fuzzy syllable table for z/zh, c/ch, s/sh, n/l, f/h, r/l, an/ang, en/eng, in/ing.
    private lazy var fuzzySyllableMap: [[UInt16]] = {
        let idByName = Dictionary(uniqueKeysWithValues: lexicon.syllables.enumerated().map { ($1, UInt16($0)) })
        return lexicon.syllables.enumerated().map { (idx, syl) in
            var variants: Set<String> = [syl]
            // Initial swaps: zh<->z, ch<->c, sh<->s, n<->l
            var initVariants: Set<String> = [syl]
            for base in [syl] {
                if base.hasPrefix("zh") { initVariants.insert("z" + base.dropFirst(2)) }
                else if base.hasPrefix("z") { initVariants.insert("zh" + base.dropFirst(1)) }
                else if base.hasPrefix("ch") { initVariants.insert("c" + base.dropFirst(2)) }
                else if base.hasPrefix("c") { initVariants.insert("ch" + base.dropFirst(1)) }
                else if base.hasPrefix("sh") { initVariants.insert("s" + base.dropFirst(2)) }
                else if base.hasPrefix("s") { initVariants.insert("sh" + base.dropFirst(1)) }
                else if base.hasPrefix("n") { initVariants.insert("l" + base.dropFirst(1)) }
                else if base.hasPrefix("l") {
                    initVariants.insert("n" + base.dropFirst(1))
                    initVariants.insert("r" + base.dropFirst(1))
                }
                else if base.hasPrefix("r") { initVariants.insert("l" + base.dropFirst(1)) }
                else if base.hasPrefix("f") { initVariants.insert("h" + base.dropFirst(1)) }
                else if base.hasPrefix("h") { initVariants.insert("f" + base.dropFirst(1)) }
            }
            variants.formUnion(initVariants)
            // Final swaps: ang<->an, eng<->en, ing<->in
            for v in Array(variants) {
                if v.hasSuffix("ang") { variants.insert(String(v.dropLast(1))) }
                else if v.hasSuffix("an") { variants.insert(v + "g") }
                else if v.hasSuffix("eng") { variants.insert(String(v.dropLast(1))) }
                else if v.hasSuffix("en") { variants.insert(v + "g") }
                else if v.hasSuffix("ing") { variants.insert(String(v.dropLast(1))) }
                else if v.hasSuffix("in") { variants.insert(v + "g") }
            }
            variants.remove(syl)
            return variants.compactMap { idByName[$0] }.filter { Int($0) != idx }.sorted()
        }
    }()
    private static let initials: Set<Character> = Set("bpmfdtnlgkhjqxrzcswy")
    private static let vowels: Set<Character> = Set("aeiouv")
    /// 全拼: cost of a missing first letter (initial) of a syllable (R127).
    public var missingInitialPenalty = 9.0
    /// 全拼: extra cost of growing a fully spelled syllable into a longer one (xian → xiang).
    public var completionPenalty = 2.5
    /// On the full keyboard the keys spell exactly what was meant: when they already end on a whole syllable, a
    /// word that needs a longer one (药店买 for yaodianma) comes after every reading of the keys as typed.
    public var fullCompletionPenalty = 15.0

    private func quanpinSpans(_ taps: [Tap]) -> [[Span]] {
        let n = taps.count
        let keypad = taps.contains(where: { $0.group })
        var out = [[Span]](repeating: [], count: n)
        for i in 0..<n {
            var best: [Int: Span] = [:]                       // key: end * 1024 + id
            func emit(_ s: Span) {
                let k = s.end * 1024 + Int(s.id)
                if (best[k]?.spatial ?? -.infinity) < s.spatial { best[k] = s }
            }
            // walk the trie with every plausible key per tap
            struct State { let node: TrieNode; let score: Double; let corrected: Bool; var skipped = false; var missingInit = false }
            var states = [State(node: trie, score: 0, corrected: false)]
            var j1: [State] = [], j2: [State] = []
            var pos = i
            while pos < n && (!states.isEmpty || !j1.isEmpty) {
                var next: [State] = []
                let t = taps[pos]
                for st in states {
                    if st.missingInit {
                        if let child = st.node.children[t.key] {
                            next.append(State(node: child, score: st.score, corrected: true, skipped: true, missingInit: true))
                        }
                        continue
                    }
                    for (k, l) in alternatives(t) {
                        guard let child = st.node.children[k] else { continue }
                        next.append(State(node: child, score: st.score + spatialWeight * l, corrected: st.corrected || isCorrection(k, t),
                                          skipped: st.skipped))
                    }
                    // 多按了一个键: this key read as a slip, once per syllable — inside it, or right after it (the
                    // next syllable then starts on the following key); never as the syllable's first key
                    if skipEnabled, !t.group, !st.skipped, st.node !== trie {
                        let mergeExtra = (!st.node.ids.isEmpty && pos > i && t.key != taps[pos - 1].key
                                          && Self.initials.contains(t.key) && t.key != "n" && t.key != "g" && t.key != "r") ? 3.5 : 0.0
                        next.append(State(node: st.node, score: st.score - skipCost(taps, pos) - mergeExtra, corrected: true, skipped: true))
                    }
                  // 相邻换位 (全拼): 两个相邻键顺序打反 (nihoa → nihao, womne → women, zhnog → zhong), once per syllable
                   if transposeEnabled, !t.group, !st.skipped, pos + 1 < n, !taps[pos + 1].group,
                      t.key != taps[pos + 1].key, !boundaries.contains(pos + 1),
                    let c1 = st.node.children[taps[pos + 1].key], let c2 = c1.children[t.key] {
                        j2.append(State(node: c2, score: st.score - transposePenalty, corrected: true, skipped: true))
                    }
                }
                // R127: O(1) lookup for missing first letter (initial) followed immediately by literal taps[i]
                if pos == i, skipEnabled, correctionEnabled, !t.group, n >= 4, n <= 28,
                   let mNodes = missingInitialAfterFirstTap[t.key] {
                    for mn in mNodes {
                        next.append(State(node: mn, score: -missingInitialPenalty, corrected: true, skipped: true, missingInit: true))
                    }
                }
                // 漏按了一个键: a letter the keys skipped (don for dong, tia for tian), once per syllable like a slip
                if skipEnabled, !t.group {
                    var added: [State] = []
                    for st in next where !st.skipped {
                        for (_, child) in st.node.children {
                            added.append(State(node: child, score: st.score - missingPenalty, corrected: true, skipped: true))
                        }
                    }
                    next += added
                }
                // a slip or a left-out key costs more than the margin: those paths are judged among themselves
                if let top = next.map({ $0.score }).max() {
                    if classes {
                        // R4: as for 小鹤's syllables — the keys as typed against the best such path, a path with a key
                        // changed, typed by mistake or left out against the best path with `correctionMargin`
                        // (and among themselves as before, from the best of them)
                        let plainTop = next.lazy.filter { !$0.corrected }.map { $0.score }.max() ?? top
                        let fixedTop = next.lazy.filter { $0.corrected }.map { $0.score }.max() ?? top
                        next = next.filter {
                            guard $0.corrected else { return $0.score >= plainTop - pruneMargin }
                            return $0.score >= max(fixedTop - ($0.skipped ? pruneMargin + slipMargin : pruneMargin), top - correctionMargin)
                        }
                    } else {
                        let margin = pruneMargin + slipMargin
                        next = next.filter { $0.score >= top - (($0.skipped) ? margin : pruneMargin) }
                    }
                }
                if t.group {
                    if next.count > t9StatePrune {
                        next.sort { $0.score != $1.score ? $0.score > $1.score : $0.node.maxWeight > $1.node.maxWeight }
                        next = Array(next.prefix(t9StatePrune))
                    }
                } else if next.count > 32 {
                    let plain = next.filter { !$0.skipped }.sorted { $0.score > $1.score }.prefix(20)
                    let slips = next.filter { $0.skipped }.sorted { $0.score > $1.score }.prefix(max(12, 32 - plain.count))
                    next = Array(plain) + Array(slips)
                }
                pos += 1
                if !j1.isEmpty { next += j1; j1.removeAll(keepingCapacity: true) }
                swap(&j1, &j2)
                for st in next {
                    let cost = st.score - (st.corrected ? correctionPenalty : 0)
                    let kind: UInt8 = st.missingInit ? 5 : (st.skipped ? 3 : 0)
                    for id in st.node.ids {
                        emit(Span(end: pos, id: id, spatial: cost, corrected: st.corrected, kind: kind))
                        if fuzzyPinyin, !st.corrected {
                            for fid in fuzzySyllableMap[Int(id)] {
                                emit(Span(end: pos, id: fid, spatial: cost - fuzzyPenalty, corrected: false, kind: 0))
                            }
                        }
                    }
                    if pos == n {
                        // still typing the last syllable: anything it can grow into — but when the keys already spell
                        // a whole syllable (xian), that syllable comes first and the longer ones (xiang) after.
                        // R129/R130 (九宫格): never expand 1-key (`m`/`n`) or 2-key (`zh`/`ch`/`sh`/`go`/`ho`)
                        // trailing initials or already-complete T9 syllables into longer words; only complete
                        // genuine 3+ key mid-syllable prefixes (e.g. `9466` zhon → zhong).
                        let allowT9Prefix = !keypad || (pos - i >= 3 && st.node.ids.isEmpty)
                        if allowT9Prefix {
                            let extra = st.node.ids.isEmpty ? prefixPenalty + (taps[i].group ? t9PrefixExtra : 0)
                                : prefixPenalty + (taps[i].group ? completionPenalty + t9PrefixExtra : fullCompletionPenalty)
                            for id in st.node.below where !st.node.ids.contains(id) {
                                emit(Span(end: pos, id: id, spatial: cost - extra, corrected: st.corrected, kind: 1))
                            }
                        }
                    }
                }
                states = next
                if boundaries.contains(pos) { break }   // 分词: the syllable must end here
            }
            // 简拼: an initial standing for a whole syllable (zh / ch / sh count as one initial); typed keys only, and
            // only when no vowel follows — "nh" is 你好, while in "ni" the n simply starts a spelled-out syllable.
            // R129/R130 (九宫格): completely disabled whenever the composition uses T9 (`!keypad`), including after
            // locking an earlier syllable via the top pinyin bar.
            let t0 = taps[i]
            if !keypad, Self.initials.contains(t0.key), i + 1 < n {
                let k0 = t0.key
                func vowel(_ j: Int) -> Bool { j < n && !taps[j].group && Self.vowels.contains(taps[j].key) }
                func hasH(_ j: Int) -> Bool { j < n && !taps[j].group && taps[j].key == "h" }
                let spelledHere = best.values.contains { $0.kind == 0 && !$0.corrected && $0.end >= i + 2 }
                var ends: [(end: Int, head: String)] = []
                if !vowel(i + 1) { ends.append((end: i + 1, head: String(k0))) }
                if "zcs".contains(k0), i + 2 < n, hasH(i + 1), !vowel(i + 2), !boundaries.contains(i + 1) {
                    ends.append((end: i + 2, head: String(k0) + "h"))
                }
                let cost0 = abbreviationPenalty
                for (end, head) in ends {
                    // one initial between spelled-out syllables (bu g xiu) is more often a slip or an English word
                    // the keys also spell a whole syllable from here (s·hui inside shui): the abbreviation is the
                    // unlikely reading of letters typed in full
                    let cost = cost0 + (i > 0 && end < n ? midAbbreviationPenalty : 0)
                        + (spelledHere ? abbreviationOverlapPenalty : 0)
                    for id in trie.children[k0]?.below ?? [] {
                        // a lone z / c / s also stands for zh / ch / sh, as people abbreviate both
                        guard lexicon.syllables[Int(id)].hasPrefix(head) else { continue }
                        emit(Span(end: end, id: id, spatial: -cost, corrected: false, kind: 2))
                    }
                }
            }
            out[i] = best.values.sorted { $0.spatial > $1.spatial }
        }
        return out
    }

    // MARK: - Decode

    public func decode(_ taps: [Tap]) -> Result {
        // R132 (九宫格 + 双拼): keypad keys always spell 全拼 (abc / def … are letters of a spelled-out syllable, never a
        // 小鹤 two-key code). The user's saved scheme is untouched: the next 26-key input decodes as 小鹤 again.
        if scheme == .xiaohe, taps.contains(where: { $0.group }) {
            scheme = .quanpin
            defer { scheme = .xiaohe }
            return decodeInScheme(taps)
        }
        return decodeInScheme(taps)
    }

    /// Syllable boundaries after every picked (locked) 九宫格 syllable, in positions of `taps`.
    private func lockBoundaries(_ taps: [Tap]) -> Set<Int> {
        var b = Set<Int>()
        for (i, t) in taps.enumerated() where t.lockEnd && i + 1 < taps.count { b.insert(i + 1) }
        return b
    }

    private func decodeInScheme(_ taps: [Tap]) -> Result {
        // 小鹤双拼, plain: with an odd number of keys the last one is the initial of the next syllable, not yet finished.
        // The candidates first carry the reading on through it — what was decoded so far plus the likeliest syllable
        // that key starts (可以 + l → 可以了, 你好 + m → 你好吗), so a long sentence keeps flowing and space commits all
        // of it — then the candidates of the complete pairs alone, then the keys as typed.
        if scheme == .xiaohe, taps.count >= 3, taps.count % 2 == 1, !taps.contains(where: { $0.key == "'" }) {
            boundaries = []
            let n = taps.count
            let r = decodeLetters(Array(taps.dropLast()))
            let raw = String(taps.map { $0.key })
            var cands = r.candidates.filter { $0.tapCount > 0 && $0.score > -.infinity && !$0.isEnglish }
            let full = decodeLetters(taps)
            var ahead: [Candidate] = []
            if !(taps.last!.group) {
                let whole = full.candidates.filter { $0.tapCount == n && !$0.isEnglish && $0.score > -.infinity }
                // keep what the complete pairs already read (the next key must not rewrite it), when it can be kept
                if let lead = cands.first, lead.tapCount == n - 1 {
                    ahead = Array(whole.filter { $0.text.hasPrefix(lead.text) && $0.text.count > lead.text.count }.prefix(2))
                }
                if ahead.isEmpty { ahead = Array(whole.prefix(1)) }
                if let best = whole.first, (ahead.first == nil || best.score > ahead[0].score + 1.5) && !ahead.contains(where: { $0.text == best.text }) { ahead.insert(best, at: 0) }
            }
            cands.removeAll { c in ahead.contains { $0.text == c.text } }
            cands.insert(contentsOf: ahead, at: 0)
            // English words cover every key typed (ios → iOS): first when they lead the full reading, else second
            if englishEnabled, english != nil {
                for (k, c) in full.candidates.enumerated() where c.isEnglish && !cands.contains(where: { $0.text == c.text }) {
                    cands.insert(c, at: min(k == 0 ? 0 : 1, cands.count))
                }
            }
            cands.append(Candidate(text: raw, tapCount: n, syllables: [], corrected: false, score: -.infinity))
            return Result(candidates: cands, preedit: r.preedit + " " + String(taps.last!.key))
        }
        // 分词 (') taps only set syllable boundaries: decode the letters, then count the separators back into each
        // candidate's tapCount so committing a candidate removes them too.
        guard taps.contains(where: { $0.key == "'" }) else { boundaries = lockBoundaries(taps); return decodeLetters(taps) }
        var letters: [Tap] = []
        var orig = [0]                // orig[k]: original taps consumed once k letters are (with separators right after)
        boundaries = []
        for (i, t) in taps.enumerated() where t.key != "'" {
            if i > 0, taps[i - 1].key == "'", !letters.isEmpty { boundaries.insert(letters.count) }
            if let last = letters.last, last.lockEnd { boundaries.insert(letters.count) }
            letters.append(t)
            var end = i + 1
            while end < taps.count, taps[end].key == "'" { end += 1 }
            orig.append(end)
        }
        guard !letters.isEmpty else { return Result(candidates: [], preedit: String(repeating: "'", count: taps.count)) }
        let r = decodeLetters(letters)
        boundaries = []
        let cands = r.candidates.map { c -> Candidate in
            var m = Candidate(text: c.text, tapCount: orig[min(c.tapCount, orig.count - 1)], syllables: c.syllables,
                              corrected: c.corrected, score: c.score)
            m.intendedKeys = c.intendedKeys
            m.isEnglish = c.isEnglish
            return m
        }
        return Result(candidates: cands, preedit: r.preedit)
    }

    private func decodeLetters(_ taps: [Tap]) -> Result {
        guard !taps.isEmpty else { return Result(candidates: [], preedit: "") }
        let n = taps.count
        let spansFrom = spans(taps)
        // index: start tap -> syllable id -> spans
        // groups[i]: the syllables that can start at tap i, each with its readings; slot[i * S + id] finds one
        // (a flat table rather than a dictionary per position: no hashing in the innermost loops)
        let S = lexicon.syllables.count
        var groups = [[(id: UInt16, spans: [Span])]](repeating: [], count: n)
        var slot = [Int32](repeating: -1, count: n * S)
        for i in 0..<n {
            for sp in spansFrom[i] {
                let k = i * S + Int(sp.id)
                if slot[k] < 0 { slot[k] = Int32(groups[i].count); groups[i].append((sp.id, [sp])) }
                else { groups[i][Int(slot[k])].spans.append(sp) }
            }
        }

        // Edge buckets keyed by (start, end), each keeping its best `cap` words. `floor` is the score a new word must
        // beat once a bucket is full, checked before an edge is even built (most candidate words never get in).
        // flat arrays indexed by (start, end): `accepts` runs for nearly every lexicon word looked at, so no hashing
        let stride_ = n + 1
        var bucketList = [[Edge]](repeating: [], count: stride_ * stride_)
        var floorArr = [Double](repeating: -.infinity, count: stride_ * stride_ * 2)
        // 九宫格 input is far more ambiguous per key: keep more words per span (小鹤 4×, 全拼 2×)
        let keypad = taps.contains { $0.group }
        let wide = keypad ? (scheme == .xiaohe ? 4 : 2) : 1
        // 九宫格: every key is 3–4 letters, so a weak word (one the lexicon only lists, with no frequency of its own)
        // fits the keys far more often by accident than it is meant; there words need a little real weight
        let minWord = keypad ? t9MinWordScore : -Double.infinity
        @inline(__always) func cap(_ start: Int, _ syllables: Int) -> Int { (start == 0 ? (syllables == 1 ? 120 : 40) : 12) * wide }
        // a one-syllable word at the start may join a bucket while it holds fewer than 120; any other word, fewer than
        // its own cap — so each bucket has two bars, by the cap of the word asking
        @inline(__always) func fkey(_ start: Int, _ end: Int, _ syllables: Int) -> Int {
            (start * stride_ + end) * 2 + (start == 0 && syllables == 1 ? 1 : 0)
        }
        @inline(__always) func accepts(_ start: Int, _ end: Int, _ syllables: Int, _ score: Double) -> Bool {
            score > floorArr[fkey(start, end, syllables)]
        }
        func insert(_ e: Edge) {
            let key = e.start * stride_ + e.end
            var list = bucketList[key]
            bucketList[key] = []
            let c = cap(e.start, e.cuts.count)
            if list.count < c {
                list.append(e)
            } else {
                var minIdx = 0
                for j in 1..<list.count where list[j].score < list[minIdx].score { minIdx = j }
                if list[minIdx].score < e.score { list[minIdx] = e }
            }
            var low = -Double.infinity
            if list.count >= cap(e.start, 2) || list.count >= cap(e.start, 1) {
                low = .infinity
                for x in list where x.score < low { low = x.score }
            }
            if list.count >= cap(e.start, 2) { floorArr[fkey(e.start, e.end, 2)] = low }
            if list.count >= cap(e.start, 1) { floorArr[fkey(e.start, e.end, 1)] = low }
            bucketList[key] = list
        }

        // Match a syllable sequence (word) from a first span onwards; calls `found` for every complete chain.
        // Depth-first with one shared path (no arrays built per step); only a chain that may enter a bucket is copied.
        var cutBuf: [Int] = []
        var kindBuf: [UInt8] = []
        cutBuf.reserveCapacity(8); kindBuf.reserveCapacity(8)
        func chains(_ syl: (Int) -> UInt16, count L: Int, first: Span, base: Double,
                    found: (_ end: Int, _ spatial: Double, _ corrected: Bool, _ cuts: [Int], _ kinds: [UInt8]) -> Void) {
            cutBuf.removeAll(keepingCapacity: true); kindBuf.removeAll(keepingCapacity: true)
            cutBuf.append(first.end); kindBuf.append(first.kind)
            func walk(_ k: Int, _ pos: Int, _ sp: Double, _ corr: Bool) {
                if k == L {
                    // a word made only of abbreviations must be at least two syllables; one-syllable abbreviations are noise
                    if L == 1 && kindBuf[0] == 2 { return }
                    found(pos, sp, corr, cutBuf, kindBuf)
                    return
                }
                guard pos < n, kindBuf.last != 1 else { return }
                let si = slot[pos * S + Int(syl(k))]
                guard si >= 0 else { return }
                for s in groups[pos][Int(si)].spans {
                    cutBuf.append(s.end); kindBuf.append(s.kind)
                    walk(k + 1, s.end, sp + s.spatial, corr || s.corrected)
                    cutBuf.removeLast(); kindBuf.removeLast()
                }
            }
            walk(1, first.end, first.spatial, first.corrected)
        }

        /// Extend a multi-syllable missing-key word strictly through exact literal spans from `k = 2` onward.
        func walkExactTail(_ syl: (Int) -> UInt16, count L: Int, cut0: Int, kind0: UInt8, cut1: Int, kind1: UInt8,
                           sp12: Double, found: (_ end: Int, _ spatial: Double, _ cuts: [Int], _ kinds: [UInt8]) -> Void) {
            cutBuf.removeAll(keepingCapacity: true); kindBuf.removeAll(keepingCapacity: true)
            cutBuf.append(cut0); kindBuf.append(kind0)
            cutBuf.append(cut1); kindBuf.append(kind1)
            func walk(_ k: Int, _ pos: Int, _ sp: Double) {
                if k == L { found(pos, sp, cutBuf, kindBuf); return }
                guard pos < n else { return }
                let si = slot[pos * S + Int(syl(k))]
                guard si >= 0 else { return }
                for s in groups[pos][Int(si)].spans where s.kind == 0 && !s.corrected {
                    cutBuf.append(s.end); kindBuf.append(s.kind)
                    walk(k + 1, s.end, sp + s.spatial)
                    cutBuf.removeLast(); kindBuf.removeLast()
                }
            }
            walk(2, cut1, sp12)
        }

        // Only start words where a chain of syllables from the beginning can arrive, and from where one can
        // still reach the end (or stop early for a shorter candidate from position 0) — this skips the inside of
        // spelled-out syllables in 全拼 (the "hon" of "zhong").
        var reach = [Bool](repeating: false, count: n + 1)
        reach[0] = true
        // 中英混输 inside a sentence: an English word typed between Chinese words (woyong iphone dazi → 我用iPhone打字)
        // is one more word of the lattice, on the scale of the Chinese words (its frequency mapped onto the
        // lexicon's), paying for being English in Chinese mode; a word people write with capitals (iPhone, PPT,
        // WeChat) is typed on purpose and pays less. Full keyboard only, letters as typed. The keys after it are
        // reachable too, so the Chinese words that follow it are read.
        var englishEdges: [Edge] = []
        var foreignSpans = Set<Int>()
        let mixing = englishEnabled && mixedEnglish && english != nil && n >= 2 && !keypad
        var t9Mixing = englishEnabled && mixedEnglish && english != nil && keypad && n >= 5 && n <= 24 && !taps.contains(where: { $0.locked })
        let letters = mixing ? taps.map { $0.key.lowercased() } : []
        let t9Groups: [[UInt8]] = t9Mixing ? taps.map { t in
            t.group ? t.alternatives.compactMap { $0.key.lowercased().utf8.first }
                    : (t.key.lowercased().utf8.first.map { [$0] } ?? [])
        } : []
        // Do not chop a whole everyday English word (hello, thanks, sorry, please) into Chinese+acronym fragments
        if t9Mixing, let english, n <= 10,
           english.t9Exact(t9Groups, limit: 2).contains(where: { $0.zipf >= 4.4 }) {
            t9Mixing = false
        }
        for i in 0..<n where reach[i] {
            for sp in spansFrom[i] { reach[sp.end] = true }
            if scheme == .xiaohe && missingKeyEnabled && correctionEnabled && !keypad && i + 3 <= n { reach[i + 3] = true }
            if scheme == .xiaohe && transposeEnabled && correctionEnabled && i + 4 <= n { reach[i + 4] = true }
            if t9Mixing, let english {
                let maxLen = min(8, n - i)
                if maxLen >= 2 {
                    let has2KeyChinese = spansFrom[i].contains { $0.end == i + 2 && $0.kind == 0 }
                    for len in 2...maxLen where i > 0 || i + len < n {
                        if len == 2 && has2KeyChinese { continue }
                        let hits = english.t9Exact(Array(t9Groups[i..<(i + len)]), limit: 2)
                        for w in hits {
                            let cased = w.display != w.key
                            // In T9 mixed sentences, only inject well-known cased tokens (OK, iPhone, PPT, iOS, Wi-Fi, App, WeChat, PDF)
                            guard cased && w.zipf >= 4.2 else { continue }
                            let userBoost = user?.englishBonus(for: w.display) ?? 0
                            let sc = mixedA + mixedB * w.zipf - wordPenalty - (mixedPenalty + 2.5) + mixedCasedBonus + userBoost
                            englishEdges.append(Edge(start: i, end: i + len, score: sc, corrected: false, entry: -1, userText: w.display,
                                                     ids: [], cuts: [i + len], kinds: [0]))
                            reach[i + len] = true
                            break
                        }
                    }
                }
                continue
            }
            guard mixing, let english else { continue }
            var word = ""
            for j in i..<min(n, i + 16) {
                word += letters[j]
                let len = j - i + 1
                guard len >= 2, let w = english.exact(word) else { continue }
                let cased = w.display != w.key
                // two letters only for a capitalised word (OK); a plain word that is itself a valid syllable in the active
                // scheme (men, ban, shi in 全拼) is never English here; multi-syllable overlap pays more; rare loanwords
                // below cutoff pay rare penalty, while longer non-pinyin foreign spans (≥4 chars, syl == 0) keep protection down to zipf 3.2
                guard cased || len >= 3 else { continue }
                let syl = { () -> Int in
                    if scheme == .quanpin { return pinyinSyllables(word) }
                    let bytes = Array(word.utf8)
                    guard bytes.count >= 2, bytes.count % 2 == 0 else { return 0 }
                    for k in stride(from: 0, to: bytes.count, by: 2) {
                        let code = String(decoding: bytes[k..<k+2], as: UTF8.self)
                        if lexicon.codeToSyllables[code] == nil { return 0 }
                    }
                    return bytes.count / 2
                }()
                var cost = mixedPenalty
                if !cased {
                    if syl == 1 { continue }
                    if syl > 1 { cost += mixedPinyinPenalty }
                    let rareMin = (len >= 4 && syl == 0) ? min(mixedMinZipf, 3.2) : mixedMinZipf
                    if w.zipf < rareMin { cost += mixedRarePenalty }
                    // not when it is the tail of a longer word typed here (lack in slack)
                    else if syl == 0, !englishEdges.contains(where: { $0.end == j + 1 }) { cost -= mixedForeignBonus; foreignSpans.insert(i * 1024 + j + 1) }
                } else if len >= 3, syl == 0, !englishEdges.contains(where: { $0.end == j + 1 }) {
                    foreignSpans.insert(i * 1024 + j + 1)
                }
                // R127: caution when a greedy -s plural (e.g. "sheets") steals the initial "s" of a following Chinese syllable (e.g. "shao")
                if scheme == .quanpin, len >= 4, word.hasSuffix("s"), j + 1 < n,
                   let nextChar = letters[j + 1].first,
                   trie.children["s"]?.children[nextChar] != nil,
                   english.exact(String(word.dropLast())) != nil {
                    cost += 4.2
                }
                // R127: prevent 2-letter acronyms (UI, AI, HR) from hijacking single Xiaohe syllables (是, 爱, 好) inside sentences
                if scheme == .xiaohe && len == 2 && syl == 1 && word != "ok" {
                    cost += 3.5
                }
                let score = mixedA + mixedB * w.zipf - wordPenalty - cost + (cased ? mixedCasedBonus : 0)
                englishEdges.append(Edge(start: i, end: j + 1, score: score, corrected: false, entry: -1, userText: w.display,
                                         ids: [], cuts: [j + 1], kinds: [0]))
                reach[j + 1] = true
            }
        }

        /// Insert 2-syllable and optional 3+ syllable exact-tail edges for a Xiaohe missing-key follower pair.
        func insertMissingWord(first: UInt16, second: UInt16, start: Int, cut0: Int, kind0: UInt8,
                               cut1: Int, kind1: UInt8, sp12: Double, missingTail: Bool) {
            let follow = lexicon.followers(first: first, second: second)
            guard !follow.pairs.isEmpty || (missingTail && !follow.longer.isEmpty) else { return }
            let pairSp = sp12 - (foreignSpans.contains(start * 1024 + cut1) ? mixedSlipPenalty : 0)
            for idx in follow.pairs {
                let score = Double(lexicon.entry(idx).score) / 100
                if score < minWord { break }
                let base = score - wordPenalty
                guard accepts(start, cut1, 2, base + pairSp) else { break }
                insert(Edge(start: start, end: cut1, score: base + pairSp, corrected: true, entry: idx,
                            userText: nil, ids: [], cuts: [cut0, cut1], kinds: [kind0, kind1]))
            }
            if missingTail, !follow.longer.isEmpty {
                for idx in follow.longer {
                    let e = lexicon.entry(idx)
                    let score = Double(e.score) / 100
                    if score < minWord { break }
                    let third = Int(lexicon.syllable(e, 2))
                    guard slot[cut1 * S + third] >= 0 else { continue }
                    let base = score - wordPenalty
                    walkExactTail({ self.lexicon.syllable(e, $0) }, count: e.sylCount,
                                  cut0: cut0, kind0: kind0, cut1: cut1, kind1: kind1, sp12: pairSp) { end, sp, cuts, kinds in
                        guard accepts(start, end, cuts.count, base + sp) else { return }
                        insert(Edge(start: start, end: end, score: base + sp, corrected: true, entry: idx,
                                    userText: nil, ids: [], cuts: cuts, kinds: kinds))
                    }
                }
            }
        }

        // R127: Word-driven wide 1-edit neighbour table for 小鹤 (captures vertical/diagonal centre-key slips
        // across ANY syllable position of a 2–4 char lexicon word, with zero single-char noise).
        var wideSpans = [[Span]](repeating: [], count: n)
        var wideSlot = [Int32]()
        let useWideXiaohe = scheme == .xiaohe && correctionEnabled && !keypad && n >= 4
        if useWideXiaohe {
            wideSlot = [Int32](repeating: -1, count: n * S)
            for i in 0..<(n - 1) where reach[i] {
                let a = taps[i], b = taps[i + 1]
                let altsA = wideAlternatives(a), altsB = wideAlternatives(b)
                let la0 = altsA.first(where: { $0.key == a.key })?.logp ?? 0
                let lb0 = altsB.first(where: { $0.key == b.key })?.logp ?? 0
                var best: [UInt16: Span] = [:]
                func consider(_ ka: Character, _ la: Double, _ kb: Character, _ lb: Double) {
                    let ids = lexicon.syllables(forCode: ka, kb)
                    guard !ids.isEmpty else { return }
                    let s = spatialWeight * (la + lb) - correctionPenalty
                    for id in ids {
                        // skip if spansFrom[i] already holds this syllable at >= s
                        let si = slot[i * S + Int(id)]
                        if si >= 0, groups[i][Int(si)].spans.contains(where: { $0.end == i + 2 && $0.spatial >= s }) { continue }
                        if (best[id]?.spatial ?? -.infinity) < s {
                            best[id] = Span(end: i + 2, id: id, spatial: s, corrected: true, kind: 0, oneEdit: true)
                        }
                    }
                }
                for (ka, la) in altsA where ka != a.key { consider(ka, la, b.key, lb0) }
                for (kb, lb) in altsB where kb != b.key { consider(a.key, la0, kb, lb) }
                if !best.isEmpty {
                    let list = best.values.sorted { $0.spatial > $1.spatial }
                    wideSpans[i] = list
                    for (idx, sp) in list.enumerated() { wideSlot[i * S + Int(sp.id)] = Int32(idx) }
                }
            }
        }

        var swapEdges: [Edge] = []
        for i in 0..<n where reach[i] {
            // 跨音节换位 (小鹤): 词驱动 4 键跨界换位 (nhic → ni + hc = 你好)，支持 2–4 字词及词间边界耦合换位
            if scheme == .xiaohe, transposeEnabled, correctionEnabled, !keypad, i + 4 <= n {
                let a = taps[i], b = taps[i + 1], c = taps[i + 2], d = taps[i + 3]
                if !a.group, !b.group, !c.group, !d.group, b.key != c.key,
                   (a.alternatives.first?.logp ?? 0) > -0.25, (b.alternatives.first?.logp ?? 0) > -0.25,
                   (c.alternatives.first?.logp ?? 0) > -0.25, (d.alternatives.first?.logp ?? 0) > -0.25 {
                    let s1s = lexicon.syllables(forCode: a.key, c.key)
                    let s2s = lexicon.syllables(forCode: b.key, d.key)
                    if !s1s.isEmpty && !s2s.isEmpty {
                        let sp = -correctionPenalty - xiaoheTransposePenalty
                        let swapTag = UInt16(((i + 2) << 1) | 1)
                        for s1 in s1s {
                            for s2 in s2s {
                                let follow = lexicon.followers(first: s1, second: s2)
                                for idx in follow.pairs {
                                    let score = Double(lexicon.entry(idx).score) / 100
                                    if score < minWord { break }
                                    let base = score - wordPenalty
                                    guard accepts(i, i + 4, 2, base + sp) else { break }
                                    insert(Edge(start: i, end: i + 4, score: base + sp, corrected: true, entry: idx,
                                                userText: nil, ids: [], cuts: [i + 2, i + 4], kinds: [3, 3]))
                                }
                                if !follow.longer.isEmpty && i + 6 <= n {
                                    for idx in follow.longer {
                                        let e = lexicon.entry(idx)
                                        let score = Double(e.score) / 100
                                        if score < minWord { break }
                                        let third = Int(lexicon.syllable(e, 2))
                                        guard slot[(i + 4) * S + third] >= 0 else { continue }
                                        let base = score - wordPenalty
                                        walkExactTail({ self.lexicon.syllable(e, $0) }, count: e.sylCount,
                                                      cut0: i + 2, kind0: 3, cut1: i + 4, kind1: 3, sp12: sp) { end, tsp, cuts, kinds in
                                            guard accepts(i, end, cuts.count, base + tsp) else { return }
                                            insert(Edge(start: i, end: end, score: base + tsp, corrected: true, entry: idx,
                                                        userText: nil, ids: [], cuts: cuts, kinds: kinds))
                                        }
                                    }
                                }
                            }
                            // Inter-word boundary swap left half: single char ending at i + 2, emitting swapTag
                            for idx in lexicon.singles(s1).prefix(6) {
                                let score = Double(lexicon.entry(idx).score) / 100
                                if score < 7.5 { break }
                                swapEdges.append(Edge(start: i, end: i + 2, score: score - wordPenalty + sp, corrected: true,
                                                      entry: idx, userText: nil, ids: [], cuts: [i + 2], kinds: [3], swapOut: swapTag))
                            }
                            // Inter-word boundary swap left half: 2-syllable word starting at i - 2, ending at i + 2
                            if i >= 2 && reach[i - 2] {
                                for (s0, prevs) in groups[i - 2] {
                                    let follow0 = lexicon.followers(first: s0, second: s1)
                                    if !follow0.pairs.isEmpty {
                                        for p0 in prevs where p0.kind == 0 && !p0.corrected && p0.end == i {
                                            for idx in follow0.pairs.prefix(4) {
                                                let score = Double(lexicon.entry(idx).score) / 100
                                                if score < 8.5 { break }
                                                swapEdges.append(Edge(start: i - 2, end: i + 2, score: score - wordPenalty + p0.spatial + sp,
                                                                      corrected: true, entry: idx, userText: nil, ids: [],
                                                                      cuts: [i, i + 2], kinds: [0, 3], swapOut: swapTag))
                                            }
                                        }
                                    }
                                }
                            }
                        }
                        // Inter-word boundary swap right half: single char or multi-char word starting at i + 2, consuming swapTag
                        for s2 in s2s {
                            for idx in lexicon.singles(s2).prefix(6) {
                                let score = Double(lexicon.entry(idx).score) / 100
                                if score < 7.5 { break }
                                swapEdges.append(Edge(start: i + 2, end: i + 4, score: score - wordPenalty, corrected: true,
                                                      entry: idx, userText: nil, ids: [], cuts: [i + 4], kinds: [3], swapIn: swapTag))
                            }
                            if i + 6 <= n {
                                for (s3, thirds) in groups[i + 4] {
                                    let follow = lexicon.followers(first: s2, second: s3)
                                    if !follow.pairs.isEmpty {
                                        for t3 in thirds where t3.kind == 0 && !t3.corrected {
                                            for idx in follow.pairs.prefix(4) {
                                                let score = Double(lexicon.entry(idx).score) / 100
                                                if score < 8.5 { break }
                                                swapEdges.append(Edge(start: i + 2, end: t3.end, score: score - wordPenalty + t3.spatial,
                                                                      corrected: true, entry: idx, userText: nil, ids: [],
                                                                      cuts: [i + 4, t3.end], kinds: [3, 0], swapIn: swapTag))
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
            // 漏按一个键（小鹤 [1+2] 首音节漏按，词驱动）：首键补全为音节 + 紧随的精确两键音节，再向外延伸精确多字词。
            if missingKeyEnabled, correctionEnabled, scheme == .xiaohe, !keypad, i + 3 <= n,
               !taps[i].group, !taps[i + 1].group, !taps[i + 2].group {
                let keyChar = Character(taps[i].key.lowercased())
                let missingTail = i + 5 <= n
                var pool: ArraySlice<(id: UInt16, isFirst: Bool)>?
                for s2 in spansFrom[i + 1] where s2.kind == 0 && !s2.corrected && s2.end == i + 3 {
                    let candidates = pool ?? (keyToSyllables[keyChar] ?? []).prefix(missingKeyAlternatives)
                    pool = candidates
                    for (sid, isFirst) in candidates {
                        let sp1 = spatialWeight * (isFirst ? 0.0 : -0.4) - correctionPenalty - xiaoheMissingPenalty
                        insertMissingWord(first: sid, second: s2.id, start: i, cut0: i + 1, kind0: 4,
                                          cut1: i + 3, kind1: s2.kind, sp12: sp1 + s2.spatial, missingTail: missingTail)
                    }
                }
            }
            for first in spansFrom[i] {
                let firstEnd = first.end
                // a slip read into the letters of a foreign English token pays more
                let inForeign = first.kind >= 3 && foreignSpans.contains(i * 1024 + firstEnd)
                let fsp = first.spatial - (inForeign ? mixedSlipPenalty : 0)
                // Single characters (best first: stop at the first that no longer makes the cut). An abbreviation
                // (kind 2) or missing-initial span (kind 5) is never a one-character word.
                if first.kind != 2 && first.kind != 5 {
                    for idx in lexicon.singles(first.id) {
                        let base = Double(lexicon.entry(idx).score) / 100 - wordPenalty
                        guard accepts(i, firstEnd, 1, base + fsp) else { break }
                        insert(Edge(start: i, end: firstEnd, score: base + fsp, corrected: first.corrected, entry: idx,
                                    userText: nil, ids: [], cuts: [firstEnd], kinds: [first.kind]))
                    }
                }
                // Longer words only through the syllables that can start where this one ends (a half-typed syllable
                // is always the last, so it starts no longer word).
                for (sid, seconds) in first.kind != 1 && firstEnd < n ? groups[firstEnd] : [] {
                    let follow = lexicon.followers(first: first.id, second: sid)
                    // two-syllable words: each reading of the second syllable, the words best first
                    if !follow.pairs.isEmpty {
                        for s2 in seconds {
                            let pairInForeign = (first.kind >= 2 || s2.kind >= 2 || first.corrected || s2.corrected)
                                && foreignSpans.contains(i * 1024 + s2.end)
                            let sp = fsp + s2.spatial - (pairInForeign ? mixedSlipPenalty : 0)
                            let corr = first.corrected || s2.corrected
                            for idx in follow.pairs {
                                let score = Double(lexicon.entry(idx).score) / 100
                                if score < minWord { break }   // best first: the rest are weaker still
                                let base = score - wordPenalty
                                guard accepts(i, s2.end, 2, base + sp) else { break }
                                insert(Edge(start: i, end: s2.end, score: base + sp, corrected: corr, entry: idx, userText: nil,
                                            ids: [], cuts: [firstEnd, s2.end], kinds: [first.kind, s2.kind]))
                            }
                        }
                    }
                    // three syllables or more: walk the rest of the chain, from where a third syllable could start
                    if !follow.longer.isEmpty {
                        let thirds = seconds.compactMap { $0.kind == 1 || $0.end >= n ? nil : $0.end }
                        if thirds.isEmpty { continue }
                        for idx in follow.longer {
                            let e = lexicon.entry(idx)
                            if Double(e.score) / 100 < minWord { break }
                            let third = Int(lexicon.syllable(e, 2))
                            guard thirds.contains(where: { slot[$0 * S + third] >= 0 }) else { continue }
                            let base = Double(e.score) / 100 - wordPenalty
                            chains({ self.lexicon.syllable(e, $0) }, count: e.sylCount, first: first, base: base) { end, sp, corr, cuts, kinds in
                                guard accepts(i, end, cuts.count, base + sp) else { return }
                                insert(Edge(start: i, end: end, score: base + sp, corrected: corr, entry: idx, userText: nil,
                                            ids: [], cuts: cuts, kinds: kinds))
                            }
                        }
                    }
                }
                // 漏按一个键（小鹤，R5 方案第 2 项）：下一个音节只对上一个键——
                // 但前提是词库里真有这样一对词（followers），所以 span 数由词候选数决定，
                // 不是每个位置都生成，这正是上一轮朴素原型伤 extra.sentences 的原因。
                // 只在小鹤生效：小鹤每个音节两键，全拼单键本就是完整音节。
                if missingKeyEnabled, correctionEnabled, scheme == .xiaohe, !keypad,
                   first.kind == 0, !first.corrected, firstEnd < n, !taps[firstEnd].group {
                    let keyChar = Character(taps[firstEnd].key.lowercased())
                    let secondEnd = firstEnd + 1
                    let missingTail = secondEnd + 2 <= n
                    for (sid, isFirst) in (keyToSyllables[keyChar] ?? []).prefix(missingKeyAlternatives) {
                        let sp = spatialWeight * (isFirst ? 0.0 : -0.4) - correctionPenalty - xiaoheMissingPenalty
                        insertMissingWord(first: first.id, second: sid, start: i, cut0: firstEnd, kind0: first.kind,
                                          cut1: secondEnd, kind1: 4, sp12: fsp + sp, missingTail: missingTail)
                    }
                }

                if let user {
                    let now = Date().timeIntervalSince1970
                    for u in user.candidates(first: first.id) {
                        let L = u.ids.count
                        if first.kind == 2 && L == 1 { continue }
                        if first.kind == 1 && L > 1 { continue }
                        let decay = UserDictionary.recencyFactor(lastUsed: u.lastUsed, now: now)
                        let effCount = Double(u.count) * decay
                        let gain = L == 1 ? min(userCap / 4, userWeight * log(1 + effCount))
                                          : min(userCap, userWordBoost * decay + userWeight * log(1 + effCount))
                        let base = (u.lex.map { Double($0) / 100 } ?? userPhraseScore) - wordPenalty + gain
                        chains({ u.ids[$0] }, count: L, first: first, base: base) { end, sp, corr, cuts, kinds in
                            // a learned word's boost never pays for reading a key as a slip (it would take over
                            // readings the keys spell exactly)
                            if kinds.contains(where: { $0 >= 3 }) { return }
                            insert(Edge(start: i, end: end, score: base + sp, corrected: corr, entry: -1, userText: u.text,
                                        ids: u.ids, cuts: cuts, kinds: kinds))
                        }
                    }
                }
            }
            // R127: Word-driven wide 1-edit recovery (runs AFTER clean spans so we never overwrite a clean lexicon word on [i, end])
            if useWideXiaohe && i + 4 <= n {
                let wideMinWord = max(minWord, 8.2)
                @inline(__always) func hasCleanLexiconWord(_ start: Int, _ end: Int) -> Bool {
                    bucketList[start * stride_ + end].contains { !$0.corrected && $0.entry >= 0 && lexicon.entry($0.entry).score >= 650 }
                }
                let clean4 = hasCleanLexiconWord(i, i + 4)
                // Case A: 1st syllable in wideSpans[i], 2nd+ exact
                for w1 in wideSpans[i] {
                    let inForeign1 = foreignSpans.contains(i * 1024 + i + 2)
                    let fsp1 = w1.spatial - (inForeign1 ? mixedSlipPenalty : 0)
                    for (sid, seconds) in groups[i + 2] {
                        guard let s2 = seconds.first(where: { !$0.corrected && $0.kind == 0 && $0.end == i + 4 }) else { continue }
                        let follow = lexicon.followers(first: w1.id, second: sid)
                        let pairSp = fsp1 + s2.spatial - (foreignSpans.contains(i * 1024 + i + 4) ? mixedSlipPenalty : 0)
                        if !clean4 {
                            for idx in follow.pairs {
                                let score = Double(lexicon.entry(idx).score) / 100
                                if score < wideMinWord { break }
                                let base = score - wordPenalty
                                guard accepts(i, i + 4, 2, base + pairSp) else { break }
                                insert(Edge(start: i, end: i + 4, score: base + pairSp, corrected: true, entry: idx,
                                            userText: nil, ids: [], cuts: [i + 2, i + 4], kinds: [0, 0]))
                            }
                        }
                        if !follow.longer.isEmpty && i + 6 <= n {
                            for idx in follow.longer {
                                let e = lexicon.entry(idx)
                                let score = Double(e.score) / 100
                                if score < wideMinWord { break }
                                let third = Int(lexicon.syllable(e, 2))
                                guard slot[(i + 4) * S + third] >= 0 else { continue }
                                let base = score - wordPenalty
                                walkExactTail({ self.lexicon.syllable(e, $0) }, count: e.sylCount,
                                              cut0: i + 2, kind0: 0, cut1: i + 4, kind1: 0, sp12: pairSp) { end, sp, cuts, kinds in
                                    guard !hasCleanLexiconWord(i, end), accepts(i, end, cuts.count, base + sp) else { return }
                                    insert(Edge(start: i, end: end, score: base + sp, corrected: true, entry: idx,
                                                userText: nil, ids: [], cuts: cuts, kinds: kinds))
                                }
                            }
                        }
                    }
                }
                // Case B: 1st syllable exact, 2nd or 3rd/4th syllable wide 1-edit
                for first in spansFrom[i] where !first.corrected && first.kind == 0 && first.end == i + 2 {
                    // B1: 2nd syllable in wideSpans[i + 2]
                    for w2 in wideSpans[i + 2] {
                        let follow = lexicon.followers(first: first.id, second: w2.id)
                        let pairSp = first.spatial + w2.spatial - (foreignSpans.contains(i * 1024 + i + 4) ? mixedSlipPenalty : 0)
                        if !clean4 {
                            for idx in follow.pairs {
                                let score = Double(lexicon.entry(idx).score) / 100
                                if score < wideMinWord { break }
                                let base = score - wordPenalty
                                guard accepts(i, i + 4, 2, base + pairSp) else { break }
                                insert(Edge(start: i, end: i + 4, score: base + pairSp, corrected: true, entry: idx,
                                            userText: nil, ids: [], cuts: [i + 2, i + 4], kinds: [0, 0]))
                            }
                        }
                        if !follow.longer.isEmpty && i + 6 <= n {
                            for idx in follow.longer {
                                let e = lexicon.entry(idx)
                                let score = Double(e.score) / 100
                                if score < wideMinWord { break }
                                let third = Int(lexicon.syllable(e, 2))
                                guard slot[(i + 4) * S + third] >= 0 else { continue }
                                let base = score - wordPenalty
                                walkExactTail({ self.lexicon.syllable(e, $0) }, count: e.sylCount,
                                              cut0: i + 2, kind0: 0, cut1: i + 4, kind1: 0, sp12: pairSp) { end, sp, cuts, kinds in
                                    guard !hasCleanLexiconWord(i, end), accepts(i, end, cuts.count, base + sp) else { return }
                                    insert(Edge(start: i, end: end, score: base + sp, corrected: true, entry: idx,
                                                userText: nil, ids: [], cuts: cuts, kinds: kinds))
                                }
                            }
                        }
                    }
                    // B2: 1st & 2nd exact, 3rd or 4th syllable in wideSpans
                    if i + 6 <= n {
                        for (sid, seconds) in groups[i + 2] {
                            guard let s2 = seconds.first(where: { !$0.corrected && $0.kind == 0 && $0.end == i + 4 }) else { continue }
                            let follow = lexicon.followers(first: first.id, second: sid)
                            if follow.longer.isEmpty { continue }
                            let sp12 = first.spatial + s2.spatial
                            for idx in follow.longer {
                                let e = lexicon.entry(idx)
                                let L = e.sylCount
                                guard i + L * 2 <= n else { continue }
                                let score = Double(e.score) / 100
                                if score < wideMinWord { break }
                                var totalSp = sp12
                                var usedWide = false
                                var ok = true
                                var pos = i + 4
                                var cuts = [i + 2, i + 4]
                                let kinds = [UInt8](repeating: 0, count: L)
                                for k in 2..<L {
                                    let syl = Int(lexicon.syllable(e, k))
                                    let si = slot[pos * S + syl]
                                    if si >= 0, let exactS = groups[pos][Int(si)].spans.first(where: { !$0.corrected && $0.kind == 0 && $0.end == pos + 2 }) {
                                        totalSp += exactS.spatial
                                    } else if !usedWide {
                                        let wi = wideSlot[pos * S + syl]
                                        if wi >= 0 {
                                            totalSp += wideSpans[pos][Int(wi)].spatial
                                            usedWide = true
                                        } else { ok = false; break }
                                    } else { ok = false; break }
                                    pos += 2
                                    cuts.append(pos)
                                }
                                if ok && usedWide && !hasCleanLexiconWord(i, pos) {
                                    let base = score - wordPenalty
                                    if accepts(i, pos, L, base + totalSp) {
                                        insert(Edge(start: i, end: pos, score: base + totalSp, corrected: true, entry: idx,
                                                    userText: nil, ids: [], cuts: cuts, kinds: kinds))
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        // Flatten edges and index by end tap
        var edges: [Edge] = []
        var ending = [[Int]](repeating: [], count: n + 1)
        for list in bucketList {
            for e in list {
                ending[e.end].append(edges.count)
                edges.append(e)
            }
        }

        edges.reserveCapacity(edges.count + englishEdges.count + swapEdges.count + 1)
        for e in englishEdges { ending[e.end].append(edges.count); edges.append(e) }
        for e in swapEdges { ending[e.end].append(edges.count); edges.append(e) }
        // 句末多按: the last key, on its own, read as a slip after whatever the keys before it read (an empty word)
        if scheme == .quanpin, skipEnabled, tailSlipEnabled, correctionEnabled, n >= 3, reach[n - 1],
           !taps.contains(where: { $0.group }), taps[n - 1].key != "'" {
            let cost = skipCost(taps, n - 1) + correctionPenalty + tailSlipExtra
            ending[n].append(edges.count)
            edges.append(Edge(start: n - 1, end: n, score: -cost, corrected: true, entry: -1, userText: "", ids: [],
                              cuts: [n], kinds: [3]))
        }

        // K-best Viterbi over the word lattice (once unrestricted, once literal-only)
        struct Path { var score: Double; var edges: [Int]; var corrected: Bool; var swapOut: UInt16 = 0 }
        // the characters of each edge's word, decoded once (the language model reads them for every transition)
        var edgeChars = [[Character]?](repeating: nil, count: edges.count)
        func chars(_ ei: Int) -> [Character] {
            if let c = edgeChars[ei] { return c }
            let e = edges[ei]
            let c = Array(e.userText ?? lexicon.text(lexicon.entry(e.entry)))
            edgeChars[ei] = c
            return c
        }
        // per-context normalisation of the language model: on the full keyboard (九宫格 measured better without it)
        grammar?.massWeight = keypad ? 0 : contextNormalisation
        grammar?.resetMassBudget()
        /// The language-model score (and local word-pair transition boost) of word `ei` after `prev` (or `leftContext`).
        func link(_ prev: [Int], _ ei: Int) -> Double {
            guard edges[ei].userText?.isEmpty != true else { return 0 }
            var ctx: [Character] = []
            var k = prev.count - 1
            while ctx.count < 4 && k >= 0 {
                let c = chars(prev[k])
                if !c.isEmpty && !(scheme == .quanpin && c.count >= 4 && c.allSatisfy({ $0.isASCII })) {
                    ctx.insert(contentsOf: c, at: 0)
                }
                k -= 1
            }
            if ctx.count < 4 { ctx.insert(contentsOf: leftContext.suffix(4 - ctx.count), at: 0) }
            let wChars = chars(ei)
            var lift = 0.0
            if let grammar {
                let q = grammar.query(context: Array(ctx.suffix(3)), word: wChars)
                // a corrected word keeps the same baseline but only part of the lift above it
                let base = grammar.nonCollocationPenalty
                let gcf = scheme == .xiaohe ? (n % 2 == 1 ? xiaoheOddLengthGrammarFactor : xiaoheGrammarCorrectedFactor) : grammarCorrectedFactor
                lift = grammarWeight * (edges[ei].corrected ? base + gcf * (q - base) : q)
                // The model's counts are joint (how often context + word occur), so they already carry how common the
                // word is; the lexicon's frequency added on top counts that twice and lets 在 outvote 再 after 可以.
                // Where the model has the pair, part of the word's own frequency is taken back out.
                if unigramDiscount > 0, !keypad, q > base, !edges[ei].corrected, edges[ei].entry >= 0 {
                    lift -= unigramDiscount * (Double(lexicon.entry(edges[ei].entry).score) / 100 - unigramCenter)
                }
            }
            if let user, !edges[ei].corrected {
                lift += user.bigramBonus(after: ctx, word: wChars, weight: userBigramWeight, cap: userBigramCap)
            }
            return lift
        }
        let effLongBeam = scheme == .quanpin ? longBeam : min(longBeam, 6)
        let width = keypad ? (n >= 8 ? max(t9Beam, 28) : t9Beam) : ((n >= 6 && n <= 28) ? max(beam, effLongBeam) : beam)
        func bestPaths(literalOnly: Bool) -> [Path] {
            var paths = [[Path]](repeating: [], count: n + 1)
            paths[0] = [Path(score: 0, edges: [], corrected: false)]
            for j in 1...n {
                var cands: [Path] = []
                for ei in ending[j] {
                    let e = edges[ei]
                    if literalOnly && e.corrected { continue }
                    if j == n && e.swapOut != 0 { continue }
                    for p in paths[e.start] {
                        if p.swapOut != e.swapIn { continue }
                        cands.append(Path(score: p.score + e.score + link(p.edges, ei), edges: p.edges + [ei],
                                          corrected: p.corrected || e.corrected, swapOut: e.swapOut))
                    }
                }
                cands.sort { $0.score > $1.score }
                let keep = j == n && dedupeLastCharacter ? 2 * width : width
                if scheme == .quanpin && !literalOnly && !keypad && j < n && n >= 10 && n <= 28 && cands.count > keep {
                    // Reserve up to 4 beam slots for the best corrected partial paths on long sentences so a first-half
                    // correction survives to combine with a second-half error.
                    var kept = Array(cands.prefix(keep))
                    let corrCount = kept.reduce(0) { $0 + ($1.corrected ? 1 : 0) }
                    if corrCount < 4 {
                        let extraCorr = cands[keep...].filter { $0.corrected }.prefix(4 - corrCount)
                        if !extraCorr.isEmpty {
                            let replaceCount = min(extraCorr.count, max(0, kept.count - 4))
                            if replaceCount > 0 {
                                kept.replaceSubrange((kept.count - replaceCount)..<kept.count, with: extraCorr.prefix(replaceCount))
                            }
                        }
                    }
                    paths[j] = kept
                } else {
                    paths[j] = Array(cands.prefix(keep))
                }
            }
            return paths[n]
        }

        func text(_ e: Edge) -> String { e.userText ?? lexicon.text(lexicon.entry(e.entry)) }
        func ids(_ e: Edge) -> [UInt16] { e.entry >= 0 ? lexicon.syllableIDs(lexicon.entry(e.entry)) : e.ids }
        func keys(_ es: [Edge]) -> [Character] {
            guard es.allSatisfy({ $0.kinds.allSatisfy { $0 == 0 } }) else { return [] }
            return es.flatMap { e in ids(e).flatMap { Array(spelling(of: $0)) } }
        }
        func candidate(_ es: [Edge], tapCount: Int, corrected: Bool, score: Double) -> Candidate {
            var c = Candidate(text: es.map(text).joined(), tapCount: tapCount, syllables: es.flatMap(ids),
                              corrected: corrected, score: score)
            c.intendedKeys = keys(es)
            c.lastWordLength = es.last(where: { text($0) != "" }).map { text($0).count } ?? 0
            return c
        }

        var result: [Candidate] = []
        var resultEdges: [[Edge]] = []
        var seen = Set<String>()
        @inline(__always) func hasCorrectedProfanity(_ c: Candidate, _ es: [Edge]) -> Bool {
            guard c.corrected else { return false }
            if c.text.utf8.count <= 12,
               Self.adultUncensoredWords.contains(c.text) || Self.adultTabooChars.contains(c.text) { return true }
            for e in es where e.corrected {
                let w = text(e)
                if w.utf8.count <= 12,
                   Self.adultUncensoredWords.contains(w) || Self.adultTabooChars.contains(w) { return true }
            }
            return false
        }
        func add(_ c: Candidate, _ es: [Edge]) {
            if hasCorrectedProfanity(c, es) { return }
            if seen.insert(c.text).inserted { result.append(c); resultEdges.append(es) }
        }

        let full = bestPaths(literalOnly: false)
        var fullCands = full.map { p in (p.edges.map { edges[$0] }, p.corrected, p.score) }
        // as many whole readings as the beam alone gave before duplicates were set aside
        var shown = Set(full.prefix(width).map { p in p.edges.map { text(edges[$0]) }.joined() })
        for ei in ending[n] where edges[ei].start == 0 {
            fullCands.append(([edges[ei]], edges[ei].corrected, edges[ei].score + link([], ei)))
            shown.insert(text(edges[ei]))
        }
        fullCands.sort { $0.2 > $1.2 }
        /// The text before its last word, when that word is one character (the slip edge counts as no word).
        func stem(_ es: [Edge]) -> Substring? {
            guard let last = es.last(where: { text($0) != "" }), text(last).count == 1 else { return nil }
            let t = es.map(text).joined()
            return t.count >= 2 ? t.dropLast() : nil
        }
        var stems: [Substring: Int] = [:]
        var wholeAdded = 0
        func addWhole(_ es: [Edge], corrected: Bool, score: Double) {
            guard wholeAdded < shown.count else { return }
            let st = dedupeLastCharacter ? stem(es) : nil
            if let st, stems[st, default: 0] >= dedupeKeep { return }
            let before = result.count
            add(candidate(es, tapCount: n, corrected: corrected, score: score), es)
            if result.count > before {
                wholeAdded += 1
                if let st { stems[st, default: 0] += 1 }
            }
        }

        if let first = fullCands.first {
            addWhole(first.0, corrected: first.1, score: first.2)
            // Gboard-style: when the top choice was auto-corrected, offer the literal reading next.
            if first.1, correctionEnabled, let lit = bestPaths(literalOnly: true).first {
                let es = lit.edges.map { edges[$0] }
                let before = result.count
                add(candidate(es, tapCount: n, corrected: false, score: lit.score), es)
                if result.count > before, let st = stem(es) { stems[st, default: 0] += 1 }
            } else if !first.1, correctionEnabled, alternateMargin > 0,
                      let alt = fullCands.dropFirst().first(where: { $0.1 && $0.2 >= first.2 - alternateMargin }) {
                // and the other way round (R4): when the keys as typed lead, the best corrected reading close behind
                // them comes next — a key slipped onto a neighbour that spells something too (rfge 人格 for rfve 忍者)
                let before = result.count
                add(candidate(alt.0, tapCount: n, corrected: true, score: alt.2), alt.0)
                if result.count > before, let st = stem(alt.0) { stems[st, default: 0] += 1 }
            }
        }
        for c in fullCands.dropFirst() { addWhole(c.0, corrected: c.1, score: c.2) }

        // 中英混输: the letters as an English word (exact, then the likeliest completion), placed by score among
        // the readings that cover all the input — so "ok" leads with OK, while "de" still leads with 的.
        // R129: also supports T9 keypad mixed-English lookup (65 → OK, 467 → iOS, 474663 → iPhone, 43556 → hello).
        if englishEnabled, let english, n >= 2 {
            var extra: [Candidate] = []
            // short plain words (so, me, an…) mostly collide with pinyin being typed: they need more evidence
            let short = n == 2 ? 3.0 : n == 3 ? 1.5 : 0
            func score(_ w: EnglishLexicon.Word) -> Double {
                let base = w.display != w.key ? w.logp - englishPenalty + englishCasedBonus : w.logp - englishPenalty - short
                return base + (user?.englishBonus(for: w.display) ?? 0)
            }
            if keypad {
                // R132/R134: locking a multi-letter Chinese syllable (e.g. `ni` in `nihao`) suppresses English;
                // locking a single leading letter (e.g. `o` + `5` for OK, `i` + `6` + `7` for iOS) still allows English
                // when no full Chinese reading covers the keys.
                let lockedMultiLetterSyllable: Bool = {
                    var run = 0
                    for t in taps {
                        if t.locked { run += 1; if t.lockEnd && run >= 2 { return true }; if t.lockEnd { run = 0 } }
                        else { run = 0 }
                    }
                    return false
                }()
                let groups: [[UInt8]] = taps.map { t in
                    if t.group {
                        return t.alternatives.compactMap { $0.key.lowercased().utf8.first }
                    }
                    return t.key.lowercased().utf8.first.map { [$0] } ?? []
                }
                // Whether a Chinese reading covers every key, and whether the best of them is one real word of two or
                // more syllables (日期 for 7474): a cased English word (Siri) then comes second, not first.
                let chineseCovers = zip(result, resultEdges).contains { c, es in
                    c.tapCount == n && !c.isEnglish && !c.syllables.isEmpty &&
                    es.allSatisfy { $0.entry >= 0 || !$0.ids.isEmpty }
                }
                let chineseWordLeads: Bool = {
                    guard let first = result.first, !first.isEnglish, first.tapCount == n, first.syllables.count >= 2,
                          let es = resultEdges.first else { return false }
                    return es.count == 1
                }()
                let suppressEnglish = lockedMultiLetterSyllable || (taps.contains(where: { $0.locked }) && chineseCovers)
                for w in suppressEnglish ? [] : english.t9Exact(groups, limit: 8) {
                    let isCased = w.display != w.key
                    // R134: unlock everyday lowercase T9 English across 2–6+ keys (yes, bye, hi, go, no, good, cool,
                    // okay, nice, sorry, thanks, please, hello, bug, fix...) whenever no Chinese reading covers all
                    // keys, and allow ultra-common English in slot 2 even alongside a Chinese reading without letting
                    // obscure words (ibm, whom, MinIO) interfere.
                    let allow: Bool
                    if isCased {
                        allow = n == 2 ? w.zipf >= 4.0 : w.zipf >= 3.8
                    } else if !chineseCovers {
                        allow = (n == 2 && w.zipf >= 4.0) || (n == 3 && w.zipf >= 4.0) || (n >= 4 && w.zipf >= 4.0)
                    } else {
                        allow = (n == 2 && w.zipf >= 5.5) || (n == 3 && w.zipf >= 4.7) || (n >= 4 && w.zipf >= 4.6)
                    }
                    guard allow else { continue }
                    var c = Candidate(text: w.display, tapCount: n, syllables: [], corrected: false, score: score(w) - 4.0)
                    c.isEnglish = true
                    extra.append(c)
                }
                var enLead = 0
                for c in extra.sorted(by: { $0.score > $1.score }).prefix(2) {
                    if !seen.insert(c.text).inserted, let k = result.firstIndex(where: { $0.text == c.text }) {
                        result.remove(at: k); resultEdges.remove(at: k)
                    }
                    let isCased = c.text != c.text.lowercased()
                    // When no Chinese reading covers all keys, both cased (OK/iOS/iPhone) and everyday lowercase
                    // (yes/bye/good/cool/sorry/thanks/hello/hi/go) lead cleanly; when Chinese covers all keys,
                    // lowercase English stays in slot 2 so Chinese words/characters never lose #1.
                    var pos = !chineseCovers ? enLead : result.prefix(while: { $0.score >= c.score }).count
                    if !result.isEmpty, chineseCovers, !isCased { pos = max(pos, 1) }
                    // R132: two keys that spell a whole Chinese syllable (24 比/爱) keep it first; so does a real
                    // Chinese word spelled by all the keys (7474 日期 before Siri). OK / iOS / iPhone / Wi-Fi / WeChat /
                    // PPT / App still lead: no single Chinese word spells their keys.
                    if !result.isEmpty, (n == 2 && chineseCovers) || chineseWordLeads { pos = max(pos, 1) }
                    result.insert(c, at: pos)
                    resultEdges.insert([], at: pos)
                    if !chineseCovers && pos == enLead { enLead += 1 }
                }
            } else {
                let typed = String(taps.map { $0.key }).lowercased()
                // rare plain words (nih, hon…) are more likely pinyin being typed: only common ones, or ones written cased
                // two letters only for a word written with capitals (OK, PS): plain ones (sm, xx, hd) are 简拼 being typed
                if let w = english.exact(typed), w.display != w.key || (w.zipf >= 3.6 && n >= 3) {
                    var c = Candidate(text: w.display, tapCount: n, syllables: [], corrected: false, score: score(w))
                    c.isEnglish = true
                    extra.append(c)
                }
                if englishCompletions, n >= 3, let w = english.completion(typed) {
                    var c = Candidate(text: w.display, tapCount: n, syllables: [], corrected: false,
                                      score: score(w) - englishCompletionPenalty)
                    c.isEnglish = true
                    extra.append(c)
                }
                let hasUncorrectedChinese = result.contains { $0.tapCount == n && !$0.isEnglish && !$0.corrected && !$0.syllables.isEmpty }
                var enLead = 0
                for c in extra.sorted(by: { $0.score > $1.score }) {
                    // the same word read inside the sentence lattice (scored as one word among Chinese ones) gives way to
                    // this placement, which is how a whole-input English word is ranked
                    if !seen.insert(c.text).inserted, let k = result.firstIndex(where: { $0.text == c.text }) {
                        result.remove(at: k); resultEdges.remove(at: k)
                    }
                    let isCased = c.text != typed
                    var pos = (isCased && !hasUncorrectedChinese) ? enLead : result.prefix(while: { $0.score >= c.score }).count
                    // a short plain word never displaces a Chinese reading of the same keys (么 before "me")
                    // nor does a plain word that pinyin spells whole (zhang, women, bang → 张, 我们, 帮 first)
                    if !result.isEmpty, !isCased, n <= 3 || pinyinSyllables(typed) >= 1 { pos = max(pos, 1) }
                    result.insert(c, at: pos)
                    resultEdges.insert([], at: pos)
                    if isCased && !hasUncorrectedChinese && pos == enLead { enLead += 1 }
                }
            }
        }

        // R111 iOS System Text Replacement (UILexicon) & offline live date/time/weekday (rq/sj/xq)
        if !keypad, n >= 2 {
            let typedLower = String(taps.map { $0.key }).lowercased()
            if let expansion = supplementaryShortcuts[typedLower],
               !expansion.isEmpty,
               expansion.lowercased() != typedLower {
                if !seen.insert(expansion).inserted, let k = result.firstIndex(where: { $0.text == expansion }) {
                    result.remove(at: k); resultEdges.remove(at: k)
                }
                var sc = Candidate(text: expansion, tapCount: n, syllables: [], corrected: false,
                                   score: (result.first?.score ?? 0) + 10.0)
                sc.isEnglish = true
                result.insert(sc, at: 0)
                resultEdges.insert([], at: 0)
            }
            let liveTexts = Self.liveDateTimeCandidates(for: typedLower)
            if !liveTexts.isEmpty {
                var insertAt = min(1, result.count)
                for txt in liveTexts where seen.insert(txt).inserted {
                    var c = Candidate(text: txt, tapCount: n, syllables: [], corrected: false,
                                      score: (result.first?.score ?? 0) - 0.1)
                    c.isEnglish = true
                    result.insert(c, at: insertAt)
                    resultEdges.insert([], at: insertAt)
                    insertAt += 1
                }
            }
        }

        // R132 九宫格: the same two helpers, read from the keypad digits. A text replacement whose shortcut letters sit on
        // exactly these keys, and today's date / the time / the weekday once 日期 / 时间 / 星期 is the first reading of
        // their fully spelled keys (riqi 7474, shijian 7445426, xingqi 946474) — always second, never the first choice.
        if keypad, n >= 2, !taps.contains(where: { $0.locked || !$0.group }) {
            let digits = String(taps.map { $0.key })
            var insertAt = min(1, result.count)
            if let expansion = t9ShortcutIndex[digits], !seen.contains(expansion) {
                seen.insert(expansion)
                var sc = Candidate(text: expansion, tapCount: n, syllables: [], corrected: false,
                                   score: (result.first?.score ?? 0) - 0.05)
                sc.isEnglish = true
                result.insert(sc, at: insertAt)
                resultEdges.insert([], at: insertAt)
                insertAt += 1
            }
            if let first = result.first, let word = Self.t9LiveWords[first.text], Self.t9Code(word) == digits {
                for txt in Self.liveDateTimeCandidates(for: word) where seen.insert(txt).inserted {
                    var c = Candidate(text: txt, tapCount: n, syllables: [], corrected: false, score: first.score - 0.1)
                    c.isEnglish = true
                    result.insert(c, at: insertAt)
                    resultEdges.insert([], at: insertAt)
                    insertAt += 1
                }
            }
        }

        // R134 九宫格单键独立高频单字通道: 仅在 n == 1 且为九宫格数字键（2–9）或顶部拼音条单字母锁定时触发，
        // 按词频降序提供常见单字，解决单按 4/5/7/8/9 不出字与 2/3/6 只出 a/e/o 的问题，绝不影响 2+ 键路径。
        if keypad, n == 1, let t0 = taps.first {
            let singles = t9SingleKeyCharacters(tap: t0, limit: 24)
            if !singles.isEmpty {
                var newResult: [Candidate] = []
                var newEdges: [[Edge]] = []
                var newSeen = Set<String>()
                newResult.reserveCapacity(singles.count + 4)
                newEdges.reserveCapacity(singles.count + 4)
                for s in singles where newSeen.insert(s.text).inserted {
                    newResult.append(Candidate(
                        text: s.text,
                        tapCount: 1,
                        syllables: [s.id],
                        corrected: false,
                        score: Double(s.score) / 100 - wordPenalty
                    ))
                    newEdges.append([])
                }
                for idx in result.indices where !result[idx].isEnglish && newSeen.insert(result[idx].text).inserted {
                    newResult.append(result[idx])
                    newEdges.append(resultEdges[idx])
                }
                result = newResult
                resultEdges = newEdges
                seen = newSeen
            }
        }

        // R133/R134 九宫格独立纯首字母简拼兜底通道: 仅在 2–4 键全未锁定、且当前按键无法拼出合法全拼字/词（或仅拼出极低分碎字）
        // 且首位非英文时触发，最多提供 2 条超高频整词；只要已有合法全拼读法（如 64 你、426 好、9466 中、5394 可以），
        // 绝不往候选栏插入首字母短语，把前排完整留给真正的同音字/同音词。
        var t9AcronymLeadsPreedit: String? = nil
        let hasFullEnglish = result.contains { $0.tapCount == n && $0.isEnglish }
        if keypad, t9InitialAcronymsEnabled, (2...4).contains(n),
           taps.allSatisfy({ $0.group && !$0.locked && $0.key >= "2" && $0.key <= "9" }),
           !hasFullEnglish {
            let digits = String(taps.map { $0.key })
            let acronyms = t9PureInitialAcronyms(digits: digits)
            if !acronyms.isEmpty {
                let firstIsFullChinese = result.first.map { $0.tapCount == n && !$0.isEnglish && !$0.syllables.isEmpty } ?? false
                let firstIsSingleWord = (resultEdges.first?.count ?? 0) == 1
                let bestAcronymScore = Double(acronyms[0].score) / 100 - wordPenalty
                let fullChineseCovers = firstIsFullChinese && (
                    n == 2 || firstIsSingleWord || (result.first?.score ?? -.infinity) >= bestAcronymScore - 12.0
                )
                if !fullChineseCovers {
                    var insertAt = 0
                    for a in acronyms where seen.insert(a.text).inserted {
                        let c = Candidate(
                            text: a.text,
                            tapCount: n,
                            syllables: a.ids,
                            corrected: false,
                            score: Double(a.score) / 100 - wordPenalty
                        )
                        result.insert(c, at: insertAt)
                        resultEdges.insert([], at: insertAt)
                        if insertAt == 0 {
                            t9AcronymLeadsPreedit = a.ids.compactMap { lexicon.syllables[Int($0)].first.map(String.init) }.joined(separator: " ")
                        }
                        insertAt += 1
                    }
                }
            }
        }

        // Words covering a shorter prefix of the input, longest first
        if n > 1 {
            for end in stride(from: n - 1, through: 1, by: -1) {
                // a word on its own never reads a key as a slip: picked from the strip it would swallow the next
                // word's first key (我们回 taking the j of jin)
                let list = ending[end].filter { edges[$0].start == 0 && !edges[$0].kinds.contains(where: { $0 >= 3 }) }
                    .sorted { edges[$0].score > edges[$1].score }
                for ei in list {
                    let e = edges[ei]
                    add(candidate([e], tapCount: end, corrected: e.corrected, score: e.score), [e])
                }
            }
        }

        // R136 Full-Hanzi Single-Syllable Pass-Through: when all taps spell an exact single syllable, expose
        // every remaining renderable character of that syllable after the 120-cap lattice candidates so rare,
        // naming, dialect, and archaic characters remain 100% reachable with zero multi-syllable Viterbi cost.
        let exactSingleSpans = spansFrom[0]
            .filter { $0.end == n && $0.kind == 0 && !$0.corrected }
            .sorted { $0.spatial != $1.spatial ? $0.spatial > $1.spatial : syllableWeight[Int($0.id)] > syllableWeight[Int($1.id)] }
        if !exactSingleSpans.isEmpty {
            for sp in exactSingleSpans {
                let spellKeys: [Character] = keypad ? [] : Array(spelling(of: sp.id))
                for idx in lexicon.singles(sp.id) {
                    let e = lexicon.entry(idx)
                    let txt = lexicon.text(e)
                    guard !seen.contains(txt) else { continue }
                    var c = Candidate(text: txt, tapCount: n, syllables: [sp.id], corrected: false,
                                      score: Double(e.score) / 100 - wordPenalty + sp.spatial)
                    c.intendedKeys = spellKeys
                    c.lastWordLength = 1
                    add(c, [])
                }
            }
        }

        let raw = String(taps.map { $0.key })

        // Preedit: the top candidate's pinyin; abbreviations and a half-typed syllable shown as typed.
        var preedit = raw
        if let acrPreedit = t9AcronymLeadsPreedit {
            preedit = acrPreedit
        } else if let es = resultEdges.first, !es.isEmpty {
            var parts: [String] = []
            var cursor = 0
            for e in es {
                let sy = ids(e)
                for (k, cut) in e.cuts.enumerated() {
                    if e.kinds[k] == 0, k < sy.count {
                        parts.append(XiaoheScheme.display(lexicon.syllables[Int(sy[k])]))
                    } else {
                        parts.append(String(taps[cursor..<min(cut, n)].map { $0.key }))
                    }
                    cursor = cut
                }
            }
            if cursor < n { parts.append(String(taps[cursor...].map { $0.key })) }
            preedit = parts.joined(separator: " ")
        }
        // The letters as typed are always the last choice (Gboard offers the raw input too); for 九宫格 keys, whose
        // "letters" are digits, the pinyin read from them.
        let rawText = taps.contains(where: { $0.group }) ? preedit.replacingOccurrences(of: " ", with: "") : raw
        promoteUserPhrases(taps, &result)
        promoteChatAbbreviation(taps, &result)
        add(Candidate(text: rawText, tapCount: n, syllables: [], corrected: false, score: -.infinity), [])
        return Result(candidates: result, preedit: preedit)
    }

    /// The keys that spell a syllable in the current scheme.
    /// How common a syllable is: its most frequent single character's score (built on first use).
    private lazy var syllableWeight: [Int] = (0..<lexicon.syllables.count).map { sid in
        lexicon.singles(UInt16(sid)).map { Int(lexicon.entry($0).score) }.max() ?? Int(Int16.min)
    }

    /// R133: T9 digit index ('2'...'9' -> 0...7, else 255) of each syllable's first letter (lazy, ~414 bytes).
    private lazy var syllableInitialT9Index: [UInt8] = lexicon.syllables.map { syl in
        guard let first = syl.first else { return 255 }
        let d = Tap.t9Digit(first)
        guard let v = d.asciiValue, v >= 50, v <= 57 else { return 255 }
        return v - 50
    }

    /// R133: Syllable IDs grouped by initial-letter T9 digit (0...7 for '2'...'9'), sorted by syllableWeight descending.
    private lazy var t9SyllablesByInitialDigit: [[UInt16]] = {
        var buckets = [[UInt16]](repeating: [], count: 8)
        for (i, idx) in syllableInitialT9Index.enumerated() where idx < 8 {
            buckets[Int(idx)].append(UInt16(i))
        }
        for b in 0..<8 {
            buckets[b].sort { syllableWeight[Int($0)] > syllableWeight[Int($1)] }
        }
        return buckets
    }()

    private var t9SingleKeyCache: [Character: [(text: String, id: UInt16, score: Int16)]] = [:]

    /// R134 九宫格单键独立高频单字检索: supports raw T9 digits ('2'...'9') and single locked initial letters ('a'...'z').
    private func t9SingleKeyCharacters(tap: Tap, limit: Int = 24) -> [(text: String, id: UInt16, score: Int16)] {
        guard tap.group, !(tap.locked && tap.lockEnd) else { return [] }
        let cacheKey: Character
        let sids: [UInt16]
        if !tap.locked {
            guard tap.key >= "2", tap.key <= "9", let v = tap.key.asciiValue else { return [] }
            cacheKey = tap.key
            if let cached = t9SingleKeyCache[cacheKey] { return cached }
            sids = t9SyllablesByInitialDigit[Int(v - 50)]
        } else {
            guard let ch = tap.key.lowercased().first, ch >= "a", ch <= "z" else { return [] }
            cacheKey = ch
            if let cached = t9SingleKeyCache[cacheKey] { return cached }
            let d = Tap.t9Digit(ch)
            guard let v = d.asciiValue, v >= 50, v <= 57 else { return [] }
            sids = t9SyllablesByInitialDigit[Int(v - 50)].filter { lexicon.syllables[Int($0)].first == ch }
        }
        var top: [(text: String, id: UInt16, score: Int16)] = []
        top.reserveCapacity(limit + 1)
        var floorScore = Int16.min
        for sid in sids {
            for i in lexicon.singles(sid) {
                let e = lexicon.entry(i)
                if e.score <= floorScore && top.count >= limit { break }
                let txt = lexicon.text(e)
                if let existing = top.firstIndex(where: { $0.text == txt }) {
                    if e.score > top[existing].score {
                        top[existing] = (txt, sid, e.score)
                        top.sort { $0.score > $1.score }
                        if top.count >= limit { floorScore = top[limit - 1].score }
                    }
                    continue
                }
                top.append((txt, sid, e.score))
                top.sort { $0.score > $1.score }
                if top.count > limit { top.removeLast() }
                if top.count >= limit { floorScore = top[limit - 1].score }
            }
        }
        t9SingleKeyCache[cacheKey] = top
        return top
    }

    private var t9AcronymCache: [String: [(text: String, ids: [UInt16], score: Int16)]] = [:]

    /// R133/R134 独立九宫格纯首字母简拼检索: strictly matches `n`-syllable whole lexicon words whose initial letters sit on
    /// `digits[0..<n]` (2...4). Never mixes full-pinyin + initials, never fabricates multi-word strings, memoized.
    private func t9PureInitialAcronyms(digits: String) -> [(text: String, ids: [UInt16], score: Int16)] {
        if let cached = t9AcronymCache[digits] { return cached }
        let n = digits.count
        guard (2...4).contains(n) else { return [] }
        var dIdx: [UInt8] = []
        dIdx.reserveCapacity(n)
        for ch in digits {
            guard let v = ch.asciiValue, v >= 50, v <= 57 else { return [] }
            dIdx.append(v - 50)
        }
        let minScore: Int16 = n == 2 ? 1200 : (n == 3 ? 1050 : 900)
        let maxKeep = 2
        let d0 = Int(dIdx[0]), d1 = dIdx[1]
        let initTab = syllableInitialT9Index
        var top: [(text: String, ids: [UInt16], score: Int16)] = []
        top.reserveCapacity(maxKeep + 1)
        var floorScore = minScore

        func consider(entryIdx: Int, s1: UInt16, s2: UInt16) {
            let e = lexicon.entry(entryIdx)
            guard e.score >= floorScore else { return }
            let txt = lexicon.text(e)
            if let existing = top.firstIndex(where: { $0.text == txt }) {
                if e.score > top[existing].score {
                    top[existing] = (txt, n == 2 ? [s1, s2] : lexicon.syllableIDs(e), e.score)
                    top.sort { $0.score > $1.score }
                }
                return
            }
            let ids = n == 2 ? [s1, s2] : lexicon.syllableIDs(e)
            top.append((txt, ids, e.score))
            top.sort { $0.score > $1.score }
            if top.count > maxKeep { top.removeLast() }
            if top.count == maxKeep { floorScore = max(minScore, top[maxKeep - 1].score) }
        }

        for s1 in t9SyllablesByInitialDigit[d0] {
            lexicon.forEachFollower(first: s1) { s2, pairs, longer in
                guard initTab[Int(s2)] == d1 else { return }
                if n == 2 {
                    guard !pairs.isEmpty else { return }
                    var checked = 0
                    for i in pairs {
                        let sc = lexicon.entry(i).score
                        if sc < floorScore { break }
                        consider(entryIdx: i, s1: s1, s2: s2)
                        checked += 1
                        if checked >= 2 { break }
                    }
                } else {
                    guard !longer.isEmpty else { return }
                    for i in longer {
                        let e = lexicon.entry(i)
                        if e.sylCount > n { break }
                        guard e.sylCount == n else { continue }
                        if e.score < floorScore { break }
                        var ok = true
                        for k in 2..<n {
                            if initTab[Int(lexicon.syllable(e, k))] != dIdx[k] { ok = false; break }
                        }
                        if ok { consider(entryIdx: i, s1: s1, s2: s2) }
                    }
                }
            }
        }
        if t9AcronymCache.count >= 512 { t9AcronymCache.removeAll(keepingCapacity: true) }
        t9AcronymCache[digits] = top
        return top
    }

    /// 九宫格 拼音选择: the syllables the next keypad keys can spell (from the first keypad tap on), longest
    /// spelling first, then the most common — as the left column of a phone keypad IME offers. Choosing one turns
    /// those keys into its exact letters, so the rest of the input decodes around it.
    public func t9SyllableChoices(_ taps: [Tap], limit: Int = 30, top: Candidate? = nil) -> (start: Int, choices: [(text: String, keys: [Character], whole: Bool)]) {
        // picked (locked) syllables are not offered again: the choices start at the first keypad key still open
        guard let start = taps.firstIndex(where: { $0.group && !$0.locked }) else { return (taps.count, []) }
        var digits: [Character] = []
        for t in taps[start...] { if t.group && !t.locked { digits.append(t.key) } else { break } }
        var found: [(text: String, keys: [Character], len: Int, w: Int)] = []
        for (i, syl) in lexicon.syllables.enumerated() {
            // R132: always the 全拼 spelling (with 小鹤 chosen for the full keyboard, keypad keys still spell 全拼)
            let keys = Array(syl)
            guard !keys.isEmpty, keys.count <= digits.count else { continue }
            if zip(keys, digits).allSatisfy({ Tap.t9Digit($0.0) == $0.1 }) {
                found.append((XiaoheScheme.display(syl), keys, keys.count, syllableWeight[i]))
            }
        }
        found.sort { $0.len != $1.len ? $0.len > $1.len : $0.w > $1.w }
        var seen = Set<String>()
        var list = Array(found.filter { seen.insert($0.text).inserted }.prefix(limit).map { (text: $0.text, keys: $0.keys, whole: true) })
        // R132: the syllable the first candidate reads at this point comes first, so the highlighted pinyin is the
        // reading of the candidate space would type (怎么 for 93663: zen, not wen). Its index among the candidate's
        // syllables is the number of syllables picked before `start`.
        if let top, !top.isEnglish, top.tapCount > start {
            let k = taps[..<start].filter { $0.lockEnd }.count
            if k < top.syllables.count {
                let want = XiaoheScheme.display(lexicon.syllables[Int(top.syllables[k])])
                if let j = list.firstIndex(where: { $0.text == want }), j > 0 { list.insert(list.remove(at: j), at: 0) }
            }
        }
        // R130 (iOS 26 native parity): append the individual letters of the first keypad key (e.g. `j k l` on key 5,
        // `g h` on key 4) so the top horizontal pinyin bar appears immediately on the first tap and lets the user
        // lock a single leading letter cleanly.
        for alt in taps[start].alternatives {
            let s = String(alt.key)
            if list.count < limit, seen.insert(s).inserted {
                list.append((text: s, keys: [alt.key], whole: false))
            }
        }
        return (start, list)
    }

    // MARK: - 联想: what may come next after a commit

    /// Each character's readings (built once, on first use, from the lexicon's single characters).
    private var readingsOfChar: [Character: [UInt16]] = [:]
    /// Hand over a table built elsewhere (see `readingsTable`), so the decoder's thread never spends the time.
    public func setReadings(_ table: [Character: [UInt16]]) { if readingsOfChar.isEmpty { readingsOfChar = table } }
    private func readings(_ c: Character) -> [UInt16] {
        if readingsOfChar.isEmpty { readingsOfChar = Self.readingsTable(lexicon) }
        return readingsOfChar[c] ?? []
    }
    /// Every character's readings, from the lexicon's single characters (read-only: safe on any thread).
    public static func readingsTable(_ lexicon: Lexicon) -> [Character: [UInt16]] {
        var t: [Character: [UInt16]] = [:]
        for sid in 0..<lexicon.syllables.count {
            var i = lexicon.range(firstSyllable: UInt16(sid)).lowerBound
            let end = lexicon.range(firstSyllable: UInt16(sid)).upperBound
            while i < end {
                let e = lexicon.entry(i)
                if e.sylCount != 1 { break }   // a syllable's single characters come first in its run
                if let ch = lexicon.text(e).first { t[ch, default: []].append(UInt16(sid)) }
                i += 1
            }
        }
        return t
    }

    /// The lexicon's best score for a character on its own, in ln units.
    func charScore(_ c: Character) -> Double {
        var best = -Double.infinity
        for sid in readings(c).prefix(4) {
            for idx in lexicon.singles(sid) {
                let e = lexicon.entry(idx)
                if lexicon.text(e).first == c { best = max(best, Double(e.score) / 100); break }
            }
        }
        return best
    }
    public var predictionMinChar = 13.5

    /// The lexicon's best score for a two-character word, in ln units (nil: not a word it lists).
    func wordScore(_ a: Character, _ b: Character) -> Double? {
        var best: Int16?
        let text = String([a, b])
        for x in readings(a).prefix(4) { for y in readings(b).prefix(4) {
            if let v = lexicon.score(of: [x, y], text: text) { best = max(best ?? v, v) }
        } }
        return best.map { Double($0) / 100 }
    }

    /// 2026–2027 everyday, dining/leisure, Chinese culture, business, tech, and family continuations blended
    /// after user-learned continuations and ahead of older static N-gram tails.
    private static let modernContinuations: [String: [String]] = [
        // 社交 / 日常沟通
        "收到": ["谢谢", "好的", "马上", "辛苦了", "明白"],
        "好的": ["谢谢", "收到", "没问题", "马上", "辛苦了"],
        "辛苦": ["了", "啦", "大家", "你了"],
        "没事": ["不用", "啦", "的", "放心"],
        "晚安": ["好梦", "早点睡", "明天见", "啦"],
        "早安": ["早上好", "加油", "啦", "呀"],
        "恭喜": ["发财", "太棒了", "恭喜", "呀"],
        "哈哈": ["哈哈", "笑死", "太好笑了", "确实"],
        "谢谢": ["你", "啦", "大家", "老板", "辛苦了"],
        "不好意思": ["久等了", "麻烦你", "打扰了", "刚看到"],
        "没问题": ["好的", "收到", "交给我", "马上"],
        "刚看到": ["不好意思", "马上", "我看看", "消息"],
        // 吃喝玩乐 / 美食茶酒 / 出行打卡
        "火锅": ["底料", "安排", "走起", "约起来", "毛肚"],
        "奶茶": ["冰的", "少糖", "去冰", "半糖", "喝吗"],
        "咖啡": ["馆", "店", "拿铁", "美式", "走起"],
        "拿铁": ["冰的", "热饮", "燕麦", "生椰"],
        "早茶": ["虾饺", "走起", "点心", "约吗"],
        "烧烤": ["走起", "夜宵", "啤酒", "摊"],
        "夜宵": ["吃什么", "走起", "烧烤", "小龙虾"],
        "小龙虾": ["蒜蓉", "麻辣", "十三香", "走起"],
        "甜品": ["店", "双皮奶", "杨枝甘露", "提拉米苏"],
        "探店": ["打卡", "推荐", "攻略", "出片"],
        "打卡": ["圣地", "拍照", "出片", "成功"],
        "出片": ["率高", "绝了", "圣地", "攻略"],
        "氛围": ["感", "拉满", "很好", "绝了"],
        "音乐": ["节", "剧", "会", "厅"],
        "脱口秀": ["专场", "演出", "门票", "现场"],
        "演唱会": ["门票", "抢票", "现场", "内场"],
        "剧本": ["杀", "本子", "拼车", "推理"],
        "密室": ["逃脱", "拼车", "主题", "微恐"],
        "露营": ["装备", "地", "天幕", "走起"],
        "徒步": ["路线", "装备", "攻略", "爬山"],
        "骑行": ["路线", "绿道", "装备", "打卡"],
        "滑雪": ["场", "单板", "双板", "装备"],
        "温泉": ["酒店", "私汤", "民宿", "度假"],
        "民宿": ["推荐", "预订", "环境", "私汤"],
        "电影": ["票", "院", "推荐", "首映"],
        "展览": ["门票", "预约", "打卡", "美术馆"],
        "博物馆": ["预约", "门票", "讲解", "文创"],
        "市集": ["文创", "逛逛", "摊位", "周末"],
        "围炉": ["煮茶", "夜话", "烤橘子", "取暖"],
        // 中国传统文化 / 节气 / 非遗 / 诗词美学
        "立春": ["踏青", "咬春", "节气", "春卷"],
        "清明": ["假期", "踏青", "节气", "时节"],
        "端午": ["安康", "粽子", "假期", "龙舟"],
        "中秋": ["快乐", "月饼", "赏月", "团圆"],
        "冬至": ["快乐", "饺子", "汤圆", "进补"],
        "春节": ["快乐", "假期", "回家", "团圆"],
        "元宵": ["快乐", "汤圆", "花灯", "灯谜"],
        "非遗": ["文化", "传承", "技艺", "手作"],
        "汉服": ["穿搭", "写真", "马面裙", "体验"],
        "新中式": ["穿搭", "美学", "茶馆", "风格"],
        "国潮": ["品牌", "设计", "文创", "联名"],
        "国风": ["美学", "音乐", "插画", "设计"],
        "故宫": ["博物院", "文创", "门票", "红墙"],
        "敦煌": ["莫高窟", "壁画", "飞天", "文化"],
        "景德镇": ["陶瓷", "瓷器", "集市", "手作"],
        "紫砂": ["壶", "茶具", "泥料", "养壶"],
        "青花": ["瓷", "纹样", "釉下彩", "白瓷"],
        "苏绣": ["非遗", "针法", "工艺", "传承"],
        "书法": ["作品", "临摹", "楷书", "行书"],
        "国画": ["山水", "水墨", "工笔", "写意"],
        "古琴": ["曲", "演奏", "雅集", "减字谱"],
        "围棋": ["对弈", "段位", "定式", "手谈"],
        "茶道": ["礼仪", "美学", "功夫茶", "雅集"],
        "太极": ["拳", "养生", "八卦", "招式"],
        "八段": ["锦", "养生", "跟练", "晨练"],
        "艾灸": ["养生", "穴位", "祛湿", "理疗"],
        "诗词": ["歌赋", "大会", "赏析", "名句"],
        "红楼": ["梦", "人物", "诗词", "脂批"],
        "烟火": ["气", "人间", "气息", "绚烂"],
        "人间": ["烟火", "清欢", "值得", "清醒"],
        "岁月": ["静好", "如歌", "沉淀", "流转"],
        "知行": ["合一", "致远", "并进"],
        "厚德": ["载物", "笃行", "流光"],
        "匠心": ["独运", "精神", "手作", "打磨"],
        "春风": ["化雨", "得意", "十里", "拂面"],
        "山水": ["画", "之间", "田园", "清音"],
        "东方": ["美学", "韵味", "哲学", "意境"],
        "中式": ["美学", "庭院", "茶饮", "点心"],
        // 商业 / 创业 / 跨境电商 / 金融 / 职场管理
        "商业": ["模式", "计划", "闭环", "逻辑", "价值"],
        "现金": ["流", "储备", "回笼", "周转"],
        "毛利": ["率", "空间", "核算", "水平"],
        "转化": ["率", "漏斗", "路径", "提升"],
        "复购": ["率", "周期", "粘性", "拉新"],
        "留存": ["率", "分析", "曲线", "提升"],
        "客单": ["价", "提升", "分层"],
        "私域": ["流量", "运营", "转化", "社群"],
        "出海": ["品牌", "战略", "合规", "业务"],
        "跨境": ["电商", "物流", "支付", "合规"],
        "海外": ["仓", "市场", "渠道", "推广"],
        "供应": ["链", "商", "稳定", "成本"],
        "库存": ["周转", "预警", "清理", "补货"],
        "选品": ["逻辑", "策略", "调研", "测款"],
        "爆款": ["打造", "逻辑", "潜质", "清单"],
        "打样": ["确认", "进度", "费用", "寄出"],
        "质检": ["报告", "合格", "标准", "抽检"],
        "报价": ["单", "明细", "确认", "含税"],
        "合同": ["条款", "盖章", "签署", "审核"],
        "发票": ["抬头", "开具", "专票", "报销"],
        "预算": ["审批", "控制", "明细", "方案"],
        "融资": ["进度", "估值", "轮次", "方案"],
        "估值": ["逻辑", "模型", "区间", "合理"],
        "财报": ["数据", "分析", "预期", "季报"],
        "合规": ["审核", "认证", "要求", "风险"],
        "售后": ["服务", "退换", "保障", "处理"],
        "需求": ["评审", "文档", "变更", "排期"],
        "排期": ["计划", "确认", "节点", "紧张"],
        "灰度": ["发布", "测试", "放量", "观察"],
        "发你": ["了", "微信", "邮箱", "看看"],
        "开会": ["中", "了", "呢", "聊"],
        "确认": ["一下", "了", "没问题", "好了"],
        "安排": ["一下", "好了", "上", "妥当"],
        "下班": ["了", "后", "一起", "回家"],
        "加班": ["中", "到", "辛苦了", "呢"],
        "文档": ["发你", "链接", "更新了", "里"],
        "会议": ["纪要", "链接", "室", "改到"],
        "同步": ["一下", "给你", "进度", "了"],
        "对齐": ["一下", "进度", "需求", "颗粒度"],
        "复盘": ["一下", "总结", "会议", "报告"],
        "进度": ["怎么样", "同步", "正常", "更新"],
        // 网购 / 外卖 / 支付
        "快递": ["到了", "单号", "柜", "签收"],
        "外卖": ["到了", "还没", "放门口", "点了"],
        "转账": ["给你", "了", "收到", "备注"],
        "微信": ["发你", "转你", "联系", "群"],
        "扫码": ["付款", "点单", "进群", "一下"],
        "退款": ["了", "申请", "到账", "进度"],
        "运费": ["险", "多少", "包邮"],
        "下单": ["了", "吧", "成功", "了吗"],
        "拼单": ["吗", "一起", "还差"],
        "凑单": ["满减", "一下", "吗"],
        // 出行 / 生活
        "出发": ["了", "啦", "吧", "准备"],
        "到了": ["告诉我", "喊我", "吗", "门口"],
        "堵车": ["了", "严重", "晚点", "呢"],
        "高铁": ["站", "票", "晚点", "上"],
        "充电": ["宝", "桩", "线", "了"],
        "打车": ["过去", "回家", "方便", "吗"],
        "停车": ["场", "位", "费", "方便"],
        "导航": ["过去", "显示", "一下", "路线"],
        "机票": ["酒店", "买了", "降价", "改签"],
        "酒店": ["预订", "入住", "退房", "推荐"],
        // 2026–2027 AI / 科技 / 效率
        "提示": ["词", "一下", "信息"],
        "智能": ["体", "助手", "手机", "家居"],
        "大模型": ["推理", "应用", "时代", "接口"],
        "模型": ["推理", "效果", "版本", "参数"],
        "算力": ["中心", "不足", "芯片"],
        "开源": ["项目", "模型", "协议", "社区"],
        "直播": ["间", "带货", "回放", "开始"],
        "视频": ["号", "通话", "剪辑", "会议"],
        "智驾": ["系统", "体验", "版本", "模式"],
        "工作": ["流", "群", "安排", "顺利"],
        // 2026–2027 现代生活情绪与消费
        "情绪": ["价值", "稳定", "低落"],
        "松弛": ["感", "一下"],
        "搭子": ["吗", "一起", "推荐"],
        "性价比": ["高", "很高", "不错", "拉满"],
        "体验": ["很好", "不错", "一下", "感"],
        "班味": ["太重", "十足", "散了"],
        // 家庭 / 育儿 / 健康
        "宝宝": ["睡了", "醒了", "乖", "辅食"],
        "体检": ["报告", "结果", "预约"],
        "多喝": ["热水", "点水", "温水"],
        "注意": ["安全", "休息", "保暖", "身体"],
        "早点": ["睡", "休息", "回家", "出发"],
        "辅食": ["机", "添加", "食谱", "碗"],
        "绘本": ["故事", "推荐", "共读"],
        // R116 高频成语 2+2 前后半段联想
        "一帆": ["风顺"],
        "万事": ["如意", "大吉", "顺遂"],
        "心想": ["事成"],
        "雪中": ["送炭"],
        "锦上": ["添花"],
        "脚踏": ["实地"],
        "实事": ["求是"],
        "循序": ["渐进"],
        "持之": ["以恒"],
        "坚持": ["不懈", "下去", "就是"],
        "精益": ["求精"],
        "全力": ["以赴", "支持"],
        "迫不": ["及待"],
        "豁然": ["开朗"],
        "恍然": ["大悟"],
        "游刃": ["有余"],
        "事半": ["功倍"],
        "未雨": ["绸缪"],
        "亡羊": ["补牢"],
        "络绎": ["不绝"],
        "蒸蒸": ["日上"],
        "焕然": ["一新"],
        "独具": ["匠心", "特色"],
        "栩栩": ["如生"],
        "一言": ["为定", "难尽", "不合"],
        "一诺": ["千金"],
        "理所": ["当然"],
        "毋庸": ["置疑"],
        "显而": ["易见"],
        "顺其": ["自然"],
        "相濡": ["以沫"],
        "同舟": ["共济"],
        "礼尚": ["往来"],
        "水落": ["石出"],
        "真相": ["大白", "是什么"],
        "铁证": ["如山"],
        "板上": ["钉钉"],
        "从容": ["不迫", "应对"],
        "临危": ["不乱"],
        "水泄": ["不通"],
        "车水": ["马龙"],
        "人山": ["人海"],
        "精打": ["细算"],
        "物美": ["价廉"],
        "货比": ["三家"],
        "赏心": ["悦目"],
        "流连": ["忘返"],
        "回味": ["无穷"],
        "意犹": ["未尽"],
        "轻松": ["惬意", "搞定", "一点"],
        // R117 广东 / 深圳 / 粤港澳大湾区一线都市联想
        "深圳": ["湾", "北站", "科技园", "前海", "天气"],
        "福田": ["口岸", "中心", "站", "车公庙"],
        "罗湖": ["口岸", "万象城", "东门"],
        "南山": ["科技园", "万象天地", "海岸城", "蛇口"],
        "宝安": ["机场", "壹方城", "西乡"],
        "前海": ["湾", "万象前海", "山姆"],
        "深中": ["通道"],
        "港珠": ["澳大桥"],
        "港澳": ["通行证", "大湾区", "签注"],
        "香港": ["西九龙", "账户", "公司", "过关"],
        "北上": ["消费", "港车"],
        "港车": ["北上"],
        "回南": ["天"],
        "龙舟": ["水", "赛"],
        "八号": ["风球"],
        "隆江": ["猪脚饭"],
        "干炒": ["牛河"],
        "豉汁": ["排骨"],
        "一盅": ["两件"],
        "社康": ["中心"],
        "一档": ["医保"],
        "押二": ["付一"],
        "菜鸟": ["驿站"],
        "人形": ["机器人"],
        "具身": ["智能"],
        "低空": ["经济"],
        "双清": ["包税"],
        "出口": ["退税"],
        // R119 everyday daily-driver continuations
        "登机": ["口", "牌"],
        "大床": ["房"],
        "亲子": ["房"],
        "顺丰": ["快递"],
        "扫地": ["机器人"],
        "珍珠": ["奶茶"],
        "生椰": ["拿铁"],
        "兰州": ["拉面"],
        "腾讯": ["会议"],
        "飞书": ["文档"],
        "报销": ["单"],
        "家长": ["群", "会"],
        "过敏性": ["鼻炎"],
        "甲状腺": ["结节"],
        "蒙脱石": ["散"],
        "提前": ["还贷"],
        "个税": ["抵扣"],
        "五险": ["一金"],
        "七天": ["无理由"],
        "百亿": ["补贴"],
        "仅": ["退款"],
        "别": ["客气", "忘了", "着急", "担心", "熬夜"],
        // R120 living everyday IM & modal-particle continuations
        "可爱": ["捏", "呀"],
        "路上": ["小心"],
        "在路": ["上了"],
        "回头": ["聊", "联系"],
        "下次": ["一定"],
        "顶": ["不住了"],
        "绷": ["不住了"],
        "拿": ["快递"],
        "取": ["外卖"],
        "扫": ["个码"],
        "转": ["个账"],
        "毛": ["茸茸"],
        "圆": ["滚滚"],
        "肉": ["嘟嘟"],
        "水": ["灵灵"],
    ]

    /// Next-word suggestions for the text before the cursor: what the language model has seen right after it (the
    /// longest context it knows first) — one character, or a two-character word the lexicon lists — best first.
    /// predbench (word boundaries of the sentence sets): the next word among the first six about one time in five.
    public func predictions(after context: [Character], limit: Int = 8) -> [String] {
        guard let grammar = predictionGrammar ?? grammar, let last = context.last, Grammar.isHan(last) else { return [] }
        _ = grammar
        var scored: [(String, Double)] = []
        for (t, v) in grammar.continuations(after: context, limit: 40) {
            let chars = Array(t)
            if chars.count == 2, (wordScore(chars[0], chars[1]) ?? -Double.infinity) < predictionMinWord { continue }   // filter fragments & rare words
            // a lone character must be one people type on its own often (的 我 了, not 歹 of 好歹)
            if chars.count == 1, charScore(chars[0]) < predictionMinChar { continue }
            var score = v
            // the user just finished a word (你好); a character that would rather pull its last character into a
            // word of its own (好像) misreads it
            if context.count >= 2, let joined = wordScore(last, chars[0]), joined >= predictionSplitWord,
               wordScore(context[context.count - 2], last) != nil {
                score -= predictionSplitPenalty
            }
            scored.append((t, score))
        }
        // what this user wrote after the same words before comes first
        var out = user?.continuations(after: context) ?? []
        // 2026–2027 modern everyday continuations (longest suffix match first: 4 -> 3 -> 2 chars)
        let maxSuffix = min(4, context.count)
        if maxSuffix >= 2 {
            for len in stride(from: maxSuffix, through: 2, by: -1) {
                let key = String(context.suffix(len))
                if let curated = Self.modernContinuations[key] {
                    for w in curated where !out.contains(w) { out.append(w) }
                    break
                }
            }
        }
        for (t, _) in scored.sorted(by: { $0.1 > $1.1 }) where !out.contains(t) { out.append(t) }
        out.removeAll { Self.adultUncensoredWords.contains($0) || Self.adultTabooChars.contains($0) }
        return Array(out.prefix(limit))
    }
    public var predictionMinWord = 7.2
    public var predictionSplitWord = 11.0
    public var predictionSplitPenalty = 3.0

    /// 自造词 first: a phrase of the user's own (one the lexicon does not have) whose keys are exactly what was typed —
    /// spelled out, or by its initials (zzx for 张梓萱) — leads the candidates; one the keys begin (mosuotai for
    /// 摸索台灯, past its first syllable) comes right after the first. The words the lexicon has compete as usual.
    private var syllablesByFirstKey: [Character: [UInt16]] = [:]
    private func promoteUserPhrases(_ taps: [Tap], _ result: inout [Candidate]) {
        guard let user, user.count > 0, let t0 = taps.first, t0.key != "'" else { return }
        if syllablesByFirstKey.isEmpty {
            for id in 0..<lexicon.syllables.count {
                if let c = spelling(of: UInt16(id)).first { syllablesByFirstKey[c, default: []].append(UInt16(id)) }
            }
        }
        let n = taps.count
        func matches(_ t: Tap, _ c: Character) -> Bool { t.group ? t.alternatives.contains { $0.key == c } : t.key == c }
        let firstKeys: [Character] = t0.group ? t0.alternatives.map { $0.key } : [t0.key]
        var exact: [(c: Candidate, count: Int)] = [], begun: [(c: Candidate, count: Int)] = []
        for k in firstKeys {
            for sid in syllablesByFirstKey[k] ?? [] {
                for u in user.candidates(first: sid) where u.lex == nil && u.ids.count >= 2 {
                    let spell = u.ids.map { Array(spelling(of: $0)) }
                    let full = spell.flatMap { $0 }
                    var kind = 0   // 1 exact, 2 initials, 3 begun
                    let isKeypad = taps.contains(where: { $0.group })
                    if full.count >= n, zip(taps, full).allSatisfy({ matches($0.0, $0.1) }) {
                        if full.count == n { kind = 1 } else if n > spell[0].count { kind = 3 }
                    } else if !isKeypad, scheme == .quanpin, n >= u.ids.count, n <= 2 * u.ids.count {
                        // initials, zh / ch / sh as one or two keys (full keyboard only; on T9 every key holds 3–4
                        // letters so initial-matching user phrases hijacks OK on 65 and pollutes full-pinyin single chars)
                        var pos = 0, ok = true
                        for sp in spell {
                            guard pos < n, matches(taps[pos], sp[0]) else { ok = false; break }
                            pos += 1
                            if sp.count > 1, sp[1] == "h", "zcs".contains(sp[0]), pos < n, matches(taps[pos], "h") { pos += 1 }
                        }
                        if ok, pos == n { kind = 2 }
                    }
                    guard kind > 0 else { continue }
                    var c = Candidate(text: u.text, tapCount: n, syllables: u.ids, corrected: false, score: result.first?.score ?? 0)
                    if kind == 1, !taps.contains(where: { $0.group }) { c.intendedKeys = full }
                    if kind == 3 { begun.append((c, u.count)) } else { exact.append((c, u.count)) }
                }
            }
        }
        guard !exact.isEmpty || !begun.isEmpty else { return }
        let lead = exact.sorted { $0.count > $1.count }.map { $0.c }
        // one the reading already leads with stays where it is
        let next = begun.sorted { $0.count > $1.count }.prefix(2).map { $0.c }.filter { lead.isEmpty ? $0.text != result.first?.text : true }
        let promoted = Set(lead.map { $0.text } + next.map { $0.text })
        result.removeAll { $0.tapCount == n && promoted.contains($0.text) }
        result.insert(contentsOf: lead, at: 0)
        result.insert(contentsOf: next, at: min(lead.isEmpty ? 1 : lead.count, result.count))
    }

    /// The keys of `taps` a corrected candidate stands for, aligned with its spelling (fewest key edits: a key read
    /// as another, one key too many, one left out; the last syllable may still be half typed): the syllables that
    /// changed, as typed and as meant. Nothing for 九宫格 keys, abbreviations or more than three edits.
    public func fixes(for c: Candidate, taps: [Tap]) -> [Fix] {
        guard c.corrected, !c.syllables.isEmpty, !c.isEnglish else { return [] }
        let used = taps.prefix(c.tapCount).filter { $0.key != "'" }
        guard !used.contains(where: { $0.group }) else { return [] }
        var typed = used.map { $0.key }
        let spells = c.syllables.map { Array(spelling(of: $0)) }
        var target: [Character] = [], owner: [Int] = []
        for (k, sp) in spells.enumerated() { target += sp; owner += Array(repeating: k, count: sp.count) }
        /// How far these keys are from the spelling (the last syllable may be half-typed).
        func distance(_ t: [Character]) -> Int {
            let n = t.count, m = target.count
            guard n > 0, m > 0 else { return Int.max }
            var prev = Array(0...m), cur = [Int](repeating: 0, count: m + 1)
            for i in 1...n {
                cur[0] = i
                for j in 1...m { cur[j] = min(prev[j - 1] + (t[i - 1] == target[j - 1] ? 0 : 1), prev[j] + 1, cur[j - 1] + 1) }
                swap(&prev, &cur)
            }
            return prev[max(m - spells.last!.count + 1, 1)...m].min() ?? Int.max
        }
        // 中英混输: the English words in the text were typed as they are — take their keys out, so only the pinyin is
        // aligned (我用iPhone打字 for woyongiphonedazii: zii→zi). A short word may also hide inside the pinyin (ok in
        // wokan…le ok): of every place the word's keys appear, the one that leaves the pinyin closest to its spelling.
        var latin: [String] = [], run = ""
        for ch in c.text { if ch.isASCII && ch.isLetter { run.append(ch) } else if !run.isEmpty { latin.append(run); run = "" } }
        if !run.isEmpty { latin.append(run) }
        if !latin.isEmpty, typed.count <= 90, target.count <= 120 {
            for w in latin {
                let lw = Array(w.lowercased())
                guard lw.count <= typed.count else { continue }
                var best: (at: Int, d: Int)?
                for at in 0...(typed.count - lw.count)
                where typed[at..<at + lw.count].map({ Character($0.lowercased()) }) == lw {
                    var rest = typed; rest.removeSubrange(at..<at + lw.count)
                    let dd = distance(rest)
                    if best == nil || dd < best!.d { best = (at, dd) }
                }
                if let b = best { typed.removeSubrange(b.at..<b.at + lw.count) }
            }
        }
        let n = typed.count, m = target.count
        guard n > 0, m > 0, n <= 90, m <= 120 else { return [] }
        // edit distance, typed (rows) against the spelling (columns)
        var d = [[Int]](repeating: [Int](repeating: 0, count: m + 1), count: n + 1)
        for i in 0...n { d[i][0] = i }
        for j in 0...m { d[0][j] = j }
        for i in 1...n { for j in 1...m {
            d[i][j] = min(d[i - 1][j - 1] + (typed[i - 1] == target[j - 1] ? 0 : 1), d[i - 1][j] + 1, d[i][j - 1] + 1)
        } }
        // the end of the spelling may be untyped (a half-typed last syllable): only inside the last syllable
        let lastStart = m - spells.last!.count
        var endJ = m
        for j in max(lastStart + 1, 1)...m where d[n][j] < d[n][endJ] { endJ = j }
        let cost = d[n][endJ]
        guard cost > 0, cost <= 3 else { return [] }
        // walk back: which keys went with which syllable, and which syllables changed
        var typedOf = [String](repeating: "", count: spells.count)
        var changed = [Bool](repeating: false, count: spells.count)
        var i = n, j = endJ
        while i > 0 || j > 0 {
            if i > 0, j > 0, d[i][j] == d[i - 1][j - 1] + (typed[i - 1] == target[j - 1] ? 0 : 1) {
                let k = owner[j - 1]
                typedOf[k] = String(typed[i - 1]) + typedOf[k]
                if typed[i - 1] != target[j - 1] { changed[k] = true }
                i -= 1; j -= 1
            } else if i > 0, d[i][j] == d[i - 1][j] + 1 {
                // a key too many: it goes with the syllable it was typed in (or after)
                let k = j > 0 ? owner[j - 1] : 0
                typedOf[k] = String(typed[i - 1]) + typedOf[k]
                changed[k] = true
                i -= 1
            } else {
                changed[owner[j - 1]] = true
                j -= 1
            }
        }
        var out: [Fix] = []
        var runningOffset = 0
        for k in spells.indices {
            if changed[k] {
                // a half-typed last syllable is shown as far as it was typed
                let meant = k == spells.count - 1 ? String(spells[k].prefix(endJ - lastStart)) : String(spells[k])
                if typedOf[k] != meant {
                    out.append(Fix(typed: typedOf[k], meant: meant, offset: latin.isEmpty ? runningOffset : nil))
                }
            }
            runningOffset += typedOf[k].count
        }
        return out
    }

    /// 简拼 that chat has settled on (nh 你好, xx 谢谢, hh 哈哈): typed as the whole input, that reading leads —
    /// unless the user has picked something else for these keys (what they learned stays first).
    public static let chatAbbreviations: [String: String] = [
        "nh": "你好", "xx": "谢谢", "hh": "哈哈", "nhm": "你好吗", "zml": "怎么了"
    ]
    private func promoteChatAbbreviation(_ taps: [Tap], _ result: inout [Candidate]) {
        guard scheme == .quanpin, !taps.contains(where: { $0.group }) else { return }
        let typed = String(taps.map { $0.key })
        // Algorithmic pure-'h' laughter shorthand (hhh -> 哈哈哈, hhhhh -> 哈哈哈哈哈) without >4-char lexicon bloat
        if typed.count >= 3, typed.count <= 8, typed.allSatisfy({ $0 == "h" }), let haId = lexicon.id(of: "ha") {
            let laugh = String(repeating: "哈", count: typed.count)
            if let top = result.first, let user, !top.syllables.isEmpty, user.contains(syllables: top.syllables, text: top.text) { return }
            if let existing = result.firstIndex(where: { $0.text == laugh }) {
                let c = result.remove(at: existing)
                result.insert(c, at: 0)
            } else {
                let c = Candidate(text: laugh, tapCount: typed.count, syllables: [UInt16](repeating: haId, count: typed.count),
                                  corrected: false, score: (result.first?.score ?? 0) + 1.0)
                result.insert(c, at: 0)
            }
            return
        }
        guard let want = Self.chatAbbreviations[typed],
              let k = result.firstIndex(where: { $0.text == want && $0.tapCount == taps.count }), k > 0 else { return }
        if let top = result.first, let user, !top.syllables.isEmpty, user.contains(syllables: top.syllables, text: top.text) { return }
        let c = result.remove(at: k)
        result.insert(c, at: 0)
    }

    public func spelling(of id: UInt16) -> String {
        let s = lexicon.syllables[Int(id)]
        return scheme == .xiaohe ? (XiaoheScheme.code(for: s) ?? "") : s
    }
}

public extension Decoder {
    /// The key sequence a candidate stands for (used to learn the personal touch offset).
    func keys(for candidate: Candidate) -> [Character] { candidate.intendedKeys }

    /// Offline live date / time / weekday candidates for rq/riqi, sj/shijian, xq/xingqi.
    static func liveDateTimeCandidates(for typedLower: String, now: Date = Date()) -> [String] {
        let cal = Calendar.current
        switch typedLower {
        case "rq", "riqi":
            let y = cal.component(.year, from: now)
            let m = cal.component(.month, from: now)
            let d = cal.component(.day, from: now)
            return [
                "\(y)年\(m)月\(d)日",
                String(format: "%04d-%02d-%02d", y, m, d),
            ]
        case "sj", "shijian":
            let h = cal.component(.hour, from: now)
            let mi = cal.component(.minute, from: now)
            return [String(format: "%02d:%02d", h, mi)]
        case "xq", "xingqi":
            let wd = cal.component(.weekday, from: now) // 1 = Sun ... 7 = Sat
            let names = ["日", "一", "二", "三", "四", "五", "六"]
            let ch = names[max(0, min(6, wd - 1))]
            return ["星期\(ch)", "周\(ch)"]
        default:
            return []
        }
    }
}
