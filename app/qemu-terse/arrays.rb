# --exceptions=abort (short report): flat Arrays that are never boxed take
# no render hooks; their typed inspect / to_s / iteration still work.
a = [3, 1, 2]
puts a.sum
puts a[1]
a.each { |v| puts v * 10 }
a << 7
p a
puts a.sort.inspect
puts "max #{a.max}, all #{a}"
names = %w[led button buzzer]
puts names.join(",")
p names
puts names.map(&:length).sum
