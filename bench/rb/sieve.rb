# Array indexing and writes.
def sieve(n)
  flags = Array.new(n + 1, true)
  count = 0
  i = 2
  while i <= n
    if flags[i]
      count += 1
      j = i * i
      while j <= n
        flags[j] = false
        j += i
      end
    end
    i += 1
  end
  count
end

def bench
  total = 0
  5.times { total += sieve(opaque(8000)) }
  total
end
