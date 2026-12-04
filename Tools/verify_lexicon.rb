#!/usr/bin/env ruby
# encoding: UTF-8
# frozen_string_literal: true

# Clean-room binary integrity and quality gate for Keyboard/Resources/lexicon.bin (XHLX v4 + TGHZ-8105)
# and Keyboard/Resources/grammar.gram (Mosto::GramV2).

ROOT = File.expand_path("..", __dir__)
LEX_PATH = ARGV[0] || File.join(ROOT, "Keyboard", "Resources", "lexicon.bin")
GRAM_PATH = ARGV[1] || File.join(ROOT, "Keyboard", "Resources", "grammar.gram")
TGHZ_TSV = File.join(ROOT, "Tools", "data", "tghz_2013_8105.tsv")

def fail_gate(msg)
  warn "FAIL verify_lexicon: #{msg}"
  exit 1
end

fail_gate("Missing #{LEX_PATH}") unless File.exist?(LEX_PATH)
fail_gate("Missing #{GRAM_PATH}") unless File.exist?(GRAM_PATH)
fail_gate("Missing #{TGHZ_TSV}") unless File.exist?(TGHZ_TSV)

tghz_tiers = {}
File.readlines(TGHZ_TSV, encoding: "UTF-8").each do |line|
  next if line.start_with?("#") || line.strip.empty?
  idx_s, ch, _cp_hex, level_s, _py = line.chomp.split("\t")
  tghz_tiers[ch] = [idx_s.to_i, level_s.to_i]
end
fail_gate("TGHZ TSV count #{tghz_tiers.size} != 8105") unless tghz_tiers.size == 8105

buf = File.binread(LEX_PATH)
size = buf.bytesize
fail_gate("lexicon.bin too small") if size < 64
magic = buf.byteslice(0, 4)
fail_gate("Invalid magic #{magic.inspect}, expected XHLX") unless magic == "XHLX"
fail_gate("Invalid trailer magic, expected PAIR") unless buf.byteslice(size - 4, 4) == "PAIR"

version, syl_count, entry_count, syl_blob_count, text_len = buf.byteslice(4, 20).unpack("V5")
fail_gate("Unexpected XHLX version #{version}, expected 4") unless version == 4
fail_gate("Unexpected syl_count #{syl_count}, expected 414") unless syl_count == 414

index_off = 24 + syl_count * 8
entries_off = index_off + syl_count * 8
syl_blob_off = entries_off + entry_count * 12
text_off = syl_blob_off + syl_blob_count * 2
pair_count = buf.byteslice(size - 8, 4).unpack1("V")
pairs_off = size - 8 - pair_count * 16
pair_starts_off = pairs_off - syl_count * 8
fail_gate("Corrupt offsets: text_off+text_len > pair_starts_off") unless text_off + text_len <= pair_starts_off

# Verify embedded TGHZ metadata block between text pool and pairStartsOff
tghz_off = (text_off + text_len + 3) & ~3
fail_gate("Missing embedded TGHZ metadata block") unless tghz_off + 8 <= pair_starts_off && buf.byteslice(tghz_off, 4) == "TGHZ"
tghz_rec_count = buf.byteslice(tghz_off + 4, 4).unpack1("V")
fail_gate("TGHZ block overflow") unless tghz_off + 8 + tghz_rec_count * 8 <= pair_starts_off

tier_counts = Hash.new(0)
prev_cp = 0
tghz_rec_count.times do |i|
  cp, tier, std_idx, _pad = buf.byteslice(tghz_off + 8 + i * 8, 8).unpack("VCvC")
  fail_gate("TGHZ codepoints not strictly sorted at #{i}") if i > 0 && cp <= prev_cp
  prev_cp = cp
  tier_counts[tier] += 1
  if tier > 0
    ch = [cp].pack("U")
    expected = tghz_tiers[ch]
    fail_gate("Char #{ch} not in official TGHZ-8105") unless expected
    fail_gate("Char #{ch} std_idx/tier mismatch") unless expected == [std_idx, tier]
  end
end

fail_gate("Level-1 count #{tier_counts[1]} != 3500") unless tier_counts[1] == 3500
fail_gate("Level-2 count #{tier_counts[2]} != 3000") unless tier_counts[2] == 3000
fail_gate("Level-3 count #{tier_counts[3]} != 1605") unless tier_counts[3] == 1605

# Walk all entries and verify 1..4 char strictness + 100% TGHZ multi-char purity + zero garbage
ANCHOR_EXTRAS = { "〇" => true, "𰻝" => true, "𤭢" => true, "覅" => true, "挼" => true }.freeze
BANNED_WORDS = %w[
  都是 这是 你的 我的 他的 我是 是个 有个 一辈子打 他闭上 睡前可以 挨个的
  不帅了 诧异地问 不要活在 这篇文章 我们可以 可以通过 作为一个 铵根离子
  会更换 会拉着 一直在叫 一定要投 一把杀 三封信
].each_with_object({}) { |w, h| h[w] = true }.freeze

REQUIRED_ANNUAL = %w[
  韧 智 变 振 稳 夯 融 新
  词元 词元经济 手搓 友好型 新大众 夯爆 夯爆了 不烧心 开箱 购物开箱 大结果
  一人公司 微短剧 漫剧 深度求索 具身智能 苏超 票根经济 育儿补贴 拉布布
  谷子 谷子经济 活人感 情绪价值 村咖 来财 主理人 邪修 魔丸 灵珠 高雅人士
  误闯天家 拼好饭 新质 生产力 低空经济 首发经济 银发经济 数智化 智能向善
  未来产业 水灵灵 班味 松弛感 硬控 偷感 小孩哥 小孩姐 智驾 大模型 智能体 多模态 算力 提示词
].freeze

len_hist = Hash.new(0)
seen_words = {}

entry_count.times do |i|
  rec_off = entries_off + i * 12
  t_off, _s_off, _score, t_bytes, s_len = buf.byteslice(rec_off, 12).unpack("VVs<CC")
  word = buf.byteslice(text_off + t_off, t_bytes).force_encoding("UTF-8")
  fail_gate("Invalid UTF-8 at entry #{i}") unless word.valid_encoding?
  ch_len = word.length
  fail_gate("Entry '#{word}' exceeds 4 characters (len=#{ch_len}, s_len=#{s_len})") if ch_len < 1 || ch_len > 4 || s_len < 1 || s_len > 4
  fail_gate("Entry '#{word}' char length #{ch_len} != syllable length #{s_len}") unless ch_len == s_len
  fail_gate("Banned web-scraped fragment leaked into lexicon: '#{word}'") if BANNED_WORDS[word]

  if ch_len == 1
    fail_gate("Non-standard single char leaked: '#{word}' (U+#{word.ord.to_s(16).upcase})") unless tghz_tiers.key?(word) || ANCHOR_EXTRAS[word]
  else
    word.each_char do |ch|
      fail_gate("Multi-char entry '#{word}' contains non-TGHZ char '#{ch}'") unless tghz_tiers.key?(ch)
    end
  end

  len_hist[ch_len] += 1
  seen_words[word] = true
end

missing_annual = REQUIRED_ANNUAL.reject { |w| seen_words[w] }
fail_gate("Missing required 2024-2026 annual chars/words: #{missing_annual.join(', ')}") unless missing_annual.empty?

# Verify userword.alone synthetic probes stay out of base lexicon
%w[摸索台灯 莫斯托].each do |synthetic_probe|
  fail_gate("Synthetic user-word probe '#{synthetic_probe}' must not be hardcoded in base lexicon") if seen_words[synthetic_probe]
end

# Check single-syllable coverage: every syllable must have >= 1 single-char entry
empty_syls = 0
syl_count.times do |sid|
  r_start, r_end = buf.byteslice(index_off + sid * 8, 8).unpack("VV")
  p_start, p_cnt = buf.byteslice(pair_starts_off + sid * 8, 8).unpack("VV")
  s_end = p_cnt > 0 ? buf.byteslice(pairs_off + p_start * 16 + 4, 4).unpack1("V") : r_end
  empty_syls += 1 if s_end <= r_start
end
fail_gate("Empty single-char syllables: #{empty_syls} (expected 0)") unless empty_syls == 0

# Verify grammar.gram header and compact size budget (<= 18 MiB vs legacy 48.20 MiB)
gram_size = File.size(GRAM_PATH)
gram_hdr = File.binread(GRAM_PATH, 64)
fail_gate("grammar.gram too small") if gram_hdr.nil? || gram_hdr.bytesize < 64
fail_gate("grammar.gram invalid magic") unless gram_hdr.byteslice(0, 14) == "Mosto::GramV2\0"
fail_gate("grammar.gram bloated (#{gram_size} bytes > 18 MiB cap)") if gram_size > 18 * 1024 * 1024

puts format(
  "PASS verify_lexicon: lexicon=%.2f MiB (%d entries: 1c=%d, 2c=%d, 3c=%d, 4c=%d, >=5c=0) | " \
  "TGHZ=%d (L1=%d, L2=%d, L3=%d, anchors=%d) | syllables=%d (empty=0) | " \
  "annual_2024_2026=%d/%d | grammar=%.2f MiB",
  size / 1048576.0, entry_count, len_hist[1], len_hist[2], len_hist[3], len_hist[4],
  tier_counts[1] + tier_counts[2] + tier_counts[3], tier_counts[1], tier_counts[2], tier_counts[3], tier_counts[0],
  syl_count, REQUIRED_ANNUAL.size, REQUIRED_ANNUAL.size, gram_size / 1048576.0
)
