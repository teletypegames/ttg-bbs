# frozen_string_literal: true

require 'test_helper'

class CanvasServiceTest < Minitest::Test
  include TmpDir

  def setup
    super
    @repository = CanvasRepository.new(
      File.join(@dir, 'canvas.json'),
      archive_dir: File.join(@dir, 'archive'),
      clear_flag:  File.join(@dir, 'canvas.clear')
    )
    @canvas = CanvasService.new(@repository, rate: 1000, shape_seconds: 0, setting_seconds: 0)
  end

  def cell(x, y) = @canvas.snapshot.at(x, y)

  def test_a_character_becomes_the_screen_code_of_the_set
    assert_equal 0x01, CanvasService.code('a', :upper)
    assert_equal 0x01, CanvasService.code('a', :lower)
    assert_equal 0x41, CanvasService.code('A', :lower)
    assert_equal 0xa0, CanvasService.code('█', :upper)
    assert_equal 0x81, CanvasService.code('a', :upper, reverse: true)
    assert_nil CanvasService.code("\e", :upper)
  end

  def test_every_screen_code_can_be_painted
    assert_equal :ok, @canvas.paint('ada', 3, 4, 0xe9, 7)
    assert_equal [0xe9, 7], cell(3, 4)
    assert_equal :outside, @canvas.paint('ada', 40, 0, 1, 1)
  end

  def test_typing_paints_in_the_canvas_set
    @canvas.set('ada', charset: :lower)
    assert_equal :ok, @canvas.type('ada', 0, 0, 'A', 2)
    assert_equal [0x41, 2], cell(0, 0)
  end

  def test_line_box_and_fill_are_one_step_each
    assert_equal :ok, @canvas.line('ada', [0, 0], [9, 0], 0x40, 1)
    assert_equal :ok, @canvas.box('ada', [0, 2], [4, 6], 0x66, 2)
    assert_equal [[0x40, 1], [0x66, 2], [0x66, 2]], [cell(9, 0), cell(4, 6), cell(0, 4)]
    assert_equal [0x20, 14], cell(2, 4)
    assert_equal :ok, @canvas.fill('ada', 2, 4, 0xa0, 5)
    assert_equal [[0xa0, 5], [0x66, 2]], [cell(2, 4), cell(4, 4)]
    assert_equal :ok, @canvas.undo('ada')
    assert_equal [0x20, 14], cell(2, 4)
    assert_equal :ok, @canvas.redo('ada')
    assert_equal [0xa0, 5], cell(3, 5)
  end

  def test_a_fill_larger_than_the_limit_is_refused
    assert_equal :too_big, @canvas.fill('ada', 0, 0, 0xa0, 5)
    assert_equal [0x20, 14], cell(0, 0)
  end

  def test_shapes_and_settings_wait_their_turn
    canvas = CanvasService.new(@repository, shape_seconds: 60, setting_seconds: 60)
    assert_equal :ok, canvas.line('bob', [0, 0], [1, 0], 1, 1)
    assert_equal :too_soon, canvas.box('bob', [0, 0], [1, 1], 1, 1)
    assert_equal :ok, canvas.set('bob', background: 6)
    assert_equal :too_soon, canvas.set('bob', border: 6)
    assert_equal [6, 0], [canvas.snapshot.background, canvas.snapshot.border]
  end

  def test_pick_gives_code_and_colour
    @canvas.paint('ada', 5, 5, 0x51, 3)
    assert_equal [0x51, 3], @canvas.pick(5, 5)
  end

  def test_undo_leaves_what_another_caller_painted
    @canvas.paint('ada', 0, 0, 1, 2)
    @canvas.paint('bob', 0, 0, 2, 3)
    assert_equal :nothing, @canvas.undo('ada')
    assert_equal [2, 3], cell(0, 0)
  end

  def test_a_new_paint_forgets_the_redo
    @canvas.paint('ada', 0, 0, 1, 2)
    @canvas.undo('ada')
    @canvas.paint('ada', 1, 0, 1, 2)
    assert_equal :nothing, @canvas.redo('ada')
  end
end
