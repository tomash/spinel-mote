/* bench/host/run_mrubyc.c -- run a .mrb under mruby/c on the host (posix HAL),
 * with the same now_us/opaque methods as the ESP32 firmware. Debug aid. */
#include <stdio.h>
#include <stdlib.h>
#include <time.h>
#include "mrubyc.h"
static uint8_t pool[160 * 1024];
static void c_now_us(mrbc_vm *vm, mrbc_value v[], int argc)
{ struct timespec t; clock_gettime(CLOCK_MONOTONIC, &t);
  SET_INT_RETURN((mrbc_int_t)(t.tv_sec * 1000000LL + t.tv_nsec / 1000)); }
static void c_opaque(mrbc_vm *vm, mrbc_value v[], int argc) { SET_RETURN(v[1]); }
int main(int argc, char **argv)
{
  FILE *f = fopen(argv[1], "rb"); static uint8_t buf[1 << 20];
  size_t n = fread(buf, 1, sizeof buf, f); fclose(f); (void)n;
  mrbc_init(pool, sizeof pool);
  mrbc_define_method(0, mrbc_class_object, "now_us", c_now_us);
  mrbc_define_method(0, mrbc_class_object, "opaque", c_opaque);
  mrbc_create_task(buf, 0);
  return mrbc_run();
}
