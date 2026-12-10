/* baremetal/ch32v203g6/board.c -- the board layer for the Adafruit QT Py
 * CH32V203 (CH32V203G6), no SDK:
 *   - clock: HSI 8 MHz x6 = 48 MHz on the PLL (no crystal on the board),
 *     which is also the USB clock; SysTick counts HCLK for the delays
 *   - console on USB (usb_cdc.c, a CDC-ACM port: /dev/ttyACM*) and on the
 *     TX pad, PA2 = USART2, 115200 8N1; a newline goes out as CR LF.
 *     board_init waits for a terminal to open the USB port before main
 *     runs, unless no host configures the device within 2 s (a charger)
 *   - the NeoPixel on PA4 as a status light: dim blue while waiting for the
 *     terminal, off while the program runs (it may use board_pixel), dim
 *     green after exit 0, dim red after a non-zero exit or a trap
 *   - board_halt: "[exit N]" on the console; board_trap: the trap's cause
 *     and address (an --exceptions=abort raise prints "Class: message"
 *     first). Both then keep USB alive: the next image can come in over the
 *     console (selfflash.c, tools/qtpy-run.py), and "I" sent there prints
 *     the clock and the pixel timing
 *   - the hardware watchdog (on from reset on this board) is stretched to
 *     ~26 s and fed by the USB poll and the console
 *   - _sbrk: the heap between the end of .bss and __heap_end (the linker
 *     script keeps __stack_size bytes for the stack), never past it
 * The peripherals are register-compatible with the STM32F1 (RCC, GPIO
 * CFGLR, USART, the USB device block). */
#include <stddef.h>
#include <stdint.h>
#include <errno.h>
#define REG(a) (*(volatile uint32_t *)(a))

#define RCC_CTLR      0x40021000u
#define RCC_CFGR0     0x40021004u
#define RCC_APB2PCENR 0x40021018u
#define RCC_APB1PCENR 0x4002101Cu
#define FLASH_R       0x40022000u           /* KEYR +4, STATR +0x0C, CTLR +0x10, BOOT_MODEKEYR +0x28 */
#define EXTEN_CTR     0x40023800u
#define GPIOA_CFGLR   0x40010800u
#define GPIOA_BSHR    0x40010810u
#define GPIOA_BCR     0x40010814u
#define USART2        0x40004400u           /* STATR +0, DATAR +4, BRR +8, CTLR1 +0x0C */
#define STK_CTLR      0xE000F000u           /* SysTick: CTLR +0, CNTL +8 */
#define PFIC_CFGR     0xE000E048u
#define IWDG          0x40003000u           /* CTLR +0, PSCR +4, RLDR +8 */
#ifndef BOARD_BAUD
#define BOARD_BAUD 115200u
#endif
#define PIXEL_PIN 4u                        /* PA4 */


void usb_cdc_init(void);
void usb_cdc_poll(void);
int usb_cdc_configured(void);
int usb_cdc_open(void);
void usb_cdc_putc(int c);
void usb_cdc_flush(void);
void usb_cdc_detach(void);
int usb_cdc_take_cmd(void);
void usb_cdc_write(const uint8_t *p, unsigned n);

uint32_t board_hclk_mhz = 8;

/* The QT Py ships with the IWDG_SW option bit clear: the independent
   watchdog runs from reset (~0.4 s), which is why the factory firmware
   re-enumerates every second. Stretch it to the longest timeout (LSI
   40 kHz / 256 x 4095 = ~26 s) and feed it from the USB poll and the
   console. A chip with a software watchdog never starts it: no 0xCCCC here. */
static void iwdg_slow(void) {
  REG(IWDG) = 0xAAAAu;
  REG(IWDG) = 0x5555u; REG(IWDG + 4u) = 6u;
  REG(IWDG) = 0x5555u; REG(IWDG + 8u) = 0xFFFu;
  REG(IWDG) = 0xAAAAu;
}
void board_feed(void) { REG(IWDG) = 0xAAAAu; }
uint32_t board_ticks(void) { return REG(STK_CTLR + 8u); }

/* HSI (8 MHz, undivided into the PLL) x6 = 48 MHz: SYSCLK, HCLK, both APBs
   and (USBPRE /1) the USB clock. WCH's SetSysClockTo48_HSI does the same.
   If the PLL never locks the chip stays on the 8 MHz HSI and USB stays off. */
static int clock_48mhz(void) {
  REG(EXTEN_CTR) |= 1u << 4;                       /* EXTEN_PLL_HSI_PRE: HSI not halved */
  uint32_t c = REG(RCC_CFGR0);
  c &= ~((3u << 22) | (0xFu << 18) | (1u << 17) | (1u << 16) | (7u << 11) | (7u << 8) | (0xFu << 4) | 3u);
  REG(RCC_CFGR0) = c | (4u << 18);                 /* PLLMUL x6, PLLSRC HSI, all prescalers /1 */
  REG(RCC_CTLR) |= 1u << 24;                       /* PLLON */
  for (uint32_t n = 0; !(REG(RCC_CTLR) & (1u << 25)); ) if (++n > 200000u) return 0;
  REG(RCC_CFGR0) = (REG(RCC_CFGR0) & ~3u) | 2u;    /* SW = PLL */
  while ((REG(RCC_CFGR0) >> 2 & 3u) != 2u) { }
  board_hclk_mhz = 48;
  return 1;
}

static void spin_us(uint32_t us) { for (uint32_t s = board_ticks(); board_ticks() - s < us * board_hclk_mhz; ) { } }

/* WS2812B: 1.25 us a bit, a 1 high for ~0.8 us, a 0 for ~0.35 us (it reads
   anything past ~0.6 us as a 1), GRB, MSB first; timed off SysTick, nothing
   else runs meanwhile. A pulse overshoots its deadline by the tick read, a
   pass of the polling loop and the GPIO writes (instruction fetch and the
   peripheral bus); pixel_calibrate measures that once and the pulse widths
   are shortened by it. Without it every bit came out a 1: white. */
static uint32_t px_lat, px_t0, px_t1, px_tp;
static void pixel_calibrate(void) {
  uint32_t lat = ~0u;
  for (int k = 0; k < 8; k++) {
    uint32_t s = board_ticks();
    REG(GPIOA_BSHR) = 1u << PIXEL_PIN;
    while (board_ticks() - s < 1u) { }
    REG(GPIOA_BCR) = 1u << PIXEL_PIN;
    uint32_t d = board_ticks() - s;
    if (d < lat) lat = d;
  }
  spin_us(300);                                    /* the stray short pulses never latch */
  px_lat = lat;
  uint32_t t0 = board_hclk_mhz * 7u / 20u, t1 = board_hclk_mhz * 4u / 5u;   /* 0.35 us, 0.8 us */
  px_t0 = t0 > lat ? t0 - lat : 0;
  px_t1 = t1 > lat ? t1 - lat : 0;
  px_tp = board_hclk_mhz * 5u / 4u;
}
static void pixel_raw(uint32_t grb) {
  if (!px_tp) pixel_calibrate();
  for (uint32_t m = 1u << 23; m; m >>= 1) {
    uint32_t th = (grb & m) ? px_t1 : px_t0, s = board_ticks();
    REG(GPIOA_BSHR) = 1u << PIXEL_PIN;
    while (board_ticks() - s < th) { }
    REG(GPIOA_BCR) = 1u << PIXEL_PIN;
    while (board_ticks() - s < px_tp) { }
  }
  spin_us(300);                                    /* latch */
}
int board_pixel(int r, int g, int b) {
  pixel_raw((uint32_t)(g & 255) << 16 | (uint32_t)(r & 255) << 8 | (uint32_t)(b & 255));
  return 0;
}

int board_delay_ms(int ms) {
  usb_cdc_flush();
  while (ms-- > 0)
    for (uint32_t s = board_ticks(); board_ticks() - s < board_hclk_mhz * 1000u; ) usb_cdc_poll();
  return 0;
}

/* restart the chip (a new image just went in): detach from USB first so
   the host sees the device leave */
__attribute__((noreturn)) void board_reset(void) {
  usb_cdc_detach();
  spin_us(50000);
  REG(PFIC_CFGR) = 0xBEEF0000u | (1u << 7);        /* KEY3 + SYSRESET, WCH's NVIC_SystemReset */
  for (;;) { }
}

void board_init(void) {
  iwdg_slow();
  int pll = clock_48mhz();
  REG(STK_CTLR) = (1u << 2) | 1u;                  /* SysTick on HCLK, counting up */
  REG(RCC_APB2PCENR) |= (1u << 2) | (1u << 0);     /* IOPA, AFIO */
  REG(RCC_APB1PCENR) |= 1u << 17;                  /* USART2 */
  uint32_t crl = REG(GPIOA_CFGLR);
  crl &= ~((0xFFu << 8) | (0xFu << (4u * PIXEL_PIN)));
  crl |= (0xBu << 8) | (0x4u << 12);               /* PA2 AF push-pull 50 MHz, PA3 floating input */
  crl |= 0x3u << (4u * PIXEL_PIN);                 /* PA4 push-pull 50 MHz */
  REG(GPIOA_CFGLR) = crl;
  REG(GPIOA_BCR) = 1u << PIXEL_PIN;
  REG(USART2 + 0x0C) = 0;                          /* CTLR1 off while configuring */
  REG(USART2 + 0x08) = (board_hclk_mhz * 1000000u + BOARD_BAUD / 2u) / BOARD_BAUD;
  REG(USART2 + 0x0C) = (1u << 13) | (1u << 3) | (1u << 2);   /* UE, TE, RE */
  spin_us(100);
  if (!pll) { board_pixel(24, 0, 0); return; }     /* no PLL, no USB: run on the pad console only */
  board_pixel(0, 0, 12);
  usb_cdc_init();
  for (uint32_t s = board_ticks(), ms = 0; !usb_cdc_open(); ) {
    usb_cdc_poll();
    if (board_ticks() - s >= board_hclk_mhz * 1000u) { s += board_hclk_mhz * 1000u; ms++; }
    if (ms >= 2000u && !usb_cdc_configured()) break;   /* no host: run anyway, output only on the pad */
    if (ms >= 5000u) break;                          /* a host but no terminal: run, USB output is dropped */
  }
  board_delay_ms(20);                              /* let the terminal settle after opening */
  board_pixel(0, 0, 0);
}
static void uart_tx(int c) {
  while (!(REG(USART2) & (1u << 7))) { }           /* STATR.TXE */
  REG(USART2 + 0x04) = (uint32_t)(unsigned char)c;
}
static void uart_flush(void) { while (!(REG(USART2) & (1u << 6))) { } }   /* STATR.TC */
void board_putchar(int c) {
  board_feed();
  if (c == '\n') { uart_tx('\r'); usb_cdc_putc('\r'); }
  uart_tx(c);
  usb_cdc_putc(c);
}

static void put_s(const char *s) { while (*s) board_putchar((unsigned char)*s++); }
static void put_hex(uint32_t v) {
  put_s("0x");
  for (int i = 28; i >= 0; i -= 4) board_putchar("0123456789abcdef"[(v >> i) & 0xFu]);
}
static void put_dec(int v) {
  char b[12]; int n = 0; unsigned u = v < 0 ? 0u - (unsigned)v : (unsigned)v;
  if (v < 0) board_putchar('-');
  do { b[n++] = (char)('0' + u % 10u); u /= 10u; } while (u);
  while (n) board_putchar(b[--n]);
}
/* "I" on the console after the program: the clock and the pixel timing
   (SysTick ticks; pixel_lat is what calibration took off each pulse) */
static void info(void) {
  put_s("hclk_mhz="); put_dec((int)board_hclk_mhz);
  put_s(" pixel_lat="); put_dec((int)px_lat);
  put_s(" t0="); put_dec((int)px_t0); put_s(" t1="); put_dec((int)px_t1); put_s(" tp="); put_dec((int)px_tp);
  put_s("\n");
  usb_cdc_flush();
}

/* the program is over: keep USB answering (a new image over the console, a
   terminal reopening) with the status colour on */
static __attribute__((noreturn)) void stop(int ok) {
  usb_cdc_flush();
  uart_flush();
  board_pixel(ok ? 0 : 16, ok ? 12 : 0, 0);
  for (;;) {
    usb_cdc_poll();
    if (usb_cdc_take_cmd() == 'I') info();
  }
}

__attribute__((noreturn)) void board_halt(int status) {
  put_s("[exit "); put_dec(status); put_s("]\n");
  stop(status == 0);
}
/* mcause 2 is the illegal instruction __builtin_trap emits, 3 an ebreak:
   the way an --exceptions=abort raise stops, after its own report */
__attribute__((noreturn)) void board_trap(uint32_t mcause, uint32_t mepc, uint32_t mtval) {
  put_s("[trap mcause="); put_hex(mcause); put_s(" mepc="); put_hex(mepc);
  put_s(" mtval="); put_hex(mtval); put_s("]\n");
  stop(0);
}

extern char end[], __heap_end[];
static char *brk_cur = end;
void *_sbrk(ptrdiff_t inc) {
  char *p = brk_cur;
  if (inc > __heap_end - brk_cur || inc < end - brk_cur) { errno = ENOMEM; return (void *)-1; }
  brk_cur += inc;
  return p;
}
