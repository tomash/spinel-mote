# Tight while loop, integer ops (kept inside 31 bits for mruby/c).
def bench
  i = 0
  s = 0
  n = opaque(300_000)
  while i < n
    s = (s + (i % 1000) * (i % 997)) % 1_000_003
    i += 1
  end
  s
end
