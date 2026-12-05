#!/usr/bin/env ruby
# encoding: UTF-8
# frozen_string_literal: true

# Mosto Keyboard — Compact TGHZ-8105 Mosto::GramV2 Compiler (Tools/build_grammar.rb)
#
# Distills a bloated Mosto::GramV2 language model (~48.2 MiB) into a tight, TGHZ-8105-pure
# dual-section Mosto::GramV2 binary (~6–8 MiB, >82% size reduction) for iOS .appex space
# discipline while injecting clean 2/3/4-gram transitions for 1..4-char Viterbi segmentation
# of 5+ character modern compounds and 2024–2026 vocabulary.

require "optparse"
require "set"

BMP_MIN = 0x3400
BMP_MAX = 0x9FFF
BMP_RANGE = 27_648

ROOT = File.expand_path("..", __dir__)
DEFAULT_TGHZ = File.join(ROOT, "Tools", "data", "tghz_2013_8105.tsv")
DEFAULT_SRC  = File.join(ROOT, "Keyboard", "Resources", "grammar.gram")
DEFAULT_OUT  = File.join(ROOT, "Keyboard", "Resources", "grammar.gram")

# Clean n-gram transitions ensuring 5+ char compounds & everyday collocations segment accurately via 1..4-char Viterbi
CURATED_NGRAMS = [
  ["新能源汽车", 12.2], ["大语言模型", 12.4], ["个人所得税", 12.2], ["资产负债表", 12.0],
  ["现金流量表", 11.9], ["算法工程师", 11.8], ["公积金贷款", 11.9], ["不动产权证", 11.8],
  ["业主委员会", 11.8], ["幽门螺杆菌", 12.1], ["甲状腺结节", 12.0], ["腰椎间盘突出", 12.1],
  ["扫地机器人", 12.0], ["隆江猪脚饭", 11.8], ["卖得很好", 11.6], ["信号不好", 11.5],
  ["睡得很好", 11.4], ["睡得不太好", 11.4], ["拍得真好", 11.5], ["写得太长了", 11.4],
  ["安排得太紧了", 11.5], ["好看的", 12.2], ["你的意思", 12.0], ["我们在", 12.6],
  ["我们下周一", 11.4], ["讨论预算", 11.2], ["下午三点", 11.8], ["早上八点", 11.8],
  ["晚上九点", 11.8], ["收货地址", 12.2], ["尽快给您补发", 11.8], ["安排补发", 11.8],
  ["词元经济", 11.6], ["票根经济", 11.6], ["谷子经济", 11.6], ["低空经济", 11.8],
  ["首发经济", 11.6], ["银发经济", 11.8], ["具身智能", 11.8], ["深度求索", 11.8],
  ["新质生产力", 12.2], ["人工智能", 12.6], ["育儿补贴", 11.6], ["情绪价值", 11.9],
  # R136 2016–2026 decade & commercial 5+ char transitions (strictly clean, zero profanity)
  ["人类命运共同体", 11.9], ["不忘初心牢记使命", 11.8], ["撸起袖子加油干", 11.7],
  ["惊不惊喜意不意外", 11.5], ["贫穷限制了想象力", 11.5], ["确认过眼神", 11.6],
  ["燃烧我的卡路里", 11.5], ["秋天的第一杯奶茶", 11.6], ["伤害性不大侮辱性极强", 11.5],
  ["命运的齿轮开始转动", 11.5], ["勇敢的人先享受世界", 11.6], ["巨大的草台班子", 11.6],
  ["人形机器人", 12.0], ["专项附加扣除", 12.0], ["糖化血红蛋白", 11.9], ["对乙酰氨基酚", 11.9],
  ["支原体肺炎", 11.9], ["过敏性鼻炎", 12.0], ["中华人民共和国", 12.5], ["居民身份证", 12.0],
  ["机动车驾驶证", 11.8], ["港澳通行证", 11.9], ["无犯罪记录证明", 11.8], ["住房公积金", 12.0],
  ["自然语言处理", 11.9], ["计算机视觉", 11.9], ["猪肉炖粉条", 11.7], ["小鸡炖蘑菇", 11.7],
].freeze

def align8(x)
  (x + 7) & ~7
end

def pack_13bit_array(ids)
  n = ids.size
  byte_len = ((n * 13 + 7) / 8) + 8
  buf = Array.new(byte_len, 0)
  ids.each_with_index do |v, i|
    bit = i * 13
    b_idx = bit >> 3
    shift = bit & 7
    word = buf[b_idx] | (buf[b_idx + 1] << 8) | (buf[b_idx + 2] << 16) | (buf[b_idx + 3] << 24)
    word |= ((v & 0x1FFF) << shift)
    buf[b_idx]     = word & 0xFF
    buf[b_idx + 1] = (word >> 8) & 0xFF
    buf[b_idx + 2] = (word >> 16) & 0xFF
    buf[b_idx + 3] = (word >> 24) & 0xFF
  end
  buf.pack("C*")
end

def pack_26bit_array(keys)
  n = keys.size
  byte_len = ((n * 26 + 7) / 8) + 8
  buf = Array.new(byte_len, 0)
  keys.each_with_index do |v, i|
    bit = i * 26
    b_idx = bit >> 3
    shift = bit & 7
    val = (v & 0x03FF_FFFF) << shift
    5.times do |k|
      buf[b_idx + k] = (buf[b_idx + k] | ((val >> (k * 8)) & 0xFF)) & 0xFF
    end
  end
  buf.pack("C*")
end

def parse_v2_header(data, off)
  magic = data.byteslice(off, 14)
  return nil unless magic == "Mosto::GramV2\0"
  ver, sec_bytes, vocab_size, n2, n3, n4, ovf3_cnt, ovf4_cnt = data.byteslice(off + 16, 32).unpack("V8")
  min2, step2, min3, step3, min4, step4 = data.byteslice(off + 48, 24).unpack("e6")
  offs = data.byteslice(off + 72, 64).unpack("V16")
  {
    off: off, ver: ver, sec_bytes: sec_bytes, vocab_size: vocab_size,
    n2: n2, n3: n3, n4: n4, ovf3_cnt: ovf3_cnt, ovf4_cnt: ovf4_cnt,
    min2: min2, step2: step2, min3: min3, step3: step3, min4: min4, step4: step4,
    offs: offs
  }
end

def distill_section(data, h, allowed_cps, q2_min:, q3_min:, q4_min:, inject_ngrams: [])
  base = h[:off]
  offs = h[:offs]
  old_v = h[:vocab_size]
  old_id_to_bmp = data.byteslice(base + offs[1], old_v * 2).unpack("v*")
  old_l1_start  = data.byteslice(base + offs[2], (old_v + 1) * 4).unpack("V*")

  # Build clean TGHZ-only BMP vocabulary mapping
  vocab_cps_set = Set.new
  old_id_to_bmp.each { |cp| vocab_cps_set.add(cp) if allowed_cps.include?(cp) && cp >= BMP_MIN && cp <= BMP_MAX }
  inject_ngrams.each do |str, _|
    str.each_codepoint { |cp| vocab_cps_set.add(cp) if allowed_cps.include?(cp) && cp >= BMP_MIN && cp <= BMP_MAX }
  end
  new_id_to_bmp = vocab_cps_set.to_a.sort
  raise "Vocab size #{new_id_to_bmp.size} > 8191" if new_id_to_bmp.size >= 8192

  cp_to_new_id = {}
  bmp_to_id = Array.new(BMP_RANGE, 0xFFFF)
  new_id_to_bmp.each_with_index do |cp, nid|
    cp_to_new_id[cp] = nid
    bmp_to_id[cp - BMP_MIN] = nid
  end

  old_to_new = Array.new(old_v, -1)
  old_id_to_bmp.each_with_index do |cp, oid|
    nid = cp_to_new_id[cp]
    old_to_new[oid] = nid if nid
  end

  val2_lut = (0...256).map { |q| q == 0 ? 0.0 : h[:min2] + (q - 1) * h[:step2] }
  val3_lut = (0...256).map { |q| h[:min3] + q * h[:step3] }
  val4_lut = (0...256).map { |q| h[:min4] + q * h[:step4] }

  quantize = lambda do |v, min_v, step_v, zero_reserved|
    if zero_reserved
      return 0 if v <= 0.0
      q = 1 + ((v - min_v) / step_v).round
      q.clamp(1, 255)
    else
      q = ((v - min_v) / step_v).round
      q.clamp(0, 255)
    end
  end

  l2_bits = data.byteslice(base + offs[4], ((h[:n2] * 13 + 7) / 8) + 8)
  l2_val  = data.byteslice(base + offs[5], h[:n2])
  l2_deg3 = data.byteslice(base + offs[6], h[:n2])
  l2_ovf3 = data.byteslice(base + offs[8], h[:ovf3_cnt] * 8).unpack("V*")
  l2_deg4 = data.byteslice(base + offs[9], h[:n2])
  l2_ovf4 = data.byteslice(base + offs[11], h[:ovf4_cnt] * 8).unpack("V*")
  l3_bits = data.byteslice(base + offs[12], ((h[:n3] * 13 + 7) / 8) + 8)
  l3_val  = data.byteslice(base + offs[13], h[:n3])
  l4_bits = data.byteslice(base + offs[14], ((h[:n4] * 26 + 7) / 8) + 8)
  l4_val  = data.byteslice(base + offs[15], h[:n4])

  ovf3_map = {}
  (0...h[:ovf3_cnt]).each { |k| ovf3_map[l2_ovf3[k * 2]] = l2_ovf3[k * 2 + 1] }
  ovf4_map = {}
  (0...h[:ovf4_cnt]).each { |k| ovf4_map[l2_ovf4[k * 2]] = l2_ovf4[k * 2 + 1] }

  # Tree structure: tree[nid0][nid1] = [q2, { nid2 => q3 }, { k26 => q4 }]
  new_v = new_id_to_bmp.size
  tree = Array.new(new_v) { {} }

  cur_l3 = 0
  cur_l4 = 0

  (0...old_v).each do |oid0|
    nid0 = old_to_new[oid0]
    s2 = old_l1_start[oid0]
    e2 = old_l1_start[oid0 + 1]
    idx2 = s2
    while idx2 < e2
      d3 = l2_deg3.getbyte(idx2)
      d3 = ovf3_map[idx2] || 0 if d3 == 255
      d4 = l2_deg4.getbyte(idx2)
      d4 = ovf4_map[idx2] || 0 if d4 == 255

      if nid0 >= 0
        bit2 = idx2 * 13
        w2 = l2_bits.byteslice(bit2 >> 3, 4).unpack1("V")
        oid1 = (w2 >> (bit2 & 7)) & 0x1FFF
        nid1 = oid1 < old_v ? old_to_new[oid1] : -1
        if nid1 >= 0
          q2 = l2_val.getbyte(idx2)
          q2_kept = q2 >= q2_min ? q2 : 0

          c3 = nil
          j3 = cur_l3
          end3 = cur_l3 + d3
          while j3 < end3
            vq3 = l3_val.getbyte(j3)
            if vq3 >= q3_min
              bit3 = j3 * 13
              w3 = l3_bits.byteslice(bit3 >> 3, 4).unpack1("V")
              oid2 = (w3 >> (bit3 & 7)) & 0x1FFF
              nid2 = oid2 < old_v ? old_to_new[oid2] : -1
              if nid2 >= 0
                c3 ||= {}
                c3[nid2] = vq3
              end
            end
            j3 += 1
          end

          c4 = nil
          j4 = cur_l4
          end4 = cur_l4 + d4
          while j4 < end4
            vq4 = l4_val.getbyte(j4)
            if vq4 >= q4_min
              bit4 = j4 * 26
              w4 = l4_bits.byteslice(bit4 >> 3, 8).unpack1("Q<")
              raw26 = (w4 >> (bit4 & 7)) & 0x03FF_FFFF
              oid2 = raw26 >> 13
              oid3 = raw26 & 0x1FFF
              nid2 = oid2 < old_v ? old_to_new[oid2] : -1
              nid3 = oid3 < old_v ? old_to_new[oid3] : -1
              if nid2 >= 0 && nid3 >= 0
                c4 ||= {}
                c4[(nid2 << 13) | nid3] = vq4
              end
            end
            j4 += 1
          end

          if q2_kept > 0 || c3 || c4
            tree[nid0][nid1] = [q2_kept, c3 || {}, c4 || {}]
          end
        end
      end

      cur_l3 += d3
      cur_l4 += d4
      idx2 += 1
    end
  end

  # Overlay curated n-gram transitions (sliding 2, 3, 4-char windows)
  inject_ngrams.each do |phrase, ln_cnt|
    ids = phrase.codepoints.map { |cp| cp_to_new_id[cp] }
    next unless ids.all?
    len = ids.size
    (0...(len - 1)).each do |i|
      id0 = ids[i]
      id1 = ids[i + 1]
      node = (tree[id0][id1] ||= [0, {}, {}])
      q2_inj = quantize.call(ln_cnt, h[:min2], h[:step2], true)
      node[0] = [node[0], q2_inj].max
      if i + 2 < len
        id2 = ids[i + 2]
        q3_inj = quantize.call(ln_cnt, h[:min3], h[:step3], false)
        node[1][id2] = [node[1][id2] || 0, q3_inj].max
      end
      if i + 3 < len
        id2 = ids[i + 2]
        id3 = ids[i + 3]
        k26 = (id2 << 13) | id3
        q4_inj = quantize.call(ln_cnt, h[:min4], h[:step4], false)
        node[2][k26] = [node[2][k26] || 0, q4_inj].max
      end
    end
  end

  # Serialize compact V2Section
  l1_l2_start = Array.new(new_v + 1, 0)
  l1_log_mass = Array.new(new_v, 0.0)
  l2_ids = []
  l2_vals = []
  l2_deg3_arr = []
  l2_blk3_arr = []
  l2_ovf3_arr = []
  l2_deg4_arr = []
  l2_blk4_arr = []
  l2_ovf4_arr = []
  l3_ids = []
  l3_vals = []
  l4_keys = []
  l4_vals = []

  (0...new_v).each do |id0|
    l1_l2_start[id0] = l2_ids.size
    children = tree[id0]
    sorted_id1 = children.keys.sort
    max_v2 = -Float::INFINITY
    v2_list = []

    sorted_id1.each do |id1|
      q2, c3, c4 = children[id1]
      l2_idx = l2_ids.size
      if (l2_idx & 31) == 0
        l2_blk3_arr << l3_ids.size
        l2_blk4_arr << l4_keys.size
      end

      l2_ids << id1
      l2_vals << q2
      if q2 > 0
        v = val2_lut[q2]
        max_v2 = v if v > max_v2
        v2_list << v
      end

      d3 = c3.size
      if d3 >= 255
        l2_deg3_arr << 255
        l2_ovf3_arr << l2_idx << d3
      else
        l2_deg3_arr << d3
      end
      c3.keys.sort.each do |id2|
        l3_ids << id2
        l3_vals << c3[id2]
      end

      d4 = c4.size
      if d4 >= 255
        l2_deg4_arr << 255
        l2_ovf4_arr << l2_idx << d4
      else
        l2_deg4_arr << d4
      end
      c4.keys.sort.each do |k26|
        l4_keys << k26
        l4_vals << c4[k26]
      end
    end

    if v2_list.empty?
      l1_log_mass[id0] = 0.0
    else
      sum_exp = v2_list.sum { |v| Math.exp(v - max_v2) }
      l1_log_mass[id0] = max_v2 + Math.log(sum_exp)
    end
  end
  l1_l2_start[new_v] = l2_ids.size

  n2_new = l2_ids.size
  n3_new = l3_ids.size
  n4_new = l4_keys.size
  blk_cnt = (n2_new >> 5) + 1
  l2_blk3_arr << n3_new while l2_blk3_arr.size < blk_cnt
  l2_blk4_arr << n4_new while l2_blk4_arr.size < blk_cnt

  ovf3_new = l2_ovf3_arr.size / 2
  ovf4_new = l2_ovf4_arr.size / 2

  blobs = [
    bmp_to_id.pack("v*"),
    new_id_to_bmp.pack("v*"),
    l1_l2_start.pack("V*"),
    l1_log_mass.pack("e*"),
    pack_13bit_array(l2_ids),
    l2_vals.pack("C*"),
    l2_deg3_arr.pack("C*"),
    l2_blk3_arr.pack("V*"),
    l2_ovf3_arr.pack("V*"),
    l2_deg4_arr.pack("C*"),
    l2_blk4_arr.pack("V*"),
    l2_ovf4_arr.pack("V*"),
    pack_13bit_array(l3_ids),
    l3_vals.pack("C*"),
    pack_26bit_array(l4_keys),
    l4_vals.pack("C*"),
  ]

  offs_new = []
  cur = 144
  blobs.each do |b|
    offs_new << cur
    cur = align8(cur + b.bytesize)
  end
  sec_bytes = cur

  out = String.new(capacity: sec_bytes, encoding: Encoding::BINARY)
  out << "Mosto::GramV2\0\0\0"
  out << [2, sec_bytes, new_v, n2_new, n3_new, n4_new, ovf3_new, ovf4_new].pack("V8")
  out << [h[:min2], h[:step2], h[:min3], h[:step3], h[:min4], h[:step4]].pack("e6")
  out << offs_new.pack("V16")
  out << [0, 0].pack("V2")

  blobs.each_with_index do |b, idx|
    pad = offs_new[idx] - out.bytesize
    out << ("\x00" * pad) if pad > 0
    out << b
  end
  out << ("\x00" * (sec_bytes - out.bytesize)) if out.bytesize < sec_bytes
  [out, { v: new_v, n2: n2_new, n3: n3_new, n4: n4_new, bytes: sec_bytes }]
end

opts = { tghz: DEFAULT_TGHZ, src: DEFAULT_SRC, out: DEFAULT_OUT, q2: 45, q3: 72, q4: 88 }
OptionParser.new do |o|
  o.on("--tghz PATH") { |v| opts[:tghz] = v }
  o.on("--src PATH") { |v| opts[:src] = v }
  o.on("-o", "--out PATH") { |v| opts[:out] = v }
  o.on("--q2 INT", Integer) { |v| opts[:q2] = v }
  o.on("--q3 INT", Integer) { |v| opts[:q3] = v }
  o.on("--q4 INT", Integer) { |v| opts[:q4] = v }
end.parse!

allowed_cps = Set.new
File.foreach(opts[:tghz], encoding: "UTF-8") do |ln|
  next if ln.start_with?("#") || ln.strip.empty?
  _, ch, _ = ln.split("\t", 3)
  allowed_cps.add(ch.ord) if ch
end
allowed_cps.add("〇".ord)

raw = File.binread(opts[:src])
h1 = parse_v2_header(raw, 0)
abort "Source #{opts[:src]} is not Mosto::GramV2" unless h1
h2 = parse_v2_header(raw, h1[:sec_bytes])

sec1_bin, st1 = distill_section(
  raw, h1, allowed_cps,
  q2_min: opts[:q2], q3_min: opts[:q3], q4_min: opts[:q4],
  inject_ngrams: CURATED_NGRAMS
)
if h2
  sec2_bin, st2 = distill_section(raw, h2, allowed_cps, q2_min: 1, q3_min: 1, q4_min: 1, inject_ngrams: [])
else
  sec2_bin = "".b
  st2 = { bytes: 0 }
end

final_bin = sec1_bin + sec2_bin
File.binwrite(opts[:out], final_bin)
puts format(
  "Built compact Mosto::GramV2: %s (%.2f MiB, %d B; down from %.2f MiB) | Sec1=%s | Sec2=%.2f MiB",
  opts[:out], final_bin.bytesize / 1048576.0, final_bin.bytesize, raw.bytesize / 1048576.0,
  st1.inspect, st2[:bytes] / 1048576.0
)
