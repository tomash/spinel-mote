h = { a: 7, b: 2.5, s: "ab", l: [3, [1, "x"], nil, :q], e: [] }
puts h[:l].join(","), h[:l].join, [h[:a], h[:b], h[:s]].join("-"), (h[:l] * "|"), [h[:e], h[:e]].join("+")
p [h[:a], h[:b], 1, -3.5].sort, ["b", h[:s], "a"].sort, [[2, "b"], [1, "z"], [2, "a"]].sort
p [h[:a], h[:b], 1].max, [h[:a], h[:b], 1].min, ["z", h[:s]].max, [h[:a], h[:b]].minmax
p h[:a] == 7, h[:a] == 7.0, h[:b] == 2.5, h[:s] == "ab", h[:s] == :ab, h[:l] == [3, [1, "x"], nil, :q], h[:l] == [3]
p({ "x" => 1, :y => [2] } == { y: [2], "x" => 1 }, { "x" => 1 } == { "x" => 1.0 }, { 1 => :a } == { 1.0 => :a })
p h[:a].eql?(7), h[:a].eql?(7.0), [h[:a]].include?(7.0), [h[:s], 1].index(1), h[:e] == [], nil == h[:n], true == h[:t]
