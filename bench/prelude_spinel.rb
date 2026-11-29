# Timer shim for spinel: esp_timer_get_time() through the FFI.
module BenchTimer
  ffi_source <<~C
    #include "esp_timer.h"
    #include "esp_system.h"
    #include "esp_heap_caps.h"
    #include <stdio.h>
    /* Identity the compiler cannot see through: benchmark sizes go through
     * it so gcc cannot constant-fold the work (fib(24) folded to ~0.2 ms). */
    int bench_opaque(int x) { volatile int v = x; return v; }
    long bench_now_us(void) { return (long)esp_timer_get_time(); }
    static unsigned bench_heap0;
    /* Heap peak = free heap when the Ruby body starts minus the low-water
     * mark afterwards (spinel allocates from the IDF heap). */
    int bench_mark(void) { bench_heap0 = esp_get_free_heap_size(); return 0; }
    int bench_report(void) {
        printf("BENCHMEM heap_peak=%u\\n", bench_heap0 - (unsigned)esp_get_minimum_free_heap_size());
        return 0;
    }
  C
  ffi_func :bench_opaque, [:int], :int
  ffi_func :bench_now_us, [], :long
  ffi_func :bench_mark, [], :int
  ffi_func :bench_report, [], :int
end
BenchTimer.bench_mark

def bench_done
  BenchTimer.bench_report
end

def opaque(x)
  BenchTimer.bench_opaque(x)
end

def now_us
  BenchTimer.bench_now_us
end
