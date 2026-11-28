# Hash insert and lookup with integer keys.
def bench
  h = {}
  i = 0
  while i < 1000
    h[i] = i * 7
    i += 1
  end
  s = 0
  20.times do
    j = 0
    while j < 1000
      s += h[j]
      j += 1
    end
  end
  s
end
