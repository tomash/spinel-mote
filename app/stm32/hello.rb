# app/stm32/hello.rb -- the BluePill's USART1 console (PA9 TX, 115200 8N1):
# a few lines a Raspberry Pi Debug Probe's UART shows, then the LED stays on.
puts "hello from ruby on a blue pill"
total = 0
1.upto(10) { |i| total += i * i }
puts "sum of squares 1..10 = #{total}"
begin
  raise ArgumentError, "rescued fine"
rescue ArgumentError => e
  puts "exception: #{e.message}"
end
