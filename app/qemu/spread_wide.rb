# A proc auto-splatting one Array argument takes all of its elements: CRuby's
# "1 2 16". Upstream capped it at 16 ("1 2 14") until matz/spinel#12914.
spread = proc { |a, b, *rest| "#{a} #{b} #{rest.size}" }
puts spread.call((1..18).to_a)
