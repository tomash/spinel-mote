/* baremetal/stm32f103/crt0.c -- reset and vectors for the STM32F103 behind
 * the Maple bootloader: VTOR to our table, .data from flash, .bss cleared,
 * constructors (the runtime installs its hooks from them), main. A fault
 * blinks PC13 fast, so a crash is visible without a console. */
#include <stdint.h>
#define REG(a) (*(volatile uint32_t *)(a))
extern uint32_t __data_load[], __data_start[], __data_end[], __bss_start[], __bss_end[], __stack_top[];
extern void (*__init_array_start[])(void), (*__init_array_end[])(void);
int main(int argc, char **argv);
void board_halt(int status);
extern uint32_t vectors[];

static void led_init(void) {
  REG(0x40021018) |= 1u << 4;                      /* RCC_APB2ENR: IOPC */
  uint32_t crh = REG(0x40011004);                  /* GPIOC_CRH */
  crh &= ~(0xFu << 20); crh |= 0x2u << 20;         /* PC13 out push-pull 2 MHz */
  REG(0x40011004) = crh;
}
static void spin(uint32_t n) { for (volatile uint32_t i = 0; i < n; i++) { } }

/* USART1 console: PA9 TX, PA10 RX, 115200 8N1 (a Raspberry Pi Debug Probe's
   UART side, or any 3.3 V USB-serial). The Maple bootloader leaves the clock
   it ran USB on (HSE 8 MHz x 9 = 72 MHz); without it the part runs on HSI,
   8 MHz. Read the clock tree rather than assume: APB2 feeds USART1. */
#define USART1 0x40013800u
static uint32_t apb2_hz(void) {
  uint32_t cfgr = REG(0x40021004);                 /* RCC_CFGR */
  uint32_t sys = 8000000u;                         /* HSI or HSE: both 8 MHz on a BluePill */
  if (((cfgr >> 2) & 3u) == 2u) {                  /* SWS: PLL */
    uint32_t mul = ((cfgr >> 18) & 0xFu) + 2u; if (mul > 16u) mul = 16u;
    uint32_t src = (cfgr & (1u << 16)) ? ((cfgr & (1u << 17)) ? 4000000u : 8000000u) : 4000000u;
    sys = src * mul;
  }
  uint32_t hpre = (cfgr >> 4) & 0xFu;              /* AHB prescaler */
  if (hpre >= 8u) { static const uint8_t sh[8] = {1, 2, 3, 4, 6, 7, 8, 9}; sys >>= sh[hpre - 8u]; }
  uint32_t ppre2 = (cfgr >> 11) & 7u;              /* APB2 prescaler */
  if (ppre2 >= 4u) sys >>= (ppre2 - 3u);
  return sys;
}
static void uart_init(void) {
  REG(0x40021018) |= (1u << 2) | (1u << 14);       /* RCC_APB2ENR: IOPA, USART1 */
  uint32_t crh = REG(0x40010804);                  /* GPIOA_CRH */
  crh &= ~(0xFFu << 4);
  crh |= (0xBu << 4) | (0x4u << 8);                /* PA9 AF push-pull 50 MHz, PA10 floating input */
  REG(0x40010804) = crh;
  REG(USART1 + 0x0C) = 0;                          /* CR1 off while configuring */
  REG(USART1 + 0x08) = (apb2_hz() + 115200u / 2u) / 115200u;   /* BRR */
  REG(USART1 + 0x0C) = (1u << 13) | (1u << 3) | (1u << 2);     /* UE, TE, RE */
}
static void uart_tx(int c) {
  while (!(REG(USART1) & (1u << 7))) { }           /* SR.TXE */
  REG(USART1 + 0x04) = (uint32_t)(unsigned char)c;
}
static void uart_flush(void) { while (!(REG(USART1) & (1u << 6))) { } }   /* SR.TC */

void Reset_Handler(void) {
  REG(0xE000ED08) = (uint32_t)vectors;             /* SCB->VTOR */
  for (uint32_t *s = __data_load, *d = __data_start; d < __data_end; ) *d++ = *s++;
  for (uint32_t *d = __bss_start; d < __bss_end; ) *d++ = 0;
  uart_init();
  for (void (**f)(void) = __init_array_start; f < __init_array_end; f++) (*f)();
  /* no command line on a board: main gets argc 0 and argv NULL, not whatever
     r0/r1 held (the runtime's sp_proctitle_init walks argv when argc > 0) */
  board_halt(main(0, (char **)0));
}
void Fault_Handler(void) {
  led_init();
  for (;;) { REG(0x40011010) = 1u << 13; spin(150000); REG(0x40011010) = 1u << 29; spin(150000); }
}
void Default_Handler(void) { for (;;) { } }

__attribute__((section(".isr_vector"), used)) uint32_t vectors[16] = {
  (uint32_t)__stack_top, (uint32_t)Reset_Handler,
  (uint32_t)Default_Handler,                        /* NMI */
  (uint32_t)Fault_Handler, (uint32_t)Fault_Handler, /* HardFault, MemManage */
  (uint32_t)Fault_Handler, (uint32_t)Fault_Handler, /* BusFault, UsageFault */
  0, 0, 0, 0,
  (uint32_t)Default_Handler, (uint32_t)Default_Handler, 0, /* SVC, DebugMon */
  (uint32_t)Default_Handler, (uint32_t)Default_Handler,    /* PendSV, SysTick */
};

/* the board's console (USART1, a newline sent as CR LF for a terminal) and
   exit: the LED stays on (status 0) or blinks slowly (non-zero) */
void board_putchar(int c) { if (c == '\n') uart_tx('\r'); uart_tx(c); }
__attribute__((noreturn)) void board_halt(int status) {
  uart_flush();
  led_init();
  for (;;) {
    REG(0x40011010) = 1u << 29;                    /* PC13 low: LED on */
    if (status) { spin(3000000); REG(0x40011010) = 1u << 13; }
    spin(3000000);
  }
}
