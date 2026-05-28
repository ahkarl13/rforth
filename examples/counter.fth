\ VARIABLE / @ / ! : a mutable cell.
variable count
0 count !
: bump count @ 1+ count ! ;

bump bump bump
." count = " count @ . cr
