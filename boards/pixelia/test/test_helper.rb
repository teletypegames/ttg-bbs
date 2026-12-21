# frozen_string_literal: true

require 'minitest/autorun'
require 'rubbs'
require 'tmpdir'
require 'domain'

# A temporary data folder for each test, removed after it.
module TmpDir
  def setup
    super
    @dir = Dir.mktmpdir('pixelia-test')
  end

  def teardown
    FileUtils.rm_rf(@dir)
    super
  end
end

# A canvas with one red A in the top-left corner.
def painted_canvas
  blank = PetsciiModel.blank
  screen = blank.screen.dup
  colors = blank.colors.dup
  screen[0] = 0x01
  colors[0] = 2
  PetsciiModel.new(charset: :upper, border: 0, background: 0, screen: screen, colors: colors)
end

# A canvas of the older kind, with one red A in the top-left corner.
def legacy_canvas
  blank = CanvasModel.blank
  chars = blank.chars.dup
  fg = blank.fg.dup
  chars[0] = 'A'
  fg[0] = 2
  CanvasModel.new(chars, fg, blank.bg)
end

# The bytes of a TTG Canvas 64 sample in test/fixtures.
def tcv_fixture(name) = File.binread(File.expand_path("fixtures/#{name}.tcv", __dir__))
