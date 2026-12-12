# app/qtpy/lib/xflash.rb -- the QT Py's 160 KB of extra flash from Ruby.
#
#   require_relative "lib/xflash"
#
# Offsets run 0 ... XFlash.size. A write reads each 256-byte page it touches,
# changes the bytes and erases and programs the page again, so group what you
# store and write it in one call (write_ints, write_str) rather than a word at
# a time: every page written is one erase, and a page lasts about 10 000.
# The store survives reflashing (tools/qtpy-run.py rewrites only the first
# 64 KB: the program and its slow code). docs/xflash.md has the details. The C side is
# baremetal/ch32v203g6/xflash.c.
module XFlash
  ffi_source <<~C
    #include <stdint.h>
    int xflash_size(void);
    int xflash_page_size(void);
    int xflash_byte(int off);
    int xflash_word(int off);
    int xflash_blank(int off);
    int xflash_erase(int off);
    int xflash_write(int off, const char *p, int n);
    int xflash_write_word(int off, int v);
    int xflash_write_words(int off, const int64_t *a, int n);
    const char *xflash_str(int off);
  C
  ffi_func :xflash_size, [], :int
  ffi_func :xflash_page_size, [], :int
  ffi_func :xflash_byte, [:int], :int
  ffi_func :xflash_word, [:int], :int
  ffi_func :xflash_blank, [:int], :int
  ffi_func :xflash_erase, [:int], :int
  ffi_func :xflash_write, [:int, :str, :int], :int
  ffi_func :xflash_write_word, [:int, :int], :int
  ffi_func :xflash_write_words, [:int, :int_array, :int], :int
  ffi_func :xflash_str, [:int], :str

  def self.size = XFlash.xflash_size
  def self.page_size = XFlash.xflash_page_size
  def self.byte(off) = XFlash.xflash_byte(off)
  # a signed 32-bit word
  def self.int(off) = XFlash.xflash_word(off)
  # nothing written at off (a multiple of 4) since the page was erased
  def self.blank?(off) = XFlash.xflash_blank(off) == 1
  def self.erase(off) = XFlash.xflash_erase(off)
  def self.write_int(off, v) = XFlash.xflash_write_word(off, v)

  # n signed 32-bit words from off
  def self.ints(off, n)
    a = []
    n.times { |i| a << XFlash.xflash_word(off + i * 4) }
    a
  end

  # an Array of Integers as 32-bit words, one erase per page covered
  def self.write_ints(off, a) = XFlash.xflash_write_words(off, a, a.size)

  # a String and its NUL (strings must not hold NUL); 255 bytes at most
  def self.write_str(off, s) = XFlash.xflash_write(off, s, s.bytesize + 1)
  def self.str(off) = XFlash.xflash_str(off)
end
