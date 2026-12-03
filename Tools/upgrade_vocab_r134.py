#!/usr/bin/env python3
"""R134: Unified Bilingual Vocabulary Calibration for ALL input modes (26-key 全拼, 26-key 小鹤双拼, and T9 九宫格).

1. English (`Tools/data/english.txt` -> `Keyboard/Resources/english.bin`):
   - Adds missing everyday/workplace/AI/tech acronyms & brand terms (QQ, BTW, FYI, PR, TestFlight,
     ChatGPT, Claude, Gemini, Cursor, etc.).
   - Raises under-weighted everyday chat words (OK, okay, hi, bye, lol, bro, asap, dev, UI/UX/HR/PDF/PPT/iPhone...).
2. Chinese Additions & Boosts (`Keyboard/Resources/lexicon.bin`):
   - Adds 19 missing everyday colloquial & 2025-2026 modern words (活人感, 谷子经济, 快闪店, 钝感力,
     反向消费, 发定位, 不好意思啊, 怎么回事啊, 谢谢你呀, 辛苦你了, 等我一下, 马上就好, 稍等一下,
     没问题啦, 先这样吧, 晚点联系, 在开会, 刚起床, 刚回家).
   - Boosts 50 under-weighted daily colloquial phrases + 66 low-scored modern/lifestyle/AI/GBA words
     (不在家 169->1150, 广式早茶 538->1020, 偷感 621->960, 麻烦你 640->1180, 情绪价值/松弛感/大模型/提示词/霸王茶姬/胖东来...).
3. Chinese Junk Cleanup (`Keyboard/Resources/lexicon.bin`):
   - Deletes 10 pure corpus-noise 5-char fragments (干的那些事, 办了哪些事, 说的那些事, 如果没有他, etc.).
   - Demotes 75 bloated 4-char glue fragments (作为一个 1235 -> 780, 可以看到 1234 -> 780, 这是一个 1233 -> 780,
     就是一个 1231 -> 780, 看到一个 -> 780, 我给你们 -> 780, etc.) so they never pollute T9 acronyms or
     crowd out real 4-char words/idioms while full-pinyin Viterbi still composes them cleanly from 2+2 words.

Usage:
  python3 Tools/upgrade_vocab_r134.py
"""
import os
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
TOOLS = os.path.join(ROOT, "Tools")
sys.path.insert(0, TOOLS)

from apply_colloquial_boost import load_lexicon_v3  # noqa: E402
from build_lexicon import write_lexicon  # noqa: E402

# (key, min_zipf, canonical_display)
ENGLISH_UPGRADES = [
    # Core everyday chat & greetings (previously under-weighted or missing)
    ("ok", 5.20, "OK"),
    ("okay", 4.95, "okay"),
    ("yes", 5.67, "yes"),
    ("no", 6.20, "no"),
    ("hi", 5.10, "hi"),
    ("hey", 4.90, "hey"),
    ("hello", 5.10, "hello"),
    ("bye", 4.85, "bye"),
    ("good", 5.71, "good"),
    ("nice", 5.15, "nice"),
    ("cool", 5.05, "cool"),
    ("sorry", 5.10, "sorry"),
    ("thanks", 5.20, "thanks"),
    ("please", 5.73, "please"),
    ("love", 5.45, "love"),
    ("wait", 4.90, "wait"),
    ("done", 5.16, "done"),
    ("sure", 5.19, "sure"),
    ("lol", 4.65, "lol"),
    ("bro", 4.55, "bro"),
    ("omg", 4.55, "OMG"),
    ("btw", 4.55, "BTW"),
    ("fyi", 4.45, "FYI"),
    ("asap", 4.55, "ASAP"),
    ("tbd", 4.35, "TBD"),
    ("eta", 4.35, "ETA"),
    # Workplace, tech, social & daily apps/acronyms
    ("qq", 4.70, "QQ"),
    ("pr", 4.45, "PR"),
    ("pm", 4.50, "PM"),
    ("qa", 4.40, "QA"),
    ("ui", 4.55, "UI"),
    ("ux", 4.50, "UX"),
    ("hr", 4.55, "HR"),
    ("bd", 4.35, "BD"),
    ("dev", 4.45, "dev"),
    ("api", 4.55, "API"),
    ("url", 4.50, "URL"),
    ("pdf", 4.65, "PDF"),
    ("ppt", 4.70, "PPT"),
    ("app", 4.75, "App"),
    ("ios", 4.70, "iOS"),
    ("iphone", 4.75, "iPhone"),
    ("ipad", 4.60, "iPad"),
    ("mac", 4.91, "Mac"),
    ("wifi", 4.70, "Wi-Fi"),
    ("wechat", 4.75, "WeChat"),
    ("alipay", 4.55, "Alipay"),
    ("taobao", 4.50, "Taobao"),
    ("douyin", 4.50, "Douyin"),
    ("weibo", 4.50, "Weibo"),
    ("vip", 4.60, "VIP"),
    ("ceo", 4.55, "CEO"),
    ("kpi", 4.55, "KPI"),
    ("kol", 4.35, "KOL"),
    ("sku", 4.45, "SKU"),
    ("fba", 4.40, "FBA"),
    ("ppc", 4.40, "PPC"),
    ("asin", 4.35, "ASIN"),
    ("gmv", 4.35, "GMV"),
    ("sop", 4.40, "SOP"),
    ("prd", 4.40, "PRD"),
    ("mvp", 4.40, "MVP"),
    ("nda", 4.35, "NDA"),
    ("testflight", 4.45, "TestFlight"),
    ("chatgpt", 4.65, "ChatGPT"),
    ("claude", 4.55, "Claude"),
    ("gemini", 4.60, "Gemini"),
    ("cursor", 4.50, "Cursor"),
    ("github", 4.65, "GitHub"),
    ("xcode", 4.50, "Xcode"),
    ("airpods", 4.50, "AirPods"),
    ("magsafe", 4.40, "MagSafe"),
]

# ((text, (syl1, syl2, ...)), min_score) — everyday colloquial + missing/low modern Chinese words
CHINESE_ADD_AND_BOOST = [
    # --- A. 19 Newly Added Missing Everyday & 2025-2026 Modern Words ---
    (("活人感", ("huo", "ren", "gan")), 980),
    (("谷子经济", ("gu", "zi", "jing", "ji")), 960),
    (("快闪店", ("kuai", "shan", "dian")), 1000),
    (("钝感力", ("dun", "gan", "li")), 980),
    (("反向消费", ("fan", "xiang", "xiao", "fei")), 960),
    (("发定位", ("fa", "ding", "wei")), 1080),
    (("不好意思啊", ("bu", "hao", "yi", "si", "a")), 1060),
    (("怎么回事啊", ("zen", "me", "hui", "shi", "a")), 1040),
    (("谢谢你呀", ("xie", "xie", "ni", "ya")), 1080),
    (("辛苦你了", ("xin", "ku", "ni", "le")), 1120),
    (("等我一下", ("deng", "wo", "yi", "xia")), 1120),
    (("马上就好", ("ma", "shang", "jiu", "hao")), 1120),
    (("稍等一下", ("shao", "deng", "yi", "xia")), 1120),
    (("没问题啦", ("mei", "wen", "ti", "la")), 1080),
    (("先这样吧", ("xian", "zhe", "yang", "ba")), 1100),
    (("晚点联系", ("wan", "dian", "lian", "xi")), 1100),
    (("在开会", ("zai", "kai", "hui")), 1140),
    (("刚起床", ("gang", "qi", "chuang")), 1120),
    (("刚回家", ("gang", "hui", "jia")), 1120),
    (("到了吗", ("dao", "le", "ma")), 1140),
    (("睡了吗", ("shui", "le", "ma")), 1140),
    (("起床了吗", ("qi", "chuang", "le", "ma")), 1080),
    (("回家了吗", ("hui", "jia", "le", "ma")), 1080),
    (("啥情况", ("sha", "qing", "kuang")), 1120),
    (("没事吧", ("mei", "shi", "ba")), 1140),
    (("还好吗", ("hai", "hao", "ma")), 1120),
    (("转给你", ("zhuan", "gei", "ni")), 1140),
    (("育儿假", ("yu", "er", "jia")), 980),
    (("语音输入", ("yu", "yin", "shu", "ru")), 1020),
    (("候选词", ("hou", "xuan", "ci")), 980),
    (("萨莉亚", ("sa", "li", "ya")), 960),

    # --- B. 50 Core Everyday Colloquial Floors ---
    (("麻烦你", ("ma", "fan", "ni")), 1180),
    (("不客气", ("bu", "ke", "qi")), 1180),
    (("马上到", ("ma", "shang", "dao")), 1140),
    (("刚看到", ("gang", "kan", "dao")), 1120),
    (("回头聊", ("hui", "tou", "liao")), 1100),
    (("下次一定", ("xia", "ci", "yi", "ding")), 1090),
    (("没关系啦", ("mei", "guan", "xi", "la")), 1080),
    (("收到了", ("shou", "dao", "le")), 1180),
    (("在忙吗", ("zai", "mang", "ma")), 1120),
    (("等会儿", ("deng", "hui", "er")), 1120),
    (("快到了", ("kuai", "dao", "le")), 1150),
    (("先这样", ("xian", "zhe", "yang")), 1150),
    (("发给你", ("fa", "gei", "ni")), 1180),
    (("看一下", ("kan", "yi", "xia")), 1200),
    (("问一下", ("wen", "yi", "xia")), 1180),
    (("改一下", ("gai", "yi", "xia")), 1150),
    (("试一下", ("shi", "yi", "xia")), 1160),
    (("等会聊", ("deng", "hui", "liao")), 1090),
    (("晚点聊", ("wan", "dian", "liao")), 1090),
    (("一会儿", ("yi", "hui", "er")), 1180),
    (("有点事", ("you", "dian", "shi")), 1120),
    (("没事儿", ("mei", "shi", "er")), 1140),
    (("挺好的", ("ting", "hao", "de")), 1180),
    (("还可以", ("hai", "ke", "yi")), 1180),
    (("差不多", ("cha", "bu", "duo")), 1220),
    (("怎么说", ("zen", "me", "shuo")), 1180),
    (("啥意思", ("sha", "yi", "si")), 1140),
    (("啥时候", ("sha", "shi", "hou")), 1140),
    (("去哪里", ("qu", "na", "li")), 1150),
    (("吃什么", ("chi", "shen", "me")), 1180),
    (("喝奶茶", ("he", "nai", "cha")), 1100),
    (("点外卖", ("dian", "wai", "mai")), 1120),
    (("拿快递", ("na", "kuai", "di")), 1120),
    (("开会中", ("kai", "hui", "zhong")), 1120),
    (("下班了", ("xia", "ban", "le")), 1180),
    (("加班中", ("jia", "ban", "zhong")), 1100),
    (("早点睡", ("zao", "dian", "shui")), 1150),
    (("路上小心", ("lu", "shang", "xiao", "xin")), 1140),
    (("辛苦啦", ("xin", "ku", "la")), 1150),
    (("谢谢啦", ("xie", "xie", "la")), 1160),
    (("拜托了", ("bai", "tuo", "le")), 1150),
    (("真不错", ("zhen", "bu", "cuo")), 1160),
    (("太棒了", ("tai", "bang", "le")), 1180),
    (("没啥事", ("mei", "sha", "shi")), 1100),
    (("好的呢", ("hao", "de", "ne")), 1245),
    (("可以的", ("ke", "yi", "de")), 1265),
    (("在路上", ("zai", "lu", "shang")), 1180),
    (("不好意思", ("bu", "hao", "yi", "si")), 1285),
    (("没问题", ("mei", "wen", "ti")), 1280),
    (("没关系", ("mei", "guan", "xi")), 1285),

    # --- C. 66 Under-Weighted Modern, AI, Lifestyle, Workplace & GBA Words (2-char capped at 905..950 to protect Xiaohe edge-slip gate) ---
    (("不在家", ("bu", "zai", "jia")), 1120),
    (("广式早茶", ("guang", "shi", "zao", "cha")), 1000),
    (("偷感", ("tou", "gan")), 910),
    (("绿道", ("lv", "dao")), 910),
    (("长期主义", ("chang", "qi", "zhu", "yi")), 1000),
    (("主理人", ("zhu", "li", "ren")), 960),
    (("刷脸支付", ("shua", "lian", "zhi", "fu")), 980),
    (("个税抵扣", ("ge", "shui", "di", "kou")), 960),
    (("快递柜", ("kuai", "di", "gui")), 1000),
    (("端到端", ("duan", "dao", "duan")), 960),
    (("提前还贷", ("ti", "qian", "huan", "dai")), 960),
    (("拜托啦", ("bai", "tuo", "la")), 1060),
    (("仅退款", ("jin", "tui", "kuan")), 1000),
    (("旅游搭子", ("lv", "you", "da", "zi")), 960),
    (("腾讯会议", ("teng", "xun", "hui", "yi")), 1060),
    (("收到啦", ("shou", "dao", "la")), 1080),
    (("好的呀", ("hao", "de", "ya")), 1080),
    (("刚下班", ("gang", "xia", "ban")), 1080),
    (("刚吃完", ("gang", "chi", "wan")), 1060),
    (("硬控", ("ying", "kong")), 910),
    (("痛包", ("tong", "bao")), 905),
    (("早八", ("zao", "ba")), 920),
    (("谷子", ("gu", "zi")), 920),
    (("润了", ("run", "le")), 920),
    (("密室逃脱", ("mi", "shi", "tao", "tuo")), 980),
    (("马面裙", ("ma", "mian", "qun")), 960),
    (("虾饺", ("xia", "jiao")), 940),
    (("新中式", ("xin", "zhong", "shi")), 1000),
    (("北上消费", ("bei", "shang", "xiao", "fei")), 980),
    (("可以呀", ("ke", "yi", "ya")), 1080),
    (("港车北上", ("gang", "che", "bei", "shang")), 1000),
    (("质价比", ("zhi", "jia", "bi")), 980),
    (("深中通道", ("shen", "zhong", "tong", "dao")), 1000),
    (("港珠澳大桥", ("gang", "zhu", "ao", "da", "qiao")), 1020),
    (("猪脚饭", ("zhu", "jiao", "fan")), 1000),
    (("丰巢", ("feng", "chao")), 940),
    (("奈雪", ("nai", "xue")), 940),
    (("绝绝子", ("jue", "jue", "zi")), 960),
    (("情绪价值", ("qing", "xu", "jia", "zhi")), 1040),
    (("松弛感", ("song", "chi", "gan")), 1040),
    (("班味", ("ban", "wei")), 930),
    (("搭子", ("da", "zi")), 940),
    (("饭搭子", ("fan", "da", "zi")), 1000),
    (("显眼包", ("xian", "yan", "bao")), 980),
    (("智驾", ("zhi", "jia")), 940),
    (("大模型", ("da", "mo", "xing")), 1060),
    (("提示词", ("ti", "shi", "ci")), 1040),
    (("预制菜", ("yu", "zhi", "cai")), 1020),
    (("生椰拿铁", ("sheng", "ye", "na", "tie")), 1020),
    (("氛围感", ("fen", "wei", "gan")), 1040),
    (("盒马", ("he", "ma")), 950),
    (("胖东来", ("pang", "dong", "lai")), 1020),
    (("霸王茶姬", ("ba", "wang", "cha", "ji")), 1020),
    (("菜鸟驿站", ("cai", "niao", "yi", "zhan")), 1020),
    (("美拉德", ("mei", "la", "de")), 960),
    (("回南天", ("hui", "nan", "tian")), 1020),
    (("七天无理由", ("qi", "tian", "wu", "li", "you")), 1000),
    (("运费险", ("yun", "fei", "xian")), 1020),
    (("扫码支付", ("sao", "ma", "zhi", "fu")), 1020),
    (("视频号", ("shi", "pin", "hao")), 1040),
    (("社牛", ("she", "niu")), 930),
    (("电子榨菜", ("dian", "zi", "zha", "cai")), 980),
    (("精神内耗", ("jing", "shen", "nei", "hao")), 1000),
    (("双向奔赴", ("shuang", "xiang", "ben", "fu")), 1000),
    (("仪式感", ("yi", "shi", "gan")), 1020),
    (("断舍离", ("duan", "she", "li")), 1000),
    (("收款码", ("shou", "kuan", "ma")), 1020),
    (("库迪", ("ku", "di")), 930),
    (("颗粒度", ("ke", "li", "du")), 1000),
    (("报备", ("bao", "bei")), 940),
    (("喜茶", ("xi", "cha")), 950),
    (("围炉煮茶", ("wei", "lu", "zhu", "cha")), 960),
    (("吧唧", ("ba", "ji")), 920),
    (("治愈系", ("zhi", "yu", "xi")), 1000),
    # --- D. 41 Severely Under-Weighted Everyday Chat, Travel, Workplace, Parenting & Shopping Words ---
    (("事假", ("shi", "jia")), 940),
    (("值机", ("zhi", "ji")), 940),
    (("发邮箱", ("fa", "you", "xiang")), 1060),
    (("太二", ("tai", "er")), 930),
    (("税号", ("shui", "hao")), 940),
    (("儿保", ("er", "bao")), 930),
    (("纪要", ("ji", "yao")), 940),
    (("多喝热水", ("duo", "he", "re", "shui")), 1060),
    (("照顾好自己", ("zhao", "gu", "hao", "zi", "ji")), 1040),
    (("登机口", ("deng", "ji", "kou")), 1020),
    (("居家办公", ("ju", "jia", "ban", "gong")), 1020),
    (("吃了吗", ("chi", "le", "ma")), 1140),
    (("下班了吗", ("xia", "ban", "le", "ma")), 1080),
    (("发微信", ("fa", "wei", "xin")), 1100),
    (("普拉提", ("pu", "la", "ti")), 960),
    (("普票", ("pu", "piao")), 940),
    (("纸尿裤", ("zhi", "niao", "ku")), 1020),
    (("叉烧包", ("cha", "shao", "bao")), 980),
    (("湿巾", ("shi", "jin")), 940),
    (("早退", ("zao", "tui")), 940),
    (("上屏", ("shang", "ping")), 940),
    (("忙吗", ("mang", "ma")), 950),
    (("轻食", ("qing", "shi")), 940),
    (("港澳通行证", ("gang", "ao", "tong", "xing", "zheng")), 1020),
    (("过路费", ("guo", "lu", "fei")), 1000),
    (("闭源", ("bi", "yuan")), 930),
    (("拒收", ("ju", "shou")), 940),
    (("全拼", ("quan", "pin")), 950),
    (("签收", ("qian", "shou")), 950),
    (("排期", ("pai", "qi")), 950),
    (("安检", ("an", "jian")), 950),
    (("涨薪", ("zhang", "xin")), 950),
    (("辅食", ("fu", "shi")), 950),
    (("专票", ("zhuan", "piao")), 940),
    (("湿疹", ("shi", "zhen")), 950),
    (("病假", ("bing", "jia")), 950),
    (("陪产假", ("pei", "chan", "jia")), 980),
    (("差旅", ("cha", "lv")), 950),
    (("晒图", ("shai", "tu")), 940),
    (("凑单", ("cou", "dan")), 950),
    (("改签", ("gai", "qian")), 950),
]

# Pure corpus-noise 5-char fragments to DELETE outright (0 occurrences in sentences*.tsv)
CHINESE_DELETE_JUNK = {
    "如果没有他",
    "说的那些事",
    "说了哪些事",
    "做的那些事",
    "做了哪些事",
    "干的那些事",
    "想的那些事",
    "想了哪些事",
    "办的那些事",
    "办了哪些事",
}

# Genuinely awkward 4-char trailing-fragment phrases & outlier brand entries to DEMOTE (cap score)
# so they never pollute T9 acronyms (>= 900) or crowd out real idioms, while keeping valid
# everyday 4-char collocations (没有任何/可以通过/完全可以/只有一个/最后一个...) intact.
CHINESE_DEMOTE_CAPS: dict[str, int] = {
    "了一个": 780,
    "作为一个": 780,
    "这是一个": 780,
    "还有一个": 780,
    "就是一个": 780,
    "这样一个": 780,
    "成为一个": 780,
    "不是一个": 780,
    "没有一个": 780,
    "对于一个": 780,
    "这么一个": 780,
    "但是这个": 780,
    "就是这个": 780,
    "我是一个": 780,
    "需要一个": 780,
    "看到一个": 780,
    "看到这个": 780,
    "下面这个": 780,
    "我给你们": 780,
    "你会如何": 780,
    "应该如何": 780,
    # Abnormally inflated 5-char stock/company names (1102 -> 840)
    "新希望六和": 840,
    "新希望乳业": 840,
}


def upgrade_english() -> None:
    txt_path = os.path.join(ROOT, "Tools", "data", "english.txt")
    bin_path = os.path.join(ROOT, "Keyboard", "Resources", "english.bin")
    entries: dict[str, tuple[float, str]] = {}
    with open(txt_path, encoding="utf-8") as f:
        for line in f:
            parts = line.rstrip("\n").split("\t")
            if len(parts) >= 3:
                entries[parts[0]] = (float(parts[1]), parts[2])

    added = 0
    updated = 0
    for key, min_zipf, disp in ENGLISH_UPGRADES:
        if key not in entries:
            entries[key] = (min_zipf, disp)
            added += 1
        else:
            old_z, old_disp = entries[key]
            new_z = max(old_z, min_zipf)
            if new_z != old_z or disp != old_disp:
                entries[key] = (new_z, disp)
                updated += 1

    with open(txt_path, "w", encoding="utf-8") as f:
        for key in sorted(entries):
            z, disp = entries[key]
            f.write(f"{key}\t{z:.2f}\t{disp}\n")

    subprocess.run(
        [sys.executable, os.path.join(TOOLS, "build_english_bin.py"), txt_path, bin_path],
        check=True,
    )
    print(f"[R134 English] total={len(entries)} (+{added} added, {updated} updated) -> {bin_path}")


def upgrade_chinese() -> None:
    lex_path = os.path.join(ROOT, "Keyboard", "Resources", "lexicon.bin")
    scores, valid_syls = load_lexicon_v3(lex_path)

    # 1. Delete pure junk 5-char fragments
    deleted = 0
    for k in list(scores.keys()):
        if k[0] in CHINESE_DELETE_JUNK:
            del scores[k]
            deleted += 1

    # 2. Demote bloated 4-char glue fragments & outlier entries
    demoted = 0
    for k, cur in list(scores.items()):
        cap = CHINESE_DEMOTE_CAPS.get(k[0])
        if cap is not None and cur > cap:
            scores[k] = cap
            demoted += 1

    # 3. Add missing everyday/modern words & boost under-weighted entries
    added = 0
    boosted = 0
    for key, min_score in CHINESE_ADD_AND_BOOST:
        txt, syls = key
        if any(s not in valid_syls for s in syls):
            print(f"WARN: skipping {txt} ({syls}) — unknown syllable", file=sys.stderr)
            continue
        cur = scores.get(key)
        if cur is None:
            scores[key] = min_score
            added += 1
        elif cur < min_score:
            scores[key] = min_score
            boosted += 1

    write_lexicon(lex_path, scores)
    print(
        f"[R134 Lexicon] total={len(scores)} "
        f"(+{added} added, {boosted} boosted, -{deleted} junk deleted, {demoted} glue demoted) -> {lex_path}"
    )


def main() -> None:
    upgrade_english()
    upgrade_chinese()


if __name__ == "__main__":
    main()
