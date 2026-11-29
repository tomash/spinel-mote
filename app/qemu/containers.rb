# Containers that start small (tiny: SP_HASH_INIT_CAP / SP_ARRAY_INIT_CAP 4)
# and grow: an empty Hash and Integer/Float Arrays past their first tables.
h = {}
50.times { |i| h["k#{i}"] = i * i }
puts h.size, h["k7"], h["k49"], h.key?("k50")
h.delete("k7")
puts h.size, h.keys.first(3).inspect
ih = Hash.new(0)
"the quick brown fox jumps over the lazy dog".each_char { |c| ih[c] += 1 }
puts ih.size, ih["o"]
a = []
40.times { |i| a << i * 3 }
puts a.size, a.sum, a[39]
f = []
20.times { |i| f << i * 0.5 }
puts f.size, f.last
