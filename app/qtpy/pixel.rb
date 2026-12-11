# app/qtpy/pixel.rb -- the QT Py's NeoPixel (PA4) from Ruby: a colour wheel,
# one line on the console per step.
module QTPY
  ffi_source <<~C
    int board_delay_ms(int ms);           /* baremetal/ch32v203g6/board.c */
    int board_pixel(int r, int g, int b);
  C
  ffi_func :board_delay_ms, [:int], :int
  ffi_func :board_pixel, [:int, :int, :int], :int
end

def wheel(pos)
  pos = pos % 96
  if pos < 32
    [32 - pos, pos, 0]
  elsif pos < 64
    [0, 64 - pos, pos - 32]
  else
    [pos - 64, 0, 96 - pos]
  end
end

3.times do |round|
  puts "round #{round}"
  12.times do |step|
    r, g, b = wheel(step * 8)
    QTPY.board_pixel(r, g, b)
    QTPY.board_delay_ms(120)
  end
end
QTPY.board_pixel(0, 0, 0)
puts "done"
