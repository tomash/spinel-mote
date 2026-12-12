# app/qtpy/xflash_demo.rb -- the extra-flash store with Integers and Arrays.
# It uses the last page (xflash_keymap.rb uses the first) and prints the same
# lines on every run, so it is checked against xflash_demo.rb.expected.
# xflash_text.rb does the same for Strings (kept apart to fit the 32 KB).
require_relative "lib/xflash"

page = XFlash.size - XFlash.page_size
puts "store: #{XFlash.size / 1024} KB, pages of #{XFlash.page_size} B"

XFlash.erase(page)
puts "erased: blank: #{XFlash.blank?(page) ? 1 : 0}"

XFlash.write_int(page, -42)
puts "int: #{XFlash.int(page)} blank: #{XFlash.blank?(page) ? 1 : 0}"

XFlash.write_ints(page + 4, [1, 22, 333, 4444, -5])
a = XFlash.ints(page + 4, 5)
puts "ints: #{a.sum} #{a[3]} #{a[4]}"

# a write leaves the rest of its page as it was
puts "kept: #{XFlash.int(page)}"
