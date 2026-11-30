# app/qtpy/hello.rb -- first light on the Adafruit QT Py CH32V203: lines on
# the TX pad (PA2, 115200 8N1), a busy-wait between them, then an exit the
# board layer reports as "[exit 0]".
module QTPY
  ffi_source <<~C
    #include <stdint.h>
    int qtpy_delay_ms(int ms) {   /* 8 MHz HSI: roughly 1 ms per 2000 turns */
        for (volatile uint32_t i = 0; i < (uint32_t)ms * 2000u; i++) { }
        return 0;
    }
  C
  ffi_func :qtpy_delay_ms, [:int], :int
end

puts "hello from spinel on the QT Py CH32V203"
5.times do |i|
  puts "tick #{i}"
  QTPY.qtpy_delay_ms(500)
end
a = [3, 1, 2]
p a.sort
puts "sum #{a.sum}"
