# pill_basic.rb -- SP_POLY_BASIC on the BluePill (fits 56 KB with --exceptions=abort):
# a Hash of plain values, its inspect, + and > on untyped values, += via []=.
# pill_basic.rb -- SP_POLY_BASIC on the BluePill: a Hash of plain values,
# its inspect, arithmetic and comparison on untyped values, join and sort.
r = { t: 21, h: 40, name: "pill", ok: true }
p r
puts "t=#{r[:t]} h=#{r[:h]} sum=#{r[:t] + r[:h]}"
r[:t] += 1
puts r[:t] > 20 ? "warm" : "cold"
