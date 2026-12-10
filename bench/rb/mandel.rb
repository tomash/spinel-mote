# Float arithmetic: Mandelbrot iteration count over a small grid.
def bench
  count = 0
  size = opaque(32)
  py = 0
  while py < size
    px = 0
    while px < size
      cr = px * 3.0 / 32 - 2.0
      ci = py * 2.0 / 32 - 1.0
      zr = 0.0
      zi = 0.0
      k = 0
      while k < 50 && zr * zr + zi * zi < 4.0
        t = zr * zr - zi * zi + cr
        zi = 2.0 * zr * zi + ci
        zr = t
        k += 1
      end
      count += k
      px += 1
    end
    py += 1
  end
  count
end
