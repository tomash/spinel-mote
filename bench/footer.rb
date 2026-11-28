
# --- driver (shared by both runtimes) ---
best = 0
result = 0
k = 0
while k < 3
  t0 = now_us
  result = bench
  dt = now_us - t0
  best = dt if k == 0 || dt < best
  k += 1
end
puts "BENCH #{BENCH_NAME} us=#{best} result=#{result}"
bench_done
