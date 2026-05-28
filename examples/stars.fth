\ Nested DO loops drawing a triangle.
: stars ( n -- ) 0 do ." *" loop ;
: triangle ( rows -- ) 1+ 1 do i stars cr loop ;

10 triangle
