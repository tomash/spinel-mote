t = Time.at(0).utc
h = { t => :time, (1..3) => :range, 2**70 => :big, Rational(1, 2) => :rat, Complex(1, 2) => :cx }
p h[Time.at(0).utc], h[1..3], h[2**70], h[Rational(2, 4)], h[Complex(1, 2)], h.size
