\ Recursion works: a word can call itself.
: fact ( n -- n! ) dup 1 > if dup 1 - fact * then ;

." factorials 1..10:" cr
11 1 do i fact . loop cr
