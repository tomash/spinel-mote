# SP_INSPECT_FLAT_MINI (tiny preset): the small Integer / String Array inspect.
# ASCII only, so the output is CRuby's exactly.
a = [3, -1, 0, 2147483647, -2147483648]
p a
puts a.inspect
puts "a=#{a}"
e = [7]
e.clear
p e
b = [1, 2]
b[4] = 3     # the gap is nil (the Array stays an Integer Array)
p b
s = ["plain", "q\"uote", "back\\slash", "tab\tnl\n", "bell\a\e", "\#{x} \#$y \#@z #", "ctl\x01\x1f", "del\x7f", ""]
p s
t = ["a"]
t[2] = "b"   # nil gap in a String Array
p t
puts s.length
