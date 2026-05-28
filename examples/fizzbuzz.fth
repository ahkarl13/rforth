\ FizzBuzz, the Forth way. ( n -- )
: fizzbuzz
  dup 15 mod 0= if drop ." FizzBuzz"
  else dup 3 mod 0= if drop ." Fizz"
  else dup 5 mod 0= if drop ." Buzz"
  else . then then then ;

\ run it for 1..20
: go 21 1 do i fizzbuzz cr loop ;
go
