# String#split on the tiny preset: a flat String Array, inspected (the
# SP_TU_FLAT_ARRAYS_ONLY hooks), joined, frozen.
w = "alpha  beta gamma\tdelta".split(" ")
p w
puts w.size, w.join("-"), "#{w}"
p "a,b,,c".split(","), "".split(" ")
n = [3, 1, 2]
p n.sort
p ["a\"b", "\n", "é"]
e = "x y".split(" ").freeze
begin
  e << "z"
rescue FrozenError => ex
  puts ex.message
end
