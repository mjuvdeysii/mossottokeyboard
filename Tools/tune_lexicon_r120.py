#!/usr/bin/env python3
"""
R120 Living Everyday Chinese Expressions:
  1. Modern modal-particle expressions (可爱捏, 好滴, 好哒, 好嘞, 下午好, 吃了吗, 有空吗, 方便吗, 收到啦...)
  2. Everyday IM / family / couple chat phrases (我想你了, 路上小心, 下班了吗, 在路上了, 堵车了, 回头聊, 下次一定...)
  3. Emotional & aesthetic state expressions (离大谱, 救命啊, 顶不住了, 脚趾抠地, 好治愈, 很解压, 氛围感...)
  4. High-frequency daily actions (拿快递, 寄快递, 拆快递, 倒垃圾, 回消息, 发语音, 扫个码, 转个账, 凑个单...)
  5. Modern lifestyle & household/personal care (内核稳定, 错峰出行, 刷视频, 撸铁, 润唇膏, 柔顺剂, 湿厕纸...)
  6. Vivid everyday reduplicatives (毛茸茸, 圆滚滚, 肉嘟嘟, 水灵灵, 暖烘烘, 冰冰凉, 糯糯的...)

2-char spoken entries capped <= 760 and 3+ char entries capped <= 885 to preserve 66/66 Xiaohe & Quanpin gates.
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
DATA_PATH = os.path.join(ROOT, "Tools", "data", "living_everyday_r120.tsv")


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
            cap = 760 if len(word) <= 2 else 885
            target = min(min_score, cap)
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
        f"R120 living everyday vocab applied: +{added} added, {raised} raised, {skipped} skipped "
        f"-> {len(scores)} entries ({(after_bytes - before_bytes) / 1024:+.1f} KB)"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
