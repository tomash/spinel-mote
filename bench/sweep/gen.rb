# bench/sweep/gen.rb MIX N -- print a benchmark body with N distinct methods.
# MIX: ints  (integer math and branches only)
#      mixed (ints + string interpolation, arrays, a hash: a typical app's mix)
# Every method is called once with an opaque() argument, so neither compiler
# can drop or fold it; the checksum keeps the results live.
mix, n = ARGV[0], ARGV[1].to_i
puts "# generated: #{mix}, #{n} methods"
n.times do |i|
  k = i + 3
  if mix == "ints"
    puts <<~RB
      def m#{i}(a)
        x = a * #{k} + #{i}
        if x % #{k} == #{i % k}
          x = x / 2 + #{i}
        else
          x = x - #{k}
        end
        x % 100_003
      end
    RB
  else
    puts <<~RB
      def m#{i}(a)
        x = a * #{k} + #{i}
        arr = [x, a, #{i}]
        s = "m#{i}:\#{x}:\#{arr[1]}"
        h = { #{i} => x }
        x = x + s.length + arr.length + h[#{i}]
        x % 100_003
      end
    RB
  end
end
puts "def bench"
puts "  a = opaque(7)"
puts "  t = 0"
n.times { |i| puts "  t = (t + m#{i}(a)) % 100_003" }
puts "  t"
puts "end"
