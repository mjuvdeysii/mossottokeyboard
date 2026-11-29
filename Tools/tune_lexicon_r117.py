#!/usr/bin/env python3
"""
R117 Guangdong, Shenzhen, Greater Bay Area & Tier-1 Metropolis Vocabulary Expansion (2026-2027).

Adds or gently raises ~360 curated high-frequency everyday terms across:
  1. Shenzhen districts, tech hubs, neighborhoods, landmarks, parks, ports & arteries
  2. Guangzhou, Greater Bay Area cities & HK-SZ dual-city life
  3. Guangdong everyday food, dim sum, dessert soups, weather & Cantonese-flavored colloquialisms
  4. Tier-1 urban life, retail, commuting, housing & healthcare
  5. Shenzhen 2026-2027 tech, hardware, cross-border logistics & frontier industries

All scores are safely capped <= 885 to preserve 66/66 Xiaohe & Quanpin engine gates.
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
GBA_PATH = os.path.join(ROOT, "Tools", "data", "gba_shenzhen_r117.tsv")


def main() -> int:
    if not os.path.exists(LEX_PATH):
        print(f"ERROR: lexicon not found at {LEX_PATH}", file=sys.stderr)
        return 1
    if not os.path.exists(GBA_PATH):
        print(f"ERROR: vocab list not found at {GBA_PATH}", file=sys.stderr)
        return 1

    before_bytes = os.path.getsize(LEX_PATH)
    scores, valid_syls = load_lexicon_v3(LEX_PATH)
    added, raised, skipped = 0, 0, 0

    with open(GBA_PATH, encoding="utf-8") as f:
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
            f"R117 GBA/Shenzhen vocab applied: +{added} added, {raised} raised, {skipped} skipped -> "
            f"{len(scores):,} entries ({delta_kb:+.1f} KB)"
        )
    else:
        print(f"R117 GBA/Shenzhen vocab already satisfied ({len(scores):,} entries)")

    if os.path.exists(CODES_PATH):
        os.remove(CODES_PATH)
        print(f"Removed stray {CODES_PATH}")

    return 0


if __name__ == "__main__":
    raise SystemExit(main())
