# Hash insert and lookup with integer keys.
def bench
  h = {}
  i = 0
  n = opaque(1000)
  while i < n
    h[i] = i * 7
    i += 1
  end
  s = 0
  20.times do
    j = 0
    while j < n
      s += h[j]
      j += 1
    end
  end
  s
end
