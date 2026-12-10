/* baremetal/ch32v203g6/usb_cdc.c -- a polled USB CDC-ACM console on the
 * CH32V203's USBD (full-speed device, the STM32F1 USB block: EPnR registers,
 * a 512-byte packet memory with the 2x16-bit access scheme). No interrupts:
 * usb_cdc_poll() runs from the console writes, board_delay_ms and the
 * halt loop, so the host's control requests are answered whenever the
 * program prints, sleeps or has ended.
 *
 *   EP0  control, 64 B
 *   EP1  bulk OUT 0x01 / bulk IN 0x81, 64 B (the console; input goes to
 *        selfflash.c, which takes a new image, and its first byte is kept
 *        as a one-letter command for the halt loop)
 *   EP2  interrupt IN 0x82, 8 B (CDC notifications, never sent)
 *
 * Opening the port (DTR up) is what board_init waits for.
 *
 * USB ids: pid.codes' test pair 1209:0001, fine on a bench, not for a
 * product. */
#include <stdint.h>
#define REG(a) (*(volatile uint32_t *)(a))

#ifndef USB_VID
#define USB_VID 0x1209u
#endif
#ifndef USB_PID
#define USB_PID 0x0001u
#endif

#define USB_BASE   0x40005C00u
#define EPR(n)     REG(USB_BASE + 4u * (unsigned)(n))
#define USB_CNTR   REG(USB_BASE + 0x40u)
#define USB_ISTR   REG(USB_BASE + 0x44u)
#define USB_DADDR  REG(USB_BASE + 0x4Cu)
#define USB_BTABLE REG(USB_BASE + 0x50u)
#define PMAW(off)  REG(0x40006000u + 2u * (unsigned)(off))   /* off: USB-side byte offset, even */
#define RCC_APB1PCENR 0x4002101Cu
#define EXTEN_CTR  0x40023800u
#define EXTEN_USBD_PU (1u << 1)

enum { DIS = 0, STALL = 1, NAK = 2, VALID = 3, KEEP = 4 };
enum { T_BULK = 0, T_CTRL = 1, T_INTR = 3 };
/* packet memory: the buffer table at 0, then the buffers */
enum { EP0_RX = 0x40, EP0_TX = 0x80, EP1_RX = 0xC0, EP1_TX = 0x100, EP2_TX = 0x140 };
#define RX64 0x8400u            /* COUNTn_RX: BL_SIZE=1 (32-byte blocks), 2 blocks */

uint32_t board_ticks(void);
extern uint32_t board_hclk_mhz;
void board_feed(void);
void board_reset(void);
int selfflash_rx(const uint8_t *p, unsigned n);
void usb_cdc_write(const uint8_t *p, unsigned n);

static const uint8_t dev_desc[18] = {
  18, 1, 0x00, 0x02, 0x02, 0x00, 0x00, 64,
  USB_VID & 0xFF, USB_VID >> 8, USB_PID & 0xFF, USB_PID >> 8,
  0x00, 0x01, 1, 2, 3, 1 };
static const uint8_t cfg_desc[67] = {
  9, 2, 67, 0, 2, 1, 0, 0x80, 50,
  9, 4, 0, 0, 1, 0x02, 0x02, 0x00, 0,           /* interface 0: CDC ACM, no AT protocol */
  5, 0x24, 0x00, 0x10, 0x01,                    /* header, CDC 1.10 */
  5, 0x24, 0x01, 0x00, 1,                       /* call management: data on interface 1 */
  4, 0x24, 0x02, 0x02,                          /* ACM: line coding + control line state */
  5, 0x24, 0x06, 0, 1,                          /* union: 0 controls 1 */
  7, 5, 0x82, T_INTR, 8, 0, 255,
  9, 4, 1, 0, 2, 0x0A, 0x00, 0x00, 0,           /* interface 1: CDC data */
  7, 5, 0x01, 2, 64, 0, 0,                     /* bmAttributes 2 = bulk (the EPnR code differs) */
  7, 5, 0x81, 2, 64, 0, 0 };
static const char *const str_ascii[3] = { "spinel-mote", "QT Py CH32V203", 0 };

static uint8_t usb_cfg, usb_dtr, addr_pending, usb_addr, out_line_coding, flash_result;
static volatile uint8_t tx_busy;
static uint8_t line_coding[7] = { 0x00, 0xC2, 0x01, 0x00, 0, 0, 8 };   /* 115200 8N1 */
static const uint8_t *ep0_p;
static uint16_t ep0_left;
static uint8_t ep0_zlp;
static uint8_t sbuf[2 + 2 * 16];
static uint8_t txb[64], txn;
static uint8_t rx_cmd;          /* first byte of the last console packet */

/* EPnR: CTR_RX/CTR_TX clear on a 0 write, DTOG/STAT flip on a 1 write */
#define EP_KEEP_BITS 0x8F8Fu    /* CTR_RX SETUP TYPE KIND CTR_TX EA */
static void ep_stat(int n, unsigned tx, unsigned rx) {
  uint32_t v = EPR(n), w = (v & EP_KEEP_BITS) | 0x8080u;
  if (tx != KEEP) w |= ((v >> 4 & 3u) ^ tx) << 4;
  if (rx != KEEP) w |= ((v >> 12 & 3u) ^ rx) << 12;
  EPR(n) = w;
}
static void ep_init(int n, unsigned type, unsigned tx, unsigned rx) {   /* also zeroes DTOG and both CTRs */
  uint32_t v = EPR(n);
  EPR(n) = (type << 9) | (unsigned)n | (v & 0x4040u) | ((v ^ (tx << 4 | rx << 12)) & 0x3030u);
}
static void ep_clr_rx(int n) { EPR(n) = (EPR(n) & EP_KEEP_BITS & ~0x8000u) | 0x0080u; }
static void ep_clr_tx(int n) { EPR(n) = (EPR(n) & EP_KEEP_BITS & ~0x0080u) | 0x8000u; }

static void pma_write(unsigned off, const uint8_t *p, unsigned n) {
  for (unsigned i = 0; i < n; i += 2) PMAW(off + i) = p[i] | (i + 1 < n ? (uint32_t)p[i + 1] << 8 : 0u);
}
static void pma_read(unsigned off, uint8_t *p, unsigned n) {
  for (unsigned i = 0; i < n; i += 2) {
    uint32_t w = PMAW(off + i);
    p[i] = (uint8_t)w;
    if (i + 1 < n) p[i + 1] = (uint8_t)(w >> 8);
  }
}

static void ep0_tx_next(void) {
  unsigned n = ep0_left > 64 ? 64 : ep0_left;
  if (n == 0) ep0_zlp = 0;
  pma_write(EP0_TX, ep0_p, n);
  PMAW(2) = n;
  ep0_p += n; ep0_left -= (uint16_t)n;
  ep_stat(0, VALID, KEEP);
}
static void ep0_send(const uint8_t *p, unsigned len, unsigned wlen) {
  if (len > wlen) len = wlen;
  ep0_p = p; ep0_left = (uint16_t)len;
  ep0_zlp = len && len < wlen && len % 64 == 0;
  ep0_tx_next();
}
#define ep0_ack() ep0_send(0, 0, 0)

static unsigned string_desc(unsigned idx) {
  unsigned n = 0;
  if (idx == 0) { sbuf[2] = 0x09; sbuf[3] = 0x04; n = 1; }
  else if (idx == 3) {                  /* serial: the chip's unique id, 64 of its 96 bits in hex */
    uint32_t id[2] = { REG(0x1FFFF7E8u), REG(0x1FFFF7ECu) };
    for (; n < 16; n++) { sbuf[2 + 2 * n] = "0123456789ABCDEF"[id[n >> 3] >> (28 - 4 * (n & 7)) & 15u]; sbuf[3 + 2 * n] = 0; }
  } else if (idx <= 2) {
    for (const char *s = str_ascii[idx - 1]; *s; s++, n++) { sbuf[2 + 2 * n] = (uint8_t)*s; sbuf[3 + 2 * n] = 0; }
  } else return 0;
  sbuf[0] = (uint8_t)(2 + 2 * n); sbuf[1] = 3;
  return sbuf[0];
}

static void ep1_ep2_init(void) {
  ep_init(1, T_BULK, NAK, VALID);
  ep_init(2, T_INTR, NAK, DIS);
  tx_busy = 0;
}

static void ep0_setup(void) {
  uint8_t s[8];
  pma_read(EP0_RX, s, 8);
  unsigned rt = s[0], rq = s[1], val = s[2] | s[3] << 8, len = s[6] | s[7] << 8;
  ep0_left = 0; ep0_zlp = 0; out_line_coding = 0;
  if (rt == 0x80 && rq == 6) {                               /* GET_DESCRIPTOR */
    unsigned type = val >> 8, n;
    if (type == 1) ep0_send(dev_desc, sizeof dev_desc, len);
    else if (type == 2) ep0_send(cfg_desc, sizeof cfg_desc, len);
    else if (type == 3 && (n = string_desc(val & 0xFF))) ep0_send(sbuf, n, len);
    else goto stall;
  } else if (rt == 0x00 && rq == 5) {                        /* SET_ADDRESS: takes effect after the status stage */
    usb_addr = val & 0x7F; addr_pending = 1; ep0_ack();
  } else if (rt == 0x00 && rq == 9) {                        /* SET_CONFIGURATION */
    usb_cfg = val & 0xFF;
    if (usb_cfg) ep1_ep2_init();
    ep0_ack();
  } else if (rt == 0x80 && rq == 8) {                        /* GET_CONFIGURATION */
    ep0_send(&usb_cfg, 1, len);
  } else if ((rt & 0x80) && (rt & 0x7F) <= 2 && rq == 0) {   /* GET_STATUS */
    static const uint8_t zero2[2];
    ep0_send(zero2, 2, len);
  } else if ((rt == 0x01 && rq == 11) || ((rt & 0x7C) == 0 && !(rt & 0x80) && (rq == 1 || rq == 3))) {
    ep0_ack();                                               /* SET_INTERFACE, CLEAR/SET_FEATURE: nothing to do */
  } else if (rt == 0x21 && rq == 0x20) {                     /* SET_LINE_CODING: 7 bytes follow */
    out_line_coding = 1;
  } else if (rt == 0xA1 && rq == 0x21) {                     /* GET_LINE_CODING */
    ep0_send(line_coding, 7, len);
  } else if (rt == 0x21 && rq == 0x22) {                     /* SET_CONTROL_LINE_STATE */
    unsigned dtr = val & 1u;
    usb_dtr = (uint8_t)dtr;
    ep0_ack();
  } else {
  stall:
    ep_stat(0, STALL, STALL);
    return;
  }
  ep_stat(0, KEEP, VALID);
}

static void ep0_out(unsigned cnt) {
  if (out_line_coding) {
    out_line_coding = 0;
    if (cnt >= 7) pma_read(EP0_RX, line_coding, 7);
    ep0_ack();
  }
  ep_stat(0, KEEP, VALID);
}

static void ep0_in_done(void) {
  if (addr_pending) { USB_DADDR = 0x80u | usb_addr; addr_pending = 0; }
  if (ep0_left || ep0_zlp) ep0_tx_next();
}

static void usb_bus_reset(void) {
  USB_BTABLE = 0;
  PMAW(0) = EP0_TX; PMAW(2) = 0; PMAW(4) = EP0_RX; PMAW(6) = RX64;
  PMAW(8) = EP1_TX; PMAW(10) = 0; PMAW(12) = EP1_RX; PMAW(14) = RX64;
  PMAW(16) = EP2_TX; PMAW(18) = 0;
  ep_init(0, T_CTRL, NAK, VALID);
  USB_DADDR = 0x80u;
  usb_cfg = usb_dtr = addr_pending = 0;
  tx_busy = 0; txn = 0;
}

void usb_cdc_poll(void) {
  board_feed();
  uint32_t is = USB_ISTR;
  if (is & (1u << 10)) { USB_ISTR = ~(1u << 10); usb_bus_reset(); return; }
  if (is & 0x7B00u) USB_ISTR = ~(is & 0x7B00u);   /* SUSP, WKUP, ERR, PMAOVR, SOF, ESOF: just clear */
  while ((is = USB_ISTR) & 0x8000u) {
    int n = (int)(is & 0xFu);
    uint32_t e = EPR(n);
    if (n == 0) {
      if (e & 0x8000u) {
        unsigned cnt = PMAW(6) & 0x3FFu;
        ep_clr_rx(0);
        if (e & 0x0800u) ep0_setup(); else ep0_out(cnt);
      }
      if (e & 0x0080u) { ep_clr_tx(0); ep0_in_done(); }
    } else {
      if (e & 0x8000u) {          /* console input: only its first byte is kept, as a command */
        ep_clr_rx(n);
        if (n == 1) {
          uint8_t b[64];
          unsigned cnt = PMAW(14) & 0x3FFu;
          if (cnt > sizeof b) cnt = sizeof b;
          pma_read(EP1_RX, b, cnt);
          if (cnt) rx_cmd = b[0];
          int r = selfflash_rx(b, cnt);       /* the next packet waits (NAK) while this one is written */
          if (r) flash_result = (uint8_t)r;
          ep_stat(1, KEEP, VALID);
        }
      }
      if (e & 0x0080u) { ep_clr_tx(n); if (n == 1) tx_busy = 0; }
    }
  }
  if (flash_result) {                         /* a new image came in over the console */
    int ok = flash_result == 1;
    flash_result = 0;
    usb_cdc_write((const uint8_t *)(ok ? "OK\r\n" : "ERR\r\n"), ok ? 4u : 5u);
    for (uint32_t s = board_ticks(); tx_busy && board_ticks() - s < board_hclk_mhz * 100000u; ) usb_cdc_poll();
    if (ok) board_reset();
  }
}

void usb_cdc_init(void) {
  REG(RCC_APB1PCENR) |= 1u << 23;              /* USBD clock (48 MHz from the PLL, set by board_init) */
  REG(EXTEN_CTR) &= ~EXTEN_USBD_PU;
  USB_CNTR = 1u;                               /* FRES, power up (PDWN off) */
  for (uint32_t s = board_ticks(); board_ticks() - s < board_hclk_mhz * 20000u; ) { }   /* 20 ms detached */
  USB_CNTR = 0;
  USB_ISTR = 0;
  REG(EXTEN_CTR) |= EXTEN_USBD_PU;             /* internal 1.5 k on D+: attach */
}

int usb_cdc_configured(void) { return usb_cfg != 0; }
int usb_cdc_open(void) { return usb_cfg && usb_dtr; }

void usb_cdc_detach(void) { REG(EXTEN_CTR) &= ~EXTEN_USBD_PU; }

void usb_cdc_flush(void) {
  if (!txn) return;
  if (!usb_cfg || !usb_dtr) { txn = 0; return; }            /* nobody listening: drop */
  for (uint32_t s = board_ticks(); tx_busy; ) {
    usb_cdc_poll();
    if (!usb_dtr || board_ticks() - s > board_hclk_mhz * 250000u) { txn = 0; return; }   /* 250 ms */
  }
  pma_write(EP1_TX, txb, txn);
  PMAW(10) = txn;
  tx_busy = 1;
  ep_stat(1, VALID, KEEP);
  txn = 0;
}

int usb_cdc_take_cmd(void) { int c = rx_cmd; rx_cmd = 0; return c; }

/* raw bytes, 64 at a time, no newline flushes (memory dumps) */
void usb_cdc_write(const uint8_t *p, unsigned n) {
  while (n--) { txb[txn++] = *p++; if (txn == sizeof txb) usb_cdc_flush(); }
  usb_cdc_flush();
}

void usb_cdc_putc(int c) {
  if (!usb_cfg || !usb_dtr) return;
  txb[txn++] = (uint8_t)c;
  if (txn == sizeof txb || c == '\n') usb_cdc_flush();
}
