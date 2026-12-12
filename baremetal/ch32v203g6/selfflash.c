/* baremetal/ch32v203g6/selfflash.c -- a program rewrites its own flash from
 * the USB console, so the next image needs no BOOT button.
 *
 * Why: the CH32V20x has no way from software into WCH's ISP loader. The V30x
 * BOOT_MODE flag doesn't exist here, and the loader in system flash is
 * linked at 0 (absolute interrupt vectors and constants), so jumping to it at
 * 0x1FFF8000 half-starts its USB and hangs.
 *
 * Protocol (tools/qtpy-run.py): "SPNLFLSH", then the image length and its
 * CRC-32 (little-endian u32 each), then the image. The flash is erased (one
 * 32 KB block, two for an image over 32 KB: ch32v203g6-slow.ld), written 256 bytes at a time while the host's next packets
 * wait (the OUT endpoint NAKs until the bytes are written), read back for
 * the CRC, and the console answers "OK" (then the chip restarts into the new
 * image) or "ERR". A failure leaves a broken image: hold BOOT, plug in and
 * use wchisp, which always works. (Blanking the chip instead doesn't help:
 * an erased CH32V203 does not come up as the ISP loader, even on power-up.)
 *
 * The erase pulls the running program out from under itself (the first try,
 * run from flash, reset the chip at the first erase), so once the header is
 * in, everything runs from RAM: sf_ram_run lives in .data (crt0 copies it
 * there, ~0.8 KB), drives the USB endpoint itself and calls nothing in flash.
 * Control requests on EP0 wait until it is done. */
#include <stdint.h>
#define REG(a) (*(volatile uint32_t *)(a))
#define FLASH_R     0x40022000u       /* KEYR +4, STATR +0x0C, CTLR +0x10, ADDR +0x14 */
#define FLASH_ALIAS 0x08000000u       /* the programmable view of the code flash */
#define FLASH_BYTES (64u * 1024u)   /* the zero-wait 32 KB, then 32 KB of slow code (ch32v203g6-slow.ld) */

#define RAMFUNC   __attribute__((section(".data.ramfunc"), noinline))
#define USBR(o)   REG(0x40005C00u + (o))           /* EP1R +4, ISTR +0x44 */
#define PMAW(o)   REG(0x40006000u + 2u * (o))
#define IWDG_FEED (REG(0x40003000u) = 0xAAAAu)
#define FL_STATR  REG(FLASH_R + 0x0Cu)
#define FL_CTLR   REG(FLASH_R + 0x10u)
#define FL_WAIT() do { while (FL_STATR & 1u) IWDG_FEED; } while (0)
enum { EP1_RX = 0xC0, EP1_TX = 0x100 };            /* usb_cdc.c's packet memory layout */

/* WCH's fast mode (FLASH_Unlock_Fast, FLASH_EraseBlock_32K_Fast,
   FLASH_ProgramPage_Fast): one 32 KB block erase, then 256-byte pages. The
   half-word path took ~35 s for 27 KB; a page takes about as long as one
   half-word did. */
#define CR_PAGE_PG (1u << 16)
#define CR_BER32   (1u << 18)
#define CR_PG_STRT (1u << 21)
#define CR_FLOCK   (1u << 15)
#define FL_WRWAIT() do { while (FL_STATR & 2u) IWDG_FEED; } while (0)

/* erase, take the rest of the image packet by packet, check, answer, restart */
static RAMFUNC __attribute__((noreturn)) void sf_ram_run(uint32_t len, uint32_t crc, const uint8_t *p, uint32_t n) {
  uint8_t buf[64];
  uint32_t page[64];
  uint32_t cnt = 0, v;
  REG(FLASH_R + 0x04u) = 0x45670123u; REG(FLASH_R + 0x04u) = 0xCDEF89ABu;   /* KEYR */
  REG(FLASH_R + 0x24u) = 0x45670123u; REG(FLASH_R + 0x24u) = 0xCDEF89ABu;   /* MODEKEYR: fast mode */
  FL_STATR = 0x34u;                                 /* clear EOP, WRPRTERR, PGERR */
  FL_CTLR |= CR_BER32; REG(FLASH_R + 0x14u) = FLASH_ALIAS; FL_CTLR |= 0x40u; FL_WAIT(); FL_CTLR &= ~CR_BER32;
  if (len > 32768u) {                               /* and the slow-code block after it */
    FL_CTLR |= CR_BER32; REG(FLASH_R + 0x14u) = FLASH_ALIAS + 32768u; FL_CTLR |= 0x40u; FL_WAIT(); FL_CTLR &= ~CR_BER32;
  }
  for (;;) {
    for (; n && cnt < len; n--, cnt++) {
      uint32_t o = cnt & 255u, sh = (o & 3u) * 8u;
      if (o == 0) for (int i = 0; i < 64; i++) page[i] = ~0u;
      page[o >> 2] = (page[o >> 2] & ~(0xFFu << sh)) | (uint32_t)*p++ << sh;
      if (o == 255u || cnt + 1u == len) {             /* a full page, or the last bytes */
        volatile uint32_t *dst = (volatile uint32_t *)(FLASH_ALIAS + (cnt & ~255u));
        FL_CTLR |= CR_PAGE_PG; FL_WAIT(); FL_WRWAIT();
        for (int i = 0; i < 64; i++) { dst[i] = page[i]; FL_WRWAIT(); }
        FL_CTLR |= CR_PG_STRT; FL_WAIT(); FL_CTLR &= ~CR_PAGE_PG;
      }
    }
    if (cnt >= len) break;
    v = USBR(4); USBR(4) = (v & 0x8F8Fu) | 0x8080u | ((v ^ 0x3000u) & 0x3000u);   /* EP1 RX VALID */
    for (;;) {
      IWDG_FEED;
      if (USBR(0x44) & (1u << 10)) goto restart;    /* bus reset: the host gave up */
      if (USBR(4) & 0x8000u) break;                 /* CTR_RX */
    }
    USBR(4) = (USBR(4) & 0x8F8Fu & ~0x8000u) | 0x0080u;
    n = PMAW(0x0E) & 0x3FFu;                        /* COUNT1_RX */
    if (n > 64u) n = 64u;
    for (uint32_t i = 0; i < n; i += 2) { uint32_t w = PMAW(EP1_RX + i); buf[i] = (uint8_t)w; buf[i + 1] = (uint8_t)(w >> 8); }
    p = buf;
  }
  FL_CTLR |= CR_FLOCK | (1u << 7);                  /* FLOCK + LOCK */
  uint32_t c = ~0u;
  for (const volatile uint8_t *q = (const volatile uint8_t *)FLASH_ALIAS; q < (const volatile uint8_t *)(FLASH_ALIAS + len); q++) {
    c ^= *q;
    for (int k = 0; k < 8; k++) c = c >> 1 ^ (0xEDB88320u & (0u - (c & 1u)));
  }
  if (~c == crc) { PMAW(EP1_TX) = 0x4B4Fu; PMAW(EP1_TX + 2) = 0x0A0Du; PMAW(0x0A) = 4; }                 /* "OK\r\n" */
  else { PMAW(EP1_TX) = 0x5245u; PMAW(EP1_TX + 2) = 0x0D52u; PMAW(EP1_TX + 4) = 0x0Au; PMAW(0x0A) = 5; } /* "ERR\r\n" */
  v = USBR(4); USBR(4) = (v & 0x8F8Fu) | 0x8080u | ((v ^ 0x0030u) & 0x0030u);    /* EP1 TX VALID */
  for (uint32_t t = REG(0xE000F008u); !(USBR(4) & 0x0080u) && REG(0xE000F008u) - t < 48000000u; ) IWDG_FEED;
  for (uint32_t t = REG(0xE000F008u); REG(0xE000F008u) - t < 2400000u; ) IWDG_FEED;   /* 50 ms for the host to read it */
restart:
  REG(0x40023800u) &= ~(1u << 1);                   /* EXTEN_CTR: USBD pull-up off, detach */
  for (uint32_t t = REG(0xE000F008u); REG(0xE000F008u) - t < 2400000u; ) IWDG_FEED;
  REG(0xE000E048u) = 0xBEEF0000u | (1u << 7);       /* PFIC_CFGR: KEY3 + SYSRESET */
  for (;;) { }
}

/* The header's 8-byte marker, kept out of the image as one byte run: every
   image carries this file, and a byte array here would put "SPNLFLSH" in
   the image's own bytes. When a header was refused (TOOBIG), the host's
   image still streams in as console input; a scanner that met the marker
   inside it read the next bytes as a header and rewrote the flash with them
   (it took a QT Py down on 2026-12-11). Two guards: the marker is stored
   XORed, and after a refused header the scanner skips the length it named. */
#define MAGIC_X 0x5Au
static const uint8_t magic_x[8] = { 'S' ^ MAGIC_X, 'P' ^ MAGIC_X, 'N' ^ MAGIC_X, 'L' ^ MAGIC_X,
                                    'F' ^ MAGIC_X, 'L' ^ MAGIC_X, 'S' ^ MAGIC_X, 'H' ^ MAGIC_X };
static uint8_t hn, hdr[8];
static uint32_t skip;                           /* bytes of a refused image still to pass by */

/* console bytes from the host: plain console input passes by; the header
   hands over to sf_ram_run, which never returns. 2 when the header asks for
   an image that can't fit, else 0. */
void selfflash_reset(void) { hn = 0; skip = 0; }

int selfflash_rx(const uint8_t *p, unsigned n) {
  int r = 0;
  for (; n; n--, p++) {
    if (skip) { skip--; continue; }
    uint8_t b = *p;
    if (hn < 8) { hn = b == (uint8_t)(magic_x[hn] ^ MAGIC_X) ? hn + 1 : b == (uint8_t)(magic_x[0] ^ MAGIC_X); continue; }
    hdr[hn++ - 8] = b;
    if (hn == 16) {
      hn = 0;
      uint32_t len = hdr[0] | hdr[1] << 8 | (uint32_t)hdr[2] << 16 | (uint32_t)hdr[3] << 24;
      uint32_t crc = hdr[4] | hdr[5] << 8 | (uint32_t)hdr[6] << 16 | (uint32_t)hdr[7] << 24;
      /* refused: the rest of this packet is already the image, so it
         counts toward the skip too */
      if (len == 0 || len > FLASH_BYTES) { skip = len; r = 2; continue; }
      sf_ram_run(len, crc, p + 1, n - 1);
    }
  }
  return r;
}
