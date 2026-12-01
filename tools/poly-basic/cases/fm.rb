r = { t: 21, h: 40, v: 3.14159, n: -255, s: "héllo", nl: nil, sym: :ok, l: [1, 2] }
puts "%d/%d" % [r[:t], r[:h]], "%05.1f|%-8s|%3d" % [r[:v], r[:s], r[:t]], "%x %X %o %b %#x" % [r[:h], r[:h], r[:h], r[:h], r[:h]]
puts "%x %b" % [r[:n], r[:n]], "%+d % d %e %g %.3e" % [r[:t], r[:t], r[:v], r[:v], r[:v]]
puts "%s %p %s %p %s" % [r[:nl], r[:nl], r[:sym], r[:sym], r[:l]], "%c%c %%" % [65, "zed"], "%-6s|%6.2s|" % [r[:s], r[:s]]
puts "%s and %s" % [r[:t], r[:v]], "%08.3f" % [r[:v]], "%.0f %.1f" % [2.5, 0.05]
