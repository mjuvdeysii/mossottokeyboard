#!/usr/bin/env python3
"""
R119 Everyday 2026 Daily-Driver Vocabulary Expansion:
  1. Medical / Health / Pharmacy / Clinic (~79)
  2. Travel / High-Speed Rail / Flights / Hotels (~47)
  3. Food / Coffee / Milk Tea / Snacks / Fresh Produce (~70)
  4. Parenting / Family / Home Appliances & Services (~71)
  5. Workplace / Finance / E-Commerce / Everyday Apps (~51)
  6. AI / Tech / EV / Digital / Personal Finance (~54)
  7. Everyday Spoken Phrases, Politeness & Expressions (~65)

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
DATA_PATH = os.path.join(ROOT, "Tools", "data", "everyday_r119.tsv")


def main() -> int:
    if not os.path.exists(LEX_PATH):
        print(f"ERROR: lexicon not found at {LEX_PATH}", file=sys.stderr)
        return 1
    if not os.path.exists(DATA_PATH):
        print(f"ERROR: vocab list not found at {DATA_PATH}", file=sys.stderr)
        return 1

    before_bytes = os.path.getsize(LEX_PATH)
    scores, valid_syls = load_lexicon_v3(LEX_PATH)
    added, raised, skipped = 0, 0, 0

    with open(DATA_PATH, encoding="utf-8") as f:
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
            target = min(min_score, 885)
            if cur is None:
                scores[key] = target
                added += 1
            elif cur < target:
                scores[key] = target
                raised += 1

    write_lexicon(scores, LEX_PATH)
    if os.path.exists(CODES_PATH):
        os.remove(CODES_PATH)

    after_bytes = os.path.getsize(LEX_PATH)
    print(
        f"R119 everyday vocab applied: +{added} added, {raised} raised, {skipped} skipped "
        f"-> {len(scores)} entries ({(after_bytes - before_bytes) / 1024:+.1f} KB)"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
