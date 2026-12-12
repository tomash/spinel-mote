# app/qtpy/lib/keyboard.rb -- type into the host over the QT Py's USB
# keyboard (interface 2 of baremetal/ch32v203g6/usb_cdc.c), alongside the
# console.
#
#   require_relative "lib/keyboard"
#   Keyboard.tap(Keyboard::F24)        # press and release one key
#   Keyboard.type("hello\n")           # US layout, printable ASCII and \n \t
#
# Key codes are USB HID usage ids (page 7): a = 4 ... z = 29, 1 = 30 ... 0 = 39,
# Enter 40, F1 58 ... F12 69, F13 104 ... F24 115. Modifier bits: CTRL 1,
# SHIFT 2, ALT 4, GUI 8 (left hand; << 4 for the right).
module Keyboard
  CTRL = 1
  SHIFT = 2
  ALT = 4
  GUI = 8
  ENTER = 40
  F24 = 115

  ffi_source <<~C
    #include <stdint.h>
    int usb_hid_key(int mod, int key);
    int board_delay_ms(int ms);
    /* US layout: ASCII 32..126 to (shift << 8) | usage id */
    static const uint8_t asc[95] = {
      44, 30|128, 52|128, 32|128, 33|128, 34|128, 36|128, 52, 38|128, 39|128, 37|128, 46|128, 54, 45, 55, 56,
      39, 30, 31, 32, 33, 34, 35, 36, 37, 38, 51|128, 51, 54|128, 46, 55|128, 56|128,
      31|128, 4|128, 5|128, 6|128, 7|128, 8|128, 9|128, 10|128, 11|128, 12|128, 13|128, 14|128, 15|128, 16|128, 17|128, 18|128,
      19|128, 20|128, 21|128, 22|128, 23|128, 24|128, 25|128, 26|128, 27|128, 28|128, 29|128, 47, 49, 48, 35|128, 45|128,
      53, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18,
      19, 20, 21, 22, 23, 24, 25, 26, 27, 28, 29, 47|128, 49|128, 48|128, 53|128 };
    /* press and release; 0 when sent, -1 when there is no host */
    int kb_tap(int mod, int key) {
      if (usb_hid_key(mod, key)) return -1;
      board_delay_ms(10);
      int r = usb_hid_key(0, 0);
      board_delay_ms(10);
      return r;
    }
    /* one ASCII character (\\n is Enter, \\t Tab); -2 for one it can't type */
    int kb_char(int c) {
      if (c == 10) return kb_tap(0, 40);
      if (c == 9) return kb_tap(0, 43);
      if (c < 32 || c > 126) return -2;
      uint8_t k = asc[c - 32];
      return kb_tap(k & 128 ? 2 : 0, k & 127);
    }
  C
  ffi_func :kb_tap, [:int, :int], :int
  ffi_func :kb_char, [:int], :int
  ffi_func :usb_hid_key, [:int, :int], :int

  # hold keys down: up to one key plus modifiers; release with up
  def self.down(key, mod = 0) = Keyboard.usb_hid_key(mod, key)
  def self.up = Keyboard.usb_hid_key(0, 0)
  def self.tap(key, mod = 0) = Keyboard.kb_tap(mod, key)

  # 0 when every character went out
  def self.type(str)
    r = 0
    str.each_byte { |b| r = Keyboard.kb_char(b) if r == 0 }
    r
  end
end
