counts = Hash.new(0)
"hello world".each_char { |c| counts[c] += 1 }
p counts
