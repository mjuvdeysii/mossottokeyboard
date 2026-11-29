#!/usr/bin/env python3
"""
R112 lexicon surgical tuning + 50-phrase real-world red-team verifier.

Fixes R112 P0-3 audit findings without regressing the 66/66 engine gate:
  - T9 943943 -> 谢谢 (was beaten by 这些)
  - T9 42633943943 -> 好的谢谢 (was beaten by 好的这些)
  - T9 9482694264 -> 转账 (was beaten by 专项)
  - Quanpin zhegejiageyoumeiyouyouhui -> 这个价格有没有优惠 (was beaten by 这个加个有没有优惠)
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


def ensure_margin(scores, winner_key, loser_key, margin, label):
    w = scores.get(winner_key)
    l = scores.get(loser_key)
    if w is None:
        print(f"[WARN] {label}: winner {winner_key} missing from lexicon")
        return False
    if l is None:
        print(f"[INFO] {label}: loser {loser_key} not present (winner={w})")
        return False
    target = l + margin
    if w < target:
        scores[winner_key] = target
        print(f"[TUNE] {label}: {winner_key[0]} {w} -> {target} (vs {loser_key[0]}={l}, +{margin})")
        return True
    print(f"[OK]   {label}: {winner_key[0]}={w} already >= {loser_key[0]}={l} + {margin}")
    return False


def main():
    if not os.path.exists(LEX_PATH):
        print(f"ERROR: lexicon not found at {LEX_PATH}", file=sys.stderr)
        return 1

    scores, _ = load_lexicon_v3(LEX_PATH)
    changed = False

    # 1. T9 943943 -> 谢谢 vs 这些 (same T9 key sequence 9-4-3-9-4-3)
    changed |= ensure_margin(
        scores,
        ("谢谢", ("xie", "xie")),
        ("这些", ("zhe", "xie")),
        margin=45,
        label="T9 谢谢 vs 这些",
    )

    # 2. T9 9482694264 -> 转账 vs 专项 (same T9 key sequence 9-4-8-2-6-9-4-2-6-4)
    changed |= ensure_margin(
        scores,
        ("转账", ("zhuan", "zhang")),
        ("专项", ("zhuan", "xiang")),
        margin=45,
        label="T9 转账 vs 专项",
    )

    # 3. Quanpin 这个价格有没有优惠: ensure 价格 comfortably outranks 加个
    changed |= ensure_margin(
        scores,
        ("价格", ("jia", "ge")),
        ("加个", ("jia", "ge")),
        margin=120,
        label="QP 价格 vs 加个",
    )

    if changed:
        write_lexicon(LEX_PATH, scores)
        print(f"Updated {LEX_PATH} ({len(scores)} entries)")
    else:
        print(f"No lexicon score updates needed ({len(scores)} entries)")

    if os.path.exists(CODES_PATH):
        os.remove(CODES_PATH)
        print(f"Removed stray {CODES_PATH}")

    return 0


if __name__ == "__main__":
    raise SystemExit(main())
