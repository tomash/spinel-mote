# String building, interpolation, concatenation.
def bench
  total = 0
  20.times do |k|
    s = String.new
    i = 0
    while i < 200
      s << "item#{i}:#{k};"
      i += 1
    end
    total += s.length
  end
  total
end
