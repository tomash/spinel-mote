# --exceptions=abort (short report): a namespace module of ffi_func bindings
# (no instances, no state) keeps no class-name, symbol or introspection
# runtime; the program still computes and prints.
module Calc
  ffi_source <<~C
    int calc_mul(int a, int b) { return a * b; }
    int calc_add(int a, int b) { return a + b; }
  C
  ffi_func :calc_mul, [:int, :int], :int
  ffi_func :calc_add, [:int, :int], :int
end

sum = 0
5.times do |i|
  sum = Calc.calc_add(sum, Calc.calc_mul(i, i))
end
puts sum
puts "squares: #{sum}"
3.times { |i| puts "tick #{i}" }
