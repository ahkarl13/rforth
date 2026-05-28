# frozen_string_literal: true

require "minitest/autorun"
require "stringio"
require_relative "../lib/rforth"

class TestRForth < Minitest::Test
  def setup
    @vm = RForth::Interp.new(out: StringIO.new)
  end

  # Run source on a fresh VM and return the resulting data stack.
  def stack_after(src)
    vm = RForth::Interp.new(out: StringIO.new)
    vm.run(src)
    vm.stack
  end

  # Run source on a fresh VM and return what it printed.
  def output_of(src)
    out = StringIO.new
    RForth::Interp.new(out: out).run(src)
    out.string
  end

  def test_arithmetic
    assert_equal [7], stack_after("3 4 +")
    assert_equal [20], stack_after("4 5 *")
    assert_equal [2], stack_after("17 5 mod")
    assert_equal [-3], stack_after("3 negate")
  end

  def test_stack_ops
    assert_equal [1, 2, 1], stack_after("1 2 over")
    assert_equal [2, 1], stack_after("1 2 swap")
    assert_equal [2, 3, 1], stack_after("1 2 3 rot")
    assert_equal [5, 5], stack_after("5 dup")
  end

  def test_comparison_uses_forth_flags
    assert_equal [-1], stack_after("3 4 <")   # true is -1
    assert_equal [0], stack_after("4 3 <")    # false is 0
    assert_equal [-1], stack_after("5 5 =")
  end

  def test_if_else_then
    assert_equal "yes", output_of(': t 0= if ." yes" else ." no" then ; 0 t')
    assert_equal "no", output_of(': t 0= if ." yes" else ." no" then ; 5 t')
  end

  def test_do_loop_and_index
    assert_equal "0 1 2 3 4 ", output_of("5 0 do i . loop")
  end

  def test_begin_until
    # count down from 3
    assert_equal "3 2 1 ", output_of("3 begin dup . 1 - dup 0= until drop")
  end

  def test_colon_definition
    assert_equal [25], stack_after(": square dup * ; 5 square")
  end

  def test_recursion
    src = ": fact dup 1 > if dup 1 - fact * then ; 5 fact"
    assert_equal [120], stack_after(src)
  end

  def test_variable_fetch_store
    src = "variable v  41 v !  v @ 1+"
    assert_equal [42], stack_after(src)
  end

  def test_constant
    assert_equal [42, 42], stack_after("42 constant answer answer answer")
  end

  def test_printed_string_and_cr
    assert_equal "hello\n", output_of('." hello" cr')
  end

  def test_comments_are_ignored
    assert_equal [3], stack_after("1 ( this is ignored ) 2 +  \\ so is this")
  end

  def test_underflow_raises
    assert_raises(RForth::Error) { @vm.run("+") }
  end

  def test_unknown_word_raises
    assert_raises(RForth::Error) { @vm.run("frobnicate") }
  end
end
