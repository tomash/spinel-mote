# app/qtpy/xflash_probe.rb -- the measurements behind docs/xflash.md: can a
# program erase and write the flash past the CH32V203G6's 32 KB zero-wait
# region, can it run code from it, and how fast (SysTick cycles). It has its
# own flash code (not baremetal/ch32v203g6/xflash.c) so it measures the bare
# hardware. It overwrites the pages at 32, 33, 128 and 223 KB from 0x08000000
# (two in the slow-code region, and store offsets 64 KB and 159 KB): keep it
# away from a board whose store holds something you want, and build it
# without SLOW_TIER, since it writes over the slow code.
module X
  ffi_source <<~C
    #include <stdint.h>
    #define REG(a) (*(volatile uint32_t *)(a))
    #define FL(o) REG(0x40022000u + (o))
    #define TICKS REG(0xE000F008u)
    #define FEED (REG(0x40003000u) = 0xAAAAu)
    /* a counted loop, and a 64-instruction straight run in a loop, as bytes
       we can copy (position-independent: branches are pc-relative) */
    __asm__(".section .text.xloop,\\"ax\\"\\n.balign 4\\n.globl xloop\\nxloop:\\n"
            "1: addi a0,a0,-1\\n bnez a0,1b\\n ret\\n"
            ".balign 4\\n.globl xrun\\nxrun:\\n"
            "2: .rept 64\\n addi a1,a1,1\\n .endr\\n addi a0,a0,-1\\n bnez a0,2b\\n mv a0,a1\\n ret\\n"
            ".balign 4\\n.globl xloop_end\\nxloop_end:\\n.text\\n");
    extern char xloop[], xrun[], xloop_end[];
    typedef int (*fn)(int, int);
    static uint32_t base(int kb) { return 0x08000000u + (uint32_t)kb * 1024u; }

    int x_flacap(void) { return *(volatile uint16_t *)0x1FFFF7E0u; }
    int x_read(int kb) { return (int)*(volatile uint32_t *)base(kb); }

    static void fl_unlock(void) {
      FL(0x04) = 0x45670123u; FL(0x04) = 0xCDEF89ABu;
      FL(0x24) = 0x45670123u; FL(0x24) = 0xCDEF89ABu;
      FL(0x0C) = 0x34u;
    }
    static void fl_wait(void) { while (FL(0x0C) & 1u) FEED; }
    static void fl_lock(void) { FL(0x10) |= (1u << 15) | (1u << 7); }
    /* fast mode: erase one 256-byte page, program it from 64 words */
    static int page_write(uint32_t a, const uint32_t *w) {
      fl_unlock();
      FL(0x10) |= 1u << 17; FL(0x14) = a; FL(0x10) |= 1u << 6; fl_wait(); FL(0x10) &= ~(1u << 17);
      volatile uint32_t *d = (volatile uint32_t *)a;
      FL(0x10) |= 1u << 16; fl_wait(); while (FL(0x0C) & 2u) FEED;
      for (int i = 0; i < 64; i++) { d[i] = w[i]; while (FL(0x0C) & 2u) FEED; }
      FL(0x10) |= 1u << 21; fl_wait(); FL(0x10) &= ~(1u << 16);
      int err = (int)(FL(0x0C) & 0x14u);
      fl_lock();
      return err;
    }
    /* write a pattern to the page at kb, read it back: 0 when it matches */
    int x_pattern(int kb) {
      uint32_t w[64], a = base(kb);
      for (int i = 0; i < 64; i++) w[i] = a ^ (uint32_t)i * 0x9E3779B9u;
      int e = page_write(a, w);
      if (e) return 1000 + e;
      int bad = 0;
      for (int i = 0; i < 64; i++) bad += ((volatile uint32_t *)a)[i] != w[i];
      return bad;
    }
    /* copy the loops to the page at kb */
    int x_put_code(int kb) {
      uint32_t w[64];
      unsigned n = (unsigned)(xloop_end - xloop);
      if (n > sizeof w) return -1;
      for (int i = 0; i < 64; i++) w[i] = 0;
      __builtin_memcpy(w, xloop, n);
      return page_write(base(kb), w);
    }
    static int timed(fn f, int n) { FEED; uint32_t t = TICKS; f(n, 0); return (int)(TICKS - t); }
    /* cycles for n turns: which 0 = loop, 1 = straight run; where 0 = fast
       flash, else the copy at base(kb) */
    int x_time(int which, int kb, int n) {
      char *f = which ? xrun : xloop;
      if (kb) f = (char *)base(kb) + (f - xloop);
      return timed((fn)f, n);
    }
    /* cycles to sum 4 KB of data at kb (0: the fast flash at 0) */
    int x_sum(int kb) {
      volatile uint32_t *p = (volatile uint32_t *)(kb ? base(kb) : 0u);
      uint32_t s = 0, t = TICKS;
      for (int i = 0; i < 1024; i++) s += p[i];
      t = TICKS - t;
      return s == 0x12345678u ? 0 : (int)t;
    }
  C
  ffi_func :x_flacap, [], :int
  ffi_func :x_read, [:int], :int
  ffi_func :x_pattern, [:int], :int
  ffi_func :x_put_code, [:int], :int
  ffi_func :x_time, [:int, :int, :int], :int
  ffi_func :x_sum, [:int], :int
end

puts "flash size reg: #{X.x_flacap} KB"
puts "write 32K: #{X.x_pattern(32)} bad"
puts "write 128K: #{X.x_pattern(128)} bad"
puts "write 223K: #{X.x_pattern(223)} bad"
puts "code to 33K: #{X.x_put_code(33)}"
puts "loop fast: #{X.x_time(0, 0, 1000)}"
puts "loop slow: #{X.x_time(0, 33, 1000)}"
puts "run fast: #{X.x_time(1, 0, 100)}"
puts "run slow: #{X.x_time(1, 33, 100)}"
puts "sum fast: #{X.x_sum(0)}"
puts "sum slow: #{X.x_sum(64)}"
