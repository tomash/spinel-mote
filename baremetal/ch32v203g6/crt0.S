/* baremetal/ch32v203g6/crt0.S -- reset entry for the CH32V203G6. The core
   starts at 0x00000000 (flash) on the internal 8 MHz HSI. gp and sp, a
   trap vector (direct mode: every exception enters board_trap_entry), .data
   from flash, .bss zeroed, the board (UART console), the constructors (the
   generated program registers runtime hooks from them), main, and
   board_halt with its status. */
    .section .init
    .globl _start
_start:
    .option push
    .option norelax
    la gp, __global_pointer$
    .option pop
    la sp, __stack_top
    la t0, board_trap_entry
    csrw mtvec, t0
    la a0, __data_load
    la a1, __data_start
    la a2, __data_end
1:  bgeu a1, a2, 2f
    lw t0, 0(a0)
    sw t0, 0(a1)
    addi a0, a0, 4
    addi a1, a1, 4
    j 1b
2:  la a1, __bss_start
    la a2, __bss_end
3:  bgeu a1, a2, 4f
    sw zero, 0(a1)
    addi a1, a1, 4
    j 3b
4:  call board_init
    la s0, __init_array_start
    la s1, __init_array_end
5:  bgeu s0, s1, 6f
    lw t0, 0(s0)
    jalr t0
    addi s0, s0, 4
    j 5b
6:  li a0, 0                 /* main(0, NULL): no argv on a bare chip, and sp_proctitle_init */
    li a1, 0                 /* reads argv when argc > 0 (a stale a0/a1 faults in strlen) */
    call main
    call board_halt
7:  j 7b

/* every trap (spinel's --exceptions=abort raise ends in one, as does a
   fault): the cause and address go to board_trap, which reports and stops */
    .text
    .balign 4
    .globl board_trap_entry
board_trap_entry:
    csrr a0, mcause
    csrr a1, mepc
    csrr a2, mtval
    la sp, __stack_top
    call board_trap
8:  j 8b
