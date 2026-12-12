# app/qtpy/keyboard_demo.rb -- the USB keyboard, safely: taps F24, which no
# desktop binds, five times. Keyboard.type sends real text to whatever window
# has focus; try it on purpose (docs/ch32v203g6.md).
require_relative "lib/keyboard"

sent = 0
5.times { sent += 1 if Keyboard.tap(Keyboard::F24) == 0 }
puts "F24 taps sent: #{sent}"
