# Object allocation, ivars, method calls (GC pressure).
class Vec
  attr_reader :x, :y
  def initialize(x, y)
    @x = x
    @y = y
  end

  def add(o)
    Vec.new(@x + o.x, @y + o.y)
  end
end

def bench
  v = Vec.new(0, 0)
  d = Vec.new(1, 2)
  i = 0
  n = opaque(20_000)
  while i < n
    v = v.add(d)
    i += 1
  end
  v.x + v.y
end
