# app/qtpy/raise.rb -- an uncaught raise on the board: the console shows
# "ArgumentError: bad value 6", then the trap that stops the core.
# qemu-expect-trap
puts "before"
x = 6
raise ArgumentError, "bad value #{x}" if x > 5
puts "not reached"
