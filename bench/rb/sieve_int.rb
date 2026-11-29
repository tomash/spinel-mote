# Array indexing and writes, 0/1 flags: spinel infers an unboxed int
# array here, where sieve.rb (true/false) becomes a boxed PolyArray.
def sieve(n)
  flags = Array.new(n + 1, 1)
  count = 0
  i = 2
  while i <= n
    if flags[i] == 1
      count += 1
      j = i * i
      while j <= n
        flags[j] = 0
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
