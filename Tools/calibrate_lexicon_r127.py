#!/usr/bin/env python3
"""R127: Zero-Distortion Surgical Frequency Tier Separation for Keyboard/Resources/lexicon.bin.

Preserves 100% of all 402,692 entries (zero deletions: all 19,003 Xinhua single chars,
all 30,304 idioms, all adult/university/domain vocabulary).

Keeps ALL primary (py_rank == 0 and t9_rank == 0) multi-syllable words at their exact
R124 calibrated scores (zero distortion to sentence segmentation vs wordPenalty = 26.0),
while nudging secondary homophones (py_rank >= 1, score < 1180) and secondary T9 collisions
(t9_rank >= 1, score < 1110) monotonically onto 875..899 so the >= 900 daily core is clean
for both QWERTY and T9 without harming single-character or rare-word balance.

Usage:
  python3 Tools/calibrate_lexicon_r127.py [in_lexicon.bin] [out_lexicon.bin]
"""
import collections
import os
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
TOOLS = os.path.join(ROOT, "Tools")
sys.path.insert(0, TOOLS)

from apply_colloquial_boost import load_lexicon_v3  # noqa: E402
from build_lexicon import write_lexicon  # noqa: E402

T9_MAP = str.maketrans(
    "abcdefghijklmnopqrstuvwxyz",
    "22233344455566677778889999",
)


def t9_key(syls: tuple[str, ...]) -> str:
    return "".join(syls).translate(T9_MAP)


def query_gramcounts(lex_path: str, texts: list[str]) -> dict[str, float]:
    cli = "/tmp/engine-cli-r127"
    if not os.path.exists(cli):
        return {}
    probe_lex = os.path.join(ROOT, "Keyboard", "Resources", "lexicon.bin")
    if not os.path.exists(probe_lex):
        probe_lex = lex_path
    proc = subprocess.run(
        [cli, probe_lex, "gramcount"],
        input="\n".join(texts) + "\n",
        text=True,
        capture_output=True,
        check=True,
    )
    out: dict[str, float] = {}
    for line in proc.stdout.splitlines():
        parts = line.split("\t")
        if len(parts) == 2 and parts[1]:
            out[parts[0]] = float(parts[1])
    return out


def main() -> None:
    in_path = sys.argv[1] if len(sys.argv) > 1 else "/tmp/lexicon_r124_backup.bin"
    out_path = sys.argv[2] if len(sys.argv) > 2 else os.path.join(ROOT, "Keyboard", "Resources", "lexicon.bin")

    scores, _ = load_lexicon_v3(in_path)
    total_before = len(scores)

    multi_ge900 = [(k, v) for k, v in scores.items() if len(k[1]) >= 2 and v >= 900]
    multi_24 = [(k, v) for k, v in scores.items() if 2 <= len(k[1]) <= 4]
    texts = sorted({k[0] for k, _ in multi_24})
    gc = query_gramcounts(in_path, texts)

    by_py: dict[tuple[str, ...], list[tuple[tuple[str, tuple[str, ...]], int]]] = collections.defaultdict(list)
    by_t9: dict[str, list[tuple[tuple[str, tuple[str, ...]], int]]] = collections.defaultdict(list)
    for k, v in multi_ge900:
        by_py[k[1]].append((k, v))
        if 2 <= len(k[1]) <= 4:
            by_t9[t9_key(k[1])].append((k, v))

    py_rank: dict[tuple[str, tuple[str, ...]], int] = {}
    for syls, items in by_py.items():
        items.sort(key=lambda kv: (-kv[1], -gc.get(kv[0][0], -1.0), kv[0][0]))
        for r, (k, _) in enumerate(items):
            py_rank[k] = r

    t9_rank: dict[tuple[str, tuple[str, ...]], int] = {}
    for tk, items in by_t9.items():
        items.sort(key=lambda kv: (-kv[1], -gc.get(kv[0][0], -1.0), kv[0][0]))
        for r, (k, _) in enumerate(items):
            t9_rank[k] = r

    new_scores = dict(scores)
    kept_ge900 = 0
    demoted = 0
    boosted_conv = 0
    kept_entries: list[tuple[str, tuple[str, ...]]] = []

    # R128: Surgically boost primary (py_rank==0) <885 entries that have strong GramV2 attestation
    # (e.g. 星期几 175 -> 892) up to 885..895 (<900 so gateWords pool and homophone ranks stay 100% intact).
    best_by_py: dict[tuple[str, ...], int] = {}
    for k, v in multi_24:
        if v > best_by_py.get(k[1], -9999):
            best_by_py[k[1]] = v
    for k, v in multi_24:
        if v < 885 and v == best_by_py.get(k[1], -9999):
            g = gc.get(k[0], 0.0)
            L = len(k[1])
            if (L == 2 and g >= 11.0) or (L == 3 and g >= 16.5) or (L == 4 and g >= 18.2):
                new_scores[k] = 892
                boosted_conv += 1

    for k, v in multi_ge900:
        pr = py_rank.get(k, 0)
        tr = t9_rank.get(k, 0)
        has_gc = k[0] in gc
        if (pr >= 1 and v < 1055 and not has_gc) or (pr >= 1 and v < 1015) or (tr >= 1 and v < 1040 and not has_gc):
            mapped = max(885, min(899, int(round(885 + 14 * (v - 900) / 155.0))))
            new_scores[k] = mapped
            demoted += 1
        else:
            # Keep exact original R124 score — zero segmentation distortion
            kept_ge900 += 1
            kept_entries.append(k)

    assert len(new_scores) == total_before, f"Entry count changed: {total_before} -> {len(new_scores)}"

    k24 = [k for k in kept_entries if 2 <= len(k[1]) <= 4]
    u_py = len({k[1] for k in k24})
    u_t9 = len({t9_key(k[1]) for k in k24})
    print(f"Total entries preserved: {len(new_scores)}")
    print(f"Kept >=900 (exact R124 scores): {kept_ge900} (2-4 syls: {len(k24)}, unique_py: {u_py} ({100*u_py/max(1,len(k24)):.2f}%), unique_t9: {u_t9} ({100*u_t9/max(1,len(k24)):.2f}%))")
    print(f"Demoted to 885..899: {demoted} | Boosted GramV2 conversational <900: {boosted_conv}")

    write_lexicon(out_path, new_scores)
    print(f"Wrote calibrated lexicon -> {out_path}")


if __name__ == "__main__":
    main()
