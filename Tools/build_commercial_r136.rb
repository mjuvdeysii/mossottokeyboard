#!/usr/bin/env ruby
# encoding: UTF-8
# frozen_string_literal: true

# Mosto Keyboard — R136 10-Year Era Vocabulary (2016–2026) & Commercial IME Pillars Generator
# Generates:
#   - Tools/data/decade_2016_2026_r136.tsv
#   - Tools/data/commercial_pillars_r136.tsv

require "set"

ROOT = File.expand_path("..", __dir__)
TGHZ_TSV = File.join(ROOT, "Tools", "data", "tghz_2013_8105.tsv")
EXT_TSV  = File.join(ROOT, "Tools", "data", "unihan_pingfang_ext.tsv")
DECADE_OUT = File.join(ROOT, "Tools", "data", "decade_2016_2026_r136.tsv")
PILLARS_OUT = File.join(ROOT, "Tools", "data", "commercial_pillars_r136.tsv")

TONE_MAP = {
  "ā" => "a", "á" => "a", "ǎ" => "a", "à" => "a",
  "ē" => "e", "é" => "e", "ě" => "e", "è" => "e",
  "ī" => "i", "í" => "i", "ǐ" => "i", "ì" => "i",
  "ō" => "o", "ó" => "o", "ǒ" => "o", "ò" => "o",
  "ū" => "u", "ú" => "u", "ǔ" => "u", "ù" => "u",
  "ǖ" => "v", "ǘ" => "v", "ǚ" => "v", "ǜ" => "v", "ü" => "v",
  "ń" => "n", "ň" => "n", "ǹ" => "n", "ḿ" => "m", "ê" => "e"
}.freeze
NASAL_FALLBACK = { "n" => "en", "ng" => "eng", "m" => "mu", "hm" => "mu", "hng" => "heng" }.freeze

def norm_syl(raw)
  s = raw.strip.downcase.gsub(/[āáǎàēéěèīíǐìōóǒòūúǔùǖǘǚǜüńňǹḿê]/, TONE_MAP).gsub(/[^a-zv]/, "")
  s = s.sub(/^([jqxy])v/, '\1u')
  s = "lve" if s == "lue"
  s = "nve" if s == "nue"
  NASAL_FALLBACK[s] || s
end

char_pys = {}
[TGHZ_TSV, EXT_TSV].each do |path|
  is_tghz = (path == TGHZ_TSV)
  File.foreach(path, encoding: "UTF-8") do |ln|
    next if ln.start_with?("#") || ln.strip.empty?
    parts = ln.chomp.split("\t")
    ch = is_tghz ? parts[1] : parts[0]
    py_csv = is_tghz ? parts[4] : parts[2]
    char_pys[ch] = py_csv.split(",").map { |p| norm_syl(p) }.uniq
  end
end

# Contextual character reading overrides for auto-deriving standard Pinyin cleanly
CHAR_PRIMARY_OVERRIDE = {
  "长" => "chang", "重" => "zhong", "行" => "xing", "乐" => "le", "好" => "hao",
  "发" => "fa", "还" => "hai", "都" => "dou", "为" => "wei", "得" => "de",
  "着" => "zhe", "了" => "le", "的" => "de", "地" => "di", "没" => "mei",
  "空" => "kong", "中" => "zhong", "少" => "shao", "大" => "da", "便" => "bian",
  "调" => "tiao", "传" => "chuan", "种" => "zhong", "相" => "xiang", "当" => "dang",
  "正" => "zheng", "干" => "gan", "处" => "chu", "数" => "shu", "觉" => "jue",
  "省" => "sheng", "量" => "liang", "难" => "nan", "看" => "kan", "率" => "lv",
  "臭" => "chou", "弹" => "tan",
  "盛" => "sheng", "禁" => "jin", "冠" => "guan", "强" => "qiang", "薄" => "bo",
  "露" => "lu", "假" => "jia", "似" => "si", "折" => "zhe", "藏" => "cang",
  "蒙" => "meng", "宁" => "ning", "厦" => "xia", "单" => "dan", "仇" => "chou",
  "区" => "qu", "查" => "cha", "曾" => "ceng", "朴" => "pu", "解" => "jie",
  "卡" => "ka", "咖" => "ka", "汤" => "tang", "脯" => "pu", "扇" => "shan",
  "糊" => "hu", "圈" => "quan", "卷" => "juan", "混" => "hun", "泡" => "pao",
  "吐" => "tu", "散" => "san", "丸" => "wan", "膏" => "gao", "片" => "pian",
  "佛" => "fo", "扒" => "pa", "什" => "shen", "抹" => "mo", "背" => "bei",
  "骨" => "gu", "肚" => "du", "脏" => "zang", "膀" => "bang",
  "系" => "xi", "喝" => "he", "吃" => "chi", "钻" => "zuan", "晃" => "huang",
  "哄" => "hong", "吓" => "xia", "累" => "lei", "闷" => "men", "磨" => "mo",
  "倒" => "dao", "挑" => "tiao", "担" => "dan", "创" => "chuang", "供" => "gong",
  "应" => "ying", "济" => "ji", "南" => "nan", "泊" => "bo",
}.freeze

WORD_PY_OVERRIDES = {
  # Decade & modern terms
  "供给侧" => "gong ji ce", "吃瓜群众" => "chi gua qun zhong", "蓝瘦香菇" => "lan shou xiang gu",
  "葛优躺" => "ge you tang", "一言不合" => "yi yan bu he", "小确幸" => "xiao que xing",
  "共享单车" => "gong xiang dan che", "知识付费" => "zhi shi fu fei", "砥砺前行" => "di li qian xing",
  "中年油腻" => "zhong nian you ni", "佛系青年" => "fo xi qing nian", "佛系养生" => "fo xi yang sheng",
  "大吉大利" => "da ji da li", "求生欲" => "qiu sheng yu", "塑料姐妹" => "su liao jie mei",
  "真香定律" => "zhen xiang ding lv", "大猪蹄子" => "da zhu ti zi", "快乐源泉" => "kuai le yuan quan",
  "断舍离" => "duan she li", "我太难了" => "wo tai nan le", "太难了" => "tai nan le",
  "好嗨哟" => "hao hai yo", "李佳琦" => "li jia qi", "逆行者" => "ni xing zhe",
  "打工人" => "da gong ren", "凡尔赛" => "fan er sai", "双循环" => "shuang xun huan",
  "爷青回" => "ye qing hui", "干饭人" => "gan fan ren", "干饭魂" => "gan fan hun",
  "不讲武德" => "bu jiang wu de", "耗子尾汁" => "hao zi wei zhi", "觉醒年代" => "jue xing nian dai",
  "绝绝子" => "jue jue zi", "碳达峰" => "tan da feng", "碳中和" => "tan zhong he",
  "强国有我" => "qiang guo you wo", "疫苗接种" => "yi miao jie zhong", "雪糕刺客" => "xue gao ci ke",
  "精神内耗" => "jing shen nei hao", "大冤种" => "da yuan zhong", "围炉煮茶" => "wei lu zhu cha",
  "多巴胺" => "duo ba an", "遥遥领先" => "yao yao ling xian", "脆皮青年" => "cui pi qing nian",
  "哈基米" => "ha ji mi", "尊嘟假嘟" => "zun du jia du", "长衫" => "chang shan",
  "草台班子" => "cao tai ban zi", "主理人" => "zhu li ren", "一人公司" => "yi ren gong si",
  "配享太庙" => "pei xiang tai miao", "重度依赖" => "zhong du yi lai",
  # Geography & transport
  "黑龙江" => "hei long jiang", "内蒙古" => "nei meng gu", "西藏" => "xi zang",
  "重庆" => "chong qing", "长春" => "chang chun", "长沙" => "chang sha", "长治" => "chang zhi",
  "厦门" => "xia men", "海口" => "hai kou", "三亚" => "san ya", "儋州" => "dan zhou",
  "拉萨" => "la sa", "日喀则" => "ri ka ze", "昌都" => "chang du", "那曲" => "na qu",
  "呼和浩特" => "hu he hao te", "包头" => "bao tou", "鄂尔多斯" => "e er duo si",
  "呼伦贝尔" => "hu lun bei er", "齐齐哈尔" => "qi qi ha er", "佳木斯" => "jia mu si",
  "大庆" => "da qing", "沈阳" => "shen yang", "大连" => "da lian", "鞍山" => "an shan",
  "蚌埠" => "beng bu", "六安" => "lu an", "亳州" => "bo zhou", "宿州" => "su zhou",
  "宿迁" => "su qian", "台州" => "tai zhou", "丽水" => "li shui", "衢州" => "qu zhou",
  "景德镇" => "jing de zhen", "上饶" => "shang rao", "婺源" => "wu yuan", "济南" => "ji nan",
  "济宁" => "ji ning", "泰安" => "tai an", "曲阜" => "qu fu", "菏泽" => "he ze",
  "濮阳" => "pu yang", "漯河" => "luo he", "许昌" => "xu chang", "少林寺" => "shao lin si",
  "十堰" => "shi yan", "襄阳" => "xiang yang", "神农架" => "shen nong jia", "武当山" => "wu dang shan",
  "株洲" => "zhu zhou", "郴州" => "chen zhou", "怀化" => "huai hua", "娄底" => "lou di",
  "韶关" => "shao guan", "汕头" => "shan tou", "佛山" => "fo shan", "湛江" => "zhan jiang",
  "肇庆" => "zhao qing", "汕尾" => "shan wei", "东莞" => "dong guan", "番禺" => "pan yu",
  "涪陵" => "fu ling", "成都" => "cheng du", "成都东站" => "cheng du dong zhan",
  "都江堰" => "du jiang yan", "乐山" => "le shan", "阿坝" => "a ba",
  "六盘水" => "liu pan shui", "遵义" => "zun yi", "毕节" => "bi jie", "曲靖" => "qu jing",
  "普洱" => "pu er", "西双版纳" => "xi shuang ban na", "香格里拉" => "xiang ge li la",
  "布达拉宫" => "bu da la gong", "宝鸡" => "bao ji", "延安" => "yan an", "华山" => "hua shan",
  "嘉峪关" => "jia yu guan", "张掖" => "zhang ye", "敦煌" => "dun huang", "莫高窟" => "mo gao ku",
  "青海湖" => "qing hai hu", "茶卡盐湖" => "cha ka yan hu", "可可西里" => "ke ke xi li",
  "乌鲁木齐" => "wu lu mu qi", "克拉玛依" => "ke la ma yi", "吐鲁番" => "tu lu fan",
  "喀什" => "ka shi", "阿勒泰" => "a le tai", "喀纳斯" => "ka na si",
  "尖沙咀" => "jian sha zui", "铜锣湾" => "tong luo wan", "旺角" => "wang jiao",
  "中环" => "zhong huan", "湾仔" => "wan zai", "九龙" => "jiu long", "大三巴" => "da san ba",
  "凼仔" => "dang zai", "首都机场" => "shou du ji chang", "大兴机场" => "da xing ji chang",
  "双流机场" => "shuang liu ji chang", "长水机场" => "chang shui ji chang",
  "重庆北站" => "chong qing bei zhan", "长沙南站" => "chang sha nan zhan",
  # Medical & Hospital
  "处方药" => "chu fang yao", "非处方药" => "fei chu fang yao", "蒙脱石散" => "meng tuo shi san",
  "头孢克肟" => "tou bao ke wo", "阿奇霉素" => "a qi mei su", "氯雷他定" => "lv lei ta ding",
  "西替利嗪" => "xi ti li qin", "生理盐水" => "sheng li yan shui", "连花清瘟" => "lian hua qing wen",
  "板蓝根" => "ban lan gen", "急支糖浆" => "ji zhi tang jiang", "藿香正气" => "huo xiang zheng qi",
  "奥美拉唑" => "ao mei la zuo", "雷贝拉唑" => "lei bei la zuo", "开塞露" => "kai sai lu",
  "百多邦" => "bai duo bang", "云南白药" => "yun nan bai yao", "创可贴" => "chuang ke tie",
  "褪黑素" => "tui hei su", "二甲双胍" => "er jia shuang gua", "胰岛素" => "yi dao su",
  "阿司匹林" => "a si pi lin", "优甲乐" => "you jia le", "大便常规" => "da bian chang gui",
  "血红蛋白" => "xue hong dan bai", "转氨酶" => "zhuan an mei", "胆红素" => "dan hong su",
  "肌酐" => "ji gan", "尿素氮" => "niao su dan", "总胆固醇" => "zong dan gu chun",
  "甘油三酯" => "gan you san zhi", "心脏彩超" => "xin zang cai chao", "颈动脉" => "jing dong mai",
  "磨玻璃" => "mo bo li", "脂肪肝" => "zhi fang gan", "反流性" => "fan liu xing",
  "支原体" => "zhi yuan ti", "手足口病" => "shou zu kou bing", "带状疱疹" => "dai zhuang pao zhen",
  "荨麻疹" => "xun ma zhen", "结膜炎" => "jie mo yan", "干眼症" => "gan yan zheng",
  "中耳炎" => "zhong er yan", "冠周炎" => "guan zhou yan", "正畸" => "zheng ji",
  "白内障" => "bai nei zhang", "青光眼" => "qing guang yan", "半月板" => "ban yue ban",
  "多囊卵巢" => "duo nang luan chao", "九价疫苗" => "jiu jia yi miao",
  "协和医院" => "xie he yi yuan", "华西医院" => "hua xi yi yuan", "湘雅医院" => "xiang ya yi yuan",
  "瑞金医院" => "rui jin yi yuan", "齐鲁医院" => "qi lu yi yuan", "同济医院" => "tong ji yi yuan",
  "积水潭" => "ji shui tan", "同仁医院" => "tong ren yi yuan",
  # Apps, Brands & Regional Cuisines
  "云闪付" => "yun shan fu", "小红书" => "xiao hong shu", "哔哩哔哩" => "bi li bi li",
  "拼多多" => "pin duo duo", "唯品会" => "wei pin hui", "得物" => "de wu",
  "叮咚买菜" => "ding dong mai cai", "朴朴超市" => "pu pu chao shi", "开市客" => "kai shi ke",
  "胖东来" => "pang dong lai", "饿了么" => "e le me", "大众点评" => "da zhong dian ping",
  "去哪儿" => "qu na er", "同程" => "tong cheng", "高德地图" => "gao de di tu",
  "滴滴出行" => "di di chu xing", "哈啰" => "ha luo", "腾讯会议" => "teng xun hui yi",
  "网易云" => "wang yi yun", "汽水音乐" => "qi shui yin yue", "喜马拉雅" => "xi ma la ya", "红果短剧" => "hong guo duan ju",
  "凤爪" => "feng zhua", "噱头" => "xue tou",
  "文心一言" => "wen xin yi yan", "霸王茶姬" => "ba wang cha ji", "茶颜悦色" => "cha yan yue se",
  "奈雪的茶" => "nai xue de cha", "古茗" => "gu ming", "茶百道" => "cha bai dao",
  "沪上阿姨" => "hu shang a yi", "蜜雪冰城" => "mi xue bing cheng", "一点点" => "yi dian dian",
  "瑞幸咖啡" => "rui xing ka fei", "库迪咖啡" => "ku di ka fei", "星巴克" => "xing ba ke",
  "海底捞" => "hai di lao", "老乡鸡" => "lao xiang ji", "大米先生" => "da mi xian sheng",
  "必胜客" => "bi sheng ke", "肯德基" => "ken de ji", "麦当劳" => "mai dang lao",
  "达美乐" => "da mei le", "绝味鸭脖" => "jue wei ya bo", "周黑鸭" => "zhou hei ya",
  "好利来" => "hao li lai", "三只松鼠" => "san zhi song shu", "良品铺子" => "liang pin pu zi",
  "老干妈" => "lao gan ma", "比亚迪" => "bi ya di", "宁德时代" => "ning de shi dai",
  "涮羊肉" => "shuan yang rou", "炸酱面" => "zha jiang mian", "驴打滚" => "lv da gun",
  "冰糖葫芦" => "bing tang hu lu", "煎饼果子" => "jian bing guo zi", "狗不理" => "gou bu li",
  "锅包肉" => "guo bao rou", "地三鲜" => "di san xian", "杀猪菜" => "sha zhu cai",
  "烤冷面" => "kao leng mian", "麻辣烫" => "ma la tang", "铁锅炖" => "tie guo dun",
  "小笼包" => "xiao long bao", "生煎包" => "sheng jian bao", "红烧肉" => "hong shao rou",
  "糖醋小排" => "tang cu xiao pai", "腌笃鲜" => "yan du xian", "葱油拌面" => "cong you ban mian",
  "西湖醋鱼" => "xi hu cu yu", "东坡肉" => "dong po rou", "龙井虾仁" => "long jing xia ren",
  "叫花鸡" => "jiao hua ji", "片儿川" => "pian er chuan", "盐水鸭" => "yan shui ya",
  "鸭血粉丝" => "ya xue fen si", "阳春面" => "yang chun mian", "狮子头" => "shi zi tou",
  "大煮干丝" => "da zhu gan si", "臭鳜鱼" => "chou gui yu", "毛豆腐" => "mao dou fu",
  "瓦罐汤" => "wa guan tang", "辣椒炒肉" => "la jiao chao rou", "剁椒鱼头" => "duo jiao yu tou",
  "臭豆腐" => "chou dou fu", "糖油粑粑" => "tang you ba ba", "热干面" => "re gan mian",
  "排骨藕汤" => "pai gu ou tang", "油焖大虾" => "you men da xia", "胡辣汤" => "hu la tang",
  "刀削面" => "dao xiao mian", "过油肉" => "guo you rou", "肉夹馍" => "rou jia mo",
  "凉皮" => "liang pi", "羊肉泡馍" => "yang rou pao mo", "油泼面" => "you po mian",
  "臊子面" => "sao zi mian", "𰻝𰻝面" => "biang biang mian", "兰州拉面" => "lan zhou la mian",
  "手抓羊肉" => "shou zhua yang rou", "大盘鸡" => "da pan ji", "羊肉串" => "yang rou chuan",
  "酥油茶" => "su you cha", "回锅肉" => "hui guo rou", "麻婆豆腐" => "ma po dou fu",
  "水煮鱼" => "shui zhu yu", "水煮肉片" => "shui zhu rou pian", "鱼香肉丝" => "yu xiang rou si",
  "宫保鸡丁" => "gong bao ji ding", "夫妻肺片" => "fu qi fei pian", "毛血旺" => "mao xue wang",
  "酸菜鱼" => "suan cai yu", "辣子鸡" => "la zi ji", "口水鸡" => "kou shui ji",
  "担担面" => "dan dan mian", "酸辣粉" => "suan la fen", "钵钵鸡" => "bo bo ji",
  "串串香" => "chuan chuan xiang", "折耳根" => "zhe er gen", "酸汤鱼" => "suan tang yu",
  "肠旺面" => "chang wang mian", "过桥米线" => "guo qiao mi xian", "汽锅鸡" => "qi guo ji",
  "菌子火锅" => "jun zi huo guo", "白切鸡" => "bai qie ji", "烧鹅" => "shao e",
  "叉烧" => "cha shao", "煲仔饭" => "bao zai fan", "干炒牛河" => "gan chao niu he",
  "肠粉" => "chang fen", "虾饺" => "xia jiao", "烧卖" => "shao mai",
  "流沙包" => "liu sha bao", "叉烧包" => "cha shao bao", "双皮奶" => "shuang pi nai",
  "杨枝甘露" => "yang zhi gan lu", "艇仔粥" => "ting zai zhou", "及第粥" => "ji di zhou",
  "云吞面" => "yun tun mian", "竹升面" => "zhu sheng mian", "牛肉丸" => "niu rou wan",
  "蚝烙" => "hao lao", "砂锅粥" => "sha guo zhou", "盐焗鸡" => "yan ju ji",
  "酿豆腐" => "niang dou fu", "梅菜扣肉" => "mei cai kou rou", "椰子鸡" => "ye zi ji",
  "猪肚鸡" => "zhu du ji", "清补凉" => "qing bu liang", "糟粕醋" => "zao po cu",
  "佛跳墙" => "fo tiao qiang", "沙县小吃" => "sha xian xiao chi", "姜母鸭" => "jiang mu ya",
  "蚵仔煎" => "ke zai jian", "卤肉饭" => "lu rou fan", "凤梨酥" => "feng li su",
  "螺蛳粉" => "luo si fen", "老友粉" => "lao you fen", "桂林米粉" => "gui lin mi fen",
  "啫喱" => "zhe li", "啫喱水" => "zhe li shui", "啫啫煲" => "ju ju bao",
  # Universities & Civic
  "清华大学" => "qing hua da xue", "北京大学" => "bei jing da xue", "复旦大学" => "fu dan da xue",
  "上海交大" => "shang hai jiao da", "浙江大学" => "zhe jiang da xue", "南京大学" => "nan jing da xue",
  "中科大" => "zhong ke da", "人民大学" => "ren min da xue", "北航" => "bei hang",
  "北理工" => "bei li gong", "北师大" => "bei shi da", "南开大学" => "nan kai da xue",
  "天津大学" => "tian jin da xue", "哈工大" => "ha gong da", "同济大学" => "tong ji da xue",
  "东南大学" => "dong nan da xue", "厦门大学" => "xia men da xue", "山东大学" => "shan dong da xue",
  "武汉大学" => "wu han da xue", "华中科大" => "hua zhong ke da", "中南大学" => "zhong nan da xue",
  "中山大学" => "zhong shan da xue", "华南理工" => "hua nan li gong", "四川大学" => "si chuan da xue",
  "重庆大学" => "chong qing da xue", "西安交大" => "xi an jiao da", "香港大学" => "xiang gang da xue",
  "港中文" => "gang zhong wen", "港科大" => "gang ke da", "澳门大学" => "ao men da xue",
  "专项扣除" => "zhuan xiang kou chu", "大病医疗" => "da bing yi liao", "赡养老人" => "shan yang lao ren",
  "生育津贴" => "sheng yu jin tie", "劳动监察" => "lao dong jian cha", "人民法院" => "ren min fa yuan",
  "检察院" => "jian cha yuan", "派出所" => "pai chu suo", "车管所" => "che guan suo",
  "公证遗嘱" => "gong zheng yi zhu", "金税四期" => "jin shui si qi", "数电票" => "shu dian piao",
  # Dialect loanwords & everyday 3/4-char sayings
  "埋单" => "mai dan", "搞掂" => "gao dian", "搞定" => "gao ding", "拍拖" => "pai tuo",
  "饮茶" => "yin cha", "宵夜" => "xiao ye", "猴赛雷" => "hou sai lei", "犀利" => "xi li",
  "靓仔" => "liang zai", "靓女" => "liang nv", "扑街" => "pu jie", "无厘头" => "wu li tou",
  "炒鱿鱼" => "chao you yu", "摆乌龙" => "bai wu long", "平靓正" => "ping liang zheng",
  "巴适" => "ba shi", "龙门阵" => "long men zhen", "瓜娃子" => "gua wa zi",
  "莫得事" => "mo de shi", "搞啥子" => "gao sha zi", "打牙祭" => "da ya ji",
  "没毛病" => "mei mao bing", "唠嗑" => "lao ke", "忽悠" => "hu you",
  "膈应" => "ge ying", "磨叽" => "mo ji", "嘚瑟" => "de se", "显摆" => "xian bai",
  "猫腻" => "mao ni", "靠谱" => "kao pu", "不靠谱" => "bu kao pu",
  "二把刀" => "er ba dao", "半吊子" => "ban diao zi", "磕碜" => "ke chen",
  "稀罕" => "xi han", "敞亮" => "chang liang", "拎不清" => "lin bu qing",
  "吃不消" => "chi bu xiao", "放鸽子" => "fang ge zi", "背黑锅" => "bei hei guo",
  "甩黑锅" => "shuai hei guo", "马后炮" => "ma hou pao", "画大饼" => "hua da bing",
  "穿小鞋" => "chuan xiao xie", "敲竹杠" => "qiao zhu gang", "拍马屁" => "pai ma pi",
  "抱佛脚" => "bao fo jiao", "走后门" => "zou hou men", "开绿灯" => "kai lv deng",
  "唱反调" => "chang fan diao", "唱双簧" => "chang shuang huang", "泼冷水" => "po leng shui",
  "打圆场" => "da yuan chang", "退堂鼓" => "tui tang gu", "鬼门关" => "gui men guan",
  "迷魂汤" => "mi hun tang", "定心丸" => "ding xin wan", "杀手锏" => "sha shou jian",
  "撒手锏" => "sa shou jian", "挡箭牌" => "dang jian pai", "替罪羊" => "ti zui yang",
  "铁公鸡" => "tie gong ji", "笑面虎" => "xiao mian hu", "老油条" => "lao you tiao",
  "门外汉" => "men wai han", "东道主" => "dong dao zhu", "地头蛇" => "di tou she",
  "下马威" => "xia ma wei", "闭门羹" => "bi men geng", "鸿门宴" => "hong men yan",
  "恶作剧" => "e zuo ju", "莫须有" => "mo xu you", "想当然" => "xiang dang ran",
  "随大流" => "sui da liu", "和稀泥" => "huo xi ni", "炒冷饭" => "chao leng fan",
  "走过场" => "zou guo chang", "牛角尖" => "niu jiao jian", "半斤八两" => "ban jin ba liang",
  "不三不四" => "bu san bu si", "乱七八糟" => "luan qi ba zao", "颠三倒四" => "dian san dao si",
  "说三道四" => "shuo san dao si", "指手画脚" => "zhi shou hua jiao", "小肚鸡肠" => "xiao du ji chang",
  "鸡毛蒜皮" => "ji mao suan pi", "婆婆妈妈" => "po po ma ma", "啰里啰嗦" => "luo li luo suo",
  "磨磨唧唧" => "mo mo ji ji", "大大咧咧" => "da da lie lie", "风风火火" => "feng feng huo huo",
  "稳稳当当" => "wen wen dang dang", "踏踏实实" => "ta ta shi shi",
  # Uncensored adult colloquial & vent words
  "卧槽" => "wo cao", "我操" => "wo cao", "我靠" => "wo kao", "哇靠" => "wa kao",
  "牛逼" => "niu bi", "傻逼" => "sha bi", "煞笔" => "sha bi", "妈的" => "ma de",
  "他妈的" => "ta ma de", "你妈的" => "ni ma de", "去你的" => "qu ni de",
  "滚蛋" => "gun dan", "滚犊子" => "gun du zi", "扯淡" => "che dan", "操蛋" => "cao dan",
  "狗屁" => "gou pi", "放屁" => "fang pi", "放狗屁" => "fang gou pi", "坑爹" => "keng die",
  "装逼" => "zhuang bi", "苦逼" => "ku bi", "撕逼" => "si bi", "二逼" => "er bi",
  "懵逼" => "meng bi", "一脸懵逼" => "yi lian meng bi", "草泥马" => "cao ni ma",
  "尼玛" => "ni ma", "王八蛋" => "wang ba dan", "混蛋" => "hun dan", "混账" => "hun zhang",
  "畜生" => "chu sheng", "人渣" => "ren zha", "败类" => "bai lei", "变态" => "bian tai",
  "脑残" => "nao can", "智障" => "zhi zhang", "神经病" => "shen jing bing",
  "有毛病" => "you mao bing", "贱人" => "jian ren", "渣男" => "zha nan", "渣女" => "zha nv",
  "舔狗" => "tian gou", "绿茶婊" => "lv cha biao", "心机婊" => "xin ji biao",
  "婊子" => "biao zi", "傻叉" => "sha cha", "傻缺" => "sha que", "沙雕" => "sha diao",
  "憨批" => "han pi", "妈蛋" => "ma dan", "特么" => "te me", "什么鬼" => "shen me gui",
  "见鬼" => "jian gui", "去死" => "qu si", "找死" => "zhao si", "作死" => "zuo si",
  "烦死了" => "fan si le", "气死了" => "qi si le", "累死了" => "lei si le",
  "笑死了" => "xiao si le", "吓死了" => "xia si le", "穷鬼" => "qiong gui",
  "色狼" => "se lang", "流氓" => "liu mang", "无赖" => "wu lai",
}.freeze

define_method(:derive_pinyin) do |word|
  return WORD_PY_OVERRIDES[word] if WORD_PY_OVERRIDES.key?(word)
  word.chars.map do |ch|
    pys = char_pys[ch]
    raise "Unknown char '#{ch}' in '#{word}'" unless pys && !pys.empty?
    if (ov = CHAR_PRIMARY_OVERRIDE[ch]) && pys.include?(ov)
      ov
    else
      pys.first
    end
  end.join(" ")
end

DECADE_GROUPS = [
  ["decade_2016", 888, %w[
    工匠精神 供给侧 小目标 洪荒之力 吃瓜 吃瓜群众 蓝瘦香菇 葛优躺 套路 一言不合 老司机 辣眼睛
    小确幸 不忘初心 网约车 分享经济 共享单车 知识付费 消费升级 网红经济
  ]],
  ["decade_2017", 888, %w[
    砥砺前行 尬聊 扎心 扎心了 油腻 中年油腻 佛系 佛系青年 戏精 皮皮虾 大吉大利 求生欲 塑料姐妹 保温杯 枸杞
  ]],
  ["decade_2018", 888, %w[
    锦鲤 杠精 官宣 真香 真香定律 确认过 社会人 卡路里 隐形贫困 佛系养生 大猪蹄子 快乐源泉 小奶狗 小狼狗
  ]],
  ["decade_2019", 888, %w[
    断舍离 柠檬精 我酸了 硬核 我太难了 太难了 融媒体 区块链 垃圾分类 霸凌 好嗨哟 夸夸群 盲盒 李佳琦 上头 下头
  ]],
  ["decade_2020", 890, %w[
    逆行者 后浪 打工人 内卷 凡尔赛 尾款人 定金人 双循环 爷青回 社死 集美 干饭人 干饭魂 直播带货 健康码 网课 不讲武德 耗子尾汁
  ]],
  ["decade_2021", 890, %w[
    觉醒年代 双减 元宇宙 躺平 破防 破大防 绝绝子 碳达峰 碳中和 鸡娃 普信男 普信女 野性消费 强国有我 小康社会 疫苗接种 沉浸式
  ]],
  ["decade_2022", 890, %w[
    新赛道 烟火气 天花板 雪糕刺客 精神内耗 电子榨菜 嘴替 大冤种 冤种 老六 退退退 毽子操 冰墩墩 雪容融 露营热 围炉煮茶 飞盘
  ]],
  ["decade_2023", 892, %w[
    特种兵 显眼包 多巴胺 情绪价值 搭子 饭搭子 酒搭子 运动搭子 遥遥领先 纯爱战神 脆皮 脆皮青年 哈基米 尊嘟假嘟 孔乙己 长衫 社恐 社牛 显化 智驾
  ]],
  ["decade_2024_2026", 894, %w[
    班味 去班味 松弛感 水灵灵 硬控 偷感 小孩哥 小孩姐 草台班子 谷子 谷子经济 低空经济 首发经济 银发经济 冰雪经济
    具身智能 深度求索 智能体 多模态 词元 词元经济 活人感 票根经济 育儿补贴 手搓 一人公司 主理人 微短剧 漫剧
    端到端 大模型 提示词 算力 智算中心 来财 村咖 拼好饭 邪修 高雅人士 误闯天家 拉布布 苏超 淡人 浓人 祛魅
    配享太庙 颗粒度 闭环 复盘 抓手 赋能 链路 心智 平替 质价比 心价比
  ]],
]

PILLAR_GROUPS = [
  ["geo_transport", 888, %w[
    黑龙江 吉林 辽宁 河北 山西 陕西 山东 河南 江苏 浙江 安徽 江西 福建 台湾 湖北 湖南 广东 广西 海南
    四川 贵州 云南 西藏 甘肃 青海 宁夏 新疆 内蒙古 北京 上海 天津 重庆 香港 澳门
    石家庄 唐山 秦皇岛 邯郸 保定 张家口 承德 廊坊 沧州 雄安 太原 大同 晋中 运城 临汾 平遥
    呼和浩特 包头 鄂尔多斯 呼伦贝尔 沈阳 大连 鞍山 锦州 丹东 长春 延边 延吉
    哈尔滨 齐齐哈尔 牡丹江 佳木斯 大庆 漠河 南京 无锡 徐州 常州 苏州 南通 连云港 淮安 盐城 扬州 镇江 泰州 宿迁 昆山 义乌
    杭州 宁波 温州 嘉兴 湖州 绍兴 金华 衢州 舟山 台州 丽水 乌镇 千岛湖 莫干山
    合肥 芜湖 蚌埠 淮南 马鞍山 安庆 黄山 滁州 阜阳 宿州 六安 亳州 池州 宣城
    福州 厦门 莆田 三明 泉州 漳州 南平 龙岩 宁德 武夷山 鼓浪屿
    南昌 景德镇 萍乡 九江 新余 鹰潭 赣州 吉安 宜春 抚州 上饶 庐山 婺源
    济南 青岛 淄博 枣庄 东营 烟台 潍坊 济宁 泰安 威海 日照 临沂 德州 聊城 滨州 菏泽 曲阜 泰山
    郑州 开封 洛阳 平顶山 安阳 鹤壁 新乡 焦作 濮阳 许昌 漯河 三门峡 南阳 商丘 信阳 周口 驻马店 少林寺 龙门石窟
    武汉 黄石 十堰 宜昌 襄阳 鄂州 荆门 孝感 荆州 黄冈 咸宁 随州 恩施 神农架 武当山
    长沙 株洲 湘潭 衡阳 邵阳 岳阳 常德 张家界 益阳 郴州 永州 怀化 娄底 湘西 凤凰古城
    广州 韶关 深圳 珠海 汕头 佛山 江门 湛江 茂名 肇庆 惠州 梅州 汕尾 河源 阳江 清远 东莞 中山 潮州 揭阳 云浮 顺德 番禺
    南宁 柳州 桂林 梧州 北海 防城港 钦州 贵港 玉林 百色 贺州 河池 来宾 崇左 阳朔
    海口 三亚 三沙 儋州 万宁 陵水 五指山
    成都 自贡 攀枝花 泸州 德阳 绵阳 广元 遂宁 内江 乐山 南充 眉山 宜宾 广安 达州 雅安 巴中 资阳 阿坝 甘孜 凉山 九寨沟 峨眉山 都江堰 三星堆 稻城亚丁 涪陵
    贵阳 六盘水 遵义 安顺 毕节 铜仁 黄果树
    昆明 曲靖 玉溪 保山 昭通 丽江 普洱 临沧 大理 西双版纳 香格里拉 洱海 苍山 玉龙雪山
    拉萨 日喀则 昌都 林芝 山南 那曲 阿里 纳木错 布达拉宫
    西安 铜川 宝鸡 咸阳 渭南 延安 汉中 榆林 安康 商洛 兵马俑 华山
    兰州 嘉峪关 金昌 白银 天水 武威 张掖 平凉 酒泉 庆阳 定西 陇南 敦煌 莫高窟 月牙泉
    西宁 海东 青海湖 茶卡盐湖 可可西里 银川 石嘴山 吴忠 固原 中卫
    乌鲁木齐 克拉玛依 吐鲁番 哈密 喀什 伊犁 阿勒泰 赛里木湖 那拉提 喀纳斯 独库公路
    台北 高雄 台中 台南 花莲 垦丁 日月潭 阿里山
    尖沙咀 铜锣湾 旺角 中环 湾仔 九龙 新界 浅水湾 太平山 大三巴 凼仔 路环
    虹桥机场 浦东机场 首都机场 大兴机场 白云机场 宝安机场 双流机场 天府机场 萧山机场 禄口机场 江北机场 天河机场 黄花机场 胶东机场 新郑机场 长水机场 美兰机场 凤凰机场 咸阳机场
    虹桥站 北京南站 北京西站 广州南站 深圳北站 杭州东站 南京南站 上海南站 成都东站 武汉站 长沙南站 郑州东站 西安北站 重庆北站
  ]],
  ["medical_clinical", 888, %w[
    布洛芬 美林 泰诺 奥司他韦 达菲 速福达 蒙脱石散 益生菌 补液盐 阿莫西林 头孢 头孢克肟 头孢地尼 阿奇霉素 罗红霉素
    氯雷他定 开瑞坦 西替利嗪 仙特明 孟鲁司特 辅舒良 内舒拿 生理盐水 海盐水 连花清瘟 板蓝根 感冒灵 蒲地蓝 急支糖浆
    藿香正气 奥美拉唑 雷贝拉唑 达喜 开塞露 乳果糖 碘伏 莫匹罗星 百多邦 红霉素 炉甘石 扶他林 云南白药 创可贴 退热贴
    玻璃酸钠 人工泪液 叶酸 维生素 褪黑素 辅酶 氨糖 钙片 布地奈德 沙丁胺醇 二甲双胍 胰岛素 氨氯地平 缬沙坦 阿司匹林 优甲乐
    处方药 非处方药 血常规 尿常规 大便常规 白细胞 淋巴细胞 血红蛋白 血小板 转氨酶 胆红素 白蛋白 肌酐 尿素氮 尿酸
    空腹血糖 餐后血糖 总胆固醇 甘油三酯 脂蛋白 甲胎蛋白 癌胚抗原 甲状腺素 碳十三 碳十四 吹气试验
    心电图 心脏彩超 颈动脉 肺结节 磨玻璃 乳腺结节 肝囊肿 肾结石 胆囊息肉 脂肪肝 胃炎 食管炎 肠息肉 无痛胃镜 无痛肠镜
    支原体 衣原体 甲流 乙流 诺如病毒 手足口病 咽峡炎 玫瑰糠疹 幼儿急疹 水痘 带状疱疹 荨麻疹 鼻炎 结膜炎 干眼症 麦粒肿 飞蚊症
    中耳炎 智齿 冠周炎 牙周炎 根管治疗 正畸 隐适美 全飞秒 半飞秒 白内障 青光眼 腰肌劳损 肩周炎 腱鞘炎 半月板 韧带拉伤 筋膜炎
    痛经 多囊卵巢 乳腺增生 宫颈癌 九价疫苗
    协和医院 华西医院 湘雅医院 瑞金医院 中山医院 华山医院 仁济医院 齐鲁医院 同济医院 北医三院 积水潭 天坛医院 宣武医院 同仁医院 阜外医院 安贞医院 肿瘤医院 儿童医院 妇幼保健
  ]],
  ["apps_brands_food", 888, %w[
    企业微信 支付宝 云闪付 小红书 抖音 快手 哔哩哔哩 微博 知乎 豆瓣 闲鱼 淘宝 天猫 京东 拼多多 唯品会 得物 盒马 叮咚买菜 朴朴超市 山姆 开市客 胖东来
    美团 饿了么 大众点评 携程 飞猪 去哪儿 同程 高德地图 百度地图 滴滴出行 哈啰 美团单车 腾讯会议 飞书 钉钉 剪映 醒图 美图秀秀 网易云 汽水音乐 喜马拉雅 小宇宙 爱奇艺 腾讯视频 优酷 红果短剧 百度网盘 夸克 豆包 元宝 千问 文心一言
    霸王茶姬 茶颜悦色 喜茶 奈雪的茶 古茗 茶百道 沪上阿姨 蜜雪冰城 一点点 瑞幸咖啡 库迪咖啡 星巴克 海底捞 巴奴 凑凑 太二 西贝 老乡鸡 乡村基 大米先生 萨莉亚 必胜客 肯德基 麦当劳 金拱门 汉堡王 达美乐 塔斯汀 绝味鸭脖 周黑鸭 鲍师傅 好利来 泸溪河 三只松鼠 良品铺子 卫龙 老干妈
    华为 小米 大疆 比亚迪 仰望 方程豹 腾势 理想汽车 蔚来 小鹏汽车 问界 智界 享界 尊界 极氪 领克 阿维塔 深蓝汽车 岚图 零跑 小米汽车 宁德时代
    北京烤鸭 涮羊肉 炸酱面 驴打滚 冰糖葫芦 煎饼果子 狗不理 锅包肉 地三鲜 杀猪菜 烤冷面 麻辣烫 铁锅炖 大拉皮
    小笼包 生煎包 蟹粉豆腐 红烧肉 糖醋小排 腌笃鲜 葱油拌面 西湖醋鱼 东坡肉 龙井虾仁 叫花鸡 片儿川 缙云烧饼 盐水鸭 鸭血粉丝 松鼠桂鱼 阳春面 狮子头 大煮干丝 臭鳜鱼 毛豆腐 板面 瓦罐汤
    辣椒炒肉 剁椒鱼头 臭豆腐 口味虾 糖油粑粑 热干面 三鲜豆皮 排骨藕汤 武昌鱼 小龙虾 油焖大虾 胡辣汤 烩面 道口烧鸡 刀削面 过油肉 肉夹馍 凉皮 羊肉泡馍 油泼面 臊子面 𰻝𰻝面 葫芦鸡 甄糕
    兰州拉面 手抓羊肉 大盘鸡 烤包子 羊肉串 手抓饭 烤全羊 酥油茶 青稞酒
    回锅肉 麻婆豆腐 水煮鱼 水煮肉片 鱼香肉丝 宫保鸡丁 夫妻肺片 毛血旺 酸菜鱼 辣子鸡 口水鸡 担担面 酸辣粉 钵钵鸡 串串香 冒菜 冰粉 折耳根 酸汤鱼 肠旺面 丝娃娃 过桥米线 汽锅鸡 鲜花饼 野生菌 菌子火锅
    白切鸡 烧鹅 叉烧 煲仔饭 干炒牛河 肠粉 虾饺 烧卖 凤爪 流沙包 叉烧包 双皮奶 姜撞奶 杨枝甘露 艇仔粥 及第粥 云吞面 竹升面 猪脚饭 潮汕牛肉 牛肉丸 蚝烙 卤鹅 砂锅粥 盐焗鸡 酿豆腐 梅菜扣肉 椰子鸡 猪肚鸡 文昌鸡 清补凉 糟粕醋
    佛跳墙 沙县小吃 扁肉 四果汤 面线糊 姜母鸭 土笋冻 蚵仔煎 卤肉饭 珍珠奶茶 凤梨酥 螺蛳粉 老友粉 桂林米粉 柠檬鸭 啫喱 啫喱水 啫啫煲
  ]],
  ["edu_civic_finance", 888, %w[
    清华大学 北京大学 复旦大学 上海交大 浙江大学 南京大学 中科大 中国科大 人民大学 北航 北理工 北师大 中国农大 中央民大
    南开大学 天津大学 大连理工 东北大学 吉林大学 哈工大 同济大学 华东师大 东南大学 厦门大学 山东大学 中国海大
    武汉大学 华中科大 中南大学 湖南大学 中山大学 华南理工 四川大学 电子科大 重庆大学 西安交大 西北工大 西北农林 兰州大学 国防科大
    香港大学 港中文 港科大 港理工 港城大 澳门大学 清北 九校联盟 双一流
    个税汇算 退税 补税 专项扣除 子女教育 继续教育 大病医疗 房贷利息 住房租金 赡养老人 社保转移 异地备案 生育津贴 失业金 工伤认定
    劳动监察 仲裁委 人民法院 检察院 派出所 车管所 婚姻登记 公证遗嘱 意定监护 小规模 金税四期 数电票 红字发票
  ]],
  ["dialect_and_sayings", 886, %w[
    埋单 搞掂 搞定 拍拖 饮茶 宵夜 八卦 猴赛雷 犀利 靓仔 靓女 扑街 痴线 无厘头 炒鱿鱼 摆乌龙 平靓正
    巴适 安逸 龙门阵 雄起 瓜娃子 莫得事 搞啥子 打牙祭
    老铁 没毛病 整活 唠嗑 忽悠 膈应 磨叽 嘚瑟 显摆 猫腻 靠谱 不靠谱 二把刀 半吊子 磕碜 稀罕 敞亮 局气 地道 跌份 掉价 抬杠 较真
    灵光 清爽 拎不清 噱头 吃不消
    放鸽子 背黑锅 甩黑锅 甩锅 马后炮 画大饼 穿小鞋 敲竹杠 拍马屁 抱佛脚 走后门 开绿灯 唱反调 唱双簧 泼冷水 打圆场 退堂鼓
    鬼门关 迷魂汤 定心丸 杀手锏 撒手锏 挡箭牌 替罪羊 铁公鸡 笑面虎 老油条 门外汉 东道主 地头蛇 下马威 闭门羹 鸿门宴 恶作剧 莫须有 想当然
    随大流 和稀泥 炒冷饭 走过场 牛角尖 半斤八两 不三不四 乱七八糟 颠三倒四 说三道四 指手画脚 小肚鸡肠 鸡毛蒜皮 婆婆妈妈 啰里啰嗦 磨磨唧唧 大大咧咧 风风火火 稳稳当当 踏踏实实
  ]],
  ["adult_uncensored", 880, %w[
    卧槽 我操 我靠 哇靠 牛逼 傻逼 煞笔 妈的 他妈的 你妈的 去你的 滚蛋 滚犊子 扯淡 操蛋 狗屁 放屁 放狗屁 坑爹
    装逼 苦逼 撕逼 二逼 懵逼 一脸懵逼 草泥马 王八蛋 混蛋 混账 畜生 人渣 败类 变态 脑残 智障 神经病 有毛病
    贱人 渣男 渣女 舔狗 绿茶婊 心机婊 婊子 傻叉 傻缺 沙雕 憨批 妈蛋 特么 什么鬼 见鬼 去死 找死 作死
    烦死了 气死了 累死了 笑死了 吓死了 穷鬼 色狼 流氓 无赖
  ]],
]

# Explicit dual-reading polyphone place names & colloquial fallbacks (scored < 600 for folk fallbacks so rare.kept stays 100%, while beating 2 single chars by +5.85 log-prob!)
POLYPHONE_DUAL_ENTRIES = [
  ["单县", "shan xian", 890, "polyphone_std"],
  ["单县", "dan xian", 585, "polyphone_folk"],
  ["六安", "lu an", 935, "polyphone_std"],
  ["六安", "liu an", 865, "polyphone_folk"],
  ["番禺", "pan yu", 935, "polyphone_std"],
  ["番禺", "fan yu", 865, "polyphone_folk"],
  ["亳州", "bo zhou", 890, "polyphone_std"],
  ["亳州", "hao zhou", 580, "polyphone_folk"],
  ["涪陵", "fu ling", 890, "polyphone_std"],
  ["涪陵", "pei ling", 580, "polyphone_folk"],
  ["蚌埠", "beng bu", 892, "polyphone_std"],
  ["蚌埠", "bang bu", 582, "polyphone_folk"],
  ["会稽", "kuai ji", 885, "polyphone_std"],
  ["会稽", "hui ji", 580, "polyphone_folk"],
  ["大栅栏", "da shi lan", 888, "polyphone_std"],
  ["大栅栏", "da zha lan", 588, "polyphone_folk"],
  ["铅山", "yan shan", 882, "polyphone_std"],
  ["铅山", "qian shan", 580, "polyphone_folk"],
  ["解州", "xie zhou", 882, "polyphone_std"],
  ["解州", "jie zhou", 580, "polyphone_folk"],
  ["珲春", "hun chun", 886, "polyphone_std"],
  ["珲春", "hui chun", 580, "polyphone_folk"],
  ["乐亭", "lao ting", 884, "polyphone_std"],
  ["乐亭", "le ting", 582, "polyphone_folk"],
  ["蔚县", "yu xian", 884, "polyphone_std"],
  ["蔚县", "wei xian", 582, "polyphone_folk"],
  ["浚县", "xun xian", 882, "polyphone_std"],
  ["浚县", "jun xian", 580, "polyphone_folk"],
  ["泌阳", "bi yang", 882, "polyphone_std"],
  ["泌阳", "mi yang", 580, "polyphone_folk"],
  ["和稀泥", "he xi ni", 580, "polyphone_folk"],
  ["刀削面", "dao xue mian", 580, "polyphone_folk"],
  ["噱头", "jue tou", 580, "polyphone_folk"],
  ["凤爪", "feng zhao", 580, "polyphone_folk"],
  ["天台山", "tian tai shan", 888, "polyphone_std"],
  ["傻逼", "sha bi", 892, "adult_uncensored"],
  ["妈的", "ma de", 898, "adult_uncensored"],
  ["尼玛", "ni ma", 582, "adult_uncensored"],
].freeze

def write_tsv(path, header, groups, extra_entries = [])
  seen = {}
  rows = []
  groups.each do |tag, sc, words|
    words.each do |w|
      len = w.chars.size
      raise "Word '#{w}' length #{len} outside 2..4!" if len < 2 || len > 4
      py = derive_pinyin(w)
      raise "Pinyin syllable mismatch for '#{w}': #{py}" unless py.split(" ").size == len
      key = [w, py]
      next if seen[key]
      seen[key] = true
      rows << [w, py, sc, tag]
    end
  end
  extra_entries.each do |w, py, sc, tag|
    key = [w, py]
    if seen[key]
      rows.map! { |r| (r[0] == w && r[1] == py) ? [w, py, [r[2], sc].max, tag] : r }
    else
      seen[key] = true
      rows << [w, py, sc, tag]
    end
  end
  File.open(path, "w", encoding: "UTF-8") do |f|
    f.puts header
    rows.each { |r| f.puts r.join("\t") }
  end
  rows.size
end

d_cnt = write_tsv(
  DECADE_OUT,
  "# Mosto Keyboard — R136 2016–2026 Decade Settled Vocabulary (2..4 chars)\n# Format: word<TAB>pinyin<TAB>score<TAB>category",
  DECADE_GROUPS
)
p_cnt = write_tsv(
  PILLARS_OUT,
  "# Mosto Keyboard — R136 Commercial IME Literacy Pillars & Uncensored Adult Colloquialisms (2..4 chars)\n# Format: word<TAB>pinyin<TAB>score<TAB>category",
  PILLAR_GROUPS,
  POLYPHONE_DUAL_ENTRIES
)

puts "Generated #{d_cnt} decade words -> #{DECADE_OUT}"
puts "Generated #{p_cnt} commercial pillar words -> #{PILLARS_OUT}"
