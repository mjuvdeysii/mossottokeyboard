#!/usr/bin/env python3
"""
R118 Adult Native-Speaker Baseline Vocabulary Expansion:
  1. Chinese historical figures, emperors, philosophers, poets, writers & scientists (~180)
  2. World historical figures, scientists, thinkers, artists & authors (~90)
  3. Chinese dynasties, historical events, classics & cultural literacy (~65)
  4. Chinese landmarks/mountains/rivers & major world cities (~95)
  5. Everyday core gap-fills (education, medical, civic, finance, science)

All scores safely capped <= 885 to preserve 66/66 Xiaohe & Quanpin engine gates.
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
CORE_PATH = os.path.join(ROOT, "Tools", "data", "culture_core_r118.tsv")


def main() -> int:
    if not os.path.exists(LEX_PATH):
        print(f"ERROR: lexicon not found at {LEX_PATH}", file=sys.stderr)
        return 1
    if not os.path.exists(CORE_PATH):
        print(f"ERROR: vocab list not found at {CORE_PATH}", file=sys.stderr)
        return 1

    before_bytes = os.path.getsize(LEX_PATH)
    scores, valid_syls = load_lexicon_v3(LEX_PATH)
    added, raised, skipped = 0, 0, 0

    with open(CORE_PATH, encoding="utf-8") as f:
        for ln in f:
            s = ln.strip()
            if not s or s.startswith("#"):
                continue
            parts = s.split("\t")
            if len(parts) < 3:
                continue
            word, py_str, min_score = parts[0].strip(), parts[1].strip(), int(parts[2].strip())
            syls = tuple(py_str.split())
            if len(word) != len(syls) or any(sy not in valid_syls for sy in syls):
                skipped += 1
                continue
            key = (word, syls)
            cur = scores.get(key)
            if cur is None:
                scores[key] = min_score
                added += 1
            elif cur < min_score:
                scores[key] = min_score
                raised += 1

    if added or raised:
        write_lexicon(LEX_PATH, scores)
        after_bytes = os.path.getsize(LEX_PATH)
        delta_kb = (after_bytes - before_bytes) / 1024.0
        print(
            f"R118 culture/core baseline applied: +{added} added, {raised} raised, {skipped} skipped -> "
            f"{len(scores):,} entries ({delta_kb:+.1f} KB)"
        )
    else:
        print(f"R118 culture/core baseline already satisfied ({len(scores):,} entries)")

    if os.path.exists(CODES_PATH):
        os.remove(CODES_PATH)
        print(f"Removed stray {CODES_PATH}")

    return 0


if __name__ == "__main__":
    raise SystemExit(main())
