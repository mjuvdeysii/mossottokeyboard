#!/usr/bin/env python3
"""
R116 Idiom Expansion & Structural Anti-Noise Pruning ("成语做厚、碎话做净").

Applies two principled, mainstream-IME-grade lexicon upgrades to Keyboard/Resources/lexicon.bin:
  1. Structural + Ultra-Low-Floor Anti-Noise Pruning (3-char & 4-char only):
     - Keeps 100% of single characters (len=1), 2-char core words (len=2), and 5+ char entries.
     - Protects all curated idioms (Tools/data/idioms_r116.tsv), modern vocabulary
       (Tools/data/modern_vocab.tsv), and colloquial boosts (Tools/data/colloquial_boost.tsv).
     - Removes ultra-low flat-floor 3/4-char noise (score <= 470, e.g. 铵根离子, 穿搭搭配, 闭目休息).
     - Removes low-frequency (score < 650) 3/4-char compositional sentence fragments ("碎话")
       anchored by glue particles/pronouns (e.g. 挨个的, 不帅了, 诧异地问, 北京什么, 不要活在).
       Compositional phrases are still freely assembled by the Viterbi decoder + N-gram grammar.
  2. Curated Everyday Chinese Idioms Expansion (~1,200 unique high-frequency idioms):
     - Adds missing everyday idioms (万事如意, 一言为定, 同舟共济, 守株待兔, 水泄不通, 独具匠心,
       铁证如山, 从容不迫, 临危不乱, 义不容辞, 居安思危, etc.) and raises starved idioms
       (礼尚往来, 目不暇接, 爱莫能助, 自愧不如, 轻松惬意, etc.) to healthy Tier 1 (920) / Tier 2 (865–900)
       scores without ever lowering higher-scored entries.

Idempotent: safe to run repeatedly.
"""

import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
TOOLS = os.path.join(ROOT, "Tools")
sys.path.insert(0, TOOLS)

from apply_colloquial_boost import load_lexicon_v3  # noqa: E402
from build_lexicon import write_lexicon  # noqa: E402

LEX_PATH = os.path.join(ROOT, "Keyboard", "Resources", "lexicon.bin")
CODES_PATH = LEX_PATH + ".codes.txt"
IDIOMS_PATH = os.path.join(ROOT, "Tools", "data", "idioms_r116.tsv")
PROTECTED_FILES = [
    IDIOMS_PATH,
    os.path.join(ROOT, "Tools", "data", "modern_vocab.tsv"),
    os.path.join(ROOT, "Tools", "data", "colloquial_boost.tsv"),
]

# Structural fragment ("碎话") glue characters for low-frequency 3-char & 4-char entries (score < 650)
TAIL_GLUE = set("的了着过吗呢吧啊呀哦嘛么地得后前里中上下")
HEAD_GLUE = set("的了在把被给向从让对和与并将到比别才但也又还很太挺最更不没我你他她它这那什怎谁哪")
INNER_GLUE = set("的了地着我你他她它")
FLOOR_CUTOFF = 470
STRUCT_CUTOFF = 650


def load_tsv_words(path: str):
    out = []
    if not os.path.exists(path):
        return out
    with open(path, encoding="utf-8") as f:
        for ln in f:
            s = ln.strip()
            if not s or s.startswith("#"):
                continue
            parts = s.split("\t")
            if len(parts) >= 3:
                out.append((parts[0].strip(), tuple(parts[1].strip().split()), int(parts[2].strip())))
            elif len(parts) >= 1:
                out.append((parts[0].strip(), (), 0))
    return out


def is_structural_fragment(text: str) -> bool:
    if not text:
        return False
    if text[-1] in TAIL_GLUE or text[0] in HEAD_GLUE:
        return True
    if any(ch in INNER_GLUE for ch in text[1:-1]):
        return True
    if "什么" in text or "怎么" in text:
        return True
    return False


def main() -> int:
    if not os.path.exists(LEX_PATH):
        print(f"ERROR: lexicon not found at {LEX_PATH}", file=sys.stderr)
        return 1
    if not os.path.exists(IDIOMS_PATH):
        print(f"ERROR: idioms list not found at {IDIOMS_PATH}", file=sys.stderr)
        return 1

    before_bytes = os.path.getsize(LEX_PATH)
    scores, valid_syls = load_lexicon_v3(LEX_PATH)
    before_count = len(scores)

    protected_texts = set()
    for path in PROTECTED_FILES:
        for word, _, _ in load_tsv_words(path):
            protected_texts.add(word)

    # 1. Prune low-frequency 3-char & 4-char noise ("碎话")
    pruned_floor = 0
    pruned_struct = 0
    filtered = {}
    for (text, syls), sc in scores.items():
        L = len(syls)
        if L in (3, 4) and text not in protected_texts:
            if sc <= FLOOR_CUTOFF:
                pruned_floor += 1
                continue
            if sc < STRUCT_CUTOFF and is_structural_fragment(text):
                pruned_struct += 1
                continue
        filtered[(text, syls)] = sc

    # 2. Add / raise curated everyday idioms
    added = 0
    raised = 0
    skipped = 0
    for word, syls, min_score in load_tsv_words(IDIOMS_PATH):
        if not syls or len(word) != len(syls) or any(s not in valid_syls for s in syls):
            skipped += 1
            continue
        key = (word, syls)
        cur = filtered.get(key)
        if cur is None:
            filtered[key] = min_score
            added += 1
        elif cur < min_score:
            filtered[key] = min_score
            raised += 1

    if pruned_floor or pruned_struct or added or raised:
        write_lexicon(LEX_PATH, filtered)
        after_bytes = os.path.getsize(LEX_PATH)
        delta_mb = (after_bytes - before_bytes) / 1048576.0
        print(
            f"R116 applied: {before_count:,} -> {len(filtered):,} entries "
            f"(pruned_floor={pruned_floor:,}, pruned_struct={pruned_struct:,}; "
            f"idioms +{added} added, {raised} raised, {skipped} skipped) "
            f"| {before_bytes / 1048576.0:.2f} MB -> {after_bytes / 1048576.0:.2f} MB ({delta_mb:+.2f} MB)"
        )
    else:
        print(f"R116 already satisfied ({len(filtered):,} entries)")

    if os.path.exists(CODES_PATH):
        os.remove(CODES_PATH)
        print(f"Removed stray {CODES_PATH}")

    return 0


if __name__ == "__main__":
    raise SystemExit(main())
