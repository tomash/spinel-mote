# app/qtpy/slow_bench.rb -- what moving code to slow flash costs: the same
# phases timed (SysTick, microseconds) with and without the slow region.
#   tools/qtpy-build.sh app/qtpy/slow_bench.rb              # all fast
#   SLOW_TIER=a tools/qtpy-build.sh app/qtpy/slow_bench.rb  # cold code slow
#   SLOW_TIER=b tools/qtpy-build.sh app/qtpy/slow_bench.rb  # and GC, dispatch
# docs/slow-text.md has the results.
module T
  ffi_source <<~C
    #include <stdint.h>
    #define TICKS (*(volatile uint32_t *)0xE000F008u)
    static uint32_t last;
    /* microseconds since the last call (the first: since SysTick started in board_init) */
    int t_lap(void) { uint32_t n = TICKS, d = n - last; last = n; return (int)(d / 48u); }
  C
  ffi_func :t_lap, [], :int
end

boot = T.t_lap

# integer loop: happy-path code only
acc = 0
i = 0
while i < 20000
  acc = (acc * 31 + i) % 10007
  i += 1
end
math = T.t_lap

# strings: interpolation and Integer#to_s, no output
len = 0
300.times { |k| len += "k#{k} v#{k * 7}".length }
fmt = T.t_lap

# allocation churn: arrays dropped at once, so the GC runs
kept = 0
400.times do |k|
  a = [k, k + 1, k + 2, k + 3]
  kept += a[3]
end
gc = T.t_lap

# inspect: p of an Array
s = 0
50.times { s += [1, 22, 333].inspect.length }
insp = T.t_lap

# keyboard scan: 30 keys, debounce counters, 100 passes
state = [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]
cnt = [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]
ev = 0
100.times do |t|
  pressed = (t / 10 * 7) % 40
  30.times do |k|
    raw = k == pressed ? 1 : 0
    if raw != state[k]
      cnt[k] += 1
      if cnt[k] >= 3
        state[k] = raw
        cnt[k] = 0
        ev += 1
      end
    else
      cnt[k] = 0
    end
  end
end
scan = T.t_lap

# output: 20 lines over USB
20.times { |k| puts "line #{k}" }
out = T.t_lap

puts "check #{acc} #{len} #{kept} #{s} #{ev}"
puts "us boot #{boot} math #{math} fmt #{fmt} gc #{gc} inspect #{insp} scan #{scan} puts #{out}"
