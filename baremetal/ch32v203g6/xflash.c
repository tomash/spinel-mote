/* baremetal/ch32v203g6/xflash.c -- the CH32V203G6's flash past its 32 KB
 * zero-wait region, as a 160 KB store a program reads and writes.
 *
 * The chip has 224 KB of flash (0x08000000-0x08037FFF; a read at 0x08038000
 * traps). The first 32 KB is the program, copied to fast memory at reset and
 * rewritten by selfflash.c; the next 32 KB holds the program's slow code when
 * it is linked with ch32v203g6-slow.ld (docs/slow-text.md). The other 160 KB
 * is read in place, about 6x slower than the first 32 KB for data, and
 * selfflash.c never erases it: what
 * a program stores here outlives the next image. docs/xflash.md has the
 * measurements.
 *
 * Offsets count from the start of the store (0x08010000), 0 to
 * XFLASH_SIZE - 1. The flash is erased and programmed a 256-byte page at a
 * time (WCH's fast mode), so a write reads each page it touches into RAM,
 * changes the bytes, erases the page and programs it back: a byte written
 * costs one erase of its page (rated for about 10 000). Erased flash reads
 * 0xE339E339 on this chip, not 0xFFFFFFFF.
 *
 * Erasing and programming here leaves the running program alone (it runs
 * from the zero-wait copy), so the calls are plain functions; the watchdog is
 * fed while the flash is busy. */
#include <stdint.h>
#include <string.h>

#define XFLASH_BASE   0x08010000u       /* past 32 KB fast and 32 KB slow code */
#define XFLASH_SIZE   (160u * 1024u)
#define XFLASH_PAGE   256u
#define XFLASH_ERASED 0xE339E339u

#define REG(a)  (*(volatile uint32_t *)(a))
#define FL(o)   REG(0x40022000u + (o))       /* KEYR 04, STATR 0C, CTLR 10, ADDR 14, MODEKEYR 24 */
#define FEED    (REG(0x40003000u) = 0xAAAAu)
#define ST_BSY  (1u << 0)
#define ST_WRBSY (1u << 1)
#define ST_ERR  0x14u                        /* WRPRTERR | PGERR */
#define CR_STRT (1u << 6)
#define CR_LOCK (1u << 7)
#define CR_FLOCK (1u << 15)
#define CR_PAGE_PG (1u << 16)
#define CR_PAGE_ER (1u << 17)
#define CR_PG_STRT (1u << 21)

static uint32_t page[XFLASH_PAGE / 4];       /* the page a write is changing */

static void busy(void) { while (FL(0x0C) & ST_BSY) FEED; }
static void wrbusy(void) { while (FL(0x0C) & ST_WRBSY) FEED; }

static int in_range(int off, int n) { return off >= 0 && n >= 0 && (uint32_t)off + (uint32_t)n <= XFLASH_SIZE; }

/* erase the page at a, program it from page[]: 0, or -2 when the flash
   reports an error */
static int program(uint32_t a, int erase_only) {
  FL(0x04) = 0x45670123u; FL(0x04) = 0xCDEF89ABu;            /* unlock */
  FL(0x24) = 0x45670123u; FL(0x24) = 0xCDEF89ABu;            /* fast mode */
  FL(0x0C) = 0x34u;                                          /* clear EOP and errors */
  FL(0x10) |= CR_PAGE_ER; FL(0x14) = a; FL(0x10) |= CR_STRT; busy(); FL(0x10) &= ~CR_PAGE_ER;
  if (!erase_only) {
    volatile uint32_t *d = (volatile uint32_t *)a;
    FL(0x10) |= CR_PAGE_PG; busy(); wrbusy();
    for (unsigned i = 0; i < XFLASH_PAGE / 4; i++) { d[i] = page[i]; wrbusy(); }
    FL(0x10) |= CR_PG_STRT; busy(); FL(0x10) &= ~CR_PAGE_PG;
  }
  int err = (FL(0x0C) & ST_ERR) ? -2 : 0;
  FL(0x10) |= CR_FLOCK | CR_LOCK;
  return err;
}

int xflash_size(void) { return (int)XFLASH_SIZE; }
int xflash_page_size(void) { return (int)XFLASH_PAGE; }

/* one byte, or -1 past the end */
int xflash_byte(int off) {
  return in_range(off, 1) ? *(volatile uint8_t *)(XFLASH_BASE + (uint32_t)off) : -1;
}

/* the 32-bit little-endian word at off (any alignment); 0 past the end */
int xflash_word(int off) {
  if (!in_range(off, 4)) return 0;
  uint32_t v = 0;
  for (int i = 3; i >= 0; i--) v = v << 8 | *(volatile uint8_t *)(XFLASH_BASE + (uint32_t)off + (uint32_t)i);
  return (int)v;
}

/* 1 when the 4 bytes at off (a multiple of 4) were erased and not written
   since: a cheap "is anything stored here" */
int xflash_blank(int off) {
  if (!in_range(off, 4) || (off & 3)) return 0;
  return *(volatile uint32_t *)(XFLASH_BASE + (uint32_t)off) == XFLASH_ERASED;
}

/* erase the page that holds off: 0, -1 off out of range, -2 flash error */
int xflash_erase(int off) {
  if (!in_range(off, 1)) return -1;
  return program(XFLASH_BASE + ((uint32_t)off & ~(XFLASH_PAGE - 1u)), 1);
}

/* write n bytes from p at off, page by page (read, change, erase, program).
   A page whose bytes already match is left alone. 0, -1, or -2. */
int xflash_write(int off, const char *p, int n) {
  if (!in_range(off, n)) return -1;
  while (n > 0) {
    uint32_t a = XFLASH_BASE + ((uint32_t)off & ~(XFLASH_PAGE - 1u));
    unsigned o = (unsigned)off & (XFLASH_PAGE - 1u);
    unsigned k = XFLASH_PAGE - o < (unsigned)n ? XFLASH_PAGE - o : (unsigned)n;
    memcpy(page, (const void *)a, XFLASH_PAGE);
    if (memcmp((uint8_t *)page + o, p, k)) {
      memcpy((uint8_t *)page + o, p, k);
      int e = program(a, 0);
      if (e) return e;
    }
    off += (int)k; p += k; n -= (int)k;
  }
  return 0;
}

/* one 32-bit word, little-endian */
int xflash_write_word(int off, int v) {
  char b[4] = { (char)v, (char)(v >> 8), (char)(v >> 16), (char)(v >> 24) };
  return xflash_write(off, b, 4);
}

/* a NUL-terminated string as stored by xflash_write(off, s, len + 1); at most
   255 bytes come back, and "" past the end. The bytes are copied to RAM, so
   the answer stays good until the next xflash_ call. */
const char *xflash_str(int off) {
  char *s = (char *)page;
  int i = 0;
  if (in_range(off, 1))
    for (; i < (int)XFLASH_PAGE - 1 && in_range(off + i, 1); i++) {
      s[i] = *(volatile char *)(XFLASH_BASE + (uint32_t)(off + i));
      if (!s[i]) break;
    }
  s[i] = 0;
  return s;
}

/* n Integers (Spinel passes an Array<Integer> as int64_t *) as 32-bit
   little-endian words at off, a page at a time: the whole Array costs one
   erase per page it covers, not one per word. 0, -1, or -2. */
int xflash_write_words(int off, const int64_t *a, int n) {
  if (n < 0 || n > (int)(XFLASH_SIZE / 4u) || !in_range(off, n * 4)) return -1;
  char b[XFLASH_PAGE];
  while (n > 0) {
    int room = (int)(XFLASH_PAGE - ((unsigned)off & (XFLASH_PAGE - 1u))) / 4;   /* words to the page's end */
    int k = n < room ? n : room > 0 ? room : 1;
    for (int i = 0; i < k; i++) {
      uint32_t v = (uint32_t)a[i];
      b[4 * i] = (char)v; b[4 * i + 1] = (char)(v >> 8); b[4 * i + 2] = (char)(v >> 16); b[4 * i + 3] = (char)(v >> 24);
    }
    int e = xflash_write(off, b, 4 * k);
    if (e) return e;
    off += 4 * k; a += k; n -= k;
  }
  return 0;
}
