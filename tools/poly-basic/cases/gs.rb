cfg = { "name" => "mote", :port => 80, 3 => :three }
st = { led: true, temp: 21 }
p st[:temp], st[:missing], cfg[:port], cfg[:name], cfg[3]
s = { a: "text", l: [1] }
begin; p s[:a][:x]; rescue TypeError => e; puts "TypeError: #{e.message}"; end
