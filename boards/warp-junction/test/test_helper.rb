# frozen_string_literal: true

require 'minitest/autorun'
require 'rubbs'
require 'domain'
$LOAD_PATH.unshift File.expand_path('../lib', __dir__)

# A game's line in a test: the lines it sends, and what the board answered.
class FakeLine
  def initialize(lines) = @lines = lines.dup
  def machine_line(**) = @lines.shift
  def write_raw(text) = (@written ||= +'') << text
  def answers = @written.to_s.split("\r\n")
  def caller_key = '192.0.2.1'
end
