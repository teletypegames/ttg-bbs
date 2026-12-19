# frozen_string_literal: true

require 'test_helper'

class PixeliaBBSTest < Minitest::Test
  include TmpDir

  def setup
    super
    ENV['PIXELIA_BBS_DATA'] = @dir
  end

  def teardown
    ENV.delete('PIXELIA_BBS_DATA')
    super
  end

  def test_stop_writes_the_last_cell_painted
    bbs = PixeliaBBS.new
    bbs.canvas_repository.put(0, 'A', 2, 0)
    bbs.canvas_repository.flush
    bbs.canvas_repository.put(1, 'B', 3, 0)
    bbs.stop
    saved = CanvasModel.from_h(JSON.parse(File.read(File.join(@dir, 'canvas.json'))))
    assert_equal ['B', 3, 0], saved.at(1, 0)
  end
end
