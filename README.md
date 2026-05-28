# rforth

A small but real **Forth**, written in Ruby. Stack machine, a dictionary of
words, colon definitions, the full set of control-flow words, recursion,
variables, and a live REPL — built as a clean
`tokenize → compile-to-AST → execute` pipeline that shows off Ruby nicely.

Forth is a stack-based language: you push values and apply words that operate on
the stack. `3 4 + .` pushes 3 and 4, adds them, and prints `7`.

```text
$ rforth
rforth — a Forth in Ruby. Type words and press enter. 'bye' to exit.
> 3 4 + .
7  ok
> : square ( n -- n^2 ) dup * ;
 ok
> 9 square .
81  ok
> : fact dup 1 > if dup 1 - fact * then ;   \ recursion
 ok
> 6 fact .
720  ok
> 5 0 do i . loop
0 1 2 3 4  ok
> bye
```

## Run the examples

Needs Ruby 3.x (no gems — the test suite uses the bundled `minitest`).

```bash
ruby bin/rforth examples/fizzbuzz.fth
ruby bin/rforth examples/factorial.fth
ruby bin/rforth examples/fib.fth
ruby bin/rforth examples/stars.fth
ruby bin/rforth                 # interactive REPL
ruby bin/rforth -i examples/factorial.fth   # load a file, then REPL
```

`examples/stars.fth` draws a triangle; `fizzbuzz.fth` is FizzBuzz the Forth way;
`factorial.fth` and `fib.fth` show recursion; `counter.fth` shows a `VARIABLE`.

## How it works

```
source ─▶ tokenize ─▶ compile_seq ─▶ AST ─▶ exec_body ─▶ data stack / output
            │            │
       words, strings,   resolves IF/ELSE/THEN, BEGIN/UNTIL,
       comments          BEGIN/WHILE/REPEAT, DO/LOOP, and : ; into
                         a nested tree (so control flow nests cleanly)
```

The compiler turns a flat token list into a **nested AST**: an `IF` becomes a
node holding its then/else bodies, a `DO`/`LOOP` holds its body, and so on. The
executor walks that tree against a data stack. Because a word's body is looked
up by name at *run* time, a definition can refer to itself — so recursion works
without a special `RECURSE` word.

- **`lib/rforth.rb`** — the whole interpreter (lexer, compiler, executor,
  built-in words).
- **`bin/rforth`** — file runner + REPL.
- **`test/test_rforth.rb`** — `minitest` covering arithmetic, the stack ops,
  Forth's `-1`/`0` flags, control flow, recursion, variables, and errors.

## Words

```
arithmetic : + - * / mod negate abs min max 1+ 1-
stack      : dup drop swap over rot nip tuck 2dup 2drop depth
compare    : = <> < > <= >= 0= 0< 0>          ( push -1 true / 0 false )
logic      : and or xor invert
memory     : variable constant @ ! +!
control    : if else then   begin until   begin while repeat   do loop +loop   i j
define     : : ;   recursion supported
output     : . cr space spaces emit .s   ." string"
comments   : ( inline )   \ to end of line
```

## Roadmap

- [ ] Floating point and a separate float stack
- [ ] `CREATE ... DOES>` for defining words
- [ ] String/character literals beyond `."`
- [ ] A `see` decompiler that prints a word's definition

## License

MIT — see [LICENSE](LICENSE).
