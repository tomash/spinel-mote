# app/qtpy/xflash_keymap.rb -- settings that outlive a reflash: a keymap and
# a boot count in the first page of the extra flash.
#
# The record, as 32-bit words from offset 0: a magic word, a format version,
# the boot count, the number of keys, then the keys. The first run (or the
# first after the format changes) finds no record and writes the defaults;
# every run after that loads the keymap and counts one more boot. Reflash
# the board and the count goes on. A keyboard would read its layers this way
# at start-up and write them back only when the user remaps a key.
require_relative "lib/xflash"

MAGIC = 0x4B4D4150            # "KMAP"
VERSION = 1
MAX_KEYS = 60                 # 4 + 60 words fill the 256-byte page

n = XFlash.int(12)
unless XFlash.int(0) == MAGIC && XFlash.int(4) == VERSION && n >= 0 && n <= MAX_KEYS
  puts "no keymap in flash: writing the defaults"
  # the record in one write (one erase of one page); boots 0, 6 keys,
  # HID usage ids for q w e r t y
  XFlash.write_ints(0, [MAGIC, VERSION, 0, 6, 0x14, 0x1A, 0x08, 0x15, 0x17, 0x1C])
  n = 6
end

# the keymap always comes from flash: one Array, one code path
keys = XFlash.ints(16, n)
boots = XFlash.int(8) + 1
XFlash.write_int(8, boots)

puts "boot #{boots}"
n.times { |i| puts "key #{i}: #{keys[i]}" }
