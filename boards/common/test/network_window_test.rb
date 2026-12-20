# frozen_string_literal: true

require_relative 'test_helper'
require 'minitest/mock'

# The window of the links on a modern face: the link taken hands the
# caller's line (the application's, from with_line) to the other board.
class NetworkWindowTest < Minitest::Test
  def test_a_link_taken_hands_the_callers_line_to_its_board
    _name, (name, type), _keywords, block = TTG::Network::Window.declarations.find { |entry| entry[0] == :window }
    pick = Rubbs::Modern::WindowSpec.new(name, type, &block).instance_variable_get(:@attrs)[:on_pick]
    line = Object.new
    app  = Object.new
    app.define_singleton_method(:with_line) { |&given| given.call(line) }
    context = Rubbs::Modern::WindowContext.new(app, { links: [] })
    visited = nil
    TTG::Network.stub(:visit, ->(*args) { visited = args }) do
      context.instance_exec(['the Commodore 64 on Siliconia BBS', 'siliconia', 'machine:Q99775'], &pick)
    end
    assert_equal [line, 'siliconia', 'machine:Q99775'], visited
  end
end
