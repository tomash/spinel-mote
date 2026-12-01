h = { a: 7, b: 2.5, s: "ab", l: [3, 1], n: nil, t: true, m: -7 }
p h[:a] + h[:a], h[:a] - h[:b], h[:a] * h[:b], h[:a] / 2, h[:m] / 2, h[:m] % 3, h[:a] % -3
p h[:b] / 2, h[:a] / 2.0, 7.5 % h[:a], h[:a].to_f, h[:s] + "c", h[:s] * 3, h[:l] + [9], h[:l] * 2, h[:l] * ","
p h[:a] > h[:b], h[:b] <= h[:a], h[:a] <=> h[:b], h[:s] < "b", [h[:l], [3, 0]].sort, [h[:a], h[:b], 1].max
p ["%05.1f" % 3.14159, "%d-%s" % [1, "x"]].size
p [[2, "b"], [1, "z"], [2, "a"]].sort, [h[:a], h[:b]].sum, [h[:a], h[:b]].minmax
