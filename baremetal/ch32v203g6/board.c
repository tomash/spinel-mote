/* baremetal/ch32v203g6/board.c -- the board layer for the Adafruit QT Py
 * CH32V203 (CH32V203G6), no SDK:
 *   - console on the QT Py's TX/RX pads, PA2/PA3 = USART2, 115200 8N1, a
 *     newline sent as CR LF (any 3.3 V USB-serial adapter: its RX to TX)
 *   - board_halt: "[exit N]" on the console, then the core sleeps
 *   - board_trap: a trap's cause and address on the console, then a stop;
 *     an --exceptions=abort raise prints "Class: message" first and lands
 *     here as the trap that ends it
 *   - _sbrk: the heap between the end of .bss and __heap_end (the linker
 *     script keeps __stack_size bytes for the stack), never past it
 * Clock: the reset HSI, 8 MHz, untouched. The peripherals are register-
 * compatible with the STM32F1 (RCC, GPIO CFGLR, USART). */
#include <stddef.h>
#include <stdint.h>
#include <errno.h>
#define REG(a) (*(volatile uint32_t *)(a))

#define RCC_APB2PCENR 0x40021018u
#define RCC_APB1PCENR 0x4002101Cu
#define GPIOA_CFGLR   0x40010800u
#define USART2        0x40004400u           /* STATR +0, DATAR +4, BRR +8, CTLR1 +0x0C */
#ifndef BOARD_HCLK_HZ
#define BOARD_HCLK_HZ 8000000u              /* HSI after reset; APB1 undivided */
#endif
#ifndef BOARD_BAUD
#define BOARD_BAUD 115200u
#endif

void board_init(void) {
  REG(RCC_APB2PCENR) |= (1u << 2) | (1u << 0);     /* IOPA, AFIO */
  REG(RCC_APB1PCENR) |= 1u << 17;                  /* USART2 */
  uint32_t crl = REG(GPIOA_CFGLR);
  crl &= ~(0xFFu << 8);
  crl |= (0xBu << 8) | (0x4u << 12);               /* PA2 AF push-pull 50 MHz, PA3 floating input */
  REG(GPIOA_CFGLR) = crl;
  REG(USART2 + 0x0C) = 0;                          /* CTLR1 off while configuring */
  REG(USART2 + 0x08) = (BOARD_HCLK_HZ + BOARD_BAUD / 2u) / BOARD_BAUD;
  REG(USART2 + 0x0C) = (1u << 13) | (1u << 3) | (1u << 2);   /* UE, TE, RE */
}
static void uart_tx(int c) {
  while (!(REG(USART2) & (1u << 7))) { }           /* STATR.TXE */
  REG(USART2 + 0x04) = (uint32_t)(unsigned char)c;
}
static void uart_flush(void) { while (!(REG(USART2) & (1u << 6))) { } }   /* STATR.TC */
void board_putchar(int c) { if (c == '\n') uart_tx('\r'); uart_tx(c); }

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
static __attribute__((noreturn)) void stop(void) {
  uart_flush();
  for (;;) __asm__ volatile("wfi");
}

__attribute__((noreturn)) void board_halt(int status) {
  put_s("[exit "); put_dec(status); put_s("]\n");
  stop();
}
/* mcause 2 is the illegal instruction __builtin_trap emits, 3 an ebreak:
   the way an --exceptions=abort raise stops, after its own report */
__attribute__((noreturn)) void board_trap(uint32_t mcause, uint32_t mepc, uint32_t mtval) {
  put_s("[trap mcause="); put_hex(mcause); put_s(" mepc="); put_hex(mepc);
  put_s(" mtval="); put_hex(mtval); put_s("]\n");
  stop();
}

extern char end[], __heap_end[];
static char *brk_cur = end;
void *_sbrk(ptrdiff_t inc) {
  char *p = brk_cur;
  if (inc > __heap_end - brk_cur || inc < end - brk_cur) { errno = ENOMEM; return (void *)-1; }
  brk_cur += inc;
  return p;
}
