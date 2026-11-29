# qemu-expect-trap
# --exceptions=abort, SP_EXC_TERSE: an uncaught raise prints "Class: message"
# and traps; nothing after it runs.
puts "before"
x = [1, 2, 3].sum
raise ArgumentError, "bad value #{x}" if x > 5
puts "not reached"
