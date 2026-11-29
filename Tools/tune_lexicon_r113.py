#!/usr/bin/env python3
"""
R113 2026–2027 modern everyday Chinese vocabulary boost.

Safely adds or gently raises 2026–2027 daily-life, AI/tech, workplace, shopping/delivery,
travel, lifestyle, and family/health terms in Keyboard/Resources/lexicon.bin while capping
newly added terms <= 880 to preserve the 66/66 engine gate and userword.inside stability.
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

# (word, space-separated pinyin syllables, minimum safe score <= 880)
MODERN_2027_TERMS = [
    # 2026-2027 AI & 科技效率
    ("智能体", "zhi neng ti", 860),
    ("提示词", "ti shi ci", 860),
    ("大模型", "da mo xing", 870),
    ("多模态", "duo mo tai", 850),
    ("具身智能", "ju shen zhi neng", 840),
    ("低空经济", "di kong jing ji", 840),
    ("工作流", "gong zuo liu", 850),
    ("知识库", "zhi shi ku", 850),
    ("端侧", "duan ce", 830),
    ("长文本", "chang wen ben", 840),
    ("算力", "suan li", 870),
    ("智驾", "zhi jia", 860),
    ("纯电", "chun dian", 850),
    ("增程", "zeng cheng", 850),
    ("超充", "chao chong", 850),
    ("固态电池", "gu tai dian chi", 840),
    ("开源模型", "kai yuan mo xing", 840),
    # 2026-2027 社交 / 情绪 / 现代生活
    ("情绪价值", "qing xu jia zhi", 870),
    ("松弛感", "song chi gan", 865),
    ("性价比", "xing jia bi", 880),
    ("质价比", "zhi jia bi", 845),
    ("饭搭子", "fan da zi", 855),
    ("旅游搭子", "lv you da zi", 840),
    ("搭子", "da zi", 860),
    ("班味", "ban wei", 850),
    ("去班味", "qu ban wei", 840),
    ("已读不回", "yi du bu hui", 855),
    ("秒回", "miao hui", 860),
    ("拉满", "la man", 860),
    ("硬控", "ying kong", 845),
    ("微醺", "wei xun", 855),
    ("露营", "lu ying", 875),
    ("骑行", "qi xing", 870),
    ("徒步", "tu bu", 870),
    ("普拉提", "pu la ti", 850),
    ("轻食", "qing shi", 860),
    ("低脂", "di zhi", 855),
    ("控糖", "kong tang", 855),
    ("早八", "zao ba", 855),
    ("摸鱼", "mo yu", 870),
    ("内卷", "nei juan", 870),
    ("躺平", "tang ping", 870),
    ("破防", "po fang", 860),
    ("上头", "shang tou", 865),
    ("真香", "zhen xiang", 860),
    ("避雷", "bi lei", 865),
    ("种草", "zhong cao", 865),
    ("拔草", "ba cao", 850),
    ("回购", "hui gou", 865),
    ("平替", "ping ti", 860),
    ("显眼包", "xian yan bao", 845),
    # 2026-2027 职场与日常高频短语
    ("复盘", "fu pan", 875),
    ("对齐", "dui qi", 870),
    ("闭环", "bi huan", 870),
    ("落地", "luo di", 875),
    ("辛苦了", "xin ku le", 880),
    ("没问题", "mei wen ti", 880),
    ("刚看到", "gang kan dao", 865),
    ("放门口", "fang men kou", 860),
    ("扫码点单", "sao ma dian dan", 855),
    ("运费险", "yun fei xian", 865),
    ("拼单", "pin dan", 860),
    ("凑单", "cou dan", 860),
    ("秒杀", "miao sha", 865),
    ("满减", "man jian", 865),
    # 高频消费平台与日常品牌
    ("视频号", "shi pin hao", 870),
    ("小红书", "xiao hong shu", 880),
    ("拼多多", "pin duo duo", 875),
    ("山姆", "shan mu", 870),
    ("盒马", "he ma", 870),
    ("瑞幸", "rui xing", 870),
    ("霸王茶姬", "ba wang cha ji", 855),
    ("喜茶", "xi cha", 870),
    ("蜜雪冰城", "mi xue bing cheng", 860),
    ("胖东来", "pang dong lai", 860),
    ("美团", "mei tuan", 875),
    ("饿了么", "e le me", 870),
    ("滴滴", "di di", 875),
    ("高德", "gao de", 870),
    ("支付宝", "zhi fu bao", 880),
    ("微信", "wei xin", 880),
    # 家庭 / 育儿 / 健康日常
    ("辅食", "fu shi", 870),
    ("绘本", "hui ben", 870),
    ("早教", "zao jiao", 870),
    ("夜灯", "ye deng", 865),
    ("奶瓶", "nai ping", 870),
    ("纸尿裤", "zhi niao ku", 865),
    ("安全座椅", "an quan zuo yi", 855),
    ("体检报告", "ti jian bao gao", 865),
    ("医保卡", "yi bao ka", 865),
    ("支原体", "zhi yuan ti", 855),
    ("充电宝", "chong dian bao", 875),
    ("充电桩", "chong dian zhuang", 870),
]


def main():
    if not os.path.exists(LEX_PATH):
        print(f"ERROR: lexicon not found at {LEX_PATH}", file=sys.stderr)
        return 1

    scores, valid_syls = load_lexicon_v3(LEX_PATH)
    added, raised, skipped = 0, 0, 0

    for word, py_str, min_score in MODERN_2027_TERMS:
        syls = tuple(py_str.split())
        if any(s not in valid_syls for s in syls):
            print(f"[SKIP] {word} ({syls}) — invalid syllable")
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
        print(f"R113 modern vocab applied: +{added} added, {raised} raised, {skipped} skipped -> {len(scores)} entries")
    else:
        print(f"R113 modern vocab already satisfied ({len(scores)} entries)")

    if os.path.exists(CODES_PATH):
        os.remove(CODES_PATH)
        print(f"Removed stray {CODES_PATH}")

    return 0


if __name__ == "__main__":
    raise SystemExit(main())
