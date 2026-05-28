# frozen_string_literal: true

# rforth — a small but real Forth, implemented in Ruby.
#
# Pipeline: source -> tokenize -> compile (to a nested AST that captures control
# flow) -> execute against a data stack. Colon definitions, IF/ELSE/THEN,
# BEGIN/UNTIL, BEGIN/WHILE/REPEAT, DO/LOOP (+LOOP) with the loop index I/J,
# VARIABLE/CONSTANT with @ and !, and recursion all work.
module RForth
  class Error < StandardError; end

  class Interp
    attr_reader :stack, :dict

    def initialize(out: $stdout)
      @stack = []
      @out = out
      @dict = {}        # name -> Proc (builtin) or [:user, body]
      @cells = {}       # address -> value (VARIABLE storage)
      @next_addr = 0
      @loop_idx = []    # active DO..LOOP indices (for I / J)
      install_builtins
    end

    # Tokenize, compile, and run a chunk of source.
    def run(src)
      body, = compile_seq(tokenize(src), 0, [], true)
      exec_body(body)
    end

    # ---- stack helpers ----
    def push(v) = @stack.push(v)

    def pop
      raise Error, "stack underflow" if @stack.empty?

      @stack.pop
    end

    # ---------------------------------------------------------------- lexer
    # Returns a list of tokens. Most are plain word strings; a printed string
    # (`." ..."`) becomes [:string, text]. Comments are dropped.
    def tokenize(src)
      toks = []
      i = 0
      n = src.length
      while i < n
        i += 1 while i < n && src[i] =~ /\s/
        break if i >= n

        if src[i] == "\\" # line comment
          i += 1 while i < n && src[i] != "\n"
          next
        end

        start = i
        i += 1 while i < n && src[i] !~ /\s/
        word = src[start...i]

        case word
        when "(" # paren comment, runs to ')'
          i += 1 while i < n && src[i] != ")"
          i += 1 if i < n
        when '."' # printed string, runs to '"'
          i += 1 if i < n && src[i] == " "
          s = i
          i += 1 while i < n && src[i] != '"'
          toks << [:string, src[s...i]]
          i += 1 if i < n
        else
          toks << word
        end
      end
      toks
    end

    # ------------------------------------------------------------- compiler
    # Compile tokens into an AST body until one of `stops` is seen (which is
    # left for the caller). `allow_def` permits colon definitions at this level.
    def compile_seq(toks, pos, stops, allow_def)
      body = []
      while pos < toks.length
        t = toks[pos]

        if t.is_a?(Array) && t[0] == :string
          body << [:str, t[1]]
          pos += 1
          next
        end

        return [body, pos] if stops.include?(t.downcase)

        case t.downcase
        when ":"
          raise Error, "nested ':' definition" unless allow_def

          name = toks[pos + 1] or raise Error, "':' needs a name"
          def_body, pos = compile_seq(toks, pos + 2, [";"], false)
          raise Error, "':' without ';'" unless toks[pos] == ";"

          pos += 1
          body << [:define, name.downcase, def_body]
        when "if"
          then_b, pos = compile_seq(toks, pos + 1, %w[else then], false)
          else_b = []
          if toks[pos]&.downcase == "else"
            else_b, pos = compile_seq(toks, pos + 1, %w[then], false)
          end
          raise Error, "IF without THEN" unless toks[pos]&.downcase == "then"

          pos += 1
          body << [:if, then_b, else_b]
        when "begin"
          inner, pos = compile_seq(toks, pos + 1, %w[until while], false)
          case toks[pos]&.downcase
          when "until"
            pos += 1
            body << [:begin_until, inner]
          when "while"
            post, pos = compile_seq(toks, pos + 1, %w[repeat], false)
            raise Error, "WHILE without REPEAT" unless toks[pos]&.downcase == "repeat"

            pos += 1
            body << [:begin_while, inner, post]
          else
            raise Error, "BEGIN without UNTIL/WHILE"
          end
        when "do"
          inner, pos = compile_seq(toks, pos + 1, %w[loop +loop], false)
          term = toks[pos]&.downcase
          raise Error, "DO without LOOP" unless %w[loop +loop].include?(term)

          pos += 1
          body << [term == "loop" ? :do_loop : :do_ploop, inner]
        when "variable"
          name = toks[pos + 1] or raise Error, "VARIABLE needs a name"
          pos += 2
          body << [:defvar, name.downcase]
        when "constant"
          name = toks[pos + 1] or raise Error, "CONSTANT needs a name"
          pos += 2
          body << [:defconst, name.downcase]
        else
          body << (number?(t) ? [:lit, to_num(t)] : [:word, t.downcase])
          pos += 1
        end
      end
      raise Error, "missing #{stops.join('/')}" unless stops.empty?

      [body, pos]
    end

    # ------------------------------------------------------------- executor
    def exec_body(body)
      body.each { |node| exec_node(node) }
    end

    def exec_node(node)
      case node[0]
      when :lit then push(node[1])
      when :str then @out.print(node[1])
      when :word then exec_word(node[1])
      when :if
        exec_body(pop.zero? ? node[2] : node[1])
      when :begin_until
        loop do
          exec_body(node[1])
          break unless pop.zero?
        end
      when :begin_while
        loop do
          exec_body(node[1])
          break if pop.zero?

          exec_body(node[2])
        end
      when :do_loop then run_do(node[1], false)
      when :do_ploop then run_do(node[1], true)
      when :define then @dict[node[1]] = [:user, node[2]]
      when :defvar
        addr = (@next_addr += 1)
        @cells[addr] = 0
        @dict[node[1]] = -> { push(addr) }
      when :defconst
        v = pop
        @dict[node[1]] = -> { push(v) }
      end
    end

    def run_do(inner, plus)
      start = pop
      limit = pop
      i = start
      loop do
        break if !plus && i >= limit

        @loop_idx.push(i)
        begin
          exec_body(inner)
        ensure
          @loop_idx.pop
        end
        if plus
          step = pop
          i += step
          break if (step >= 0 && i >= limit) || (step.negative? && i < limit)
        else
          i += 1
        end
      end
    end

    def exec_word(name)
      entry = @dict[name]
      raise Error, "unknown word: #{name}" if entry.nil?

      entry.is_a?(Proc) ? entry.call : exec_body(entry[1])
    end

    # --------------------------------------------------------------- helpers
    def number?(tok) = tok.match?(/\A[+-]?\d+\z/)
    def to_num(tok) = tok.to_i
    def truth(bool) = push(bool ? -1 : 0) # Forth flags: -1 true, 0 false

    def install_builtins
      b = @dict
      # arithmetic
      b["+"]      = -> { y = pop; push(pop + y) }
      b["-"]      = -> { y = pop; push(pop - y) }
      b["*"]      = -> { y = pop; push(pop * y) }
      b["/"]      = -> { y = pop; push((pop.to_f / y).to_i) }
      b["mod"]    = -> { y = pop; push(pop % y) }
      b["negate"] = -> { push(-pop) }
      b["abs"]    = -> { push(pop.abs) }
      b["min"]    = -> { y = pop; push([pop, y].min) }
      b["max"]    = -> { y = pop; push([pop, y].max) }
      b["1+"]     = -> { push(pop + 1) }
      b["1-"]     = -> { push(pop - 1) }
      # stack
      b["dup"]    = -> { v = pop; push(v); push(v) }
      b["drop"]   = -> { pop }
      b["swap"]   = -> { y = pop; x = pop; push(y); push(x) }
      b["over"]   = -> { y = pop; x = pop; push(x); push(y); push(x) }
      b["rot"]    = -> { z = pop; y = pop; x = pop; push(y); push(z); push(x) }
      b["nip"]    = -> { y = pop; pop; push(y) }
      b["tuck"]   = -> { y = pop; x = pop; push(y); push(x); push(y) }
      b["2dup"]   = -> { y = pop; x = pop; push(x); push(y); push(x); push(y) }
      b["2drop"]  = -> { pop; pop }
      b["depth"]  = -> { push(@stack.length) }
      # comparison
      b["="]  = -> { y = pop; truth(pop == y) }
      b["<>"] = -> { y = pop; truth(pop != y) }
      b["<"]  = -> { y = pop; truth(pop < y) }
      b[">"]  = -> { y = pop; truth(pop > y) }
      b["<="] = -> { y = pop; truth(pop <= y) }
      b[">="] = -> { y = pop; truth(pop >= y) }
      b["0="] = -> { truth(pop.zero?) }
      b["0<"] = -> { truth(pop.negative?) }
      b["0>"] = -> { truth(pop.positive?) }
      # logic (bitwise; also works on -1/0 flags)
      b["and"]    = -> { y = pop; push(pop & y) }
      b["or"]     = -> { y = pop; push(pop | y) }
      b["xor"]    = -> { y = pop; push(pop ^ y) }
      b["invert"] = -> { push(~pop) }
      # memory
      b["!"]  = -> { addr = pop; @cells[addr] = pop }
      b["@"]  = -> { push(@cells[pop] || 0) }
      b["+!"] = -> { addr = pop; @cells[addr] = (@cells[addr] || 0) + pop }
      # loop indices
      b["i"] = -> { push(@loop_idx[-1]) }
      b["j"] = -> { push(@loop_idx[-2]) }
      # output
      b["."]     = -> { @out.print("#{pop} ") }
      b["cr"]    = -> { @out.print("\n") }
      b["space"] = -> { @out.print(" ") }
      b["spaces"] = -> { @out.print(" " * [pop, 0].max) }
      b["emit"]  = -> { @out.print(pop.chr) }
      b[".s"]    = -> { @out.print("<#{@stack.length}> #{@stack.join(' ')} ") }
      b["bye"]   = -> { raise StopIteration }
    end
  end
end
