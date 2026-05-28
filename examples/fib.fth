\ Naive recursive Fibonacci. ( n -- fib )
: fib dup 2 < if else dup 1 - fib swap 2 - fib + then ;

." fibonacci 0..14:" cr
15 0 do i fib . loop cr
