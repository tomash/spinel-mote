# app/qtpy/xflash_text.rb -- Strings in the extra-flash store: a name written
# once and read back, next to a number in the same page.
require_relative "lib/xflash"

page = XFlash.size - 2 * XFlash.page_size
XFlash.write_str(page, "qtpy-keyboard")
XFlash.write_int(page + 32, 7)
puts "name: #{XFlash.str(page)}"
puts "first byte: #{XFlash.byte(page)}"
puts "layer count: #{XFlash.int(page + 32)}"
XFlash.write_str(page, "renamed")
puts "name: #{XFlash.str(page)}"
