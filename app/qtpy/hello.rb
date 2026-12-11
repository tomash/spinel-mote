# app/qtpy/hello.rb -- first light on the Adafruit QT Py CH32V203: lines on
# the console (the USB port, and the TX pad PA2 at 115200 8N1), a pause
# between them, then an exit the board layer reports as "[exit 0]".
module QTPY
  ffi_source <<~C
    int board_delay_ms(int ms);   /* baremetal/ch32v203g6/board.c; keeps USB serviced */
  C
  ffi_func :board_delay_ms, [:int], :int
end

puts "hello from spinel on the QT Py CH32V203"
5.times do |i|
  puts "tick #{i}"
  QTPY.board_delay_ms(500)
end
a = [3, 1, 2]
p a.sort
puts "sum #{a.sum}"
