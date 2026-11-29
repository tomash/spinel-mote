/* bench/mrubyc-fw/main/main.c -- run one mruby/c bytecode program, report
 * pool usage. now_us is the only extension method the benchmarks need. */
#include <stdio.h>
#include "esp_timer.h"
#include "esp_system.h"
#include "esp_heap_caps.h"
#include "mrubyc.h"

#ifndef MRBC_MEMORY_SIZE
#define MRBC_MEMORY_SIZE (1024 * 160)  /* sieve needs ~128 KB: values are 16 B */
#endif
static uint8_t memory_pool[MRBC_MEMORY_SIZE];
extern const uint8_t app_mrb[];

static void c_opaque(mrbc_vm *vm, mrbc_value v[], int argc)
{
  SET_RETURN(v[1]);   /* identity; mirrors spinel's opaque(), see prelude */
}

static void c_now_us(mrbc_vm *vm, mrbc_value v[], int argc)
{
  SET_INT_RETURN((mrbc_int_t)esp_timer_get_time());
}

void app_main(void)
{
  size_t heap0 = esp_get_free_heap_size();
  mrbc_init(memory_pool, MRBC_MEMORY_SIZE);
  mrbc_define_method(0, mrbc_class_object, "now_us", c_now_us);
  mrbc_define_method(0, mrbc_class_object, "opaque", c_opaque);
#ifdef MRBC_USE_ALLOC_PROF
  mrbc_alloc_start_profiling();
#endif
  if (!mrbc_create_task(app_mrb, 0)) { printf("BENCHERR create_task\n"); return; }
  mrbc_run();
#ifdef MRBC_USE_ALLOC_PROF
  /* Profiling walks the whole pool on every alloc: memory pass only, never
   * in the timed build. max = peak bytes in use, VM init included. */
  mrbc_alloc_stop_profiling();
  struct MRBC_ALLOC_PROF p;
  mrbc_alloc_get_profiling(&p);
  printf("BENCHMEM pool_peak=%lu\n", p.max);
#endif
  (void)heap0;
  printf("BENCHDONE\n");
}
