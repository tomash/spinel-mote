# exit with an at_exit hook armed: SystemExit leaves with its status
# and runs the hook (SP_EXC_TERSE must not trap on it)
at_exit { puts "bye" }
puts "hi"
exit 0
puts "not reached"
