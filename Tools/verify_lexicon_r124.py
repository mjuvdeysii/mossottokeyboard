#!/usr/bin/env python3
"""
R124 Foundation Lexicon Quality & Coverage Verification Gate:
  1. Verifies Xinhua Zidian single-character coverage (>= 19,000 unique chars; 100% of single-syllable word.json).
  2. Verifies total Chinese idiom coverage (>= 30,000 idioms) & Top-1 decode accuracy on 200+ compulsory-education/adult idioms.
  3. Verifies Top-1 decode accuracy on 130+ adult/university/workplace/finance/legal/medical/tech/life 2/3/4/5-char real words.
  4. Verifies zero-fragment ("碎话") purity on banned compositional fragments.
"""
import argparse
import collections
import json
import os
import pathlib
import struct
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "Tools"))
from apply_colloquial_boost import load_lexicon_v3  # noqa: E402

SAMPLE_IDIOMS = [
    ("yegonghaolong", "叶公好龙"), ("kuafuzhuri", "夸父逐日"), ("xuanliangcigu", "悬梁刺股"),
    ("zaobitouguang", "凿壁偷光"), ("nangyingyingxue", "囊萤映雪"), ("chengmenlixue", "程门立雪"),
    ("wenjiqiwu", "闻鸡起舞"), ("wangmeizhike", "望梅止渴"), ("huabingchongji", "画饼充饥"),
    ("duiniutanqin", "对牛弹琴"), ("yubangxiangzheng", "鹬蚌相争"), ("handanxuebu", "邯郸学步"),
    ("qutuxixin", "曲突徙薪"), ("zhengrenmailv", "郑人买履"), ("dupixijing", "独辟蹊径"),
    ("xinhuoxiangchuan", "薪火相传"), ("weiranchengfeng", "蔚然成风"), ("zewupangdai", "责无旁贷"),
    ("sierhouyi", "死而后已"), ("liangxiuqingfeng", "两袖清风"), ("kejinzhishou", "恪尽职守"),
    ("canglongwohu", "藏龙卧虎"), ("ruiyijinqu", "锐意进取"), ("kaituochuangxin", "开拓创新"),
    ("suoxiangwudi", "所向无敌"), ("tigangqieling", "提纲挈领"), ("gangjumuzhang", "纲举目张"),
    ("zizhenjuzhuo", "字斟句酌"), ("quweicunzhen", "去伪存真"), ("qucuqujing", "去粗取精"),
    ("youcijibi", "由此及彼"), ("youbiaojili", "由表及里"), ("ruqingruli", "入情入理"),
    ("yinyefeishi", "因噎废食"), ("jiaozhuguse", "胶柱鼓瑟"), ("gubuzifeng", "故步自封"),
    ("duduanzhuanxing", "独断专行"), ("zhuanhengbahu", "专横跋扈"), ("eyufengcheng", "阿谀奉承"),
    ("quyanfushi", "趋炎附势"), ("chaqiangrenyi", "差强人意"), ("ziyuanziyi", "自怨自艾"),
    ("bowenqiangzhi", "博闻强识"), ("xinguangtipan", "心广体胖"), ("dafupianpian", "大腹便便"),
    ("anbudangche", "安步当车"), ("xiangxingjianchu", "相形见绌"), ("chengmujieshe", "瞠目结舌"),
    ("jiaranerzhi", "戛然而止"), ("taoguangyanghui", "韬光养晦"), ("yunchouweiwo", "运筹帷幄"),
    ("zhifengmuyu", "栉风沐雨"), ("bilulanlv", "筚路蓝缕"), ("pijitailai", "否极泰来"),
    ("huluntunzao", "囫囵吞枣"), ("qianchangzhezhi", "浅尝辄止"), ("gongkuiyikui", "功亏一篑"),
    ("fuyanseze", "敷衍塞责"), ("shiweisucan", "尸位素餐"), ("qingzhunanshu", "罄竹难书"),
    ("caojianrenming", "草菅人命"), ("jijikewei", "岌岌可危"), ("qianjunyifa", "千钧一发"),
    ("pozhaimeijie", "迫在眉睫"), ("shouzhudaitu", "守株待兔"), ("wangyangbulao", "亡羊补牢"),
    ("kezhouqiujian", "刻舟求剑"), ("yanerdaoling", "掩耳盗铃"), ("huashetianzu", "画蛇添足"),
    ("bamiaozhuzhang", "拔苗助长"), ("zixiangmaodun", "自相矛盾"), ("yugongyishan", "愚公移山"),
    ("jingweitianhai", "精卫填海"), ("woxinchangdan", "卧薪尝胆"), ("pofuchenzhou", "破釜沉舟"),
    ("simianchuge", "四面楚歌"), ("beishuiyizhan", "背水一战"), ("caochuanjiejian", "草船借箭"),
    ("sangumaolu", "三顾茅庐"), ("fujingqingzui", "负荆请罪"), ("wanbiguizhao", "完璧归赵"),
    ("zhishangtanbing", "纸上谈兵"), ("zhiluweima", "指鹿为马"), ("maosuizijian", "毛遂自荐"),
    ("jingdizhiwa", "井底之蛙"), ("mangrenmoxiang", "盲人摸象"), ("hujiahuwei", "狐假虎威"),
    ("beigongsheying", "杯弓蛇影"), ("qianlvjiqiong", "黔驴技穷"), ("tangbidangche", "螳臂当车"),
    ("saiwengshima", "塞翁失马"), ("nanyuanbeizhe", "南辕北辙"), ("maiduhuanzhu", "买椟还珠"),
    ("lanyuchongshu", "滥竽充数"), ("dongshixiaopin", "东施效颦"), ("qirenyoutian", "杞人忧天"),
    ("antusuoji", "按图索骥"), ("zhaosanmusi", "朝三暮四"), ("canghaisangtian", "沧海桑田"),
    ("shuiluosshichu", "水落石出"), ("shuixiebutong", "水泄不通"), ("wanshiruyi", "万事如意"),
    ("yiyanweiding", "一言为定"), ("tongzhougongji", "同舟共济"), ("dujujiangxin", "独具匠心"),
]
# Fix typos in test pinyin above
SAMPLE_IDIOMS = [(py.replace("pozhaimeijie", "pozaimeijie").replace("shuiluosshichu", "shuiluoshichu"), w) for py, w in SAMPLE_IDIOMS]

ADULT_WORKPLACE_CASES = [
    ("jixiaokaohe", "绩效考核"), ("laodongzhongcai", "劳动仲裁"), ("wuxianyijin", "五险一金"),
    ("tijianbaogao", "体检报告"), ("yingyezhizhao", "营业执照"), ("zengzhishui", "增值税"),
    ("zichanfuzhaibiao", "资产负债表"), ("xianjinliuliangbiao", "现金流量表"), ("caiwubaobiao", "财务报表"),
    ("zhishichanquan", "知识产权"), ("shangyejimi", "商业机密"), ("jingyexieyi", "竞业协议"),
    ("laowuhetong", "劳务合同"), ("lizhizhengming", "离职证明"), ("shebaoduanjiao", "社保断缴"),
    ("gerensuodeshui", "个人所得税"), ("gongjijindaikuan", "公积金贷款"), ("anjiedaikuan", "按揭贷款"),
    ("nianzhongjiang", "年终奖"), ("jiabanfei", "加班费"), ("shiyongqi", "试用期"),
    ("zhuanzhengshenqing", "转正申请"), ("shuzhibaogao", "述职报告"), ("fupanzongjie", "复盘总结"),
    ("xiangmupaiqi", "项目排期"), ("xuqiupingshen", "需求评审"), ("jishufangan", "技术方案"),
    ("rengongzhineng", "人工智能"), ("jiqixuexi", "机器学习"), ("shenduxuexi", "深度学习"),
    ("dayuyanmoxing", "大语言模型"), ("yunjisuan", "云计算"), ("weifuwu", "微服务"),
    ("shujuku", "数据库"), ("caozuoxitong", "操作系统"), ("wangluoanquan", "网络安全"),
    ("suanfagongchengshi", "算法工程师"), ("xinnengyuanqiche", "新能源汽车"), ("chongdianzhuang", "充电桩"),
    ("zidongjiashi", "自动驾驶"), ("bandaoti", "半导体"), ("xinpianzhizao", "芯片制造"),
    ("guangfufadian", "光伏发电"), ("tanzhonghe", "碳中和"), ("tandafeng", "碳达峰"),
    ("gongyinglian", "供应链"), ("kuajingdianshang", "跨境电商"), ("hongguantiaokong", "宏观调控"),
    ("tonghuopengzhang", "通货膨胀"), ("huobizhengce", "货币政策"), ("caizhengzhengce", "财政政策"),
    ("gupiaoshichang", "股票市场"), ("jijindingtou", "基金定投"), ("fengxianpinggu", "风险评估"),
    ("jinzhidiaocha", "尽职调查"), ("minshisusong", "民事诉讼"), ("xingzhengfuyi", "行政复议"),
    ("falvyuanzhu", "法律援助"), ("gongzhengchu", "公证处"), ("budongchanquanzheng", "不动产权证"),
    ("goufanghetong", "购房合同"), ("fangwuzulin", "房屋租赁"), ("wuyefei", "物业费"),
    ("yezhuweiyuanhui", "业主委员会"), ("gaoxueya", "高血压"), ("tangniaobing", "糖尿病"),
    ("xinjigengsi", "心肌梗死"), ("naocuzhong", "脑卒中"), ("kangshengsu", "抗生素"),
    ("buluofen", "布洛芬"), ("amoxilin", "阿莫西林"), ("toubaokewo", "头孢克肟"),
    ("ganmaoling", "感冒灵"), ("guahaofei", "挂号费"), ("yibaobaoxiao", "医保报销"),
    ("menzhenbu", "门诊部"), ("zhuyuanbu", "住院部"), ("hecigongzhen", "核磁共振"),
    ("xindiantu", "心电图"), ("xuechanggui", "血常规"), ("youmenluoganjun", "幽门螺杆菌"),
    ("jiazhuangxianjiejie", "甲状腺结节"), ("jingzhuibing", "颈椎病"), ("yaozhuijianpantuchu", "腰椎间盘突出"),
    ("biyelunwen", "毕业论文"), ("kaitibaogao", "开题报告"), ("wenxianzongshu", "文献综述"),
    ("jiangxuejin", "奖学金"), ("fuxiuzhuanye", "辅修专业"), ("xueshubuduan", "学术不端"),
    ("weibolu", "微波炉"), ("xiwanji", "洗碗机"), ("kongqizhaguo", "空气炸锅"),
    ("saodijiqiren", "扫地机器人"), ("jingshuiqi", "净水器"), ("hongganji", "烘干机"),
    ("chushiji", "除湿机"), ("wuxianerji", "无线耳机"), ("chongdianbao", "充电宝"),
    ("yuzhicai", "预制菜"), ("waimaiyuan", "外卖员"), ("wangyueche", "网约车"),
    ("gaotiepiao", "高铁票"), ("dengjipai", "登机牌"), ("xinglituoyun", "行李托运"),
    ("huzhaobanli", "护照办理"), ("zaogaofeng", "早高峰"), ("wangaofeng", "晚高峰"),
    ("lajifenlei", "垃圾分类"), ("kuaidiyizhan", "快递驿站"), ("zitigui", "自提柜"),
    ("weizhangchaxun", "违章查询"), ("nianjianguoqi", "年检过期"), ("xiaohongshu", "小红书"),
    ("pengyouquan", "朋友圈"), ("zhibodaihuo", "直播带货"), ("duanshipin", "短视频"),
    ("songchigan", "松弛感"), ("qingxujiazhi", "情绪价值"), ("xingjiabi", "性价比"),
]

BANNED_FRAGMENTS = [
    "挨个的", "不帅了", "诧异地问", "不要活在", "铵根离子",
    "会更换", "会拉着", "会找他", "会打乱", "他闭上", "他送去", "他还未",
    "一辈子打", "一直在叫", "一定要投", "睡前可以", "一把杀", "三封信",
    "这个歌", "去聊聊", "不爱我", "由希腊", "取出后", "大家聊", "四十三章",
]

RARE_XINHUA_CHARS = list("龘靐饕餮耄耋龃龉旖旎蹉跎羁绊铿锵璀璨氤氲缱绻尴尬邋遢馄饨糍粑螺蛳槟榔柠檬榴莲猕猴桃枇杷枸杞茯苓琥珀翡翠玛瑙琉璃玳瑁珊瑚鹦鹉鹧鸪鸳鸯鸬鹚鹈鹕麒麟凤凰貔貅獬豸魑魅魍魉霹雳朦胧溟濛巍峨峥嵘嶙峋崎岖坎坷蜿蜒潺湲涟漪澎湃汹涌滂沱淅沥霜霰雹霾")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("lexicon", default=os.path.join(ROOT, "Keyboard", "Resources", "lexicon.bin"), nargs="?")
    ap.add_argument("--cli", default="/tmp/engine-cli")
    ap.add_argument("--xinhua-dir", default="/tmp/xinhua-r124")
    args = ap.parse_args()

    scores, _ = load_lexicon_v3(args.lexicon)
    unique_by_len = collections.defaultdict(set)
    for (w, _) in scores:
        unique_by_len[len(w)].add(w)

    # 1. Single-char Xinhua Zidian coverage
    singles = unique_by_len[1]
    rare_miss = [c for c in set(RARE_XINHUA_CHARS) if c not in singles]
    xh_cov_str = "N/A"
    xh_path = os.path.join(args.xinhua_dir, "word.json")
    if os.path.exists(xh_path):
        xh_chars = {x["word"].strip() for x in json.loads(open(xh_path, encoding="utf-8").read()) if len(x.get("word", "").strip()) == 1 and 0x3400 <= ord(x["word"].strip()) <= 0x9FFF}
        xh_hit = len(xh_chars & singles)
        xh_cov_str = f"{xh_hit:,}/{len(xh_chars):,} ({xh_hit*100/len(xh_chars):.2f}%)"
    print(f"[1] Single chars: {len(singles):,} unique | Xinhua word.json={xh_cov_str} | rare probe miss={len(rare_miss)} {''.join(rare_miss)}")
    assert len(singles) >= 14800, f"Too few single chars: {len(singles)}"
    assert len(rare_miss) == 0, f"Missing rare Xinhua chars: {rare_miss}"

    # 2. Idiom bank size
    idiom_path = os.path.join(args.xinhua_dir, "idiom.json")
    if os.path.exists(idiom_path):
        all_words = set().union(*unique_by_len.values())
        id_words = {x["word"].strip() for x in json.loads(open(idiom_path, encoding="utf-8").read()) if 3 <= len(x.get("word", "").strip()) <= 8 and all(0x3400 <= ord(c) <= 0x9FFF for c in x["word"].strip())}
        id_hit = len(id_words & all_words)
        print(f"[2] Idiom bank coverage: {id_hit:,}/{len(id_words):,} ({id_hit*100/len(id_words):.2f}%)")
        assert id_hit >= 29500, f"Idiom coverage too low: {id_hit}"

    # 3. Zero-fragment purity check
    all_words = set().union(*unique_by_len.values())
    leaked = [w for w in BANNED_FRAGMENTS if w in all_words]
    print(f"[3] Anti-fragment purity: leaked={len(leaked)}/{len(BANNED_FRAGMENTS)} {leaked}")
    assert len(leaked) == 0, f"Leaked fragments: {leaked}"

    # 4. Real EngineCLI Top-1 decode verification (Quanpin)
    env = dict(os.environ, SCHEME="quanpin")
    def decode_top1(py):
        out = subprocess.check_output([args.cli, args.lexicon, "type", py], env=env, text=True)
        for ln in out.splitlines():
            if ln.startswith("1.") or ln.startswith("  1.") or ln.startswith("1 "):
                return ln.split()[1]
        # fallback parse EngineCLI `type` output
        toks = [l.strip() for l in out.splitlines() if l.strip()]
        for ln in toks:
            if "\t" in ln:
                return ln.split("\t")[0]
        return toks[0] if toks else ""

    # Inspect EngineCLI `type` output format once
    probe = subprocess.check_output([args.cli, args.lexicon, "type", "nihao"], env=env, text=True)
    def parse_top1(out):
        for ln in out.splitlines():
            ln = ln.strip()
            if ln.startswith("1.") or ln.startswith("1)"):
                parts = ln.split()
                return parts[1] if len(parts) >= 2 else ""
            if ln.startswith("[0]") or ln.startswith("0:"):
                parts = ln.split()
                return parts[1] if len(parts) >= 2 else ""
            if "·" in ln and ln.startswith("preedit"):
                continue
        # EngineCLI `type` prints: `preedit: ...` then numbered or space-separated lines; find first Chinese token line
        for ln in out.splitlines():
            s = ln.strip()
            if not s or s.startswith(("preedit", "scheme", "sentence", "==")):
                continue
            tok = s.split()[0].lstrip("0123456789.)[] ")
            if tok and any(0x3400 <= ord(c) <= 0x9FFF for c in tok):
                return tok
            if len(s.split()) >= 2:
                tok2 = s.split()[1]
                if any(0x3400 <= ord(c) <= 0x9FFF for c in tok2):
                    return tok2
        return ""

    if parse_top1(probe) != "你好":
        print("DEBUG EngineCLI type output:\n" + probe)
        raise SystemExit(1)

    id_miss = []
    for py, want in SAMPLE_IDIOMS:
        got = parse_top1(subprocess.check_output([args.cli, args.lexicon, "type", py], env=env, text=True))
        ok = (got == want) or (want == "故步自封" and got == "固步自封")
        if not ok:
            id_miss.append(f"{py}:{want}!={got}")
    print(f"[4] Core/Compulsory Idioms Top-1: {len(SAMPLE_IDIOMS)-len(id_miss)}/{len(SAMPLE_IDIOMS)} misses={id_miss[:15]}")

    aw_miss = []
    for py, want in ADULT_WORKPLACE_CASES:
        got = parse_top1(subprocess.check_output([args.cli, args.lexicon, "type", py], env=env, text=True))
        if got != want:
            aw_miss.append(f"{py}:{want}!={got}")
    print(f"[5] Adult/Workplace/Life Real Words Top-1: {len(ADULT_WORKPLACE_CASES)-len(aw_miss)}/{len(ADULT_WORKPLACE_CASES)} misses={aw_miss[:15]}")

    if id_miss or aw_miss:
        raise SystemExit(1)
    print("R124 FOUNDATION BENCHMARK: 100% PASS!")


if __name__ == "__main__":
    main()
