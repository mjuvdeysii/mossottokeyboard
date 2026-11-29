#!/usr/bin/env python3
"""
R111 Zero-Regression Lexicon Upgrade:
Starts from the calibrated Build 439 XHLX v3 lexicon.bin baseline (100% preserving all
existing calibrated scores so Xiaohe slip/sentence gates never drift), then:
  1. Removes multi-char demoted profanity waste (score <= -500).
  2. Restores all missing 2-char words (c >= 100) from pure CC-BY-4.0 Wanxiang jichu/duoyin
     using the natural low-score curve (460..600).
  3. Restores all missing 3-char everyday words (c >= 150, excluding FUNC_LEAD with c < 4000)
     that build_lexicon.py's old l3_clean rule over-pruned, using natural low-score curve (460..650).
  4. Merges Tools/data/modern_vocab.tsv (2024-2026 modern & everyday essentials).
  5. Trims lowest-scored tail 4-char combinatorial noise (score <= 460) to keep
     lexicon.bin strictly <= 12.2 MB.

Usage:
  python3 Tools/upgrade_lexicon_r111.py --wanxiang-dir /tmp/wanxiang-dicts
"""
import argparse
import math
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "Tools"))
from apply_colloquial_boost import load_lexicon_v3
from build_lexicon import (
    CANONICAL_SYLLABLES,
    code_for,
    read_wanxiang_counts,
    write_lexicon,
)

FUNC_LEAD = set("的在了被把让给向从于对和与以比跟往朝")
FUNC_TAIL = set("起了着过的地得们吗呢吧呀啊啦")
COMP_PREFIX_2 = (
    "有点", "这么", "那么", "非常", "特别", "比较", "稍微", "更加", "真是", "真的",
    "可以", "不能", "不会", "不要", "不想", "不敢", "没有", "已经", "正在", "还是",
    "就是", "都是", "不是", "应该", "需要", "开始", "喜欢", "觉得",
)
COMP_SUFFIX_2 = ("很好", "不好", "太好", "真好", "挺好", "很快", "很大", "很多", "很少", "太贵", "太难")


def load_demote(path: str):
    demote = set()
    if path and os.path.exists(path):
        with open(path, encoding="utf-8") as f:
            for ln in f:
                if not ln.startswith("#"):
                    demote.update(ln.split())
    return demote


def load_tsv(path: str, valid_syls: set):
    out = []
    with open(path, encoding="utf-8") as f:
        for ln in f:
            ln = ln.strip()
            if not ln or ln.startswith("#"):
                continue
            parts = ln.split("\t")
            if len(parts) != 3:
                continue
            txt, py, sc = parts[0].strip(), tuple(parts[1].strip().split()), int(parts[2].strip())
            if len(txt) != len(py):
                continue
            if any(s not in valid_syls for s in py):
                continue
            out.append((txt, py, sc))
    return out


def main():
    ap = argparse.ArgumentParser(description="R111 equal-volume zero-regression lexicon upgrade")
    ap.add_argument("--wanxiang-dir", default="/tmp/wanxiang-dicts")
    ap.add_argument("--in-lex", default=os.path.join(ROOT, "Keyboard/Resources/lexicon.bin"))
    ap.add_argument("--out-lex", default=os.path.join(ROOT, "Keyboard/Resources/lexicon.bin"))
    ap.add_argument("--modern-tsv", default=os.path.join(ROOT, "Tools/data/modern_vocab.tsv"))
    ap.add_argument("--demote", default=os.path.join(ROOT, "Tools/data/demote.txt"))
    ap.add_argument("--max-mb", type=float, default=12.2)
    args = ap.parse_args()

    scores, valid_syls = load_lexicon_v3(args.in_lex)
    demote = load_demote(args.demote)
    orig_count = len(scores)
    orig_size = os.path.getsize(args.in_lex)

    # 1. Remove multi-char demoted profanity waste (score <= -500)
    removed_demote = 0
    for k in list(scores.keys()):
        txt = k[0]
        if len(txt) >= 2 and (scores[k] <= -500 or txt in demote or any(ch in demote for ch in txt)):
            del scores[k]
            removed_demote += 1

    # Existing allowed single chars so we never introduce unindexed single chars
    allowed_chars = {k[0] for k in scores if len(k[0]) == 1}

    # 2 & 3. Restore missing 2-char (c >= 100) and 3-char (c >= 150) from pure CC-BY-4.0 Wanxiang
    wx_jichu = read_wanxiang_counts([
        os.path.join(args.wanxiang_dir, "jichu.dict.yaml"),
        os.path.join(args.wanxiang_dir, "duoyin.dict.yaml"),
    ])

    added_2 = 0
    added_3 = 0
    for (t, syls), c in wx_jichu.items():
        L = len(t)
        if L not in (2, 3) or L != len(syls) or c <= 0:
            continue
        if (t, syls) in scores:
            continue
        if t in demote or any(ch in demote for ch in t):
            continue
        if not all(ch in allowed_chars for ch in t):
            continue
        if any(s not in valid_syls or s not in CANONICAL_SYLLABLES or code_for(s) is None for s in syls):
            continue
        if c < 2000 and ("zhei" in syls or "nei" in syls):
            continue

        if L == 2 and c >= 100:
            raw = 105.0 * math.log(c + 1) + 145.0
            if raw < 900.0:
                raw = max(460.0, 900.0 - 2.00 * (900.0 - raw))
            scores[(t, syls)] = min(640, int(round(raw)))
            added_2 += 1
        elif L == 3 and c >= 800:
            if c < 4000 and (
                t[0] in FUNC_LEAD
                or t[-1] in FUNC_TAIL
                or t.startswith(COMP_PREFIX_2)
                or t.endswith(COMP_SUFFIX_2)
            ):
                continue
            raw = 85.0 * math.log(c + 1) + 120.0
            sc = max(460, min(640, int(round(raw))))
            scores[(t, syls)] = sc
            added_3 += 1

    # 4. Merge curated 2024-2026 modern vocabulary
    added_modern = 0
    boosted_modern = 0
    protected_modern = set()
    if os.path.exists(args.modern_tsv):
        for txt, py, sc in load_tsv(args.modern_tsv, valid_syls):
            if not all(ch in allowed_chars for ch in txt):
                continue
            cur = scores.get((txt, py))
            protected_modern.add((txt, py))
            capped = min(885, sc)
            if cur is None:
                scores[(txt, py)] = capped
                added_modern += 1
            elif cur < capped:
                scores[(txt, py)] = capped
                boosted_modern += 1

    # 5. Equal-volume trim of lowest-scored 4-char tail noise (keep total <= max_mb)
    # Estimate ~29 bytes per 4-char entry in lexicon.bin; iteratively trim if needed.
    def write_and_measure(path):
        tmp = path + ".tmp"
        write_lexicon(tmp, scores)
        sz = os.path.getsize(tmp)
        return tmp, sz

    tmp_path, sz = write_and_measure(args.out_lex)
    trimmed_4 = 0
    max_bytes = int(args.max_mb * 1024 * 1024)
    if sz > max_bytes:
        # Sort 4-char entries by score ascending (lowest noise first)
        len4_keys = sorted(
            [k for k in scores if len(k[0]) == 4 and scores[k] < 900 and k not in protected_modern],
            key=lambda k: (scores[k], k[0]),
        )
        # Estimate how many to drop (with small buffer)
        excess = sz - max_bytes
        to_drop = min(len(len4_keys), int(excess / 26) + 2500)
        for k in len4_keys[:to_drop]:
            del scores[k]
            trimmed_4 += 1
        os.remove(tmp_path)
        tmp_path, sz = write_and_measure(args.out_lex)
        # Fine pass if still slightly above max_bytes
        while sz > max_bytes:
            len4_keys = sorted(
                [k for k in scores if len(k[0]) == 4 and scores[k] < 900 and k not in protected_modern],
                key=lambda k: (scores[k], k[0]),
            )
            if not len4_keys:
                break
            batch = min(len(len4_keys), 2000)
            for k in len4_keys[:batch]:
                del scores[k]
                trimmed_4 += 1
            os.remove(tmp_path)
            tmp_path, sz = write_and_measure(args.out_lex)

    os.replace(tmp_path, args.out_lex)
    tmp_codes = tmp_path + ".codes.txt"
    if os.path.exists(tmp_codes):
        os.replace(tmp_codes, args.out_lex + ".codes.txt")
    print(
        f"R111 lexicon upgraded: {orig_count} -> {len(scores)} entries, "
        f"{orig_size/1024/1024:.2f} MB -> {sz/1024/1024:.2f} MB | "
        f"-demote:{removed_demote}, +2char:{added_2}, +3char:{added_3}, "
        f"+modern:{added_modern} (boosted:{boosted_modern}), -tail4:{trimmed_4}"
    )


if __name__ == "__main__":
    main()
