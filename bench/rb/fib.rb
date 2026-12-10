# Recursive calls, integer arithmetic.
def fib(n)
  n < 2 ? n : fib(n - 1) + fib(n - 2)
end

def bench
  fib(opaque(24))
end
