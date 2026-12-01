st = { led: true, temp: 21, name: "mote", ratio: 0.5, tags: [:a, "b", 3], nested: { "x" => nil } }
p st
puts st.to_s, st[:tags].inspect, "#{st[:tags]}"
p st[:temp], :sym, nil, [1, [2, "three"]], st.keys
puts st.map { |k, v| "#{k}=#{v}" }.join(",")
h = Hash.new(0)
"hello".each_char { |c| h[c] += 1 }
p h, h.to_a, h.sort_by { |k, v| -v }.first
