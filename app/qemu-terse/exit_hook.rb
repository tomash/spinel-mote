# exit with an at_exit hook armed: SystemExit leaves with its status
# and runs the hook (the short report must not trap on it)
at_exit { puts "bye" }
puts "hi"
exit 0
puts "not reached"
