# Block iteration over arrays: each, map, select, inject.
def bench
  a = []
  i = 0
  while i < 2000
    a << i
    i += 1
  end
  r = 0
  10.times do
    b = a.map { |x| x * 3 }
    c = b.select { |x| x % 2 == 0 }
    r += c.inject(0) { |s, x| s + x }
  end
  r % 1_000_003
end
