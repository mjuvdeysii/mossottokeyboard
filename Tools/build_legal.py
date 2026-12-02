#!/usr/bin/env python3
"""One source for the hosted site, legal pages (docs/*.html), and the in-app copy (App/LegalText.swift).

    python3 Tools/build_legal.py
"""
import html
import json
import os
import re

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
MOSSLING_SITE = "https://mostoworks.com/"
MOSSLING_PAGE = "https://mostoworks.com/mossling.html"
SITE = MOSSLING_SITE.rstrip("/") + "/keyboard"
SUPPORT_URL = SITE + "/#support"
MOSSLING_STORE = "https://apps.apple.com/app/id6825856138"
EFFECTIVE = "2026 年 12 月 1 日"

URL_RX = re.compile(r"https://[A-Za-z0-9\-._~:/?#\[\]@!$&'()*+,;=%]+")

def _read_third_party_license(filename):
    path = os.path.join(ROOT, "ThirdParty", filename)
    with open(path, encoding="utf-8") as fh:
        return fh.read().strip()


VERBATIM_THIRD_PARTY_TEXTS = [
    _read_third_party_license("rime-wanxiang-data-LICENSE.txt"),
    _read_third_party_license("chinese-xinhua-LICENSE.txt"),
    _read_third_party_license("mozillazg-pinyin-LICENSE.txt"),
    _read_third_party_license("symspell-LICENSE.txt"),
    _read_third_party_license("emojibase-LICENSE.txt"),
    _read_third_party_license("unicode-cldr-LICENSE.txt"),
]

# Structured metadata for executive card & collapsible verbatim drawer rendering in both LegalView and docs/notices.html.
NOTICE_COMPONENTS = [
    {
        "id": "rime-wanxiang",
        "name": "万象开放词库与语法模型",
        "package_name": "rime-wanxiang-data",
        "author": "amzxyz",
        "license_tag": "CC-BY-4.0",
        "summary": "提供基础中文单字词库、现代社会行业词表与整句联想统计语料，经本机离线筛选、去碎话净化与 8-bit 量化蒸馏后使用。依据 CC-BY-4.0 第 3(a) 条注明：数据已作裁剪与格式改编，按“现状”提供，不作任何担保。",
        "source_url": "https://github.com/amzxyz/rime-wanxiang-data",
        "license_url": "https://creativecommons.org/licenses/by/4.0/",
        "verbatim_license": VERBATIM_THIRD_PARTY_TEXTS[0],
    },
    {
        "id": "chinese-xinhua",
        "name": "中华新华字典数据库",
        "package_name": "chinese-xinhua",
        "author": "PWXCOO",
        "license_tag": "MIT",
        "summary": "提供新华字典级单字全集、标准汉语双音节与多字词语，以及三万余条中华成语基础校核词目。",
        "source_url": "https://github.com/pwxcoo/chinese-xinhua",
        "license_url": "https://opensource.org/license/mit",
        "verbatim_license": VERBATIM_THIRD_PARTY_TEXTS[1],
    },
    {
        "id": "mozillazg-pinyin",
        "name": "汉字与词语标准拼音数据",
        "package_name": "pinyin-data · phrase-pinyin-data",
        "author": "mozillazg",
        "license_tag": "MIT",
        "summary": "提供标准单字与多音词组普通话读音校核数据，用于全拼、九宫格与双拼多音字消歧。",
        "source_url": "https://github.com/mozillazg/pinyin-data",
        "license_url": "https://opensource.org/license/mit",
        "verbatim_license": VERBATIM_THIRD_PARTY_TEXTS[2],
    },
    {
        "id": "symspell",
        "name": "SymSpell 英文词频表",
        "package_name": "frequency_dictionary_en_82_765",
        "author": "Wolf Garbe",
        "license_tag": "MIT · CC-BY-3.0",
        "summary": "提供英文基础词频统计（上游结合 Google Books Ngram CC-BY-3.0 与 SCOWL 宽松词表），用于英文拼写纠错与中英混输排序。",
        "source_url": "https://github.com/wolfgarbe/SymSpell",
        "license_url": "https://creativecommons.org/licenses/by/3.0/",
        "verbatim_license": VERBATIM_THIRD_PARTY_TEXTS[3],
    },
    {
        "id": "emojibase",
        "name": "Emojibase 表情标准数据",
        "package_name": "emojibase",
        "author": "Miles Johnson",
        "license_tag": "MIT",
        "summary": "提供标准 Unicode 表情列表、分类分组与系统版本兼容元数据。",
        "source_url": "https://github.com/milesj/emojibase",
        "license_url": "https://opensource.org/license/mit",
        "verbatim_license": VERBATIM_THIRD_PARTY_TEXTS[4],
    },
    {
        "id": "unicode-cldr",
        "name": "Unicode CLDR 中文检索词",
        "package_name": "unicode-org/cldr",
        "author": "Unicode Consortium",
        "license_tag": "Unicode-3.0",
        "summary": "提供标准中文表情名称与语义检索关键词，用于本机离线表情候选联想。",
        "source_url": "https://github.com/unicode-org/cldr",
        "license_url": "https://www.unicode.org/license.txt",
        "verbatim_license": VERBATIM_THIRD_PARTY_TEXTS[5],
    },
]

# Each document: (id, title, [(heading, [paragraph | ["bullet", ...]])], [(action_title, action_subtitle, action_url)])
DOCS = [
    (
        "privacy",
        "隐私政策",
        [
            (
                "一、适用范围与运营主体",
                [
                    "本隐私政策适用于 iOS 应用「Mosto键盘」及其配套系统键盘扩展（以下合称“本应用”）。本应用的开发者与运营主体以 Apple App Store 商品页公示的磨石工坊 · Mosto Works 为准。",
                    "本应用无需注册账号，不包含广告、数据统计分析、崩溃上报或任何第三方追踪 SDK。依据《常见类型移动互联网应用程序必要个人信息范围规定》，输入法类基本功能服务无需提供任何个人信息即可完整使用。",
                ],
            ),
            (
                "二、键盘扩展全程离线，伴侣应用零追踪",
                [
                    "Mosto键盘系统扩展（.appex）100% 在你的设备本地运行：不发起任何网络请求，不读取剪贴板、通讯录、相册、定位或其他应用数据。你在任何应用内输入的文字内容，开发者均无法获取。",
                    "系统文本替换按需只读：键盘扩展仅在本机调用 Apple 系统接口 requestSupplementaryLexicon（UILexicon，60 秒轻节流）读取你自行设置的 iOS 系统文本替换快捷短语，且严格过滤仅保留“快捷码与替换文本不同”的短语条目（自动忽略无快捷码的通讯录人名项），仅暂存于运行内存用于候选匹配，绝不写入磁盘或上传。",
                    "伴侣应用同样不自建后台服务器，不采集或上传任何个人信息；仅当你主动轻点官方支持入口、官网链接、外部许可协议或《摸索台灯》关联卡片时，应用才会通过系统内置浏览器（SFSafariViewController）、Apple 原生商店卡片（StoreKit）或系统 Safari 打开你选择的目标页面。",
                    "本应用不含任何生成式人工智能（AI）或大语言模型功能，也不接入云端推理服务；所有候选排序、触点纠错与词语联想均由本机内置词库与静态统计语言模型完成。",
                ],
            ),
            (
                "三、仅保存在本机私有容器的数据清单",
                [
                    "键盘扩展与伴侣应用彼此独立存放于各自的系统私有沙盒容器内，绝不跨应用读取用户输入。以下轻量记录仅保存于当前设备本地，直至你手动清除或卸载应用：",
                    [
                        "键盘学习记录（键盘扩展本机空间）：你主动选过的词组与双词衔接偏好，用于让常用表达排在更靠前的位置；",
                        "触点偏移习惯（键盘扩展本机空间）：按键落点的本机统计偏移，用于优化全拼、九宫格与可选双拼方案的纠错准度；",
                        "键盘偏好与常用表情（键盘扩展本机空间）：输入方案（全拼 / 可选双拼）、九宫格/全键盘开关、单手模式、外观偏好、异常启动保护计数与最近使用的表情/颜文字；",
                        "伴侣应用验证状态（伴侣应用本机空间）：仅记录你是否已在伴侣应用内完成真机试打验证（纯本机自有偏好，不读取系统其他应用数据，也不接触任何键盘输入内容）。",
                    ],
                    "如你在 iOS 系统设置中开启了 iCloud 云备份或整机本地备份，上述设备数据可能随系统整机备份一并保存，由 Apple 按照对应系统隐私条款处理。",
                ],
            ),
            (
                "四、系统权限说明",
                [
                    [
                        "“允许完全访问”（可选）：iOS 为第三方键盘提供的系统开关。本应用仅在开启后用于播放按键震动反馈与系统按键声效；不开启也能完整使用全拼、九宫格、可选双拼、触点纠错、候选网格与词语联想等全部核心功能。即便开启，键盘扩展依然零联网、零读取剪贴板。",
                        "未申请敏感权限：本应用不申请定位、相机、麦克风、通讯录、照片图库、蓝牙、日历、通知或剪贴板读取权限。",
                    ],
                ],
            ),
            (
                "五、密码与安全输入框保护",
                [
                    "在密码、验证码、银行卡与支付密码等安全输入框中，iOS 会自动切换回系统原生安全键盘，第三方键盘不会被系统加载，也无法接触任何安全输入内容。",
                ],
            ),
            (
                "六、你的权利与数据删除方式",
                [
                    "你可以随时查阅并彻底清除本机保留的本地数据：",
                    [
                        "清除输入学习数据：在系统键盘内点击控制台 › 更多 › 本机词库 ›“清空已学习的词语与触点习惯”，即可立即清除全部个人学习词库与触点偏移；",
                        "清除全部本机数据：卸载 Mosto键盘后，设备中保存的所有配置与词库学习记录将被 iOS 系统彻底清除；开发者无任何云端留存。",
                    ],
                ],
            ),
            (
                "七、未成年人保护与支持渠道",
                [
                    "本应用不收集任何人的个人信息，包括未满 14 周岁儿童及未成年人的个人信息。",
                    "当你通过 support@mostoworks.com、privacy@mostoworks.com 或 App Store 官方支持渠道主动向我们提交产品反馈时，相关描述仅用于排查问题和改善产品体验。",
                    "本政策如有更新，将在官方支持页面与本应用内同步公布并更新生效日期。",
                ],
            ),
        ],
        [
            ("隐私合规与官方支持", "privacy@mostoworks.com · 或前往官网支持中心", SUPPORT_URL),
            ("在浏览器中查看隐私政策", "打开独立网页版本", SITE + "/privacy.html"),
        ],
    ),
    (
        "terms",
        "用户协议",
        [
            (
                "一、条款适用与服务性质",
                [
                    "本协议约定你与磨石工坊 · Mosto Works（亦含曾用工作室名 OTTOSSOM Studio，下称“开发者”）之间就下载、安装与使用 Mosto键盘（下称“本应用”）所形成的权利义务。安装或继续使用本应用，即表示你已阅读并同意本协议。",
                    "本应用为免费提供的纯离线工具软件，不含广告、订阅或应用内购买；后续版本更新通过 Apple App Store 统一分发。",
                ],
            ),
            (
                "二、使用规范与输入核对提示",
                [
                    "候选词排序、触点纠错与词语联想均基于本机词库与静态统计语言模型实时计算，可能存在同音误选、词组偏差或错别字。在发送重要消息，或填写付款金额、医疗、合同、法律等关键信息前，请务必自行核对实际输入文字。",
                    "你不得将本应用用于违反所在地法律法规或侵害他人合法权益的用途，亦不得对本应用受保护的专有设计、品牌形象与核心引擎资产进行商业仿冒或侵权传播。",
                ],
            ),
            (
                "三、按现状提供与免责声明",
                [
                    "在适用法律允许的最大范围内，本应用按“现状”和“现有”提供，不作任何明示或默示的保证，包括但不限于适销性、特定用途适用性与不侵权保证。",
                    "对于因使用或无法使用本应用（包括但不限于候选偏差、自动纠错、系统兼容性限制或设备故障）造成的直接或间接损失，开发者不承担赔偿责任；适用法律另有强制性规定的，从其规定。",
                    "内置词条来源于公开语言统计而非人工编撰或 AI 生成，个别词条可能存在不准确表达，不代表开发者立场。你可以在候选栏长按个人学过的词条将其删除。",
                ],
            ),
            (
                "四、原创知识产权与品牌归属",
                [
                    "Mosto键盘的核心中文输入解码引擎、触点概率纠错模型、本机离线词库索引结构、滑键与游标手势交互体系、实体键帽与夜间光效视觉规范，均系开发者原创设计作品与著作权资产。",
                    "原创角色形象（Moss、Otto 与 Mosto）、3D/2D 造型、界面视觉与名称“磨石工坊”“Mosto Works”“Mosto键盘”“摸索台灯”归开发者所有，未经书面授权不得用于商业混淆、复制或仿冒。",
                    "本应用在构建中合规引用的第三方开放语言数据与构建组件，详见“第三方致谢与合规声明”。",
                ],
            ),
            (
                "五、第三方名称与非隶属声明",
                [
                    "“小鹤双拼”“小鹤音形”是小鹤官方发布的输入方案名称，相关名称、标识及商标等权利归其权利人所有。本应用与小鹤及其权利人没有隶属、合作、授权或背书关系。",
                    "本应用中的可选双拼方案仅指与该方案兼容的声母/韵母键位映射规则，由开发者依据公开汉语拼音规则独立实现；本应用不包含、不分发小鹤音形码表、小鹤官方软件或其词库，也不使用小鹤的标识。",
                    "iOS、iPhone、TestFlight、App Store、Safari 是 Apple Inc. 的注册商标；本应用与 Apple 没有隶属、合作或背书关系。如任何权利人认为本应用存在名称或权利疑义，请通过 support@mostoworks.com 或官网支持中心联系，开发者将及时核实处理。",
                ],
            ),
            (
                "六、适用法律与协议变更",
                [
                    "本协议的解释与争议解决适用中华人民共和国法律（不含冲突法规则）；如你所在司法辖区存在不可排除的强制性消费者保护规定，则同时尊重该强制性规定。",
                    "本协议如有更新，将在官网与本应用内同步公布。继续使用本应用即视为接受更新后的协议。",
                ],
            ),
        ],
        [
            ("权利通知与官方支持", "support@mostoworks.com · 或前往官网支持中心", SUPPORT_URL),
            ("在浏览器中查看用户协议", "打开独立网页版本", SITE + "/terms.html"),
        ],
    ),
    (
        "notices",
        "第三方致谢与合规声明",
        [
            (
                "一、第三方开放数据与构建组件致谢",
                [
                    "Mosto键盘坚持完全本机计算、不依赖云端词库。本应用的核心解码器、触点纠错模型与交互视觉为开发者原创作品；离线词库、语言统计与表情元数据基于以下宽松许可的开放数据项目合规整理与署名致谢（不含任何传染性开源许可数据）：",
                    [
                        "万象开放词库与语法模型（rime-wanxiang-data，作者 amzxyz，源码：https://github.com/amzxyz/rime-wanxiang-data）：提供基础中文单字词库、现代社会/行业词表与整句/联想语言统计语料，经本机离线筛选、去碎话净化与 8-bit 量化蒸馏后使用（CC-BY-4.0：https://creativecommons.org/licenses/by/4.0/）。依据 CC-BY-4.0 第 3(a) 条注明：数据已作裁剪与格式改编，按“现状”提供，不作任何担保。",
                        "中华新华字典数据库（chinese-xinhua，作者 PWXCOO，源码：https://github.com/pwxcoo/chinese-xinhua）：提供新华字典级单字全集、标准汉语词语与三万余条中华成语基础校核词目（MIT）。",
                        "汉字与词语拼音数据（pinyin-data / phrase-pinyin-data，作者 mozillazg，源码：https://github.com/mozillazg/pinyin-data、https://github.com/mozillazg/phrase-pinyin-data）：提供标准单字与多音词组普通话拼音校核数据（MIT）。",
                        "SymSpell 英文词频表（frequency_dictionary_en_82_765，作者 Wolf Garbe，源码：https://github.com/wolfgarbe/SymSpell）：提供英文基础词频统计（MIT），其上游结合 Google Books Ngram（CC-BY-3.0：https://creativecommons.org/licenses/by/3.0/）与 SCOWL 词表（宽松许可），用于英文纠错与中英混输候选排序。",
                        "Emojibase（作者 Miles Johnson，源码：https://github.com/milesj/emojibase）：提供标准 Unicode Emoji 列表、分组与版本元数据（MIT）。",
                        "Unicode CLDR（源码：https://github.com/unicode-org/cldr）：提供标准中文表情名称与检索词，用于本机表情联想（Unicode-3.0：https://www.unicode.org/license.txt）。",
                    ],
                    "上述公开数据、标准与开源项目的所有权及商标权归原机构或原作者所有，本应用仅作合规署名致谢，不代表原机构或原作者对本应用的背书或合作关系。",
                ],
            ),
            (
                "二、第三方许可与版权声明原文",
                [
                    "依据各开源与开放数据许可条款，以下逐字完整保留全部内置开放数据的原始版权、许可与免责声明全文（与仓库 ThirdParty/*.txt 完全一致）：",
                ]
                + VERBATIM_THIRD_PARTY_TEXTS,
            ),
            (
                "三、离线合规、无生成式 AI 与平台规范",
                [
                    [
                        "纯本地单机工具：Mosto键盘扩展全程离线运行，伴侣应用亦不设后台服务器、账号系统或信息流发布服务；如未来版本新增任何联网服务，将在上线前依法完成对应地区的合规备案与公示。",
                        "中国个人信息保护合规：遵循《中华人民共和国个人信息保护法》（PIPL）及《常见类型移动互联网应用程序必要个人信息范围规定》，零采集、零上传、零画像。",
                        "App Store 隐私声明一致：隐私营养标签申报为“不收集数据（Data Not Collected）”，应用包内不含任何跨应用追踪接口或 IDFA 请求。",
                        "无生成式 AI 声明：本应用不接入任何大语言模型或生成式人工智能服务，亦不包含个性化广告或信息流推荐算法；所有候选均基于本机确定性词库与静态语言统计生成。",
                    ],
                ],
            ),
            (
                "四、同门产品与官方支持",
                [
                    "同门系列作品：《摸索台灯》（Mossling）与《Mosto键盘》均属独立厂牌「磨石工坊 · Mosto Works」，Moss、Otto 与 Mosto 均由同一独立开发者创作。",
                    "如需获取使用帮助、查阅最新说明或提交意见反馈，请发送邮件至 support@mostoworks.com 或通过下方官方支持中心联系我们。",
                ],
            ),
        ],
        [
            ("访问 Mosto键盘 官网与支持", "support@mostoworks.com · 商务 hello@mostoworks.com", SUPPORT_URL),
            ("在 App Store 查看《摸索台灯》", "磨石工坊 · Mosto Works 同门亲子陪伴应用", MOSSLING_STORE),
            ("查看 CC-BY-4.0 许可协议", "Creative Commons 官方条款", "https://creativecommons.org/licenses/by/4.0/"),
            ("查看 CC-BY-3.0 许可协议", "Google Books Ngram 上游许可", "https://creativecommons.org/licenses/by/3.0/"),
            ("查看 MIT 许可协议", "Open Source Initiative 官方条款", "https://opensource.org/license/mit"),
            ("查看 Unicode-3.0 许可协议", "Unicode Consortium 官方条款", "https://www.unicode.org/license.txt"),
        ],
    ),
]


def esc(s):
    """HTML-escape prose and safely linkify any URL without swallowing trailing punctuation."""
    parts = []
    pos = 0
    for m in URL_RX.finditer(s):
        if m.start() > pos:
            parts.append(html.escape(s[pos:m.start()]))
        raw_url = m.group(0)
        stripped = raw_url.rstrip(".,;:!?)")
        tail = raw_url[len(stripped):]
        safe_url = html.escape(stripped, quote=True)
        parts.append(f'<a href="{safe_url}" rel="noopener noreferrer">{html.escape(stripped)}</a>{html.escape(tail)}')
        pos = m.end()
    if pos < len(s):
        parts.append(html.escape(s[pos:]))
    return "".join(parts)


SHARED_CSS = """:root{
  --bg:#EFEFF2;
  --surface:#FFFFFF;
  --surface-muted:#E4E5E9;
  --ink:#111317;
  --sub:#525760;
  --line:#D1D4DA;
  --accent:#1C2026;
  --on-accent:#FFFFFF;
  --steel:#3A4656;
  --bronze:#6C5A3C;
  --shadow:0 8px 24px rgba(17,19,23,.05);
}
@media (prefers-color-scheme:dark){
  :root{
    --bg:#0D0E11;
    --surface:#16181D;
    --surface-muted:#21242B;
    --ink:#F2F3F5;
    --sub:#9298A3;
    --line:rgba(255,255,255,.11);
    --accent:#E6E8EC;
    --on-accent:#0E1014;
    --steel:#98A6B8;
    --bronze:#C4AE88;
    --shadow:0 12px 32px rgba(0,0,0,.38);
  }
}
:root[data-theme="light"]{
  --bg:#EFEFF2;
  --surface:#FFFFFF;
  --surface-muted:#E4E5E9;
  --ink:#111317;
  --sub:#525760;
  --line:#D1D4DA;
  --accent:#1C2026;
  --on-accent:#FFFFFF;
  --steel:#3A4656;
  --bronze:#6C5A3C;
  --shadow:0 8px 24px rgba(17,19,23,.05);
}
:root[data-theme="dark"]{
  --bg:#0D0E11;
  --surface:#16181D;
  --surface-muted:#21242B;
  --ink:#F2F3F5;
  --sub:#9298A3;
  --line:rgba(255,255,255,.11);
  --accent:#E6E8EC;
  --on-accent:#0E1014;
  --steel:#98A6B8;
  --bronze:#C4AE88;
  --shadow:0 12px 32px rgba(0,0,0,.38);
}
*{box-sizing:border-box}
html{scroll-behavior:smooth}
body{
  margin:0;
  background:var(--bg);
  color:var(--ink);
  font:16px/1.7 -apple-system,BlinkMacSystemFont,"PingFang SC","SF Pro Text",system-ui,sans-serif;
  -webkit-font-smoothing:antialiased;
}
a{color:var(--ink);text-decoration:underline;text-underline-offset:3px;text-decoration-color:var(--line)}
a:hover{text-decoration-color:var(--ink)}
.topbar{
  position:sticky;
  top:0;
  z-index:20;
  backdrop-filter:blur(16px);
  -webkit-backdrop-filter:blur(16px);
  background:color-mix(in srgb,var(--bg) 88%,transparent);
  border-bottom:1px solid var(--line);
}
.topbar-inner{
  max-width:1040px;
  margin:0 auto;
  padding:14px 20px;
  display:flex;
  align-items:center;
  justify-content:space-between;
  gap:16px;
  flex-wrap:wrap;
}
.brand{
  display:inline-flex;
  align-items:center;
  gap:10px;
  font-weight:700;
  color:var(--ink);
  text-decoration:none;
  letter-spacing:-.01em;
}
.brand picture,.brand img{
  display:block;
  width:24px;
  height:24px;
  border-radius:6px;
}
nav{
  display:flex;
  align-items:center;
  gap:16px;
  flex-wrap:wrap;
  font-size:14px;
  font-weight:500;
}
nav a{color:var(--sub);text-decoration:none}
nav a:hover,nav a[aria-current="page"]{color:var(--ink);text-decoration:none}
.wrap{max-width:1040px;margin:0 auto;padding:32px 20px 64px}
.narrow{max-width:780px}
.card{
  background:var(--surface);
  border:1px solid var(--line);
  border-radius:16px;
  padding:22px 24px;
  box-shadow:var(--shadow);
}
.btn{
  display:inline-flex;
  align-items:center;
  justify-content:center;
  gap:8px;
  padding:11px 20px;
  border-radius:12px;
  font-size:15px;
  font-weight:600;
  text-decoration:none;
  transition:transform .15s ease,opacity .15s ease;
}
.btn:hover{text-decoration:none;transform:translateY(-1px)}
.btn-primary{background:var(--accent);color:var(--on-accent)}
.btn-secondary{background:var(--surface-muted);color:var(--ink);border:1px solid var(--line)}
.pill{
  display:inline-flex;
  align-items:center;
  gap:6px;
  padding:4px 11px;
  border-radius:999px;
  font-size:12px;
  font-weight:600;
  background:var(--surface-muted);
  color:var(--ink);
  border:1px solid var(--line);
}
.theme-pill{
  padding:5px 11px;
  border-radius:999px;
  border:1px solid var(--line);
  background:var(--surface);
  color:var(--ink);
  font-size:12.5px;
  font-weight:600;
  cursor:pointer;
}
footer{
  margin-top:48px;
  padding-top:24px;
  border-top:1px solid var(--line);
  color:var(--sub);
  font-size:13px;
  display:flex;
  justify-content:space-between;
  align-items:center;
  gap:16px;
  flex-wrap:wrap;
}
.footer-brand{
  display:inline-flex;
  align-items:center;
  gap:12px;
  flex-wrap:wrap;
}
.footer-brand picture,.footer-brand img{
  display:block;
  height:22px;
  width:auto;
}
.footer-links{display:flex;gap:16px;flex-wrap:wrap}
.footer-links a{color:var(--sub);text-decoration:none}
.footer-links a:hover{color:var(--ink)}
@media (prefers-reduced-motion:reduce){html{scroll-behavior:auto}*,*::before,*::after{transition-duration:.001ms!important}}
"""

FAVICON_TAGS = (
    '<link rel="icon" type="image/svg+xml" href="brand/mosto-works-mark.svg" media="(prefers-color-scheme: light)">\n'
    '<link rel="icon" type="image/svg+xml" href="brand/mosto-works-mark-dark.svg" media="(prefers-color-scheme: dark)">'
)


def nav_html(current="index", include_theme_btn=False):
    links = [
        ("index.html", "首页", "index"),
        ("index.html#features", "核心能力", "features"),
        ("index.html#support", "官方支持", "support"),
        ("privacy.html", "隐私政策", "privacy"),
        ("terms.html", "用户协议", "terms"),
        ("notices.html", "致谢与合规", "notices"),
    ]
    nav_items = ['<a href="' + MOSSLING_SITE + '" style="font-weight:600;color:var(--ink)">← 磨石工坊</a>']
    for href, label, key in links:
        cur = ' aria-current="page"' if key == current else ""
        nav_items.append(f'<a href="{href}"{cur}>{html.escape(label)}</a>')
    if include_theme_btn:
        nav_items.append('<button class="theme-pill" id="kb-theme-btn" type="button">深色</button>')
    return (
        '<header class="topbar"><div class="topbar-inner">'
        '<a class="brand" href="index.html">'
        '<picture><source srcset="brand/mosto-works-mark-dark.svg" media="(prefers-color-scheme: dark)">'
        '<img src="brand/mosto-works-mark.svg" alt="磨石工坊 · Mosto Works" width="24" height="24"></picture>'
        '<span>Mosto键盘</span></a>'
        f'<nav>{"".join(nav_items)}</nav>'
        "</div></header>"
    )


def footer_html():
    return (
        "<footer>"
        '<div class="footer-brand">'
        '<a href="' + MOSSLING_SITE + '" aria-label="磨石工坊 · Mosto Works" style="text-decoration:none">'
        '<picture><source srcset="brand/mosto-works-lockup-dark.svg" media="(prefers-color-scheme: dark)">'
        '<img src="brand/mosto-works-lockup.svg" alt="磨石工坊 · Mosto Works" height="22"></picture></a>'
        "<span>Mosto键盘 · 纯离线零追踪 · © 2026 磨石工坊 · Mosto Works</span></div>"
        '<div class="footer-links">'
        '<a href="' + MOSSLING_SITE + '">磨石工坊总站</a>'
        '<a href="' + MOSSLING_PAGE + '">摸索台灯</a>'
        '<a href="privacy.html">隐私政策</a>'
        '<a href="terms.html">用户协议</a>'
        '<a href="notices.html">第三方致谢与合规声明</a>'
        '<a href="index.html#support">官方支持</a>'
        "</div></footer>"
    )


LEGAL_PAGE = """<!doctype html>
<html lang="zh-Hans">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>{title} · Mosto键盘</title>
<link rel="canonical" href="{canonical}">
{favicons}
<style>
{css}
.doc-head{{margin-bottom:20px}}
.doc-head h1{{font-size:28px;line-height:1.25;margin:10px 0 6px;letter-spacing:-.02em}}
.doc-meta{{font-size:13.5px;color:var(--sub)}}
.doc-section{{margin-bottom:16px}}
.doc-section h2{{font-size:17px;margin:0 0 10px;letter-spacing:-.01em}}
.doc-section p{{margin:0 0 10px;color:var(--ink);font-size:15px}}
.doc-section p:last-child{{margin-bottom:0}}
.doc-section ul{{margin:0 0 10px;padding-left:20px}}
.doc-section li{{margin:8px 0;font-size:14.5px;word-break:break-word}}
.license-pre{{margin:10px 0 0;padding:14px 16px;border-radius:10px;background:var(--bg);border:1px solid var(--line);font:12px/1.6 ui-monospace,SFMono-Regular,Menlo,monospace;white-space:pre-wrap;word-break:break-word;color:var(--ink);overflow-x:auto}}
.oss-grid{{display:grid;gap:12px;margin:14px 0}}
.oss-card{{padding:15px 16px;border-radius:13px;background:var(--bg);border:1px solid var(--line)}}
.oss-top{{display:flex;align-items:flex-start;justify-content:space-between;gap:10px;flex-wrap:wrap}}
.oss-name{{font-weight:700;font-size:15px;color:var(--ink)}}
.oss-meta{{margin-top:3px;font:12px/1.5 ui-monospace,SFMono-Regular,Menlo,monospace;color:var(--sub)}}
.oss-summary{{margin:9px 0 11px!important;font-size:13.5px!important;line-height:1.65;color:var(--sub)!important}}
.oss-links{{display:flex;gap:8px;flex-wrap:wrap}}
.oss-chip{{display:inline-flex;align-items:center;gap:4px;padding:4px 10px;border-radius:999px;background:var(--surface);border:1px solid var(--line);color:var(--ink);font-size:12px;font-weight:600;text-decoration:none}}
.oss-chip:hover{{border-color:var(--ink);text-decoration:none}}
.license-drawer{{border:1px solid var(--line);border-radius:12px;background:var(--bg);padding:11px 14px;margin:10px 0}}
.license-drawer summary{{cursor:pointer;list-style:none;display:flex;align-items:center;justify-content:space-between;gap:10px;flex-wrap:wrap;font-size:13.5px;font-weight:600;color:var(--ink)}}
.license-drawer summary::-webkit-details-marker{{display:none}}
.license-drawer-title{{display:inline-flex;align-items:center;gap:8px;font-family:ui-monospace,SFMono-Regular,Menlo,monospace;font-size:13px}}
.license-idx{{display:inline-flex;align-items:center;justify-content:center;width:20px;height:20px;border-radius:6px;background:var(--surface-muted);border:1px solid var(--line);font-size:11px;font-weight:700;color:var(--ink)}}
.actions{{display:grid;gap:10px;margin-top:20px}}
.action-card{{
  display:flex;align-items:center;justify-content:space-between;gap:12px;
  padding:14px 18px;border-radius:14px;background:var(--surface);border:1px solid var(--line);
  color:var(--ink);text-decoration:none;
}}
.action-card:hover{{text-decoration:none;border-color:var(--ink)}}
.action-title{{font-weight:600;font-size:15px}}
.action-sub{{font-size:13px;color:var(--sub)}}
</style>
</head>
<body>
{nav}
<main class="wrap narrow">
  <div class="doc-head">
    <span class="pill">磨石工坊 · Mosto键盘 官方文档</span>
    <h1>{title}</h1>
    <div class="doc-meta">生效日期：{effective}</div>
  </div>
  {body}
  {actions}
  {footer}
</main>
</body>
</html>
"""


def render_notices_cards():
    cards = []
    for comp in NOTICE_COMPONENTS:
        cards.append(
            '<div class="oss-card">'
            '<div class="oss-top">'
            f'<div><div class="oss-name">{html.escape(comp["name"])}</div>'
            f'<div class="oss-meta">{html.escape(comp["package_name"])} · 作者 {html.escape(comp["author"])}</div></div>'
            f'<span class="pill">{html.escape(comp["license_tag"])}</span>'
            '</div>'
            f'<p class="oss-summary">{html.escape(comp["summary"])}</p>'
            '<div class="oss-links">'
            f'<a class="oss-chip" href="{html.escape(comp["source_url"], quote=True)}" rel="noopener noreferrer">源码仓库 ↗</a>'
            f'<a class="oss-chip" href="{html.escape(comp["license_url"], quote=True)}" rel="noopener noreferrer">许可条款 ↗</a>'
            '</div></div>'
        )
    return '<div class="oss-grid">' + "".join(cards) + "</div>"


def render_notices_drawers():
    drawers = []
    for idx, comp in enumerate(NOTICE_COMPONENTS, start=1):
        drawers.append(
            '<details class="license-drawer">'
            f'<summary><span class="license-drawer-title"><span class="license-idx">{idx}</span>'
            f'{html.escape(comp["package_name"])}</span>'
            f'<span class="pill">{html.escape(comp["license_tag"])} · 展开原文</span></summary>'
            f'<pre class="license-pre">{html.escape(comp["verbatim_license"])}</pre>'
            '</details>'
        )
    return "".join(drawers)


def render_legal_body(doc_id, sections):
    chunks = []
    for sec_idx, (heading, items) in enumerate(sections):
        inner = [f"<h2>{html.escape(heading)}</h2>"]
        if doc_id == "notices" and sec_idx == 0:
            inner.append(f"<p>{esc(items[0])}</p>")
            inner.append(render_notices_cards())
            inner.append(f"<p>{esc(items[-1])}</p>")
        elif doc_id == "notices" and sec_idx == 1:
            inner.append(f"<p>{esc(items[0])}</p>")
            inner.append(render_notices_drawers())
        else:
            for it in items:
                if isinstance(it, list):
                    lis = "".join(f"<li>{esc(x)}</li>" for x in it)
                    inner.append(f"<ul>{lis}</ul>")
                elif "\n" in it:
                    inner.append(f'<pre class="license-pre">{html.escape(it)}</pre>')
                else:
                    inner.append(f"<p>{esc(it)}</p>")
        chunks.append(f'<section class="card doc-section">{"".join(inner)}</section>')
    return "\n  ".join(chunks)


def render_legal_actions(doc_id, actions):
    # Omit self-referential "在浏览器中查看..." cards on standalone web pages (kept in App/LegalText.swift).
    web_actions = [a for a in actions if not a[2].endswith(f"/{doc_id}.html")]
    if not web_actions:
        return ""
    cards = []
    for title, subtitle, url in web_actions:
        cards.append(
            f'<a class="action-card" href="{html.escape(url, quote=True)}" rel="noopener noreferrer">'
            f'<div><div class="action-title">{html.escape(title)}</div>'
            f'<div class="action-sub">{html.escape(subtitle)}</div></div>'
            f'<span aria-hidden="true">↗</span></a>'
        )
    return '<div class="actions">' + "".join(cards) + "</div>"


def render_index_html():
    return f"""<!doctype html>
<html lang="zh-Hans">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Mosto键盘 · 纯离线全拼九宫格精准中文输入法</title>
<meta name="description" content="Mosto键盘是磨石工坊 · Mosto Works 出品的纯离线 iOS 中英文输入法，以全拼与单手九宫格为主、内置可选双拼方案，64 MB 本机离线引擎，零联网、零读剪贴板。">
<link rel="canonical" href="https://mostoworks.com/keyboard/">
<meta property="og:type" content="website">
<meta property="og:site_name" content="磨石工坊 · Mosto Works">
<meta property="og:title" content="Mosto键盘 · 纯离线全拼九宫格精准中文输入法">
<meta property="og:description" content="磨石工坊 · Mosto Works 出品的纯离线 iOS 中文输入法：全拼、单手九宫格、触点纠错、候选下拉与以词定字，不开完全访问照常完整打字。">
<meta name="twitter:card" content="summary">
{FAVICON_TAGS}
<style>
{SHARED_CSS}
.hero{{
  display:grid;
  grid-template-columns:1.1fr .9fr;
  gap:28px;
  align-items:center;
  padding:20px 0 12px;
}}
@media (max-width:860px){{.hero{{grid-template-columns:1fr}}}}
.hero-badges{{display:flex;gap:8px;flex-wrap:wrap;margin-bottom:14px}}
.hero h1{{font-size:clamp(28px,4vw,42px);line-height:1.18;margin:0 0 14px;letter-spacing:-.025em}}
.hero p{{color:var(--sub);margin:0 0 22px;font-size:16px;max-width:54ch}}
.hero-cta{{display:flex;gap:10px;flex-wrap:wrap}}
.spec-strip{{
  margin-top:20px;
  display:grid;
  grid-template-columns:repeat(3,1fr);
  background:var(--surface);
  border:1px solid var(--line);
  border-radius:14px;
  overflow:hidden;
}}
.spec-cell{{padding:12px 14px;text-align:center;border-right:1px solid var(--line)}}
.spec-cell:last-child{{border-right:none}}
.spec-val{{font-size:17px;font-weight:700;font-variant-numeric:tabular-nums}}
.spec-lbl{{font-size:12px;color:var(--sub)}}
.hero-stage{{
  background:var(--surface);
  border:1px solid var(--line);
  border-radius:20px;
  padding:18px;
  box-shadow:var(--shadow);
  display:flex;
  flex-direction:column;
  gap:12px;
}}
.preview-bar{{
  display:flex;align-items:center;justify-content:space-between;gap:8px;flex-wrap:wrap;
  padding:9px 12px;border-radius:12px;background:var(--surface-muted);
}}
.preview-cands{{display:flex;gap:10px;font-size:15px;font-weight:600}}
.preview-fix{{
  font-size:12px;font-weight:600;color:var(--ink);
  background:var(--surface);border:1px solid var(--line);
  padding:3px 9px;border-radius:999px;
}}
.kcap{{
  background:var(--surface-muted);border:1px solid var(--line);border-radius:8px;
  padding:9px 0;text-align:center;font-weight:600;font-size:13.5px;color:var(--ink);
  cursor:pointer;box-shadow:0 1.5px 0 var(--line);
}}
.kcap.hit{{background:var(--accent);color:var(--on-accent);border-color:transparent}}
.kcap.target{{background:var(--surface);border-color:var(--ink);box-shadow:0 0 0 1.5px var(--ink)}}
.kb-demo-pills{{display:flex;gap:6px;flex-wrap:wrap}}
.kb-demo-pill{{
  padding:4px 10px;border-radius:999px;border:1px solid var(--line);
  background:var(--surface);color:var(--sub);font-size:12px;font-weight:600;cursor:pointer;
}}
.kb-demo-pill.active{{background:var(--accent);color:var(--on-accent);border-color:transparent}}
.section-head{{margin:44px 0 18px}}
.section-head h2{{font-size:24px;margin:8px 0 6px;letter-spacing:-.02em}}
.section-head p{{margin:0;color:var(--sub);font-size:15px}}
.bento{{display:grid;grid-template-columns:repeat(3,1fr);gap:14px}}
@media (max-width:860px){{.bento{{grid-template-columns:repeat(2,1fr)}}}}
@media (max-width:560px){{.bento{{grid-template-columns:1fr}}}}
.bento h3{{margin:10px 0 6px;font-size:16px}}
.bento p{{margin:0;color:var(--sub);font-size:14px}}
.icon-box{{
  width:34px;height:34px;border-radius:9px;display:inline-flex;align-items:center;justify-content:center;
  background:var(--surface-muted);border:1px solid var(--line);color:var(--ink);font-size:13px;font-weight:700;
}}
.sister-banner{{
  margin-top:28px;
  display:flex;align-items:center;justify-content:space-between;gap:20px;flex-wrap:wrap;
}}
.support-grid{{display:grid;grid-template-columns:1fr 1.15fr;gap:16px}}
@media (max-width:780px){{.support-grid{{grid-template-columns:1fr}}}}
.steps{{margin:0;padding-left:20px}}
.steps li{{margin:9px 0;font-size:15px}}
.contact-box{{
  margin-top:16px;padding:14px 16px;border-radius:12px;
  background:var(--surface-muted);border:1px solid var(--line);font-size:14px;color:var(--sub);
}}
.contact-box a{{color:var(--ink);font-weight:600}}
details{{border-bottom:1px solid var(--line);padding:12px 0}}
details:last-of-type{{border-bottom:none}}
summary{{cursor:pointer;font-weight:600;list-style:none;display:flex;justify-content:space-between;align-items:center}}
summary::-webkit-details-marker{{display:none}}
details p{{margin:8px 0 0;color:var(--sub);font-size:14.5px}}
</style>
</head>
<body>
{nav_html("index", include_theme_btn=True)}
<main class="wrap">
  <section class="hero" id="demo">
    <div>
      <div class="hero-badges">
        <span class="pill">iOS 纯离线中英文输入法</span>
        <span class="pill">全拼 · 九宫格 · 可选双拼方案 · 免完全访问</span>
      </div>
      <h1>把每天触碰最多次的屏幕，打磨到硬件级准度</h1>
      <p>Mosto键盘由磨石工坊 · Mosto Works 打造，是一款 100% 本机离线的 iOS 输入法。开箱即用标准 26 键全拼与单手九宫格，内置 40.2 万+ 地基词库（覆盖 1.9 万新华字典级汉字、3 万+ 完整成语与真实职场生活词汇）与 48.2 MB 双段语言模型，支持触点纠错、候选下拉按音节筛选与长按以词定字，零联网、零读取剪贴板。</p>
      <div class="hero-cta">
        <a class="btn btn-primary" href="#support">三步启用指引与支持</a>
        <a class="btn btn-secondary" href="#features">查看核心能力</a>
        <a class="btn btn-secondary" href="privacy.html">隐私承诺</a>
      </div>
      <div class="spec-strip" aria-label="离线引擎规格">
        <div class="spec-cell"><div class="spec-val">40.2 万+</div><div class="spec-lbl">本机离线词库</div></div>
        <div class="spec-cell"><div class="spec-val">48.2 MB</div><div class="spec-lbl">端侧双段模型</div></div>
        <div class="spec-cell"><div class="spec-val">0 KB</div><div class="spec-lbl">云端联网上传</div></div>
      </div>
    </div>
    <div class="hero-stage" aria-label="Mosto键盘触点纠错在线演示">
      <div class="preview-bar">
        <div style="display:inline-flex;align-items:center;gap:8px;flex-wrap:wrap">
          <span id="kb-input-view" style="font-family:ui-monospace,SFMono-Regular,Menlo,monospace;font-weight:700;font-size:13.5px">nihap</span>
          <div class="preview-cands" id="kb-cands">
            <span id="kb-c1">你好</span>
            <span id="kb-c2" style="color:var(--sub);font-weight:500">你好吗</span>
            <span id="kb-c3" style="color:var(--sub);font-weight:500">你好呀</span>
          </div>
        </div>
        <span class="preview-fix" id="kb-fix">按偏 p 自动纠为 o</span>
      </div>
      <div id="kb-visual-grid" style="display:flex;flex-direction:column;gap:5px">
        <div style="display:grid;grid-template-columns:repeat(10,1fr);gap:4px">
          <button type="button" class="kcap" data-k="q">q</button><button type="button" class="kcap" data-k="w">w</button><button type="button" class="kcap" data-k="e">e</button><button type="button" class="kcap" data-k="r">r</button><button type="button" class="kcap" data-k="t">t</button><button type="button" class="kcap" data-k="y">y</button><button type="button" class="kcap" data-k="u">u</button><button type="button" class="kcap" data-k="i">i</button><button type="button" class="kcap target" data-k="o">o</button><button type="button" class="kcap hit" data-k="p">p</button>
        </div>
        <div style="display:grid;grid-template-columns:repeat(9,1fr);gap:4px;padding:0 12px">
          <button type="button" class="kcap" data-k="a">a</button><button type="button" class="kcap" data-k="s">s</button><button type="button" class="kcap" data-k="d">d</button><button type="button" class="kcap" data-k="f">f</button><button type="button" class="kcap" data-k="g">g</button><button type="button" class="kcap" data-k="h">h</button><button type="button" class="kcap" data-k="j">j</button><button type="button" class="kcap" data-k="k">k</button><button type="button" class="kcap" data-k="l">l</button>
        </div>
        <div style="display:grid;grid-template-columns:repeat(8,1fr);gap:4px;padding:0 22px">
          <button type="button" class="kcap" data-k="z">z</button><button type="button" class="kcap" data-k="x">x</button><button type="button" class="kcap" data-k="c">c</button><button type="button" class="kcap" data-k="v">v</button><button type="button" class="kcap" data-k="b">b</button><button type="button" class="kcap" data-k="n">n</button><button type="button" class="kcap" data-k="m">m</button><button type="button" class="kcap" data-k="back" aria-label="退格" style="font-size:12px">删</button>
        </div>
      </div>
      <div class="kb-demo-pills" role="group" aria-label="点击切换触点纠错示例">
        <button type="button" class="kb-demo-pill active" data-raw="nihap" data-c1="你好" data-c2="你好吗" data-c3="你好呀" data-fix="按偏 p 自动纠为 o" data-hit="p" data-target="o">nihap → 你好</button>
        <button type="button" class="kb-demo-pill" data-raw="woxiangg" data-c1="我想" data-c2="我想说" data-c3="我想去" data-fix="多按尾键 g 自动去抖" data-hit="g" data-target="">woxiangg → 我想</button>
        <button type="button" class="kb-demo-pill" data-raw="bzd" data-c1="不知道" data-c2="不知情" data-c3="标志着" data-fix="三键简拼直出高频词" data-hit="b" data-target="d">bzd → 不知道</button>
        <button type="button" class="kb-demo-pill" data-raw="jintina" data-c1="今天" data-c2="今天天气" data-c3="今晚" data-fix="相邻换位自动扶正" data-hit="n" data-target="a">jintina → 今天</button>
      </div>
      <div style="font-size:12px;color:var(--sub);display:flex;justify-content:space-between;gap:8px;flex-wrap:wrap">
        <span>实心键：实际落点 · 描边键：自动扶正目标</span>
        <span>原生简洁皮肤 / Mosto 双材质一键切换</span>
      </div>
    </div>
  </section>

  <div id="features" class="section-head">
    <span class="pill">六大核心能力</span>
    <h2>为高频中文输入打磨的纯离线引擎</h2>
    <p>没有云端猜测、没有广告推送，把全部算力与细节留在本机输入手感上。</p>
  </div>
  <section class="bento">
    <article class="card">
      <div class="icon-box">全</div>
      <h3>全拼全键盘与中英混输</h3>
      <p>深度优化日常整句解码、高频简拼（如 bzd、nh）与中英免切混输；英文模式支持句首自动大写、离线下一词联想与纯字母 ABC 模式。</p>
    </article>
    <article class="card">
      <div class="icon-box">九</div>
      <h3>单手九宫格与 8 格主控台</h3>
      <p>2–9 键单手速打，左侧动态拼音微调随打随选；支持 84% 竖屏单手左右贴边，顶栏齿轮直达 8 格硬件主控台。</p>
    </article>
    <article class="card">
      <div class="icon-box">筛</div>
      <h3>候选下拉、单字网格与以词定字</h3>
      <p>轻下滑展开完整候选，支持按音节前缀快速筛选、等宽 7 列单字网格与长按多字词组「以词定字」，分步选词可随时撤回上段。</p>
    </article>
    <article class="card">
      <div class="icon-box">纠</div>
      <h3>触点几何自动纠错</h3>
      <p>结合真实落点偏移与 64 MB 离线语言资源（40.2 万+ 真词与 3 万+ 成语词库 + 48.2 MB 双段量化模型），扶正邻键误触、多按、漏按与换位，空格后一键撤回。</p>
    </article>
    <article class="card">
      <div class="icon-box">隐</div>
      <h3>不开「完全访问」照常完整打字</h3>
      <p>键盘扩展全程零联网、零读取剪贴板、零统计 SDK。「允许完全访问」仅用于启用按键震动与系统按键音，关闭状态照常完整使用。</p>
    </article>
    <article class="card">
      <div class="icon-box">简</div>
      <h3>原生超扁平简洁皮肤与双材质</h3>
      <p>提供贴近 iOS 原生的超扁平简洁皮肤（去立体纯白/深灰键帽，克制单一强调色）与磨石工坊标志性 Mosto 双材质（日光暖瓷 / 夜灯炭紫），随系统深浅色自动切换。</p>
    </article>
  </section>

  <section class="card sister-banner">
    <div style="max-width:58ch">
      <span class="pill" style="margin-bottom:8px">磨石工坊同门作品 · 《摸索台灯》</span>
      <h3 style="margin:4px 0 6px;font-size:20px">孩子摸索，大人点灯</h3>
      <p style="margin:0;color:var(--sub);font-size:14.5px">同属「磨石工坊 · Mosto Works」的 0–3 岁离线亲子夜灯与成长记录应用，坚持同等纯离线与零追踪边界。</p>
    </div>
    <div class="hero-cta">
      <a class="btn btn-primary" href="{MOSSLING_STORE}" rel="noopener noreferrer">在 App Store 查看《摸索台灯》</a>
      <a class="btn btn-secondary" href="{MOSSLING_PAGE}">了解《摸索台灯》</a>
    </div>
  </section>

  <div id="support" class="section-head">
    <span class="pill">官方支持中心</span>
    <h2>启用指南、联系方式与常见问题</h2>
    <p>三步开启 Mosto键盘；如在使用、隐私合规或权利通知方面需要协助，欢迎直接通过下方官方邮箱联系。</p>
  </div>
  <section class="support-grid">
    <div class="card">
      <h3 style="margin:0 0 10px">三步启用 Mosto键盘</h3>
      <ol class="steps">
        <li>打开 iPhone 的 <strong>设置 › 通用 › 键盘 › 键盘</strong>；</li>
        <li>轻点 <strong>添加新键盘</strong>，在列表中选中 <strong>Mosto键盘</strong>；</li>
        <li>在任意输入框长按地球键切换至 Mosto键盘即可使用（不开启“允许完全访问”也能正常完成全部输入与纠错）。</li>
      </ol>
      <div class="contact-box">
        <div><strong>技术支持与问题反馈</strong>：<a href="mailto:support@mostoworks.com">support@mostoworks.com</a></div>
        <div style="margin-top:4px"><strong>隐私与合规联络</strong>：<a href="mailto:privacy@mostoworks.com">privacy@mostoworks.com</a></div>
        <div style="margin-top:4px"><strong>商务与媒体联系</strong>：<a href="mailto:hello@mostoworks.com">hello@mostoworks.com</a></div>
      </div>
    </div>
    <div class="card">
      <h3 style="margin:0 0 6px">常见问答</h3>
      <details open>
        <summary>不开启“允许完全访问”也能使用吗？</summary>
        <p>可以。全拼、九宫格、可选双拼、触点纠错、候选网格与表情/颜文字面板均 100% 本地运行，无需“允许完全访问”。该系统开关仅用于开启按键震动与系统声效。</p>
      </details>
      <details>
        <summary>如何在全拼、九宫格、可选双拼与皮肤之间切换？</summary>
        <p>在 Mosto键盘中轻点顶栏右侧齿轮打开 8 格主控台，即可切换全拼 / 双拼、26 键 / 九宫格、单手模式、纯字母 ABC 与原生简洁 / Mosto 外观。</p>
      </details>
      <details>
        <summary>如何使用下拉单字网格与长按「以词定字」？</summary>
        <p>组字时向下轻拉候选栏或轻点右侧箭头展开完整列表，顶部可按音节前缀快速筛选，底部可切换等宽单字网格；长按任意多字词组即可唤出「以词定字」条直接选取单字。</p>
      </details>
      <details>
        <summary>如何清除我学过的词和触点习惯？</summary>
        <p>在键盘内打开控制台 › 更多 › 本机词库，轻点“清空已学习的词语与触点习惯”即可立即清空；卸载应用后所有本地记录也会随系统容器彻底删除。</p>
      </details>
    </div>
  </section>

  {footer_html()}
</main>
<script>
(function(){{
  function getS(k){{try{{return localStorage.getItem(k)}}catch(e){{return null}}}}
  function setS(k,v){{try{{localStorage.setItem(k,v)}}catch(e){{}}}}
  var prefersDark = window.matchMedia && window.matchMedia("(prefers-color-scheme: dark)").matches;
  var saved = getS("mosto-theme");
  var isDark = saved ? saved === "dark" : prefersDark;
  var btn = document.getElementById("kb-theme-btn");
  function apply(d){{
    isDark = d; setS("mosto-theme", d ? "dark" : "light");
    document.documentElement.setAttribute("data-theme", d ? "dark" : "light");
    if(btn) btn.textContent = d ? "浅色" : "深色";
  }}
  apply(isDark);
  if(btn) btn.addEventListener("click", function(){{ apply(!isDark); }});
  var pills = document.querySelectorAll(".kb-demo-pill");
  var inp = document.getElementById("kb-input-view");
  var c1 = document.getElementById("kb-c1"), c2 = document.getElementById("kb-c2"), c3 = document.getElementById("kb-c3");
  var fix = document.getElementById("kb-fix");
  var keys = document.querySelectorAll(".kcap");
  function showCase(p){{
    pills.forEach(function(x){{ x.classList.toggle("active", x === p); }});
    if(inp) inp.textContent = p.getAttribute("data-raw") || "";
    if(c1) c1.textContent = p.getAttribute("data-c1") || "";
    if(c2) c2.textContent = p.getAttribute("data-c2") || "";
    if(c3) c3.textContent = p.getAttribute("data-c3") || "";
    if(fix) fix.textContent = p.getAttribute("data-fix") || "";
    var hit = p.getAttribute("data-hit") || "", target = p.getAttribute("data-target") || "";
    keys.forEach(function(k){{
      var ch = k.getAttribute("data-k");
      k.classList.toggle("hit", ch === hit);
      k.classList.toggle("target", ch === target);
    }});
  }}
  pills.forEach(function(p){{ p.addEventListener("click", function(){{ showCase(p); }}); }});
}})();
</script>
</body>
</html>
"""


def render_compat_stub(filename, title):
    return f"""<!doctype html>
<html lang="zh-Hans">
<head>
<meta charset="utf-8">
<meta http-equiv="refresh" content="0; url=notices.html">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>{html.escape(title)} · Mosto键盘</title>
<link rel="canonical" href="https://mostoworks.com/keyboard/notices.html">
{FAVICON_TAGS}
<style>{SHARED_CSS}</style>
</head>
<body>
{nav_html("notices")}
<main class="wrap narrow">
  <section class="card">
    <h1 style="margin:0 0 8px">{html.escape(title)}</h1>
    <p style="color:var(--sub)">相关内容已合并收录于新版《第三方致谢与合规声明》页面。</p>
    <p style="margin-top:18px"><a class="btn btn-primary" href="notices.html">前往第三方致谢与合规声明</a></p>
  </section>
  {footer_html()}
</main>
</body>
</html>
"""


def main():
    os.makedirs(os.path.join(ROOT, "docs"), exist_ok=True)
    for did, title, sections, actions in DOCS:
        with open(os.path.join(ROOT, "docs", f"{did}.html"), "w", encoding="utf-8") as f:
            f.write(
                LEGAL_PAGE.format(
                    title=html.escape(title),
                    effective=html.escape(EFFECTIVE),
                    canonical=f"https://mostoworks.com/keyboard/{did}.html",
                    favicons=FAVICON_TAGS,
                    css=SHARED_CSS,
                    nav=nav_html(did),
                    body=render_legal_body(did, sections),
                    actions=render_legal_actions(did, actions),
                    footer=footer_html(),
                )
            )

    with open(os.path.join(ROOT, "docs", "index.html"), "w", encoding="utf-8") as f:
        f.write(render_index_html())

    for stub_id, stub_title in [
        ("sources", "内容与词库来源"),
        ("licenses", "第三方致谢与许可"),
        ("regulatory", "法规、备案与合规信息"),
    ]:
        with open(os.path.join(ROOT, "docs", f"{stub_id}.html"), "w", encoding="utf-8") as f:
            f.write(render_compat_stub(f"{stub_id}.html", stub_title))

    open(os.path.join(ROOT, "docs", ".nojekyll"), "w", encoding="utf-8").close()

    def swift(s):
        return json.dumps(s, ensure_ascii=False)

    lines = [
        "// Generated by Tools/build_legal.py — edit the source there, not here.",
        "",
        "enum LegalText {",
        f"    static let effective = {swift(EFFECTIVE)}",
        f"    static let site = {swift(SITE)}",
        f"    static let supportURL = {swift(SUPPORT_URL)}",
        "    enum Item { case text(String), bullets([String]) }",
        "    struct Action { let title: String; let subtitle: String; let url: String }",
        "    struct NoticeComponent: Identifiable {",
        "        let id: String",
        "        let name: String",
        "        let packageName: String",
        "        let author: String",
        "        let licenseTag: String",
        "        let summary: String",
        "        let sourceURL: String",
        "        let licenseURL: String",
        "        let verbatimLicense: String",
        "    }",
        "    struct Doc { let id: String; let title: String; let sections: [(String, [Item])]; let actions: [Action] }",
        "    static let noticeComponents: [NoticeComponent] = [",
    ]
    for comp in NOTICE_COMPONENTS:
        lines.append(
            "        NoticeComponent("
            f"id: {swift(comp['id'])}, "
            f"name: {swift(comp['name'])}, "
            f"packageName: {swift(comp['package_name'])}, "
            f"author: {swift(comp['author'])}, "
            f"licenseTag: {swift(comp['license_tag'])}, "
            f"summary: {swift(comp['summary'])}, "
            f"sourceURL: {swift(comp['source_url'])}, "
            f"licenseURL: {swift(comp['license_url'])}, "
            f"verbatimLicense: {swift(comp['verbatim_license'])}"
            "),"
        )
    lines += [
        "    ]",
        "    static let docs: [Doc] = [",
    ]
    for did, title, sections, actions in DOCS:
        lines.append(f"        Doc(id: {swift(did)}, title: {swift(title)}, sections: [")
        for heading, items in sections:
            its = ", ".join(
                f".bullets([{', '.join(swift(x) for x in it)}])" if isinstance(it, list) else f".text({swift(it)})"
                for it in items
            )
            lines.append(f"            ({swift(heading)}, [{its}]),")
        acts = ", ".join(
            f"Action(title: {swift(at)}, subtitle: {swift(asub)}, url: {swift(au)})"
            for at, asub, au in actions
        )
        lines.append(f"        ], actions: [{acts}]),")
    lines += ["    ]", "}", ""]
    with open(os.path.join(ROOT, "App", "LegalText.swift"), "w", encoding="utf-8") as f:
        f.write("\n".join(lines))
    print("wrote docs/{index,privacy,terms,notices,sources,licenses,regulatory}.html and App/LegalText.swift")


if __name__ == "__main__":
    main()
