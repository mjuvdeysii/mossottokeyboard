#!/usr/bin/env ruby
# encoding: UTF-8
# frozen_string_literal: true

# Mosto Keyboard — Clean-Room Full iOS-Renderable Unihan Single-Character Table Generator
# (Tools/build_unihan_ext.rb -> Tools/data/unihan_pingfang_ext.tsv)
#
# Scans Unicode CJK Unified Ideographs across:
#   - U+3007 (〇)
#   - U+3400..U+4DBF (CJK Extension A)
#   - U+4E00..U+9FFF (CJK Unified Ideographs BMP)
#   - U+20000..U+323AF (CJK Extensions B..I)
#
# Keeps every non-TGHZ character that:
#   1. Has a real glyph in Apple's native iOS/macOS Chinese UI font cascade (zero LastResort tofu);
#   2. Maps to >= 1 of the 414 canonical Mandarin syllables via Unicode CLDR/Unihan (CFStringTransform
#      "Han-Latin"), MIT mozillazg/pinyin-data, or curated dialect/rare readings;
#   3. Zero censorship of rare naming/household chars, dialect chars, or anatomical/vulgar single chars.

require "fiddle"
require "set"

ROOT = File.expand_path("..", __dir__)
TGHZ_TSV = File.join(ROOT, "Tools", "data", "tghz_2013_8105.tsv")
NBD2_REF = "/Users/someone/Projects/newboard/Newboard/Resources/newboard_lexicon.nbdict"
OUT_TSV  = File.join(ROOT, "Tools", "data", "unihan_pingfang_ext.tsv")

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
VALID_SYLS = CANONICAL_SYLLABLES.to_set.freeze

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

# Curated high-utility non-TGHZ single chars: [primary_and_alt_syllables, base_score]
CURATED_EXT = {
  "〇" => [%w[ling], 920],
  "𰻝" => [%w[biang], 245],
  "覅" => [%w[fiao], 240],
  "挼" => [%w[rua], 245],
  "嫑" => [%w[biao bao], 245],
  "嘦" => [%w[jiao], 220],
  "烢" => [%w[cei zhuo], 210],
  # Cantonese / GBA everyday chars outside TGHZ-8105
  "嘅" => [%w[ge kai], 265],
  "哋" => [%w[di dei die], 255],
  "咗" => [%w[zuo], 260],
  "冇" => [%w[mao mou], 265],
  "揾" => [%w[wen], 245],
  "係" => [%w[xi hai], 255],
  "佢" => [%w[qu], 250],
  "啲" => [%w[di], 260],
  "嘢" => [%w[ye], 255],
  "嚟" => [%w[li lai], 250],
  "攞" => [%w[luo], 235],
  "嗰" => [%w[ge], 245],
  "咁" => [%w[gan], 250],
  "嚿" => [%w[huo], 215],
  "唞" => [%w[dou tou], 220],
  "喐" => [%w[yu], 215],
  "噏" => [%w[xi], 215],
  "𨋢" => [%w[li], 220],
  "𡃁" => [%w[leng liang], 225],
  "𥄫" => [%w[ji], 210],
  "𠮶" => [%w[ge], 210],
  # Uncensored anatomical / vulgar single chars outside TGHZ-8105
  "屌" => [%w[diao], 265],
  "屄" => [%w[bi], 240],
  "肏" => [%w[cao ri], 245],
  "𨳒" => [%w[diao], 205],
  "𨳊" => [%w[jiu], 205],
  # Famous multi-component / cultural / chemical elements outside TGHZ-8105
  "龘" => [%w[da], 230],
  "龖" => [%w[da], 205],
  "𪚥" => [%w[zhe], 215],
  "靐" => [%w[bing], 210],
  "猋" => [%w[biao], 215],
  "骉" => [%w[biao], 215],
  "羴" => [%w[shan], 215],
  "麤" => [%w[cu], 205],
  "鱻" => [%w[xian], 215],
  "灥" => [%w[xun], 205],
  "毳" => [%w[cui], 215],
  "掱" => [%w[pa], 205],
  "尛" => [%w[mo], 215],
  "鿫" => [%w[ao], 210],
  "鿬" => [%w[tian], 210],
  "鿭" => [%w[ni], 210],
  "鿏" => [%w[mai], 205],
  "𫓧" => [%w[fu], 205],
  "𫟼" => [%w[da], 205],
  "𫟷" => [%w[ge li], 205],
  "𫟹" => [%w[hong], 205],
}.freeze

tghz_set = Set.new
File.foreach(TGHZ_TSV, encoding: "UTF-8") do |ln|
  next if ln.start_with?("#") || ln.strip.empty?
  _idx, ch, _ = ln.split("\t", 3)
  tghz_set.add(ch) if ch
end
raise "Expected 8105 TGHZ chars, got #{tghz_set.size}" unless tghz_set.size == 8105

# Optional MIT mozillazg/pinyin-data readings & weights from NBD2
nbd2_pys = Hash.new { |h, k| h[k] = [] }
nbd2_max_sc = {}
if File.exist?(NBD2_REF)
  data = File.binread(NBD2_REF)
  magic, ver, n_zh, zh_off, _n_fs, _fs_off, _n_t9, _t9_off, _n_ab, _ab_off, _n_en, _en_off, sp_off =
    data.byteslice(0, 52).unpack("A4V12")
  if magic == "NBD2" && ver == 2
    n_zh.times do |i|
      rec_off = zh_off + i * 32
      t_off, ps_off, _jp_off, _fs_off, _ab_off, _t9_off, nbd2_w, s_len =
        data.byteslice(rec_off, 26).unpack("V6vC")
      next unless s_len == 1
      pos = sp_off + t_off
      nul = data.index("\x00", pos)
      w = data.byteslice(pos, nul - pos).force_encoding("UTF-8")
      next if w.length != 1 || tghz_set.include?(w)
      p_pos = sp_off + ps_off
      p_nul = data.index("\x00", p_pos)
      py = norm_syl(data.byteslice(p_pos, p_nul - p_pos).force_encoding("UTF-8"))
      next unless VALID_SYLS.include?(py)
      nbd2_pys[w] << [py, nbd2_w]
      sc = ((nbd2_w + 600) / 10.0).round
      nbd2_max_sc[w] = sc if !nbd2_max_sc[w] || sc > nbd2_max_sc[w]
    end
  end
end

# Bind CoreFoundation + CoreText via Fiddle
h = Fiddle::Handle::DEFAULT
null_ptr = Fiddle::Pointer.new(0)
utf8_enc = 0x08000100

cf_str_create = Fiddle::Function.new(h["CFStringCreateWithCString"], [Fiddle::TYPE_VOIDP, Fiddle::TYPE_VOIDP, Fiddle::TYPE_INT], Fiddle::TYPE_VOIDP)
cf_str_mut    = Fiddle::Function.new(h["CFStringCreateMutableCopy"], [Fiddle::TYPE_VOIDP, Fiddle::TYPE_LONG, Fiddle::TYPE_VOIDP], Fiddle::TYPE_VOIDP)
cf_xform      = Fiddle::Function.new(h["CFStringTransform"], [Fiddle::TYPE_VOIDP, Fiddle::TYPE_VOIDP, Fiddle::TYPE_VOIDP, Fiddle::TYPE_CHAR], Fiddle::TYPE_CHAR)
cf_get_cstr   = Fiddle::Function.new(h["CFStringGetCString"], [Fiddle::TYPE_VOIDP, Fiddle::TYPE_VOIDP, Fiddle::TYPE_LONG, Fiddle::TYPE_INT], Fiddle::TYPE_CHAR)
cf_len        = Fiddle::Function.new(h["CFStringGetLength"], [Fiddle::TYPE_VOIDP], Fiddle::TYPE_LONG)
cf_release    = Fiddle::Function.new(h["CFRelease"], [Fiddle::TYPE_VOIDP], Fiddle::TYPE_VOID)

ct_ui_font    = Fiddle::Function.new(h["CTFontCreateUIFontForLanguage"], [Fiddle::TYPE_INT, Fiddle::TYPE_DOUBLE, Fiddle::TYPE_VOIDP], Fiddle::TYPE_VOIDP)
ct_for_str    = Fiddle::Function.new(h["CTFontCreateForString"], [Fiddle::TYPE_VOIDP, Fiddle::TYPE_VOIDP, Fiddle::TYPE_LONG, Fiddle::TYPE_LONG], Fiddle::TYPE_VOIDP)
ct_ps_name    = Fiddle::Function.new(h["CTFontCopyPostScriptName"], [Fiddle::TYPE_VOIDP], Fiddle::TYPE_VOIDP)

zh_cf   = cf_str_create.call(null_ptr, "zh-Hans", utf8_enc)
ui_font = ct_ui_font.call(2, 17.0, zh_cf)
xform   = cf_str_create.call(null_ptr, "Han-Latin; NFD; [:Nonspacing Mark:] Remove; NFC", utf8_enc)
buf     = Fiddle::Pointer.malloc(256)

ranges = [
  [0x3007, 0x3007, :anchor],
  [0x3400, 0x4DBF, :ext_a],
  [0x4E00, 0x9FFF, :bmp],
  [0x20000, 0x323AF, :ext_bi],
]

rows = []
stats = Hash.new(0)
skipped_tofu = 0

ranges.each do |lo, hi, blk|
  (lo..hi).each do |cp|
    ch = [cp].pack("U")
    next if tghz_set.include?(ch)

    cs = cf_str_create.call(null_ptr, ch, utf8_enc)
    next if cs.null?
    u16_len = cf_len.call(cs)
    fb = ct_for_str.call(ui_font, cs, 0, u16_len)
    ps = ct_ps_name.call(fb)
    cf_get_cstr.call(ps, buf, 256, utf8_enc)
    font_name = buf.to_s

    renderable = blk == :anchor || (!font_name.include?("LastResort") && font_name.include?("PingFang"))
    unless renderable
      skipped_tofu += 1 if blk == :ext_bi
      cf_release.call(ps); cf_release.call(fb); cf_release.call(cs)
      next
    end

    pys = []
    if (cur = CURATED_EXT[ch])
      pys.concat(cur[0])
    end
    if nbd2_pys.key?(ch)
      nbd2_pys[ch].sort_by { |(_p, w)| -w }.each { |p, _w| pys << p }
    end

    mut = cf_str_mut.call(null_ptr, 0, cs)
    cf_xform.call(mut, null_ptr, xform, 0)
    if cf_get_cstr.call(mut, buf, 256, utf8_enc) != 0
      lat = norm_syl(buf.to_s.force_encoding("UTF-8"))
      pys << lat if VALID_SYLS.include?(lat)
    end
    cf_release.call(mut); cf_release.call(ps); cf_release.call(fb); cf_release.call(cs)

    pys = pys.select { |p| VALID_SYLS.include?(p) }.uniq
    next if pys.empty?

    sc =
      if (cur = CURATED_EXT[ch])
        cur[1]
      elsif blk == :bmp
        nb = nbd2_max_sc[ch]
        nb ? nb.clamp(130, 172) : 120
      elsif blk == :ext_a
        nb = nbd2_max_sc[ch]
        nb ? nb.clamp(100, 135) : 102
      else
        nb = nbd2_max_sc[ch]
        nb ? nb.clamp(85, 115) : 90
      end

    rows << [ch, format("U+%04X", cp), pys.join(","), sc]
    stats[blk] += 1
  end
end

File.open(OUT_TSV, "w", encoding: "UTF-8") do |f|
  f.puts "# Extended iOS PingFang-renderable Unihan single characters outside TGHZ-8105"
  f.puts "# Format: char<TAB>codepoint<TAB>syllables_csv<TAB>base_score"
  rows.each { |r| f.puts r.join("\t") }
end

puts "Wrote #{rows.size} extended renderable chars to #{OUT_TSV} (total with TGHZ-8105 = #{rows.size + 8105}) | blocks=#{stats.inspect} | ext_bi_tofu_filtered=#{skipped_tofu}"
