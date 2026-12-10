# String building, interpolation, concatenation.
def bench
  total = 0
  n = opaque(200)
  20.times do |k|
    s = String.new
    i = 0
    while i < n
      s << "item#{i}:#{k};"
      i += 1
    end
    total += s.length
  end
  total
end
