# Block iteration over arrays: map, select, each (mruby/c has no inject).
def bench
  a = []
  i = 0
  n = opaque(2000)
  while i < n
    a << i
    i += 1
  end
  r = 0
  10.times do
    b = a.map { |x| x * 3 }
    c = b.select { |x| x % 2 == 0 }
    c.each { |x| r += x }
  end
  r % 1_000_003
end
