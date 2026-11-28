# Timer shim for spinel: esp_timer_get_time() through the FFI.
module BenchTimer
  ffi_source <<~C
    #include "esp_timer.h"
    #include "esp_system.h"
    #include <stdio.h>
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
  ffi_func :bench_now_us, [], :long
  ffi_func :bench_mark, [], :int
  ffi_func :bench_report, [], :int
end
BenchTimer.bench_mark

def bench_done
  BenchTimer.bench_report
end

def now_us
  BenchTimer.bench_now_us
end
