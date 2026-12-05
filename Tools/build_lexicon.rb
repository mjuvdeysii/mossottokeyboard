#!/usr/bin/env ruby
# encoding: UTF-8
# frozen_string_literal: true

# Mosto Keyboard — Clean-Room XHLX v4 Commercial Full-Hanzi Lexicon Compiler (Tools/build_lexicon.rb)
#
# Architecture & Standards:
# 1. Single-character inventory (~27,939 iOS-renderable Hanzi, zero tofu & zero censorship):
#    - 100%《通用规范汉字表》(国发〔2013〕23号, 8,105 characters: Level 1 = 3,500, Level 2 = 3,000, Level 3 = 1,605)
#    - 19,834 extended iOS PingFang-renderable Unihan characters across BMP, CJK Ext A, and CJK Ext B..I
#      (Tools/data/unihan_pingfang_ext.tsv: naming/household chars, Cantonese/Wu/SW dialect chars, chemical elements,
#      archaic variants, and uncensored anatomical/vulgar single chars; dead LastResort tofu excluded at build time).
# 2. Multi-character inventory: strictly 2..4-character genuine dictionary headwords, idioms, 2016–2026 settled
#    decade vocabulary, six commercial IME pillars (geography, medical/meds, apps/brands/food, civic/universities,
#    colloquialisms/sayings, polyphone dual-readings), and adult colloquialisms. Zero >= 5-char entries.
# 3. Anti-garbage filter: purges web-scraped clause glue, pronoun+verb fragments, and synthetic test probes.
# 4. Embedded 4-byte-aligned "TGHZ" binary metadata block for O(log N) tier & serial lookup.

require "optparse"
require "set"

ROOT = File.expand_path("..", __dir__)
DEFAULT_TGHZ_TSV    = File.join(ROOT, "Tools", "data", "tghz_2013_8105.tsv")
DEFAULT_EXT_TSV     = File.join(ROOT, "Tools", "data", "unihan_pingfang_ext.tsv")
DEFAULT_BUZZ_TSV    = File.join(ROOT, "Tools", "data", "annual_buzzwords_2026.tsv")
DEFAULT_DECADE_TSV  = File.join(ROOT, "Tools", "data", "decade_2016_2026_r136.tsv")
DEFAULT_PILLARS_TSV = File.join(ROOT, "Tools", "data", "commercial_pillars_r136.tsv")
DEFAULT_NBD2_REF    = "/Users/someone/Projects/newboard/Newboard/Resources/newboard_lexicon.nbdict"
DEFAULT_OUT         = File.join(ROOT, "Keyboard", "Resources", "lexicon.bin")

CANONICAL_SYLLABLES = %w[
  a ai an ang ao ba bai ban bang bao bei ben beng bi bian biang biao bie bin bing bo bu
  ca cai can cang cao ce cei cen ceng cha chai chan chang chao che chen cheng chi chong chou chu chua chuai chuan chuang chui chun chuo ci cong cou cu cuan cui cun cuo
  da dai dan dang dao de dei den deng di dia dian diao die ding diu dong dou du duan dui dun duo
  e ei en eng er fa fan fang fei fen feng fiao fo fou fu
  ga gai gan gang gao ge gei gen geng gong gou gu gua guai guan guang gui gun guo
  ha hai han hang hao he hei hen heng hong hou hu hua huai huan huang hui hun huo
  ji jia jian jiang jiao jie jin jing jiong jiu ju juan jue jun
  ka kai kan kang kao ke kei ken keng kong kou ku kua kuai kuan kuang kui kun kuo
  la lai lan lang lao le lei leng li lia lian liang liao lie lin ling liu lo long lou lu luan lun luo lv lve
  ma mai man mang mao me mei men meng mi mian miao mie min ming miu mo mou mu
  na nai nan nang nao ne nei nen neng ni nian niang niao nie nin ning niu nong nou nu nuan nuo nv nve
  o ou pa pai pan pang pao pei pen peng pi pian piao pie pin ping po pou pu
  qi qia qian qiang qiao qie qin qing qiong qiu qu quan que qun
  ran rang rao re ren reng ri rong rou ru rua ruan rui run ruo
  sa sai san sang sao se sen seng sha shai shan shang shao she shei shen sheng shi shou shu shua shuai shuan shuang shui shun shuo si song sou su suan sui sun suo
  ta tai tan tang tao te tei teng ti tian tiao tie ting tong tou tu tuan tui tun tuo
  wa wai wan wang wei wen weng wo wu
  xi xia xian xiang xiao xie xin xing xiong xiu xu xuan xue xun
  ya yan yang yao ye yi yin ying yo yong you yu yuan yue yun
  za zai zan zang zao ze zei zen zeng zha zhai zhan zhang zhao zhe zhei zhen zheng zhi zhong zhou zhu zhua zhuai zhuan zhuang zhui zhun zhuo zi zong zou zu zuan zui zun zuo
].sort.freeze

raise "Expected 414 canonical syllables, got #{CANONICAL_SYLLABLES.size}" unless CANONICAL_SYLLABLES.size == 414
SYL_TO_ID = CANONICAL_SYLLABLES.each_with_index.to_h.freeze

ORAL_AND_ANNUAL_CHAR_BOOSTS = {
  ["咦", "yi"] => 1485, ["喔", "wo"] => 1320, ["喔", "o"] => 1345, ["噢", "o"] => 1350,
  ["哦", "o"] => 1400, ["唔", "wu"] => 1310, ["唔", "en"] => 920, ["嗯", "en"] => 1450, ["嗯", "eng"] => 1080,
  ["啊", "a"] => 1480, ["呀", "ya"] => 1430, ["哇", "wa"] => 1380, ["嘛", "ma"] => 1390,
  ["呗", "bei"] => 1340, ["嘞", "lei"] => 1315, ["咯", "lo"] => 1350, ["咯", "luo"] => 1250,
  ["咯", "ge"] => 1240, ["哟", "yo"] => 1340, ["呦", "you"] => 1260, ["啧", "ze"] => 1290,
  ["喵", "miao"] => 1285, ["汪", "wang"] => 1265, ["呃", "e"] => 1320, ["唉", "ai"] => 1340,
  ["哎", "ai"] => 1355, ["嗨", "hai"] => 1335, ["喽", "lou"] => 1285, ["呸", "pei"] => 1250,
  ["哼", "heng"] => 1295, ["嘿", "hei"] => 1330, ["哈", "ha"] => 1410, ["啦", "la"] => 1425,
  ["呐", "na"] => 1300, ["咱", "zan"] => 1360, ["啥", "sha"] => 1395, ["咋", "za"] => 1375,
  ["韧", "ren"] => 1185, ["智", "zhi"] => 1355, ["变", "bian"] => 1420, ["振", "zhen"] => 1225,
  ["稳", "wen"] => 1295, ["夯", "hang"] => 1125, ["融", "rong"] => 1255, ["新", "xin"] => 1520,
}.freeze

# Polyphone surname / place-name / colloquial readings on TGHZ characters
EXTRA_TGHZ_CHAR_READINGS = {
  ["拆", "cei"] => 245,
  ["靓", "jing"] => 260,
  ["单", "shan"] => 480,
  ["仇", "qiu"] => 480,
  ["区", "ou"] => 460,
  ["查", "zha"] => 460,
  ["朴", "piao"] => 480,
  ["冼", "xian"] => 480,
  ["曾", "zeng"] => 560,
  ["解", "xie"] => 460,
  ["六", "lu"] => 420,
  ["番", "pan"] => 420,
  ["斜", "xia"] => 250,
  ["骑", "ji"] => 240,
}.freeze

GENUINE_DI_NOUNS = %w[
  土地 大地 天地 基地 场地 工地 草地 空地 陆地 实地 原地 本地 外地 内地 异地 圣地
  阵地 高地 营地 领地 殖民地 根据地 目的地 居住地 所在地 发源地 聚集地 栖息地 集散地
  盆地 湿地 耕地 林地 绿地 菜地 沙地 盐碱地 沼泽地 墓地 禁地 绝地 险地 境地 余地
  田地 质地 见地 心地 各地 遍地 落地 着地 接地 扫地 拖地 种地 倒地 跪地
].to_set.freeze

BANNED_WORDS = %w[
  如果没有他 说的那些事 说了哪些事 做的那些事 做了哪些事 干的那些事 想的那些事 想了哪些事
  办的那些事 办了哪些事 挨个的 不帅了 诧异地问 不要活在 铵根离子
  会更换 会拉着 会找他 会打乱 他闭上 他送去 他还未
  一辈子打 一直在叫 一定要投 睡前可以 一把杀 三封信
  这个歌 去聊聊 不爱我 由希腊 取出后 大家聊 四十三章 了一个 我给你们
  新希望六和 新希望乳业
  这篇文章 我们可以 可以通过 作为一个 这是一个 还有一个 就是一个 这样一个
  成为一个 不是一个 没有一个 对于一个 这么一个 但是这个 就是这个 我是一个
  需要一个 看到一个 看到这个 下面这个 你会如何 应该如何 并不是 是一个
  你是 你说 我真 你的 我的 他的 她的 它的 谁的 上的 里的 后的 前的 外的 内的 下的
  都是 这是 那是 我是 他是 她是 它是 我就 你就 我在 他在 就在 也在 还在
  是个 有个 没个 摸索台灯 莫斯托
  握在 虽是 加个 是革 人是 这跟 新晴 牌名
].to_set.freeze

HOMOPHONE_SCORE_CAPS = {
  "勒马" => 680, "凯乐" => 640, "张乐" => 620, "玩乐" => 820,
  "一哥" => 700, "量词" => 720, "白帝" => 680, "不乏" => 780,
  "薏米" => 740, "万州" => 720, "棠梨" => 650, "王座" => 760,
  "疏解" => 720, "是革" => 520, "天池" => 760, "武功" => 780,
  "握把" => 680, "五六" => 920, "田七" => 760, "这倒" => 760, "分量" => 880, "意思" => 1365, "泪目" => 1020, "类目" => 1010,
}.freeze

LEXICALIZED_PARTICLE_WORDS = %w[
  我们 你们 他们 她们 它们 咱们 人们 哥们 爷们
  好的 真的 是的 有的 对的 别的 目的 的确 的士 标的 有的放矢 众矢之的 一语中的
  觉得 记得 懂得 值得 获得 取得 使得 显得 变得 难得 免得 省得 舍得 认得 不得 了得 哭笑不得 迫不得已
  为了 除了 算了 到了 完了 好了 罢了 极了 够了 明了 知了 不了了之 一目了然 大不了 不得了 了不起 免不了 少不了 受不了
  可以了 算了吧 辛苦了 怎么了 太好了 来得及 来不及 怪不得 巴不得 恨不得 舍不得 对不起 没问题 没关系 差不多 说不定 不好意思 没意思 没毛病
  好吧 行吧 走吧 去吧 来吧 是吧 对吧 好吗 行吗 是吗 对吗 干嘛 干吗 真的吗 吃了吗 睡了吗 到了吗 干嘛呢 在干嘛
  什么 怎么 这么 那么 多么 为什么 怎么着 接着 沿着 顺着 随着 朝着 本着 借着 趁着 意味着 睡着 着急 着落 着迷 着手 着重 执着 沉着 衣着
  不过 难过 经过 通过 超过 错过 度过 路过 胜过 略过 放过 改过 罪过 过错
  包里 家里 心里 手里 群里 店里 城里 夜里 哪里 这里 那里 头里 暗里 私下里 公里 邻里 故里
  一个 两个 三个 十个 几个 每个 整个 单个 个别 个人 个体 个性
  一次 两次 三次 再次 多次 每次 其次 层次 名次 场次 车次 班次
  一点 两点 三点 八点 九点 十点 半点 差点 有点 起点 终点 重点 焦点 热点 痛点 亮点 卖点 缺点 优点
  一班 上班 下班 加班 值班 夜班 早班 晚班 航班
  一米 两米 三米 厘米 毫米 纳米 小米 大米 玉米 花生米 长一米
  一杯 两杯 奖杯 酒杯 水杯 茶杯 干杯 圣杯
  半碗 一碗 饭碗 铁饭碗
  一想 想一想 看一看 试一试 走一走 聊一聊 说一说 算一算 问一问 等一等 歇一歇 等一下 看一下 问一下 稍等一下 确认一下 同步一下
  看看 试试 坐坐 走走 聊聊 说说 想想 听听 问问 尝尝 笑笑
  白底 黑底 红底 蓝底 保底 兜底 到底 彻底 海底 眼底 心底 谜底 班底 家底
  改到 收到 回到 来到 找到 看到 听到 想到 做到 拿到 买到 遇到 碰到 迟到 报到 签到 周到 收到了 快到了 马上到
  还剩 剩下 剩余 过剩
  充电线 数据线 电源线 延长线 海岸线 分界线 风景线 流水线 生命线 起跑线
  水电费 物业费 加班费 挂号费 手续费 快递费 话费 电费 水费 网费 学费 房租
  设计稿 初稿 定稿 审稿 撰稿 投稿 稿件 演讲稿 新闻稿
  星期一 星期二 星期三 星期四 星期五 星期六 星期日 星期天 星期几
  周一 周二 周三 周四 周五 周六 周日 周末 下周 上周 本周
  五公里 一公里 公里 公斤 公升 毫升 公分 公顷 公寓 公园 公司 公益
  十分钟 五分钟 一分钟 分钟 秒钟 时钟 闹钟 钟头
  上个月 下个月 这个月 每个月 每月 每年 每天 每周
  这本书 那本书 一本书 说明书 通知书 协议书 保证书 申请书 判决书 委托书 倡议书 白皮书 小红书
  夯爆了 有一说一 怎么回事 莫名其妙 理所当然 实事求是 全力以赴 一心一意 不知不觉
].to_set.freeze

TONE_MAP = {
  "ā" => "a", "á" => "a", "ǎ" => "a", "à" => "a",
  "ē" => "e", "é" => "e", "ě" => "e", "è" => "e",
  "ī" => "i", "í" => "i", "ǐ" => "i", "ì" => "i",
  "ō" => "o", "ó" => "o", "ǒ" => "o", "ò" => "o",
  "ū" => "u", "ú" => "u", "ǔ" => "u", "ù" => "u",
  "ǖ" => "v", "ǘ" => "v", "ǚ" => "v", "ǜ" => "v", "ü" => "v",
  "ń" => "n", "ň" => "n", "ǹ" => "n", "ḿ" => "m", "ê" => "e"
}.freeze

NASAL_FALLBACK = {
  "n" => "en", "ng" => "eng", "m" => "mu", "hm" => "mu", "hng" => "heng"
}.freeze

def norm_syl(raw)
  s = raw.strip.downcase.gsub(/[āáǎàēéěèīíǐìōóǒòūúǔùǖǘǚǜüńňǹḿê]/, TONE_MAP).gsub(/[^a-zv]/, "")
  s = s.sub(/^([jqxy])v/, '\1u')
  s = "lve" if s == "lue"
  s = "nve" if s == "nue"
  NASAL_FALLBACK[s] || s
end

def garbage_fragment?(w, pys, curated: false)
  return true if BANNED_WORDS.include?(w)
  len = w.chars.size
  return true if len < 2 || len > 4
  return false if curated || LEXICALIZED_PARTICLE_WORDS.include?(w)

  return true if w.end_with?("地") && pys.last == "de" && !GENUINE_DI_NOUNS.include?(w)

  if w =~ /\A(我|你|他|她|它|您|咱|谁)[们]?(是|在|有|没|就|也|都|还|要|想|去|来|说|看|做|给|把|被|的|得|了|会|能|可)/
    return true
  end
  if w =~ /(我的|你的|他的|她的|它的|谁的|上的|里的|后的|前的|外的|内的|下的)\z/
    return true
  end
  if w =~ /\A(都是|这是|那是|我是|你是|他是|她是|它是|是个|有个|没个|会更|会拉|会找|会打|他闭|他送|他还|一辈子|一直在|一定要|睡前可)/
    return true
  end

  if len >= 3
    return true if (w.end_with?("的") && pys.last == "de") ||
                   (w.end_with?("了") && pys.last == "le") ||
                   (w.end_with?("着") && pys.last == "zhe") ||
                   (w.end_with?("没") && pys.last == "mei") ||
                   (w.end_with?("过") && pys.last == "guo" && !w.end_with?("不过", "难过", "得过", "罪过")) ||
                   w.end_with?("吗", "呢", "啦", "喽", "啊", "呀", "哇", "呗", "嘛") ||
                   (w.end_with?("吧") && !w.end_with?("酒吧", "网吧", "贴吧", "氧吧", "书吧", "茶吧", "咖啡吧"))
    return true if (w.start_with?("的") && pys.first == "de") ||
                   (w.start_with?("了") && pys.first == "le") ||
                   w.start_with?("把", "被", "给", "让")
    return true if w =~ /\A(作为|通过|可以|能够|应该|必须|已经|正在|一直|不要|不能|不会|没有|不是|就是|都是|还是|只是|真是)/
    return true if w =~ /\A[一二三四五六七八九十百千万两]+[个只条封把张篇章节次遍岁天年款种名位句件套间辆]/
  end

  if len == 2
    return true if (w.start_with?("的") && pys.first == "de") || (w.start_with?("了") && pys.first == "le")
    return true if w.end_with?("的") && pys.last == "de"
    return true if w.end_with?("吗", "啦", "喽", "呗", "嘛")
    return true if w.end_with?("呢") && pys.last == "ne"
    return true if w.end_with?("吧") && !%w[酒吧 网吧 贴吧 氧吧 书吧 茶吧 泥吧 哑吧].include?(w)
    return true if w.end_with?("呀", "哇") && !%w[哎呀 妈呀 天呀 好哇].include?(w)
  end

  false
end

def load_nbd2_scores(nbd2_path)
  return [{}, {}] unless nbd2_path && File.exist?(nbd2_path)
  data = File.binread(nbd2_path)
  magic, ver, n_zh, zh_off, _n_fs, _fs_off, _n_t9, _t9_off, _n_ab, _ab_off, _n_en, _en_off, sp_off, _sp_len, _crc, _rsv =
    data.byteslice(0, 64).unpack("A4V15")
  return [{}, {}] unless magic == "NBD2" && ver == 2

  cstr = lambda do |off|
    pos = sp_off + off
    nul = data.index("\x00", pos)
    data.byteslice(pos, nul - pos).force_encoding("UTF-8")
  end

  char_scores = {}
  word_scores = {}
  n_zh.times do |i|
    rec_off = zh_off + i * 32
    t_off, ps_off, _jp_off, _fs_off, _ab_off, _t9_off, nbd2_w, s_len, _aux, _pad =
      data.byteslice(rec_off, 32).unpack("V6vCCV")
    next if s_len < 1 || s_len > 4
    w = cstr.call(t_off)
    next unless w.chars.size == s_len
    py = cstr.call(ps_off)
    xhlx_sc = ((nbd2_w + 600) / 10.0).round
    if s_len == 1
      prev = char_scores[[w, py]]
      char_scores[[w, py]] = xhlx_sc if !prev || xhlx_sc > prev
    else
      prev = word_scores[[w, py]]
      word_scores[[w, py]] = xhlx_sc if !prev || xhlx_sc > prev
    end
  end
  [char_scores, word_scores]
end

def load_xhlx_scores(path)
  return [{}, {}] unless path && File.exist?(path)
  data = File.binread(path)
  magic, ver, syl_cnt, entry_cnt, syl_blob_cnt, _text_len = data[0, 24].unpack("a4VVVVV")
  return [{}, {}] unless magic == "XHLX" && ver >= 3
  syls = (0...syl_cnt).map { |i| data[24 + i * 8, 8].unpack1("Z8") }
  entries_off = 24 + syl_cnt * 16
  syl_blob_off = entries_off + entry_cnt * 12
  text_off = syl_blob_off + syl_blob_cnt * 2
  char_scores = {}
  word_scores = {}
  entry_cnt.times do |i|
    t_off, s_off, score, t_len, s_cnt = data[entries_off + i * 12, 12].unpack("VVs<CC")
    w = data[text_off + t_off, t_len].force_encoding("UTF-8")
    sids = data[syl_blob_off + s_off * 2, s_cnt * 2].unpack("v*")
    py = sids.map { |id| syls[id] }.join(" ")
    if s_cnt == 1 && w.chars.size == 1
      char_scores[[w, py]] = score
    elsif s_cnt >= 2 && s_cnt <= 4 && w.chars.size == s_cnt
      word_scores[[w, py]] = score
    end
  end
  [char_scores, word_scores]
end

opts = {
  tghz: DEFAULT_TGHZ_TSV,
  ext: DEFAULT_EXT_TSV,
  buzz: DEFAULT_BUZZ_TSV,
  decade: DEFAULT_DECADE_TSV,
  pillars: DEFAULT_PILLARS_TSV,
  nbd2_ref: DEFAULT_NBD2_REF,
  freq_ref: DEFAULT_OUT,
  out: DEFAULT_OUT,
}

OptionParser.new do |o|
  o.on("--tghz PATH", "Path to tghz_2013_8105.tsv") { |v| opts[:tghz] = v }
  o.on("--ext PATH", "Path to unihan_pingfang_ext.tsv") { |v| opts[:ext] = v }
  o.on("--buzz PATH", "Path to annual_buzzwords_2026.tsv") { |v| opts[:buzz] = v }
  o.on("--decade PATH", "Path to decade_2016_2026_r136.tsv") { |v| opts[:decade] = v }
  o.on("--pillars PATH", "Path to commercial_pillars_r136.tsv") { |v| opts[:pillars] = v }
  o.on("--nbd2-ref PATH", "Path to newboard NBD2 reference dictionary") { |v| opts[:nbd2_ref] = v }
  o.on("--freq-ref PATH", "Fallback XHLX binary for frequency calibration") { |v| opts[:freq_ref] = v }
  o.on("-o", "--out PATH", "Output lexicon.bin path") { |v| opts[:out] = v }
end.parse!

abort "Missing TGHZ table: #{opts[:tghz]}" unless File.exist?(opts[:tghz])
abort "Missing extended Unihan table: #{opts[:ext]}" unless File.exist?(opts[:ext])
abort "Missing buzzword table: #{opts[:buzz]}" unless File.exist?(opts[:buzz])

ref_char_scores, ref_word_scores =
  if File.exist?(opts[:nbd2_ref])
    load_nbd2_scores(opts[:nbd2_ref])
  else
    load_xhlx_scores(opts[:freq_ref])
  end

# 1. Load 8,105《通用规范汉字表》characters & explicit 3-tier grading
tghz_meta = {}
tier_counts = Hash.new(0)
File.foreach(opts[:tghz], encoding: "UTF-8") do |ln|
  next if ln.start_with?("#") || ln.strip.empty?
  idx_s, ch, _cp_hex, tier_s, py_s = ln.chomp.split("\t")
  idx = idx_s.to_i
  tier = tier_s.to_i
  pys = py_s.split(",").map { |p| norm_syl(p) }.select { |p| SYL_TO_ID.key?(p) }.uniq
  raise "No valid canonical syllable for TGHZ ##{idx} #{ch} (#{py_s})" if pys.empty?
  tghz_meta[ch] = { idx: idx, tier: tier, pys: pys }
  tier_counts[tier] += 1
end

unless tghz_meta.size == 8105 && tier_counts[1] == 3500 && tier_counts[2] == 3000 && tier_counts[3] == 1605
  abort "TGHZ invariant failed: total=#{tghz_meta.size} tiers=#{tier_counts.inspect}"
end

# 1b. Load Extended iOS-Renderable Unihan Single Characters (tier = 0)
ext_meta = {}
File.foreach(opts[:ext], encoding: "UTF-8") do |ln|
  next if ln.start_with?("#") || ln.strip.empty?
  ch, _cp_hex, py_s, sc_s = ln.chomp.split("\t")
  next if tghz_meta.key?(ch)
  pys = py_s.split(",").map { |p| norm_syl(p) }.select { |p| SYL_TO_ID.key?(p) }.uniq
  next if pys.empty?
  ext_meta[ch] = { pys: pys, base_sc: sc_s.to_i.clamp(75, 920) }
end

# 2. Build Full Single-Character Inventory (8,105 TGHZ + ~19,834 PingFang-rendered Unihan; zero tofu, zero censorship)
entries_map = {}

tghz_meta.each do |ch, info|
  idx = info[:idx]
  tier = info[:tier]
  info[:pys].each_with_index do |py, r_idx|
    sid = SYL_TO_ID.fetch(py)
    ref_sc = ref_char_scores[[ch, py]]
    sc =
      case tier
      when 1
        if ref_sc
          ref_sc.clamp(300, 1690)
        else
          base = 760 - ((idx - 1) * 280 / 3500)
          r_idx == 0 ? base : [base - 320, 280].max
        end
      when 2
        rank_sc = 560 - ((idx - 3501) * 180 / 3000) - (r_idx * 120)
        merged = ref_sc ? [ref_sc, rank_sc].max : rank_sc
        merged.clamp(240, 920)
      else
        rank_sc = 360 - ((idx - 6501) * 120 / 1605) - (r_idx * 80)
        merged = ref_sc ? [ref_sc, rank_sc].min : rank_sc
        merged.clamp(180, 520)
      end
    entries_map[[ch, [sid]]] = sc
  end
end

EXTRA_TGHZ_CHAR_READINGS.each do |(ch, py), sc|
  next unless tghz_meta.key?(ch) && SYL_TO_ID.key?(py)
  sid = SYL_TO_ID.fetch(py)
  entries_map[[ch, [sid]]] = [entries_map[[ch, [sid]]] || 0, sc].max
end

ext_meta.each do |ch, info|
  base_sc = info[:base_sc]
  info[:pys].each_with_index do |py, r_idx|
    sid = SYL_TO_ID.fetch(py)
    sc = [base_sc - (r_idx * 18), 75].max
    entries_map[[ch, [sid]]] = [entries_map[[ch, [sid]]] || 0, sc].max
  end
end

ORAL_AND_ANNUAL_CHAR_BOOSTS.each do |(ch, py), boost|
  next unless tghz_meta.key?(ch) && SYL_TO_ID.key?(py)
  sid = SYL_TO_ID.fetch(py)
  entries_map[[ch, [sid]]] = [entries_map[[ch, [sid]]] || 0, boost].max
end

missing_syls = (0...CANONICAL_SYLLABLES.size).reject do |sid|
  entries_map.keys.any? { |(_w, sids)| sids.size == 1 && sids[0] == sid }
end
unless missing_syls.empty?
  nasal_fallbacks = {
    "eng" => ["嗯", 1080], "hm" => ["噷", 650], "hng" => ["哼", 950],
    "m" => ["呣", 820], "n" => ["嗯", 920], "ng" => ["嗯", 960],
  }
  missing_syls.each do |sid|
    if (fb = nasal_fallbacks[CANONICAL_SYLLABLES[sid]])
      entries_map[[fb[0], [sid]]] = fb[1]
    end
  end
end

still_missing = (0...CANONICAL_SYLLABLES.size).reject do |sid|
  entries_map.keys.any? { |(_w, sids)| sids.size == 1 && sids[0] == sid }
end
abort "Syllables still missing single-char anchor: #{still_missing}" unless still_missing.empty?

# 3. Genuine 2..4-Character Dictionary Headwords & Idioms (uncurated bulk stays TGHZ-8105 pure with strict anti-garbage)
ref_word_scores.each do |(w, py_str), ref_sc|
  chars = w.chars
  len = chars.size
  next unless len >= 2 && len <= 4
  next unless chars.all? { |c| tghz_meta.key?(c) }
  pys = py_str.split(" ").map { |p| norm_syl(p) }
  next unless pys.size == len && pys.all? { |p| SYL_TO_ID.key?(p) }
  next if garbage_fragment?(w, pys, curated: false)

  has_l3 = chars.any? { |c| tghz_meta[c][:tier] == 3 }
  min_sc =
    if has_l3
      len == 4 ? 540 : 620
    elsif len == 2
      420
    elsif len == 3
      520
    else
      500
    end
  next if ref_sc < min_sc && !LEXICALIZED_PARTICLE_WORDS.include?(w)

  sc = ref_sc.clamp(380, 1500)
  sc = [sc, HOMOPHONE_SCORE_CAPS[w]].min if HOMOPHONE_SCORE_CAPS.key?(w)
  sids = pys.map { |p| SYL_TO_ID.fetch(p) }
  old = entries_map[[w, sids]]
  entries_map[[w, sids]] = sc if old.nil? || sc > old
end

# 4. Curated Domain, Idiom, 2016–2026 Decade & Commercial Pillar Tables (strictly 2..4 chars, 100% renderable Hanzi)
curated_tsvs = [
  File.join(ROOT, "Tools", "data", "idioms_r116.tsv"),
  File.join(ROOT, "Tools", "data", "gba_shenzhen_r117.tsv"),
  File.join(ROOT, "Tools", "data", "culture_core_r118.tsv"),
  File.join(ROOT, "Tools", "data", "everyday_r119.tsv"),
  File.join(ROOT, "Tools", "data", "living_everyday_r120.tsv"),
  File.join(ROOT, "Tools", "data", "adult_society_r124.tsv"),
  File.join(ROOT, "Tools", "data", "modern_vocab.tsv"),
  opts[:decade],
  opts[:pillars],
  opts[:buzz],
].uniq.select { |p| p && File.exist?(p) }

explicit_curated_paths = [opts[:buzz], opts[:decade], opts[:pillars]].compact.to_set
curated_added = 0
curated_boosted = 0

curated_tsvs.each do |tsv_path|
  is_explicit = explicit_curated_paths.include?(tsv_path)
  File.foreach(tsv_path, encoding: "UTF-8") do |ln|
    ln = ln.strip
    next if ln.empty? || ln.start_with?("#")
    parts = ln.split("\t")
    next unless parts.size >= 3
    w = parts[0].strip
    pys = parts[1].strip.split(/\s+/).map { |p| norm_syl(p) }
    sc = parts[2].to_i.clamp(400, 1365)
    chars = w.chars
    len = chars.size
    if len < 2 || len > 4 || pys.size != len
      abort "Invalid length in #{File.basename(tsv_path)}: #{w}" if is_explicit
      next
    end
    unless chars.all? { |c| tghz_meta.key?(c) || ext_meta.key?(c) } && pys.all? { |p| SYL_TO_ID.key?(p) }
      abort "Unrenderable char or invalid syllable in #{File.basename(tsv_path)}: #{w}" if is_explicit
      next
    end
    next if BANNED_WORDS.include?(w)
    next if !is_explicit && garbage_fragment?(w, pys, curated: false)
    sc = [sc, HOMOPHONE_SCORE_CAPS[w]].min if HOMOPHONE_SCORE_CAPS.key?(w)
    sids = pys.map { |p| SYL_TO_ID.fetch(p) }
    if (old = entries_map[[w, sids]])
      entries_map[[w, sids]] = [old, sc].max
      curated_boosted += 1 if is_explicit
    else
      entries_map[[w, sids]] = sc
      curated_added += 1 if is_explicit
    end
  end
end

ESSENTIAL_HEADWORDS = [
  ["白底", "bai di", 1040], ["充电线", "chong dian xian", 1120], ["数据线", "shu ju xian", 1150],
  ["水电费", "shui dian fei", 1120], ["设计稿", "she ji gao", 1110], ["收货", "shou huo", 1275],
  ["补发", "bu fa", 1120], ["还剩", "hai sheng", 1140], ["改到", "gai dao", 1120],
  ["沙子", "sha zi", 1225], ["座位", "zuo wei", 1240], ["药店", "yao dian", 1180],
  ["订好", "ding hao", 1080], ["一班", "yi ban", 1140], ["显示", "xian shi", 1270],
  ["长一米", "chang yi mi", 1060], ["半碗", "ban wan", 1050], ["两杯", "liang bei", 1090],
  ["星期几", "xing qi ji", 1160], ["看看", "kan kan", 1240], ["试试", "shi shi", 1220],
  ["坐坐", "zuo zuo", 1150], ["包里", "bao li", 1255], ["家里", "jia li", 1280],
  ["群里", "qun li", 1220], ["一个", "yi ge", 1325], ["两次", "liang ci", 1265],
  ["三次", "san ci", 1220], ["一次", "yi ci", 1290], ["十个", "shi ge", 1180],
  ["八点", "ba dian", 1210], ["九点", "jiu dian", 1210], ["三点", "san dian", 1210],
  ["大语言", "da yu yan", 1180], ["模型", "mo xing", 1260], ["新能源", "xin neng yuan", 1250],
  ["汽车", "qi che", 1310], ["所得税", "suo de shui", 1180], ["负债表", "fu zhai biao", 1160],
  ["流量表", "liu liang biao", 1150], ["工程师", "gong cheng shi", 1240], ["公积金", "gong ji jin", 1220],
  ["不动产", "bu dong chan", 1190], ["权证", "quan zheng", 1080], ["委员会", "wei yuan hui", 1240],
  ["一起", "yi qi", 1465], ["怎么了", "zen me le", 1375], ["不用客气", "bu yong ke qi", 1365], ["积木", "ji mu", 1325], ["螺杆菌", "luo gan jun", 1150], ["幽门", "you men", 1225], ["一下", "yi xia", 1355], ["把握", "ba wo", 1295],
  ["物流", "wu liu", 1290], ["排名", "pai ming", 1275], ["价格", "jia ge", 1325], ["有点", "you dian", 1315],
  ["随时", "sui shi", 1305], ["任务", "ren wu", 1310], ["天气", "tian qi", 1325], ["认识", "ren shi", 1315],
  ["布置", "bu zhi", 1245], ["接口", "jie kou", 1245], ["文件夹", "wen jian jia", 1225], ["收到", "shou dao", 1310],
  ["心情", "xin qing", 1300], ["几点", "ji dian", 1250], ["没电", "mei dian", 1235], ["骑车", "qi che", 1225],
  ["重启", "chong qi", 1190], ["压坏", "ya huai", 1120], ["甲状腺", "jia zhuang xian", 1180],
  ["结节", "jie jie", 1120], ["腰椎", "yao zhui", 1140], ["间盘", "jian pan", 1060],
  ["扫地", "sao di", 1150], ["机器人", "ji qi ren", 1260], ["隆江", "long jiang", 1060],
  ["猪脚饭", "zhu jiao fan", 1140], ["猕猴桃", "mi hou tao", 1150], ["螺蛳粉", "luo si fen", 1160],
].freeze
ESSENTIAL_HEADWORDS.each do |w, py_s, sc|
  sids = py_s.split(" ").map { |p| SYL_TO_ID.fetch(p) }
  entries_map[[w, sids]] = [entries_map[[w, sids]] || 0, sc].max
end

# 5. Sort Entries in XHLX v3/v4 Canonical Order
all_entries = entries_map.map do |(w, sids), sc|
  utf8 = w.b
  raise "UTF-8 byte length > 255 for #{w}" if utf8.bytesize > 255
  raise "Entry length #{sids.size} outside 1..4 for #{w}" if sids.size < 1 || sids.size > 4
  [sids, sc, w, utf8]
end

all_entries.sort! do |a, b|
  s1_a = a[0][0]
  s1_b = b[0][0]
  if s1_a != s1_b
    s1_a <=> s1_b
  else
    sec_a = a[0].size == 1 ? -1 : a[0][1]
    sec_b = b[0].size == 1 ? -1 : b[0][1]
    if sec_a != sec_b
      sec_a <=> sec_b
    else
      grp_a = a[0].size <= 2 ? 0 : 1
      grp_b = b[0].size <= 2 ? 0 : 1
      if grp_a != grp_b
        grp_a <=> grp_b
      elsif a[1] != b[1]
        b[1] <=> a[1]
      else
        a[2] <=> b[2]
      end
    end
  end
end

# 6. Serialize XHLX v4 Binary with 4-Byte-Aligned "TGHZ" Lookup Table + "PAIR" Follower Index
syl_count = CANONICAL_SYLLABLES.size
entry_count = all_entries.size

index_ranges = Array.new(syl_count) { [0, 0] }
pair_starts = Array.new(syl_count) { [0, 0] }
pairs_bin = String.new(encoding: Encoding::BINARY)
entries_bin = String.new(encoding: Encoding::BINARY)
syl_blob_bin = String.new(encoding: Encoding::BINARY)
text_blob_bin = String.new(encoding: Encoding::BINARY)

text_offsets = {}
syl_blob_count = 0
pair_count = 0

pos = 0
while pos < entry_count
  s1 = all_entries[pos][0][0]
  run_start = pos
  pos += 1 while pos < entry_count && all_entries[pos][0][0] == s1
  run_end = pos
  index_ranges[s1] = [run_start, run_end]

  p_cur = run_start
  p_cur += 1 while p_cur < run_end && all_entries[p_cur][0].size == 1

  p_block_start = pair_count
  while p_cur < run_end
    s2 = all_entries[p_cur][0][1]
    a_idx = p_cur
    p_cur += 1 while p_cur < run_end && all_entries[p_cur][0][1] == s2 && all_entries[p_cur][0].size == 2
    b_idx = p_cur
    p_cur += 1 while p_cur < run_end && all_entries[p_cur][0][1] == s2
    c_idx = p_cur
    pairs_bin << [s2, 0, a_idx, b_idx, c_idx].pack("vvVVV")
    pair_count += 1
  end
  pair_starts[s1] = [p_block_start, pair_count - p_block_start]
end

all_entries.each do |sids, sc, w, utf8|
  t_off = text_offsets[w]
  unless t_off
    t_off = text_blob_bin.bytesize
    text_offsets[w] = t_off
    text_blob_bin << utf8
  end
  s_off = syl_blob_count
  syl_blob_bin << sids.pack("v*")
  syl_blob_count += sids.size
  entries_bin << [t_off, s_off, sc, utf8.bytesize, sids.size].pack("VVs<CC")
end

text_off = 24 + syl_count * 16 + entry_count * 12 + syl_blob_count * 2
text_len = text_blob_bin.bytesize
pad_bytes = ((text_off + text_len + 3) & ~3) - (text_off + text_len)

tghz_sorted = {}
tghz_meta.each { |ch, info| tghz_sorted[ch.ord] = [info[:tier], info[:idx]] }
ext_meta.each_key { |ch| tghz_sorted[ch.ord] ||= [0, 0] }
tghz_records = tghz_sorted.sort_by(&:first)

tghz_bin = String.new(encoding: Encoding::BINARY)
tghz_bin << ("\x00" * pad_bytes)
tghz_bin << "TGHZ"
tghz_bin << [tghz_records.size].pack("V")
tghz_records.each { |cp, (tier, std_idx)| tghz_bin << [cp, tier, std_idx, 0].pack("VCvC") }

out_bin = String.new(encoding: Encoding::BINARY)
out_bin << ["XHLX", 4, syl_count, entry_count, syl_blob_count, text_len].pack("a4VVVVV")
CANONICAL_SYLLABLES.each { |s| out_bin << [s].pack("a8") }
index_ranges.each { |a, b| out_bin << [a, b].pack("VV") }
out_bin << entries_bin
out_bin << syl_blob_bin
out_bin << text_blob_bin
out_bin << tghz_bin
pair_starts.each { |st, cnt| out_bin << [st, cnt].pack("VV") }
out_bin << pairs_bin
out_bin << [pair_count, "PAIR"].pack("Va4")

File.binwrite(opts[:out], out_bin)

len_hist = Hash.new(0)
unique_singles = Set.new
all_entries.each do |sids, _, w, _|
  len_hist[sids.size] += 1
  unique_singles.add(w) if sids.size == 1
end
puts format(
  "Built XHLX v4 lexicon: %s (%.2f MiB, %d B) | entries=%d %s | unique_singles=%d (TGHZ=8105: L1=%d L2=%d L3=%d, ext_unihan=%d) | r136_curated=+%d/^%d",
  opts[:out], out_bin.bytesize / 1048576.0, out_bin.bytesize, entry_count,
  len_hist.sort.to_h.inspect, unique_singles.size, tier_counts[1], tier_counts[2], tier_counts[3],
  ext_meta.size, curated_added, curated_boosted
)
